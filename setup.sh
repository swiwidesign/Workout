#!/usr/bin/env bash
# Turnkey first-run setup for SparkyFitness.
# Generates a .env with strong secrets, then starts the stack.
set -euo pipefail

cd "$(dirname "$0")"

if [ -f .env ]; then
	echo "==> .env already exists; leaving it untouched."
else
	echo "==> Generating .env"

	DOMAIN="${1:-}"
	while [ -z "$DOMAIN" ]; do
		read -rp "Domain to serve the app on (e.g. fitness.example.com): " DOMAIN
	done

	read -rp "Email for Let's Encrypt expiry notices (optional, press Enter to skip): " LE_EMAIL || true
	read -rp "Admin email (the account you'll sign up with, gets admin rights): " ADMIN_EMAIL || true

	gen() { openssl rand -hex 32; }

	cat > .env <<EOF
DOMAIN=${DOMAIN}
SPARKY_FITNESS_FRONTEND_URL=https://${DOMAIN}
LETSENCRYPT_EMAIL=${LE_EMAIL:-}

SPARKY_FITNESS_DB_NAME=sparkyfitness_db
SPARKY_FITNESS_DB_USER=sparky
SPARKY_FITNESS_DB_PASSWORD=$(gen)
SPARKY_FITNESS_APP_DB_USER=sparky_app
SPARKY_FITNESS_APP_DB_PASSWORD=$(gen)

SPARKY_FITNESS_API_ENCRYPTION_KEY=$(gen)
BETTER_AUTH_SECRET=$(gen)

TZ=Etc/UTC
SPARKY_FITNESS_LOG_LEVEL=ERROR
SPARKY_FITNESS_DISABLE_SIGNUP=false
SPARKY_FITNESS_ADMIN_EMAIL=${ADMIN_EMAIL:-}
SPARKY_FITNESS_FORCE_EMAIL_LOGIN=true
EOF
	chmod 600 .env
	echo "==> .env written with freshly generated secrets."
fi

# If an email was provided, prepend a global Caddy option for it (idempotent).
LE_EMAIL_VAL="$(grep -E '^LETSENCRYPT_EMAIL=' .env | cut -d= -f2-)"
if [ -n "${LE_EMAIL_VAL}" ] && ! grep -q "email ${LE_EMAIL_VAL}" Caddyfile; then
	tmp="$(mktemp)"
	printf '{\n\temail %s\n}\n\n' "${LE_EMAIL_VAL}" > "$tmp"
	cat Caddyfile >> "$tmp"
	mv "$tmp" Caddyfile
	echo "==> Added ACME email to Caddyfile."
fi

mkdir -p data/postgresql data/backup data/uploads data/caddy/data data/caddy/config

echo "==> Pulling images and starting…"
docker compose pull
docker compose up -d

echo
echo "==> Done. Watch logs with:  docker compose logs -f"
echo "==> Once DNS for your domain points here and certs issue, open: https://$(grep -E '^DOMAIN=' .env | cut -d= -f2-)"
