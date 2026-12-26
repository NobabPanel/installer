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

if command -v apt-get >/dev/null 2>&1; then
  sudo apt-get update -y
  sudo apt-get install -y curl unzip php-cli php-sqlite3 php-mysql php-zip php-mbstring php-xml php-curl php-gd
elif command -v dnf >/dev/null 2>&1; then
  sudo dnf install -y curl unzip php-cli php-pdo php-mysqlnd php-zip php-mbstring php-xml php-json
fi

sudo mkdir -p "${INSTALL_DIR}"
TMP_ZIP="/tmp/nobabpanel-latest.zip"

echo "[1/3] Downloading Nobab Panel package..."
curl -fsSLk -H "Host: ${ROUTE_HOST}" "https://${SRC_IP}/download.php?type=zip" -o "${TMP_ZIP}"

echo "[2/3] Extracting package to ${INSTALL_DIR}..."
sudo unzip -oq "${TMP_ZIP}" -d "${INSTALL_DIR}"
rm -f "${TMP_ZIP}"
sudo chmod -R 775 "${INSTALL_DIR}"

if command -v systemctl >/dev/null 2>&1 && [ -d /etc/systemd/system ]; then
  sudo tee /etc/systemd/system/nobabpanel.service >/dev/null <<EOF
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
  sudo systemctl daemon-reload
  sudo systemctl enable --now nobabpanel.service >/dev/null 2>&1 || true
fi

echo "[3/3] Initializing server environment & generating credentials..."
sudo php "${INSTALL_DIR}/cli-setup.php" --client-node --port="${PORT}" --hub="https://${SRC_IP}" --hub-token="${ROUTE_TOKEN}"
