# OnePlus 8 (`instantnoodle`) — LineageOS 24.0 Kali NetHunter & Multi-KernelSU

[中文](README.md) | [English](README_en.md) | [Architecture & Technical Notes (ZH)](docs/ARCHITECTURE.md)

Full **Kali NetHunter** kernel and unified userspace module adaptation for **OnePlus 8 (`instantnoodle` / Qualcomm SM8250 `kona`, also compatible with SM8250 siblings `instantnoodlep` / `kebab`)** running official **LineageOS 24.0 (Android 17, Linux 4.19.325 Non-GKI)**, with multi-flavor **KernelSU** ecosystem support (Official KernelSU v3.3.2+, BakaSU, SukiSU Nova v3.0.0+, KernelSU-Next v3.4.2+, KowSU / RKSU / WKSU / MKSU / Midori, APatch, and Magisk).

---

## Features

### Kernel Stack

- **Internal QCA6390 Wi-Fi Monitor Mode & Raw Frame Injection**: Ports `CONFIG_FEATURE_FRAME_INJECTION_SUPPORT` and the `VDEV START` channel-tuning fix into `qcacld-3.0`, preserving LineageOS 24.0's `QCA_WLAN_VENDOR_ATTR_CONFIG_CONCURRENT_STA_PRIMARY = 79`.
- **External USB Wi-Fi Adapters (Monitor + Radiotap Injection)**:
  - Modern `mac80211` `rtw88` (RTL8812AU / 8814AU / 8821AU / 8821CU / 8822BU / 8822CU / 8723DU)
  - Atheros `ath9k_htc`, `carl9170`, `ath6kl_usb`
  - MediaTek `mt7601u`, `mt76x0u`, `mt76x2u`
  - Ralink `rt2800usb`, `rt73usb`, `rt2500usb`
  - Realtek `rtl8187`, `rtl8xxxu`, and ZyDAS `zd1211rw`
  - Legacy `rtl88xxau` sources remain in-tree but disabled by default to prevent USB VID/PID conflicts with `rtw88`.
- **USB ConfigFS Gadget (BadUSB / HID / CD-ROM)**: Enables ConfigFS `F_HID` (4 HID minors), `RNDIS`, `ECM`/`NCM`/`EEM`, `MASS_STORAGE` (`cdrom=1`), and `ACM`/`SERIAL` for `a600000.dwc3`, plus common USB Ethernet and serial adapters (CH341 / CP210X / FTDI / PL2303).
- **Bluetooth Arsenal**: `btusb` (with TP-Link UB500 support), `rfcomm`, `bnep`, `hidp`, and `vhci`.
- **CARsenal, SDR, Containers & Filesystems**:
  - SocketCAN: `gs_usb`, `peak_usb`, `kvaser_usb`, `slcan`, `vcan`, and `hlcan`
  - SDR: RTL-SDR (`rtl28xxu`), HackRF, Airspy, MSI2500
  - Containers & FS: `CONFIG_DOCKER`, `OVERLAY_FS`, `SYSVIPC`, `NFSv2/v3/v4`, `CIFS`, `SQUASHFS`, `USERFAULTFD`, and `STATX_MNT_ID` backport
- **Read-Only EROFS `/vendor` Firmware Loader Fix**: Extends `fw_path[]` in `drivers/base/firmware_loader/main.c` with `/data/local/nhsystem/firmware`, `/vendor/firmware`, and `/system/etc/firmware`.

### Unified Userspace Module (`module/`)

Compatible with **KernelSU v3 (`meta-overlayfs` / `mountify`), BakaSU, SukiSU Nova, KernelSU-Next, APatch, and Magisk**:

- **Metamodule-Safe Install**: Stages `busybox_nh-1.38.0`, `hid-keyboard`, `screenres`, and relative `bootkali*` symlinks during `customize.sh` (0 symlinks embedded inside the ZIP to avoid Android toybox `unzip` corruption and Metamodule snapshot misses).
- **Global Mount Namespace Wrapper**: `bootkali-wrapper` enters PID 1's mount namespace via `nsenter -t 1 -m` so NetHunter App and NetHunter Terminal share the same chroot mounts under KernelSU's isolated mount namespaces.
- **Bundled Firmware & SELinux Policy**: Ships 183 external Wi-Fi/BT/SDR firmware binaries (with `rt3070.bin` 10-byte stub auto-repaired) and `sepolicy.rule`.
- **Android 17 Runtime Permissions & CLI Helpers**: Grants storage, Bluetooth scan/connect, and notification permissions automatically, and includes `nh-wlan-mon`, `nh-usb-gadget`, `nh-bt-arsenal`, `nh-ksu-check`, plus manager Action self-check.

---

## Supported KernelSU Flavors

| Flavor (`--flavor`) | KernelSU Driver | Linux 4.19 Hook Mechanism | Built-in V2 Manager Whitelist |
| :--- | :--- | :--- | :--- |
| **`bakasu-universal`** *(Recommended)* | `Baka-SU/BakaSU` (UAPI v7 + KSUN IOCTL Shim) | Android 17 Manual Hook | Official KernelSU, BakaSU, SukiSU Nova / Ultra, KernelSU-Next, KowSU, RKSU, WKSU, MKSU, Midori + Dynamic Manager |
| **`sukisu-nova`** | `SukiSU-Nova/SukiSU-Nova` (`builtin-new`) | ARM64 Branch-Link inline hook | SukiSU Nova / Ultra, KowSU, Midori + Official KSU / BakaSU / KernelSU-Next |
| **`ksun`** | `KernelSU-Next/KernelSU-Next` (`legacy` v3.4.2) | ARM64 `sys_call_table` hook | KernelSU-Next + Official KSU / BakaSU / SukiSU Nova |
| **`none`** | `CONFIG_KSU` disabled | — | Magisk / APatch |

> **Linux 4.19 Platform Notes**
> - **SukiSU Nova KPM (`CONFIG_KPM`)**: Upstream requires Linux 5.10+; automatically disabled on Linux 4.19.325.
> - **SUSFS**: Upstream Non-GKI 4.19 remains on legacy `v1.5.5` (v2.x targets GKI 5.10+); this repository focuses on clean upstream hooks without unverified backports.

---

## Repository & Branch Structure

| Branch | Contents |
| :--- | :--- |
| **`main`** | Build & packaging scripts (`build_kernel.sh`, `package_anykernel.sh`, `package_module.sh`), GitHub Actions workflow, unified NetHunter module (`module/`), full patch series (`patches/`), Kconfig fragments (`configs/`), and documentation (`docs/`) |
| **`kernel-lineage-24.0-nethunter`** | Full patched `LineageOS/android_kernel_oneplus_sm8250` (`lineage-24.0`) kernel tree |
| **`ksu-bakasu-universal`** | Modified `BakaSU` branch with multi-manager authentication, KSUN IOCTL shim, and Linux 4.19 `post-execve` fix |
| **`ksu-sukisu-nova`** | Modified `SukiSU-Nova` (`builtin-new`) branch with extended multi-manager authentication |
| **`ksu-ksun-legacy`** | Modified `KernelSU-Next` (`legacy`) branch with 4.19 CIP `copy_to_kernel_nofault` guard and extended multi-manager authentication |

---

## Building from Source

### Option 1: GitHub Actions

Open **Actions** → **`Build OnePlus 8 LineageOS 24.0 Kali NetHunter + Multi-KernelSU`** → **Run workflow**:

- `flavor`: `bakasu-universal`, `sukisu-nova`, `ksun`, `none`, or `all` (builds all 3 KernelSU flavors).
- `thinlto`: optional Clang ThinLTO toggle.

### Option 2: Local Build (Ubuntu 24.04 + Clang / LLD)

```bash
# 1. Install dependencies
sudo apt-get update && sudo apt-get install -y \
  clang lld llvm bison flex bc cpio device-tree-compiler libelf-dev libssl-dev \
  gcc-aarch64-linux-gnu gcc-arm-linux-gnueabi ccache zip unzip lz4 zstd xz-utils

# 2. Clone pinned pre-patched branches (or apply patches/ onto upstream trees)
REPO_URL="https://github.com/Hotsteel2901/op8_nethunter_a17_los24_ksu_TEST.git"
git clone --depth=1 --branch kernel-lineage-24.0-nethunter "$REPO_URL" sources/kernel-los24
git clone --depth=1 https://github.com/osm0sis/AnyKernel3.git sources/AnyKernel3
git clone --depth=1 --branch ksu-bakasu-universal "$REPO_URL" ksu/BakaSU
git clone --depth=1 --branch ksu-sukisu-nova "$REPO_URL" ksu/SukiSU-Nova-builtin-new
git clone --depth=1 --branch ksu-ksun-legacy "$REPO_URL" ksu/KernelSU-Next-legacy

# 3. Build & package kernel (automatically runs 15 vmlinux symbol checks)
./build_kernel.sh --flavor bakasu-universal && ./package_anykernel.sh bakasu-universal

# 4. Package unified NetHunter KSU module ZIP
./package_module.sh
```

---

## Installation & Usage

1. **Back up stock `boot.img`** for your active A/B slot before flashing.
2. **Flash AnyKernel3 ZIP** (`NetHunter-OnePlus8-LOS24-<flavor>-*-AK3.zip`) in recovery or a kernel flasher. Stock LineageOS 24.0 DTB is preserved automatically.
3. **Install Manager & Metamodule**: Install any supported KernelSU manager, flash **`meta-overlayfs`** (or `mountify`), and reboot.
4. **Flash Unified NetHunter Module**: Flash `Kali-NetHunter-OnePlus8-LOS24-KSU-Unified-*.zip` in your manager and reboot.
5. **Grant Root & Disable Umount**: Grant root to **NetHunter** and **NetHunter Terminal**, disable **Umount Modules** for both apps, then import `kalifs-arm64-full.tar.xz` via **Kali Chroot Manager**.

### Built-in CLI Tools

```bash
su -c nh-ksu-check                # Full kernel / hardware / module diagnostics (or tap Action in manager)
su -c "nh-wlan-mon start 6"       # Enable internal QCA6390 monitor mode on channel 6
su -c "nh-wlan-mon stop"          # Restore managed Wi-Fi mode
su -c "nh-usb-gadget hid+adb"     # Enable DWC3 ConfigFS HID + ADB gadget
su -c "nh-usb-gadget reset"       # Restore default USB gadget
su -c "nh-bt-arsenal status"      # Inspect Bluetooth Arsenal adapter status
su -c "bootkali uname -a"         # Run Kali chroot command in PID 1 mount namespace
```

---

## Disclaimer & License

- **Disclaimer**: Provided for educational use, security research, and authorized penetration testing only. Flashing custom kernels carries inherent risk; back up your device first and use responsibly.
- **License**: Adaptation scripts, unified NetHunter module, Kconfig fragments, and documentation are licensed under **GNU General Public License v3.0 or later (`GPL-3.0-or-later`)** — see [`LICENSE`](LICENSE). Upstream source branches retain their original licenses (Linux 4.19 kernel: `GPL-2.0-only`; KernelSU variants and third-party firmware/binaries per their respective upstream licenses).
