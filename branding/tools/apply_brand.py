#!/usr/bin/env python3
"""Apply branding/brand.env to a RustDesk source tree.

    python3 branding/tools/apply_brand.py [--src PATH] [--allow-placeholders]

Every edit is anchored on exact upstream text and checked. If upstream code has changed
so that an anchor no longer matches, the script stops with a clear error instead of
producing a broken build. Running it twice is safe (each edit is skipped once applied).
"""
import argparse
import json
import re
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
BRAND_DIR = HERE.parent
ASSETS = BRAND_DIR / "assets"
GEN = ASSETS / "generated"
sys.path.insert(0, str(HERE))
from brandenv import load_brand  # noqa: E402

MARK = "DESKLINK-BRAND"  # marker written next to every code edit


class Patcher:
    def __init__(self, root: Path):
        self.root = root
        self.changed = 0
        self.skipped = 0

    def path(self, rel: str) -> Path:
        p = self.root / rel
        if not p.is_file():
            sys.exit(f"[error] missing file in source tree: {rel}")
        return p

    def replace(self, rel, old, new, done_if=None, count=1):
        """Replace `old` with `new` exactly `count` times. Skip if `done_if` (or `new`) is already there."""
        p = self.path(rel)
        text = p.read_text(encoding="utf-8")
        probe = done_if if done_if is not None else new
        if probe and probe in text:
            self.skipped += 1
            return
        n = text.count(old)
        if n != count:
            sys.exit(
                f"[error] {rel}: expected {count} match(es) of anchor, found {n}.\n"
                f"Anchor:\n{old}\n"
                "Upstream RustDesk changed here; update apply_brand.py for this version."
            )
        p.write_text(text.replace(old, new), encoding="utf-8")
        self.changed += 1

    def copy(self, src: Path, rel: str):
        dst = self.root / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)
        self.changed += 1

    def append(self, rel, text):
        """Append `text` once (skipped when it is already in the file)."""
        p = self.path(rel)
        cur = p.read_text(encoding="utf-8")
        if text.strip() in cur:
            self.skipped += 1
            return
        p.write_text(cur.rstrip("\n") + "\n" + text, encoding="utf-8")
        self.changed += 1


def argb(hex_rgb: str, alpha: str = "FF") -> str:
    return f"0x{alpha}{hex_rgb.lstrip('#').upper()}"


def brand_json(b: dict) -> dict:
    host = b["SERVER_HOST"]
    # Server fields are defaults, not locks: users may point the app at their own
    # ID/relay server (Settings > Network). Updates still come from API_URL (baked in).
    override = {
        # never offer upstream RustDesk downloads as "updates"
        "enable-check-update": "N",
        "allow-auto-update": "N",
    }
    default = {
        "custom-rendezvous-server": host,
        "relay-server": host,
        "key": b["SERVER_KEY"],
        "api-server": b["API_URL"],
        "allow-websocket": b["USE_WEBSOCKET"],
        "lang": b["DEFAULT_LANG"],
        "theme": b["DEFAULT_THEME"],
    }
    return {"app-name": b["APP_NAME"], "default-settings": default, "override-settings": override}


RUST_LOADER = '''/// {mark}: settings compiled into this build (branding/brand.env -> res/brand.json).
/// Runs once, before any config is read, so the app name and server settings
/// are in place for the config path, the service name and every connection.
pub fn apply_brand_config() {{
    static ONCE: std::sync::Once = std::sync::Once::new();
    ONCE.call_once(|| {{
        const BRAND: &[u8] = include_bytes!("../res/brand.json");
        apply_custom_client_json(BRAND);
        if let Ok(v) = serde_json::from_slice::<serde_json::Value>(BRAND) {{
            if let Some(host) = v
                .pointer("/default-settings/custom-rendezvous-server")
                .and_then(|x| x.as_str())
            {{
                if !host.is_empty() {{
                    *config::PROD_RENDEZVOUS_SERVER.write().unwrap() = host.to_owned();
                }}
            }}
        }}
    }});
}}

#[inline]
pub fn is_empty_uni_link('''


def patch_rust(p: Patcher):
    f = "src/common.rs"
    p.replace(f, "pub fn load_custom_client() {\n",
              f"pub fn load_custom_client() {{\n    apply_brand_config(); // {MARK}\n")
    p.replace(f, "pub fn read_custom_client(config: &str) {\n",
              f"pub fn read_custom_client(config: &str) {{\n    apply_brand_config(); // {MARK}\n")
    p.replace(
        f,
        "    let Ok(mut data) =\n"
        "        serde_json::from_slice::<std::collections::HashMap<String, serde_json::Value>>(&data)\n"
        "    else {\n",
        "    apply_custom_client_json(&data);\n"
        "}\n\n"
        f"// {MARK}: split out so the built-in brand config can reuse it without a signature.\n"
        "fn apply_custom_client_json(data: &[u8]) {\n"
        "    let Ok(mut data) =\n"
        "        serde_json::from_slice::<std::collections::HashMap<String, serde_json::Value>>(data)\n"
        "    else {\n",
        done_if="fn apply_custom_client_json(data: &[u8]) {",
    )
    p.replace(f, "#[inline]\npub fn is_empty_uni_link(", RUST_LOADER.format(mark=MARK),
              done_if="pub fn apply_brand_config()")


def patch_flutter_theme(p: Patcher, b: dict):
    f = "flutter/lib/common.dart"
    a, al = b["ACCENT"], b["ACCENT_LIGHT"]
    p.replace(
        f,
        "  static const Color accent = Color(0xFF0071FF);\n"
        "  static const Color accent50 = Color(0x770071FF);\n"
        "  static const Color accent80 = Color(0xAA0071FF);\n",
        f"  // {MARK}: brand colours\n"
        f"  static const Color accent = Color({argb(a)});\n"
        f"  static const Color accent50 = Color({argb(a, '77')});\n"
        f"  static const Color accent80 = Color({argb(a, 'AA')});\n"
        f"  static const Color accentLight = Color({argb(al)});\n",
        done_if=f"// {MARK}: brand colours",
    )
    p.replace(f, "  static const Color idColor = Color(0xFF00B6F0);\n",
              f"  static const Color idColor = Color({argb(a)}); // {MARK}\n")
    p.replace(f, "  static const Color button = Color(0xFF2C8CFF);\n",
              f"  static const Color button = Color({argb(a)}); // {MARK}\n")
    p.replace(f, "        primary: Colors.blue, secondary: accent, background: grayBg),\n",
              f"        primary: accent, secondary: accent, background: grayBg), // {MARK}\n")
    p.replace(f, "    colorScheme: ColorScheme.dark(\n      primary: Colors.blue,\n",
              f"    colorScheme: ColorScheme.dark(\n      primary: accentLight, // {MARK}\n")
    # Persian-friendly UI font
    p.replace(f, "    useMaterial3: false,\n    brightness: Brightness.light,\n",
              f"    useMaterial3: false,\n    brightness: Brightness.light,\n    fontFamily: 'Vazirmatn', // {MARK}\n",
              done_if="brightness: Brightness.light,\n    fontFamily: 'Vazirmatn'")
    p.replace(f, "    useMaterial3: false,\n    brightness: Brightness.dark,\n",
              f"    useMaterial3: false,\n    brightness: Brightness.dark,\n    fontFamily: 'Vazirmatn', // {MARK}\n",
              done_if="brightness: Brightness.dark,\n    fontFamily: 'Vazirmatn'")


def patch_fonts(p: Patcher):
    for w in ("Regular", "Medium", "Bold"):
        p.copy(ASSETS / "fonts" / f"Vazirmatn-{w}.ttf", f"flutter/assets/fonts/Vazirmatn-{w}.ttf")
    p.copy(ASSETS / "fonts" / "OFL.txt", "flutter/assets/fonts/Vazirmatn-OFL.txt")
    p.replace(
        "flutter/pubspec.yaml",
        "  fonts:\n    - family: GestureIcons\n",
        "  fonts:\n"
        f"    # {MARK}: UI font\n"
        "    - family: Vazirmatn\n"
        "      fonts:\n"
        "        - asset: assets/fonts/Vazirmatn-Regular.ttf\n"
        "        - asset: assets/fonts/Vazirmatn-Medium.ttf\n"
        "          weight: 500\n"
        "        - asset: assets/fonts/Vazirmatn-Bold.ttf\n"
        "          weight: 700\n"
        "    - family: GestureIcons\n",
        done_if=f"# {MARK}: UI font",
    )


def patch_icons(p: Patcher):
    if not (GEN / "icon.png").is_file():
        sys.exit("[error] branding/assets/generated is missing: run branding/tools/make_icons.py first")
    for name in ("icon.png", "icon.ico", "tray-icon.ico", "32x32.png", "64x64.png",
                 "128x128.png", "128x128@2x.png"):
        p.copy(GEN / name, f"res/{name}")
    p.copy(GEN / "icon.png", "res/mac-icon.png")
    svg = GEN / "logo.svg" if (GEN / "logo.svg").is_file() else ASSETS / "logo.svg"
    p.copy(svg, "res/logo.svg")
    p.copy(GEN / "icon.ico", "flutter/windows/runner/resources/app_icon.ico")
    p.copy(svg, "flutter/assets/icon.svg")
    p.copy(GEN / "icon.png", "flutter/assets/icon.png")
    p.copy(GEN / "logo_light.png", "flutter/assets/logo_light.png")
    p.copy(GEN / "logo_dark.png", "flutter/assets/logo_dark.png")
    for d in ("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"):
        for n in ("ic_launcher", "ic_launcher_round", "ic_launcher_foreground"):
            p.copy(GEN / "android" / f"mipmap-{d}" / f"{n}.png",
                   f"flutter/android/app/src/main/res/mipmap-{d}/{n}.png")


def patch_names(p: Patcher, b: dict):
    name, company, desc = b["APP_NAME"], b["COMPANY"], b["DESCRIPTION"]
    rc = "flutter/windows/runner/Runner.rc"
    p.replace(rc, 'VALUE "CompanyName", "Purslane Tech Pte. Ltd." "\\0"',
              f'VALUE "CompanyName", "{company}" "\\0"')
    p.replace(rc, 'VALUE "FileDescription", "RustDesk Remote Desktop" "\\0"',
              f'VALUE "FileDescription", "{desc}" "\\0"')
    p.replace(rc, 'VALUE "ProductName", "RustDesk" "\\0"', f'VALUE "ProductName", "{name}" "\\0"')
    p.replace(rc, 'VALUE "LegalCopyright", "Copyright © 2026 Purslane Tech Pte. Ltd. All rights reserved." "\\0"',
              f'VALUE "LegalCopyright", "{company}. Based on RustDesk (AGPL-3.0)." "\\0"')
    man = "flutter/android/app/src/main/AndroidManifest.xml"
    p.replace(man, 'android:label="RustDesk Input"', f'android:label="{name} Input"')
    p.replace(man, 'android:label="RustDesk"', f'android:label="{name}"')
    p.replace("flutter/android/app/src/main/res/values/ic_launcher_background.xml",
              '<color name="ic_launcher_background">#ffffff</color>',
              f'<color name="ic_launcher_background">{b["ACCENT_DARK"]}</color>')
    p.replace("res/rustdesk.desktop", "Name=RustDesk\n", f"Name={name}\n")


def patch_windows_install(p: Patcher):
    # First install copies rustdesk.exe but starts {APP_NAME}.exe; add the rename step
    # that upstream only runs on updates.
    f = "src/platform/windows.rs"
    p.replace(f, 'md \\"{path}\\"\n{copy_exe}\nreg add {subkey} /f\n',
              'md \\"{path}\\"\n{copy_exe}\n{rename_exe}\nreg add {subkey} /f\n',
              done_if='{copy_exe}\n{rename_exe}\nreg add {subkey} /f\n')
    p.replace(f, "        copy_exe = copy_exe_cmd(&src_exe, &exe, &path)?,\n"
                 "        import_config = get_import_config(&exe),\n",
              "        copy_exe = copy_exe_cmd(&src_exe, &exe, &path)?,\n"
              f"        rename_exe = rename_exe_cmd(&src_exe, &path)?, // {MARK}\n"
              "        import_config = get_import_config(&exe),\n")


def patch_desklink_ui(p: Patcher, b: dict):
    # New glass home screen, as a part file of the upstream home page so all its
    # logic (install cards, password, status) is reused; upstream layout stays reachable.
    p.copy(BRAND_DIR / "flutter" / "desklink_home.dart",
           "flutter/lib/desktop/pages/desklink_home.dart")
    home = p.path("flutter/lib/desktop/pages/desklink_home.dart")
    home.write_text(home.read_text(encoding="utf-8")
                    .replace("__DESKLINK_HOST__", b["SERVER_HOST"])
                    .replace("__DESKLINK_API__", b["API_URL"].rstrip("/")), encoding="utf-8")
    f = "flutter/lib/desktop/pages/desktop_home_page.dart"
    p.replace(f, "import '../widgets/button.dart';\n",
              "import '../widgets/button.dart';\n"
              f"// {MARK}: DeskLink home\n"
              "import 'dart:ui' as ui;\n"
              "import 'package:flutter_hbb/common/widgets/peer_tab_page.dart';\n"
              "import 'package:flutter_hbb/models/peer_model.dart';\n"
              "import 'package:flutter_hbb/common/widgets/desklink_ui.dart';\n"
              "import 'package:flutter_hbb/common/widgets/peers_view.dart';\n"
              "import 'package:flutter_hbb/common/widgets/address_book.dart';\n"
              "import 'package:flutter_hbb/common/widgets/login.dart';\n"
              "\npart 'desklink_home.dart';\n",
              done_if="part 'desklink_home.dart';")
    p.replace(f, "    super.build(context);\n"
                 "    final isIncomingOnly = bind.isIncomingOnly();\n"
                 "    return _buildBlock(\n",
              "    super.build(context);\n"
              "    final isIncomingOnly = bind.isIncomingOnly();\n"
              f"    if (!isIncomingOnly) return _buildBlock(child: buildDeskLinkHome(context)); // {MARK}\n"
              "    return _buildBlock(\n")
    # Install / help cards: DeskLink glass card instead of the pink gradient.
    p.replace(f, """              decoration: BoxDecoration(
                  gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color.fromARGB(255, 226, 66, 188),
                  Color.fromARGB(255, 244, 114, 124),
                ],
              )),
              padding: EdgeInsets.all(20),""",
              """              decoration: BoxDecoration( // DESKLINK-BRAND card
                  color: const Color(0x2214A89B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0x6614A89B))),
              padding: EdgeInsets.fromLTRB(20, 16, 20, 16),""")
    p.replace(f, """                                      width: 150,
                                      padding: 8,
                                      isOutline: true,
                                      text: translate(btnText),
                                      textColor: Colors.white,
                                      borderColor: Colors.white,
                                      textSize: 20,
                                      radius: 10,""",
              """                                      width: 150,
                                      padding: 8,
                                      isOutline: false,
                                      text: translate(btnText),
                                      textColor: Colors.white,
                                      borderColor: const Color(0xFF14A89B),
                                      textSize: 15,
                                      radius: 12,""")
    fa = "src/lang/fa.rs"
    p.replace(fa, '("install_tip", "لطفا برنامه را نصب کنید UAC و جلوگیری از خطای RustDesk برای راحتی در استفاده از نرم افزار"),',
              '("install_tip", "برای اینکه RustDesk همیشه درست کار کند و پنجره‌های تأیید ویندوز (UAC) مزاحم اتصال نشوند، آن را روی این سیستم نصب کنید."),')
    p.replace(fa, '("install_daemon_tip", "برای شروع در هنگام راه اندازی، باید سرویس سیستم را نصب کنید"),',
              '("install_daemon_tip", "برای اینکه RustDesk با روشن شدن سیستم خودکار اجرا شود، سرویس آن را نصب کنید."),')


def build_id() -> int:
    f = BRAND_DIR / "build_id"
    s = f.read_text(encoding="utf-8").strip() if f.is_file() else "0"
    if not s.isdigit():
        sys.exit(f"[error] branding/build_id must be digits, got {s!r}")
    return int(s)


def patch_desklink_update(p: Patcher, b: dict):
    # Self-hosted in-app updates: a child module of upstream's updater (so it can reuse the
    # verified download and the Windows "--update" install), plus two keys on the existing
    # generic FFI calls, so no new bridge functions are needed.
    src = (BRAND_DIR / "rust" / "desklink_update.rs").read_text(encoding="utf-8")
    dst = p.root / "src" / "updater" / "desklink_update.rs"
    dst.parent.mkdir(parents=True, exist_ok=True)
    api = b["API_URL"].rstrip("/")
    dst.write_text(src.replace("__DESKLINK_BUILD__", str(build_id()))
                   .replace("__DESKLINK_UPDATE_BASE__", api + "/update"), encoding="utf-8")
    p.changed += 1
    p.replace("src/updater.rs", "mod artifact;\nmod download;\n",
              f"mod artifact;\nmod download;\npub mod desklink_update; // {MARK}\n")
    f = "src/flutter_ffi.rs"
    p.replace(f, "pub fn main_get_common(key: String) -> String {\n",
              "pub fn main_get_common(key: String) -> String {\n"
              f"    // {MARK}: in-app updates\n"
              "    #[cfg(not(any(target_os = \"android\", target_os = \"ios\")))]\n"
              "    if key == \"desklink-update-check\" {\n"
              "        return crate::updater::desklink_update::check();\n"
              "    }\n")
    p.replace(f, "pub fn main_get_common_sync(key: String) -> SyncReturn<String> {\n",
              "pub fn main_get_common_sync(key: String) -> SyncReturn<String> {\n"
              f"    // {MARK}: in-app updates\n"
              "    #[cfg(not(any(target_os = \"android\", target_os = \"ios\")))]\n"
              "    if key == \"desklink-update-status\" {\n"
              "        return SyncReturn(crate::updater::desklink_update::status());\n"
              "    }\n")
    p.replace(f, "pub fn main_set_common(_key: String, _value: String) {\n",
              "pub fn main_set_common(_key: String, _value: String) {\n"
              f"    // {MARK}: in-app updates\n"
              "    #[cfg(not(any(target_os = \"android\", target_os = \"ios\")))]\n"
              "    if _key == \"desklink-update-install\" {\n"
              "        crate::updater::desklink_update::install();\n"
              "        return;\n"
              "    }\n")



def dl_servers_dart(b: dict) -> str:
    """Dart list literal of [host, Persian label, English label] for the main server and
    the backup servers, in priority order. GATEWAY_HOST is a comma list of
    host=FaLabel/EnLabel entries; MAIN_LABEL labels the main server."""
    def esc(x):
        return x.replace("\\", "\\\\").replace("'", "\\'")
    main_fa, _, main_en = b.get("MAIN_LABEL", "ایران/Iran").partition("/")
    rows = [(b["SERVER_HOST"], main_fa, main_en or main_fa)]
    for part in b.get("GATEWAY_HOST", "").split(","):
        part = part.strip()
        if not part:
            continue
        host, _, label = part.partition("=")
        fa, _, en = (label or host).partition("/")
        rows.append((host.strip(), fa.strip(), (en or fa).strip()))
    return "[" + ", ".join(f"['{esc(h)}', '{esc(f)}', '{esc(e)}']" for h, f, e in rows) + "]"


def patch_desklink_gateway(p: Patcher, b: dict):
    # Relay addresses go through the gateway server while the app uses it (see the .rs).
    src = (BRAND_DIR / "rust" / "desklink_gateway.rs").read_text(encoding="utf-8")
    (p.root / "src" / "desklink_gateway.rs").write_text(
        src.replace("__DESKLINK_HOST__", b["SERVER_HOST"])
           .replace("__DESKLINK_IP__", b.get("SERVER_IP", ""))
           .replace("__DESKLINK_GATEWAY__", b.get("GATEWAY_HOST", "").split(",")[0].split("=")[0].strip()), encoding="utf-8")
    p.changed += 1
    p.replace("src/lib.rs", "mod rendezvous_mediator;\n",
              f"mod rendezvous_mediator;\npub mod desklink_gateway; // {MARK}\n")
    p.replace("src/client.rs",
              "        let relay_server = check_port(relay_server, RELAY_PORT);\n",
              "        let relay_server = check_port(relay_server, RELAY_PORT);\n"
              f"        let relay_server = crate::desklink_gateway::route(relay_server); // {MARK}\n")
    p.replace("src/server.rs",
              "    let relay_server = crate::check_port(relay_server, RELAY_PORT);\n",
              "    let relay_server = crate::check_port(relay_server, RELAY_PORT);\n"
              f"    let relay_server = crate::desklink_gateway::route(relay_server); // {MARK}\n")


def patch_desklink_menu(p: Patcher):
    # Card / context menus: Persian text showed only its dots. Give the entries the app
    # font and the theme's text colour explicitly instead of the large-title style.
    p.replace("flutter/lib/desktop/widgets/popup_menu.dart",
              "  enabledStyle(BuildContext context) => TextStyle(\n"
              "      color: Theme.of(context).textTheme.titleLarge?.color,\n",
              "  enabledStyle(BuildContext context) => TextStyle( // " + MARK + "\n"
              "      fontFamily: 'Vazirmatn',\n"
              "      color: Theme.of(context).brightness == Brightness.dark\n"
              "          ? const Color(0xFFEAF1F0)\n"
              "          : const Color(0xFF11201F),\n")

def patch_android_id(p: Patcher, b: dict):
    # Own Android package id, so DeskLink installs beside (not over) official RustDesk.
    # Only applicationId changes; namespace and Kotlin packages stay as upstream.
    app_id = b.get("ANDROID_ID") or "ir.desklink.app"
    if not re.fullmatch(r"[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+", app_id):
        sys.exit(f"[error] ANDROID_ID must look like ir.desklink.app, got {app_id!r}")
    p.replace("flutter/android/app/build.gradle", 'applicationId "com.carriez.flutter_hbb"',
              f'applicationId "{app_id}"')


KT_OLD = '''                "on_voice_call_started" -> {
                    onVoiceCallStarted()
                }
'''
KT_NEW = '''                "dl_install_apk" -> { // DESKLINK-BRAND
                    try {
                        if (android.os.Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                            startActivity(Intent(android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                android.net.Uri.parse("package:$packageName")))
                            result.success(false)
                        } else {
                            val uri = androidx.core.content.FileProvider.getUriForFile(
                                this, "$packageName.dlfiles", java.io.File(call.arguments as String))
                            startActivity(Intent(Intent.ACTION_VIEW)
                                .setDataAndType(uri, "application/vnd.android.package-archive")
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
                            result.success(true)
                        }
                    } catch (e: Exception) {
                        result.error("-1", e.toString(), null)
                    }
                }
''' + KT_OLD


def patch_android_update(p: Patcher):
    # Android in-app update: install the downloaded APK through a FileProvider.
    man = "flutter/android/app/src/main/AndroidManifest.xml"
    perm = '    <uses-permission android:name="android.permission.INTERNET" />\n'
    p.replace(man, perm, perm + '    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES" /> <!-- DESKLINK-BRAND -->\n',
              done_if="REQUEST_INSTALL_PACKAGES")
    p.replace(man, "    </application>\n",
              '        <provider android:name="androidx.core.content.FileProvider" android:authorities="${applicationId}.dlfiles"\n'
              '            android:exported="false" android:grantUriPermissions="true"> <!-- DESKLINK-BRAND -->\n'
              '            <meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/dl_file_paths" />\n'
              '        </provider>\n    </application>\n',
              done_if='@xml/dl_file_paths')
    xml = p.root / "flutter/android/app/src/main/res/xml/dl_file_paths.xml"
    xml.parent.mkdir(parents=True, exist_ok=True)
    xml.write_text('<?xml version="1.0" encoding="utf-8"?>\n<paths>\n    <cache-path name="dl_update" path="dl_update/" />\n</paths>\n', encoding="utf-8")
    p.replace("flutter/android/app/src/main/kotlin/com/carriez/flutter_hbb/MainActivity.kt",
              KT_OLD, KT_NEW, done_if='"dl_install_apk"')


def patch_desklink_settings(p: Patcher, b: dict):
    # DeskLink About page, and right-to-left layout of the main window when the app
    # language is Persian (settings included). Remote-session windows keep upstream layout.
    p.copy(BRAND_DIR / "flutter" / "desklink_about.dart",
           "flutter/lib/desktop/pages/desklink_about.dart")
    about = p.path("flutter/lib/desktop/pages/desklink_about.dart")
    about.write_text(about.read_text(encoding="utf-8")
                     .replace("__DESKLINK_HOST__", b["SERVER_HOST"]), encoding="utf-8")
    f = "flutter/lib/desktop/pages/desktop_setting_page.dart"
    p.replace(f, "import '../../common/widgets/login.dart';\n",
              "import '../../common/widgets/login.dart';\nimport '../../common/widgets/desklink_ui.dart';\n"
              "import '../../common/formatter/id_formatter.dart';\nimport '../widgets/tabbar_widget.dart';\nimport 'dart:ui' as ui;\n\npart 'desklink_about.dart'; // " + MARK + "\n",
              done_if="part 'desklink_about.dart';")
    p.copy(BRAND_DIR / "flutter" / "desklink_settings.dart",
           "flutter/lib/desktop/pages/desklink_settings.dart")
    p.replace(f, "part 'desklink_about.dart'; // " + MARK + "\n",
              "part 'desklink_about.dart'; // " + MARK + "\npart 'desklink_settings.dart'; // " + MARK + "\n",
              done_if="part 'desklink_settings.dart';")
    p.replace(f, "  Widget build(BuildContext context) {\n    super.build(context);\n    return Scaffold(\n      backgroundColor: Theme.of(context).colorScheme.background,\n",
              "  Widget build(BuildContext context) {\n    super.build(context);\n"
              f"    if (_dlSettingsOn) return _dlSettingsShell(context); // {MARK}\n"
              "    return Scaffold(\n      backgroundColor: Theme.of(context).colorScheme.background,\n")
    p.replace(f, "Widget _Card(\n    {required String title,\n    required List<Widget> children,\n    List<Widget>? title_suffix}) {\n",
              "Widget _Card(\n    {required String title,\n    required List<Widget> children,\n    List<Widget>? title_suffix}) {\n"
              f"  if (_dlSettingsOn) return _dlCard(title, children, title_suffix); // {MARK}\n")
    p.replace(f, "  return GestureDetector(\n    child: Obx(\n      () => Row(\n        children: [\n          Checkbox(",
              f"  if (_dlSettingsOn) {{ // {MARK}\n"
              "    return _dlOptionRow(context, label, key, ref,\n"
              "        enabled && !isOptFixed ? (v) => onChanged(v) : null, trailing, enabled);\n  }\n"
              "  return GestureDetector(\n    child: Obx(\n      () => Row(\n        children: [\n          Checkbox(")
    p.replace(f, "    return _Card(title: 'Theme', children: [\n      _Radio<String>(context,\n",
              f"    if (_dlSettingsOn) {{ // {MARK}\n"
              "      return _Card(title: 'Theme', children: [\n"
              "        _dlThemeTiles(context, current, isOptFixed ? null : onChanged)\n      ]);\n    }\n"
              "    return _Card(title: 'Theme', children: [\n      _Radio<String>(context,\n")
    p.replace(f, "          children: [\n            _lock(locked, 'Unlock Security Settings', () {\n",
              f"          children: [\n            if (_dlSettingsOn) const _DLSecurityStatus(), // {MARK}\n"
              "            _lock(locked, 'Unlock Security Settings', () {\n")
    p.replace(f, "class _AboutState extends State<_About> {\n  @override\n  Widget build(BuildContext context) {\n",
              "class _AboutState extends State<_About> {\n  @override\n  Widget build(BuildContext context) {\n"
              f"    if (_dlAboutEnabled) return const _DLAbout(); // {MARK}\n")
    m = "flutter/lib/main.dart"
    p.replace(m, "                  child = _keepScaleBuilder(context, child);\n",
              "                  child = _keepScaleBuilder(context, child);\n"
              f"                  child = _dlDirectionality(child); // {MARK}\n")
    p.replace(m, "                      child: child ?? Container(),\n",
              f"                      child: _dlDirectionality(child), // {MARK}\n")
    p.append(m, "\n// " + MARK + ": right-to-left layout when the app language is Persian.\n"
             "Widget _dlDirectionality(Widget? child) {\n"
             "  final c = child ?? Container();\n"
             "  if (isWeb || (isDesktop && desktopType != DesktopType.main)) return c;\n"
             "  final l = bind.mainGetLocalOption(key: 'lang');\n"
             "  final fa = l == 'fa' ||\n"
             "      ((l.isEmpty || l == 'default') &&\n"
             "          Platform.localeName.toLowerCase().startsWith('fa'));\n"
             "  return Directionality(\n"
             "      textDirection: fa ? TextDirection.rtl : TextDirection.ltr, child: c);\n"
             "}\n")


def patch_desklink_peers(p: Patcher):
    # DeskLink peer cards with screen previews, chip filters and connection history.
    w = "flutter/lib/common/widgets/"
    p.copy(BRAND_DIR / "flutter" / "desklink_ui.dart", w + "desklink_ui.dart")
    net = p.root / (w + "desklink_net.dart")
    net.write_text((BRAND_DIR / "flutter" / "desklink_net.dart").read_text(encoding="utf-8")
                   .replace("__DESKLINK_HOST__", BRAND[0]["SERVER_HOST"])
                   .replace("__DESKLINK_SERVERS__", dl_servers_dart(BRAND[0]))
                   .replace("__DESKLINK_KEY__", BRAND[0]["SERVER_KEY"])
                   .replace("__DESKLINK_BUILD__", str(build_id())), encoding="utf-8")
    p.changed += 1
    wol = p.root / (w + "desklink_wol.dart")
    wol.write_text((BRAND_DIR / "flutter" / "desklink_wol.dart").read_text(encoding="utf-8")
                   .replace("__DESKLINK_API__", API_BASE[0]), encoding="utf-8")
    p.changed += 1
    # Remote wake cards at the top of Settings > Network (desktop).
    p.replace("flutter/lib/desktop/pages/desktop_setting_page.dart",
              "    return ListView(controller: scrollController, children: [\n      _lock(locked, 'Unlock Network Settings', () {",
              f"    return ListView(controller: scrollController, children: [\n      const DLWolSettings(), // {MARK}\n      _lock(locked, 'Unlock Network Settings', () {{")
    p.copy(BRAND_DIR / "flutter" / "desklink_peer_card.dart", w + "desklink_peer_card.dart")
    f = w + "peer_card.dart"
    p.replace(f, "import 'dart:math' as math;\n",
              "import 'dart:math' as math;\n"
              f"import 'desklink_ui.dart'; // {MARK}\n\npart 'desklink_peer_card.dart'; // {MARK}\n",
              done_if="part 'desklink_peer_card.dart';")
    p.replace(f, "  Widget _buildPeerCard(\n      BuildContext context, Peer peer, Rx<BoxDecoration?> deco) {\n",
              "  Widget _buildPeerCard(\n      BuildContext context, Peer peer, Rx<BoxDecoration?> deco) {\n"
              f"    if (!isWeb) return _dlCard(context, peer); // {MARK}\n")
    f = w + "peers_view.dart"
    p.replace(f, "import 'peer_card.dart';\n",
              f"import 'peer_card.dart';\nimport 'desklink_ui.dart'; // {MARK}\n")
    p.replace(f, "width: 220, height: 140, child: visibilityChild)",
              f"width: 252, height: 204, child: visibilityChild) // {MARK}")
    p.replace(f, "      peers = peers.where((peer) => widget.peerFilter!(peer)).toList();\n    }\n",
              "      peers = peers.where((peer) => widget.peerFilter!(peer)).toList();\n    }\n"
              "    if (widget.peers.name == PeersModelName.recent) {\n"
              f"      peers = peers.where(dlPeerFilter).toList(); // {MARK}\n    }}\n")
    p.copy(BRAND_DIR / "flutter" / "desklink_address_book.dart", w + "desklink_address_book.dart")
    f = w + "address_book.dart"
    p.replace(f, "import 'login.dart';\n",
              f"import 'login.dart';\nimport 'desklink_ui.dart'; // {MARK}\n\npart 'desklink_address_book.dart'; // {MARK}\n",
              done_if="part 'desklink_address_book.dart';")
    p.replace(f, "  Widget _buildAddressBookLandscape() {\n",
              "  Widget _buildAddressBookLandscape() {\n"
              f"    if (!isWeb) return _dlAbLandscape(); // {MARK}\n")
    f = "flutter/lib/models/model.dart"
    p.replace(f, "import '../common.dart';\n",
              f"import '../common.dart';\nimport '../common/widgets/desklink_ui.dart'; // {MARK}\n")
    p.replace(f, "      connType = ConnType.defaultConn;\n      canvasModel.id = id;\n",
              "      connType = ConnType.defaultConn;\n      canvasModel.id = id;\n"
              f"      dlSessionStarted(id); // {MARK}\n"
              f"      imageModel.addCallbackOnFirstImage((_) {{ dlScheduleThumb(this, id); dlMobileFit(this); }}); // {MARK}\n")
    p.replace(f, "  Future<void> close({bool closeSession = true}) async {\n    closed = true;\n",
              "  Future<void> close({bool closeSession = true}) async {\n    closed = true;\n"
              f"    if (connType == ConnType.defaultConn) dlSessionEnded(imageModel.id); // {MARK}\n")
    p.replace(f, "      Map<String, dynamic> evt, SessionID sessionId, String peerId) {\n    timerScreenshot?.cancel();\n",
              "      Map<String, dynamic> evt, SessionID sessionId, String peerId) {\n"
              f"    if (dlHandleThumbScreenshot(evt, sessionId)) return; // {MARK}\n"
              "    timerScreenshot?.cancel();\n")


def patch_desklink_toolbar(p: Patcher):
    # Glass session toolbar with labels and peer info; menus and actions unchanged.
    p.copy(BRAND_DIR / "flutter" / "desklink_toolbar.dart",
           "flutter/lib/desktop/widgets/desklink_toolbar.dart")
    f = "flutter/lib/desktop/widgets/remote_toolbar.dart"
    p.replace(f, "import 'package:flutter_hbb/common/widgets/custom_scale_base.dart';\n",
              "import 'package:flutter_hbb/common/widgets/custom_scale_base.dart';\n"
              f"import 'dart:ui' as ui; // {MARK}\n\npart 'desklink_toolbar.dart'; // {MARK}\n",
              done_if="part 'desklink_toolbar.dart';")
    p.replace(f, "  static const Color blueColor = MyTheme.button;\n  static const Color hoverBlueColor = MyTheme.accent;\n"
                 "  static Color inactiveColor = Colors.grey[800]!;\n  static Color hoverInactiveColor = Colors.grey[850]!;\n\n"
                 "  static const Color redColor = Colors.redAccent;\n  static const Color hoverRedColor = Colors.red;\n",
              f"  // {MARK}: glass toolbar colors\n"
              "  static const Color blueColor = Color(0x0AFFFFFF);\n  static const Color hoverBlueColor = Color(0x4714A89B);\n"
              "  static Color inactiveColor = const Color(0x0AFFFFFF);\n  static Color hoverInactiveColor = const Color(0x29FFFFFF);\n\n"
              "  static const Color redColor = Color(0xE6EB5050);\n  static const Color hoverRedColor = Color(0xFFEB5050);\n")
    p.replace(f, "  static const double buttonSize = 32;\n  static const double buttonHMargin = 2;\n"
                 "  static const double buttonVMargin = 6;\n  static const double iconRadius = 8;\n",
              f"  static const double buttonSize = 36; // {MARK}\n  static const double buttonHMargin = 3;\n"
              "  static const double buttonVMargin = 6;\n  static const double iconRadius = 11;\n")
    p.replace(f, "  static double menuBorderRadius = isWindows ? 5.0 : 7.0;\n",
              f"  static double menuBorderRadius = 14.0; // {MARK}\n")
    p.replace(f, "  Widget _buildToolbar(\n      BuildContext context, _ToolbarEdge edge, bool isHorizontal) {\n"
                 "    final List<Widget> toolbarItems = [];\n    toolbarItems.add(_PinMenu(state: widget.state));\n",
              "  Widget _buildToolbar(\n      BuildContext context, _ToolbarEdge edge, bool isHorizontal) {\n"
              f"    _dlLabels = false; // {MARK}: icons only, names in tooltips\n"
              "    final List<Widget> toolbarItems = [];\n    toolbarItems.add(_PinMenu(state: widget.state));\n"
              f"    if (isHorizontal) toolbarItems.add(_DLSessionInfo(id: widget.id, ffi: widget.ffi)); // {MARK}\n")
    p.replace(f, "    final toolbarBorderRadius = BorderRadius.all(Radius.circular(4.0));",
              f"    final toolbarBorderRadius = BorderRadius.all(Radius.circular(18.0)); // {MARK}")
    p.replace(f, "    final toolbarMaterial = Material(\n      elevation: _ToolbarTheme.elevation,",
              f"    final toolbarMaterial = _dlGlassBar(toolbarBorderRadius, Material( // {MARK}\n      elevation: 0,")
    p.replace(f, "      color: Theme.of(context)\n          .menuBarTheme\n          .style\n          ?.backgroundColor\n"
                 "          ?.resolve(MaterialState.values.toSet()),\n      child: SingleChildScrollView(\n        scrollDirection: innerAxis,",
              f"      color: Colors.transparent, // {MARK}\n      child: SingleChildScrollView(\n        scrollDirection: innerAxis,")
    p.replace(f, "    );\n    final handle = _buildDraggableCollapse(context, edge, isHorizontal);",
              f"    )); // {MARK}\n    final handle = _buildDraggableCollapse(context, edge, isHorizontal);")
    p.replace(f, "              color: display.value == i ? activeBgColor : Colors.white,\n",
              f"              color: display.value == i ? const Color(0xFF14A89B) : const Color(0x26FFFFFF), // {MARK}\n")
    p.replace(f, "                color: display.value == i\n                    ? activeTextColor\n                    : _ToolbarTheme.inactiveColor,\n",
              f"                color: display.value == i // {MARK}\n                    ? Colors.white\n                    : const Color(0xFFAEBBBB),\n")
    p.replace(f, "          color: i == curDisplay\n              ? _ToolbarTheme.blueColor\n              : _ToolbarTheme.inactiveColor,\n",
              f"          color: i == curDisplay // {MARK}\n              ? const Color(0xFF14A89B)\n              : const Color(0xFF5A6668),\n")
    p.replace(f, "    button = Tooltip(\n      message: translate(widget.tooltip),\n      child: button,\n    );\n    if (widget.topLevel) {\n",
              "    button = Tooltip(\n      message: translate(widget.tooltip),\n      child: button,\n    );\n"
              f"    if (widget.topLevel) button = _dlLabeled(button, widget.tooltip); // {MARK}\n"
              "    if (widget.topLevel) {\n")
    p.replace(f, "    return MenuBar(children: [\n      button.marginSymmetric(\n          horizontal: _ToolbarTheme.buttonHMargin,\n",
              "    return MenuBar(children: [\n"
              f"      _dlLabeled(button, widget.tooltip).marginSymmetric( // {MARK}\n"
              "          horizontal: _ToolbarTheme.buttonHMargin,\n")


def patch_desklink_cm(p: Patcher):
    # Incoming-connection window in the DeskLink style; logic unchanged.
    p.copy(BRAND_DIR / "flutter" / "desklink_cm.dart", "flutter/lib/desktop/pages/desklink_cm.dart")
    f = "flutter/lib/desktop/pages/server_page.dart"
    p.replace(f, "import '../../models/server_model.dart';\n",
              "import '../../models/server_model.dart';\n"
              f"import '../../common/widgets/desklink_ui.dart'; // {MARK}\n\npart 'desklink_cm.dart'; // {MARK}\n",
              done_if="part 'desklink_cm.dart';")
    p.replace(f, "    builder: (context, value, child) => Column(\n      mainAxisAlignment: MainAxisAlignment.start,",
              f"    builder: (context, value, child) => _dlCmBg(context, Column( // {MARK}\n      mainAxisAlignment: MainAxisAlignment.start,")
    p.replace(f, "    ).paddingSymmetric(vertical: 4.0, horizontal: 8.0),\n  );\n}",
              f"    ).paddingSymmetric(vertical: 4.0, horizontal: 8.0)), // {MARK}\n  );\n}}")
    p.replace(f, "  Widget build(BuildContext context) {\n    super.build(context);\n    return Container(\n      decoration: BoxDecoration(\n        borderRadius: BorderRadius.circular(10.0),\n        gradient: LinearGradient(",
              "  Widget build(BuildContext context) {\n    super.build(context);\n"
              f"    if (_dlCm) return _dlHeader(context); // {MARK}\n"
              "    return Container(\n      decoration: BoxDecoration(\n        borderRadius: BorderRadius.circular(10.0),\n        gradient: LinearGradient(")
    p.replace(f, "      Function(bool)? onTap, String tooltipText,\n      {required bool canModify}) {\n",
              "      Function(bool)? onTap, String tooltipText,\n      {required bool canModify}) {\n"
              f"    if (_dlCm) return _dlPermTile(enabled, iconData, onTap, tooltipText, canModify); // {MARK}\n")
    p.replace(f, "        color: Theme.of(context).colorScheme.background,\n        boxShadow: [\n          BoxShadow(\n            color: Colors.black.withOpacity(0.2),",
              f"        color: _dlCm ? DLC.glass2(context) : Theme.of(context).colorScheme.background, // {MARK}\n"
              "        border: _dlCm ? Border.all(color: DLC.stroke(context)) : null,\n"
              "        boxShadow: [\n          BoxShadow(\n            color: Colors.black.withOpacity(_dlCm ? 0.0 : 0.2),")
    p.replace(f, "      width: double.infinity,\n      height: 160.0,",
              f"      width: double.infinity,\n      height: _dlCm ? 262.0 : 160.0, // {MARK}")
    p.replace(f, "              crossAxisCount: crossAxisCount,\n              padding: EdgeInsets.symmetric(horizontal: spacing),\n              mainAxisSpacing: spacing,\n",
              f"              crossAxisCount: _dlCm ? 1 : crossAxisCount, // {MARK}\n"
              "              childAspectRatio: _dlCm ? 7.0 : 1.0,\n"
              "              padding: EdgeInsets.symmetric(horizontal: spacing),\n"
              "              mainAxisSpacing: _dlCm ? 0 : spacing,\n")
    p.replace(f, "            translate(\"Permissions\"),\n            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),\n",
              "            translate(\"Permissions\"),\n"
              f"            style: TextStyle(fontSize: _dlCm ? 13 : 16, fontWeight: FontWeight.bold), // {MARK}\n")
    p.replace(f, "    final btn = Container(\n      height: 28,",
              f"    final btn = Container(\n      height: _dlCm ? 44 : 28, // {MARK}")
    p.replace(f, "      textWidget = Expanded(\n        child: Text(\n          translate(text),\n          style: TextStyle(color: textColor),",
              "      textWidget = Expanded(\n        child: Text(\n          translate(text),\n"
              f"          style: TextStyle(color: textColor, fontWeight: _dlCm ? FontWeight.w700 : null), // {MARK}")
    p.replace(f, "    final borderRadius = BorderRadius.circular(10.0);\n    final btn = Container(",
              f"    final borderRadius = BorderRadius.circular(_dlCm ? 13.0 : 10.0); // {MARK}\n    final btn = Container(")


def patch_desklink_mobile(p: Patcher, b: dict):
    # Android screens in the DeskLink style (bottom bar, Connect, Devices, share screen,
    # cards and settings colors). Other platforms keep upstream's mobile UI.
    dst = p.root / "flutter/lib/mobile/desklink_mobile.dart"
    dst.write_text((BRAND_DIR / "flutter" / "desklink_mobile.dart").read_text(encoding="utf-8")
                   .replace("__DESKLINK_HOST__", b["SERVER_HOST"])
                   .replace("__DESKLINK_API__", b["API_URL"].rstrip("/"))
                   .replace("__DESKLINK_BUILD__", str(build_id())), encoding="utf-8")
    p.changed += 1
    patch_android_update(p)
    f = "flutter/lib/mobile/pages/home_page.dart"
    p.replace(f, "import 'connection_page.dart';\n",
              f"import 'connection_page.dart';\nimport '../desklink_mobile.dart'; // {MARK}\n")
    p.replace(f, "    if (!bind.isIncomingOnly()) {\n      _pages.add(ConnectionPage(\n        appBarActions: [],\n      ));\n    }\n",
              f"    if (!bind.isIncomingOnly() && dlMobileOn && isAndroid) {{ // {MARK}\n"
              "      _pages.addAll([DLMobileConnectPage(), DLMobileDevicesPage()]);\n"
              "      dlOpenChat = () => _dlTap(_chatPageTabIndex);\n"
              "    } else if (!bind.isIncomingOnly()) {\n      _pages.add(ConnectionPage(\n        appBarActions: [],\n      ));\n    }\n")
    p.replace(f, "        child: Scaffold(\n          // backgroundColor: MyTheme.grayBg,\n",
              f"        child: dlMobileOn && isAndroid // {MARK}\n"
              "            ? DLMobileShell(\n"
              "                pages: _pages,\n"
              "                index: _selectedIndex,\n"
              "                onTap: _dlTap,\n"
              "                title: appTitle(),\n"
              "                hiddenNav: BottomNavigationBar(\n"
              "                  key: navigationBarKey,\n"
              "                  items: const [\n"
              "                    BottomNavigationBarItem(icon: Icon(Icons.home), label: ''),\n"
              "                    BottomNavigationBarItem(icon: Icon(Icons.chat), label: ''),\n"
              "                  ],\n"
              "                  currentIndex: isChatPageCurrentTab ? 1 : 0,\n"
              "                  onTap: (i) => _dlTap(i == 1 ? _chatPageTabIndex : 0),\n"
              "                ))\n"
              "            : Scaffold(\n          // backgroundColor: MyTheme.grayBg,\n")
    p.replace(f, "  Widget appTitle() {\n",
              f"  void _dlTap(int index) => setState(() {{ // {MARK}\n"
              "        if (index < 0 || index >= _pages.length) return;\n"
              "        if (_selectedIndex != index) {\n"
              "          _selectedIndex = index;\n"
              "          if (isChatPageCurrentTab) {\n"
              "            gFFI.chatModel.hideChatIconOverlay();\n"
              "            gFFI.chatModel.hideChatWindowOverlay();\n"
              "            gFFI.chatModel.mobileClearClientUnread(\n"
              "                gFFI.chatModel.currentKey.connId);\n"
              "          }\n"
              "        }\n"
              "      });\n\n"
              "  Widget appTitle() {\n")
    f = "flutter/lib/mobile/pages/server_page.dart"
    p.replace(f, "import 'home_page.dart';\n",
              f"import 'home_page.dart';\nimport '../desklink_mobile.dart'; // {MARK}\n")
    # Remote screen in Persian: the picture is painted from a zero-size widget placed at the
    # Stack's "start" corner, which is the top-RIGHT corner in RTL, so the whole screen was
    # drawn off to the right. Pin both canvases to the top-left corner.
    rp = "flutter/lib/mobile/pages/remote_page.dart"
    p.replace(rp, "        color: MyTheme.canvasColor,\n        child: Stack(children: () {",
              f"        color: MyTheme.canvasColor,\n        child: Stack(alignment: Alignment.topLeft, children: () {{ // {MARK}")
    p.replace(rp, "        color: MyTheme.canvasColor, child: Stack(children: paints));",
              f"        color: MyTheme.canvasColor, child: Stack(alignment: Alignment.topLeft, children: paints)); // {MARK}")
    # Starting to share on Android: skip the log-folder picker, the folder-choice dialog,
    # the floating-window settings trip and the second warning. File transfer uses the
    # app's own storage; the user then only sees DeskLink's warning and Android's prompt.
    p.replace("flutter/lib/models/server_model.dart",
              "    } else {\n      if (isAndroid) {\n        try {\n          await AndroidDocuments.requireLogFolder();",
              "    } else {\n"
              f"      if (isAndroid) {{ // {MARK}: short start\n"
              "        try {\n"
              "          if (bind.getLocalFlutterOption(k: 'android-file-transfer-folder-setup') != 'Y') {\n"
              "            await AndroidDocuments.workspace(share: true);\n"
              "            await bind.setLocalFlutterOption(k: 'android-file-transfer-folder-setup', v: 'Y');\n"
              "          }\n"
              "        } catch (_) {}\n"
              "        await checkRequestNotificationPermission();\n"
              "        await startService();\n"
              "        return;\n"
              "      }\n"
              "      if (isAndroid) {\n        try {\n          await AndroidDocuments.requireLogFolder();",
              done_if="DESKLINK-BRAND: short start")
    p.replace(f, "void showScamWarning(BuildContext context, ServerModel serverModel) {\n",
              "void showScamWarning(BuildContext context, ServerModel serverModel) {\n"
              f"  if (dlMobileOn) return dlScamWarning(context, serverModel.toggleService); // {MARK}\n")
    p.replace(f, "    final serverModel = Provider.of<ServerModel>(context);\n\n    const Color colorPositive = Colors.green;",
              "    final serverModel = Provider.of<ServerModel>(context);\n"
              f"    if (dlMobileOn) {{ // {MARK}\n"
              "      return dlServerInfoCard(context, serverModel, onToggle: () {\n"
              "        if (!serverModel.mediaOk &&\n"
              "            gFFI.userModel.userName.value.isEmpty &&\n"
              "            bind.mainGetLocalOption(key: 'show-scam-warning') != 'N') {\n"
              "          showScamWarning(context, serverModel);\n"
              "        } else {\n"
              "          serverModel.toggleService();\n"
              "        }\n"
              "      });\n"
              "    }\n\n    const Color colorPositive = Colors.green;")
    p.replace(f, "                        gFFI.serverModel.isStart\n                            ? ServerInfo()",
              f"                        gFFI.serverModel.isStart || dlMobileOn // {MARK}\n                            ? ServerInfo()")
    p.replace(f, "  @override\n  Widget build(BuildContext context) {\n    final children = [child];\n    if (title != null) {",
              "  @override\n  Widget build(BuildContext context) {\n"
              f"    if (dlMobileOn) return dlPaddingCard(context, title, child); // {MARK}\n"
              "    final children = [child];\n    if (title != null) {")
    p.replace(f, "  @override\n  Widget build(BuildContext context) {\n    return SwitchListTile(\n        visualDensity: VisualDensity.compact,",
              "  @override\n  Widget build(BuildContext context) {\n"
              f"    if (dlMobileOn) return dlSwitchRow(context, name, isOk, onPressed, enabled); // {MARK}\n"
              "    return SwitchListTile(\n        visualDensity: VisualDensity.compact,")
    f = "flutter/lib/mobile/pages/settings_page.dart"
    p.replace(f, "import 'scan_page.dart';\n",
              f"import 'scan_page.dart';\nimport '../desklink_mobile.dart'; // {MARK}\n")
    p.replace(f, "    final settings = SettingsList(\n      sections: [",
              "    final settings = SettingsList(\n"
              f"      lightTheme: dlMobileOn ? dlSettingsTheme(false) : null, // {MARK}\n"
              "      darkTheme: dlMobileOn ? dlSettingsTheme(true) : null,\n"
              "      sections: [")
    p.replace(f, '        SettingsSection(title: Text(translate("Settings")), tiles: [\n',
              f'        if (dlMobileOn && isAndroid) dlWolMobileSection(), // {MARK}\n'
              '        SettingsSection(title: Text(translate("Settings")), tiles: [\n')


def patch_desklink_install(p: Patcher):
    # First-run install screen in the DeskLink style; install logic unchanged.
    p.copy(BRAND_DIR / "flutter" / "desklink_install.dart",
           "flutter/lib/desktop/pages/desklink_install.dart")
    f = "flutter/lib/desktop/pages/install_page.dart"
    p.replace(f, "import 'package:window_manager/window_manager.dart';\n",
              "import 'package:window_manager/window_manager.dart';\n"
              "import 'package:flutter_hbb/common/widgets/desklink_ui.dart';\n"
              f"import 'dart:ui' as ui;\n\npart 'desklink_install.dart'; // {MARK}\n",
              done_if="part 'desklink_install.dart';")
    p.replace(f, "  Widget build(BuildContext context) {\n    final double em = 13;\n",
              "  Widget build(BuildContext context) {\n"
              f"    if (_dlInstallOn) return _dlInstallBody(context); // {MARK}\n"
              "    final double em = 13;\n")
    p.replace(f, "            backgroundColor: Theme.of(context).colorScheme.background,\n            body: DesktopTab(controller: tabController)),",
              f"            backgroundColor: DLC.bg(context), // {MARK}\n            body: DesktopTab(controller: tabController)),")


API_BASE = [""]  # set in main(); used by patch_desklink_peers
BRAND = [{}]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default=".", help="RustDesk source root (default: current dir)")
    ap.add_argument("--allow-placeholders", action="store_true",
                    help="allow example server values (for testing only)")
    args = ap.parse_args()
    root = Path(args.src).resolve()
    if not (root / "src" / "common.rs").is_file() or not (root / "flutter" / "pubspec.yaml").is_file():
        sys.exit(f"[error] {root} does not look like a RustDesk source tree")

    b = load_brand(allow_placeholders=args.allow_placeholders)
    API_BASE[0] = b["API_URL"].rstrip("/")
    BRAND[0] = b
    p = Patcher(root)

    out = root / "res" / "brand.json"
    out.write_text(json.dumps(brand_json(b), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    patch_rust(p)
    patch_flutter_theme(p, b)
    patch_fonts(p)
    patch_icons(p)
    patch_names(p, b)
    patch_windows_install(p)
    patch_desklink_ui(p, b)
    patch_desklink_update(p, b)
    patch_desklink_gateway(p, b)
    patch_desklink_menu(p)
    patch_android_id(p, b)
    patch_desklink_settings(p, b)
    patch_desklink_peers(p)
    patch_desklink_toolbar(p)
    patch_desklink_cm(p)
    patch_desklink_mobile(p, b)
    patch_desklink_install(p)
    print(f"[ok] {b['APP_NAME']} branding applied to {root} "
          f"({p.changed} changes, {p.skipped} already applied)")
    print(f"     server={b['SERVER_HOST']}  api={b['API_URL']}  websocket={b['USE_WEBSOCKET']}")


if __name__ == "__main__":
    main()
