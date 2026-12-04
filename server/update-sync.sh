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
    "$api/releases?per_page=100" -o "$tmp/releases.json" || die "cannot reach GitHub releases for $REPO"

  # Newest DeskLink release (tag vX.Y.Z-N) that has latest.json and an x86_64 exe.
  python3 - "$tmp/releases.json" > "$tmp/pick" <<'PY' || { echo "no release with latest.json yet"; mirror_selfhost; return 0; }
import json, re, sys
# GitHub lists tags as text ("-9" before "-12"), so order by the build number ourselves.
rels = [r for r in json.load(open(sys.argv[1]))
        if not r.get("draft") and re.fullmatch(r"v[0-9.]+-[0-9]+", r.get("tag_name", ""))]
rels.sort(key=lambda r: int(r["tag_name"].rsplit("-", 1)[1]), reverse=True)
for r in rels:
    a = {x["name"]: x["url"] for x in r.get("assets", [])}
    exe = [n for n in a if n.endswith("-x86_64.exe") and "sciter" not in n]
    if "latest.json" in a and exe:
        json.dump(a, open(sys.argv[1] + ".assets", "w"))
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
    echo "already up to date ($file)"; mirror_selfhost; return 0
  fi

  echo "downloading $file"
  curl -fSL --retry 3 "${auth[@]}" -H "Accept: application/octet-stream" "$exe_url" -o "$tmp/app.exe"
  echo "$sha  $tmp/app.exe" | sha256sum -c --quiet - || die "downloaded exe does not match latest.json"

  install -m 0644 "$tmp/app.exe" "$OUT/$file.part" && mv -f "$OUT/$file.part" "$OUT/$file"
  # Android APKs listed in latest.json ("android": {abi: {asset, file, sha256}}).
  python3 - "$tmp/latest.json" "$tmp/releases.json.assets" > "$tmp/apks" <<'PY' || true
import json, re, sys
m = json.load(open(sys.argv[1])); a = json.load(open(sys.argv[2]))
for abi, x in (m.get("android") or {}).items():
    if re.fullmatch(r"[A-Za-z0-9._-]+\.apk", x.get("file", "")) and re.fullmatch(r"[0-9a-f]{64}", x.get("sha256", "")) and x.get("asset") in a:
        print(a[x["asset"]], x["file"], x["sha256"])
PY
  while read -r url afile asha; do
    [[ -n "$afile" ]] || continue
    if [[ -f "$OUT/$afile" ]]; then continue; fi
    echo "downloading $afile"
    curl -fSL --retry 3 "${auth[@]}" -H "Accept: application/octet-stream" "$url" -o "$tmp/app.apk" || die "cannot download $afile"
    echo "$asha  $tmp/app.apk" | sha256sum -c --quiet - || die "downloaded $afile does not match latest.json"
    install -m 0644 "$tmp/app.apk" "$OUT/$afile.part" && mv -f "$OUT/$afile.part" "$OUT/$afile"
  done < "$tmp/apks"

  install -m 0644 "$tmp/latest.json" "$OUT/latest.json.part" && mv -f "$OUT/latest.json.part" "$OUT/latest.json"
  # keep the current file and the one before it (clients mid-download)
  ls -1t "$OUT"/*.exe 2>/dev/null | tail -n +3 | xargs -r rm -f
  for abi in aarch64 armv7 x86_64; do ls -1t "$OUT"/*-"$abi".apk 2>/dev/null | tail -n +3 | xargs -r rm -f; done
  echo "published $file"
  mirror_selfhost
}

# Mirror of rustdesk-server (hbbs/hbbr) + a one-line installer, so DeskLink users can
# build their own server from inside Iran:
#   curl -fsSL https://<domain>/update/selfhost/install.sh | sudo bash
mirror_selfhost() {
  local d="$OUT/selfhost" base tag
  base=${DOMAIN:-$(grep -m1 -oP 'server_name\s+\K[^; ]+' "$SITE" 2>/dev/null || true)}
  [[ -n "$base" ]] || { echo "selfhost: domain not found in $SITE"; return 0; }
  mkdir -p "$d"
  curl -fsSL --retry 2 -H "Accept: application/vnd.github+json" \
    https://api.github.com/repos/rustdesk/rustdesk-server/releases/latest -o "$tmp/srv.json" \
    || { echo "selfhost: cannot reach GitHub"; return 0; }
  python3 - "$tmp/srv.json" > "$tmp/srv.list" <<'PY' || { echo "selfhost: no linux assets"; return 0; }
import json, re, sys
r = json.load(open(sys.argv[1]))
out = [r["tag_name"]]
for a in r.get("assets", []):
    m = re.fullmatch(r"rustdesk-server-linux-(amd64|arm64v8)\.zip", a["name"])
    if m:
        out.append(f'{m.group(1)} {a["browser_download_url"]}')
if len(out) < 2:
    sys.exit(1)
print("\n".join(out))
PY
  tag=$(head -1 "$tmp/srv.list")
  if [[ "$(cat "$d/VERSION" 2>/dev/null)" != "$tag" ]]; then
    tail -n +2 "$tmp/srv.list" | while read -r arch url; do
      echo "selfhost: downloading $arch ($tag)"
      curl -fsSL --retry 3 "$url" -o "$d/$arch.zip.part" && mv -f "$d/$arch.zip.part" "$d/$arch.zip"
    done
    echo "$tag" > "$d/VERSION"
  fi
  sed "s|__BASE__|https://$base/update/selfhost|" > "$d/install.sh.part" <<'SH'
#!/usr/bin/env bash
# DeskLink: your own ID/relay server (hbbs + hbbr) in one command.
set -euo pipefail
BASE="__BASE__"
DIR=/opt/desklink-server
[[ $EUID -eq 0 ]] || { echo "Run as root:  curl ... | sudo bash"; exit 1; }
case "$(uname -m)" in
  x86_64|amd64) ARCH=amd64 ;;
  aarch64|arm64) ARCH=arm64v8 ;;
  *) echo "Unsupported CPU: $(uname -m)"; exit 1 ;;
esac
if ! command -v unzip >/dev/null; then
  if command -v apt-get >/dev/null; then apt-get update -qq && apt-get install -y -qq unzip
  else dnf install -y -q unzip || yum install -y -q unzip; fi
fi
echo "==> Downloading DeskLink server ($ARCH)"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
curl -fSL --retry 3 "$BASE/$ARCH.zip" -o "$tmp/s.zip"
unzip -q -o "$tmp/s.zip" -d "$tmp/x"
mkdir -p "$DIR"
for b in hbbs hbbr; do
  f=$(find "$tmp/x" -type f -name "$b" | head -1)
  [[ -n "$f" ]] || { echo "$b missing in package"; exit 1; }
  install -m 0755 "$f" "$DIR/$b"
done
for b in hbbs hbbr; do
  printf '[Unit]\nDescription=DeskLink %s\nAfter=network-online.target\n[Service]\nWorkingDirectory=%s\nExecStart=%s/%s\nRestart=always\nRestartSec=3\nLimitNOFILE=1000000\n[Install]\nWantedBy=multi-user.target\n' \
    "$b" "$DIR" "$DIR" "$b" > "/etc/systemd/system/desklink-$b.service"
done
systemctl daemon-reload
systemctl enable -q desklink-hbbs desklink-hbbr
systemctl restart desklink-hbbs desklink-hbbr
if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
  ufw allow 21115:21119/tcp >/dev/null; ufw allow 21116/udp >/dev/null
fi
if command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then
  firewall-cmd -q --permanent --add-port=21115-21119/tcp --add-port=21116/udp && firewall-cmd -q --reload
fi
for i in $(seq 1 20); do [[ -s $DIR/id_ed25519.pub ]] && break; sleep 1; done
[[ -s $DIR/id_ed25519.pub ]] || { echo "Server did not start: journalctl -u desklink-hbbs"; exit 1; }
IP=$(ip -4 route get 1.1.1.1 2>/dev/null | grep -oP 'src \K[0-9.]+' || hostname -I | awk '{print $1}')
echo
echo "================ DeskLink server is ready ================"
echo " Server IP : $IP"
echo " Key       : $(cat "$DIR/id_ed25519.pub")"
echo "=========================================================="
echo "In DeskLink: tap the server button > Add your own server, then enter the IP and Key."
echo "If your provider has a cloud firewall, open TCP 21115-21119 and UDP 21116."
SH
  mv -f "$d/install.sh.part" "$d/install.sh"; chmod 644 "$d/install.sh"
  echo "selfhost: ready (https://$base/update/selfhost/install.sh)"
}

case "${1:-}" in
  install) shift; install_all "$@" ;;
  "")      sync_now ;;
  *)       die "usage: $0 [install [owner/repo]]" ;;
esac
