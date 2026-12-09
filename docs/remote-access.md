# Remote access with Tailscale

How I reach the server from outside the house (campus, coffee shops, cellular) without opening a single port on the router.

| | |
|---|---|
| **Tool** | [Tailscale](https://tailscale.com) (WireGuard-based mesh VPN) |
| **Devices on the tailnet** | `homeserver` (Ubuntu), MacBook Air (macOS) |
| **Identity** | Tailnet owned by my GitHub account; every device logs in with it |
| **Router changes** | None. No port forwarding, no public IP needed |
| **Firewall** | One extra ufw rule: allow inbound on `tailscale0` |

Why Tailscale and not plain WireGuard or port forwarding: [decision 004](decisions/004-tailscale-remote-access.md).

## How it works

Each device runs the Tailscale client and gets a stable private address in `100.64.0.0/10`. Devices find each other through Tailscale's coordination server, then connect **directly, peer to peer**, encrypted with WireGuard. If a direct path is impossible (strict NAT), traffic falls back to an encrypted relay (DERP). Tailscale never sees the traffic itself.

Because the server makes only outbound connections, nothing on the home network is exposed to the internet.

```mermaid
flowchart LR
    MAC[MacBook Air<br/>anywhere] <-- WireGuard tunnel<br/>direct, peer to peer --> SRV[homeserver<br/>tailscale0]
    MAC -. login / key exchange .-> CO[Tailscale<br/>coordination server]
    SRV -. login / key exchange .-> CO
    INTERNET((Internet)) -- no open ports --x ROUTER[Deco router]
```

## Setup

### 1. Mac

Installed the Tailscale app from tailscale.com/download, approved the VPN configuration and the network extension (System Settings > General > Login Items & Extensions > Network Extensions), turned on **Start at login**, and signed in with GitHub, which created the tailnet.

### 2. Server

Over SSH on the LAN:

```bash
curl -fsSL https://tailscale.com/install.sh | sh   # official installer, adds Tailscale's apt repo
sudo tailscale up                                  # prints a login URL; opened it on the Mac and approved
tailscale ip -4                                    # the server's 100.x tailnet address
```

The apt repo means Tailscale updates with the rest of the system on `apt upgrade`. No auth key was used, so there is no secret to store. If one is ever needed for automation, it goes in an ignored `.env`, never in this repo.

### 3. Firewall

ufw only allowed the home LAN, so tailnet traffic was blocked. One rule trusts the Tailscale interface, which only carries traffic from my own authenticated devices:

```bash
sudo ufw allow in on tailscale0 comment 'Tailscale tailnet'
```

Also added to [`config/ufw/rules.sh`](../config/ufw/rules.sh). The LAN rules are unchanged.

### 4. Key expiry

Tailscale makes each device re-authenticate every 180 days by default. In the admin console (Machines > `homeserver` > ⋯ > **Disable key expiry**) I turned that off for the server only, because a headless server can't click "log in again" and would silently drop off. The Mac keeps expiry on: if it is lost or stolen, it falls off the tailnet by itself, and re-authenticating a laptop takes one click.

## Verify

Tested from the Mac on a phone hotspot (off the home network), using the server's tailnet address:

| Service | Test | Result |
|---|---|---|
| SSH | `ssh <user>@<tailscale-ip>` | works |
| CasaOS | `http://<tailscale-ip>` | works |
| PhotoPrism | `http://<tailscale-ip>:2342` | works |
| Samba | Finder > Cmd+K > `smb://<user>@<tailscale-ip>` | works on Wi-Fi; stalls on the phone hotspot (see [troubleshooting](troubleshooting.md#samba-stalls-over-tailscale-on-a-phone-hotspot)) |

Useful checks:

```bash
tailscale status          # peers, and whether each is "direct" or via a relay
tailscale ping <peer>     # latency and path to a peer
nc -vz <tailscale-ip> 445 # from the Mac: is a port reachable through the tunnel?
sudo ufw status verbose   # the tailscale0 rule is present
```

`tailscale status` showed the Mac as `active; direct` even over cellular, so no relay was involved.

## Rollout results (2026-12-08)

- Tailscale installed on the Mac and the server; both on one tailnet.
- `ufw allow in on tailscale0` added; LAN rules unchanged.
- SSH, CasaOS and PhotoPrism worked over a phone hotspot. Samba authenticated over the hotspot but stalled listing shares, and worked over Tailscale on Wi-Fi.
- Key expiry disabled for `homeserver` only.

## Possible next steps

- MagicDNS hostnames (`ssh <user>@homeserver`) instead of 100.x addresses.
- Tailscale on my phone to view PhotoPrism remotely.
- Access control lists (ACLs) once there are more devices, so e.g. a phone can reach PhotoPrism but not SSH.
