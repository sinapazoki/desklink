#!/usr/bin/env bash
# DeskLink gateway: a second server (abroad) that forwards every DeskLink port to the main
# server, so apps that can't reach the main server (VPN on, outside Iran) still work with
# the same IDs, devices and accounts. The app switches to it by itself when needed.
#
# On the gateway server (Ubuntu/Debian), after pointing DNS  sg.desklink.ir -> its IP:
#   curl -fsSL https://raw.githubusercontent.com/sinapazoki/desklink/master/server/gateway-install.sh -o gateway-install.sh
#   sudo bash gateway-install.sh sg.desklink.ir panel.desklink.ir
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run as root: sudo bash gateway-install.sh <gateway-domain> <main-domain>"; exit 1; }
GW=${1:?gateway domain, e.g. sg.desklink.ir}
MAIN=${2:-panel.desklink.ir}
MAIN_IP=${MAIN_IP:-$(getent ahostsv4 "$MAIN" | awk 'NR==1{print $1}')}
[[ -n "$MAIN_IP" ]] || { echo "Cannot resolve $MAIN"; exit 1; }
echo "gateway: $GW  ->  main: $MAIN ($MAIN_IP)"

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq nginx libnginx-mod-stream certbot >/dev/null

# 1) Raw DeskLink ports (ID server, relay, websockets) -> main server
cat > /etc/nginx/desklink-stream.conf <<EOF
# DeskLink gateway: forward every DeskLink port to $MAIN ($MAIN_IP)
stream {
    server { listen 21115;      proxy_pass $MAIN_IP:21115; }
    server { listen 21116;      proxy_pass $MAIN_IP:21116; }
    server { listen 21116 udp;  proxy_pass $MAIN_IP:21116; proxy_timeout 10m; }
    server { listen 21117;      proxy_pass $MAIN_IP:21117; proxy_timeout 24h; }
    server { listen 21118;      proxy_pass $MAIN_IP:21118; proxy_timeout 24h; }
    server { listen 21119;      proxy_pass $MAIN_IP:21119; proxy_timeout 24h; }
}
EOF
grep -q 'desklink-stream.conf' /etc/nginx/nginx.conf || echo 'include /etc/nginx/desklink-stream.conf;' >> /etc/nginx/nginx.conf

# 2) Web panel / API / updates over HTTPS -> main server
mkdir -p /var/www/html
cat > /etc/nginx/sites-available/desklink-gateway <<EOF
server {
    listen 80;
    server_name $GW;
    location /.well-known/acme-challenge/ { root /var/www/html; }
    location / { return 301 https://\$host\$request_uri; }
}
EOF
ln -sf /etc/nginx/sites-available/desklink-gateway /etc/nginx/sites-enabled/desklink-gateway
rm -f /etc/nginx/sites-enabled/default
nginx -t && systemctl restart nginx

if command -v ufw >/dev/null && ufw status | grep -q active; then
  ufw allow 80/tcp; ufw allow 443/tcp; ufw allow 21115:21119/tcp; ufw allow 21116/udp
fi

certbot certonly --webroot -w /var/www/html -d "$GW" --non-interactive --agree-tos \
  --register-unsafely-without-email --keep-until-expiring

cat >> /etc/nginx/sites-available/desklink-gateway <<EOF
server {
    listen 443 ssl http2;
    server_name $GW;
    ssl_certificate     /etc/letsencrypt/live/$GW/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/$GW/privkey.pem;
    client_max_body_size 50m;
    location / {
        proxy_pass https://$MAIN_IP;
        proxy_ssl_server_name on;
        proxy_ssl_name $MAIN;
        proxy_set_header Host $MAIN;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_read_timeout 1h;
    }
}
EOF
nginx -t && systemctl reload nginx
cat > /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh <<'EOF'
#!/bin/sh
systemctl reload nginx
EOF
chmod +x /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh

sleep 2
ok=1
for p in 21115 21116 21117; do
  timeout 5 bash -c "echo > /dev/tcp/$MAIN_IP/$p" 2>/dev/null && echo "port $p -> $MAIN: ok" || { echo "port $p -> $MAIN: FAILED"; ok=0; }
done
code=$(curl -s -o /dev/null -w '%{http_code}' "https://$GW/" || true)
echo "https://$GW/ -> $code"
[[ $ok == 1 ]] && echo "Done. Gateway https://$GW is forwarding to $MAIN." || echo "Some ports failed: check that $MAIN accepts connections from this server."
