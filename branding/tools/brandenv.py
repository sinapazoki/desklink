"""Read and validate branding/brand.env."""
import re
import sys
from pathlib import Path

BRAND_ENV = Path(__file__).resolve().parent.parent / "brand.env"

REQUIRED = [
    "APP_NAME", "COMPANY", "DESCRIPTION", "SERVER_HOST", "SERVER_KEY", "API_URL",
    "ACCENT", "ACCENT_LIGHT", "ACCENT_DARK", "DEFAULT_LANG", "DEFAULT_THEME", "USE_WEBSOCKET",
]
PLACEHOLDERS = {"rd.example.ir", "https://rd.example.ir", "PASTE_SERVER_PUBLIC_KEY_HERE"}


def load_brand(path: Path = BRAND_ENV, allow_placeholders: bool = False) -> dict:
    env = {}
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if "=" not in line:
            sys.exit(f"brand.env line {n}: expected KEY=VALUE")
        k, v = line.split("=", 1)
        env[k.strip()] = v.strip().strip('"').strip("'")

    errors = []
    for k in REQUIRED:
        if not env.get(k):
            errors.append(f"{k} is empty")
    if errors:
        sys.exit("brand.env: " + "; ".join(errors))

    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9]{1,30}", env["APP_NAME"]):
        errors.append("APP_NAME: 2-31 Latin letters/digits, starting with a letter, no spaces")
    for k in ("ACCENT", "ACCENT_LIGHT", "ACCENT_DARK"):
        if not re.fullmatch(r"#[0-9A-Fa-f]{6}", env[k]):
            errors.append(f"{k}: must be #RRGGBB")
    host = env["SERVER_HOST"]
    if not re.fullmatch(r"[A-Za-z0-9.\-]+(:\d+)?", host):
        errors.append("SERVER_HOST: domain or IP, optional :port, no scheme")
    if not re.fullmatch(r"https?://[A-Za-z0-9.\-]+(:\d+)?/?", env["API_URL"]):
        errors.append("API_URL: like https://rd.example.ir")
    if env["DEFAULT_THEME"] not in ("system", "light", "dark"):
        errors.append("DEFAULT_THEME: system | light | dark")
    if env["USE_WEBSOCKET"] not in ("Y", "N"):
        errors.append("USE_WEBSOCKET: Y | N")
    if env["USE_WEBSOCKET"] == "Y" and re.fullmatch(r"[\d.]+(:\d+)?", host):
        errors.append("USE_WEBSOCKET=Y needs a domain in SERVER_HOST, not an IP")
    if env["USE_WEBSOCKET"] == "Y" and not env["API_URL"].startswith("https://"):
        errors.append("USE_WEBSOCKET=Y needs an https:// API_URL")
    key = env["SERVER_KEY"]
    if key not in PLACEHOLDERS and not re.fullmatch(r"[A-Za-z0-9+/]{43}=", key):
        errors.append("SERVER_KEY: paste the single line from data/id_ed25519.pub (44 chars, ends with =)")

    used_placeholders = [k for k in ("SERVER_HOST", "SERVER_KEY", "API_URL") if env[k] in PLACEHOLDERS]
    if used_placeholders and not allow_placeholders:
        errors.append("still a placeholder: " + ", ".join(used_placeholders))
    if errors:
        sys.exit("brand.env:\n  - " + "\n  - ".join(errors))
    env["API_URL"] = env["API_URL"].rstrip("/")
    return env
