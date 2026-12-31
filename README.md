# OnePlus 8 (`instantnoodle`) — LineageOS 24.0 Kali NetHunter & Multi-KernelSU

[中文](README.md) | [English](README_en.md) | [技术架构与适配说明](docs/ARCHITECTURE.md)

面向 **OnePlus 8（`instantnoodle` / Qualcomm SM8250 `kona`，同平台兼容 `instantnoodlep` / `kebab`）** 在官方 **LineageOS 24.0（Android 17，Linux 4.19.325 Non-GKI）** 上运行的 **Kali NetHunter 全量内核与统一用户态模块**，同时提供多套 **KernelSU 生态变体**（Official KernelSU v3.3.2+、BakaSU、SukiSU Nova v3.0.0+、KernelSU-Next v3.4.2+、KowSU / RKSU / WKSU / MKSU / Midori、APatch 与 Magisk）构建支持。

---

## 核心特性

### 1. 内核侧能力

- **内置 QCA6390 Wi-Fi 监控模式与原始帧注入**：在 `qcacld-3.0` 中移植 `CONFIG_FEATURE_FRAME_INJECTION_SUPPORT` 与 `VDEV START` 监控信道调谐修复，保留 LineageOS 24.0 新增的 `QCA_WLAN_VENDOR_ATTR_CONFIG_CONCURRENT_STA_PRIMARY = 79`。
- **外置 USB 无线网卡（Monitor + Radiotap 帧注入）**：
  - 现代 `mac80211` `rtw88` 驱动（RTL8812AU / 8814AU / 8821AU / 8821CU / 8822BU / 8822CU / 8723DU）
  - Atheros `ath9k_htc` / `carl9170` / `ath6kl_usb`
  - MediaTek `mt7601u` / `mt76x0u` / `mt76x2u`
  - Ralink `rt2800usb` / `rt73usb` / `rt2500usb`
  - Realtek `rtl8187` / `rtl8xxxu`、ZyDAS `zd1211rw`
  - 源码树保留传统 `rtl88xxau` 驱动，默认禁用以避免与 `rtw88` 抢占相同 USB VID/PID。
- **USB Gadget / BadUSB / HID / CD-ROM**：针对 `a600000.dwc3` 开启 ConfigFS `F_HID`（4 个 HID 设备节点）、`RNDIS`、`ECM` / `NCM` / `EEM`、`MASS_STORAGE`（支持 `cdrom=1`）、`ACM` / `SERIAL`，以及常见 USB 网卡与串口驱动（CH341 / CP210X / FTDI / PL2303）。
- **Bluetooth Arsenal**：启用 `btusb`（含 TP-Link UB500 补丁）、`rfcomm`、`bnep`、`hidp` 与 `vhci`。
- **CARsenal / SDR / 容器与文件系统**：
  - SocketCAN：`gs_usb`、`peak_usb`、`kvaser_usb`、`slcan`、`vcan` 及 `hlcan`
  - SDR：RTL-SDR（`rtl28xxu`）、HackRF、Airspy、MSI2500
  - 容器与网络文件系统：`CONFIG_DOCKER`、`OVERLAY_FS`、`SYSVIPC`、`NFSv2/v3/v4`、`CIFS`、`SQUASHFS`、`USERFAULTFD` 及 `STATX_MNT_ID` 反向移植
- **只读 EROFS `/vendor` 固件路径扩展**：在 `drivers/base/firmware_loader/main.c` 的 `fw_path[]` 中静态增加 `/data/local/nhsystem/firmware`、`/vendor/firmware` 与 `/system/etc/firmware`，解决 Android 17 只读 EROFS `/vendor` 无法写入外置网卡固件的问题。

### 2. 统一用户态模块（`module/`）

兼容 **KernelSU v3（`meta-overlayfs` / `mountify`）、BakaSU、SukiSU Nova、KernelSU-Next、APatch 与 Magisk**：

- **Metamodule 安全安装**：在 `customize.sh` 安装期完成 `busybox_nh-1.38.0`、`hid-keyboard`、`screenres` 及 `bootkali*` 相对符号链接部署（ZIP 包 0 符号链接，避免 Android Toybox `unzip` 损坏软链及 Metamodule 快照遗漏）。
- **全局挂载命名空间封装**：`bootkali-wrapper` 自动通过 `nsenter -t 1 -m` 切入 PID 1 全局 Mount Namespace，解决 KernelSU 独立命名空间导致的 NetHunter App 与 Terminal 间 chroot 挂载隔离。
- **内置固件与 SELinux 放行**：内置 183 个外置 Wi-Fi / 蓝牙 / SDR 固件文件（自动修复 `rt3070.bin` 10 字节残桩）及 `sepolicy.rule` 放行规则。
- **Android 17 权限与内置 CLI 工具**：自动授予存储、蓝牙扫描/连接及通知权限，提供 `nh-wlan-mon`、`nh-usb-gadget`、`nh-bt-arsenal`、`nh-ksu-check` 与管理器一键 Action 自检。

---

## 支持的 KernelSU 风味

通过 `--flavor` 切换底层 KernelSU 驱动，或选择 `none` 构建无内置 Root 的纯净 NetHunter 内核：

| 风味 (`--flavor`) | 底层驱动 | 4.19 Hook 机制 | 兼容管理器（内置 V2 签名白名单） |
| :--- | :--- | :--- | :--- |
| **`bakasu-universal`** *(默认推荐)* | `Baka-SU/BakaSU`（UAPI v7 + KSUN IOCTL Shim） | Android 17 Manual Hook | Official KernelSU、BakaSU、SukiSU Nova / Ultra、KernelSU-Next、KowSU、RKSU、WKSU、MKSU、Midori + Dynamic Manager |
| **`sukisu-nova`** | `SukiSU-Nova/SukiSU-Nova`（`builtin-new`） | ARM64 Branch-Link 内联劫持 | SukiSU Nova / Ultra、KowSU、Midori + 扩展 Official KSU / BakaSU / KernelSU-Next |
| **`ksun`** | `KernelSU-Next/KernelSU-Next`（`legacy` v3.4.2） | ARM64 `sys_call_table` Hook | KernelSU-Next + 扩展 Official KSU / BakaSU / SukiSU Nova |
| **`none`** | 禁用 `CONFIG_KSU` | — | Magisk / APatch |

> **Linux 4.19 平台边界说明**
> - **SukiSU Nova KPM (`CONFIG_KPM`)**：上游明确要求 Linux 5.10+，在 4.19.325 上自动关闭。
> - **SUSFS**：上游 4.19 Non-GKI 分支停留在 `v1.5.5`，v2.x 仅面向 GKI 5.10+；本仓库聚焦原生 Hook 稳定性，未强行拼凑过时版本补丁。

---

## 仓库结构与分支

| 分支 | 用途 |
| :--- | :--- |
| **`main`** | 构建与打包脚本（`build_kernel.sh`、`package_anykernel.sh`、`package_module.sh`）、GitHub Actions 工作流、统一 NetHunter 模块源码与固件（`module/`）、完整补丁集（`patches/`）、Kconfig 配置片段（`configs/`）及技术文档（`docs/`） |
| **`kernel-lineage-24.0-nethunter`** | 基于 `LineageOS/android_kernel_oneplus_sm8250`（`lineage-24.0`）已打齐全部 NetHunter 与 Manual Hook 补丁的完整内核树 |
| **`ksu-bakasu-universal`** | 适配多管理器认证、KSUN IOCTL Shim 及 4.19 `post-execve` 修复的 `BakaSU` 源码分支 |
| **`ksu-sukisu-nova`** | 扩展多管理器认证的 `SukiSU-Nova` (`builtin-new`) 源码分支 |
| **`ksu-ksun-legacy`** | 修复 4.19 CIP `copy_to_kernel_nofault` 冲突并扩展多管理器认证的 `KernelSU-Next` (`legacy`) 源码分支 |

---

## 从源码编译

### 方式一：GitHub Actions（推荐）

在仓库的 **Actions** 页面选择 **`Build OnePlus 8 LineageOS 24.0 Kali NetHunter + Multi-KernelSU`**，点击 **Run workflow**：

- `flavor`：选择 `bakasu-universal` / `sukisu-nova` / `ksun` / `none` / `all`（`all` 构建全部 3 款 KernelSU 风味）。
- `thinlto`：可选开启 Clang ThinLTO。

构建完成后直接从 Workflow Artifacts 下载对应的 AnyKernel3 刷机包（`NetHunter-OnePlus8-LOS24-*.zip`）及 `.sha256` 校验文件。

### 方式二：本地编译（Ubuntu 24.04 + Clang / LLD）

```bash
# 1. 安装编译依赖
sudo apt-get update && sudo apt-get install -y \
  clang lld llvm bison flex bc cpio device-tree-compiler libelf-dev libssl-dev \
  gcc-aarch64-linux-gnu gcc-arm-linux-gnueabi ccache zip unzip lz4 zstd xz-utils

# 2. 拉取本仓库对应的已打补丁分支（也可基于上游源码自行 git am patches/ 下的补丁）
REPO_URL="https://github.com/Hotsteel2901/op8_nethunter_a17_los24_ksu_TEST.git"
git clone --depth=1 --branch kernel-lineage-24.0-nethunter "$REPO_URL" sources/kernel-los24
git clone --depth=1 https://github.com/osm0sis/AnyKernel3.git sources/AnyKernel3
git clone --depth=1 --branch ksu-bakasu-universal "$REPO_URL" ksu/BakaSU
git clone --depth=1 --branch ksu-sukisu-nova "$REPO_URL" ksu/SukiSU-Nova-builtin-new
git clone --depth=1 --branch ksu-ksun-legacy "$REPO_URL" ksu/KernelSU-Next-legacy

# 3. 编译并打包目标风味内核（内置 15 项 vmlinux 驱动/符号自动校验）
./build_kernel.sh --flavor bakasu-universal && ./package_anykernel.sh bakasu-universal
# 其他风味：--flavor sukisu-nova | --flavor ksun | --flavor none；可选追加 --thinlto

# 4. 打包统一 Kali NetHunter 模块 ZIP
./package_module.sh
```

> **仅用补丁集复现**：`patches/kernel-los24/*.patch` 与 `patches/ksu/*.patch` 保留了完整的 `git format-patch` 补丁序列，可直接用于审阅或在更新上游基线时迁移。

---

## 刷入与使用

1. **备份原厂 `boot` 分区**：OnePlus 8 为 A/B 双槽设备，刷入前务必先备份当前槽位的 `boot.img`，以便必要时通过 `fastboot flash boot boot.img` 回滚。
2. **刷入 AnyKernel3 内核包**：通过 Recovery 或 Kernel Flasher 刷入 `NetHunter-OnePlus8-LOS24-<flavor>-*-AK3.zip`。打包脚本会自动识别当前 A/B 槽位并**保留 ROM 原厂 DTB**，无需区分区域 SKU。
3. **安装管理器与 Metamodule**：
   - 安装任意兼容的 KernelSU 管理器（Official KernelSU / BakaSU / SukiSU Nova / KernelSU-Next）；
   - 先刷入 **`meta-overlayfs`**（或 `mountify`）元模块并重启。
4. **刷入统一 NetHunter 模块**：在管理器中刷入 `Kali-NetHunter-OnePlus8-LOS24-KSU-Unified-*.zip` 并重启。
5. **配置权限与导入 Chroot**：
   - 在管理器中授予 **NetHunter** 与 **NetHunter Terminal** 超级用户权限，并在应用设置中**关闭 `Umount Modules`**；
   - 打开 NetHunter App → **Kali Chroot Manager**，导入官方 `kalifs-arm64-full.tar.xz`（或 minimal/nano）。

### 内置命令行工具

```bash
# 全量环境与内核能力自检（亦可在 KSU 管理器模块页点击 Action 按钮触发）
su -c nh-ksu-check

# QCA6390 内置 Wi-Fi 监控模式与信道调谐
su -c "nh-wlan-mon start 6"
su -c "nh-wlan-mon status"
su -c "nh-wlan-mon stop"

# DWC3 ConfigFS USB Gadget 切换（支持 hid / hid+adb / rndis / rndis+hid+adb / mass_storage / reset）
su -c "nh-usb-gadget hid+adb"
su -c "nh-usb-gadget status"
su -c "nh-usb-gadget reset"

# Bluetooth Arsenal 外置蓝牙适配器状态与切换
su -c "nh-bt-arsenal status"

# 在 PID 1 全局挂载命名空间内执行 Kali 命令
su -c "bootkali uname -a"
```

---

## 免责声明

本项目仅供安全研究、合法授权的渗透测试及个人学习使用。刷写自定义内核存在导致设备无法启动或数据丢失的风险，请在充分备份后自行评估操作；请勿将本项目用于任何未获授权的网络或系统测试活动。

## 致谢与开源许可

- **开源协议**：本仓库中的构建脚本、统一 NetHunter 模块、配置片段与文档遵循 **GNU General Public License v3.0 or later (`GPL-3.0-or-later`)** 发布，详见 [`LICENSE`](LICENSE)。各关联源码分支保留上游协议（Linux 4.19 内核遵循 `GPL-2.0-only`；各 KernelSU 变体分支遵循对应上游声明；外置固件与第三方二进制工具归其各自上游项目所有）。
- **上游项目**：[LineageOS](https://github.com/LineageOS/android_kernel_oneplus_sm8250)、[Kali NetHunter](https://gitlab.com/kalilinux/nethunter)、[KernelSU](https://github.com/tiann/KernelSU)、[BakaSU](https://github.com/Baka-SU/BakaSU)、[SukiSU-Nova](https://github.com/SukiSU-Nova/SukiSU-Nova)、[KernelSU-Next](https://github.com/KernelSU-Next/KernelSU-Next)、[AnyKernel3](https://github.com/osm0sis/AnyKernel3)。
