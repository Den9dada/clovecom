use std::fs;
use std::io::{self, BufRead, Write};
use std::sync::mpsc::{self, TryRecvError};
use std::thread;
use std::time::Duration;

use base64::{Engine as _, engine::general_purpose::STANDARD as BASE64};
use object::{Object, ObjectSymbol};
use probe_rs::probe::list::Lister;
use probe_rs::probe::WireProtocol;
use probe_rs::rtt::{Rtt, ScanRegion};
use probe_rs::{Permissions, Session, SessionConfig};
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

fn attach_rtt_with_retry(session: &mut Session, region: &ScanRegion) -> Result<Rtt, String> {
    let mut last_err = String::new();
    for attempt in 0..8 {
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
        if attempt < 7 {
            thread::sleep(Duration::from_millis(120));
        }
    }
    Err(format!("未定位到 _SEGGER_RTT 控制块：{last_err}"))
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
    let mut rtt = match attach_rtt_with_retry(&mut session, &scan_region) {
        Ok(r) => r,
        Err(e) => {
            emit_error(e);
            return;
        }
    };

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

    let mut active_up = args.up_channel;
    let mut active_down = args.down_channel;
    let mut halted = false;
    let mut read_buf = vec![0u8; 16384];
    let mut last_health_check = std::time::Instant::now();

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
                        "setChannel" => {
                            if let Some(u) = cmd.up_channel {
                                active_up = u;
                            }
                            if let Some(d) = cmd.down_channel {
                                active_down = d;
                            }
                            emit_json(&serde_json::json!({
                                "type": "resp",
                                "id": req_id,
                                "ok": true,
                                "upChannel": active_up,
                                "downChannel": active_down,
                            }));
                        }
                        "write" => {
                            let ch = cmd.channel.unwrap_or(active_down);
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
                                    match attach_rtt_with_retry(&mut session, &scan_region) {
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

        // 2. 轮询当前活动 Up 通道（通道不存在时定期探测 Core 状态以发现探针/目标断连）
        let read_result = (|| -> Result<usize, String> {
            let mut core = session
                .core(0)
                .map_err(|e| format!("读取 Core 失败：{e}"))?;
            if let Some(chan) = rtt.up_channel(active_up) {
                chan.read(&mut core, &mut read_buf)
                    .map_err(|e| format!("读取 RTT Up 通道失败：{e}"))
            } else {
                if last_health_check.elapsed() >= Duration::from_millis(500) {
                    last_health_check = std::time::Instant::now();
                    core.status()
                        .map_err(|e| format!("探针或目标芯片连接已断开：{e}"))?;
                }
                Ok(0)
            }
        })();

        match read_result {
            Ok(n) if n > 0 => {
                let encoded = BASE64.encode(&read_buf[..n]);
                emit_json(&serde_json::json!({
                    "type": "rx",
                    "channel": active_up,
                    "data": encoded,
                }));
            }
            Ok(_) => {
                thread::sleep(Duration::from_millis(2));
            }
            Err(e) => {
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
