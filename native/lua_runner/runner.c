/* 应用私有 Lua 工作进程：提供内存预算、原生 Bytes/ByteBuffer、查表校验、单调时钟与二进制帧 IPC。 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <io.h>
#include <fcntl.h>
#include <wchar.h>
#else
#include <time.h>
#endif
#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"

#define MAX_BYTES_LEN (1024u * 1024u)
#define MAX_IPC_FRAME (1024u * 1024u + 65536u)
#define FRAME_RECV_RESP 0x12
#define FRAME_BYTES_RESP 0x14

typedef struct { size_t used, limit; } MemoryBudget;
typedef struct { size_t length; unsigned char data[1]; } Bytes;
typedef struct {
  unsigned char *data;
  size_t cap;
  size_t head;
  size_t tail;
  size_t max_bytes;
} ByteBuffer;

static const char *BYTES_TYPE = "clovecom.Bytes";
static const char *BUF_TYPE = "clovecom.ByteBuffer";

/* --- 单调时钟（零 IPC） --- */
#ifdef _WIN32
static LARGE_INTEGER g_qpc_freq;
static LARGE_INTEGER g_qpc_start;
static void init_clock(void) {
  QueryPerformanceFrequency(&g_qpc_freq);
  QueryPerformanceCounter(&g_qpc_start);
}
static int64_t monotonic_ms(void) {
  LARGE_INTEGER now;
  QueryPerformanceCounter(&now);
  int64_t delta = (int64_t)(now.QuadPart - g_qpc_start.QuadPart);
  if (delta <= 0 || g_qpc_freq.QuadPart <= 0) return 0;
  int64_t sec = delta / g_qpc_freq.QuadPart;
  int64_t rem = delta % g_qpc_freq.QuadPart;
  return sec * 1000 + (rem * 1000) / g_qpc_freq.QuadPart;
}
#else
static struct timespec g_clock_start;
static void init_clock(void) { clock_gettime(CLOCK_MONOTONIC, &g_clock_start); }
static int64_t monotonic_ms(void) {
  struct timespec now;
  clock_gettime(CLOCK_MONOTONIC, &now);
  int64_t sec = (int64_t)(now.tv_sec - g_clock_start.tv_sec);
  int64_t nsec = (int64_t)(now.tv_nsec - g_clock_start.tv_nsec);
  int64_t ms = sec * 1000 + nsec / 1000000;
  return ms < 0 ? 0 : ms;
}
#endif

static int host_time_now(lua_State *L) {
  lua_pushinteger(L, (lua_Integer)monotonic_ms());
  return 1;
}

/* --- 128 MiB 硬内存预算分配器 --- */
static void *budget_alloc(void *ud, void *ptr, size_t old_size, size_t size) {
  MemoryBudget *budget = (MemoryBudget *)ud;
  if (!ptr) old_size = 0;
  if (!size) {
    budget->used -= old_size;
    free(ptr);
    return NULL;
  }
  if (size > budget->limit || budget->used - old_size > budget->limit - size)
    return NULL;
  void *result = realloc(ptr, size);
  if (result) budget->used = budget->used - old_size + size;
  return result;
}

/* --- 原生 Bytes userdata --- */
static Bytes *check_bytes(lua_State *L, int index) {
  return (Bytes *)luaL_checkudata(L, index, BYTES_TYPE);
}

static Bytes *push_bytes_uninit(lua_State *L, size_t length) {
  if (length > MAX_BYTES_LEN) {
    luaL_error(L, "单个 Bytes 超过 1 MiB 上限");
    return NULL;
  }
  Bytes *value = (Bytes *)lua_newuserdatauv(L, sizeof(Bytes) + length, 0);
  value->length = length;
  luaL_setmetatable(L, BYTES_TYPE);
  return value;
}

static int bytes_new(lua_State *L) {
  size_t length;
  const char *data = luaL_checklstring(L, 1, &length);
  Bytes *value = push_bytes_uninit(L, length);
  if (length > 0) memcpy(value->data, data, length);
  return 1;
}

static int bytes_raw(lua_State *L) {
  Bytes *value = check_bytes(L, 1);
  lua_pushlstring(L, (const char *)value->data, value->length);
  return 1;
}

static int bytes_is(lua_State *L) {
  lua_pushboolean(L, luaL_testudata(L, 1, BYTES_TYPE) != NULL);
  return 1;
}

static int bytes_len(lua_State *L) {
  lua_pushinteger(L, (lua_Integer)check_bytes(L, 1)->length);
  return 1;
}

static int bytes_tostring(lua_State *L) {
  lua_pushfstring(L, "Bytes(%I)", (lua_Integer)check_bytes(L, 1)->length);
  return 1;
}

static int bytes_methods(lua_State *L) {
  luaL_checktype(L, 1, LUA_TTABLE);
  luaL_getmetatable(L, BYTES_TYPE);
  lua_pushvalue(L, 1);
  lua_setfield(L, -2, "__index");
  return 0;
}

static int bytes_equals(lua_State *L) {
  Bytes *a = check_bytes(L, 1);
  Bytes *b = (Bytes *)luaL_testudata(L, 2, BYTES_TYPE);
  if (!b || a->length != b->length) {
    lua_pushboolean(L, 0);
    return 1;
  }
  lua_pushboolean(L, a->length == 0 || memcmp(a->data, b->data, a->length) == 0);
  return 1;
}

static int bytes_slice(lua_State *L) {
  Bytes *a = check_bytes(L, 1);
  lua_Integer offset = luaL_checkinteger(L, 2);
  lua_Integer length = luaL_checkinteger(L, 3);
  if (offset < 0 || length < 0 || (size_t)offset > a->length ||
      (size_t)length > a->length - (size_t)offset) {
    return luaL_error(L, "切片偏移或长度越界");
  }
  Bytes *out = push_bytes_uninit(L, (size_t)length);
  if (length > 0) memcpy(out->data, a->data + offset, (size_t)length);
  return 1;
}

static int bytes_concat(lua_State *L) {
  luaL_checktype(L, 1, LUA_TTABLE);
  lua_Integer n = luaL_len(L, 1);
  size_t total = 0;
  for (lua_Integer i = 1; i <= n; i++) {
    lua_geti(L, 1, i);
    Bytes *part = check_bytes(L, -1);
    if (part->length > MAX_BYTES_LEN - total) {
      return luaL_error(L, "Bytes 超限");
    }
    total += part->length;
    lua_pop(L, 1);
  }
  Bytes *out = push_bytes_uninit(L, total);
  size_t pos = 0;
  for (lua_Integer i = 1; i <= n; i++) {
    lua_geti(L, 1, i);
    Bytes *part = check_bytes(L, -1);
    if (part->length > 0) {
      memcpy(out->data + pos, part->data, part->length);
      pos += part->length;
    }
    lua_pop(L, 1);
  }
  return 1;
}

static int hex_nibble(unsigned char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}

static int bytes_from_hex(lua_State *L) {
  size_t slen;
  const unsigned char *s = (const unsigned char *)luaL_checklstring(L, 1, &slen);
  size_t hex_count = 0;
  for (size_t i = 0; i < slen; i++) {
    unsigned char c = s[i];
    if (c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == '\f' || c == '\v')
      continue;
    if (hex_nibble(c) < 0) return luaL_error(L, "无效 Hex");
    hex_count++;
  }
  if ((hex_count & 1u) != 0) return luaL_error(L, "无效 Hex");
  size_t out_len = hex_count >> 1;
  Bytes *out = push_bytes_uninit(L, out_len);
  size_t pos = 0;
  int high = -1;
  for (size_t i = 0; i < slen; i++) {
    int v = hex_nibble(s[i]);
    if (v < 0) continue;
    if (high < 0) {
      high = v;
    } else {
      out->data[pos++] = (unsigned char)((high << 4) | v);
      high = -1;
    }
  }
  return 1;
}

static int bytes_to_hex(lua_State *L) {
  static const char HEX[] = "0123456789ABCDEF";
  Bytes *b = check_bytes(L, 1);
  luaL_Buffer buf;
  char *out = luaL_buffinitsize(L, &buf, b->length * 2);
  for (size_t i = 0; i < b->length; i++) {
    unsigned char v = b->data[i];
    out[i * 2] = HEX[v >> 4];
    out[i * 2 + 1] = HEX[v & 0x0F];
  }
  luaL_pushresultsize(&buf, b->length * 2);
  return 1;
}

static int bytes_to_base64(lua_State *L) {
  static const char B64[] =
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  Bytes *b = check_bytes(L, 1);
  size_t n = b->length;
  size_t out_len = ((n + 2) / 3) * 4;
  luaL_Buffer buf;
  char *out = luaL_buffinitsize(L, &buf, out_len);
  size_t o = 0;
  for (size_t i = 0; i < n; i += 3) {
    uint32_t v = ((uint32_t)b->data[i]) << 16;
    if (i + 1 < n) v |= ((uint32_t)b->data[i + 1]) << 8;
    if (i + 2 < n) v |= (uint32_t)b->data[i + 2];
    out[o++] = B64[(v >> 18) & 63];
    out[o++] = B64[(v >> 12) & 63];
    out[o++] = (i + 1 < n) ? B64[(v >> 6) & 63] : '=';
    out[o++] = (i + 2 < n) ? B64[v & 63] : '=';
  }
  luaL_pushresultsize(&buf, out_len);
  return 1;
}

static int b64_val(unsigned char c) {
  if (c >= 'A' && c <= 'Z') return c - 'A';
  if (c >= 'a' && c <= 'z') return c - 'a' + 26;
  if (c >= '0' && c <= '9') return c - '0' + 52;
  if (c == '+') return 62;
  if (c == '/') return 63;
  return -1;
}

static int bytes_from_base64(lua_State *L) {
  size_t slen;
  const unsigned char *s = (const unsigned char *)luaL_checklstring(L, 1, &slen);
  if ((slen & 3u) != 0) return luaL_error(L, "无效 Base64");
  if (slen == 0) {
    push_bytes_uninit(L, 0);
    return 1;
  }
  size_t pad = 0;
  if (s[slen - 1] == '=') pad++;
  if (s[slen - 2] == '=') pad++;
  size_t out_len = (slen / 4) * 3 - pad;
  Bytes *out = push_bytes_uninit(L, out_len);
  size_t o = 0;
  for (size_t i = 0; i < slen; i += 4) {
    unsigned char ca = s[i], cb = s[i + 1], cc = s[i + 2], cd = s[i + 3];
    int a = b64_val(ca), b = b64_val(cb);
    if (a < 0 || b < 0) return luaL_error(L, "无效 Base64");
    int c = (cc == '=') ? 0 : b64_val(cc);
    int d = (cd == '=') ? 0 : b64_val(cd);
    if ((cc != '=' && c < 0) || (cd != '=' && d < 0))
      return luaL_error(L, "无效 Base64");
    if (cc == '=' && cd != '=') return luaL_error(L, "无效 Base64 填充");
    if ((cc == '=' || cd == '=') && i + 4 != slen)
      return luaL_error(L, "无效 Base64 填充");
    uint32_t v = ((uint32_t)a << 18) | ((uint32_t)b << 12) |
                 ((uint32_t)c << 6) | (uint32_t)d;
    out->data[o++] = (unsigned char)((v >> 16) & 0xFF);
    if (cc != '=') out->data[o++] = (unsigned char)((v >> 8) & 0xFF);
    if (cd != '=') out->data[o++] = (unsigned char)(v & 0xFF);
  }
  return 1;
}

/* --- 查表法校验和（CRC16-Modbus / CRC16-XMODEM / CRC32 / SUM8 / XOR8） --- */
static uint16_t g_crc16_modbus[256];
static uint16_t g_crc16_xmodem[256];
static uint32_t g_crc32_ieee[256];

static void init_checksum_tables(void) {
  for (uint32_t i = 0; i < 256; i++) {
    uint16_t m = (uint16_t)i;
    for (int b = 0; b < 8; b++) m = (m & 1u) ? (uint16_t)((m >> 1) ^ 0xA001u) : (uint16_t)(m >> 1);
    g_crc16_modbus[i] = m;

    uint16_t x = (uint16_t)(i << 8);
    for (int b = 0; b < 8; b++) x = (x & 0x8000u) ? (uint16_t)((x << 1) ^ 0x1021u) : (uint16_t)(x << 1);
    g_crc16_xmodem[i] = x;

    uint32_t c = i;
    for (int b = 0; b < 8; b++) c = (c & 1u) ? ((c >> 1) ^ 0xEDB88320u) : (c >> 1);
    g_crc32_ieee[i] = c;
  }
}

static int host_checksum_compute(lua_State *L) {
  const char *profile = luaL_checkstring(L, 1);
  Bytes *b = check_bytes(L, 2);
  const unsigned char *p = b->data;
  size_t n = b->length;
  if (strcmp(profile, "crc16_modbus") == 0) {
    uint16_t crc = 0xFFFFu;
    for (size_t i = 0; i < n; i++) crc = (uint16_t)((crc >> 8) ^ g_crc16_modbus[(crc ^ p[i]) & 0xFFu]);
    lua_pushinteger(L, (lua_Integer)crc);
    return 1;
  }
  if (strcmp(profile, "crc16_xmodem") == 0) {
    uint16_t crc = 0x0000u;
    for (size_t i = 0; i < n; i++) crc = (uint16_t)((crc << 8) ^ g_crc16_xmodem[((crc >> 8) ^ p[i]) & 0xFFu]);
    lua_pushinteger(L, (lua_Integer)crc);
    return 1;
  }
  if (strcmp(profile, "crc32") == 0) {
    uint32_t crc = 0xFFFFFFFFu;
    for (size_t i = 0; i < n; i++) crc = (crc >> 8) ^ g_crc32_ieee[(crc ^ p[i]) & 0xFFu];
    lua_pushinteger(L, (lua_Integer)(crc ^ 0xFFFFFFFFu));
    return 1;
  }
  if (strcmp(profile, "sum8") == 0) {
    uint32_t s = 0;
    for (size_t i = 0; i < n; i++) s += p[i];
    lua_pushinteger(L, (lua_Integer)(s & 0xFFu));
    return 1;
  }
  if (strcmp(profile, "xor8") == 0) {
    uint8_t x = 0;
    for (size_t i = 0; i < n; i++) x ^= p[i];
    lua_pushinteger(L, (lua_Integer)x);
    return 1;
  }
  return luaL_error(L, "不支持的校验 profile");
}

/* --- 原生 ByteBuffer userdata（供 reader / channel 流式接收使用） --- */
static ByteBuffer *check_buf(lua_State *L, int index) {
  return (ByteBuffer *)luaL_checkudata(L, index, BUF_TYPE);
}

static int buf_gc(lua_State *L) {
  ByteBuffer *buf = check_buf(L, 1);
  free(buf->data);
  buf->data = NULL;
  buf->cap = buf->head = buf->tail = 0;
  return 0;
}

static int buf_new(lua_State *L) {
  lua_Integer max_bytes = luaL_checkinteger(L, 1);
  if (max_bytes < 1 || (size_t)max_bytes > MAX_BYTES_LEN) {
    return luaL_error(L, "ByteBuffer 上限无效");
  }
  ByteBuffer *buf = (ByteBuffer *)lua_newuserdatauv(L, sizeof(ByteBuffer), 0);
  buf->data = NULL;
  buf->cap = 0;
  buf->head = 0;
  buf->tail = 0;
  buf->max_bytes = (size_t)max_bytes;
  luaL_setmetatable(L, BUF_TYPE);
  return 1;
}

static int buf_len(lua_State *L) {
  ByteBuffer *buf = check_buf(L, 1);
  lua_pushinteger(L, (lua_Integer)(buf->tail - buf->head));
  return 1;
}

static int buf_append(lua_State *L) {
  ByteBuffer *buf = check_buf(L, 1);
  Bytes *src = check_bytes(L, 2);
  size_t cur = buf->tail - buf->head;
  if (src->length > buf->max_bytes - cur) {
    lua_pushboolean(L, 0);
    return 1;
  }
  if (src->length == 0) {
    lua_pushboolean(L, 1);
    return 1;
  }
  if (buf->tail + src->length > buf->cap) {
    if (buf->head > 0) {
      if (cur > 0) memmove(buf->data, buf->data + buf->head, cur);
      buf->head = 0;
      buf->tail = cur;
    }
    if (buf->tail + src->length > buf->cap) {
      size_t new_cap = buf->cap ? buf->cap * 2 : 4096;
      while (new_cap < buf->tail + src->length) new_cap *= 2;
      if (new_cap > buf->max_bytes) new_cap = buf->max_bytes;
      unsigned char *next = (unsigned char *)realloc(buf->data, new_cap);
      if (!next) return luaL_error(L, "ByteBuffer 内存不足");
      buf->data = next;
      buf->cap = new_cap;
    }
  }
  memcpy(buf->data + buf->tail, src->data, src->length);
  buf->tail += src->length;
  lua_pushboolean(L, 1);
  return 1;
}

static int buf_take(lua_State *L) {
  ByteBuffer *buf = check_buf(L, 1);
  lua_Integer n = luaL_checkinteger(L, 2);
  size_t cur = buf->tail - buf->head;
  if (n < 0 || (size_t)n > cur) return luaL_error(L, "ByteBuffer 读取越界");
  Bytes *out = push_bytes_uninit(L, (size_t)n);
  if (n > 0) memcpy(out->data, buf->data + buf->head, (size_t)n);
  buf->head += (size_t)n;
  if (buf->head == buf->tail) buf->head = buf->tail = 0;
  return 1;
}

static int buf_slice_take(lua_State *L) {
  ByteBuffer *buf = check_buf(L, 1);
  lua_Integer skip = luaL_checkinteger(L, 2);
  lua_Integer take = luaL_checkinteger(L, 3);
  lua_Integer consume = luaL_checkinteger(L, 4);
  size_t cur = buf->tail - buf->head;
  if (skip < 0 || take < 0 || consume < 0 ||
      (size_t)skip + (size_t)take > cur || (size_t)consume > cur) {
    return luaL_error(L, "ByteBuffer 切片越界");
  }
  Bytes *out = push_bytes_uninit(L, (size_t)take);
  if (take > 0) memcpy(out->data, buf->data + buf->head + skip, (size_t)take);
  buf->head += (size_t)consume;
  if (buf->head == buf->tail) buf->head = buf->tail = 0;
  return 1;
}

static int buf_peek_bytes(lua_State *L) {
  ByteBuffer *buf = check_buf(L, 1);
  size_t cur = buf->tail - buf->head;
  Bytes *out = push_bytes_uninit(L, cur);
  if (cur > 0) memcpy(out->data, buf->data + buf->head, cur);
  return 1;
}

static int buf_peek_uint(lua_State *L) {
  ByteBuffer *buf = check_buf(L, 1);
  lua_Integer offset = luaL_checkinteger(L, 2);
  lua_Integer width = luaL_checkinteger(L, 3);
  int is_be = lua_toboolean(L, 4);
  size_t cur = buf->tail - buf->head;
  if (offset < 0 || (width != 1 && width != 2 && width != 4) ||
      (size_t)offset + (size_t)width > cur) {
    return luaL_error(L, "ByteBuffer 整数读取越界");
  }
  const unsigned char *p = buf->data + buf->head + offset;
  uint32_t v = 0;
  if (width == 1) {
    v = p[0];
  } else if (width == 2) {
    v = is_be ? (((uint32_t)p[0] << 8) | p[1]) : (((uint32_t)p[1] << 8) | p[0]);
  } else {
    v = is_be
        ? (((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | p[3])
        : (((uint32_t)p[3] << 24) | ((uint32_t)p[2] << 16) | ((uint32_t)p[1] << 8) | p[0]);
  }
  lua_pushinteger(L, (lua_Integer)v);
  return 1;
}

static int buf_find(lua_State *L) {
  ByteBuffer *buf = check_buf(L, 1);
  Bytes *sep = check_bytes(L, 2);
  size_t cur = buf->tail - buf->head;
  if (sep->length == 0 || sep->length > cur) {
    lua_pushnil(L);
    return 1;
  }
  const unsigned char *hay = buf->data + buf->head;
  const unsigned char *needle = sep->data;
  size_t limit = cur - sep->length;
  for (size_t i = 0; i <= limit; i++) {
    if (hay[i] == needle[0] &&
        (sep->length == 1 || memcmp(hay + i, needle, sep->length) == 0)) {
      lua_pushinteger(L, (lua_Integer)i);
      return 1;
    }
  }
  lua_pushnil(L);
  return 1;
}

static int buf_discard(lua_State *L) {
  ByteBuffer *buf = check_buf(L, 1);
  lua_Integer n = luaL_checkinteger(L, 2);
  size_t cur = buf->tail - buf->head;
  if (n < 0 || (size_t)n > cur) return luaL_error(L, "ByteBuffer 丢弃越界");
  buf->head += (size_t)n;
  if (buf->head == buf->tail) buf->head = buf->tail = 0;
  return 0;
}

static int buf_clear(lua_State *L) {
  ByteBuffer *buf = check_buf(L, 1);
  buf->head = buf->tail = 0;
  return 0;
}

/* --- 二进制长度前缀帧 IPC --- */
static void put_u32_le(unsigned char *dst, uint32_t v) {
  dst[0] = (unsigned char)(v & 0xFFu);
  dst[1] = (unsigned char)((v >> 8) & 0xFFu);
  dst[2] = (unsigned char)((v >> 16) & 0xFFu);
  dst[3] = (unsigned char)((v >> 24) & 0xFFu);
}

static uint32_t get_u32_le(const unsigned char *src) {
  return (uint32_t)src[0] | ((uint32_t)src[1] << 8) |
         ((uint32_t)src[2] << 16) | ((uint32_t)src[3] << 24);
}

static int read_exact(FILE *fp, unsigned char *buf, size_t len) {
  size_t got = 0;
  while (got < len) {
    size_t n = fread(buf + got, 1, len - got, fp);
    if (n == 0) return 0;
    got += n;
  }
  return 1;
}

static int write_exact(FILE *fp, const unsigned char *buf, size_t len) {
  size_t sent = 0;
  while (sent < len) {
    size_t n = fwrite(buf + sent, 1, len - sent, fp);
    if (n == 0) return 0;
    sent += n;
  }
  return 1;
}

/* __host_ipc_send(type, id, header_or_payload_str [, optional_bytes_ud]) */
static int host_ipc_send(lua_State *L) {
  lua_Integer ftype = luaL_checkinteger(L, 1);
  lua_Integer fid = luaL_checkinteger(L, 2);
  size_t hlen = 0;
  const unsigned char *hdata = NULL;
  if (!lua_isnoneornil(L, 3)) {
    hdata = (const unsigned char *)luaL_checklstring(L, 3, &hlen);
  }
  size_t blen = 0;
  const unsigned char *bdata = NULL;
  if (!lua_isnoneornil(L, 4)) {
    Bytes *b = check_bytes(L, 4);
    bdata = b->data;
    blen = b->length;
  }
  size_t payload_len = 5 + hlen + blen;
  if (payload_len > MAX_IPC_FRAME) {
    return luaL_error(L, "IPC 发送帧超限");
  }
  unsigned char prefix[9];
  put_u32_le(prefix, (uint32_t)payload_len);
  prefix[4] = (unsigned char)(ftype & 0xFF);
  put_u32_le(prefix + 5, (uint32_t)fid);
  if (!write_exact(stdout, prefix, 9) ||
      (hlen > 0 && !write_exact(stdout, hdata, hlen)) ||
      (blen > 0 && !write_exact(stdout, bdata, blen)) ||
      fflush(stdout) != 0) {
    return luaL_error(L, "IPC 写入失败");
  }
  return 0;
}

/* __host_ipc_recv() -> type, id, body [, bytes_ud]  (EOF returns nil) */
static int host_ipc_recv(lua_State *L) {
  unsigned char prefix[9];
  if (!read_exact(stdin, prefix, 9)) {
    lua_pushnil(L);
    return 1;
  }
  uint32_t payload_len = get_u32_le(prefix);
  if (payload_len < 5 || payload_len > MAX_IPC_FRAME) {
    return luaL_error(L, "IPC 接收帧长度无效");
  }
  uint8_t ftype = prefix[4];
  uint32_t fid = get_u32_le(prefix + 5);
  size_t body_len = (size_t)payload_len - 5;

  if (ftype == FRAME_BYTES_RESP) {
    Bytes *out = push_bytes_uninit(L, body_len);
    if (body_len > 0 && !read_exact(stdin, out->data, body_len)) {
      return luaL_error(L, "IPC 接收帧意外截断");
    }
    lua_pushinteger(L, (lua_Integer)ftype);
    lua_pushinteger(L, (lua_Integer)fid);
    lua_pushvalue(L, -3);
    lua_remove(L, -4);
    return 3;
  }

  if (ftype == FRAME_RECV_RESP) {
    if (body_len < 4) return luaL_error(L, "IPC 接收包头截断");
    unsigned char mlen_buf[4];
    if (!read_exact(stdin, mlen_buf, 4)) return luaL_error(L, "IPC 接收帧意外截断");
    uint32_t meta_len = get_u32_le(mlen_buf);
    if (meta_len > body_len - 4) return luaL_error(L, "IPC 接收包元信息越界");
    size_t raw_len = body_len - 4 - meta_len;

    luaL_Buffer mbuf;
    char *mptr = luaL_buffinitsize(L, &mbuf, meta_len);
    if (meta_len > 0 && !read_exact(stdin, (unsigned char *)mptr, meta_len)) {
      return luaL_error(L, "IPC 接收帧意外截断");
    }
    luaL_pushresultsize(&mbuf, meta_len);

    Bytes *raw = push_bytes_uninit(L, raw_len);
    if (raw_len > 0 && !read_exact(stdin, raw->data, raw_len)) {
      return luaL_error(L, "IPC 接收帧意外截断");
    }
    lua_pushinteger(L, (lua_Integer)ftype);
    lua_pushinteger(L, (lua_Integer)fid);
    lua_pushvalue(L, -4); /* meta json string */
    lua_pushvalue(L, -4); /* raw Bytes */
    lua_remove(L, -6);
    lua_remove(L, -5);
    return 4;
  }

  luaL_Buffer sbuf;
  char *sptr = luaL_buffinitsize(L, &sbuf, body_len);
  if (body_len > 0 && !read_exact(stdin, (unsigned char *)sptr, body_len)) {
    return luaL_error(L, "IPC 接收帧意外截断");
  }
  luaL_pushresultsize(&sbuf, body_len);
  lua_pushinteger(L, (lua_Integer)ftype);
  lua_pushinteger(L, (lua_Integer)fid);
  lua_pushvalue(L, -3);
  lua_remove(L, -4);
  return 3;
}

static int run_sdk(FILE *file, const char *mode) {
  init_clock();
  init_checksum_tables();
  MemoryBudget budget = {0, 128 * 1024 * 1024};
  lua_State *L = lua_newstate(budget_alloc, &budget);
  if (!L) return 2;
  luaL_openlibs(L);

  luaL_newmetatable(L, BYTES_TYPE);
  lua_pushcfunction(L, bytes_len); lua_setfield(L, -2, "__len");
  lua_pushcfunction(L, bytes_tostring); lua_setfield(L, -2, "__tostring");
  lua_pushliteral(L, "Bytes"); lua_setfield(L, -2, "__metatable");
  lua_pop(L, 1);

  luaL_newmetatable(L, BUF_TYPE);
  lua_pushcfunction(L, buf_gc); lua_setfield(L, -2, "__gc");
  lua_pushcfunction(L, buf_len); lua_setfield(L, -2, "__len");
  lua_newtable(L);
  lua_pushcfunction(L, buf_len); lua_setfield(L, -2, "len");
  lua_pushcfunction(L, buf_append); lua_setfield(L, -2, "append");
  lua_pushcfunction(L, buf_take); lua_setfield(L, -2, "take");
  lua_pushcfunction(L, buf_slice_take); lua_setfield(L, -2, "slice_take");
  lua_pushcfunction(L, buf_peek_bytes); lua_setfield(L, -2, "peek_bytes");
  lua_pushcfunction(L, buf_peek_uint); lua_setfield(L, -2, "peek_uint");
  lua_pushcfunction(L, buf_find); lua_setfield(L, -2, "find");
  lua_pushcfunction(L, buf_discard); lua_setfield(L, -2, "discard");
  lua_pushcfunction(L, buf_clear); lua_setfield(L, -2, "clear");
  lua_setfield(L, -2, "__index");
  lua_pop(L, 1);

  lua_pushcfunction(L, bytes_new); lua_setglobal(L, "__host_bytes_new");
  lua_pushcfunction(L, bytes_raw); lua_setglobal(L, "__host_bytes_raw");
  lua_pushcfunction(L, bytes_is); lua_setglobal(L, "__host_bytes_is");
  lua_pushcfunction(L, bytes_methods); lua_setglobal(L, "__host_bytes_methods");
  lua_pushcfunction(L, bytes_equals); lua_setglobal(L, "__host_bytes_equals");
  lua_pushcfunction(L, bytes_slice); lua_setglobal(L, "__host_bytes_slice");
  lua_pushcfunction(L, bytes_concat); lua_setglobal(L, "__host_bytes_concat");
  lua_pushcfunction(L, bytes_from_hex); lua_setglobal(L, "__host_bytes_from_hex");
  lua_pushcfunction(L, bytes_to_hex); lua_setglobal(L, "__host_bytes_to_hex");
  lua_pushcfunction(L, bytes_from_base64); lua_setglobal(L, "__host_bytes_from_base64");
  lua_pushcfunction(L, bytes_to_base64); lua_setglobal(L, "__host_bytes_to_base64");
  lua_pushcfunction(L, host_checksum_compute); lua_setglobal(L, "__host_checksum");
  lua_pushcfunction(L, host_time_now); lua_setglobal(L, "__host_time_now");
  lua_pushcfunction(L, buf_new); lua_setglobal(L, "__host_buf_new");
  lua_pushcfunction(L, host_ipc_send); lua_setglobal(L, "__host_ipc_send");
  lua_pushcfunction(L, host_ipc_recv); lua_setglobal(L, "__host_ipc_recv");
  lua_pushstring(L, mode); lua_setglobal(L, "__host_mode");

  fseek(file, 0, SEEK_END);
  long length = ftell(file);
  rewind(file);
  if (length < 0 || length > 2 * 1024 * 1024) { lua_close(L); return 2; }
  char *source = (char *)malloc((size_t)length + 1);
  if (!source) { lua_close(L); return 2; }
  size_t read = fread(source, 1, (size_t)length, file);
  int status = luaL_loadbufferx(L, source, read, "@host_sdk.lua", "t");
  free(source);
  if (status == LUA_OK) status = lua_pcall(L, 0, 0, 0);
  if (status != LUA_OK) fprintf(stderr, "%s\n", lua_tostring(L, -1));
  lua_close(L);
  return status == LUA_OK ? 0 : 1;
}

#ifdef _WIN32
int wmain(int argc, wchar_t **argv) {
  if (argc < 2) return 2;
  _setmode(_fileno(stdin), _O_BINARY);
  _setmode(_fileno(stdout), _O_BINARY);
  FILE *file = _wfopen(argv[1], L"rb");
  if (!file) return 2;
  const char *mode = "run";
  if (argc > 2) {
    if (wcscmp(argv[2], L"--check-server") == 0) mode = "check_server";
    else if (wcscmp(argv[2], L"--check") == 0) mode = "check";
    else if (wcscmp(argv[2], L"--run-general") == 0) mode = "run_general";
  }
  int result = run_sdk(file, mode);
  fclose(file);
  return result;
}
#else
int main(int argc, char **argv) {
  if (argc < 2) return 2;
  FILE *file = fopen(argv[1], "rb");
  if (!file) return 2;
  const char *mode = "run";
  if (argc > 2) {
    if (strcmp(argv[2], "--check-server") == 0) mode = "check_server";
    else if (strcmp(argv[2], "--check") == 0) mode = "check";
    else if (strcmp(argv[2], "--run-general") == 0) mode = "run_general";
  }
  int result = run_sdk(file, mode);
  fclose(file);
  return result;
}
#endif
