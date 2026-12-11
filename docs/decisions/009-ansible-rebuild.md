# 009: Ansible playbook as the source of truth for the server, secrets kept off GitHub

**Status:** accepted

## Context

The server's configuration was spread across hand-run commands written up in these docs. Rebuilding after a dead disk, or moving to the planned SSD, meant replaying them in the right order from memory, and nothing proved that the docs still matched the server. In fact they didn't: the Samba shares were guest shares, not the password-only shares the repo described.

## Decision

- **Ansible**, run from my Mac over SSH, one playbook with one role per area (base, ssh, firewall, fail2ban, tailscale, docker, samba, apps, backups).
- **Reuse the repo's files.** Roles copy or template the configs already in `config/`, `scripts/` and `compose/`, so there is a single copy of each.
- **Prove it against the live server before trusting it:** inventory, `--check --diff` until the only differences were intended, a real run, then a second run with `changed=0`.
- **Data is restored, not provisioned.** The playbook installs and configures restic; photos and app databases come back from the backups.
- **Secrets in Ansible Vault, git-ignored.** The encrypted `vault.yml` stays on my Mac; the vault password is in the macOS Keychain and written down offline.

## Alternatives considered

- **Shell script:** simple, but not idempotent without a lot of checking code, and no dry run that shows a diff.
- **NixOS:** fully declarative, but replacing the OS is a bigger project than describing the one I have, and Ubuntu is what most IT jobs use.
- **cloud-init:** fine for first boot, but doesn't keep a running server in line afterwards.
- **Committing the encrypted vault to the public repo:** a common pattern, and AES-256 with a long random password is strong. But the restic password together with the B2 keys opens every photo backup, and a public file can be attacked offline forever. Keeping it off GitHub costs nothing, because I run the playbook from the same Mac that holds the vault.
- **Pull mode (`ansible-pull` on the server):** suits fleets; for one server, push from the Mac is simpler and keeps no secrets on a schedule.

## Consequences

- A rebuild is: install Ubuntu, run one command, restore from restic. The steps are in [ansible.md](../ansible.md#rebuild-runbook-server-lost-or-new-disk).
- Changes now go through the playbook, then git: edit the repo, `--check --diff`, apply. Hand edits on the server show up as drift in the next dry run.
- The vault is a single point of failure for the automation: losing both the Mac and the vault password means re-collecting each secret from its service (Cloudflare, Backblaze) and re-creating the rest. The restic password must exist outside the vault too, or the backups are unreadable.
- Samba now needs my login from the Mac and the PC; guest access is gone.
