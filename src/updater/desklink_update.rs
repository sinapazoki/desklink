// DESKLINK-BRAND: self-hosted in-app updates.
//
// The app reads <api-server>/update/latest.json from the DeskLink server, e.g.
//   {"build":202612031030,"version":"1.5.3-7","file":"DeskLink-202612031030-x86_64.exe",
//    "size":31457280,"sha256":"<64 hex>","notes":""}
// and, when the user presses "Update", downloads <api-server>/update/<file>, checks its
// size and SHA256, and hands it to RustDesk's own Windows update path (`--update`).
// The address is baked in from brand.env API_URL; after a domain change keep the old
// domain serving /update/ for a while so older installs can reach the new build.
//
// apply_brand.py copies this file to src/updater/desklink_update.rs and fills in BUILD.

use hbb_common::{bail, log, ResultType};
use serde_derive::Deserialize;
use std::sync::Mutex;

/// Build id of this app (UTC yyyymmddHHMM of the branding run).
pub const BUILD: u64 = 202612041200;

const MAX_SIZE: u64 = 512 * 1024 * 1024;

lazy_static::lazy_static! {
    static ref STATUS: Mutex<String> = Mutex::new(String::new());
    static ref BUSY: Mutex<bool> = Mutex::new(false);
}

#[derive(Deserialize)]
struct Manifest {
    build: u64,
    version: String,
    file: String,
    size: u64,
    sha256: String,
    #[serde(default)]
    notes: String,
}

/// Fixed at build time (brand.env API_URL), so updates keep coming from DeskLink's own
/// server even when a user points the app at their own ID/relay server.
const UPDATE_BASE: &str = "https://desk.task-manager.ir/update";

fn base_url() -> ResultType<String> {
    let base = UPDATE_BASE.trim_end_matches('/');
    if !base.starts_with("https://") {
        bail!("update server must use https: {base:?}");
    }
    Ok(base.to_owned())
}

fn valid_file_name(name: &str) -> bool {
    !name.is_empty()
        && name.len() <= 128
        && name
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.'))
        && !name.contains("..")
        && name.to_ascii_lowercase().ends_with(".exe")
}

fn fetch_manifest() -> ResultType<(String, Manifest)> {
    let base = base_url()?;
    let url = format!("{base}/latest.json");
    let client = crate::hbbs_http::create_http_client_with_url_strict(&url)?;
    let resp = client.get(&url).send()?;
    if !resp.status().is_success() {
        bail!("update check failed: HTTP {}", resp.status());
    }
    let bytes = resp.bytes()?;
    if bytes.len() > 64 * 1024 {
        bail!("update manifest too large");
    }
    let m: Manifest = serde_json::from_slice(&bytes)?;
    if !valid_file_name(&m.file) {
        bail!("invalid update file name: {:?}", m.file);
    }
    if m.sha256.len() != 64 || !m.sha256.chars().all(|c| c.is_ascii_hexdigit()) {
        bail!("invalid update sha256");
    }
    if m.size == 0 || m.size > MAX_SIZE {
        bail!("invalid update size: {}", m.size);
    }
    Ok((base, m))
}

fn set_status(s: &str) {
    *STATUS.lock().unwrap() = s.to_owned();
}

/// JSON for the UI: {"available":true,"version":"..","notes":".."}, or "" when there is
/// nothing to show (up to date, not supported here, or the server can't be reached).
pub fn check() -> String {
    if !cfg!(target_os = "windows") {
        return String::new();
    }
    match fetch_manifest() {
        Ok((_, m)) if m.build > BUILD => serde_json::json!({
            "available": true,
            "version": m.version,
            "notes": m.notes,
        })
        .to_string(),
        Ok(_) => String::new(),
        Err(e) => {
            log::info!("DeskLink update check: {e}");
            String::new()
        }
    }
}

/// "", "downloading", "installing", "error:<text>" — polled by the UI.
pub fn status() -> String {
    STATUS.lock().unwrap().clone()
}

pub fn install() {
    {
        let mut busy = BUSY.lock().unwrap();
        if *busy {
            return;
        }
        *busy = true;
    }
    set_status("downloading");
    std::thread::spawn(|| {
        if let Err(e) = install_() {
            log::error!("DeskLink update failed: {e}");
            set_status(&format!("error:{e}"));
        }
        *BUSY.lock().unwrap() = false;
    });
}

fn install_() -> ResultType<()> {
    let (base, m) = fetch_manifest()?;
    if m.build <= BUILD {
        set_status("");
        return Ok(());
    }
    let url = format!("{base}/{}", m.file);
    let path = std::env::temp_dir().join(&m.file);
    super::ensure_verified_update_artifact(&url, &path, m.size, &m.sha256)?;
    set_status("installing");
    #[cfg(target_os = "windows")]
    {
        // Same path RustDesk uses for its own updates: verified copy, then an elevated
        // "--update" run that replaces the installed app and starts it again.
        super::update_new_version(false, &m.version, &path, &m.sha256);
        Ok(())
    }
    #[cfg(not(target_os = "windows"))]
    {
        let _ = path;
        bail!("in-app update is only available on Windows")
    }
}
