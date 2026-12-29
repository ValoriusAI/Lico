#![cfg_attr(
    all(target_os = "windows", not(debug_assertions)),
    windows_subsystem = "windows"
)]

use std::env;
use std::fs::{self, File};
use std::io::{Read, Seek, SeekFrom, Write};
use std::path::{Component, Path, PathBuf};

const TRAILER_MAGIC: &[u8; 8] = b"LICOSETP";
const FOOTER_LEN: u64 = 4 + 32 + 8 + 8; // meta_len (u32) + sha256 (32) + zip_len (u64) + magic (8)

#[allow(dead_code)]
#[derive(Debug, Clone)]
struct PayloadMeta {
    product_name: String,
    product_version: String,
    publisher: String,
    target_id: String,
}

#[allow(dead_code)]
#[derive(Debug)]
struct VerifiedPayload {
    stub_len: u64,
    zip_offset: u64,
    zip_len: u64,
    zip_sha256: [u8; 32],
    zip_sha256_hex: String,
    meta: PayloadMeta,
}

#[derive(Debug, Default)]
struct CliOptions {
    silent: bool,
    json: bool,
    verify_payload: bool,
    uninstall: bool,
    no_system_integration: bool,
    launch_after_install: bool,
    install_dir: Option<PathBuf>,
}

fn main() {
    #[cfg(target_os = "windows")]
    win32::attach_parent_console_if_needed();

    let code = match run() {
        Ok(()) => 0,
        Err(err) => {
            report_error(&err);
            1
        }
    };
    std::process::exit(code);
}

fn parse_args(args: &[String], exe_path: &Path) -> Result<CliOptions, String> {
    let mut opts = CliOptions::default();
    if exe_path
        .file_stem()
        .and_then(|s| s.to_str())
        .map(str::to_ascii_lowercase)
        .is_some_and(|stem| stem.contains("uninstall") || stem.starts_with("unins"))
    {
        opts.uninstall = true;
    }

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--silent" | "-s" | "/S" | "/SILENT" | "/VERYSILENT" | "/QN" => opts.silent = true,
            "--json" => {
                opts.json = true;
                opts.silent = true;
            }
            "--verify-payload" => {
                opts.verify_payload = true;
                opts.silent = true;
            }
            "--uninstall" | "/UNINSTALL" => opts.uninstall = true,
            "--no-system-integration" => opts.no_system_integration = true,
            "--launch" => opts.launch_after_install = true,
            "--install-dir" => {
                let Some(next) = args.get(i + 1) else {
                    return Err("missing value for --install-dir".into());
                };
                opts.install_dir = Some(PathBuf::from(next));
                i += 1;
            }
            arg if arg.starts_with("--install-dir=") => {
                opts.install_dir = Some(PathBuf::from(&arg["--install-dir=".len()..]));
            }
            arg if arg.starts_with("/D=") => {
                opts.install_dir = Some(PathBuf::from(&arg["/D=".len()..]));
            }
            other => return Err(format!("unknown option: {other}")),
        }
        i += 1;
    }
    Ok(opts)
}

fn run() -> Result<(), String> {
    let exe_path = env::current_exe().map_err(|e| format!("current_exe_unavailable: {e}"))?;
    let raw_args: Vec<String> = env::args().skip(1).collect();
    let opts = parse_args(&raw_args, &exe_path)?;

    if opts.verify_payload {
        let verified = inspect_and_verify_payload(&exe_path)?;
        let out = format!(
            "{{\"ok\":true,\"mode\":\"verify-payload\",\"productName\":{},\"productVersion\":{},\"targetId\":{},\"payloadBytes\":{},\"payloadSha256\":{},\"stubBytes\":{}}}",
            json_quote(&verified.meta.product_name),
            json_quote(&verified.meta.product_version),
            json_quote(&verified.meta.target_id),
            verified.zip_len,
            json_quote(&verified.zip_sha256_hex),
            verified.stub_len,
        );
        println!("{out}");
        return Ok(());
    }

    if opts.uninstall {
        return run_uninstall(&exe_path, &opts);
    }

    run_install(&exe_path, &opts)
}

fn inspect_and_verify_payload(exe_path: &Path) -> Result<VerifiedPayload, String> {
    let mut file = File::open(exe_path).map_err(|e| format!("installer_open_failed: {e}"))?;
    let total_len = file
        .metadata()
        .map_err(|e| format!("installer_stat_failed: {e}"))?
        .len();
    if total_len <= FOOTER_LEN + 64 {
        return Err("installer_payload_missing".into());
    }
    file.seek(SeekFrom::End(-(FOOTER_LEN as i64)))
        .map_err(|e| format!("installer_seek_failed: {e}"))?;
    let mut footer = [0u8; FOOTER_LEN as usize];
    file.read_exact(&mut footer)
        .map_err(|e| format!("installer_footer_read_failed: {e}"))?;

    if &footer[44..52] != TRAILER_MAGIC {
        return Err("installer_payload_magic_mismatch".into());
    }
    let meta_len = u32::from_le_bytes(footer[0..4].try_into().unwrap()) as u64;
    let mut expected_sha = [0u8; 32];
    expected_sha.copy_from_slice(&footer[4..36]);
    let zip_len = u64::from_le_bytes(footer[36..44].try_into().unwrap());

    if meta_len == 0 || meta_len > 65_536 || zip_len < 22 {
        return Err("installer_payload_bounds_invalid".into());
    }
    let trailer_total = FOOTER_LEN
        .checked_add(meta_len)
        .and_then(|v| v.checked_add(zip_len))
        .ok_or_else(|| "installer_payload_overflow".to_string())?;
    if trailer_total >= total_len {
        return Err("installer_payload_truncated".into());
    }
    let stub_len = total_len - trailer_total;
    let zip_offset = stub_len;
    let meta_offset = stub_len + zip_len;

    // Read and parse metadata JSON.
    file.seek(SeekFrom::Start(meta_offset))
        .map_err(|e| format!("installer_meta_seek_failed: {e}"))?;
    let mut meta_bytes = vec![0u8; meta_len as usize];
    file.read_exact(&mut meta_bytes)
        .map_err(|e| format!("installer_meta_read_failed: {e}"))?;
    let meta_text = std::str::from_utf8(&meta_bytes)
        .map_err(|_| "installer_meta_utf8_invalid".to_string())?;
    let meta = PayloadMeta {
        product_name: extract_json_string(meta_text, "productName")
            .unwrap_or_else(|| "Lico".into()),
        product_version: extract_json_string(meta_text, "productVersion")
            .ok_or_else(|| "installer_meta_version_missing".to_string())?,
        publisher: extract_json_string(meta_text, "publisher")
            .unwrap_or_else(|| "Valorius".into()),
        target_id: extract_json_string(meta_text, "targetId")
            .unwrap_or_else(|| "windows-direct-x64".into()),
    };

    // Stream-hash the embedded ZIP archive and verify PK magic.
    file.seek(SeekFrom::Start(zip_offset))
        .map_err(|e| format!("installer_zip_seek_failed: {e}"))?;
    let mut hasher = Sha256::new();
    let mut remaining = zip_len;
    let mut buf = [0u8; 64 * 1024];
    let mut checked_pk = false;
    while remaining > 0 {
        let to_read = remaining.min(buf.len() as u64) as usize;
        let read = file
            .read(&mut buf[..to_read])
            .map_err(|e| format!("installer_zip_read_failed: {e}"))?;
        if read == 0 {
            return Err("installer_zip_unexpected_eof".into());
        }
        if !checked_pk {
            if read < 4 || &buf[0..4] != b"PK\x03\x04" {
                return Err("installer_zip_header_invalid".into());
            }
            checked_pk = true;
        }
        hasher.update(&buf[..read]);
        remaining -= read as u64;
    }
    let actual_sha = hasher.finalize();
    if actual_sha != expected_sha {
        return Err("installer_payload_digest_mismatch".into());
    }

    Ok(VerifiedPayload {
        stub_len,
        zip_offset,
        zip_len,
        zip_sha256: actual_sha,
        zip_sha256_hex: hex_encode(&actual_sha),
        meta,
    })
}

#[allow(dead_code)]
fn default_install_dir() -> Result<PathBuf, String> {
    let local_app_data = env::var_os("LOCALAPPDATA")
        .filter(|v| !v.is_empty())
        .ok_or_else(|| "localappdata_env_missing".to_string())?;
    Ok(PathBuf::from(local_app_data).join("Programs").join("Lico"))
}

fn validate_safe_install_dir(dir: &Path) -> Result<(), String> {
    if !dir.is_absolute() {
        return Err("install_dir_must_be_absolute".into());
    }
    let mut normal_count = 0usize;
    for comp in dir.components() {
        match comp {
            Component::ParentDir | Component::CurDir => {
                return Err("install_dir_traversal_forbidden".into());
            }
            Component::Normal(_) => normal_count += 1,
            Component::Prefix(_) | Component::RootDir => {}
        }
    }
    if normal_count < 2 {
        return Err("install_dir_too_shallow".into());
    }
    for env_key in ["SystemRoot", "ProgramFiles", "ProgramFiles(x86)", "USERPROFILE", "LOCALAPPDATA", "APPDATA"] {
        if let Some(val) = env::var_os(env_key) {
            let protected = PathBuf::from(val);
            if paths_equal_ci(dir, &protected) {
                return Err("install_dir_protected_root_forbidden".into());
            }
        }
    }
    Ok(())
}

fn paths_equal_ci(a: &Path, b: &Path) -> bool {
    a.to_string_lossy()
        .trim_end_matches(['\\', '/'])
        .eq_ignore_ascii_case(b.to_string_lossy().trim_end_matches(['\\', '/']))
}

#[cfg(not(target_os = "windows"))]
fn run_install(_exe_path: &Path, _opts: &CliOptions) -> Result<(), String> {
    Err("windows_host_required".into())
}

#[cfg(not(target_os = "windows"))]
fn run_uninstall(_exe_path: &Path, _opts: &CliOptions) -> Result<(), String> {
    Err("windows_host_required".into())
}

#[cfg(target_os = "windows")]
fn run_install(exe_path: &Path, opts: &CliOptions) -> Result<(), String> {
    let verified = inspect_and_verify_payload(exe_path)?;
    let install_dir = match &opts.install_dir {
        Some(custom) => custom.clone(),
        None => default_install_dir()?,
    };
    validate_safe_install_dir(&install_dir)?;

    win32::stop_processes_under(&install_dir);

    fs::create_dir_all(&install_dir)
        .map_err(|e| format!("install_dir_create_failed: {e}"))?;
    win32::harden_owner_only_acl(&install_dir)?;

    let pid = std::process::id();
    let temp_zip = install_dir.join(format!(".lico-payload-{pid}.zip"));
    let stage_dir = install_dir.join(format!(".lico-stage-{pid}"));
    let _ = fs::remove_file(&temp_zip);
    let _ = fs::remove_dir_all(&stage_dir);

    let result = (|| -> Result<(), String> {
        extract_embedded_zip(
            exe_path,
            verified.zip_offset,
            verified.zip_len,
            &verified.zip_sha256,
            &temp_zip,
        )?;
        fs::create_dir_all(&stage_dir)
            .map_err(|e| format!("stage_dir_create_failed: {e}"))?;
        win32::extract_zip_with_system_tar(&temp_zip, &stage_dir)?;
        let _ = fs::remove_file(&temp_zip);

        let payload_root = if stage_dir.join("Lico").join("lico.exe").is_file() {
            stage_dir.join("Lico")
        } else if stage_dir.join("lico.exe").is_file() {
            stage_dir.clone()
        } else {
            return Err("staged_payload_missing_lico_exe".into());
        };
        if !payload_root.join("helpers").join("lico.exe").is_file() {
            return Err("staged_payload_missing_cli_sidecar".into());
        }
        // Installed copies use %USERPROFILE%\.lico by default rather than USB portable mode.
        let _ = fs::remove_file(payload_root.join("Lico-Portable.cmd"));

        // Replace previous application files inside install_dir without touching external state.
        for entry in fs::read_dir(&install_dir).map_err(|e| format!("install_dir_read_failed: {e}"))? {
            let entry = entry.map_err(|e| format!("install_dir_entry_failed: {e}"))?;
            let path = entry.path();
            if path == stage_dir || path == temp_zip {
                continue;
            }
            if paths_equal_ci(&path, exe_path) {
                continue;
            }
            if path.is_dir() {
                fs::remove_dir_all(&path).map_err(|e| format!("old_dir_cleanup_failed: {e}"))?;
            } else {
                fs::remove_file(&path).map_err(|e| format!("old_file_cleanup_failed: {e}"))?;
            }
        }

        for entry in fs::read_dir(&payload_root).map_err(|e| format!("payload_read_failed: {e}"))? {
            let entry = entry.map_err(|e| format!("payload_entry_failed: {e}"))?;
            let dest = install_dir.join(entry.file_name());
            fs::rename(entry.path(), &dest).map_err(|e| format!("payload_move_failed: {e}"))?;
        }

        write_uninstaller_stub(exe_path, verified.stub_len, &install_dir.join("uninstall.exe"))?;
        Ok(())
    })();

    let _ = fs::remove_file(&temp_zip);
    let _ = fs::remove_dir_all(&stage_dir);
    result?;

    if !opts.no_system_integration {
        win32::register_user_installation(&install_dir, &verified.meta)?;
    }

    let gui_exe = install_dir.join("lico.exe");
    let cli_exe = install_dir.join("helpers").join("lico.exe");

    if opts.launch_after_install {
        let _ = std::process::Command::new(&gui_exe)
            .current_dir(&install_dir)
            .spawn();
    }

    if opts.json {
        println!(
            "{{\"ok\":true,\"mode\":\"install\",\"productVersion\":{},\"installDir\":{},\"guiExecutable\":{},\"cliExecutable\":{},\"systemIntegration\":{}}}",
            json_quote(&verified.meta.product_version),
            json_quote(&install_dir.to_string_lossy()),
            json_quote(&gui_exe.to_string_lossy()),
            json_quote(&cli_exe.to_string_lossy()),
            if opts.no_system_integration { "false" } else { "true" }
        );
    } else if !opts.silent {
        win32::message_box_info(
            "Lico 安装完成",
            &format!(
                "Lico {} 已安装至用户目录：\n{}\n\n命令行与 Agent 工具路径已就绪（无需管理员权限，个人对话数据独立保存在 .lico 目录）。",
                verified.meta.product_version,
                install_dir.display()
            ),
        );
    }
    Ok(())
}

#[cfg(target_os = "windows")]
fn run_uninstall(exe_path: &Path, opts: &CliOptions) -> Result<(), String> {
    let install_dir = if let Some(custom) = &opts.install_dir {
        custom.clone()
    } else if let Some(parent) = exe_path.parent().filter(|p| p.join("lico.exe").is_file()) {
        parent.to_path_buf()
    } else {
        default_install_dir()?
    };
    validate_safe_install_dir(&install_dir)?;

    win32::stop_processes_under(&install_dir);

    if !opts.no_system_integration {
        win32::unregister_user_installation(&install_dir);
    }

    let exe_inside_install = exe_path
        .parent()
        .is_some_and(|parent| paths_equal_ci(parent, &install_dir));

    if install_dir.exists() {
        if exe_inside_install {
            for entry in fs::read_dir(&install_dir).map_err(|e| format!("uninstall_read_failed: {e}"))? {
                let entry = entry.map_err(|e| format!("uninstall_entry_failed: {e}"))?;
                let path = entry.path();
                if paths_equal_ci(&path, exe_path) {
                    continue;
                }
                if path.is_dir() {
                    let _ = fs::remove_dir_all(&path);
                } else {
                    let _ = fs::remove_file(&path);
                }
            }
            win32::schedule_self_delete_on_exit(exe_path, &install_dir);
        } else {
            fs::remove_dir_all(&install_dir)
                .map_err(|e| format!("uninstall_remove_failed: {e}"))?;
        }
    }

    if opts.json {
        println!(
            "{{\"ok\":true,\"mode\":\"uninstall\",\"installDir\":{},\"deferredSelfDelete\":{}}}",
            json_quote(&install_dir.to_string_lossy()),
            if exe_inside_install { "true" } else { "false" }
        );
    } else if !opts.silent {
        win32::message_box_info(
            "Lico 已卸载",
            "Lico 程序文件与快捷入口已清理完毕（您的 .lico 本地对话记录已安全保留）。",
        );
    }
    Ok(())
}

#[cfg(any(target_os = "windows", test))]
fn extract_embedded_zip(
    exe_path: &Path,
    zip_offset: u64,
    zip_len: u64,
    expected_sha256: &[u8; 32],
    dest_zip: &Path,
) -> Result<(), String> {
    let mut src = File::open(exe_path).map_err(|e| format!("installer_reopen_failed: {e}"))?;
    src.seek(SeekFrom::Start(zip_offset))
        .map_err(|e| format!("installer_zip_seek_failed: {e}"))?;
    let mut out = File::create(dest_zip).map_err(|e| format!("temp_zip_create_failed: {e}"))?;
    let mut hasher = Sha256::new();
    let mut remaining = zip_len;
    let mut buf = [0u8; 64 * 1024];
    while remaining > 0 {
        let to_read = remaining.min(buf.len() as u64) as usize;
        let n = src
            .read(&mut buf[..to_read])
            .map_err(|e| format!("installer_zip_copy_failed: {e}"))?;
        if n == 0 {
            let _ = fs::remove_file(dest_zip);
            return Err("installer_zip_copy_eof".into());
        }
        hasher.update(&buf[..n]);
        out.write_all(&buf[..n])
            .map_err(|e| format!("temp_zip_write_failed: {e}"))?;
        remaining -= n as u64;
    }
    let actual_sha = hasher.finalize();
    if &actual_sha != expected_sha256 {
        drop(out);
        let _ = fs::remove_file(dest_zip);
        return Err("installer_payload_digest_mismatch".into());
    }
    out.sync_all()
        .map_err(|e| format!("temp_zip_sync_failed: {e}"))?;
    Ok(())
}

#[cfg(target_os = "windows")]
fn write_uninstaller_stub(exe_path: &Path, stub_len: u64, dest: &Path) -> Result<(), String> {
    let mut src = File::open(exe_path).map_err(|e| format!("stub_open_failed: {e}"))?;
    let mut out = File::create(dest).map_err(|e| format!("uninstaller_create_failed: {e}"))?;
    let mut remaining = stub_len;
    let mut buf = [0u8; 64 * 1024];
    while remaining > 0 {
        let to_read = remaining.min(buf.len() as u64) as usize;
        let n = src
            .read(&mut buf[..to_read])
            .map_err(|e| format!("stub_read_failed: {e}"))?;
        if n == 0 {
            return Err("stub_unexpected_eof".into());
        }
        out.write_all(&buf[..n])
            .map_err(|e| format!("uninstaller_write_failed: {e}"))?;
        remaining -= n as u64;
    }
    out.sync_all()
        .map_err(|e| format!("uninstaller_sync_failed: {e}"))?;
    Ok(())
}

fn report_error(message: &str) {
    eprintln!("{{\"ok\":false,\"error\":{}}}", json_quote(message));
}

fn json_quote(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for ch in s.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => {
                out.push_str(&format!("\\u{:04x}", c as u32));
            }
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn extract_json_string(json: &str, key: &str) -> Option<String> {
    let needle = format!("\"{key}\"");
    let start = json.find(&needle)?;
    let rest = json[start + needle.len()..].trim_start();
    let rest = rest.strip_prefix(':')?.trim_start();
    let rest = rest.strip_prefix('"')?;
    let mut out = String::new();
    let mut chars = rest.chars();
    while let Some(ch) = chars.next() {
        match ch {
            '"' => return Some(out),
            '\\' => match chars.next()? {
                '"' => out.push('"'),
                '\\' => out.push('\\'),
                '/' => out.push('/'),
                'n' => out.push('\n'),
                'r' => out.push('\r'),
                't' => out.push('\t'),
                other => out.push(other),
            },
            c => out.push(c),
        }
    }
    None
}

fn hex_encode(bytes: &[u8]) -> String {
    const HEX: &[u8; 16] = b"0123456789abcdef";
    let mut out = String::with_capacity(bytes.len() * 2);
    for &b in bytes {
        out.push(HEX[(b >> 4) as usize] as char);
        out.push(HEX[(b & 0x0f) as usize] as char);
    }
    out
}

/// Minimal zero-dependency FIPS 180-4 SHA-256 implementation.
struct Sha256 {
    state: [u32; 8],
    buf: [u8; 64],
    buf_len: usize,
    total_bits: u64,
}

impl Sha256 {
    const K: [u32; 64] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];

    fn new() -> Self {
        Self {
            state: [
                0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
                0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
            ],
            buf: [0u8; 64],
            buf_len: 0,
            total_bits: 0,
        }
    }

    fn update(&mut self, mut data: &[u8]) {
        self.total_bits = self.total_bits.wrapping_add((data.len() as u64) * 8);
        if self.buf_len > 0 {
            let take = (64 - self.buf_len).min(data.len());
            self.buf[self.buf_len..self.buf_len + take].copy_from_slice(&data[..take]);
            self.buf_len += take;
            data = &data[take..];
            if self.buf_len == 64 {
                let block = self.buf;
                self.compress(&block);
                self.buf_len = 0;
            }
        }
        while data.len() >= 64 {
            let mut block = [0u8; 64];
            block.copy_from_slice(&data[..64]);
            self.compress(&block);
            data = &data[64..];
        }
        if !data.is_empty() {
            self.buf[..data.len()].copy_from_slice(data);
            self.buf_len = data.len();
        }
    }

    fn finalize(mut self) -> [u8; 32] {
        self.buf[self.buf_len] = 0x80;
        self.buf_len += 1;
        if self.buf_len > 56 {
            for b in &mut self.buf[self.buf_len..64] {
                *b = 0;
            }
            let block = self.buf;
            self.compress(&block);
            self.buf_len = 0;
        }
        for b in &mut self.buf[self.buf_len..56] {
            *b = 0;
        }
        self.buf[56..64].copy_from_slice(&self.total_bits.to_be_bytes());
        let block = self.buf;
        self.compress(&block);

        let mut out = [0u8; 32];
        for (i, word) in self.state.iter().enumerate() {
            out[i * 4..(i + 1) * 4].copy_from_slice(&word.to_be_bytes());
        }
        out
    }

    fn compress(&mut self, block: &[u8; 64]) {
        let mut w = [0u32; 64];
        for (i, word) in w.iter_mut().take(16).enumerate() {
            *word = u32::from_be_bytes(block[i * 4..(i + 1) * 4].try_into().unwrap());
        }
        for i in 16..64 {
            let s0 = w[i - 15].rotate_right(7) ^ w[i - 15].rotate_right(18) ^ (w[i - 15] >> 3);
            let s1 = w[i - 2].rotate_right(17) ^ w[i - 2].rotate_right(19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16]
                .wrapping_add(s0)
                .wrapping_add(w[i - 7])
                .wrapping_add(s1);
        }
        let [mut a, mut b, mut c, mut d, mut e, mut f, mut g, mut h] = self.state;
        for i in 0..64 {
            let s1 = e.rotate_right(6) ^ e.rotate_right(11) ^ e.rotate_right(25);
            let ch = (e & f) ^ ((!e) & g);
            let temp1 = h
                .wrapping_add(s1)
                .wrapping_add(ch)
                .wrapping_add(Self::K[i])
                .wrapping_add(w[i]);
            let s0 = a.rotate_right(2) ^ a.rotate_right(13) ^ a.rotate_right(22);
            let maj = (a & b) ^ (a & c) ^ (b & c);
            let temp2 = s0.wrapping_add(maj);

            h = g;
            g = f;
            f = e;
            e = d.wrapping_add(temp1);
            d = c;
            c = b;
            b = a;
            a = temp1.wrapping_add(temp2);
        }
        for (st, add) in self.state.iter_mut().zip([a, b, c, d, e, f, g, h]) {
            *st = st.wrapping_add(add);
        }
    }
}

#[cfg(target_os = "windows")]
mod win32 {
    use super::PayloadMeta;
    use std::env;
    use std::ffi::OsStr;
    use std::os::windows::ffi::OsStrExt;
    use std::os::windows::process::CommandExt;
    use std::path::{Path, PathBuf};
    use std::process::Command;

    const CREATE_NO_WINDOW: u32 = 0x0800_0000;
    const ATTACH_PARENT_PROCESS: u32 = 0xFFFF_FFFF;
    const STD_OUTPUT_HANDLE: u32 = 0xFFFF_FFF5;
    const INVALID_HANDLE_VALUE: isize = -1;
    const MB_OK: u32 = 0x0000_0000;
    const MB_ICONINFORMATION: u32 = 0x0000_0040;
    const HWND_BROADCAST: isize = 0xFFFF;
    const WM_SETTINGCHANGE: u32 = 0x001A;
    const SMTO_ABORTIFHUNG: u32 = 0x0002;

    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn GetStdHandle(nStdHandle: u32) -> isize;
        fn AttachConsole(dwProcessId: u32) -> i32;
        fn GetSystemDirectoryW(lpBuffer: *mut u16, uSize: u32) -> u32;
    }

    #[link(name = "user32")]
    unsafe extern "system" {
        fn MessageBoxW(hWnd: isize, lpText: *const u16, lpCaption: *const u16, uType: u32) -> i32;
        fn SendMessageTimeoutW(
            hWnd: isize,
            Msg: u32,
            wParam: usize,
            lParam: *const u16,
            fuFlags: u32,
            uTimeout: u32,
            lpdwResult: *mut usize,
        ) -> isize;
    }

    fn wide_null(s: &str) -> Vec<u16> {
        OsStr::new(s).encode_wide().chain(std::iter::once(0)).collect()
    }

    pub fn attach_parent_console_if_needed() {
        unsafe {
            let handle = GetStdHandle(STD_OUTPUT_HANDLE);
            if handle == 0 || handle == INVALID_HANDLE_VALUE {
                let _ = AttachConsole(ATTACH_PARENT_PROCESS);
            }
        }
    }

    pub fn system32_dir() -> Result<PathBuf, String> {
        let mut buf = vec![0u16; 512];
        let len = unsafe { GetSystemDirectoryW(buf.as_mut_ptr(), buf.len() as u32) } as usize;
        if len == 0 || len >= buf.len() {
            return Err("system32_lookup_failed".into());
        }
        Ok(PathBuf::from(String::from_utf16_lossy(&buf[..len])))
    }

    pub fn system32_tool(name: &str) -> Result<PathBuf, String> {
        let tool = system32_dir()?.join(name);
        if !tool.is_file() {
            return Err(format!("system32_tool_missing: {name}"));
        }
        Ok(tool)
    }

    pub fn powershell_exe() -> Result<PathBuf, String> {
        let ps = system32_dir()?
            .join("WindowsPowerShell")
            .join("v1.0")
            .join("powershell.exe");
        if !ps.is_file() {
            return Err("system32_powershell_missing".into());
        }
        Ok(ps)
    }

    pub fn message_box_info(title: &str, body: &str) {
        let title_w = wide_null(title);
        let body_w = wide_null(body);
        unsafe {
            let _ = MessageBoxW(0, body_w.as_ptr(), title_w.as_ptr(), MB_OK | MB_ICONINFORMATION);
        }
    }

    pub fn broadcast_environment_change() {
        let env_w = wide_null("Environment");
        let mut result: usize = 0;
        unsafe {
            let _ = SendMessageTimeoutW(
                HWND_BROADCAST,
                WM_SETTINGCHANGE,
                0,
                env_w.as_ptr(),
                SMTO_ABORTIFHUNG,
                3000,
                &mut result,
            );
        }
    }

    pub fn current_user_sid() -> Result<String, String> {
        let whoami = system32_tool("whoami.exe")?;
        let out = Command::new(whoami)
            .args(["/user", "/fo", "csv", "/nh"])
            .creation_flags(CREATE_NO_WINDOW)
            .output()
            .map_err(|e| format!("whoami_exec_failed: {e}"))?;
        if !out.status.success() {
            return Err("whoami_failed".into());
        }
        let line = String::from_utf8_lossy(&out.stdout);
        let sid = line
            .trim()
            .rsplit(',')
            .next()
            .unwrap_or("")
            .trim_matches('"')
            .trim();
        if !sid.starts_with("S-1-") || !sid.bytes().all(|b| b.is_ascii_digit() || b == b'-' || b == b'S') {
            return Err("whoami_sid_invalid".into());
        }
        Ok(sid.to_owned())
    }

    pub fn harden_owner_only_acl(dir: &Path) -> Result<(), String> {
        let sid = current_user_sid()?;
        let icacls = system32_tool("icacls.exe")?;
        let user_grant = format!("*{sid}:(OI)(CI)F");
        let out = Command::new(icacls)
            .arg(dir)
            .args([
                "/inheritance:r",
                "/grant:r",
                "*S-1-5-18:(OI)(CI)F",
                "*S-1-5-32-544:(OI)(CI)F",
                &user_grant,
            ])
            .creation_flags(CREATE_NO_WINDOW)
            .output()
            .map_err(|e| format!("icacls_exec_failed: {e}"))?;
        if !out.status.success() {
            return Err("icacls_harden_failed".into());
        }
        Ok(())
    }

    pub fn extract_zip_with_system_tar(zip_path: &Path, dest_dir: &Path) -> Result<(), String> {
        let tar = system32_tool("tar.exe")?;
        let out = Command::new(tar)
            .arg("-xf")
            .arg(zip_path)
            .arg("-C")
            .arg(dest_dir)
            .creation_flags(CREATE_NO_WINDOW)
            .output()
            .map_err(|e| format!("tar_exec_failed: {e}"))?;
        if !out.status.success() {
            return Err(format!(
                "tar_extract_failed: {}",
                String::from_utf8_lossy(&out.stderr).trim()
            ));
        }
        Ok(())
    }

    pub fn stop_processes_under(install_dir: &Path) {
        let Ok(ps) = powershell_exe() else { return };
        let script = r#"
$target = [System.IO.Path]::GetFullPath($env:LICO_INSTALL_TARGET).TrimEnd('\') + '\'
Get-CimInstance Win32_Process -Filter "Name='lico.exe' OR Name='meshrix-entry.exe'" -ErrorAction SilentlyContinue |
  Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($target, [System.StringComparison]::OrdinalIgnoreCase) } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
"#;
        let _ = Command::new(ps)
            .args(["-NoLogo", "-NoProfile", "-NonInteractive", "-Command", script])
            .env("LICO_INSTALL_TARGET", install_dir)
            .creation_flags(CREATE_NO_WINDOW)
            .output();
    }

    pub fn register_user_installation(install_dir: &Path, meta: &PayloadMeta) -> Result<(), String> {
        let ps = powershell_exe()?;
        let script = r#"
$ErrorActionPreference = 'Stop'
$installDir = [System.IO.Path]::GetFullPath($env:LICO_INSTALL_DIR)
$helpersDir = Join-Path $installDir 'helpers'
$guiExe = Join-Path $installDir 'lico.exe'
$uninstallExe = Join-Path $installDir 'uninstall.exe'
$version = $env:LICO_PRODUCT_VERSION
$publisher = $env:LICO_PUBLISHER

# 1. User PATH (preserve unexpanded REG_EXPAND_SZ tokens)
$envKey = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
if ($null -eq $envKey) {
  $envKey = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment')
}
$rawPath = $envKey.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
$entries = @($rawPath -split ';' | Where-Object { $_.Trim().Length -gt 0 })
$exists = $entries | Where-Object { $_.Trim().TrimEnd('\') -ieq $helpersDir.TrimEnd('\') }
if (-not $exists) {
  $newPath = (@($entries) + $helpersDir) -join ';'
  $envKey.SetValue('Path', $newPath, [Microsoft.Win32.RegistryValueKind]::ExpandString)
}
$envKey.Close()

# 2. HKCU lico:// URI handler
$protoRoot = 'HKCU:\Software\Classes\lico'
New-Item -Path "$protoRoot\shell\open\command" -Force | Out-Null
Set-ItemProperty -Path $protoRoot -Name '(Default)' -Value 'URL:Lico Protocol'
Set-ItemProperty -Path $protoRoot -Name 'URL Protocol' -Value ''
Set-ItemProperty -Path "$protoRoot\DefaultIcon" -Name '(Default)' -Value "`"$guiExe`",0" -ErrorAction SilentlyContinue
New-Item -Path "$protoRoot\DefaultIcon" -Force | Out-Null
Set-ItemProperty -Path "$protoRoot\DefaultIcon" -Name '(Default)' -Value "`"$guiExe`",0"
Set-ItemProperty -Path "$protoRoot\shell\open\command" -Name '(Default)' -Value "`"$guiExe`" `"%1`""

# 3. HKCU Apps & Features Uninstall entry
$uninstKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Lico'
New-Item -Path $uninstKey -Force | Out-Null
Set-ItemProperty -Path $uninstKey -Name 'DisplayName' -Value 'Lico'
Set-ItemProperty -Path $uninstKey -Name 'DisplayVersion' -Value $version
Set-ItemProperty -Path $uninstKey -Name 'Publisher' -Value $publisher
Set-ItemProperty -Path $uninstKey -Name 'InstallLocation' -Value $installDir
Set-ItemProperty -Path $uninstKey -Name 'DisplayIcon' -Value $guiExe
Set-ItemProperty -Path $uninstKey -Name 'UninstallString' -Value "`"$uninstallExe`""
Set-ItemProperty -Path $uninstKey -Name 'QuietUninstallString' -Value "`"$uninstallExe`" --silent"
Set-ItemProperty -Path $uninstKey -Name 'NoModify' -Type DWord -Value 1
Set-ItemProperty -Path $uninstKey -Name 'NoRepair' -Type DWord -Value 1

# 4. Start Menu Shortcut
$programsDir = [Environment]::GetFolderPath('Programs')
if ($programsDir) {
  $lnkPath = Join-Path $programsDir 'Lico.lnk'
  $wsh = New-Object -ComObject WScript.Shell
  $sc = $wsh.CreateShortcut($lnkPath)
  $sc.TargetPath = $guiExe
  $sc.WorkingDirectory = $installDir
  $sc.Description = 'Lico'
  $sc.IconLocation = "$guiExe,0"
  $sc.Save()
}
"#;
        let out = Command::new(ps)
            .args(["-NoLogo", "-NoProfile", "-NonInteractive", "-Command", script])
            .env("LICO_INSTALL_DIR", install_dir)
            .env("LICO_PRODUCT_VERSION", &meta.product_version)
            .env("LICO_PUBLISHER", &meta.publisher)
            .creation_flags(CREATE_NO_WINDOW)
            .output()
            .map_err(|e| format!("register_user_install_exec_failed: {e}"))?;
        if !out.status.success() {
            return Err(format!(
                "register_user_install_failed: {}",
                String::from_utf8_lossy(&out.stderr).trim()
            ));
        }
        broadcast_environment_change();
        Ok(())
    }

    pub fn unregister_user_installation(install_dir: &Path) {
        let Ok(ps) = powershell_exe() else { return };
        let script = r#"
$ErrorActionPreference = 'SilentlyContinue'
$installDir = [System.IO.Path]::GetFullPath($env:LICO_INSTALL_DIR)
$helpersDir = Join-Path $installDir 'helpers'

$envKey = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
if ($null -ne $envKey) {
  $rawPath = $envKey.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
  $filtered = @($rawPath -split ';' | Where-Object { $_.Trim().Length -gt 0 -and ($_.Trim().TrimEnd('\') -ine $helpersDir.TrimEnd('\')) })
  $envKey.SetValue('Path', ($filtered -join ';'), [Microsoft.Win32.RegistryValueKind]::ExpandString)
  $envKey.Close()
}

Remove-Item -Path 'HKCU:\Software\Classes\lico' -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Lico' -Recurse -Force -ErrorAction SilentlyContinue
$programsDir = [Environment]::GetFolderPath('Programs')
if ($programsDir) {
  Remove-Item -LiteralPath (Join-Path $programsDir 'Lico.lnk') -Force -ErrorAction SilentlyContinue
}
"#;
        let _ = Command::new(ps)
            .args(["-NoLogo", "-NoProfile", "-NonInteractive", "-Command", script])
            .env("LICO_INSTALL_DIR", install_dir)
            .creation_flags(CREATE_NO_WINDOW)
            .output();
        broadcast_environment_change();
    }

    pub fn schedule_self_delete_on_exit(exe_path: &Path, install_dir: &Path) {
        let Ok(ps) = powershell_exe() else { return };
        let script = r#"
Start-Sleep -Seconds 2
Remove-Item -LiteralPath $env:LICO_SELF_EXE -Force -ErrorAction SilentlyContinue
if (Test-Path -LiteralPath $env:LICO_INSTALL_DIR) {
  $remaining = Get-ChildItem -LiteralPath $env:LICO_INSTALL_DIR -Force -ErrorAction SilentlyContinue
  if (-not $remaining) {
    Remove-Item -LiteralPath $env:LICO_INSTALL_DIR -Force -ErrorAction SilentlyContinue
  }
}
"#;
        let _ = Command::new(ps)
            .args(["-NoLogo", "-NoProfile", "-NonInteractive", "-Command", script])
            .env("LICO_SELF_EXE", exe_path)
            .env("LICO_INSTALL_DIR", install_dir)
            .current_dir(env::temp_dir())
            .creation_flags(CREATE_NO_WINDOW)
            .spawn();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sha256_matches_nist_vectors() {
        let mut empty = Sha256::new();
        empty.update(b"");
        assert_eq!(
            hex_encode(&empty.finalize()),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        );

        let mut abc = Sha256::new();
        abc.update(b"abc");
        assert_eq!(
            hex_encode(&abc.finalize()),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        );
    }

    #[test]
    fn verify_payload_roundtrip_on_synthetic_stub() {
        let dir = env::temp_dir().join(format!("lico-setup-test-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        let file_path = dir.join("setup.exe");

        let stub = b"MZ-synthetic-pe-stub-bytes-0123456789abcdef0123456789abcdef0123456789";
        let zip = b"PK\x03\x04-synthetic-zip-payload-content-for-digest-verification";
        let meta = br#"{"productName":"Lico","productVersion":"0.6.1","publisher":"Valorius","targetId":"windows-direct-x64"}"#;

        let mut hasher = Sha256::new();
        hasher.update(zip);
        let zip_sha = hasher.finalize();

        let mut out = File::create(&file_path).unwrap();
        out.write_all(stub).unwrap();
        out.write_all(zip).unwrap();
        out.write_all(meta).unwrap();
        out.write_all(&(meta.len() as u32).to_le_bytes()).unwrap();
        out.write_all(&zip_sha).unwrap();
        out.write_all(&(zip.len() as u64).to_le_bytes()).unwrap();
        out.write_all(TRAILER_MAGIC).unwrap();
        out.sync_all().unwrap();

        let verified = inspect_and_verify_payload(&file_path).unwrap();
        assert_eq!(verified.stub_len, stub.len() as u64);
        assert_eq!(verified.zip_len, zip.len() as u64);
        assert_eq!(verified.meta.product_version, "0.6.1");
        assert_eq!(verified.zip_sha256_hex, hex_encode(&zip_sha));

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn install_dir_guard_rejects_shallow_and_relative_paths() {
        assert!(validate_safe_install_dir(Path::new("relative/Lico")).is_err());
        let shallow = env::temp_dir()
            .ancestors()
            .last()
            .unwrap_or_else(|| Path::new("/"))
            .join("Lico");
        assert!(validate_safe_install_dir(&shallow).is_err());
        let deep = env::temp_dir().join("lico-safe-parent").join("Lico");
        assert!(validate_safe_install_dir(&deep).is_ok());
    }

    #[test]
    fn extract_embedded_zip_rejects_digest_mismatch_and_removes_temp_file() {
        let dir = env::temp_dir().join(format!("lico-setup-extract-test-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        let src = dir.join("setup.exe");
        let dest = dir.join("extracted.zip");

        let stub = b"MZ-stub";
        let zip = b"PK\x03\x04-payload-bytes";
        let mut out = File::create(&src).unwrap();
        out.write_all(stub).unwrap();
        out.write_all(zip).unwrap();
        out.sync_all().unwrap();

        let mut wrong_sha = [0u8; 32];
        wrong_sha[0] = 0xff;
        let err = extract_embedded_zip(&src, stub.len() as u64, zip.len() as u64, &wrong_sha, &dest)
            .unwrap_err();
        assert_eq!(err, "installer_payload_digest_mismatch");
        assert!(!dest.exists());

        let mut hasher = Sha256::new();
        hasher.update(zip);
        let good_sha = hasher.finalize();
        extract_embedded_zip(&src, stub.len() as u64, zip.len() as u64, &good_sha, &dest).unwrap();
        assert_eq!(fs::read(&dest).unwrap(), zip);

        let _ = fs::remove_dir_all(&dir);
    }
}
