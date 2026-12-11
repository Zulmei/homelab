# Security baseline: SSH keys, firewall, fail2ban

How the server is locked down, and how to check that it still is. Everything here is applied by the Ansible playbook ([ansible.md](ansible.md)); the steps below are how it was first done by hand.

| Layer | What it does | Config |
|---|---|---|
| SSH key-only login | Passwords and root logins are refused; only my user, with my Mac's key, can log in | [`config/ssh/00-hardening.conf`](../config/ssh/00-hardening.conf) |
| ufw firewall | Inbound traffic is denied unless it is one of the listed services, from the home LAN | [`ansible/roles/firewall`](../ansible/roles/firewall/tasks/main.yml) (first done by hand with [`rules.sh`](../config/ufw/rules.sh)) |
| fail2ban | Bans an address for an hour after repeated failed SSH logins | [`config/fail2ban/jail.local`](../config/fail2ban/jail.local) |
| Samba | Shares need my Samba login; no guest access (CasaOS had left them open, [found by the playbook](troubleshooting.md#the-samba-shares-were-guest-shares-not-password-only)) | [`config/samba/smb.conf`](../config/samba/smb.conf) |
| Tailscale | Remote access over WireGuard with no open router ports; ufw trusts only the `tailscale0` interface beyond the LAN | [remote-access.md](remote-access.md) |

Why these choices: [decision 003](decisions/003-ssh-keys-and-lan-firewall.md).

> **Note:** ports published by Docker (PhotoPrism's 2342) are opened by Docker's own iptables rules and are not filtered by ufw. The ufw rule for 2342 documents intent only; see [docker-compose.md](docker-compose.md#ports-and-the-firewall). Uptime Kuma uses host networking instead, so its port 3001 *is* filtered by ufw ([monitoring.md](monitoring.md)).

## How it was rolled out without a lockout

1. Kept one SSH session open the whole time, and tested every change from a second terminal before closing anything. The laptop's own keyboard and screen were the last resort.
2. **Key first, then turn passwords off.** Used the Mac's existing ed25519 key (`ssh-keygen -t ed25519` if there isn't one), copied it with `ssh-copy-id <user>@192.168.68.50`, and confirmed a key login worked before touching `sshd`.
3. Put the SSH settings in `/etc/ssh/sshd_config.d/00-hardening.conf`. sshd keeps the first value it reads for each setting, so the `00-` file beats `50-cloud-init.conf`, which can set `PasswordAuthentication yes`.
4. Validated with `sudo sshd -t` before `sudo systemctl restart ssh`.
5. **Allowed SSH in ufw before enabling it**, then the other services, then `ufw enable`.
6. Installed fail2ban with a `jail.local` override (the packaged `jail.conf` gets replaced on upgrades).

## Verify

From the Mac:

```bash
ssh <user>@192.168.68.50                                  # works with the key
ssh -o PubkeyAuthentication=no <user>@192.168.68.50       # must fail: "Permission denied (publickey)"
nmap -Pn -p 22,80,139,445,2342,8080 192.168.68.50  # listed services open, others filtered
```

On the server:

```bash
sudo sshd -T | grep -Ei 'passwordauth|kbdinteractive|permitroot|allowusers'
sudo ufw status verbose
sudo fail2ban-client status sshd
```

## Known limitation: Docker skips ufw

Ports published by Docker (`ports: "2342:2342"`) are opened by Docker's own iptables rules, which run before ufw's. So ufw does not actually filter PhotoPrism. It is still LAN-only because nothing is port-forwarded on the router. The fix comes with the reverse proxy on the roadmap: publish container ports on `127.0.0.1` only and put Caddy in front, so the only way in is through ports ufw controls.

## Rollout results (2026-12-08)

- `sshd -T` showed `passwordauthentication no`, `permitrootlogin no`, `allowusers <user>`.
- Key login from the Mac worked; `ssh -o PubkeyAuthentication=no` was refused with `Permission denied (publickey)`.
- With ufw enabled: SSH, CasaOS, PhotoPrism and the Samba share all still worked from the Mac.
- One login attempt as a non-existent user showed up in `fail2ban-client status sshd` as `Total failed: 1`.
