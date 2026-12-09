# 004: Tailscale for remote access, no port forwarding

**Status:** accepted

## Context

I want to reach SSH, CasaOS, PhotoPrism and Samba from outside the house. The server holds personal photos and files, and today nothing on it is reachable from the internet ([decision 003](003-ssh-keys-and-lan-firewall.md)). I don't want that to change just to get remote access.

## Decision

Use **Tailscale**: a WireGuard-based mesh VPN. The server and my Mac join a private tailnet tied to my GitHub login. ufw trusts the `tailscale0` interface; the router has no port forwards.

## Alternatives considered

- **Port forwarding each service:** exposes SSH, Samba and two web UIs straight to internet scanners. Samba in particular should never face the internet. Rejected.
- **Self-hosted WireGuard:** the same encryption, and great to learn, but it needs a forwarded UDP port, dynamic DNS for a changing home IP, and hand-managed keys per device. More moving parts for the same result.
- **Cloudflare Tunnel:** good for publishing websites, but it doesn't carry SSH or SMB well without extra client software, and it routes all traffic through a third party.
- **OpenVPN:** older and slower than WireGuard, with more configuration.

## Consequences

- **Zero open ports:** the server only makes outbound connections, so it stays invisible to the internet.
- **Identity-based access (zero trust):** a device gets in because it logged in with my account, not because it is on a certain network.
- **Dependency on Tailscale's coordination service** for logins and key exchange. Traffic itself is end-to-end encrypted and usually direct. If Tailscale ever went away, self-hosted Headscale or plain WireGuard are drop-in paths.
- **ufw is simpler for remote access** (one interface rule), but every tailnet device can reach every server port. With only my own devices that's fine; ACLs are the fix if that changes.
- The server's key expiry is disabled so it can't silently drop off; the laptop keeps expiry on.
