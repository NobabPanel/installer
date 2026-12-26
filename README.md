# Nobab Panel Installer

Quick automated installer for **Nobab Panel** & **Nobab WHM**.

## Ubuntu / Debian / Linux VPS

```bash
curl -fsSL https://raw.githubusercontent.com/NobabPanel/installer/main/install.sh | sudo bash
```

## Windows (PowerShell)

```powershell
irm https://raw.githubusercontent.com/NobabPanel/installer/main/install.ps1 | iex
```

## Update (Linux)

```bash
sudo php /opt/nobabpanel/update.php
```

## Uninstall (Linux)

```bash
sudo systemctl stop nobabpanel.service 2>/dev/null; sudo systemctl disable nobabpanel.service 2>/dev/null; sudo rm -f /etc/systemd/system/nobabpanel.service; sudo systemctl daemon-reload; sudo pkill -f "/opt/nobabpanel/router.php" 2>/dev/null; sudo rm -rf /opt/nobabpanel /tmp/nobabpanel-latest.zip
```
