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
              "\npart 'desklink_home.dart';\n",
              done_if="part 'desklink_home.dart';")
    p.replace(f, "    super.build(context);\n"
                 "    final isIncomingOnly = bind.isIncomingOnly();\n"
                 "    return _buildBlock(\n",
              "    super.build(context);\n"
              "    final isIncomingOnly = bind.isIncomingOnly();\n"
              f"    if (!isIncomingOnly) return _buildBlock(child: buildDeskLinkHome(context)); // {MARK}\n"
              "    return _buildBlock(\n")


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


def patch_android_id(p: Patcher, b: dict):
    # Own Android package id, so DeskLink installs beside (not over) official RustDesk.
    # Only applicationId changes; namespace and Kotlin packages stay as upstream.
    app_id = b.get("ANDROID_ID") or "ir.desklink.app"
    if not re.fullmatch(r"[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+", app_id):
        sys.exit(f"[error] ANDROID_ID must look like ir.desklink.app, got {app_id!r}")
    p.replace("flutter/android/app/build.gradle", 'applicationId "com.carriez.flutter_hbb"',
              f'applicationId "{app_id}"')


def patch_desklink_settings(p: Patcher):
    # DeskLink About page, and right-to-left layout of the main window when the app
    # language is Persian (settings included). Remote-session windows keep upstream layout.
    p.copy(BRAND_DIR / "flutter" / "desklink_about.dart",
           "flutter/lib/desktop/pages/desklink_about.dart")
    f = "flutter/lib/desktop/pages/desktop_setting_page.dart"
    p.replace(f, "import '../../common/widgets/login.dart';\n",
              "import '../../common/widgets/login.dart';\n\npart 'desklink_about.dart'; // " + MARK + "\n",
              done_if="part 'desklink_about.dart';")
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
    patch_android_id(p, b)
    patch_desklink_settings(p)
    print(f"[ok] {b['APP_NAME']} branding applied to {root} "
          f"({p.changed} changes, {p.skipped} already applied)")
    print(f"     server={b['SERVER_HOST']}  api={b['API_URL']}  websocket={b['USE_WEBSOCKET']}")


if __name__ == "__main__":
    main()
