#!/usr/bin/env bash
# DeskLink remote wake service: installs wol-broker.py as a systemd service and adds
# the /wol/ location to the DeskLink nginx sites. Safe to run again (updates in place).
#
#   curl -fsSL https://raw.githubusercontent.com/sinapazoki/desklink/master/server/wol-install.sh -o wol-install.sh
#   sudo bash wol-install.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run as root: sudo bash wol-install.sh"; exit 1; }
REPO=${REPO:-sinapazoki/desklink}
RAW="https://raw.githubusercontent.com/$REPO/master/server"

command -v python3 >/dev/null || { apt-get update -qq && apt-get install -y -qq python3; }
id desklink-wol >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin desklink-wol
install -d -o desklink-wol -g desklink-wol -m 0750 /var/lib/desklink-wol

tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
curl -fsSL --retry 3 "$RAW/wol-broker.py" -o "$tmp"
python3 -m py_compile "$tmp"
install -m 0755 "$tmp" /usr/local/bin/desklink-wol-broker

cat > /etc/systemd/system/desklink-wol.service <<'EOF'
[Unit]
Description=DeskLink remote wake (Wake-on-LAN) broker
After=network.target

[Service]
User=desklink-wol
ExecStart=/usr/bin/python3 /usr/local/bin/desklink-wol-broker
Restart=always
RestartSec=3
NoNewPrivileges=true
ProtectSystem=strict
ReadWritePaths=/var/lib/desklink-wol
ProtectHome=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now desklink-wol >/dev/null
systemctl restart desklink-wol

cat > /etc/nginx/snippets/desklink-wol.conf <<'EOF'
# DeskLink remote wake
location /wol/ {
    limit_except POST { deny all; }
    client_max_body_size 8k;
    proxy_pass http://127.0.0.1:21130;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_read_timeout 15s;
}
EOF

n=0
for f in /etc/nginx/sites-enabled/*; do
  site=$(readlink -f "$f")
  grep -q 'location /update/' "$site" || continue
  if ! grep -q 'snippets/desklink-wol.conf' "$site"; then
    cp -a "$site" "$site.bak-wol"
    sed -i 's|^\(\s*\)location /update/ {|\1include snippets/desklink-wol.conf;\n\1location /update/ {|' "$site"
  fi
  n=$((n+1))
done
[[ $n -gt 0 ]] || { echo "No DeskLink nginx site found (needs 'location /update/'). Run update-sync.sh install first."; exit 1; }
nginx -t && systemctl reload nginx

sleep 1
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
  --data '{"ids":[]}' http://127.0.0.1:21130/wol/status || true)
[[ "$code" == 200 ]] || { echo "Broker did not answer (HTTP $code). See: journalctl -u desklink-wol"; exit 1; }
echo "Done. Remote wake is running (sites updated: $n)."
