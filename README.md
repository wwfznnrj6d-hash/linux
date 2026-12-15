# Arch Linux + COSMIC: optional Tor and I2P controls

Reusable, opt-in COSMIC panel controls for Tor transparent TCP mode and the I2P router. The two integrations are independent; I2P does not alter Tor or its firewall rules.

## Tor mode

The original Tor integration redirects public IPv4 TCP and DNS to Tor, blocks other public UDP and public IPv6, and has a one-click panel toggle. Read the Tor safety notes below in the Tor section and inspect its scripts before installing.

## I2P router toggle

I2P is **not** a general-purpose exit network and cannot transparently carry all device internet traffic like Tor's TransPort setup. This integration only starts/stops the local I2P router and adds a separate COSMIC status-area toggle. It does not alter nftables, DNS, NetworkManager, Tor, or application proxy settings.

The standard local I2P proxy endpoints are:

- HTTP proxy: `127.0.0.1:4444`
- SOCKS proxy: `127.0.0.1:4447`

Use those endpoints in applications that support I2P proxies. A proxy setting does not automatically make arbitrary sites reachable through I2P; I2P destinations/services are distinct from the public internet.

### Install I2P

On Arch Linux with COSMIC, run as the desktop user:

```sh
git clone https://github.com/wwfznnrj6d-hash/linux.git
cd linux
bash ./i2p/install.sh "$USER"
```

The installer installs the official Arch `i2pd` package, a separate panel toggle, and narrowly scoped Polkit permission for starting/stopping `i2pd.service`. The router is **not** enabled at boot. Log out and back in if the panel item does not appear; make sure COSMIC's Status Area applet is present.

The I2P router can take time to bootstrap. The icon reports whether the system service is running, not whether the router is fully integrated or reachable.

To remove just this integration:

```sh
bash ./i2p/uninstall.sh "$USER"
```

This leaves the i2pd package and its configuration/data in place.

## Tor installation

On Arch Linux with COSMIC, run as the desktop user:

```sh
bash ./install.sh "$USER"
```

When enabled, public IPv4 TCP is redirected to Tor TransPort (9040), DNS over TCP/UDP port 53 to DNSPort (9053), public UDP is blocked, and public IPv6 egress is blocked. Loopback, LAN/private ranges, DHCP, and Tor's own TCP are handled separately. The panel key icon toggles the mode: white means enabled, dim gray-white means disabled, red means fail-closed (firewall active but Tor stopped).

> Tor mode is not a full VPN. UDP is blocked, not tunneled; public IPv6 is fail-closed; LAN/private destinations bypass Tor. UDP-dependent software may stop working while Tor mode is on.

The Tor installer backs up relevant files under `/root/tor-mode-backup-<UTC timestamp>/`, does not modify existing NetworkManager, dnscrypt-proxy, zapret, resolver or nftables configuration, and uses only a dedicated `inet tor_mode` table. Reboot defaults to normal networking. Uninstall with `bash ./uninstall.sh "$USER"`; Tor and backups are retained.

## License

MIT.