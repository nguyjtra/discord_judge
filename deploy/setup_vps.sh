#!/usr/bin/env bash
set -euo pipefail

if [ "${EUID}" -ne 0 ]; then
  echo "Please run this script with sudo: sudo bash deploy/setup_vps.sh"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
APP_USER="${SUDO_USER:-root}"

if [ ! -f "${APP_DIR}/.env" ]; then
  echo "Missing ${APP_DIR}/.env"
  echo "Run: cp ${APP_DIR}/.env.example ${APP_DIR}/.env"
  echo "Then fill in DATABASE_URL, MYSQL_ROOT_PASSWORD, GEMINI_API_KEY, DISCORD_BOT_TOKEN, SMTP_EMAIL, and SMTP_PASSWORD."
  exit 1
fi

echo "==> App directory: ${APP_DIR} (user: ${APP_USER})"

# Ensure a 2GB swapfile on low-RAM (e.g. 1GB Free Tier) VPS
TOTAL_RAM_MB="$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)"
SWAP_ACTIVE="$(swapon --show --noheadings | wc -l)"
if [ "${TOTAL_RAM_MB}" -lt 2048 ] && [ "${SWAP_ACTIVE}" -eq 0 ]; then
  echo "==> Total RAM is ${TOTAL_RAM_MB}MB (< 2048MB). Setting up 2GB swapfile..."
  if [ ! -f /swapfile ]; then
    fallocate -l 2G /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=2048
    chmod 600 /swapfile
    mkswap /swapfile
  fi
  swapon /swapfile
  if ! grep -q '^/swapfile ' /etc/fstab; then
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
  fi
fi

echo "==> Installing system dependencies (Docker, Python venv, Nginx)..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y docker.io python3-venv python3-pip nginx curl
if ! docker compose version >/dev/null 2>&1; then
  apt-get install -y docker-compose-v2 || apt-get install -y docker-compose
fi

echo "==> Enabling Docker and pulling python:3.12-alpine sandbox image..."
systemctl enable --now docker
if [ "${APP_USER}" != "root" ]; then
  usermod -aG docker "${APP_USER}"
fi
docker pull python:3.12-alpine

echo "==> Starting MySQL container..."
cd "${APP_DIR}"
if docker compose version >/dev/null 2>&1; then
  docker compose -f "${APP_DIR}/docker-compose.mysql.yml" --env-file "${APP_DIR}/.env" up -d
else
  docker-compose -f "${APP_DIR}/docker-compose.mysql.yml" up -d
fi

echo "==> Waiting for MySQL container to become healthy..."
for i in $(seq 1 30); do
  HEALTH_STATUS="$(docker inspect --format='{{if .State.Health}}{{.State.Health.Status}}{{else}}starting{{end}}' discord_judge_mysql 2>/dev/null || echo "starting")"
  if [ "${HEALTH_STATUS}" = "healthy" ]; then
    echo "MySQL is healthy."
    break
  fi
  if [ "${i}" -eq 30 ]; then
    echo "MySQL failed to become healthy in time. Check logs with: docker logs discord_judge_mysql"
    exit 1
  fi
  sleep 2
done

echo "==> Setting up Python virtual environment..."
run_as_app_user() {
  if [ "${APP_USER}" = "root" ]; then
    "$@"
  else
    sudo -u "${APP_USER}" "$@"
  fi
}

if [ ! -x "${APP_DIR}/venv/bin/python" ]; then
  run_as_app_user python3 -m venv "${APP_DIR}/venv"
fi
run_as_app_user "${APP_DIR}/venv/bin/pip" install --upgrade pip
run_as_app_user "${APP_DIR}/venv/bin/pip" install -r "${APP_DIR}/requirements.txt"

echo "==> Configuring systemd services..."
cat > /etc/systemd/system/discord-judge-api.service <<EOF
[Unit]
Description=Discord Judge FastAPI Server
After=network.target docker.service
Requires=docker.service

[Service]
Type=simple
User=${APP_USER}
Group=${APP_USER}
SupplementaryGroups=docker
WorkingDirectory=${APP_DIR}
EnvironmentFile=${APP_DIR}/.env
ExecStart=${APP_DIR}/venv/bin/uvicorn main:app --host 127.0.0.1 --port 8000
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/discord-judge-bot.service <<EOF
[Unit]
Description=Discord Judge Bot
After=network.target discord-judge-api.service
Wants=discord-judge-api.service

[Service]
Type=simple
User=${APP_USER}
Group=${APP_USER}
WorkingDirectory=${APP_DIR}
EnvironmentFile=${APP_DIR}/.env
ExecStart=${APP_DIR}/venv/bin/python ${APP_DIR}/bot.py
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable discord-judge-api discord-judge-bot
systemctl restart discord-judge-api
systemctl restart discord-judge-bot

echo "==> Configuring Nginx reverse proxy on port 80..."
cat > /etc/nginx/sites-available/discord-judge <<'EOF'
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;

    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
EOF

ln -sfn /etc/nginx/sites-available/discord-judge /etc/nginx/sites-enabled/discord-judge
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl enable --now nginx
systemctl reload nginx

# Get public IP (use Google Cloud metadata first, then public IP fallback)
PUBLIC_IP="$(curl -fsS -H "Metadata-Flavor: Google" --max-time 2 http://metadata.google.internal/computeMetadata/v1/instance/network-interfaces/0/access-configs/0/external-ip 2>/dev/null || curl -fsS --max-time 3 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"

echo ""
echo "============================================"
echo "Deployment complete!"
echo "Admin console : http://${PUBLIC_IP}/admin"
echo "Health check  : http://${PUBLIC_IP}/"
echo ""
echo "Check service status:"
echo "  systemctl status discord-judge-api discord-judge-bot --no-pager"
echo "  docker ps"
echo "============================================"
