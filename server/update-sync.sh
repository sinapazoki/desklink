#!/usr/bin/env bash
# DeskLink in-app updates: copies the newest Windows build from GitHub Releases to this
# server, where the app downloads it from https://<domain>/update/.
#
#   sudo bash update-sync.sh install [owner/repo]   # one time: nginx + a 15-minute timer
#   sudo desklink-update-sync                       # sync now (the timer does this)
#
# Private repository later? Put GH_TOKEN=<token with read access> in /etc/desklink-update.env.
set -euo pipefail

OUT=/opt/desklink/update
ENV_FILE=/etc/desklink-update.env
BIN=/usr/local/sbin/desklink-update-sync
SITE=/etc/nginx/sites-available/desklink

say()  { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || die "run as root (sudo)"

install_all() {
  local repo="${1:-sinapazoki/desklink}"
  [[ "$repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "repo must look like owner/name"
  command -v python3 >/dev/null || apt-get install -y -q python3
  install -m 0755 "$(readlink -f "${BASH_SOURCE[0]}")" "$BIN"
  if [[ -f "$ENV_FILE" ]]; then
    sed -i "s|^REPO=.*|REPO=$repo|" "$ENV_FILE"
    grep -q '^REPO=' "$ENV_FILE" || echo "REPO=$repo" >> "$ENV_FILE"
  else
    printf 'REPO=%s\n# GH_TOKEN=\n' "$repo" > "$ENV_FILE"
  fi
  chmod 600 "$ENV_FILE"
  mkdir -p "$OUT"

  [[ -f "$SITE" ]] || die "$SITE not found; run install.sh first"
  if ! grep -q 'location /update/' "$SITE"; then
    say "Adding /update/ to nginx"
    cp "$SITE" "$SITE.bak-update"
    python3 - "$SITE" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
anchor = "    location / {\n"
if s.count(anchor) != 1:
    sys.exit("could not find the panel 'location / {' block in " + p)
block = ("    # DeskLink in-app updates (filled by desklink-update-sync)\n"
         "    location /update/ {\n"
         "        alias /opt/desklink/update/;\n"
         "        add_header Cache-Control \"no-cache\" always;\n"
         "    }\n\n")
open(p, "w").write(s.replace(anchor, block + anchor))
PY
    if ! nginx -t 2>/dev/null; then
      mv "$SITE.bak-update" "$SITE"
      die "nginx rejected the change; restored the old config"
    fi
    systemctl reload nginx
    rm -f "$SITE.bak-update"
  fi

  cat > /etc/systemd/system/desklink-update-sync.service <<EOF
[Unit]
Description=DeskLink: fetch the newest app build for in-app updates
After=network-online.target
[Service]
Type=oneshot
ExecStart=$BIN
EOF
  cat > /etc/systemd/system/desklink-update-sync.timer <<'EOF'
[Unit]
Description=DeskLink update sync every 15 minutes
[Timer]
OnBootSec=2min
OnUnitActiveSec=15min
[Install]
WantedBy=timers.target
EOF
  systemctl daemon-reload
  systemctl enable --now desklink-update-sync.timer >/dev/null
  say "Syncing now"
  sync_now
  say "Done. Check: https://<your-domain>/update/latest.json"
}

sync_now() {
  [[ -f "$ENV_FILE" ]] && . "$ENV_FILE"
  : "${REPO:?REPO missing in $ENV_FILE}"
  mkdir -p "$OUT"
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
  local auth=()
  [[ -n "${GH_TOKEN:-}" ]] && auth=(-H "Authorization: Bearer $GH_TOKEN")
  local api="https://api.github.com/repos/$REPO"

  curl -fsSL --retry 3 "${auth[@]}" -H "Accept: application/vnd.github+json" \
    "$api/releases?per_page=10" -o "$tmp/releases.json" || die "cannot reach GitHub releases for $REPO"

  # Newest DeskLink release (tag vX.Y.Z-N) that has latest.json and an x86_64 exe.
  python3 - "$tmp/releases.json" > "$tmp/pick" <<'PY' || { echo "no release with latest.json yet"; return 0; }
import json, re, sys
for r in json.load(open(sys.argv[1])):
    if r.get("draft") or not re.fullmatch(r"v[0-9.]+-[0-9]+", r.get("tag_name", "")):
        continue
    a = {x["name"]: x["url"] for x in r.get("assets", [])}
    exe = [n for n in a if n.endswith("-x86_64.exe") and "sciter" not in n]
    if "latest.json" in a and exe:
        print(a["latest.json"]); print(a[exe[0]]); sys.exit(0)
sys.exit(1)
PY
  local man_url exe_url
  man_url=$(sed -n 1p "$tmp/pick"); exe_url=$(sed -n 2p "$tmp/pick")

  curl -fsSL --retry 3 "${auth[@]}" -H "Accept: application/octet-stream" "$man_url" -o "$tmp/latest.json"
  local file='' sha=''
  read -r file sha < <(python3 - "$tmp/latest.json" <<'PY'
import json, re, sys
m = json.load(open(sys.argv[1]))
assert re.fullmatch(r"[A-Za-z0-9._-]+\.exe", m["file"]) and ".." not in m["file"]
assert re.fullmatch(r"[0-9a-f]{64}", m["sha256"])
print(m["file"], m["sha256"])
PY
  ) || true
  [[ -n "${file:-}" && -n "${sha:-}" ]] || die "latest.json in the release is not valid"

  if [[ -f "$OUT/latest.json" ]] && cmp -s "$OUT/latest.json" "$tmp/latest.json" && [[ -f "$OUT/$file" ]]; then
    echo "already up to date ($file)"; return 0
  fi

  echo "downloading $file"
  curl -fSL --retry 3 "${auth[@]}" -H "Accept: application/octet-stream" "$exe_url" -o "$tmp/app.exe"
  echo "$sha  $tmp/app.exe" | sha256sum -c --quiet - || die "downloaded exe does not match latest.json"

  install -m 0644 "$tmp/app.exe" "$OUT/$file.part" && mv -f "$OUT/$file.part" "$OUT/$file"
  install -m 0644 "$tmp/latest.json" "$OUT/latest.json.part" && mv -f "$OUT/latest.json.part" "$OUT/latest.json"
  # keep the current file and the one before it (clients mid-download)
  ls -1t "$OUT"/*.exe 2>/dev/null | tail -n +3 | xargs -r rm -f
  echo "published $file"
}

case "${1:-}" in
  install) shift; install_all "$@" ;;
  "")      sync_now ;;
  *)       die "usage: $0 [install [owner/repo]]" ;;
esac
