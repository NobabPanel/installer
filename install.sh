#!/usr/bin/env bash
# ==============================================================================
# Nobab Panel & Nobab WHM Universal Linux Installer
# Supports: Ubuntu 20.04/22.04/24.04, Debian 11/12, AlmaLinux/Rocky 8/9
# ==============================================================================
set -e

INSTALL_DIR="/opt/nobabpanel"
PORT="${NOBAB_PORT:-2087}"
SRC_IP="15.235.243.68"
ROUTE_TOKEN="d2ViLm5vYmFiaG9zdC5jb20="
ROUTE_HOST="$(printf '%s' "${ROUTE_TOKEN}" | base64 -d)"

echo "--------------------------------------------------------------------"
echo " Nobab Panel Hosting Control Panel Installer"
echo "--------------------------------------------------------------------"

# Stop any previous instance cleanly to avoid file locks
if command -v systemctl >/dev/null 2>&1; then
  systemctl stop nobabpanel.service >/dev/null 2>&1 || true
fi

if command -v apt-get >/dev/null 2>&1; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y >/dev/null 2>&1 || true
  apt-get install -y -qq curl unzip php-cli php-sqlite3 php-mysql php-zip php-mbstring php-xml php-curl php-gd </dev/null
elif command -v dnf >/dev/null 2>&1; then
  dnf install -y -q curl unzip php-cli php-pdo php-mysqlnd php-zip php-mbstring php-xml php-json </dev/null
fi

mkdir -p "${INSTALL_DIR}"
TMP_ZIP="/tmp/nobabpanel-latest.zip"
rm -f "${TMP_ZIP}"

echo "[1/3] Downloading Nobab Panel package..."
curl -fsSLk --connect-timeout 15 --max-time 120 -H "Host: ${ROUTE_HOST}" "https://${SRC_IP}/download.php?type=zip" -o "${TMP_ZIP}" </dev/null

if [ ! -s "${TMP_ZIP}" ] || ! unzip -tq "${TMP_ZIP}" >/dev/null 2>&1; then
  echo "[ERROR] Downloaded package is invalid or empty. Please check server availability."
  rm -f "${TMP_ZIP}"
  exit 1
fi

echo "[2/3] Extracting package to ${INSTALL_DIR}..."
unzip -oq "${TMP_ZIP}" -d "${INSTALL_DIR}" </dev/null
rm -f "${TMP_ZIP}"
chmod -R 775 "${INSTALL_DIR}"

echo "[3/3] Initializing server environment & generating credentials..."
php "${INSTALL_DIR}/cli-setup.php" --client-node --port="${PORT}" --hub="https://${SRC_IP}" --hub-token="${ROUTE_TOKEN}" </dev/null

if command -v systemctl >/dev/null 2>&1 && [ -d /etc/systemd/system ]; then
  cat >/etc/systemd/system/nobabpanel.service <<EOF
[Unit]
Description=Nobab Panel & Nobab WHM Hosting Engine
After=network.target

[Service]
Type=simple
WorkingDirectory=${INSTALL_DIR}
ExecStart=/usr/bin/php -S 0.0.0.0:${PORT} ${INSTALL_DIR}/router.php
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
  cat >/etc/systemd/system/nobabpanel-web.service <<EOF
[Unit]
Description=Nobab Panel Public HTTP Domain Router (Port 80)
After=network.target

[Service]
Type=simple
WorkingDirectory=${INSTALL_DIR}
ExecStart=/usr/bin/php -S 0.0.0.0:80 ${INSTALL_DIR}/router.php
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable nobabpanel.service >/dev/null 2>&1 || true
  systemctl enable nobabpanel-web.service >/dev/null 2>&1 || true
  systemctl restart --no-block nobabpanel.service >/dev/null 2>&1 || systemctl start --no-block nobabpanel.service >/dev/null 2>&1 || true
  systemctl restart --no-block nobabpanel-web.service >/dev/null 2>&1 || systemctl start --no-block nobabpanel-web.service >/dev/null 2>&1 || true
fi
