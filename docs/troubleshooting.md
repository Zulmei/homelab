# Troubleshooting log

Real problems I ran into while building this server, what caused them, and how I fixed them.

## Bootable USB would not flash on Windows

- **Symptom:** balenaEtcher failed to write the Ubuntu Server ISO.
- **Fix:** moved the ISO and Etcher into Documents and ran Etcher as administrator.
- **Then:** the laptop would not boot the USB until I disabled Secure Boot and switched to UEFI boot mode in the BIOS.

## Wi-Fi interface missing after install

- **Symptom:** `wlo1` did not appear in `ip addr` after installing Ubuntu, so the server could only use Ethernet.
- **Cause:** likely the laptop's hardware wireless toggle.
- **Outcome:** the interface came up after a reboot and has been stable since.

## Samba rejected the correct Linux password

- **Symptom:** connecting to the SMB share from macOS failed with my Ubuntu password.
- **Cause:** Samba keeps its own password database, separate from `/etc/shadow`.
- **Fix:** `sudo smbpasswd -a <user>` to add the user to Samba's database.

## Conflicting default routes in netplan

- **Symptom:** `netplan apply` warned about conflicting default routes, and networking was unreliable.
- **Cause:** both the Ethernet and Wi-Fi sections of the netplan file had their own `routes:` block with a default gateway.
- **Fix:** keep the default route on only one interface. Later replaced static addressing entirely with a DHCP reservation ([decision 002](decisions/002-dhcp-reservation.md)).

## Commands ran on the wrong machine

- **Symptom:** after pasting several lines into a terminal, `sudo nano` opened on my Mac instead of the server.
- **Cause:** the first line was `ssh`, and the rest of the pasted lines ran locally before the SSH session started.
- **Lesson:** connect first, confirm the prompt shows the server's hostname, then run commands.

## Server moved to a new network

- **Symptom:** after the home network moved to a TP-Link Deco mesh, the server's old static IPs on `10.0.0.x` no longer worked.
- **Fix:** switched netplan to DHCP, found the server's new address with `nmap -sn`, and created a DHCP reservation on the Deco so the address stays fixed.

## `arp -a` did not show the server

- **Cause:** `arp -a` only lists hosts the machine has recently talked to.
- **Fix:** use `nmap -sn <subnet>` to actively scan for live hosts.

## Old IP address still on Wi-Fi after the network move

- **Symptom:** the login banner showed two addresses on `wlo1`: the reserved `192.168.68.50` and the old `10.0.0.40`.
- **Cause:** neither netplan file mentioned `10.0.0.40` any more. The address was left over in memory from the old static config.
- **Fix:** checked the config was valid with `sudo netplan generate`, then rebooted (together with pending updates). Afterwards `ip -4 addr show wlo1` showed only `192.168.68.50`.

## Samba stalls over Tailscale on a phone hotspot

- **Symptom:** over Tailscale on a phone hotspot, SSH, CasaOS and PhotoPrism worked, but Finder said "There was a problem connecting to the server" for `smb://<tailscale-ip>`.
- **Narrowing it down:**
  - `testparm -s` showed no `interfaces` or `hosts allow` limits, and `ss -tlnp` showed smbd listening on `0.0.0.0:445`, so Samba wasn't restricted to the LAN.
  - From the Mac, `nc -vz <tailscale-ip> 445` succeeded, so the tunnel and ufw allowed the port.
  - `smbutil view //<user>@<tailscale-ip>` accepted the password, then hung while listing shares. Small packets got through; SMB's larger replies didn't.
  - `tailscale status` showed the Mac as `active; direct`, so no relay was involved.
  - The same Finder connection over Tailscale on home Wi-Fi worked.
- **Cause (best explanation):** the cellular path drops or fragments the larger packets SMB sends, while SSH and web traffic cope. It's the hotspot network, not the server or Tailscale config.
- **Workaround:** use Samba over Tailscale from normal Wi-Fi; use PhotoPrism or SSH/`scp` on cellular.

## `docker compose up` replaced the renamed CasaOS container

- **Symptom:** during the move to Compose, I renamed CasaOS's PhotoPrism container to `photoprism-casaos` to keep it as a rollback. `docker compose up -d` printed `Container photoprism-casaos Recreated` and the old container was gone.
- **Cause:** CasaOS creates apps with Docker Compose itself, so the container carried the labels `com.docker.compose.project=photoprism` and `service=photoprism`. Compose finds its containers by those labels, not by name, and treated the old one as an outdated copy of my service.
- **Impact:** none, because the data lives in bind-mounted folders and a backup archive existed. The rollback path is the archive, not the old container.
- **Lesson:** to keep an old container around, give the new project a different name, or remove the old container and rely on the backup.

## `wipefs` said the USB stick was busy

- **Symptom:** preparing the backup stick, `sudo wipefs -a /dev/sdb` failed with `Device or resource busy`.
- **Cause:** CasaOS installs `devmon`, which automatically mounts any USB drive under `/media/devmon/`. `lsblk -o NAME,MOUNTPOINTS /dev/sdb` showed it.
- **Fix:** `sudo umount /dev/sdb`, then wipe. The stick now has an `/etc/fstab` entry at `/mnt/backup`.

## First upload to Backblaze was very slow

- **Symptom:** the first restic upload to B2 ran for 15+ minutes and nothing appeared in the bucket; PhotoPrism was stopped the whole time.
- **Narrowing it down:**
  - Sampling `/sys/class/net/wlo1/statistics/tx_bytes` over 10 seconds: **137 KB/s** (~1 Mbit/s) upload.
  - A speed test on my Mac, placed next to the server: **48 Mbit/s** upload. So not the internet plan.
  - `iw dev wlo1 link`: 2.4 GHz, **signal -85 dBm**, tx bitrate 11 Mbit/s. The laptop's Wi-Fi reception is the bottleneck.
- **Fix:** changed the backup design so the apps are only stopped for the fast USB snapshot, and the B2 upload runs afterwards as a `restic copy` ([decision 007](decisions/007-restic-backups.md)). Ethernet to the mesh would fix the root cause.
- **Why nothing showed in the bucket:** restic's 16 MB packs are uploaded as multipart uploads, which only appear as files when finished. They show under "Unfinished Large Files" until then.

## B2 upload failed with `client.PutObject: incident id ...`

- **Symptom:** halfway through the first B2 copy, restic stopped with `Fatal: client.PutObject: incident id ...`, and the Uptime Kuma push monitor alerted `FAILED: copy b2`.
- **Cause (best explanation):** restic uploads 5 packs in parallel by default. Sharing ~1 Mbit/s, each 16 MB upload took around 10 minutes, and B2 eventually failed one of those long uploads on its side.
- **Fix:** `-o s3.connections=2` for the B2 repo, so each upload finishes in a couple of minutes, then re-ran the job. Packs already uploaded were reused.

## Homebrew would not install Ansible on an Intel Mac

- **Symptom:** `brew install ansible` warned that Intel Macs are no longer supported, that no prebuilt packages ("bottles") exist for this configuration, and then failed on an unwritable `/usr/local/share/man/man8`.
- **Cause:** Homebrew dropped Intel macOS to Tier 3 in 2026, so it would compile Python and every dependency from source on a 2020 i3.
- **Fix:** skipped Homebrew. Installed [uv](https://docs.astral.sh/uv/), which downloads a prebuilt Python, then `uv tool install ansible-core`. Nothing compiles and nothing touches `/usr/local`; `ansible-galaxy` adds the collections the playbook needs.

## The Samba shares were guest shares, not password-only

- **Found by:** the first Ansible dry run (`--check --diff`), which showed what the playbook would change in `/etc/samba/smb.conf`.
- **What was live:** CasaOS's `smb.conf` ended with `include = /etc/samba/smb.casa.conf`, where the CasaOS UI had defined both shares with `guest ok = yes`, `force user = root` and mode 0777. Anyone on the home Wi-Fi could read, change or delete the photos without a password. `testparm -s` shows the effective config, includes and all; reading `smb.conf` alone didn't.
- **Fix:** the playbook now writes the whole `smb.conf` (password-only shares, `valid users = zulmei`, no include), hands the share folders and their files to my user, and sets the Samba password from the vault. The CasaOS version is saved as `/etc/samba/smb.conf.casaos-backup`.
- **Lesson:** documenting a config is not the same as checking it. A dry-run diff against the live server catches exactly this kind of drift.
