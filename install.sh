#!/usr/bin/env bash
set -euo pipefail

usage() { echo "Usage: $0 USERNAME" >&2; exit 2; }
[[ $# -eq 1 ]] || usage
TARGET_USER=$1
[[ "$TARGET_USER" =~ ^[a-z_][a-z0-9_-]*\$?$ ]] || { echo "Invalid username" >&2; exit 2; }
getent passwd "$TARGET_USER" >/dev/null || { echo "User not found: $TARGET_USER" >&2; exit 1; }
if [[ $EUID -ne 0 ]]; then exec sudo bash "$0" "$TARGET_USER"; fi

ROOT=$(cd -- "$(dirname -- "$0")" && pwd)
USER_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
[[ -d "$USER_HOME" ]] || { echo "Home directory not found" >&2; exit 1; }
if systemctl is-active --quiet tor-mode.service; then
  echo "Turn Tor mode off before installing/updating this integration." >&2
  exit 1
fi
if nft list table inet tor_mode >/dev/null 2>&1; then
  echo "inet tor_mode already exists; refusing to overwrite a firewall table." >&2
  exit 1
fi

STAMP=$(date -u +%Y%m%dT%H%M%SZ)
BACKUP="/root/tor-mode-backup-$STAMP"
install -d -o root -g root -m 700 "$BACKUP"
backup_path() {
  local src=$1 rel=${1#/}
  if [[ -e "$src" || -L "$src" ]]; then
    install -d -o root -g root -m 700 "$BACKUP/$(dirname "$rel")"
    cp -a -- "$src" "$BACKUP/$rel"
  fi
}

# Preserve system-specific files locally; none of these are edited by this installer.
for path in \
  /etc/nftables.conf \
  /etc/resolv.conf \
  /etc/dnscrypt-proxy/dnscrypt-proxy.toml \
  /etc/NetworkManager/NetworkManager.conf \
  /etc/NetworkManager/conf.d \
  /etc/systemd/system/nftables.service.d \
  /etc/systemd/system/dnscrypt-proxy.service.d \
  /opt/zapret/config \
  /etc/tor/torrc \
  /etc/tor-mode/rules.nft \
  /usr/local/libexec/tor-mode \
  /etc/systemd/system/tor-mode.service \
  /etc/polkit-1/rules.d/45-linux-tor-mode.rules \
  "$USER_HOME/.config/autostart/tor-control-tray.desktop"; do
  backup_path "$path"
done
if [[ ! -e /etc/tor/torrc ]]; then touch "$BACKUP/torrc.absent-before-install"; fi

pacman -S --needed --noconfirm tor nftables python-gobject python-dbus gtk3 cosmic-applets

# Keep the user's torrc: refuse ambiguous pre-existing listener directives.
if [[ ! -e /etc/tor/torrc ]]; then
  echo "Tor package did not create /etc/tor/torrc" >&2
  exit 1
fi
if ! grep -q '^# BEGIN linux-tor-integration managed settings$' /etc/tor/torrc; then
  if grep -Eq '^[[:space:]]*(TransPort|DNSPort|SocksPort)([[:space:]]|$)' /etc/tor/torrc; then
    echo "Existing TransPort/DNSPort/SocksPort settings found; edit torrc manually before retrying." >&2
    exit 1
  fi
  printf '\n' >> /etc/tor/torrc
  cat "$ROOT/config/torrc.block" >> /etc/tor/torrc
fi

TOR_UID=$(id -u tor)
install -d -o root -g root -m 755 /etc/tor-mode /usr/local/libexec /usr/local/share/tor-mode/icons
sed "s/@TOR_UID@/$TOR_UID/g" "$ROOT/config/tor-mode-rules.nft.in" > /etc/tor-mode/rules.nft
chown root:root /etc/tor-mode/rules.nft
chmod 644 /etc/tor-mode/rules.nft
install -o root -g root -m 755 "$ROOT/config/tor-mode-helper" /usr/local/libexec/tor-mode
install -o root -g root -m 644 "$ROOT/config/tor-mode.service" /etc/systemd/system/tor-mode.service
sed "s/@TARGET_USER@/$TARGET_USER/g" "$ROOT/config/tor-mode.polkit.rules.in" > /etc/polkit-1/rules.d/45-linux-tor-mode.rules
chown root:root /etc/polkit-1/rules.d/45-linux-tor-mode.rules
chmod 644 /etc/polkit-1/rules.d/45-linux-tor-mode.rules
install -o root -g root -m 755 "$ROOT/cosmic/tor-tray.py" /usr/local/share/tor-mode/tor-tray.py
install -o root -g root -m 644 "$ROOT"/cosmic/icons/*.svg /usr/local/share/tor-mode/icons/
install -d -o "$TARGET_USER" -g "$(id -gn "$TARGET_USER")" -m 755 "$USER_HOME/.config/autostart"
install -o "$TARGET_USER" -g "$(id -gn "$TARGET_USER")" -m 644 \
  "$ROOT/config/tor-control-tray.desktop" "$USER_HOME/.config/autostart/tor-control-tray.desktop"

systemctl daemon-reload
tor -f /etc/tor/torrc --verify-config
nft -c -f /etc/tor-mode/rules.nft
systemd-analyze verify /etc/systemd/system/tor-mode.service
if command -v desktop-file-validate >/dev/null; then
  desktop-file-validate "$USER_HOME/.config/autostart/tor-control-tray.desktop"
fi

cat <<MSG
Installed for user: $TARGET_USER
Local backup: $BACKUP
Tor mode remains OFF and is not enabled at boot.
Log out/in to start the COSMIC panel icon. Ensure the COSMIC Status Area applet is on the panel.
MSG
