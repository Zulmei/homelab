# Network

## Topology

```
ISP gateway (bridge mode)
   |
TP-Link Deco mesh (2 nodes) -- routing, DHCP, Wi-Fi
   |   LAN: 192.168.68.0/22
   |
   +-- homeserver        192.168.68.50  (Wi-Fi, DHCP reservation)
   +-- MacBook Air       DHCP           (admin workstation)
   +-- Windows desktop   DHCP

Tailnet (Tailscale, 100.64.0.0/10), reachable from anywhere:
   +-- homeserver        100.x (stable tailnet address)
   +-- MacBook Air       100.x
```

The ISP gateway is in bridge mode so the Deco mesh is the only router. This avoids double NAT and puts every device on one subnet.

## Server addressing

The server gets its address from DHCP, and the Deco has a reservation that always hands it `192.168.68.50`. See [decision 002](decisions/002-dhcp-reservation.md) for why this replaced a static IP in netplan.

Sanitized netplan config: [`config/netplan/00-installer-config.yaml`](../config/netplan/00-installer-config.yaml).

## Exposed services (LAN only)

The `ufw` firewall denies all inbound traffic except these ports, and only from `192.168.68.0/22`. See [security.md](security.md).

| Port | Service |
|---|---|
| 22 | SSH |
| 80 | CasaOS dashboard |
| 137-139, 445 | Samba |
| 2342 | PhotoPrism |
| 3001 | Uptime Kuma (monitoring) |

Port 443 (Caddy, HTTPS) is not in this list on purpose: it is only reachable over Tailscale. See [https.md](https.md).

Nothing is port-forwarded to the internet. Remote access goes through Tailscale instead: ufw also allows any inbound traffic on the `tailscale0` interface, which only carries traffic from my own logged-in devices. See [remote-access.md](remote-access.md).

## DNS

`zulmei.com` is registered with and hosted on Cloudflare. A single wildcard record, `*.zulmei.com`, points at the server's Tailscale address (proxy off), so `photos.`, `status.` and `home.zulmei.com` reach Caddy from any of my devices with Tailscale on and lead nowhere for anyone else. See [https.md](https.md).

## Useful commands

```bash
nmap -sn 192.168.68.0/22   # find live hosts on the LAN
ip -4 addr                 # show IPv4 addresses on the server
ss -tulpn                  # show listening ports and the process behind each
dig +short photos.zulmei.com @1.1.1.1   # check the public DNS answer
sudo netplan try           # test a netplan change with automatic rollback
```
