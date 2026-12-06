#!/usr/bin/env bash
# DeskLink backup server (high availability).
#
# A backup server normally forwards every DeskLink port to the main server, so all apps
# stay on one network. If the main server stops answering for 2 minutes, the backup runs
# the full DeskLink service itself (same Key, a copy of the panel data) and apps move to
# it by themselves. When the main server is healthy again for 5 minutes, the backup stops
# its own service and forwards again. Several backups can be chained by priority: each
# forwards to the first healthy server that comes before it.
#
# Install (on the backup server, after its DNS name points to it):
#   curl -fsSL https://raw.githubusercontent.com/sinapazoki/desklink/master/server/ha-node.sh -o ha-node.sh
#   sudo bash ha-node.sh install sg.desklink.ir panel.desklink.ir
#   (more backups: sudo bash ha-node.sh install third.desklink.ir panel.desklink.ir,sg.desklink.ir)
# Afterwards:  desklink-ha status | sync | forward | standalone | logs
set -euo pipefail
REPO=${REPO:-sinapazoki/desklink}
RAW="https://raw.githubusercontent.com/$REPO/master/server"
DIR=/opt/desklink
CONF=/etc/desklink-ha.env
KEYFILE=/root/.ssh/desklink_sync
BIN=/usr/local/sbin/desklink-ha
DOWN_AFTER=${DOWN_AFTER:-120}   # seconds without the upstream before taking over
UP_AFTER=${UP_AFTER:-300}       # seconds of a healthy upstream before handing back
SYNC_EVERY=${SYNC_EVERY:-300}   # seconds between panel-data copies

log() { echo "$(date '+%F %T') $*"; }
die() { echo "ERROR: $*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || die "run as root (sudo)"

load() { [[ -f $CONF ]] && . "$CONF"; MODE=${MODE:-forward}; TARGET=${TARGET:-}; }
save() { cat > "$CONF" <<EOF
MY=$MY
UPSTREAMS=$UPSTREAMS
MODE=$MODE
TARGET=$TARGET
EOF
}
ip_of() { getent ahostsv4 "$1" | awk 'NR==1{print $1}'; }
healthy() {  # host: the ID server (21116) and the relay (21117) both accept TCP
  local ip; ip=$(ip_of "$1"); [[ -n $ip ]] || return 1
  timeout 3 bash -c "echo > /dev/tcp/$ip/21116" 2>/dev/null &&
  timeout 3 bash -c "echo > /dev/tcp/$ip/21117" 2>/dev/null
}
first_healthy() {
  local h; IFS=',' read -ra ups <<< "$UPSTREAMS"
  for h in "${ups[@]}"; do healthy "$h" && { echo "$h"; return 0; }; done
  return 1
}

nginx_forward() {  # $1 = upstream host
  local up=$1 ip; ip=$(ip_of "$up"); [[ -n $ip ]] || die "cannot resolve $up"
  cat > /etc/nginx/desklink-stream.conf <<EOF
# DeskLink backup: forwarding to $up ($ip)
stream {
    server { listen 21115;      proxy_pass $ip:21115; }
    server { listen 21116;      proxy_pass $ip:21116; }
    server { listen 21116 udp;  proxy_pass $ip:21116; proxy_timeout 10m; }
    server { listen 21117;      proxy_pass $ip:21117; proxy_timeout 24h; }
    server { listen 21118;      proxy_pass $ip:21118; proxy_timeout 24h; }
    server { listen 21119;      proxy_pass $ip:21119; proxy_timeout 24h; }
}
EOF
  cat > /etc/nginx/sites-available/desklink-ha <<EOF
server {
    listen 80;
    server_name $MY;
    location /.well-known/acme-challenge/ { root /var/www/html; }
    location / { return 301 https://\$host\$request_uri; }
}
server {
    listen 443 ssl http2;
    server_name $MY;
    ssl_certificate     /etc/letsencrypt/live/$MY/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/$MY/privkey.pem;
    client_max_body_size 50m;
    location / {
        proxy_pass https://$ip;
        proxy_ssl_server_name on;
        proxy_ssl_name $up;
        proxy_set_header Host $up;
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
}

nginx_standalone() {  # the backup serves its own panel, like the main server
  printf 'stream {\n}\n' > /etc/nginx/desklink-stream.conf
  sed -e "s|__DOMAIN__|$MY|g" -e "s|__CERT__|/etc/letsencrypt/live/$MY/fullchain.pem|g" \
      -e "s|__CERT_KEY__|/etc/letsencrypt/live/$MY/privkey.pem|g" \
      -e "s|shared:desklink:|shared:desklinkha:|" -e 's|\$desklink_conn_upgrade|$desklinkha_conn_upgrade|g' \
      "$DIR/nginx-desklink.conf" > /etc/nginx/sites-available/desklink-ha
}

go_forward() {
  local up=$1
  log "mode: forward -> $up"
  nginx_forward "$up"
  (cd "$DIR" && docker compose down >/dev/null 2>&1 || true)
  nginx -t -q && systemctl reload nginx
  MODE=forward; TARGET=$up; save
}

go_standalone() {
  log "mode: standalone (no upstream answers)"
  [[ -s $DIR/data/id_ed25519 ]] || { log "no copy of the main server's Key yet: cannot take over"; return 1; }
  nginx_standalone
  nginx -t -q && systemctl reload nginx   # frees 21115-21119 for the service
  (cd "$DIR" && docker compose up -d >/dev/null)
  MODE=standalone; TARGET=""; save
}

do_sync() {  # copy keys + panel data from the main server (only while forwarding)
  load
  [[ $MODE == forward ]] || { log "sync skipped: running standalone"; return 0; }
  local main; main=${UPSTREAMS%%,*}
  local ip; ip=$(ip_of "$main")
  local ssh=(ssh -i "$KEYFILE" -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10)
  mkdir -p "$DIR/data"
  if rsync -a --delete -e "${ssh[*]}" "root@$ip:/opt/desklink/data/" "$DIR/data/" &&
     rsync -a -e "${ssh[*]}" "root@$ip:/opt/desklink/rdpanel.env" "$DIR/rdpanel.env.main"; then
    sed -e "s|^RELAY=.*|RELAY=$MY|" -e "s|^RDPANEL_PUBLIC_URL=.*|RDPANEL_PUBLIC_URL=https://$MY|" \
        "$DIR/rdpanel.env.main" > "$DIR/rdpanel.env"
    rsync -a -e "${ssh[*]}" "root@$ip:/opt/desklink/servers.json" "$DIR/servers.json" 2>/dev/null || true
    date +%s > "$DIR/.last-sync"
    log "sync ok from $main"
  else
    log "sync FAILED from $main (is this server's key in $main:/root/.ssh/authorized_keys?)"
    return 1
  fi
}

monitor() {
  load
  local bad=0 good=0 since_sync=$SYNC_EVERY
  log "monitor started: $MY, upstreams $UPSTREAMS, mode $MODE ${TARGET}"
  while true; do
    load
    local up=""; up=$(first_healthy) || up=""
    if [[ $MODE == forward ]]; then
      if [[ -n $up ]]; then
        bad=0
        [[ $up != "$TARGET" ]] && go_forward "$up"
        if (( since_sync >= SYNC_EVERY )); then do_sync || true; since_sync=0; fi
      else
        bad=$((bad + 15))
        (( bad >= DOWN_AFTER )) && { go_standalone && bad=0 || true; }
      fi
    else
      if [[ -n $up ]]; then
        good=$((good + 15))
        (( good >= UP_AFTER )) && { go_forward "$up"; good=0; since_sync=$SYNC_EVERY; }
      else
        good=0
      fi
    fi
    since_sync=$((since_sync + 15))
    sleep 15
  done
}

install() {
  MY=${1:?usage: ha-node.sh install <this-server-domain> <upstream>[,<upstream2>]}
  UPSTREAMS=${2:?usage: ha-node.sh install <this-server-domain> <upstream>[,<upstream2>]}
  MODE=forward; TARGET=""
  export DEBIAN_FRONTEND=noninteractive
  log "installing packages"
  apt-get update -qq
  apt-get install -y -qq nginx libnginx-mod-stream certbot rsync curl ca-certificates >/dev/null
  command -v docker >/dev/null || curl -fsSL https://get.docker.com | sh >/dev/null
  docker compose version >/dev/null 2>&1 || apt-get install -y -qq docker-compose-plugin >/dev/null || true

  mkdir -p "$DIR/data" /var/www/html
  curl -fsSL "$RAW/compose.yml" -o "$DIR/compose.yml"
  curl -fsSL "$RAW/nginx-desklink.conf" -o "$DIR/nginx-desklink.conf"
  curl -fsSL "$RAW/rdpanel.env.template" | sed "s/__DOMAIN__/$MY/g" > "$DIR/rdpanel.env"
  (cd "$DIR" && docker compose pull -q >/dev/null 2>&1 || true)

  # remove the plain forwarder from gateway-install.sh, if it was used
  rm -f /etc/nginx/sites-enabled/desklink-gateway /etc/nginx/sites-enabled/default
  grep -q 'desklink-stream.conf' /etc/nginx/nginx.conf || echo 'include /etc/nginx/desklink-stream.conf;' >> /etc/nginx/nginx.conf

  # certificate (HTTP-01 through a temporary port-80 site)
  if [[ ! -s /etc/letsencrypt/live/$MY/fullchain.pem ]]; then
    printf 'stream {\n}\n' > /etc/nginx/desklink-stream.conf
    cat > /etc/nginx/sites-available/desklink-ha <<EOF
server { listen 80; server_name $MY; location /.well-known/acme-challenge/ { root /var/www/html; } }
EOF
    ln -sf /etc/nginx/sites-available/desklink-ha /etc/nginx/sites-enabled/desklink-ha
    nginx -t -q && systemctl restart nginx
    certbot certonly --webroot -w /var/www/html -d "$MY" --non-interactive --agree-tos \
      --register-unsafely-without-email --keep-until-expiring
  fi
  mkdir -p /etc/letsencrypt/renewal-hooks/deploy
  printf '#!/bin/sh\nsystemctl reload nginx\n' > /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh
  chmod +x /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh

  local up; up=$(first_healthy) || die "no upstream answers on 21116/21117: $UPSTREAMS"
  nginx_forward "$up"; TARGET=$up
  ln -sf /etc/nginx/sites-available/desklink-ha /etc/nginx/sites-enabled/desklink-ha
  nginx -t -q && systemctl restart nginx
  save

  if command -v ufw >/dev/null && ufw status | grep -q active; then
    ufw allow 80/tcp; ufw allow 443/tcp; ufw allow 21115:21119/tcp; ufw allow 21116/udp
  fi

  [[ -s $KEYFILE ]] || ssh-keygen -q -t ed25519 -N '' -C "desklink-ha@$MY" -f "$KEYFILE"
  install -m 0755 "$0" "$BIN"
  cat > /etc/systemd/system/desklink-ha.service <<EOF
[Unit]
Description=DeskLink backup server monitor
After=network-online.target docker.service nginx.service
Wants=network-online.target

[Service]
ExecStart=$BIN monitor
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable --now desklink-ha >/dev/null

  echo
  echo "Done. $MY forwards to $up and takes over if it stops answering."
  echo
  echo "One more step, on the MAIN server (${UPSTREAMS%%,*}), so this server can copy the Key and panel data:"
  echo
  echo "  echo '$(cat "$KEYFILE.pub")' >> /root/.ssh/authorized_keys"
  echo
  echo "Then here:  desklink-ha sync    (must say 'sync ok')"
}

status() {
  load
  echo "this server : $MY"
  echo "upstreams   : $UPSTREAMS"
  echo "mode        : $MODE ${TARGET:+-> $TARGET}"
  [[ -f $DIR/.last-sync ]] && echo "last sync   : $(date -d @"$(cat "$DIR/.last-sync")" '+%F %T')" || echo "last sync   : never"
  [[ -s $DIR/data/id_ed25519.pub ]] && echo "Key         : $(cat "$DIR/data/id_ed25519.pub")" || echo "Key         : (not copied yet)"
  local h; IFS=',' read -ra ups <<< "$UPSTREAMS"
  for h in "${ups[@]}"; do healthy "$h" && echo "  $h: up" || echo "  $h: DOWN"; done
}

case "${1:-}" in
  install)    shift; install "$@" ;;
  monitor)    monitor ;;
  sync)       do_sync ;;
  status)     status ;;
  forward)    load; up=$(first_healthy) || die "no upstream answers"; go_forward "$up" ;;
  standalone) load; go_standalone ;;
  logs)       journalctl -u desklink-ha -n 100 --no-pager ;;
  *) echo "usage: $0 install <this-domain> <upstream>[,<upstream2>] | status | sync | forward | standalone | logs"; exit 1 ;;
esac
