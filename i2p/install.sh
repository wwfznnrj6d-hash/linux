#!/usr/bin/env bash
set -euo pipefail

[[ $# -eq 1 ]] || { echo "Usage: $0 USERNAME" >&2; exit 2; }
TARGET_USER=$1
[[ "$TARGET_USER" =~ ^[a-z_][a-z0-9_-]*\$?$ ]] || { echo "Invalid username" >&2; exit 2; }
getent passwd "$TARGET_USER" >/dev/null || { echo "User not found: $TARGET_USER" >&2; exit 1; }
if [[ $EUID -ne 0 ]]; then exec sudo bash "$0" "$TARGET_USER"; fi

ROOT=$(cd -- "$(dirname -- "$0")" && pwd)
USER_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
USER_GROUP=$(id -gn "$TARGET_USER")
[[ -d "$USER_HOME" ]] || { echo "Home directory not found" >&2; exit 1; }

if systemctl is-active --quiet i2pd.service; then
  echo "Stop i2pd.service before installing/updating this integration." >&2
  exit 1
fi

STAMP=$(date -u +%Y%m%dT%H%M%SZ)
BACKUP="/root/i2p-control-backup-$STAMP"
install -d -o root -g root -m 700 "$BACKUP"
for path in /etc/i2pd/i2pd.conf \
  /etc/polkit-1/rules.d/45-linux-i2p-control.rules \
  /usr/local/share/i2p-control/i2p-tray.py \
  /usr/local/share/i2p-control/icons/i2p-router-on.svg \
  /usr/local/share/i2p-control/icons/i2p-router-off.svg \
  /usr/local/share/i2p-control/icons/i2p-router-error.svg \
  "$USER_HOME/.config/autostart/i2p-control-tray.desktop"; do
  if [[ -e "$path" || -L "$path" ]]; then
    rel=${path#/}
    install -d -o root -g root -m 700 "$BACKUP/$(dirname "$rel")"
    cp -a -- "$path" "$BACKUP/$rel"
  fi
done

pacman -S --needed --noconfirm i2pd python-gobject python-dbus gtk3
install -d -o root -g root -m 755 /usr/local/share/i2p-control/icons
install -o root -g root -m 755 "$ROOT/cosmic/i2p-tray.py" /usr/local/share/i2p-control/i2p-tray.py
install -o root -g root -m 644 "$ROOT"/cosmic/icons/*.svg /usr/local/share/i2p-control/icons/
sed "s/@TARGET_USER@/$TARGET_USER/g" "$ROOT/config/i2p-control.polkit.rules.in" > /etc/polkit-1/rules.d/45-linux-i2p-control.rules
chown root:root /etc/polkit-1/rules.d/45-linux-i2p-control.rules
chmod 644 /etc/polkit-1/rules.d/45-linux-i2p-control.rules
install -d -o "$TARGET_USER" -g "$USER_GROUP" -m 755 "$USER_HOME/.config/autostart"
install -o "$TARGET_USER" -g "$USER_GROUP" -m 644 \
  "$ROOT/config/i2p-control-tray.desktop" "$USER_HOME/.config/autostart/i2p-control-tray.desktop"

systemctl daemon-reload
python -m py_compile /usr/local/share/i2p-control/i2p-tray.py
if command -v desktop-file-validate >/dev/null; then
  desktop-file-validate "$USER_HOME/.config/autostart/i2p-control-tray.desktop"
fi

cat <<MSG
Installed I2P router toggle for $TARGET_USER.
Local backup: $BACKUP
i2pd.service is not enabled at boot and was not started.
HTTP proxy: 127.0.0.1:4444; SOCKS proxy: 127.0.0.1:4447.
MSG
