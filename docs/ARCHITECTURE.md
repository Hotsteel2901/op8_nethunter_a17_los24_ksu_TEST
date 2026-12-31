# 技术架构与适配说明（OnePlus 8 / LineageOS 24.0 / Kali NetHunter）

本文档说明本项目针对 **OnePlus 8（`instantnoodle` / Qualcomm SM8250 `kona`）** 运行 **LineageOS 24.0（Android 17，Linux 4.19.325 Non-GKI）** 的内核适配架构、多变体 KernelSU 兼容设计、补丁序列与统一模块实现原理。

---

## 一、LineageOS 24.0 (`sm8250`) 平台约束与适配策略

基于 `LineageOS/android_kernel_oneplus_sm8250`（`lineage-24.0`，Linux `4.19.325-cip137`）与设备树配置，关键约束如下：

| 维度 | 平台特性 | 适配策略 |
| :--- | :--- | :--- |
| **内核配置组合** | 基础配置为 `vendor/kona-perf_defconfig` + `vendor/oplus.config` | 不直接改写上游 defconfig，使用 `merge_config.sh` 叠加模块化片段 `nethunter_oneplus8_los24.config` 与 `ksu_*.config` |
| **原厂内核模块** | `CONFIG_QCA_CLD_WLAN=y`（QCA6390）与 `techpack/*` 均静态内建，无原厂 `=m` 模块 | AnyKernel3 仅替换 `boot` 分区 `Image`，不会破坏 `/vendor/lib/modules` 签名或 ABI |
| **Boot 分区与 DTB** | `BOARD_BOOT_HEADER_VERSION := 2`、未压缩 `Image`、`AB_OTA_UPDATER := true`、`boot` 分区上限 `96 MB` | 编译产出 `Image` 约 `55 MB`；AnyKernel3 保留 ROM 原厂 DTB，兼容 `IN2010/IN2011/IN2013/IN2015/IN2017` 全 SKU 与后续 Nightly |
| **只读分区** | `/vendor` 与 `/odm` 均为只读 **EROFS** | 内核 `firmware_loader` 静态扩展 + 模块固件部署 + SELinux 策略三层协同加载外置网卡固件 |
| **USB 控制器** | `androidboot.usbcontroller=a600000.dwc3`；原厂 `f_hid.c` 支持 4 节点，`f_mass_storage.c` 支持 `cdrom=1` | 开启 ConfigFS `F_HID` / `RNDIS` / `MASS_STORAGE` / `ACM`，完整支持 HID、BadUSB 与 CD-ROM 模拟 |
| **Clang CFI / LTO** | 部分传统无线驱动与 NFS 反向移植函数指针签名与严格 `CONFIG_CFI_CLANG` 存在冲突 | NetHunter 片段默认关闭 `CONFIG_CFI_CLANG` 与 Full LTO，并提供 `--thinlto` 可选编译参数 |

---

## 二、多变体 KernelSU 兼容架构

### 2.1 UAPI v6/v7 协议收敛与扩展 IOCTL 分布

现代 KernelSU 生态在用户态—内核态通信协议上高度收敛：

- 统一安装魔数：`KSU_INSTALL_MAGIC1 = 0xDEADBEEF`、`KSU_INSTALL_MAGIC2 = 0xCAFEBABE`
- 统一核心 IOCTL：`KSU_IOCTL_*` 编号 `1..25`（涵盖 `GRANT_ROOT`、`GET_INFO`、`REPORT_EVENT`、`SET_SEPOLICY`、`CHECK_SAFEMODE`、`GET_ALLOW_LIST`、`SET_APP_PROFILE`、`UID_GRANTED_ROOT`、`GET_FEATURE` / `SET_FEATURE`、`UID_POLICY_SNAPSHOT` 等）
- 扩展 IOCTL 编号互不冲突：
  - `98` / `99`：KernelSU-Next（`KSU_IOCTL_GET_HOOK_MODE`、`KSU_IOCTL_GET_VERSION_TAG`）
  - `100` / `101`：BakaSU 与 SukiSU Nova 共用（`KSU_IOCTL_GET_FULL_VERSION`、`KSU_IOCTL_HOOK_TYPE`）
  - `102`：SukiSU Nova（`SET_SPOOF_VERSION`，BakaSU 保留不占用）
  - `103` / `105` / `106`：BakaSU（`DYNAMIC_MANAGER` / `GET_MANAGERS` / `GET_KERNEL_PATCH_IMPLEMENT`）

### 2.2 三套 KernelSU 风味对比

| 维度 | `bakasu-universal` | `sukisu-nova` | `ksun` |
| :--- | :--- | :--- | :--- |
| **上游源** | `Baka-SU/BakaSU`（`main`） | `SukiSU-Nova/SukiSU-Nova`（`builtin-new`） | `KernelSU-Next/KernelSU-Next`（`legacy` v3.4.2） |
| **4.19 Hook 方案** | `CONFIG_KSU_MANUAL_HOOK=y`（`__do_execve_file`、`newfstat`/`fstat64`、`faccessat`、`sys_reboot`） | `CONFIG_KSU_HACK_ARM64_BRANCH_LINK=y`（ARM64 内联 `BL` 劫持） | `CONFIG_KSU_SYSCALL_TABLE_HOOK=y`（ARM64 `sys_call_table` 劫持） |
| **内置 V2 签名白名单** | **10 款**（Official KSU、BakaSU、SukiSU Nova/Ultra、KSUN、KowSU、RKSU、WKSU、MKSU、Midori）+ Dynamic Manager | **7 款**（SukiSU Nova/Ultra、KowSU、Midori + 扩展 Official KSU / BakaSU / KSUN） | **4 款**（KSUN + 扩展 Official KSU / BakaSU / SukiSU Nova） |
| **扩展 IOCTL** | 核心 `1..25` + KSUN `98/99` Shim + 原生 `100/101/103/105/106` | 核心 `1..25` + 原生 `100/101/102` + `ADBROOT` + `HOSTSREDIRECT` | 核心 `1..25` + 原生 `98/99` + UID Policy Snapshot v3.4.2 |

### 2.3 内置管理器 APK V2 证书指纹

`bakasu-universal` 内置以下主流管理器签名白名单：

| 管理器 | 证书长度 (`size`) | SHA-256 指纹 |
| :--- | :--- | :--- |
| **Official KernelSU** (`tiann/KernelSU`) | `0x033b` | `c371061b19d8c7d7d6133c6a9bafe198fa944e50c1b31c9d8daa8d7f1fc2d2d6` |
| **BakaSU** (`Baka-SU/BakaSU`) | `0x0377` | `d3469712b6214462764a1d8d3e5cbe1d6819a0b629791b9f4101867821f1df64` |
| **SukiSU Nova** (`SukiSU-Nova`) | `0x035c` | `56695cfa454a72060641830a5c64297aaf3f21f8d55db4a21f83d9ab5be0cd19` |
| **SukiSU Ultra** (`SukiSU-Ultra`) | `0x035c` | `947ae944f3de4ed4c21a7e4f7953ecf351bfa2b36239da37a34111ad29993eef` |
| **KernelSU-Next** (`KernelSU-Next`) | `0x03e6` | `79e590113c4c4c0c222978e413a5faa801666957b1212a328e46c00c69821bf7` |
| **KowSU** (`KOWX712/KernelSU`) | `0x0375` | `484fcba6e6c43b1fb09700633bf2fb4758f13cb0b2f4457b80d075084b26c588` |
| **RKSU / WKSU / MKSU / Midori** | `0x0396` / `0x0381` / `384` / `0x0368` | 已完整写入 `manager_sign.h` 与 `apk_sign.c` |

### 2.4 Linux 4.19 技术边界

1. **SukiSU Nova KPM (`CONFIG_KPM`)**：上游明确限定仅支持 Linux 5.10+，在 4.19.325 上自动禁用。
2. **SUSFS**：`simonpunk/susfs4ksu` 对 Non-GKI 4.19 仅维护至旧版 `v1.5.5`，v2.x 面向 GKI 5.10+；本仓库聚焦原生 Hook 与模块挂载隔离，不强行拼凑未验证的 SUSFS 补丁。

---

## 三、内核补丁序列与关键兼容修复

全部内核改动以独立提交序列维护在 `kernel-lineage-24.0-nethunter` 分支，并导出于 `patches/kernel-los24/`（KernelSU 侧补丁导出于 `patches/ksu/`）：

1. **`0001` — Kali NetHunter 4.19 无线/蓝牙补丁集**：应用 `add-wifi-injection-4.19`、`add-ub500-to-btusb`、`fix-ath9k-naming-conflict`、`add-rtl88xxau-5.6.4.2-drivers` 与现代 `mac80211` `add-rtw88-drivers-4.19`。
2. **`0002` — SM8250 4.19 兼容修复与 `statx` 反向移植**：修复 `ath6kl` 括号告警、`pcan_usb_pro` 可变参数类型、`SUNRPC` `cl_softerr`、`fs/nfs` `readpage_async_filler`、`fs/userfaultfd` `mmap_lock`、`mmc/core/quirks.h`，以及 `STATX_MNT_ID` / `STATX_ATTR_MOUNT_ROOT` 反向移植。
3. **`0003` — CARsenal HLCAN 与 Android Docker**：集成 `drivers/net/can/usb-can-2-module`（`CONFIG_hlcan`）与 `docker/Kconfig`。
4. **`0004` — QCA6390 内置监控模式与原始帧注入**：移植 `qcacld-3.0` 的 `CONFIG_FEATURE_FRAME_INJECTION_SUPPORT`（`wlan_hdd_frame_inject.c` + `wma_frame_inject.c`）与 `VDEV START` 信道切换修复；解决 `qca_vendor.h` 枚举冲突，保留 `QCA_WLAN_VENDOR_ATTR_CONFIG_CONCURRENT_STA_PRIMARY = 79` 后追加 `QCA_WLAN_VENDOR_ATTR_CONFIG_ANT_DIV_*`（`124..129`）。
5. **`0005` — 只读 EROFS `/vendor` 固件路径扩展**：在 `drivers/base/firmware_loader/main.c` 的 `fw_path[]` 追加 `/data/local/nhsystem/firmware`、`/vendor/firmware`、`/system/etc/firmware`。
6. **`0006` — 模块化 NetHunter Kconfig 片段**：新增 `arch/arm64/configs/vendor/nethunter_oneplus8_los24.config`，默认启用 `rtw88` 全系并关闭传统 `CONFIG_88XXAU` 防止 USB ID 冲突。
7. **`0007` — Android 17 Manual Hook 与多风味配置**：在 `fs/stat.c`、`fs/exec.c`、`fs/open.c`、`kernel/reboot.c` 插入条件编译 Manual Hook，并新增 4 份 KSU 配置片段。
8. **`0008` — `ath6kl` Linux 6.2 API 泄漏修复**：LineageOS 24.0 CIP 安全反向移植在 `drivers/net/wireless/ath/ath6kl/txrx.c` 中引入了 Linux 6.2 的 `timer_delete_sync()`，修复为 Linux 4.19 标准的 `del_timer_sync()`。
9. **`0009` — 4.19 `path_umount` 与 `seccomp.filter_count` 反向移植**：为 `KernelSU-Next` `legacy` 在 Linux 4.19.325 上提供完整卸载与 seccomp 计数支持。

### 关键底层修复记录

- **Linux 4.19 `__do_execve_file` 提前返回 + BakaSU TIF 清除**：Linux 4.19 的 `__do_execve_file()` 在成功路径直接 `return retval` 而不跳转到 `out_ret:`，导致仅挂在 `out_ret:` 的 post-execve 钩子在成功时不会触发；已在 `fs/exec.c` 的成功与错误路径均于 `putname(filename)` 前补齐 `ksu_handle_post_execveat`，并在 `ksu-bakasu-universal` 中改为 `test_and_clear_thread_flag` + `retval` 判零保护。
- **`KernelSU-Next` `legacy` 与 4.19.325 CIP `copy_to_kernel_nofault` 冲突**：LineageOS 24.0 已在 `include/linux/uaccess.h` 反向移植 `copy_to_kernel_nofault()`，与 `patch_memory.c` 按 `LINUX_VERSION_CODE < 5.8.0` 盲目宏替换冲突；在 `Kbuild` 增加 `KSU_HAS_COPY_TO_KERNEL_NOFAULT` 检测并加守卫。
- **外置固件 `rt3070.bin` 10 字节残桩修复**：`package_module.sh` 自动检测 `< 100 B` 的无效 `rt3070.bin` 文本残桩并替换为真实 8 KB `rt2870.bin`，同时审计确保 ZIP 内 0 符号链接。

---

## 四、统一 Kali NetHunter 模块设计（`module/`）

针对 KernelSU v3 + Android 17 上常见的五大失效场景，模块采用以下设计：

1. **安装期固化（适配 Metamodule `meta-overlayfs` / `mountify`）**：KernelSU v3 元模块在 `customize.sh` 返回后立即拷贝 `$MODPATH/system` 生成 `modules.img`，因此 `customize.sh` 在安装期直接部署 `busybox_nh-1.38.0`、`hid-keyboard`、`screenres`，并在 `/system/xbin` 缺失时自动回退至 `/system/bin`，同时现场生成相对 `bootkali*` 符号链接。
2. **ZIP 零符号链接策略**：规避 Android Toybox `unzip` 解压损坏 ZIP 软链的问题，所有相对符号链接均由设备端 `customize.sh` 创建。
3. **跨 App 全局挂载命名空间（`bootkali-wrapper`）**：检测 `/proc/self/ns/mnt` 与 `/proc/1/ns/mnt`，若处于独立命名空间则通过 `nsenter -t 1 -m` 切入 PID 1 全局命名空间，消除 NetHunter App 与 Terminal 的 chroot 隔离。
4. **单路径 `firmware_class.path` 与 SELinux**：Linux 4.19 `fw_path_para` 仅接收单一路径（而非逗号分隔列表），`post-fs-data.sh` / `service.sh` 仅写入 `/data/local/nhsystem/firmware`，并由 `sepolicy.rule` 放行 `u:r:kernel:s0` 读取 `vendor_firmware_file`。
5. **Android 17 权限与生命周期**：安装与开机阶段自动授予 `MANAGE_EXTERNAL_STORAGE`、`BLUETOOTH_CONNECT`、`BLUETOOTH_SCAN`、`POST_NOTIFICATIONS` 与定位权限；提供 `action.sh`（默认运行 `nh-ksu-check`，传 `--uninstall-apps` 卸载预装应用）。

---

## 五、自动验证清单

`build_kernel.sh` 在每次编译链接结束后自动执行 **15 项 `vmlinux` 核心驱动符号校验**，确保以下子系统全部编入镜像：

1. QCA6390 原始帧注入（`hdd_frame_inject_enable`、`wma_send_injection_frame_to_fw`）
2. QCA6390 监控模式（`con_mode_handler`）
3. `mac80211` + `cfg80211` 协议栈（`ieee80211_tx_status`）
4. `rtw88` 外置无线（`rtw_usb_probe`）
5. `ath9k_htc` 外置无线（`ath9k_htc_probe_device`）
6. `mt7601u` / `mt76x2u` 外置无线（`mt7601u_probe`）
7. `rt2800usb` 外置无线（`rt2800usb_probe`）
8. USB ConfigFS HID Gadget（`hidg_write`）
9. USB ConfigFS Mass Storage CD-ROM（`fsg_store_cdrom`）
10. Bluetooth USB + UB500（`btusb_probe`）
11. Bluetooth RFCOMM & VHCI（`rfcomm_init`）
12. CARsenal SocketCAN（`gs_usb_probe`）
13. SDR 驱动（`hackrf_probe`、`airspy_probe`）
14. OnePlus 8 Oplus 硬件驱动（`oplus_chg_init`、`oplus_fp_common_init`、`aw8697_i2c_init`）
15. KernelSU 核心协议栈（`ksu_supercall_handle_ioctl`、`ksu_install_fd`，`none` 风味跳过）
