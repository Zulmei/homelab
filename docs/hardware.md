# Hardware

## Server: HP Pavilion g7 (2012)

| Component | Spec | Notes |
|---|---|---|
| CPU | AMD A8-4500M, 4 cores | |
| RAM | 4 GB DDR3 SO-DIMM (1 x 4 GB) | Main bottleneck. Board supports up to 8 GB. |
| Storage | 640 GB 2.5" HDD, 5400 RPM, SATA II | About 585 GB usable. Slow for photo indexing. |
| Network | Built-in Wi-Fi (`wlo1`), Gigabit Ethernet (`eno1`) | Currently on Wi-Fi |
| OS | Ubuntu Server 24.04 LTS | Installed from USB in UEFI mode with Secure Boot disabled |

Running a laptop as a server has two built-in advantages: the battery acts as a small UPS, and power draw is low. To keep it running with the lid closed, `HandleLidSwitch=ignore` is set in `/etc/systemd/logind.conf`.

## Upgrade plan

Upgrades are ordered by how much they help per dollar.

### 1. RAM: 4 GB to 8 GB (about $19)

- **Why:** RAM limits which services can run at once. With 4 GB, a multi-container app like Immich takes over half the memory by itself.
- **Part:** 8 GB kit (2 x 4 GB) DDR3L/DDR3 1600 MHz SO-DIMM, 204-pin, 1.35 V / 1.5 V, non-ECC.
- **Why a matched pair:** two identical sticks run in dual-channel mode, which roughly doubles memory bandwidth compared with one 8 GB stick.
- **Verify after install:**
  ```bash
  free -h                    # about 7.7 GB total
  sudo dmidecode -t memory   # two 4096 MB entries
  ```

### 2. SSD: 640 GB HDD to 1 TB SATA SSD (waiting on prices)

- **Why:** the 5400 RPM drive makes photo indexing and container start-up slow.
- **Constraint:** the laptop has a SATA II port (about 300 MB/s) and no M.2 slot, so a 2.5" SATA SSD is the only option. It will be capped by SATA II but still about 3x faster than the HDD, with far better random I/O.
- **Preferred:** a drive with a DRAM cache (for example Crucial MX500) for sustained writes during indexing.
- **Migration:** clone the HDD to the SSD over a USB-to-SATA adapter with Clonezilla, then swap drives.
