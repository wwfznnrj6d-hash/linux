# Arch Linux + COSMIC: optional Tor TCP routing

A reusable, opt-in system-wide Tor transparent proxy integration for Arch Linux with COSMIC. It is designed to coexist with NetworkManager, dnscrypt-proxy, zapret, and an existing nftables ruleset: it does **not** edit those configurations or flush firewall tables.

When enabled, public IPv4 TCP is redirected to Tor `TransPort` (9040), DNS over TCP/UDP port 53 is redirected to Tor `DNSPort` (9053), public UDP is blocked, and public IPv6 egress is blocked. Loopback, LAN/private ranges, DHCP, and Tor's own TCP are handled separately. Tor's local SOCKS port is 9050. The COSMIC panel status-area icon toggles the mode with one click: white means enabled, dim gray-white means disabled, red means fail-closed (firewall active but Tor stopped).

> This is not a full VPN. Tor only transports TCP. UDP is blocked, not tunneled. Public IPv6 is fail-closed. LAN/private destinations bypass Tor. Tailscale and other UDP-dependent software may stop working while Tor mode is on.

## Install

On a fully updated Arch Linux COSMIC system, clone this repository and run the installer as the desktop user (it will request sudo):

```sh
git clone https://github.com/wwfznnrj6d-hash/linux.git
cd linux
bash ./install.sh "$USER"
```

Log out and back in if the Tor panel icon does not appear immediately. Make sure the COSMIC panel includes the **Status Area** applet. The installer uses official Arch packages only.

Tor mode is **not** enabled at boot. Use one click on the panel key icon to toggle it. Tor may need a short time to bootstrap after enabling; the icon indicates mode/service state, not anonymity of unrelated application behavior.

## Safety and coexistence

- Installer backs up relevant existing configuration files under `/root/tor-mode-backup-<UTC timestamp>/` before changes.
- dnscrypt-proxy, zapret, NetworkManager, `/etc/resolv.conf`, `/etc/nftables.conf`, and existing firewall tables are not modified. The DNSCrypt service remains running; in Tor mode, local DNS port 53 traffic is redirected to Tor DNSPort.
- Firewall rules live only in the dedicated `inet tor_mode` table. No `flush ruleset`, table flush, or modification of existing nftables chains is used.
- The Tor mode systemd unit starts Tor before installing the rules. It uses `Wants=tor.service`, not `Requires=`, so a Tor crash/stop does not remove the fail-closed firewall.
- A narrow Polkit rule allows the selected desktop user to start/stop only `tor-mode.service` and `tor.service`. The tray process itself is unprivileged.
- Reboot defaults to normal networking; the Tor service and mode unit are not enabled for boot by this installer.

## Files and operation

The installer places Tor configuration in `/etc/tor/torrc`, firewall rules/helper in `/etc/tor-mode/` and `/usr/local/libexec/`, the systemd unit in `/etc/systemd/system/tor-mode.service`, the Polkit rule in `/etc/polkit-1/rules.d/`, and the COSMIC StatusNotifier item/autostart entry in `/usr/local/share/tor-mode/` and the selected user's `~/.config/autostart/`.

Status and logs:

```sh
systemctl status tor-mode.service tor.service
journalctl -u tor.service -b
sudo nft list table inet tor_mode
```

To uninstall and remove only this integration, run `sudo bash ./uninstall.sh "$USER"`. This leaves Tor installed and preserves the backups.
