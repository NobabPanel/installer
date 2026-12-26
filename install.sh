#!/usr/bin/env bash
# ==============================================================================
# Nobab Panel & Nobab WHM Universal Linux Installer (Client VPS ONLY)
# - MariaDB (MySQL) Database Engine
# - Official phpMyAdmin (Real upstream version)
# - Automatic Free Let's Encrypt SSL via Caddy (Zero manual setup)
# - Multi-port Panel (2087) + Public Domain Router (80 / 443)
#
# SAFETY: Automatically ABORTS if CyberPanel is detected!
# NEVER run this script on your Master CyberPanel server (15.235.243.68).
# ==============================================================================
set -e

if [ -d "/usr/local/CyberCP" ]; then
  echo "[SAFETY ABORT] CyberPanel detected on this server!"
  echo "This installer is for fresh dedicated client VPS nodes ONLY."
  echo "Do NOT run it on your live CyberPanel server."
  exit 1
fi

INSTALL_DIR="/opt/nobabpanel"
PORT="${NOBAB_PORT:-2087}"
WEB_PORT="8088"
PMA_PORT="2090"
SRC_IP="15.235.243.68"
ROUTE_TOKEN="d2ViLm5vYmFiaG9zdC5jb20="
ROUTE_HOST="$(printf '%s' "${ROUTE_TOKEN}" | base64 -d)"

echo "--------------------------------------------------------------------"
echo " Nobab Panel Hosting Control Panel Installer"
echo " (MariaDB + Official phpMyAdmin + Automatic Free SSL)"
echo "--------------------------------------------------------------------"

if command -v systemctl >/dev/null 2>&1; then
  systemctl stop nobabpanel.service >/dev/null 2>&1 || true
  systemctl stop nobabpanel-web.service >/dev/null 2>&1 || true
fi

if command -v apt-get >/dev/null 2>&1; then
  export DEBIAN_FRONTEND=noninteractive
  export NEEDRESTART_MODE=a
  export UCF_FORCE_CONFOLD=1
  apt-get update -y >/dev/null 2>&1 || true
  apt-get install -y -qq -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" \
    curl unzip debian-keyring debian-archive-keyring apt-transport-https gpg \
    php-cli php-sqlite3 php-mysql php-zip php-mbstring php-xml php-curl php-gd php-bcmath php-intl \
    mariadb-server </dev/null

  # Install Official phpMyAdmin (non-interactive, standalone zip from official source)
  if [ ! -d "/opt/phpmyadmin" ]; then
    echo "[1/5] Installing official phpMyAdmin..."
    PMA_VER="5.2.1"
    curl -fsSL --connect-timeout 15 --max-time 120 \
      "https://files.phpmyadmin.net/phpMyAdmin/${PMA_VER}/phpMyAdmin-${PMA_VER}-all-languages.zip" \
      -o /tmp/pma.zip </dev/null
    mkdir -p /opt/phpmyadmin
    unzip -oq /tmp/pma.zip -d /opt/phpmyadmin </dev/null
    mv /opt/phpmyadmin/phpMyAdmin-${PMA_VER}-all-languages/* /opt/phpmyadmin/
    rm -rf /opt/phpmyadmin/phpMyAdmin-${PMA_VER}-all-languages /tmp/pma.zip
    cp /opt/phpmyadmin/config.sample.inc.php /opt/phpmyadmin/config.inc.php
    BLOWFISH=$(openssl rand -hex 16)
    sed -i "s|\$cfg\['blowfish_secret'\] = '';|\$cfg['blowfish_secret'] = '${BLOWFISH}';|" /opt/phpmyadmin/config.inc.php
  fi

  # Start MariaDB cleanly & configure root password for Nobab Panel provisioning
  systemctl enable --now mariadb >/dev/null 2>&1 || true
  MARIA_PASS=$(openssl rand -hex 12)
  if [ -f "${INSTALL_DIR}/storage/system/mariadb.json" ]; then
    MARIA_PASS=$(php -r '$c=json_decode(@file_get_contents($argv[1]),true);echo $c["pass"]??"";' "${INSTALL_DIR}/storage/system/mariadb.json" 2>/dev/null || echo "${MARIA_PASS}")
  fi
  if [ -n "${MARIA_PASS}" ]; then
    mariadb -u root -e "CREATE USER IF NOT EXISTS 'nobab_admin'@'127.0.0.1' IDENTIFIED BY '${MARIA_PASS}'; ALTER USER 'nobab_admin'@'127.0.0.1' IDENTIFIED BY '${MARIA_PASS}'; GRANT ALL PRIVILEGES ON *.* TO 'nobab_admin'@'127.0.0.1' WITH GRANT OPTION; FLUSH PRIVILEGES;" 2>/dev/null || true
    mkdir -p "${INSTALL_DIR}/storage/system"
    cat >"${INSTALL_DIR}/storage/system/mariadb.json" <<MARIACFG
{
  "host": "127.0.0.1",
  "port": "3306",
  "user": "nobab_admin",
  "pass": "${MARIA_PASS}"
}
MARIACFG
    chmod 600 "${INSTALL_DIR}/storage/system/mariadb.json"
  fi

  # Configure phpMyAdmin 1-click Signon Auto-Login
  if [ -d "/opt/phpmyadmin" ]; then
    BLOWFISH=$(openssl rand -hex 16)
    cat >/opt/phpmyadmin/config.inc.php <<PMACFG
<?php
\$cfg['blowfish_secret'] = '${BLOWFISH}';
\$i = 0;
\$i++;
\$cfg['Servers'][\$i]['auth_type'] = 'signon';
\$cfg['Servers'][\$i]['SignonSession'] = 'NobabPmaSignon';
\$cfg['Servers'][\$i]['SignonURL'] = '/nobab-signon.php';
\$cfg['Servers'][\$i]['host'] = '127.0.0.1';
\$cfg['Servers'][\$i]['port'] = '3306';
\$cfg['Servers'][\$i]['AllowNoPassword'] = false;
PMACFG
    cat >/opt/phpmyadmin/nobab-signon.php <<'PMASSO'
<?php
declare(strict_types=1);
session_name('NobabPmaSignon');
session_start();
$token = preg_replace('/[^a-f0-9]/', '', (string)($_GET['token'] ?? ''));
if ($token !== '') {
    $file = '/tmp/nobab_pma_sso_' . $token . '.json';
    if (is_file($file)) {
        $data = json_decode((string)file_get_contents($file), true);
        @unlink($file);
        if (is_array($data) && (int)($data['exp'] ?? 0) >= time() && !empty($data['user'])) {
            $_SESSION['PMA_single_signon_user'] = (string)$data['user'];
            $_SESSION['PMA_single_signon_password'] = (string)($data['pass'] ?? '');
            $_SESSION['PMA_single_signon_host'] = '127.0.0.1';
            $db = (string)($data['db'] ?? '');
            header('Location: /index.php' . ($db !== '' ? '?route=/database/structure&db=' . urlencode($db) : ''));
            exit;
        }
    }
}
http_response_code(403);
echo '<!DOCTYPE html><html><body style="font-family:sans-serif;text-align:center;padding:50px"><h3>Session expired</h3><p>Please open phpMyAdmin from your Nobab Panel (cPanel) dashboard.</p></body></html>';
PMASSO
  fi

  # Install Caddy for automatic Free Let's Encrypt SSL on ports 80/443
  if ! command -v caddy >/dev/null 2>&1; then
    echo "[2/5] Installing Caddy (Automatic Free SSL engine)..."
    curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' </dev/null | gpg --batch --yes --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg 2>/dev/null || true
    curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' </dev/null | tee /etc/apt/sources.list.d/caddy-stable.list >/dev/null 2>&1 || true
    apt-get update -y >/dev/null 2>&1 || true
    apt-get install -y -qq -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" caddy </dev/null || true
  fi
fi

mkdir -p "${INSTALL_DIR}"
TMP_ZIP="/tmp/nobabpanel-latest.zip"
rm -f "${TMP_ZIP}"

echo "[3/5] Downloading Nobab Panel package..."
curl -fsSLk --connect-timeout 15 --max-time 120 -H "Host: ${ROUTE_HOST}" "https://${SRC_IP}/download.php?type=zip" -o "${TMP_ZIP}" </dev/null

if [ ! -s "${TMP_ZIP}" ] || ! unzip -tq "${TMP_ZIP}" >/dev/null 2>&1; then
  echo "[ERROR] Downloaded package is invalid or empty."
  rm -f "${TMP_ZIP}"
  exit 1
fi

echo "[4/5] Extracting package to ${INSTALL_DIR}..."
unzip -oq "${TMP_ZIP}" -d "${INSTALL_DIR}" </dev/null
rm -f "${TMP_ZIP}"
chmod -R 775 "${INSTALL_DIR}"

echo "[5/5] Initializing environment & services..."
php "${INSTALL_DIR}/cli-setup.php" --client-node --port="${PORT}" --hub="https://${SRC_IP}" --hub-token="${ROUTE_TOKEN}" </dev/null

if command -v systemctl >/dev/null 2>&1 && [ -d /etc/systemd/system ]; then
  # 1. Control Panel (WHM / cPanel) on port 2087
  cat >/etc/systemd/system/nobabpanel.service <<EOF
[Unit]
Description=Nobab Panel & Nobab WHM Hosting Engine
After=network.target mariadb.service

[Service]
Type=simple
WorkingDirectory=${INSTALL_DIR}
ExecStart=/usr/bin/php -S 0.0.0.0:${PORT} ${INSTALL_DIR}/router.php
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

  # 2. Internal Domain Web Router on 127.0.0.1:8088 (fronted by Caddy for auto-SSL)
  cat >/etc/systemd/system/nobabpanel-web.service <<EOF
[Unit]
Description=Nobab Panel Domain Router (Internal 8088)
After=network.target mariadb.service

[Service]
Type=simple
WorkingDirectory=${INSTALL_DIR}
ExecStart=/usr/bin/php -S 127.0.0.1:${WEB_PORT} ${INSTALL_DIR}/router.php
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

  # 3. Official phpMyAdmin service on port 2090
  if [ -d "/opt/phpmyadmin" ]; then
    cat >/etc/systemd/system/nobabpanel-pma.service <<EOF
[Unit]
Description=Official phpMyAdmin (MySQL/MariaDB)
After=network.target mariadb.service

[Service]
Type=simple
WorkingDirectory=/opt/phpmyadmin
ExecStart=/usr/bin/php -S 0.0.0.0:${PMA_PORT} -t /opt/phpmyadmin
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
  fi

  # 4. Configure Caddy (Modern Caddyfile without deprecated interval/burst)
  CADDY_OK=0
  if command -v caddy >/dev/null 2>&1; then
    cat >/etc/caddy/Caddyfile <<EOF
{
    auto_https on
}

http://, https:// {
    tls {
        on_demand
    }
    reverse_proxy 127.0.0.1:${WEB_PORT}
}
EOF
    if caddy validate --config /etc/caddy/Caddyfile >/dev/null 2>&1; then
      systemctl enable caddy >/dev/null 2>&1 || true
      systemctl restart caddy >/dev/null 2>&1 || true
      sleep 1
      if systemctl is-active --quiet caddy; then
        CADDY_OK=1
      fi
    fi
  fi

  # Fallback: if Caddy is not active, expose port 80 directly so domains never get connection refused
  if [ "${CADDY_OK}" -eq 0 ]; then
    sed -i "s|127.0.0.1:${WEB_PORT}|0.0.0.0:80|" /etc/systemd/system/nobabpanel-web.service
  fi

  systemctl daemon-reload
  systemctl enable nobabpanel.service nobabpanel-web.service nobabpanel-pma.service >/dev/null 2>&1 || true
  systemctl restart --no-block nobabpanel.service >/dev/null 2>&1 || true
  systemctl restart --no-block nobabpanel-web.service >/dev/null 2>&1 || true
  systemctl restart --no-block nobabpanel-pma.service >/dev/null 2>&1 || true
fi

DETECTED_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
echo "Official phpMyAdmin : http://${DETECTED_IP:-localhost}:${PMA_PORT}"
echo "AutoSSL Engine      : Caddy (Free Let's Encrypt enabled on ports 80/443)"
