# Hardware

## Server: HP Pavilion g7 (2012)

| Component | Spec | Notes |
|---|---|---|
| CPU | AMD A8-4500M, 4 cores | |
| RAM | 8 GB DDR3L-1600 SO-DIMM (2 x 4 GB, Timetec 76TT16NUSL2R8-4G) | Upgraded from 1 x 4 GB on 2026-12-10. Both slots filled, board maximum. About 7.2 GiB visible to Linux. |
| Storage | 640 GB 2.5" HDD, 5400 RPM, SATA II | About 585 GB usable. Slow for photo indexing. |
| Network | Built-in Wi-Fi (`wlo1`), Gigabit Ethernet (`eno1`) | Currently on Wi-Fi |
| OS | Ubuntu Server 24.04 LTS | Installed from USB in UEFI mode with Secure Boot disabled |

Running a laptop as a server has two built-in advantages: the battery acts as a small UPS, and power draw is low. To keep it running with the lid closed, `HandleLidSwitch=ignore` is set in `/etc/systemd/logind.conf`.

## Upgrade plan

Upgrades are ordered by how much they help per dollar.

### 1. RAM: 4 GB to 8 GB (done 2026-12-10, about $19)

- **Why:** RAM limits which services can run at once. With 4 GB, a multi-container app like Immich takes over half the memory by itself.
- **Before:** one 4 GB Hynix DDR3-1600 stick (HMT351S6C, HP spare part 641369-001) in one slot, second slot empty, so memory ran single-channel.
- **After:** Timetec 8 GB kit (2 x 4 GB) DDR3L-1600 SO-DIMM, 204-pin, 1.35 V, CL11, part 76TT16NUSL2R8-4G. DDR3L also runs at 1.5 V, so it is safe in boards built for plain DDR3.
- **Why a matched pair:** two identical sticks run in dual-channel mode, which roughly doubles memory bandwidth compared with one 8 GB stick.
- **The old stick** is kept as a spare ([photo](images/ram-upgrade/original-stick-hynix-4gb.jpg)).

| Before: 1 x 4 GB, one empty slot | After: 2 x 4 GB Timetec kit |
|---|---|
| ![Original 4 GB Hynix stick in the top slot with the second slot empty](images/ram-upgrade/before-1x4gb.jpg) | ![Two Timetec 4 GB DDR3L sticks filling both slots](images/ram-upgrade/after-2x4gb.jpg) |

#### Result

```console
$ free -h
               total        used        free      shared  buff/cache   available
Mem:           7.2Gi       863Mi       5.9Gi       4.8Mi       690Mi       6.4Gi
Swap:          3.3Gi          0B       3.3Gi
```

Linux reports 7.2 GiB rather than 8. 8 GB is 7.45 GiB, and the A8-4500M's integrated Radeon graphics has no memory of its own, so the firmware sets part of system RAM aside as video memory before the OS boots. The rest goes to firmware and kernel reservations. Nothing is wrong with either stick.

After boot, with the usual services up, 863 MiB is in use and 6.4 GiB is available, about double the headroom of the single 4 GB stick.

Dual channel confirmed with `dmidecode`, one stick on each memory channel:

```console
$ sudo dmidecode -t memory | grep -E "Size|Speed|Locator"
	Size: 4 GB
	Locator: Bottom-Slot 1(top)
	Bank Locator: CHANNEL A
	Speed: 1600 MT/s
	Configured Memory Speed: 800 MT/s
	Size: 4 GB
	Locator: Bottom-Slot 2(under)
	Bank Locator: CHANNEL B
	Speed: 1600 MT/s
	Configured Memory Speed: 800 MT/s
```

The "800 MT/s" configured speed is most likely the firmware reporting the memory clock (800 MHz) in the field meant for the data rate. DDR3 moves data twice per clock, so an 800 MHz clock is DDR3-1600. This is a known quirk of older laptop BIOSes in SMBIOS tables.

What this unlocks: room to trial Immich ([ADR 001](decisions/001-photoprism-over-immich.md) chose PhotoPrism because of the 4 GB limit), and to add Prometheus and Grafana for metrics.

### 2. SSD: 640 GB HDD to 1 TB SATA SSD (waiting on prices)

- **Why:** the 5400 RPM drive makes photo indexing and container start-up slow.
- **Constraint:** the laptop has a SATA II port (about 300 MB/s) and no M.2 slot, so a 2.5" SATA SSD is the only option. It will be capped by SATA II but still about 3x faster than the HDD, with far better random I/O.
- **Preferred:** a drive with a DRAM cache (for example Crucial MX500) for sustained writes during indexing.
- **Migration:** clone the HDD to the SSD over a USB-to-SATA adapter with Clonezilla, then swap drives.
