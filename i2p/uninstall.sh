#!/usr/bin/env bash
set -euo pipefail

[[ $# -eq 1 ]] || { echo "Usage: $0 USERNAME" >&2; exit 2; }
TARGET_USER=$1
[[ "$TARGET_USER" =~ ^[a-z_][a-z0-9_-]*\$?$ ]] || { echo "Invalid username" >&2; exit 2; }
getent passwd "$TARGET_USER" >/dev/null || { echo "User not found: $TARGET_USER" >&2; exit 1; }
if [[ $EUID -ne 0 ]]; then exec sudo bash "$0" "$TARGET_USER"; fi
USER_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)

WAS_ACTIVE=0
systemctl is-active --quiet i2pd.service && WAS_ACTIVE=1 || true
systemctl stop i2pd.service 2>/dev/null || true
pkill -u "$TARGET_USER" -f '^/usr/bin/python /usr/local/share/i2p-control/i2p-tray.py$' 2>/dev/null || true

rm -f \
  /etc/polkit-1/rules.d/45-linux-i2p-control.rules \
  /usr/local/share/i2p-control/i2p-tray.py \
  /usr/local/share/i2p-control/icons/i2p-router-on.svg \
  /usr/local/share/i2p-control/icons/i2p-router-off.svg \
  /usr/local/share/i2p-control/icons/i2p-router-error.svg \
  "$USER_HOME/.config/autostart/i2p-control-tray.desktop"
rmdir /usr/local/share/i2p-control/icons 2>/dev/null || true
rmdir /usr/local/share/i2p-control 2>/dev/null || true
systemctl daemon-reload
if [[ "$WAS_ACTIVE" -eq 1 ]]; then
  echo "I2P router stopped. Package and router configuration/data were retained."
else
  echo "I2P toggle removed. Package and router configuration/data were retained."
fi
