#!/usr/bin/env bash
# DeskLink: move the server to a new domain while keeping the old one working
# (installed apps still use the old name until they update).
#
#   sudo bash change-domain.sh panel.desklink.ir
#
# What it does: gets an HTTPS certificate for the new name, serves the panel, client API,
# WebSocket and /update/ on both names, points the panel and relay to the new name, and
# makes the self-host installer use it.
set -euo pipefail

NEW="${1:-}"
DIR=/opt/desklink
SITE=/etc/nginx/sites-available/desklink
NEWSITE=/etc/nginx/sites-available/desklink-new
ENV_FILE=/etc/desklink-update.env

say() { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || die "run as root (sudo)"
[[ "$NEW" =~ ^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] || die "usage: sudo bash $0 new.domain"
[[ -f "$SITE" ]] || die "$SITE not found (run install.sh first)"

OLD=$(grep -m1 -oP 'server_name\s+\K[^; ]+' "$SITE")
[[ -n "$OLD" ]] || die "could not read the current domain from $SITE"
[[ "$OLD" != "$NEW" ]] || die "$NEW is already the domain"
say "Current domain: $OLD  ->  new domain: $NEW"

# 1) certificate for the new name (temporary port-80 block for the ACME challenge)
CERT="/etc/letsencrypt/live/$NEW/fullchain.pem"
if [[ ! -f "$CERT" ]]; then
  say "Getting a Let's Encrypt certificate for $NEW"
  mkdir -p /var/www/certbot
  cat > /etc/nginx/sites-available/desklink-acme <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name $NEW;
    location /.well-known/acme-challenge/ { root /var/www/certbot; }
    location / { return 404; }
}
EOF
  ln -sf /etc/nginx/sites-available/desklink-acme /etc/nginx/sites-enabled/desklink-acme
  nginx -t && systemctl reload nginx
  certbot certonly --webroot -w /var/www/certbot -d "$NEW" --non-interactive --agree-tos \
    --register-unsafely-without-email --keep-until-expiring \
    || { rm -f /etc/nginx/sites-enabled/desklink-acme; systemctl reload nginx
         die "certificate failed: check that $NEW points to this server and port 80 is open"; }
  rm -f /etc/nginx/sites-enabled/desklink-acme /etc/nginx/sites-available/desklink-acme
fi

# 2) same nginx site for the new name (old site stays as it is)
say "Adding nginx site for $NEW"
python3 - "$SITE" "$NEWSITE" "$OLD" "$NEW" <<'PY'
import sys
src, dst, old, new = sys.argv[1:]
s = open(src).read()
s = s.replace(f"/etc/letsencrypt/live/{old}/", f"/etc/letsencrypt/live/{new}/")
s = s.replace(f"server_name {old};", f"server_name {new};")
# the map block may only be defined once across all sites
import re
s = re.sub(r"map \$http_upgrade \$desklink_conn_upgrade \{.*?\}\n", "", s, flags=re.S)
s = s.replace("ssl_session_cache shared:desklink:10m;", "")
open(dst, "w").write(s)
PY
ln -sf "$NEWSITE" /etc/nginx/sites-enabled/desklink-new
if ! nginx -t 2>/tmp/nginx-test.log; then
  rm -f /etc/nginx/sites-enabled/desklink-new
  cat /tmp/nginx-test.log
  die "nginx rejected the new site; nothing was changed"
fi
systemctl reload nginx

# 3) panel URL and relay name
if [[ -f "$DIR/rdpanel.env" ]]; then
  say "Pointing the panel and relay to $NEW"
  cp "$DIR/rdpanel.env" "$DIR/rdpanel.env.bak-$(date +%Y%m%d%H%M)"
  sed -i -e "s|^RELAY=.*|RELAY=$NEW|" -e "s|^RDPANEL_PUBLIC_URL=.*|RDPANEL_PUBLIC_URL=https://$NEW|" "$DIR/rdpanel.env"
  (cd "$DIR" && docker compose up -d >/dev/null 2>&1) || warn=1
fi

# 4) self-host installer and update sync use the new name
if [[ -f "$ENV_FILE" ]]; then
  if grep -q '^DOMAIN=' "$ENV_FILE"; then sed -i "s|^DOMAIN=.*|DOMAIN=$NEW|" "$ENV_FILE"; else echo "DOMAIN=$NEW" >> "$ENV_FILE"; fi
  if curl -fsSL https://raw.githubusercontent.com/sinapazoki/desklink/master/server/update-sync.sh -o /tmp/dl-sync.sh; then
    install -m 0755 /tmp/dl-sync.sh /usr/local/sbin/desklink-update-sync
  fi
  [[ -f "$DIR/update/selfhost/install.sh" ]] && sed -i "s|https://$OLD/|https://$NEW/|g" "$DIR/update/selfhost/install.sh"
  /usr/local/sbin/desklink-update-sync >/dev/null 2>&1 || true
fi

say "Checking https://$NEW"
sleep 3
code=$(curl -s -o /dev/null -w '%{http_code}' "https://$NEW/" || true)
ucode=$(curl -s -o /dev/null -w '%{http_code}' "https://$NEW/update/latest.json" || true)
echo "  panel: HTTP $code   update file: HTTP $ucode"
echo
echo "Done. Panel: https://$NEW   (the old address https://$OLD keeps working too)"
echo "Keep the DNS record of $OLD for a few weeks so installed apps can update."
