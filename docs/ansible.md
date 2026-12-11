# Ansible: rebuild the server from this repo

The whole server configuration is code. One playbook, [`ansible/site.yml`](../ansible/site.yml), takes a fresh Ubuntu Server 24.04 install to the running homelab: hardened SSH, firewall, fail2ban, Tailscale, Docker, the Compose apps, Samba and the nightly backup job. It runs from my Mac over SSH; nothing extra is installed on the server.

Why Ansible, and why the secrets stay off GitHub: [decision 009](decisions/009-ansible-rebuild.md).

## What it manages

| Role | What it does | Source of truth |
|---|---|---|
| `base` | Hostname, base packages, keep running with the laptop lid closed | role |
| `ssh` | Installs my Mac's key **first**, then key-only sshd, validated with `sshd -t` before it is written | [`config/ssh/00-hardening.conf`](../config/ssh/00-hardening.conf) |
| `firewall` | ufw: deny inbound, LAN-only service ports, trust `tailscale0`; allow rules before `ufw enable` | role vars |
| `fail2ban` | SSH jail | [`config/fail2ban/jail.local`](../config/fail2ban/jail.local) |
| `tailscale` | Tailscale's apt repo and package; joins the tailnet with an optional one-time auth key | role |
| `docker` | Docker Engine + Compose plugin from Docker's apt repo | role |
| `samba` | Password-only shares, share folder ownership, Samba password | [`config/samba/smb.conf`](../config/samba/smb.conf) |
| `apps` | Clones this repo to `~/homelab`, renders each app's `.env`, starts PhotoPrism, Uptime Kuma and Caddy | [`compose/`](../compose/) |
| `backups` | restic, its secrets, the USB stick's fstab entry, the backup script and nightly timer | [`scripts/restic-backup.sh`](../scripts/restic-backup.sh), [`config/systemd/`](../config/systemd/) |

The roles copy the files that were already in this repo instead of duplicating them, so the docs, the configs and the automation can't drift apart.

**Not managed, on purpose:** photos and app databases (restored from restic, see below), CasaOS (dashboard only, on its way out), and netplan (the Ubuntu installer writes it, and it holds the Wi-Fi password).

## Layout

```
ansible/
  ansible.cfg                  inventory, roles path, vault password helper
  inventory.yml                one host: homeserver (my ~/.ssh/config alias, Tailscale IP)
  site.yml                     the playbook: one play, nine roles, tagged by role
  group_vars/homelab/vars.yml  every setting, non-secret
  group_vars/homelab/vault.yml secrets, encrypted with Ansible Vault (git-ignored)
  vault.example.yml            the list of secrets vault.yml must define
  vault-pass.sh                reads the vault password from the macOS Keychain
  requirements.yml             collections: community.general, community.docker, ansible.posix
  roles/<role>/tasks/main.yml
```

## Secrets

Every secret (sudo password, Samba password, PhotoPrism admin password, Cloudflare token, restic password, Backblaze key, Uptime Kuma push URL) is a `vault_*` variable in `group_vars/homelab/vault.yml`, encrypted with AES-256 by Ansible Vault. The vault password is in the macOS Keychain, so runs don't prompt, and `ansible.cfg` fetches it through `vault-pass.sh`:

```bash
security add-generic-password -a "$USER" -s homelab-ansible-vault -w   # store once
ansible-vault edit group_vars/homelab/vault.yml                          # change a secret
```

Tasks that handle secrets use `no_log: true`, and the `.env` templates use `diff: false`, so a `--diff` run never prints a password.

## Running it

From `ansible/` on the Mac:

```bash
ansible-galaxy collection install -r requirements.yml   # once
ansible homelab -m ping -b                              # can we reach it, and sudo?
ansible-playbook site.yml --check --diff                # dry run: what would change
ansible-playbook site.yml --diff                        # apply
ansible-playbook site.yml --tags samba                  # one area only
```

Ansible was installed with [uv](https://docs.astral.sh/uv/) (`uv tool install ansible-core`), because Homebrew no longer builds packages for Intel Macs ([troubleshooting](troubleshooting.md#homebrew-would-not-install-ansible-on-an-intel-mac)).

## How it was brought in on a live server

The server existed long before the playbook, so the first goal was a playbook that describes it **exactly**, proven before it was allowed to change anything:

1. **Inventory first.** Read the live settings (`testparm -s`, the `.env` files with passwords redacted, `/etc/fstab`, `ufw status numbered`, where Docker came from) and wrote the vars to match.
2. **Dry run** with `--check --diff`. Firewall, packages, Docker, Tailscale, the apps and the backup job already matched. The diff showed what was left: comment-only differences, one bug in my playbook, and two real findings:
   - **The Samba shares were open to anyone on the Wi-Fi.** CasaOS had defined them as guest shares writing as root (`guest ok = yes`, `force user = root`, mode 0777), through an `include` that overrode the password-only config I thought was live. The playbook now owns `smb.conf`, the shares require my Samba login, and the files in them belong to my user instead of root.
   - **The server didn't trust my Mac's standard SSH key**, only an older one. The playbook adds the standard key before touching sshd, without removing the old one.
3. **Real run**, then **a second run that reported `changed=0`**: the playbook and the server agree, and running it again is safe.

## Rebuild runbook (server lost or new disk)

1. Install Ubuntu Server 24.04 with OpenSSH, user `zulmei`, hostname `homeserver`. Copy my key: `ssh-copy-id zulmei@<lan-ip>`.
2. Give it the same LAN address (the Deco keeps the DHCP reservation for the Wi-Fi card's MAC address).
3. Plug in the backup stick.
4. Run the playbook over the LAN, since Tailscale isn't there yet:
   ```bash
   ansible-playbook site.yml -e ansible_host=192.168.68.50
   ```
   Then `sudo tailscale up` on the server (or put a one-time auth key in the vault first), and disable key expiry for the new machine in the Tailscale admin console.
5. Restore the data from restic (stick, or B2 if the stick is gone too). Stop the apps first:
   ```bash
   sudo docker stop photoprism uptime-kuma
   sudo restic -r /mnt/backup/restic --password-file /etc/restic/password \
     restore latest --target / --include /DATA
   sudo docker start photoprism uptime-kuma
   ```
6. Run the playbook once more: it should report `changed=0`.

The playbook runs before the restore because it installs restic, writes the restic password and B2 keys from the vault, and mounts the stick. Everything needed to get the data back comes from this repo plus the vault.
