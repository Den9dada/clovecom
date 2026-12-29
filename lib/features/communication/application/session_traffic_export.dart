import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'session_traffic_stats.dart';

/// 流量统计导出格式。
enum TrafficExportFormat {
  html('交互式图表报告 (.html)', 'html', 'HTML 网页'),
  png('图表高清图片 (.png)', 'png', 'PNG 图片'),
  csv('原始采样数据 (.csv)', 'csv', 'CSV 表格');

  const TrafficExportFormat(this.label, this.extension, this.filterLabel);
  final String label;
  final String extension;
  final String filterLabel;
}

/// 生成默认导出文件名（自动清洗非法路径字符）。
String suggestedTrafficExportFileName(
  String sessionLabel,
  TrafficExportFormat format, {
  DateTime? now,
}) {
  final ts = now ?? DateTime.now();
  final safeLabel = sessionLabel
      .trim()
      .replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  final prefix = safeLabel.isEmpty ? 'session' : safeLabel;
  final stamp =
      '${ts.year}'
      '${ts.month.toString().padLeft(2, '0')}'
      '${ts.day.toString().padLeft(2, '0')}-'
      '${ts.hour.toString().padLeft(2, '0')}'
      '${ts.minute.toString().padLeft(2, '0')}'
      '${ts.second.toString().padLeft(2, '0')}';
  return 'clovecom-traffic-$prefix-$stamp.${format.extension}';
}

/// 超过 24 小时跨度时 CSV 自动切换为稀疏+边沿零点模式，防止生成超大文本文件。
const int _kDenseCsvMaxSpanSec = 86400;

/// 超过此采样点数时，CSV / HTML 构建自动卸载到后台 Isolate，保证 UI 零卡顿。
const int _kIsolateExportThreshold = 2000;

/// 构建 CSV 文本（含 UTF-8 BOM 方便 Windows Excel 直接打开）。
String buildTrafficCsv(TrafficStatsSnapshot snapshot) {
  final buf = StringBuffer('\uFEFF');
  buf.writeln(
    'timestamp,epoch_sec,rx_bytes,tx_bytes,rx_packets,tx_packets,rx_bps,tx_bps',
  );
  if (snapshot.isEmpty) return buf.toString();

  final firstSec = snapshot.summary.firstEpochSec;
  final lastSec = snapshot.summary.lastEpochSec;
  final span = lastSec - firstSec + 1;
  final secs = snapshot.epochSecs;
  final rxB = snapshot.rxBytes;
  final txB = snapshot.txBytes;
  final rxP = snapshot.rxPackets;
  final txP = snapshot.txPackets;

  void writeRow(int sec, int rB, int tB, int rP, int tP) {
    final ts = DateTime.fromMillisecondsSinceEpoch(
      sec * 1000,
    ).toLocal().toIso8601String();
    buf
      ..write(ts)
      ..write(',')
      ..write(sec)
      ..write(',')
      ..write(rB)
      ..write(',')
      ..write(tB)
      ..write(',')
      ..write(rP)
      ..write(',')
      ..write(tP)
      ..write(',')
      ..write(rB)
      ..write(',')
      ..writeln(tB);
  }

  if (span <= _kDenseCsvMaxSpanSec) {
    var cursor = 0;
    for (var sec = firstSec; sec <= lastSec; sec++) {
      if (cursor < secs.length && secs[cursor] == sec) {
        writeRow(sec, rxB[cursor], txB[cursor], rxP[cursor], txP[cursor]);
        cursor++;
      } else {
        writeRow(sec, 0, 0, 0, 0);
      }
    }
  } else {
    for (var i = 0; i < secs.length; i++) {
      final sec = secs[i];
      if (i > 0) {
        final prev = secs[i - 1];
        if (sec - prev > 1) {
          writeRow(prev + 1, 0, 0, 0, 0);
          if (sec - prev > 2) {
            writeRow(sec - 1, 0, 0, 0, 0);
          }
        }
      }
      writeRow(sec, rxB[i], txB[i], rxP[i], txP[i]);
    }
  }
  return buf.toString();
}

/// 构建零外部依赖的单文件 HTML 交互式流量图表报告。
String buildTrafficHtmlReport(
  TrafficStatsSnapshot snapshot, {
  required String sessionLabel,
  required bool darkTheme,
  DateTime? exportedAt,
}) {
  final now = exportedAt ?? DateTime.now();
  final summary = snapshot.summary;
  final safeTitle = _escapeHtml(sessionLabel.isEmpty ? '通信会话' : sessionLabel);
  final exportedText = _formatLocalDateTime(now);
  final rangeText = summary.hasData
      ? '${_formatLocalDateTime(DateTime.fromMillisecondsSinceEpoch(summary.firstEpochSec * 1000))} ~ '
            '${_formatLocalDateTime(DateTime.fromMillisecondsSinceEpoch(summary.lastEpochSec * 1000))}'
      : '暂无数据';

  // 紧凑编码稀疏采样点数组，文件体积小且浏览器端 O(N) 解析极快
  final pointsBuf = StringBuffer('[');
  for (var i = 0; i < snapshot.length; i++) {
    if (i > 0) pointsBuf.write(',');
    pointsBuf
      ..write('[')
      ..write(snapshot.epochSecs[i])
      ..write(',')
      ..write(snapshot.rxBytes[i])
      ..write(',')
      ..write(snapshot.txBytes[i])
      ..write(',')
      ..write(snapshot.rxPackets[i])
      ..write(',')
      ..write(snapshot.txPackets[i])
      ..write(']');
  }
  pointsBuf.write(']');

  final payloadJson = jsonEncode({
    'firstSec': summary.firstEpochSec,
    'lastSec': summary.lastEpochSec,
    'durationSec': summary.durationSec,
    'totalRxBytes': summary.totalRxBytes,
    'totalTxBytes': summary.totalTxBytes,
    'totalRxPackets': summary.totalRxPackets,
    'totalTxPackets': summary.totalTxPackets,
    'peakRxBps': summary.peakRxBps,
    'peakTxBps': summary.peakTxBps,
    'avgRxBps': summary.avgRxBps,
    'avgTxBps': summary.avgTxBps,
  });

  final themeAttr = darkTheme ? 'dark' : 'light';
  return '''<!DOCTYPE html>
<html lang="zh-CN" data-theme="$themeAttr">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>CloveCOM 流量统计报告 - $safeTitle</title>
<style>
:root {
  --bg: #f6f7f9;
  --panel: #ffffff;
  --border: #e2e6ec;
  --text: #1b222c;
  --muted: #5f6c7b;
  --grid: rgba(27, 34, 44, 0.08);
  --rx: #107c10;
  --rx-fill: rgba(16, 124, 16, 0.14);
  --tx: #0078d4;
  --tx-fill: rgba(0, 120, 212, 0.14);
  --btn-bg: #f0f2f5;
  --btn-active: #0078d4;
  --btn-active-fg: #ffffff;
  --tooltip-bg: rgba(255, 255, 255, 0.96);
}
html[data-theme="dark"] {
  --bg: #181a1f;
  --panel: #20232a;
  --border: #313640;
  --text: #eef1f6;
  --muted: #98a2b3;
  --grid: rgba(238, 241, 246, 0.08);
  --rx: #3fb950;
  --rx-fill: rgba(63, 185, 80, 0.16);
  --tx: #4da3ff;
  --tx-fill: rgba(77, 163, 255, 0.16);
  --btn-bg: #2a2e37;
  --btn-active: #3a8ee6;
  --btn-active-fg: #ffffff;
  --tooltip-bg: rgba(32, 35, 42, 0.96);
}
* { box-sizing: border-box; }
body {
  margin: 0;
  padding: 20px;
  font-family: "Segoe UI Variable", "Segoe UI", "Microsoft YaHei UI", system-ui, sans-serif;
  background: var(--bg);
  color: var(--text);
}
.wrap { max-width: 1280px; margin: 0 auto; display: flex; flex-direction: column; gap: 14px; }
.header {
  display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 12px;
  background: var(--panel); border: 1px solid var(--border); border-radius: 10px; padding: 14px 18px;
}
.title { font-size: 16px; font-weight: 600; }
.meta { font-size: 12px; color: var(--muted); margin-top: 4px; font-family: ui-monospace, Consolas, monospace; }
.cards { display: grid; grid-template-columns: repeat(auto-fit, minmax(210px, 1fr)); gap: 10px; }
.card {
  background: var(--panel); border: 1px solid var(--border); border-radius: 10px; padding: 12px 14px;
}
.card-label { font-size: 12px; color: var(--muted); }
.card-value {
  font-size: 16px; font-weight: 600; margin-top: 6px;
  font-family: ui-monospace, Consolas, monospace;
}
.card-sub {
  font-size: 11px; color: var(--muted); margin-top: 4px;
  font-family: ui-monospace, Consolas, monospace;
}
.dual-row {
  display: flex; align-items: baseline; gap: 6px; margin-top: 4px;
  font-family: ui-monospace, Consolas, monospace; font-size: 13px; font-weight: 600;
}
.dual-tag { width: 24px; flex: 0 0 24px; font-size: 11px; }
.chart-card {
  background: var(--panel); border: 1px solid var(--border); border-radius: 10px; padding: 14px 16px;
}
.toolbar {
  display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 10px;
  margin-bottom: 12px;
}
.group { display: flex; align-items: center; gap: 6px; flex-wrap: wrap; }
button {
  border: 1px solid var(--border); background: var(--btn-bg); color: var(--text);
  border-radius: 6px; padding: 5px 10px; font-size: 12px; cursor: pointer;
}
button.active { background: var(--btn-active); color: var(--btn-active-fg); border-color: transparent; }
.legend-btn { display: inline-flex; align-items: center; gap: 6px; }
.legend-btn.off { opacity: 0.45; }
.dot { width: 8px; height: 8px; border-radius: 50%; display: inline-block; }
.canvas-box { position: relative; width: 100%; height: 420px; }
canvas { width: 100%; height: 100%; display: block; cursor: crosshair; }
.tip {
  position: absolute; pointer-events: none; display: none; min-width: 190px;
  background: var(--tooltip-bg); border: 1px solid var(--border); border-radius: 8px;
  padding: 8px 10px; font-size: 12px; font-family: ui-monospace, Consolas, monospace;
  box-shadow: 0 6px 20px rgba(0,0,0,0.18);
}
.hint { font-size: 11px; color: var(--muted); margin-top: 8px; }
</style>
</head>
<body>
<div class="wrap">
  <div class="header">
    <div>
      <div class="title">CloveCOM 流量统计报告 · $safeTitle</div>
      <div class="meta">统计范围：$rangeText &nbsp;|&nbsp; 导出时间：$exportedText</div>
    </div>
    <div class="group">
      <button id="themeBtn" type="button">切换明/暗主题</button>
    </div>
  </div>
  <div class="cards" id="cards"></div>
  <div class="chart-card">
    <div class="toolbar">
      <div class="group" id="rangeGroup">
        <button data-span="60" type="button">1m</button>
        <button data-span="300" type="button">5m</button>
        <button data-span="900" type="button">15m</button>
        <button data-span="0" class="active" type="button">全部</button>
      </div>
      <div class="group">
        <button id="toggleRx" class="legend-btn" type="button"><span class="dot" style="background:var(--rx)"></span>RX 接收</button>
        <button id="toggleTx" class="legend-btn" type="button"><span class="dot" style="background:var(--tx)"></span>TX 发送</button>
        <button id="autoScaleBtn" class="active" type="button">自动缩放</button>
      </div>
    </div>
    <div class="canvas-box">
      <canvas id="chart"></canvas>
      <div class="tip" id="tip"></div>
    </div>
    <div class="hint">操作提示：鼠标悬停查看精确秒级数据，滚轮缩放横轴时间，Ctrl+滚轮缩放纵轴量程，左键横向拖拽平移。</div>
  </div>
</div>
<script>
const SUMMARY = $payloadJson;
const POINTS = $pointsBuf;
const fmtBytes = (b) => {
  if (b >= 1099511627776) return (b / 1099511627776).toFixed(2) + ' TB';
  if (b >= 1073741824) return (b / 1073741824).toFixed(2) + ' GB';
  if (b >= 1048576) return (b / 1048576).toFixed(2) + ' MB';
  if (b >= 1024) return (b / 1024).toFixed(1) + ' KB';
  return b + ' B';
};
const fmtRate = (bps) => {
  if (bps <= 0) return '0 B/s';
  if (bps >= 1073741824) return (bps / 1073741824).toFixed(2) + ' GB/s';
  if (bps >= 1048576) return (bps / 1048576).toFixed(2) + ' MB/s';
  if (bps >= 1024) return (bps / 1024).toFixed(1) + ' KB/s';
  return Math.round(bps) + ' B/s';
};
const fmtTime = (sec) => {
  const d = new Date(sec * 1000);
  const p = (n) => String(n).padStart(2, '0');
  return p(d.getHours()) + ':' + p(d.getMinutes()) + ':' + p(d.getSeconds());
};
document.getElementById('cards').innerHTML = [
  '<div class="card"><div class="card-label">累计接收 (RX)</div><div class="card-value" style="color:var(--rx)">' + fmtBytes(SUMMARY.totalRxBytes) + '</div><div class="card-sub">' + SUMMARY.totalRxPackets + ' 帧</div></div>',
  '<div class="card"><div class="card-label">累计发送 (TX)</div><div class="card-value" style="color:var(--tx)">' + fmtBytes(SUMMARY.totalTxBytes) + '</div><div class="card-sub">' + SUMMARY.totalTxPackets + ' 帧</div></div>',
  '<div class="card"><div class="card-label">峰值速率</div><div class="dual-row"><span class="dual-tag" style="color:var(--rx)">RX</span><span>' + fmtRate(SUMMARY.peakRxBps) + '</span></div><div class="dual-row"><span class="dual-tag" style="color:var(--tx)">TX</span><span>' + fmtRate(SUMMARY.peakTxBps) + '</span></div></div>',
  '<div class="card"><div class="card-label">平均速率 (' + SUMMARY.durationSec + 's)</div><div class="dual-row"><span class="dual-tag" style="color:var(--rx)">RX</span><span>' + fmtRate(SUMMARY.avgRxBps) + '</span></div><div class="dual-row"><span class="dual-tag" style="color:var(--tx)">TX</span><span>' + fmtRate(SUMMARY.avgTxBps) + '</span></div></div>'
].join('');

let showRx = true, showTx = true, autoScaleY = true, yMax = 10;
let viewStart = SUMMARY.firstSec;
let viewEnd = Math.max(SUMMARY.firstSec + 1, SUMMARY.lastSec);
let hoverX = null;
let dragging = false, dragStartX = 0, dragOrigStart = 0, dragOrigEnd = 0;

const canvas = document.getElementById('chart');
const ctx = canvas.getContext('2d');
const tip = document.getElementById('tip');
const PAD = { l: 74, r: 18, t: 16, b: 30 };

function niceTimeStep(span, maxTicks) {
  const steps = [1,2,5,10,15,30,60,120,300,600,900,1800,3600,7200,14400,28800,43200,86400];
  const raw = span / Math.max(1, maxTicks);
  for (const s of steps) { if (s >= raw) return s; }
  return steps[steps.length - 1];
}

function lowerBound(sec) {
  let lo = 0, hi = POINTS.length;
  while (lo < hi) {
    const mid = (lo + hi) >> 1;
    if (POINTS[mid][0] < sec) lo = mid + 1; else hi = mid;
  }
  return lo;
}

function sampleViewport(startSec, endSec, maxPts) {
  const span = Math.max(1, endSec - startSec + 1);
  const n = Math.min(span, maxPts);
  const out = new Array(n);
  let cur = lowerBound(startSec);
  for (let i = 0; i < n; i++) {
    const bs = startSec + Math.floor((i * span) / n);
    const be = Math.max(bs, startSec + Math.floor(((i + 1) * span) / n) - 1);
    let pr = 0, pt = 0, sr = 0, st = 0, rp = 0, tp = 0;
    while (cur < POINTS.length && POINTS[cur][0] <= be) {
      const p = POINTS[cur++];
      if (p[1] > pr) pr = p[1];
      if (p[2] > pt) pt = p[2];
      sr += p[1]; st += p[2]; rp += p[3]; tp += p[4];
    }
    out[i] = { bs, be, pr, pt, sr, st, rp, tp };
  }
  return out;
}

function niceMax(v) {
  if (v <= 10) return 10;
  const exp = Math.pow(10, Math.floor(Math.log10(v)));
  const f = v / exp;
  const m = f <= 1.2 ? 1.2 : f <= 2 ? 2 : f <= 2.5 ? 2.5 : f <= 5 ? 5 : 10;
  return m * exp;
}

let lastSamples = [];
function draw() {
  const dpr = window.devicePixelRatio || 1;
  const w = canvas.clientWidth, h = canvas.clientHeight;
  if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
    canvas.width = Math.round(w * dpr);
    canvas.height = Math.round(h * dpr);
  }
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, w, h);
  const st = getComputedStyle(document.documentElement);
  const gridColor = st.getPropertyValue('--grid');
  const muted = st.getPropertyValue('--muted');
  const rxColor = st.getPropertyValue('--rx');
  const rxFill = st.getPropertyValue('--rx-fill');
  const txColor = st.getPropertyValue('--tx');
  const txFill = st.getPropertyValue('--tx-fill');

  const pw = Math.max(10, w - PAD.l - PAD.r);
  const ph = Math.max(10, h - PAD.t - PAD.b);
  if (!POINTS.length) {
    ctx.fillStyle = muted; ctx.font = '13px sans-serif'; ctx.textAlign = 'center';
    ctx.fillText('暂无流量数据', w / 2, h / 2);
    return;
  }
  const s0 = Math.max(SUMMARY.firstSec, Math.floor(viewStart) - 1);
  const s1 = Math.max(s0, Math.ceil(viewEnd) + 1);
  const samples = sampleViewport(s0, s1, Math.min(480, Math.max(80, Math.floor(pw / 2))));
  lastSamples = samples;
  if (autoScaleY || yMax <= 0) {
    let peak = 0;
    for (const s of samples) {
      if (s.be < viewStart || s.bs > viewEnd) continue;
      if (showRx && s.pr > peak) peak = s.pr;
      if (showTx && s.pt > peak) peak = s.pt;
    }
    yMax = niceMax(peak);
  }
  const span = Math.max(1e-6, viewEnd - viewStart);
  const timeToX = (sec) => PAD.l + ((sec - viewStart) / span) * pw;

  ctx.strokeStyle = gridColor; ctx.lineWidth = 1;
  ctx.fillStyle = muted; ctx.font = '11px ui-monospace, Consolas, monospace';
  for (let i = 0; i <= 4; i++) {
    const y = PAD.t + (ph * i) / 4;
    ctx.beginPath(); ctx.moveTo(PAD.l, y); ctx.lineTo(PAD.l + pw, y); ctx.stroke();
    ctx.textAlign = 'right'; ctx.textBaseline = 'middle';
    ctx.fillText(fmtRate(yMax * (1 - i / 4)), PAD.l - 8, y);
  }
  const step = niceTimeStep(span, Math.min(8, Math.max(2, Math.floor(pw / 100))));
  const firstTick = Math.ceil(viewStart / step) * step;
  let lastRight = -1e9;
  for (let sec = firstTick; sec <= viewEnd + 1e-6; sec += step) {
    const x = timeToX(sec);
    if (x < PAD.l - 0.5 || x > PAD.l + pw + 0.5) continue;
    ctx.beginPath(); ctx.moveTo(x, PAD.t); ctx.lineTo(x, PAD.t + ph); ctx.stroke();
    const label = fmtTime(sec);
    const tw = ctx.measureText(label).width;
    const dx = Math.min(PAD.l + pw - tw, Math.max(PAD.l, x - tw / 2));
    if (dx >= lastRight + 8) {
      ctx.textAlign = 'left'; ctx.textBaseline = 'top';
      ctx.fillText(label, dx, PAD.t + ph + 8);
      lastRight = dx + tw;
    }
  }

  function plot(getVal, stroke, fill) {
    if (!samples.length) return;
    ctx.beginPath();
    let firstX = PAD.l, lastX = PAD.l;
    for (let i = 0; i < samples.length; i++) {
      const x = timeToX((samples[i].bs + samples[i].be) * 0.5);
      const y = PAD.t + ph * (1 - Math.max(0, getVal(samples[i]) / yMax));
      if (i === 0) { firstX = x; ctx.moveTo(x, y); } else ctx.lineTo(x, y);
      lastX = x;
    }
    ctx.strokeStyle = stroke; ctx.lineWidth = 1.75; ctx.stroke();
    ctx.lineTo(lastX, PAD.t + ph);
    ctx.lineTo(firstX, PAD.t + ph);
    ctx.closePath();
    ctx.fillStyle = fill; ctx.fill();
  }
  ctx.save();
  ctx.beginPath();
  ctx.rect(PAD.l, PAD.t, pw, ph);
  ctx.clip();
  if (showRx) plot((s) => s.pr, rxColor, rxFill);
  if (showTx) plot((s) => s.pt, txColor, txFill);
  ctx.restore();

  if (hoverX !== null && hoverX >= PAD.l && hoverX <= PAD.l + pw && samples.length) {
    const ratio = (hoverX - PAD.l) / pw;
    const hoverSec = viewStart + span * ratio;
    let best = samples[0], bestDist = Infinity;
    for (const s of samples) {
      const d = Math.abs((s.bs + s.be) * 0.5 - hoverSec);
      if (d < bestDist) { bestDist = d; best = s; }
    }
    const item = best;
    const x = Math.min(PAD.l + pw, Math.max(PAD.l, timeToX((item.bs + item.be) * 0.5)));
    ctx.strokeStyle = muted; ctx.setLineDash([4, 4]);
    ctx.beginPath(); ctx.moveTo(x, PAD.t); ctx.lineTo(x, PAD.t + ph); ctx.stroke();
    ctx.setLineDash([]);
    const label = item.bs === item.be ? fmtTime(item.bs) : fmtTime(item.bs) + ' - ' + fmtTime(item.be);
    tip.style.display = 'block';
    tip.innerHTML =
      '<div style="font-weight:600;margin-bottom:4px">' + label + '</div>' +
      (showRx ? '<div style="color:var(--rx)">RX: ' + fmtRate(item.pr) + ' (' + fmtBytes(item.sr) + ', ' + item.rp + ' 帧)</div>' : '') +
      (showTx ? '<div style="color:var(--tx)">TX: ' + fmtRate(item.pt) + ' (' + fmtBytes(item.st) + ', ' + item.tp + ' 帧)</div>' : '');
    const left = x + 14 + 210 > w ? Math.max(8, x - 210) : x + 14;
    tip.style.left = left + 'px';
    tip.style.top = (PAD.t + 8) + 'px';
  } else {
    tip.style.display = 'none';
  }
}

document.getElementById('rangeGroup').addEventListener('click', (e) => {
  const btn = e.target.closest('button[data-span]');
  if (!btn) return;
  document.querySelectorAll('#rangeGroup button').forEach((b) => b.classList.remove('active'));
  btn.classList.add('active');
  const span = Number(btn.dataset.span);
  const fullEnd = Math.max(SUMMARY.firstSec + 1, SUMMARY.lastSec);
  if (span === 0) {
    viewStart = SUMMARY.firstSec; viewEnd = fullEnd;
  } else {
    viewEnd = fullEnd; viewStart = Math.max(SUMMARY.firstSec, fullEnd - span + 1);
  }
  draw();
});
document.getElementById('toggleRx').addEventListener('click', (e) => {
  showRx = !showRx; e.currentTarget.classList.toggle('off', !showRx); draw();
});
document.getElementById('toggleTx').addEventListener('click', (e) => {
  showTx = !showTx; e.currentTarget.classList.toggle('off', !showTx); draw();
});
document.getElementById('autoScaleBtn').addEventListener('click', (e) => {
  autoScaleY = !autoScaleY; e.currentTarget.classList.toggle('active', autoScaleY); draw();
});
document.getElementById('themeBtn').addEventListener('click', () => {
  const cur = document.documentElement.getAttribute('data-theme');
  document.documentElement.setAttribute('data-theme', cur === 'dark' ? 'light' : 'dark');
  draw();
});
canvas.addEventListener('mousemove', (e) => {
  const rect = canvas.getBoundingClientRect();
  const x = e.clientX - rect.left;
  if (dragging) {
    const pw = Math.max(10, rect.width - PAD.l - PAD.r);
    const span = dragOrigEnd - dragOrigStart;
    const deltaSec = -((x - dragStartX) / pw) * span;
    const minS = SUMMARY.firstSec, maxE = Math.max(SUMMARY.firstSec + 1, SUMMARY.lastSec);
    let ns = dragOrigStart + deltaSec, ne = dragOrigEnd + deltaSec;
    if (ns < minS) { ne += minS - ns; ns = minS; }
    if (ne > maxE) { ns -= ne - maxE; ne = maxE; }
    viewStart = Math.max(minS, ns); viewEnd = Math.min(maxE, ne);
  }
  hoverX = x;
  draw();
});
canvas.addEventListener('mousedown', (e) => {
  const rect = canvas.getBoundingClientRect();
  dragging = true; dragStartX = e.clientX - rect.left;
  dragOrigStart = viewStart; dragOrigEnd = viewEnd;
});
window.addEventListener('mouseup', () => { dragging = false; });
canvas.addEventListener('mouseleave', () => { hoverX = null; draw(); });
canvas.addEventListener('wheel', (e) => {
  e.preventDefault();
  const dy = Math.max(-240, Math.min(240, e.deltaY));
  if (dy === 0) return;
  const factor = Math.pow(1.0018, dy);
  if (e.ctrlKey) {
    autoScaleY = false;
    document.getElementById('autoScaleBtn').classList.remove('active');
    yMax = Math.max(10, Math.min(1e11, yMax * factor));
    draw();
    return;
  }
  const rect = canvas.getBoundingClientRect();
  const pw = Math.max(10, rect.width - PAD.l - PAD.r);
  const ratio = Math.min(1, Math.max(0, (e.clientX - rect.left - PAD.l) / pw));
  const fullMin = SUMMARY.firstSec, fullMax = Math.max(SUMMARY.firstSec + 1, SUMMARY.lastSec);
  const totalSpan = Math.max(1, fullMax - fullMin);
  const minSpan = Math.min(10, totalSpan);
  const span = Math.max(minSpan, Math.min(totalSpan, viewEnd - viewStart));
  const nextSpan = Math.max(minSpan, Math.min(totalSpan, span * factor));
  const anchor = viewStart + span * ratio;
  let ns = anchor - nextSpan * ratio, ne = ns + nextSpan;
  if (ns < fullMin) { ns = fullMin; ne = fullMin + nextSpan; }
  if (ne > fullMax) { ne = fullMax; ns = Math.max(fullMin, fullMax - nextSpan); }
  viewStart = ns; viewEnd = ne;
  draw();
}, { passive: false });
window.addEventListener('resize', draw);
draw();
</script>
</body>
</html>''';
}

/// 顶层函数供 `Isolate.run` 调用：生成并写入 CSV 文件。
Future<int> _writeTrafficCsvIsolate(
  (TrafficStatsSnapshot snapshot, String path) args,
) async {
  final (snapshot, path) = args;
  final csv = buildTrafficCsv(snapshot);
  final bytes = utf8.encode(csv);
  await File(path).writeAsBytes(bytes, flush: true);
  return bytes.length;
}

/// 顶层函数供 `Isolate.run` 调用：生成并写入单文件 HTML 报告。
Future<int> _writeTrafficHtmlIsolate(
  (TrafficStatsSnapshot snapshot, String path, String label, bool dark, int nowMs)
  args,
) async {
  final (snapshot, path, label, dark, nowMs) = args;
  final html = buildTrafficHtmlReport(
    snapshot,
    sessionLabel: label,
    darkTheme: dark,
    exportedAt: DateTime.fromMillisecondsSinceEpoch(nowMs),
  );
  final bytes = utf8.encode(html);
  await File(path).writeAsBytes(bytes, flush: true);
  return bytes.length;
}

/// 将流量统计导出为 CSV 文件（大数据量自动卸载至后台 Isolate）。
Future<int> exportTrafficCsvFile(
  TrafficStatsSnapshot snapshot,
  File destination,
) async {
  if (snapshot.length >= _kIsolateExportThreshold) {
    return Isolate.run(() => _writeTrafficCsvIsolate((snapshot, destination.path)));
  }
  return _writeTrafficCsvIsolate((snapshot, destination.path));
}

/// 将流量统计导出为单文件交互式 HTML 报告（大数据量自动卸载至后台 Isolate）。
Future<int> exportTrafficHtmlFile(
  TrafficStatsSnapshot snapshot,
  File destination, {
  required String sessionLabel,
  required bool darkTheme,
  DateTime? exportedAt,
}) async {
  final nowMs = (exportedAt ?? DateTime.now()).millisecondsSinceEpoch;
  final payload = (snapshot, destination.path, sessionLabel, darkTheme, nowMs);
  if (snapshot.length >= _kIsolateExportThreshold) {
    return Isolate.run(() => _writeTrafficHtmlIsolate(payload));
  }
  return _writeTrafficHtmlIsolate(payload);
}

/// 将编码好的 PNG 图片字节写入目标文件。
Future<int> exportTrafficPngFile(Uint8List pngBytes, File destination) async {
  await destination.writeAsBytes(pngBytes, flush: true);
  return pngBytes.length;
}

String _escapeHtml(String raw) => raw
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

String _formatLocalDateTime(DateTime dt) {
  final local = dt.toLocal();
  String p(int v) => v.toString().padLeft(2, '0');
  return '${local.year}-${p(local.month)}-${p(local.day)} '
      '${p(local.hour)}:${p(local.minute)}:${p(local.second)}';
}
