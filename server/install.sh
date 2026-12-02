#!/usr/bin/env bash
# DeskLink server installer for Ubuntu 22.04 / 24.04 (also Debian 12).
#
#   sudo ./install.sh rd.example.ir admin@example.ir
#   sudo ./install.sh rd.example.ir --cert /path/fullchain.pem --cert-key /path/privkey.pem
#   sudo ./install.sh rd.example.ir admin@example.ir --image-tar rdpanel-0.17.tar.gz
#
# The domain's DNS A record must already point to this server.
# Safe to run again: existing keys, database and settings are kept.
set -euo pipefail

DIR=/opt/desklink
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE="ghcr.io/bropines/rdpanel:0.17"

say()  { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run as root (sudo)"
[[ $# -ge 1 ]] || die "usage: $0 <domain> [email] [--cert FILE --cert-key FILE] [--image-tar FILE]"

DOMAIN="$1"; shift
EMAIL=""; CERT=""; CERT_KEY=""; IMAGE_TAR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --cert)      CERT="$2"; shift 2 ;;
    --cert-key)  CERT_KEY="$2"; shift 2 ;;
    --image-tar) IMAGE_TAR="$2"; shift 2 ;;
    -*)          die "unknown option $1" ;;
    *)           EMAIL="$1"; shift ;;
  esac
done
[[ "$DOMAIN" =~ ^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] || die "'$DOMAIN' is not a domain name (an IP can't get an HTTPS certificate)"
if [[ -n "$CERT" || -n "$CERT_KEY" ]]; then
  [[ -f "$CERT" && -f "$CERT_KEY" ]] || die "--cert and --cert-key must both point to existing files"
fi
if [[ -z "$CERT" && -z "$EMAIL" ]]; then
  die "give an email for Let's Encrypt, or your own certificate with --cert/--cert-key"
fi

# ------------------------------------------------------------------ packages
say "Installing packages (docker, nginx, certbot) from the distro repositories"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
PKGS=(docker.io nginx curl ca-certificates openssl)
[[ -z "$CERT" ]] && PKGS+=(certbot)
if apt-cache show docker-compose-v2 >/dev/null 2>&1; then PKGS+=(docker-compose-v2);
elif apt-cache show docker-compose-plugin >/dev/null 2>&1; then PKGS+=(docker-compose-plugin); fi
apt-get install -y -q "${PKGS[@]}"
systemctl enable --now docker nginx >/dev/null
docker compose version >/dev/null 2>&1 || die "docker compose plugin is missing; install docker-compose-v2"

# ------------------------------------------------------------------ files
say "Writing $DIR"
mkdir -p "$DIR/data"
install -m 644 "$HERE/compose.yml" "$DIR/compose.yml"
if [[ -f "$DIR/rdpanel.env" ]]; then
  warn "keeping existing $DIR/rdpanel.env"
else
  sed "s/__DOMAIN__/$DOMAIN/g" "$HERE/rdpanel.env.template" > "$DIR/rdpanel.env"
fi
chmod 600 "$DIR/rdpanel.env"

# ------------------------------------------------------------------ image
cd "$DIR"
if [[ -n "$IMAGE_TAR" ]]; then
  say "Loading image from $IMAGE_TAR"
  docker load -i "$IMAGE_TAR"
elif ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
  say "Pulling $IMAGE"
  if ! docker compose pull; then
    die "could not download $IMAGE from this server.
    On a machine outside Iran run:
      docker pull $IMAGE && docker save $IMAGE | gzip > rdpanel-0.17.tar.gz
    copy the file here, then run this script again with:  --image-tar rdpanel-0.17.tar.gz"
  fi
fi

say "Starting the server"
docker compose up -d

say "Waiting for the server key"
for _ in $(seq 1 60); do [[ -s data/id_ed25519.pub ]] && break; sleep 1; done
[[ -s data/id_ed25519.pub ]] || die "no key after 60 s; check: docker compose -f $DIR/compose.yml logs"
KEY="$(tr -d '\r\n' < data/id_ed25519.pub)"

# ------------------------------------------------------------------ TLS + nginx
mkdir -p /var/www/certbot
# servers with IPv6 disabled in the kernel can't open [::] sockets
no_v6() { if [[ -f /proc/net/if_inet6 ]]; then cat; else grep -v 'listen \[::\]'; fi; }
if [[ -z "$CERT" ]]; then
  CERT="/etc/letsencrypt/live/$DOMAIN/fullchain.pem"
  CERT_KEY="/etc/letsencrypt/live/$DOMAIN/privkey.pem"
  if [[ ! -f "$CERT" ]]; then
    say "Getting a Let's Encrypt certificate for $DOMAIN"
    # temporary HTTP-only site for the ACME challenge
    no_v6 > /etc/nginx/sites-available/desklink <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN;
    location /.well-known/acme-challenge/ { root /var/www/certbot; }
}
EOF
    ln -sf /etc/nginx/sites-available/desklink /etc/nginx/sites-enabled/desklink
    nginx -t && systemctl reload nginx
    certbot certonly --webroot -w /var/www/certbot -d "$DOMAIN" \
      --email "$EMAIL" --agree-tos --non-interactive \
      --deploy-hook "systemctl reload nginx" \
      || die "certificate request failed: check that $DOMAIN points here and port 80 is open"
  fi
fi

say "Configuring nginx"
sed -e "s|__DOMAIN__|$DOMAIN|g" -e "s|__CERT__|$CERT|g" -e "s|__CERT_KEY__|$CERT_KEY|g" \
  "$HERE/nginx-desklink.conf" | no_v6 > /etc/nginx/sites-available/desklink
ln -sf /etc/nginx/sites-available/desklink /etc/nginx/sites-enabled/desklink
nginx -t
systemctl reload nginx

# ------------------------------------------------------------------ firewall
if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
  say "Opening ports in ufw"
  ufw allow 80/tcp >/dev/null; ufw allow 443/tcp >/dev/null
  ufw allow 21115:21117/tcp >/dev/null; ufw allow 21116/udp >/dev/null
fi

# ------------------------------------------------------------------ admin user
ADMIN_FILE="$DIR/admin-password.txt"
if [[ ! -f "$ADMIN_FILE" ]]; then
  say "Creating panel admin 'admin'"
  sleep 3
  PASS="$(openssl rand -base64 18 | tr -d '/+=' | cut -c1-20)"
  if printf '%s\n' "$PASS" | docker compose exec -T rustdesk rdpanel user create --admin --password-stdin admin; then
    printf 'admin\n%s\n' "$PASS" > "$ADMIN_FILE"; chmod 600 "$ADMIN_FILE"
  else
    warn "admin not created (maybe it exists already). Create one with:"
    warn "  cd $DIR && docker compose exec rustdesk rdpanel user create --admin admin"
  fi
fi

# ------------------------------------------------------------------ done
cat <<EOF

────────────────────────────────────────────────────────────
 DeskLink server is running.

 Panel:        https://$DOMAIN
 Admin login:  $( [[ -f "$ADMIN_FILE" ]] && echo "see $ADMIN_FILE" || echo "(create it as shown above)" )

 Put these in branding/brand.env, then build the clients:
   SERVER_HOST=$DOMAIN
   SERVER_KEY=$KEY
   API_URL=https://$DOMAIN

 Ports that must be open to clients:
   TCP 21115, 21116, 21117   UDP 21116   TCP 443 (and 80 for certificate renewal)

 Back up regularly:  $DIR/data   (losing id_ed25519 means rebuilding every client)
────────────────────────────────────────────────────────────
EOF
