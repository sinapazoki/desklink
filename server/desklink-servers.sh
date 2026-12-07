#!/usr/bin/env bash
# DeskLink server list that every app reads from https://<server>/servers.json.
# The first entry is the main server; the rest are backups (see ha-node.sh).
#   desklink-servers list
#   desklink-servers add <domain> <Persian name> <English name>
#   desklink-servers remove <domain>
# Rules for every app (https://<server>/update/config.json):
#   desklink-servers rules                      show them
#   desklink-servers require-login on|off       the app can't be used without signing in
#   desklink-servers min-build latest|<n>       apps older than the latest release (or build n) must update; 0 = off
#   desklink-servers signup-url <https://...>   "Create an account" link on the sign-in screen
#   desklink-servers update-url <https://...>   download page for the update screen
#   desklink-servers message "<fa>" "<en>"      text on those screens ("" "" = default)
# Install on the main server:
#   curl -fsSL https://raw.githubusercontent.com/sinapazoki/desklink/master/server/desklink-servers.sh -o /usr/local/sbin/desklink-servers
#   chmod +x /usr/local/sbin/desklink-servers && desklink-servers list
set -euo pipefail
F=/opt/desklink/servers.json
[[ $EUID -eq 0 ]] || { echo "run as root (sudo)"; exit 1; }
command -v python3 >/dev/null || apt-get install -y -qq python3 >/dev/null

if [[ ! -s $F ]]; then
  mkdir -p /opt/desklink
  cat > "$F" <<'J'
[
  {"host": "panel.desklink.ir", "fa": "ایران", "en": "Iran"},
  {"host": "sg.desklink.ir", "fa": "سنگاپور", "en": "Singapore"}
]
J
fi
chmod 644 "$F"

# Serve it (once) from every DeskLink panel site (the ones with the /update/ location).
for SITE in /etc/nginx/sites-enabled/*; do
  [[ -f $SITE ]] || continue
  grep -q 'location /update/' "$SITE" || continue
  grep -q 'servers.json' "$SITE" && continue
  python3 - "$SITE" <<'P'
import os, sys
p = os.path.realpath(sys.argv[1]); s = open(p).read()
block = """    location = /servers.json {
        alias /opt/desklink/servers.json;
        default_type application/json;
        add_header Cache-Control "no-cache" always;
    }

"""
i = s.find("    location / {", s.find("location /update/"))
if i < 0: sys.exit(f"{p}: could not find 'location /' after /update/")
open(p, "w").write(s[:i] + block + s[i:])
print(f"added /servers.json to {p}")
P
  CHANGED=1
done
if [[ -n ${CHANGED:-} ]]; then nginx -t -q && systemctl reload nginx; fi

edit() { python3 - "$F" "$@" <<'P'
import json, sys
f, cmd, *a = sys.argv[1:]
d = json.load(open(f, encoding="utf-8"))
if cmd == "add":
    host, fa, en = a
    d = [x for x in d if x["host"] != host] + [{"host": host, "fa": fa, "en": en}]
elif cmd == "remove":
    if d and d[0]["host"] == a[0]: sys.exit("the main server can't be removed")
    d = [x for x in d if x["host"] != a[0]]
json.dump(d, open(f, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
for i, x in enumerate(d):
    print(("main   " if i == 0 else "backup ") + f'{x["host"]}  {x["fa"]} / {x["en"]}')
P
}

CFG=/opt/desklink/update/config.json
rules() { mkdir -p /opt/desklink/update; python3 - "$CFG" "$@" <<'P'
import json, os, sys
f, *a = sys.argv[1:]
d = {"require_login": False, "min_build": 0, "signup_url": "", "update_url": "", "message_fa": "", "message_en": ""}
if os.path.exists(f):
    d.update(json.load(open(f, encoding="utf-8")))
if a:
    k = a[0]
    if k == "require-login":
        if a[1:] not in (["on"], ["off"]): sys.exit("usage: desklink-servers require-login on|off")
        d["require_login"] = a[1] == "on"
    elif k == "min-build":
        if a[1] == "latest":
            # the build that desklink-update-sync last mirrored
            d["min_build"] = int(json.load(open("/opt/desklink/update/latest.json"))["build"])
        else:
            d["min_build"] = int(a[1])
    elif k in ("signup-url", "update-url"):
        if a[1] and not a[1].startswith("https://"): sys.exit("the address must start with https://")
        d[k.replace("-", "_")] = a[1]
    elif k == "message":
        d["message_fa"], d["message_en"] = a[1], a[2]
    json.dump(d, open(f, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    os.chmod(f, 0o644)
for k, v in d.items():
    print(f"{k:14} {v}")
P
}

case "${1:-list}" in
  rules) rules ;;
  require-login|min-build|signup-url|update-url) [[ $# -eq 2 ]] || { echo "usage: desklink-servers $1 <value>"; exit 1; }; rules "$1" "$2" ;;
  message) [[ $# -eq 3 ]] || { echo 'usage: desklink-servers message "<fa>" "<en>"'; exit 1; }; rules message "$2" "$3" ;;
  list)   edit list ;;
  add)    [[ $# -eq 4 ]] || { echo "usage: desklink-servers add <domain> <Persian name> <English name>"; exit 1; }; edit add "$2" "$3" "$4" ;;
  remove) [[ $# -eq 2 ]] || { echo "usage: desklink-servers remove <domain>"; exit 1; }; edit remove "$2" ;;
  *) echo "usage: desklink-servers list | add <domain> <fa> <en> | remove <domain> | rules | require-login on|off | min-build <n> | signup-url <url> | update-url <url> | message <fa> <en>"; exit 1 ;;
esac
