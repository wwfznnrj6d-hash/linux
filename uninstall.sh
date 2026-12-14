#!/usr/bin/env bash
set -euo pipefail

[[ $# -eq 1 ]] || { echo "Usage: $0 USERNAME" >&2; exit 2; }
TARGET_USER=$1
[[ "$TARGET_USER" =~ ^[a-z_][a-z0-9_-]*\$?$ ]] || { echo "Invalid username" >&2; exit 2; }
getent passwd "$TARGET_USER" >/dev/null || { echo "User not found: $TARGET_USER" >&2; exit 1; }
if [[ $EUID -ne 0 ]]; then exec sudo bash "$0" "$TARGET_USER"; fi
USER_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
WAS_MODE=0
systemctl is-active --quiet tor-mode.service && WAS_MODE=1 || true

# Stop the owned integration first; its ExecStop removes only inet tor_mode.
systemctl stop tor-mode.service 2>/dev/null || true
# The installer refuses a pre-existing inet tor_mode table, so this table is ours.
if nft list table inet tor_mode >/dev/null 2>&1; then
  nft delete table inet tor_mode
fi
if [[ $WAS_MODE -eq 1 ]]; then
  systemctl stop tor.service 2>/dev/null || true
fi

# Remove only the marked Tor configuration block; leave all other torrc content intact.
if [[ -f /etc/tor/torrc ]]; then
  python - /etc/tor/torrc <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
start = "# BEGIN linux-tor-integration managed settings\n"
end = "# END linux-tor-integration managed settings\n"
lines = p.read_text().splitlines(keepends=True)
out, inside, found = [], False, False
for line in lines:
    if line == start:
        if inside:
            raise SystemExit("Nested Tor integration markers; refusing to edit torrc")
        inside, found = True, True
        continue
    if line == end:
        if not inside:
            raise SystemExit("Unmatched Tor integration end marker; refusing to edit torrc")
        inside = False
        continue
    if not inside:
        out.append(line)
if inside:
    raise SystemExit("Missing Tor integration end marker; refusing to edit torrc")
if found:
    p.write_text("".join(out))
PY
fi

pkill -u "$TARGET_USER" -f '^/usr/bin/python /usr/local/share/tor-mode/tor-tray.py$' 2>/dev/null || true
rm -f \
  /etc/tor-mode/rules.nft \
  /usr/local/libexec/tor-mode \
  /etc/systemd/system/tor-mode.service \
  /etc/polkit-1/rules.d/45-linux-tor-mode.rules \
  /usr/local/share/tor-mode/tor-tray.py \
  /usr/local/share/tor-mode/icons/tor-mode-on.svg \
  /usr/local/share/tor-mode/icons/tor-mode-off.svg \
  /usr/local/share/tor-mode/icons/tor-mode-error.svg \
  "$USER_HOME/.config/autostart/tor-control-tray.desktop"
rmdir /etc/tor-mode 2>/dev/null || true
rmdir /usr/local/share/tor-mode/icons 2>/dev/null || true
rmdir /usr/local/share/tor-mode 2>/dev/null || true
systemctl daemon-reload
cat <<MSG
Removed the Tor mode integration for $TARGET_USER.
Tor package and local backups were retained. Existing DNS, NetworkManager, zapret,
and firewall configuration files were not restored or modified by this uninstaller.
MSG
