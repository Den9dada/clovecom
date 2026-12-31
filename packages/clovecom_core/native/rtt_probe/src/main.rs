use std::fs;
use std::io::{self, BufRead, Write};
use std::sync::mpsc::{self, TryRecvError};
use std::thread;
use std::time::Duration;

use base64::{Engine as _, engine::general_purpose::STANDARD as BASE64};
use object::{Object, ObjectSymbol};
use probe_rs::flashing::{
    BinLoader, BinOptions, DownloadOptions, ElfLoader, ElfOptions, FlashProgress, HexLoader,
    ProgressEvent, ProgressOperation, download_file_with_options,
};
use probe_rs::probe::list::Lister;
use probe_rs::probe::WireProtocol;
use probe_rs::rtt::{Rtt, ScanRegion};
use probe_rs::{CoreStatus, MemoryInterface, Permissions, Session, SessionConfig};
use serde::{Deserialize, Serialize};

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct ProbeDto {
    identifier: String,
    vid: String,
    pid: String,
    serial: Option<String>,
    probe_type: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct ListProbesResp {
    ok: bool,
    probes: Vec<ProbeDto>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct ChipDto {
    manufacturer: String,
    name: String,
    core: String,
    flash_bytes: u64,
    ram_bytes: u64,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct ListChipsResp {
    ok: bool,
    chips: Vec<ChipDto>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct ChannelDto {
    index: usize,
    name: String,
    size: usize,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ClientCmd {
    id: Option<u64>,
    cmd: String,
    channel: Option<usize>,
    up_channel: Option<usize>,
    down_channel: Option<usize>,
    data: Option<String>,
    action: Option<String>,
    firmware_path: Option<String>,
    base_address: Option<String>,
    verify: Option<bool>,
}

fn emit_json(value: &serde_json::Value) {
    let mut stdout = io::stdout().lock();
    let _ = serde_json::to_writer(&mut stdout, value);
    let _ = stdout.write_all(b"\n");
    let _ = stdout.flush();
}

fn emit_error(msg: impl Into<String>) {
    emit_json(&serde_json::json!({
        "type": "error",
        "message": msg.into(),
    }));
}

fn parse_u64_addr(raw: &str) -> Option<u64> {
    let t = raw.trim();
    if t.is_empty() {
        return None;
    }
    if let Some(hex) = t.strip_prefix("0x").or_else(|| t.strip_prefix("0X")) {
        u64::from_str_radix(hex, 16).ok()
    } else {
        t.parse::<u64>().ok()
    }
}

fn find_rtt_symbol_in_elf(elf_path: &str) -> Result<u64, String> {
    let bytes = fs::read(elf_path).map_err(|e| format!("读取 ELF 文件失败（{elf_path}）：{e}"))?;
    let file = object::File::parse(&*bytes)
        .map_err(|e| format!("解析 ELF 文件失败（{elf_path}）：{e}"))?;
    if file.format() != object::BinaryFormat::Elf || file.kind() == object::ObjectKind::Relocatable {
        return Err("请选择已链接的 ELF 固件文件".into());
    }
    for sym in file.symbols() {
        if let Ok(name) = sym.name()
            && name == "_SEGGER_RTT"
            && !sym.is_undefined()
        {
            return Ok(sym.address());
        }
    }
    Err(format!("在 ELF 文件 {elf_path} 中未找到 _SEGGER_RTT 符号"))
}

fn cmd_list_probes() {
    let lister = Lister::new();
    let probes = lister
        .list_all()
        .into_iter()
        .map(|p| ProbeDto {
            identifier: p.identifier.clone(),
            vid: format!("{:04X}", p.vendor_id),
            pid: format!("{:04X}", p.product_id),
            serial: p.serial_number.clone(),
            probe_type: format!("{:?}", p.probe_type()),
        })
        .collect();
    let resp = ListProbesResp { ok: true, probes };
    if let Ok(val) = serde_json::to_value(&resp) {
        emit_json(&val);
    }
}

struct AttachArgs {
    target: String,
    interface: WireProtocol,
    speed_khz: u32,
    probe_selector: Option<String>,
    hot_attach: bool,
    cb_mode: String,
    cb_addr: Option<u64>,
    cb_size: Option<u64>,
    cb_hint: Option<u64>,
    elf_path: Option<String>,
    up_channel: usize,
    down_channel: usize,
}

fn parse_attach_args(args: &[String]) -> Result<AttachArgs, String> {
    let mut target = String::new();
    let mut interface = WireProtocol::Swd;
    let mut speed_khz: u32 = 4000;
    let mut probe_selector: Option<String> = None;
    let mut hot_attach = true;
    let mut cb_mode = "auto".to_string();
    let mut cb_addr: Option<u64> = None;
    let mut cb_size: Option<u64> = None;
    let mut cb_hint: Option<u64> = None;
    let mut elf_path: Option<String> = None;
    let mut up_channel: usize = 0;
    let mut down_channel: usize = 0;

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--target" => {
                i += 1;
                target = args.get(i).cloned().unwrap_or_default();
            }
            "--interface" => {
                i += 1;
                let v = args.get(i).map(|s| s.to_lowercase()).unwrap_or_default();
                interface = if v == "jtag" {
                    WireProtocol::Jtag
                } else {
                    WireProtocol::Swd
                };
            }
            "--speed" => {
                i += 1;
                if let Some(v) = args.get(i).and_then(|s| s.parse::<u32>().ok()) {
                    speed_khz = v;
                }
            }
            "--probe" => {
                i += 1;
                if let Some(v) = args.get(i)
                    && !v.trim().is_empty()
                {
                    probe_selector = Some(v.trim().to_string());
                }
            }
            "--hot-attach" => {
                hot_attach = true;
            }
            "--connect-under-reset" => {
                hot_attach = false;
            }
            "--cb-mode" => {
                i += 1;
                if let Some(v) = args.get(i) {
                    cb_mode = v.to_lowercase();
                }
            }
            "--cb-addr" => {
                i += 1;
                cb_addr = args.get(i).and_then(|s| parse_u64_addr(s));
            }
            "--cb-size" => {
                i += 1;
                cb_size = args.get(i).and_then(|s| parse_u64_addr(s));
            }
            "--cb-hint" => {
                i += 1;
                cb_hint = args.get(i).and_then(|s| parse_u64_addr(s));
            }
            "--elf" => {
                i += 1;
                if let Some(v) = args.get(i)
                    && !v.trim().is_empty()
                {
                    elf_path = Some(v.trim().to_string());
                }
            }
            "--up" => {
                i += 1;
                if let Some(v) = args.get(i).and_then(|s| s.parse::<usize>().ok()) {
                    up_channel = v;
                }
            }
            "--down" => {
                i += 1;
                if let Some(v) = args.get(i).and_then(|s| s.parse::<usize>().ok()) {
                    down_channel = v;
                }
            }
            _ => {}
        }
        i += 1;
    }

    if target.trim().is_empty() {
        return Err("缺少 --target 目标芯片型号".to_string());
    }

    Ok(AttachArgs {
        target,
        interface,
        speed_khz,
        probe_selector,
        hot_attach,
        cb_mode,
        cb_addr,
        cb_size,
        cb_hint,
        elf_path,
        up_channel,
        down_channel,
    })
}

fn build_scan_region(args: &AttachArgs) -> Result<ScanRegion, String> {
    match args.cb_mode.as_str() {
        "exact" => {
            let addr = args.cb_addr.ok_or("固定地址模式缺少有效的 --cb-addr")?;
            Ok(ScanRegion::Exact(addr))
        }
        "range" => {
            let start = args.cb_addr.ok_or("区间扫描模式缺少有效的 --cb-addr")?;
            let size = args.cb_size.ok_or("区间扫描模式缺少有效的 --cb-size")?;
            Ok(ScanRegion::range(start..start.saturating_add(size)))
        }
        "elf" => {
            let path = args.elf_path.as_deref().ok_or("ELF 模式缺少 --elf 路径")?;
            let addr = find_rtt_symbol_in_elf(path)?;
            Ok(ScanRegion::Exact(addr))
        }
        _ => Ok(ScanRegion::Ram),
    }
}

fn attach_rtt_with_retry(
    session: &mut Session,
    region: &ScanRegion,
    cb_hint: Option<u64>,
) -> Result<Rtt, String> {
    // 1. 快速首探：若存在上次成功锁定的控制块地址提示（auto 模式），先只读 16 字节定点校验，
    //    命中时耗时 < 5ms，避免重复全量扫描整块芯片 RAM。
    if matches!(region, ScanRegion::Ram)
        && let Some(hint_addr) = cb_hint
        && let Ok(mut core) = session.core(0)
        && let Ok(rtt) = Rtt::attach_region(&mut core, &ScanRegion::Exact(hint_addr))
    {
        return Ok(rtt);
    }

    // 2. 回退常规扫描（最多 4 次，避免大 RAM 芯片长时间阻塞 15s 超时）
    let mut last_err = String::new();
    for attempt in 0..4 {
        {
            let mut core = session
                .core(0)
                .map_err(|e| format!("获取目标 Core 0 失败：{e}"))?;
            match Rtt::attach_region(&mut core, region) {
                Ok(rtt) => return Ok(rtt),
                Err(e) => {
                    last_err = format!("{e}");
                }
            }
        }
        if attempt < 3 {
            thread::sleep(Duration::from_millis(100));
        }
    }
    Err(format!("未定位到 _SEGGER_RTT 控制块：{last_err}"))
}

/// 烧录/复位后两阶段渐进恢复决策动作（与 Dart 侧 `JlinkPostFlashRecovery` 同构）。
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum HealthAction {
    /// 无需干预，继续安静轮询。
    None,
    /// 第 1 阶段：原地重算搜索范围并重扫 `_SEGGER_RTT` 控制块。
    RescanRtt,
    /// 第 2 阶段：原地重扫仍无恢复，退出侧车触发上层 `transientTarget` 完整重连。
    ReconnectTarget,
    /// 连续 SWD/核心通信错误，主动退出释放探针由上层礼让重连。
    DisconnectTarget,
}

/// 工具无关的 probe-rs 烧录/复位后两阶段渐进恢复状态机。
///
/// - 烧录期间外部工具（Keil / OpenOCD / pyOCD 等）的 Flash Loader 会反复在 Halt/Run 间切换，
///   仅当连续 3 拍（1.5s）稳定运行且无数据时才判定烧录结束，避免中途抢占 SWD；
/// - 第 1 阶段先原地重扫控制块（ELF 模式同步重新解析符号）；
/// - 若再静默 3 拍（1.5s）仍无接收，则触发第 2 阶段退出并重建完整 `probe-rs` 会话。
struct PostFlashRecovery {
    consecutive_errors: u32,
    idle_ticks: u32,
    saw_external_interruption: bool,
    stable_run_ticks: u32,
    rescan_attempted: bool,
    post_rescan_quiet_ticks: u32,
    invalid_cb_ticks: u32,
    seen_valid_rtt: bool,
}

impl PostFlashRecovery {
    const STABLE_RUN_TICKS_FOR_RESCAN: u32 = 3;
    const POST_RESCAN_QUIET_TICKS_FOR_RECONNECT: u32 = 3;
    const CONSECUTIVE_ERRORS_FOR_DISCONNECT: u32 = 2;
    const CB_CHECK_STRIDE: u32 = 4;
    const INVALID_CB_TICKS_THRESHOLD: u32 = 2;

    fn new(initially_attached: bool) -> Self {
        Self {
            consecutive_errors: 0,
            idle_ticks: 0,
            saw_external_interruption: false,
            stable_run_ticks: 0,
            rescan_attempted: false,
            post_rescan_quiet_ticks: 0,
            invalid_cb_ticks: 0,
            seen_valid_rtt: initially_attached,
        }
    }

    fn on_rx_data(&mut self) {
        self.consecutive_errors = 0;
        self.saw_external_interruption = false;
        self.stable_run_ticks = 0;
        self.rescan_attempted = false;
        self.post_rescan_quiet_ticks = 0;
        self.invalid_cb_ticks = 0;
        self.seen_valid_rtt = true;
    }

    fn mark_external_interruption(&mut self) {
        self.saw_external_interruption = true;
        self.stable_run_ticks = 0;
        self.rescan_attempted = false;
        self.post_rescan_quiet_ticks = 0;
    }

    /// 每次 500ms 空闲探测驱动一步状态迁移。
    /// - `core_halted`: `Err(())` 表示核心/SWD 通信异常，`Ok(true)` 表示目标暂停，`Ok(false)` 表示运行；
    /// - `target_reset_detected`: ARM Cortex-M `DHCSR.S_RESET_ST` 硬件锁存复位标志，捕获任意快速复位/烧录。
    fn on_idle_tick<F>(
        &mut self,
        core_halted: Result<bool, ()>,
        target_reset_detected: bool,
        user_requested_halt: bool,
        mut is_control_block_valid: F,
    ) -> HealthAction
    where
        F: FnMut() -> bool,
    {
        self.idle_ticks = self.idle_ticks.wrapping_add(1);
        let halted = match core_halted {
            Err(()) => {
                self.consecutive_errors += 1;
                return if self.consecutive_errors >= Self::CONSECUTIVE_ERRORS_FOR_DISCONNECT {
                    HealthAction::DisconnectTarget
                } else {
                    HealthAction::None
                };
            }
            Ok(v) => v,
        };

        let recovered_from_error = self.consecutive_errors > 0;
        self.consecutive_errors = 0;

        if halted {
            if !user_requested_halt {
                self.mark_external_interruption();
            }
            return HealthAction::None;
        }

        if (recovered_from_error || target_reset_detected) && !user_requested_halt {
            self.mark_external_interruption();
            return HealthAction::None;
        }

        if self.saw_external_interruption {
            if !self.rescan_attempted {
                self.stable_run_ticks += 1;
                if self.stable_run_ticks >= Self::STABLE_RUN_TICKS_FOR_RESCAN {
                    self.rescan_attempted = true;
                    self.post_rescan_quiet_ticks = 0;
                    return HealthAction::RescanRtt;
                }
                return HealthAction::None;
            }
            self.post_rescan_quiet_ticks += 1;
            if self.post_rescan_quiet_ticks >= Self::POST_RESCAN_QUIET_TICKS_FOR_RECONNECT {
                return HealthAction::ReconnectTarget;
            }
            return HealthAction::None;
        }

        // 兜底：若快速烧录或硬件复位完美避开了 Halt 采样，每 4 拍（2s）核验控制块魔数是否仍有效。
        if self.idle_ticks % Self::CB_CHECK_STRIDE == 0 {
            if is_control_block_valid() {
                self.seen_valid_rtt = true;
                self.invalid_cb_ticks = 0;
            } else if self.seen_valid_rtt {
                self.invalid_cb_ticks += 1;
                if self.invalid_cb_ticks >= Self::INVALID_CB_TICKS_THRESHOLD {
                    self.invalid_cb_ticks = 0;
                    self.saw_external_interruption = true;
                    self.stable_run_ticks = Self::STABLE_RUN_TICKS_FOR_RESCAN;
                    self.rescan_attempted = false;
                    self.post_rescan_quiet_ticks = 0;
                }
            }
        }
        HealthAction::None
    }
}

fn is_rtt_control_block_magic_valid(core: &mut probe_rs::Core<'_>, cb_addr: u64) -> bool {
    let mut magic = [0u8; 16];
    if core.read(cb_addr, &mut magic).is_err() {
        return false;
    }
    magic.starts_with(b"SEGGER RTT")
}

/// 读取 ARM Cortex-M `DHCSR` (`0xE000_EDF0`) 的 Bit 25 (`S_RESET_ST`，硬件锁存复位标志)。
/// 任何外部烧录/硬件复位都会将该位置 1，读取后硬件自动清零，绝不漏检快速复位。
fn poll_cortex_m_sticky_reset(core: &mut probe_rs::Core<'_>) -> bool {
    const DHCSR_ADDR: u64 = 0xE000_EDF0;
    const S_RESET_ST_BIT: u32 = 1 << 25;
    core.read_word_32(DHCSR_ADDR)
        .map(|val| (val & S_RESET_ST_BIT) != 0)
        .unwrap_or(false)
}

fn find_default_flash_base(session: &Session) -> Option<u64> {
    for region in &session.target().memory_map {
        if let probe_rs::config::MemoryRegion::Nvm(nvm) = region {
            return Some(nvm.range.start);
        }
    }
    None
}

fn find_flash_region_for_addr(session: &Session, addr: u64) -> Option<(u64, u64)> {
    for region in &session.target().memory_map {
        if let probe_rs::config::MemoryRegion::Nvm(nvm) = region
            && addr >= nvm.range.start
            && addr < nvm.range.end
        {
            return Some((nvm.range.start, nvm.range.end - nvm.range.start));
        }
    }
    None
}

fn format_error_chain(err: &dyn std::error::Error) -> String {
    let mut parts = vec![err.to_string()];
    let mut current = err.source();
    while let Some(src) = current {
        let s = src.to_string();
        if !parts.last().is_some_and(|p| p == &s) {
            parts.push(s);
        }
        current = src.source();
    }
    parts.join(" -> ")
}

fn emit_flash_log(message: impl AsRef<str>) {
    emit_json(&serde_json::json!({
        "type": "flashLog",
        "message": message.as_ref(),
    }));
}

fn flash_firmware_in_session(
    session: &mut Session,
    firmware_path: &str,
    base_address: Option<u64>,
    verify: bool,
) -> Result<(), String> {
    let path = std::path::Path::new(firmware_path);
    if !path.is_file() {
        return Err(format!("固件文件不存在：{firmware_path}"));
    }
    let meta = fs::metadata(path).map_err(|e| format!("读取固件文件信息失败：{e}"))?;
    let file_name = path
        .file_name()
        .and_then(|s| s.to_str())
        .unwrap_or(firmware_path);
    let ext = path
        .extension()
        .and_then(|s| s.to_str())
        .map(|s| s.to_ascii_lowercase())
        .unwrap_or_default();
    let format_label = match ext.as_str() {
        "hex" | "ihex" => "Intel HEX",
        "bin" => "RAW BIN",
        "axf" => "ARM AXF (ELF)",
        _ => "ELF",
    };

    emit_flash_log(format!(
        "[1/5] 准备烧录：{file_name}（{} 字节，格式：{format_label}，目标芯片：{}，校验：{}）",
        meta.len(),
        session.target().name,
        if verify { "开启" } else { "关闭" },
    ));

    let mut totals = [0u64; 4];
    let mut done_arr = [0u64; 4];
    let mut last_pct = [0u64; 4];
    let mut start_times: [Option<std::time::Instant>; 4] = [None, None, None, None];

    let op_idx = |op: ProgressOperation| -> usize {
        match op {
            ProgressOperation::Fill => 0,
            ProgressOperation::Erase => 1,
            ProgressOperation::Program => 2,
            ProgressOperation::Verify => 3,
        }
    };
    let op_label = |op: ProgressOperation| -> &'static str {
        match op {
            ProgressOperation::Fill => "填充",
            ProgressOperation::Erase => "擦除 Flash",
            ProgressOperation::Program => "写入 Flash",
            ProgressOperation::Verify => "校验 Flash",
        }
    };

    let progress = FlashProgress::new(move |event| match event {
        ProgressEvent::FlashLayoutReady { flash_layout } => {
            let sectors: usize = flash_layout.iter().map(|l| l.sectors().len()).sum();
            let erase_bytes: u64 = flash_layout
                .iter()
                .flat_map(|l| l.sectors().iter())
                .map(|s| s.size())
                .sum();
            let pages: usize = flash_layout.iter().map(|l| l.pages().len()).sum();
            let prog_bytes: u64 = flash_layout
                .iter()
                .flat_map(|l| l.pages().iter())
                .map(|p| p.size() as u64)
                .sum();
            emit_flash_log(format!(
                "烧录规划完成：待擦除 {sectors} 个扇区（{erase_bytes} B），待写入 {pages} 页（{prog_bytes} B）"
            ));
        }
        ProgressEvent::AddProgressBar { operation, total } => {
            if let Some(t) = total {
                totals[op_idx(operation)] = t;
            }
        }
        ProgressEvent::Started(op) => {
            let idx = op_idx(op);
            done_arr[idx] = 0;
            last_pct[idx] = 0;
            start_times[idx] = Some(std::time::Instant::now());
            let step = match op {
                ProgressOperation::Erase => "[2/5] ",
                ProgressOperation::Program => "[3/5] ",
                _ => "",
            };
            let total = totals[idx];
            if total > 0 {
                emit_flash_log(format!("{step}开始{}（共 {total} B）…", op_label(op)));
            } else {
                emit_flash_log(format!("{step}开始{}…", op_label(op)));
            }
        }
        ProgressEvent::Progress {
            operation, size, ..
        } => {
            let idx = op_idx(operation);
            done_arr[idx] += size;
            let done_val = done_arr[idx];
            let total = totals[idx];
            if total > 0 {
                let pct = (done_val * 100 / total).min(100);
                let is_program = matches!(operation, ProgressOperation::Program);
                let step = if is_program { 20 } else { 25 };
                if pct >= last_pct[idx] + step || pct == 100 {
                    last_pct[idx] = pct;
                    let secs = start_times[idx]
                        .map(|t| t.elapsed().as_secs_f64())
                        .unwrap_or(0.0);
                    let speed_str = if secs > 0.001 && is_program {
                        format!("，速率 {:.1} KB/s", (done_val as f64 / 1024.0) / secs)
                    } else {
                        String::new()
                    };
                    emit_flash_log(format!(
                        "{}进度：{pct}%（{done_val} / {total} B{speed_str}）",
                        op_label(operation)
                    ));
                }
            }
        }
        ProgressEvent::Finished(op) => {
            let idx = op_idx(op);
            let ms = start_times[idx]
                .map(|t| t.elapsed().as_millis())
                .unwrap_or(0);
            let done_val = done_arr[idx];
            let is_program = matches!(op, ProgressOperation::Program);
            let speed_str = if ms > 0 && is_program && done_val > 0 {
                format!(
                    "，平均速率 {:.1} KB/s",
                    (done_val as f64 / 1024.0) / (ms as f64 / 1000.0)
                )
            } else {
                String::new()
            };
            emit_flash_log(format!(
                "{}完成（耗时 {ms} ms{speed_str}）",
                op_label(op)
            ));
        }
        ProgressEvent::Failed(op) => {
            emit_flash_log(format!("错误：{}失败", op_label(op)));
        }
        ProgressEvent::DiagnosticMessage { message } => {
            let trimmed = message.trim();
            if !trimmed.is_empty() {
                emit_flash_log(format!("诊断：{trimmed}"));
            }
        }
    });

    let mut opts = DownloadOptions::default();
    opts.verify = verify;
    opts.progress = progress;

    match ext.as_str() {
        "hex" | "ihex" => {
            download_file_with_options(session, path, HexLoader, opts)
                .map_err(|e| format!("HEX 固件烧录失败：{}", format_error_chain(&e)))?;
        }
        "bin" => {
            let addr = base_address
                .or_else(|| find_default_flash_base(session))
                .ok_or_else(|| "BIN 烧录缺少起始地址且无法从目标芯片自动推断 Flash 基址".to_string())?;
            emit_flash_log(format!("BIN 烧录起始地址：0x{addr:08X}"));
            if let Some((region_start, region_size)) = find_flash_region_for_addr(session, addr) {
                let end_addr = addr.saturating_add(meta.len());
                let region_end = region_start.saturating_add(region_size);
                if end_addr > region_end {
                    let msg = format!(
                        "BIN 固件大小（{} B / {:.1} KB）超出目标芯片 {} 的 Flash 容量（{} B / {:.1} KB，区间 0x{:08X}..0x{:08X}）",
                        meta.len(),
                        meta.len() as f64 / 1024.0,
                        session.target().name,
                        region_size,
                        region_size as f64 / 1024.0,
                        region_start,
                        region_end,
                    );
                    emit_flash_log(format!("错误：{msg}"));
                    return Err(msg);
                }
            }
            download_file_with_options(
                session,
                path,
                BinLoader(BinOptions {
                    base_address: Some(addr),
                    skip: 0,
                }),
                opts,
            )
            .map_err(|e| {
                format!(
                    "BIN 固件烧录失败（基址 0x{addr:08X}）：{}",
                    format_error_chain(&e)
                )
            })?;
        }
        _ => {
            download_file_with_options(session, path, ElfLoader(ElfOptions::default()), opts)
                .map_err(|e| format!("ELF/AXF 固件烧录失败：{}", format_error_chain(&e)))?;
        }
    }

    if verify {
        emit_flash_log("固件校验通过");
    }
    emit_flash_log("[4/5] 复位 Core 0 并恢复运行…");
    let mut core = session
        .core(0)
        .map_err(|e| format!("烧录完成但复位 Core 0 失败：{e}"))?;
    core.reset()
        .map_err(|e| format!("烧录完成但芯片复位失败：{e}"))?;
    Ok(())
}

struct ProbeIdentity {
    vendor_id: u16,
    product_id: u16,
    serial_number: Option<String>,
}

fn is_probe_present_on_usb(id: &ProbeIdentity) -> bool {
    let lister = Lister::new();
    lister.list_all().into_iter().any(|p| {
        p.vendor_id == id.vendor_id
            && p.product_id == id.product_id
            && (id.serial_number.is_none() || p.serial_number == id.serial_number)
    })
}

fn open_session(args: &AttachArgs) -> Result<(Session, ProbeIdentity), String> {
    let lister = Lister::new();
    let probes = lister.list_all();
    if probes.is_empty() {
        return Err("未检测到任何可用的调试探针（CMSIS-DAP / ST-Link / J-Link / ESP-JTAG 等）".to_string());
    }

    let selected = if let Some(ref sel) = args.probe_selector {
        let sel_lower = sel.to_lowercase();
        probes
            .into_iter()
            .find(|p| {
                let vid_pid = format!("{:04x}:{:04x}", p.vendor_id, p.product_id);
                let serial = p.serial_number.as_deref().unwrap_or("").to_lowercase();
                serial == sel_lower
                    || vid_pid == sel_lower
                    || format!("{vid_pid}:{serial}") == sel_lower
                    || p.identifier.to_lowercase().contains(&sel_lower)
            })
            .ok_or_else(|| format!("未找到匹配的调试探针：{sel}"))?
    } else {
        probes.into_iter().next().unwrap()
    };

    let identity = ProbeIdentity {
        vendor_id: selected.vendor_id,
        product_id: selected.product_id,
        serial_number: selected.serial_number.clone(),
    };

    let mut probe = selected
        .open()
        .map_err(|e| format!("打开调试探针失败（请检查 Windows 驱动或是否被占用）：{e}"))?;
    let _ = probe.select_protocol(args.interface);
    let _ = probe.set_speed(args.speed_khz);

    let permissions = Permissions::default();
    let session = if args.hot_attach {
        probe
            .attach(&args.target, permissions)
            .map_err(|e| format!("热挂接目标芯片 {} 失败：{e}", args.target))?
    } else {
        probe
            .attach_under_reset(&args.target, permissions)
            .map_err(|e| format!("复位下连接目标芯片 {} 失败：{e}", args.target))?
    };
    let _ = SessionConfig::default();
    Ok((session, identity))
}

/// 同时校验两个方向，任何一项不合法都不改变当前选择。
fn select_channels(
    active: &mut (usize, Option<usize>),
    requested: (usize, Option<usize>),
    up: &[usize],
    down: &[usize],
) -> Result<(), String> {
    if !up.contains(&requested.0) {
        return Err(format!("上行通道 {} 不存在", requested.0));
    }
    if let Some(id) = requested.1 && !down.contains(&id) {
        return Err(format!("下行通道 {id} 不存在"));
    }
    *active = requested;
    Ok(())
}

fn cmd_attach(raw_args: &[String]) {
    let args = match parse_attach_args(raw_args) {
        Ok(a) => a,
        Err(e) => {
            emit_error(e);
            return;
        }
    };
    let scan_region = match build_scan_region(&args) {
        Ok(r) => r,
        Err(e) => {
            emit_error(e);
            return;
        }
    };
    let (mut session, probe_identity) = match open_session(&args) {
        Ok(s) => s,
        Err(e) => {
            emit_error(e);
            return;
        }
    };
    let mut rtt = match attach_rtt_with_retry(&mut session, &scan_region, args.cb_hint) {
        Ok(r) => r,
        Err(e) => {
            emit_error(e);
            return;
        }
    };
    // 清除连接前可能残留的硬件复位锁存标志，确保后续仅响应连接后新发生的烧录/复位。
    if let Ok(mut core) = session.core(0) {
        let _ = poll_cortex_m_sticky_reset(&mut core);
    }

    let up_channels: Vec<ChannelDto> = rtt
        .up_channels()
        .iter()
        .map(|c| ChannelDto {
            index: c.number(),
            name: c.name().unwrap_or("Terminal").to_string(),
            size: c.buffer_size(),
        })
        .collect();
    let down_channels: Vec<ChannelDto> = rtt
        .down_channels()
        .iter()
        .map(|c| ChannelDto {
            index: c.number(),
            name: c.name().unwrap_or("Terminal").to_string(),
            size: c.buffer_size(),
        })
        .collect();

    let cb_addr = format!("0x{:08X}", rtt.ptr());
    emit_json(&serde_json::json!({
        "type": "ready",
        "controlBlockAddress": cb_addr,
        "upChannels": up_channels,
        "downChannels": down_channels,
    }));

    // 独立线程读取 stdin JSON 指令，stdin EOF 时自动结束进程（配合 Win32 Job Object 双重防僵尸）。
    let (tx, rx) = mpsc::channel::<Option<ClientCmd>>();
    thread::spawn(move || {
        let stdin = io::stdin();
        for line in stdin.lock().lines() {
            match line {
                Ok(text) => {
                    let trimmed = text.trim();
                    if trimmed.is_empty() {
                        continue;
                    }
                    if let Ok(cmd) = serde_json::from_str::<ClientCmd>(trimmed) {
                        if tx.send(Some(cmd)).is_err() {
                            break;
                        }
                    }
                }
                Err(_) => break,
            }
        }
        let _ = tx.send(None);
    });

    let mut active = (
        args.up_channel,
        rtt.down_channels().iter().any(|c| c.number() == args.down_channel)
            .then_some(args.down_channel),
    );
    let mut halted = false;
    let mut read_buf = vec![0u8; 16384];
    let mut last_health_check = std::time::Instant::now();
    let mut recovery = PostFlashRecovery::new(true);

    loop {
        // 1. 先处理所有待执行的控制/写入指令
        loop {
            match rx.try_recv() {
                Ok(None) => return,
                Ok(Some(cmd)) => {
                    let req_id = cmd.id;
                    match cmd.cmd.as_str() {
                        "close" => {
                            emit_json(&serde_json::json!({
                                "type": "resp",
                                "id": req_id,
                                "ok": true,
                            }));
                            return;
                        }
                        "setChannel" | "readChannels" => {
                            let up: Vec<_> = rtt.up_channels().iter().map(|c| c.number()).collect();
                            let down: Vec<_> = rtt.down_channels().iter().map(|c| c.number()).collect();
                            let result = if cmd.cmd == "setChannel" {
                                let requested = (cmd.up_channel.unwrap_or(active.0), cmd.down_channel);
                                select_channels(&mut active, requested, &up, &down)
                            } else {
                                Ok(())
                            };
                            emit_json(&serde_json::json!({
                                "type": "resp",
                                "id": req_id,
                                "ok": result.is_ok(),
                                "error": result.err(),
                                "upChannels": up,
                                "downChannels": down,
                                "upChannel": active.0,
                                "downChannel": active.1,
                            }));
                        }
                        "write" => {
                            let Some(ch) = cmd.channel.or(active.1).filter(|c| Some(*c) == active.1) else {
                                emit_json(&serde_json::json!({
                                    "type": "resp", "id": req_id, "ok": false,
                                    "error": "RTT 下行通道不可用或已切换",
                                }));
                                continue;
                            };
                            let decoded = cmd
                                .data
                                .as_deref()
                                .and_then(|s| BASE64.decode(s).ok());
                            let Some(bytes) = decoded else {
                                emit_json(&serde_json::json!({
                                    "type": "resp",
                                    "id": req_id,
                                    "ok": false,
                                    "error": "Base64 解码失败",
                                }));
                                continue;
                            };
                            let write_res = (|| -> Result<usize, String> {
                                let mut core = session
                                    .core(0)
                                    .map_err(|e| format!("获取 Core 失败：{e}"))?;
                                let chan = rtt
                                    .down_channel(ch)
                                    .ok_or_else(|| format!("Down 通道 {ch} 不存在"))?;
                                chan.write(&mut core, &bytes)
                                    .map_err(|e| format!("写入 RTT Down 通道失败：{e}"))
                            })();
                            match write_res {
                                Ok(n) => emit_json(&serde_json::json!({
                                    "type": "resp",
                                    "id": req_id,
                                    "ok": true,
                                    "written": n,
                                })),
                                Err(e) => emit_json(&serde_json::json!({
                                    "type": "resp",
                                    "id": req_id,
                                    "ok": false,
                                    "error": e,
                                })),
                            }
                        }
                        "flash" => {
                            let fw_path = cmd.firmware_path.as_deref().unwrap_or("").trim();
                            if fw_path.is_empty() {
                                emit_json(&serde_json::json!({
                                    "type": "resp",
                                    "id": req_id,
                                    "ok": false,
                                    "error": "缺少固件文件路径",
                                }));
                                continue;
                            }
                            let base_addr = cmd.base_address.as_deref().and_then(parse_u64_addr);
                            let verify = cmd.verify.unwrap_or(true);
                            let flash_started = std::time::Instant::now();
                            let flash_res = flash_firmware_in_session(
                                &mut session,
                                fw_path,
                                base_addr,
                                verify,
                            )
                            .and_then(|()| {
                                halted = false;
                                emit_flash_log("[5/5] 等待目标启动并重新定位 _SEGGER_RTT 控制块…");
                                thread::sleep(Duration::from_millis(120));
                                // 若刚烧录的固件本身含 _SEGGER_RTT 符号（ELF/AXF），优先定点快速重连
                                let elf_hint = find_rtt_symbol_in_elf(fw_path).ok();
                                if let Some(addr) = elf_hint {
                                    emit_flash_log(format!(
                                        "从固件符号表解析到 _SEGGER_RTT 地址：0x{addr:08X}"
                                    ));
                                }
                                let region = if let Some(addr) = elf_hint {
                                    ScanRegion::Exact(addr)
                                } else {
                                    build_scan_region(&args)
                                        .unwrap_or_else(|_| scan_region.clone())
                                };
                                match attach_rtt_with_retry(
                                    &mut session,
                                    &region,
                                    elf_hint.or(Some(rtt.ptr())),
                                ) {
                                    Ok(new_rtt) => {
                                        rtt = new_rtt;
                                        recovery.on_rx_data();
                                        if let Ok(mut core) = session.core(0) {
                                            let _ = poll_cortex_m_sticky_reset(&mut core);
                                        }
                                        emit_flash_log(format!(
                                            "RTT 续接成功：控制块 0x{:08X}（{}U / {}D），总耗时 {} ms",
                                            rtt.ptr(),
                                            rtt.up_channels().len(),
                                            rtt.down_channels().len(),
                                            flash_started.elapsed().as_millis(),
                                        ));
                                        Ok(())
                                    }
                                    Err(e) => Err(format!("固件已烧录并复位，但重新定位 RTT 失败：{e}")),
                                }
                            });
                            match flash_res {
                                Ok(()) => emit_json(&serde_json::json!({
                                    "type": "resp",
                                    "id": req_id,
                                    "ok": true,
                                    "halted": halted,
                                    "controlBlockAddress": format!("0x{:08X}", rtt.ptr()),
                                    "upChannelCount": rtt.up_channels().len(),
                                    "downChannelCount": rtt.down_channels().len(),
                                    "upChannels": rtt.up_channels().iter().map(|c| c.number()).collect::<Vec<_>>(),
                                    "downChannels": rtt.down_channels().iter().map(|c| c.number()).collect::<Vec<_>>(),
                                })),
                                Err(e) => emit_json(&serde_json::json!({
                                    "type": "resp",
                                    "id": req_id,
                                    "ok": false,
                                    "error": e,
                                })),
                            }
                        }
                        "action" => {
                            let act = cmd.action.as_deref().unwrap_or("");
                            let act_res: Result<(), String> = match act {
                                "reset" => session
                                    .core(0)
                                    .and_then(|mut c| c.reset())
                                    .map(|_| {
                                        halted = false;
                                    })
                                    .map_err(|e| format!("复位失败：{e}")),
                                "halt" => session
                                    .core(0)
                                    .and_then(|mut c| c.halt(Duration::from_millis(500)))
                                    .map(|_| {
                                        halted = true;
                                    })
                                    .map_err(|e| format!("暂停 CPU 失败：{e}")),
                                "go" => session
                                    .core(0)
                                    .and_then(|mut c| c.run())
                                    .map(|_| {
                                        halted = false;
                                    })
                                    .map_err(|e| format!("恢复 CPU 运行失败：{e}")),
                                "rescanCb" => {
                                    let region = build_scan_region(&args).unwrap_or_else(|_| scan_region.clone());
                                    match attach_rtt_with_retry(&mut session, &region, Some(rtt.ptr())) {
                                        Ok(new_rtt) => {
                                            rtt = new_rtt;
                                            Ok(())
                                        }
                                        Err(e) => Err(e),
                                    }
                                }
                                _ => Err(format!("未知 RTT 动作：{act}")),
                            };
                            match act_res {
                                Ok(()) => emit_json(&serde_json::json!({
                                    "type": "resp",
                                    "id": req_id,
                                    "ok": true,
                                    "halted": halted,
                                    "controlBlockAddress": format!("0x{:08X}", rtt.ptr()),
                                    "upChannelCount": rtt.up_channels().len(),
                                    "downChannelCount": rtt.down_channels().len(),
                                    "upChannels": rtt.up_channels().iter().map(|c| c.number()).collect::<Vec<_>>(),
                                    "downChannels": rtt.down_channels().iter().map(|c| c.number()).collect::<Vec<_>>(),
                                })),
                                Err(e) => emit_json(&serde_json::json!({
                                    "type": "resp",
                                    "id": req_id,
                                    "ok": false,
                                    "error": e,
                                })),
                            }
                        }
                        _ => {}
                    }
                }
                Err(TryRecvError::Empty) => break,
                Err(TryRecvError::Disconnected) => return,
            }
        }

        // 2. 轮询当前活动 Up 通道；有数据时零额外开销，空闲每 500ms 驱动烧录后恢复状态机。
        let read_result = (|| -> Result<usize, String> {
            let mut core = session
                .core(0)
                .map_err(|e| format!("读取 Core 失败：{e}"))?;
            if let Some(chan) = rtt.up_channel(active.0) {
                chan.read(&mut core, &mut read_buf)
                    .map_err(|e| format!("读取 RTT Up 通道失败：{e}"))
            } else {
                Ok(0)
            }
        })();

        match read_result {
            Ok(n) if n > 0 => {
                recovery.on_rx_data();
                last_health_check = std::time::Instant::now();
                let encoded = BASE64.encode(&read_buf[..n]);
                emit_json(&serde_json::json!({
                    "type": "rx",
                    "channel": active.0,
                    "data": encoded,
                }));
            }
            Ok(_) => {
                if last_health_check.elapsed() >= Duration::from_millis(500) {
                    last_health_check = std::time::Instant::now();
                    let action = {
                        let cb_ptr = rtt.ptr();
                        match session.core(0) {
                            Ok(mut core) => {
                                let core_halted = match core.status() {
                                    Ok(CoreStatus::Halted(_)) => Ok(true),
                                    Ok(CoreStatus::LockedUp) => Err(()),
                                    Ok(_) => Ok(false),
                                    Err(_) => Err(()),
                                };
                                let reset_seen = if core_halted.is_ok() {
                                    poll_cortex_m_sticky_reset(&mut core)
                                } else {
                                    false
                                };
                                recovery.on_idle_tick(core_halted, reset_seen, halted, || {
                                    is_rtt_control_block_magic_valid(&mut core, cb_ptr)
                                })
                            }
                            Err(_) => recovery.on_idle_tick(Err(()), false, halted, || false),
                        }
                    };
                    match action {
                        HealthAction::None => {}
                        HealthAction::RescanRtt => {
                            let region =
                                build_scan_region(&args).unwrap_or_else(|_| scan_region.clone());
                            if let Ok(mut core) = session.core(0)
                                && let Ok(new_rtt) = Rtt::attach_region(&mut core, &region)
                            {
                                rtt = new_rtt;
                            }
                        }
                        HealthAction::ReconnectTarget | HealthAction::DisconnectTarget => {
                            // 跳过 Session::drop，避免向已被外部烧录器接管的 CMSIS-DAP 发送 DAP_Disconnect 干扰烧录。
                            std::mem::forget(session);
                            let usb_disconnected = !is_probe_present_on_usb(&probe_identity);
                            emit_json(&serde_json::json!({
                                "type": "error",
                                "message": if usb_disconnected {
                                    "调试探针已断开（USB 已拔出）"
                                } else {
                                    "目标芯片已烧录或复位，正在自动续接 RTT"
                                },
                                "usbDisconnected": usb_disconnected,
                            }));
                            return;
                        }
                    }
                }
                thread::sleep(Duration::from_millis(2));
            }
            Err(e) => {
                // 异常退出时跳过 Session::drop，避免向正在烧录的探针发送 DAP_Disconnect 打断外部烧录器。
                std::mem::forget(session);
                // 等待 80ms 再核验 USB 是否仍在，避免芯片烧录/复位引发的瞬时总线上电抖动误判为拔出。
                thread::sleep(Duration::from_millis(80));
                let usb_disconnected = !is_probe_present_on_usb(&probe_identity);
                emit_json(&serde_json::json!({
                    "type": "error",
                    "message": if usb_disconnected {
                        "调试探针已断开（USB 已拔出）".to_string()
                    } else {
                        e
                    },
                    "usbDisconnected": usb_disconnected,
                }));
                return;
            }
        }
    }
}

fn cmd_list_chips() {
    let registry = probe_rs::config::Registry::from_builtin_families();
    let mut chips = Vec::new();
    for family in registry.families() {
        let manufacturer = family
            .manufacturer
            .as_ref()
            .and_then(|m| m.get())
            .map(|s| s.to_string())
            .unwrap_or_else(|| family.name.clone());
        for variant in &family.variants {
            let core = variant
                .cores
                .first()
                .map(|c| format!("{:?}", c.core_type))
                .unwrap_or_else(|| "Other".to_string());
            let mut flash_bytes: u64 = 0;
            let mut ram_bytes: u64 = 0;
            for region in &variant.memory_map {
                match region {
                    probe_rs::config::MemoryRegion::Nvm(nvm) => {
                        flash_bytes = flash_bytes.saturating_add(nvm.range.end.saturating_sub(nvm.range.start));
                    }
                    probe_rs::config::MemoryRegion::Ram(ram) => {
                        ram_bytes = ram_bytes.saturating_add(ram.range.end.saturating_sub(ram.range.start));
                    }
                    _ => {}
                }
            }
            chips.push(ChipDto {
                manufacturer: manufacturer.clone(),
                name: variant.name.clone(),
                core,
                flash_bytes,
                ram_bytes,
            });
        }
    }
    let resp = ListChipsResp { ok: true, chips };
    let _ = serde_json::to_writer(io::stdout().lock(), &resp);
    let _ = writeln!(io::stdout().lock());
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.first().map(|s| s.as_str()) {
        Some("list-probes") => cmd_list_probes(),
        Some("list-chips") => cmd_list_chips(),
        // 仅解析本地固件，不枚举或打开探针。
        Some("resolve-elf") => {
            let result = args.get(1)
                .ok_or_else(|| "缺少 ELF 文件路径".to_string())
                .and_then(|path| find_rtt_symbol_in_elf(path));
            match result {
                Ok(addr) => emit_json(&serde_json::json!({
                    "address": format!("0x{addr:X}"),
                })),
                Err(message) => {
                    emit_error(message);
                    std::process::exit(1);
                }
            }
        }
        Some("attach") => cmd_attach(&args[1..]),
        _ => {
            emit_error("用法: clovecom_rtt_probe list-probes | list-chips | resolve-elf <path> | attach --target <chip> ...");
            std::process::exit(2);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn channel_selection_is_atomic_and_allows_read_only() {
        let mut active = (0, Some(1));
        let up = [0, 2, 5];
        let down = [1];
        assert!(select_channels(&mut active, (2, Some(2)), &up, &down).is_err());
        assert_eq!(active, (0, Some(1)));
        assert!(select_channels(&mut active, (1, Some(1)), &up, &down).is_err());
        assert_eq!(active, (0, Some(1)));
        select_channels(&mut active, (2, Some(1)), &up, &down).unwrap();
        assert_eq!(active, (2, Some(1)));
        select_channels(&mut active, (5, None), &up, &[]).unwrap();
        assert_eq!(active, (5, None));
    }

    #[test]
    fn post_flash_recovery_waits_through_flash_loader_then_rescans_and_reconnects() {
        let mut r = PostFlashRecovery::new(true);
        // Flash Loader 交替 Halt/Run：未满 3 拍连续运行绝不抢占 SWD
        assert_eq!(r.on_idle_tick(Ok(true), false, false, || true), HealthAction::None);
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || true), HealthAction::None);
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || true), HealthAction::None);
        assert_eq!(r.on_idle_tick(Ok(true), false, false, || true), HealthAction::None);

        // 烧录结束，连续稳定运行 3 拍 → 第 1 阶段原地重扫
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || true), HealthAction::None);
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || true), HealthAction::None);
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || true), HealthAction::RescanRtt);

        // 重扫后仍静默 3 拍 → 第 2 阶段完整重连
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || true), HealthAction::None);
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || true), HealthAction::None);
        assert_eq!(
            r.on_idle_tick(Ok(false), false, false, || true),
            HealthAction::ReconnectTarget
        );
    }

    #[test]
    fn post_flash_recovery_ignores_user_halt_and_handles_sticky_reset_and_invalid_cb() {
        let mut r = PostFlashRecovery::new(true);
        // CloveCOM 手动暂停不触发烧录后恢复
        for _ in 0..5 {
            assert_eq!(r.on_idle_tick(Ok(true), false, true, || true), HealthAction::None);
        }
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || true), HealthAction::None);

        // 硬件锁存复位标志 S_RESET_ST 置位（即使避开 Halt 且控制块地址不变）→ 稳定 3 拍后重扫
        assert_eq!(r.on_idle_tick(Ok(false), true, false, || true), HealthAction::None);
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || true), HealthAction::None);
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || true), HealthAction::None);
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || true), HealthAction::RescanRtt);

        // 收到新数据后状态完全复位
        r.on_rx_data();
        // 连续两次 SWD 通信错误 → 主动断开让出探针
        assert_eq!(r.on_idle_tick(Err(()), false, false, || false), HealthAction::None);
        assert_eq!(
            r.on_idle_tick(Err(()), false, false, || false),
            HealthAction::DisconnectTarget
        );

        // 收到新数据后：快速复位避开 Halt 且魔数失效 → 每 4 拍检查魔数，连续 2 次失效触发恢复
        r.on_rx_data();
        for _ in 0..7 {
            assert_eq!(r.on_idle_tick(Ok(false), false, false, || false), HealthAction::None);
        }
        assert_eq!(r.on_idle_tick(Ok(false), false, false, || false), HealthAction::None);
        assert_eq!(
            r.on_idle_tick(Ok(false), false, false, || false),
            HealthAction::RescanRtt
        );
    }

    #[test]
    fn format_error_chain_flattens_nested_sources_and_dedups() {
        #[derive(Debug)]
        struct Leaf(&'static str);
        impl std::fmt::Display for Leaf {
            fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
                f.write_str(self.0)
            }
        }
        impl std::error::Error for Leaf {}

        #[derive(Debug)]
        struct Wrap {
            msg: &'static str,
            src: Box<dyn std::error::Error>,
        }
        impl std::fmt::Display for Wrap {
            fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
                f.write_str(self.msg)
            }
        }
        impl std::error::Error for Wrap {
            fn source(&self) -> Option<&(dyn std::error::Error + 'static)> {
                Some(self.src.as_ref())
            }
        }

        let err = Wrap {
            msg: "flashing failed",
            src: Box::new(Wrap {
                msg: "flashing failed",
                src: Box::new(Leaf("NoSuitableNvm")),
            }),
        };
        assert_eq!(format_error_chain(&err), "flashing failed -> NoSuitableNvm");
        assert_eq!(parse_u64_addr("0x08000000"), Some(0x0800_0000));
        assert_eq!(parse_u64_addr("131072"), Some(131_072));
        assert_eq!(parse_u64_addr("not-an-addr"), None);
    }
}
