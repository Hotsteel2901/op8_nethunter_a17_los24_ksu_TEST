#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

# OnePlus 8 (instantnoodle / sm8250) LineageOS 24.0 Kali NetHunter + Multi-KernelSU Builder
# Supports flavors: bakasu-universal | sukisu-nova | ksun | none

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KERNEL_DIR="$ROOT_DIR/sources/kernel-los24"
KSU_DIR="$ROOT_DIR/ksu"
DIST_DIR="$ROOT_DIR/dist"

FLAVOR="bakasu-universal"
THINLTO=0
CLEAN=0
JOBS="$(nproc --all)"

usage() {
    cat <<EOF
Usage: $0 [--flavor bakasu-universal|sukisu-nova|ksun|none] [--thinlto] [--clean] [-j N]
EOF
    exit 1
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --flavor) FLAVOR="$2"; shift 2 ;;
        --thinlto) THINLTO=1; shift ;;
        --clean) CLEAN=1; shift ;;
        -j) JOBS="$2"; shift 2 ;;
        -h|--help) usage ;;
        *) echo "Unknown arg: $1"; usage ;;
    esac
done

case "$FLAVOR" in
    bakasu-universal)
        KSU_SRC="$KSU_DIR/BakaSU/kernel"
        KSU_CFG="arch/arm64/configs/vendor/ksu_bakasu_universal.config"
        ;;
    sukisu-nova)
        KSU_SRC="$KSU_DIR/SukiSU-Nova-builtin-new/kernel"
        KSU_CFG="arch/arm64/configs/vendor/ksu_sukisu_nova.config"
        ;;
    ksun)
        KSU_SRC="$KSU_DIR/KernelSU-Next-legacy/kernel"
        KSU_CFG="arch/arm64/configs/vendor/ksu_ksun.config"
        ;;
    none)
        KSU_SRC="$KSU_DIR/BakaSU/kernel"
        KSU_CFG="arch/arm64/configs/vendor/ksu_none.config"
        ;;
    *)
        echo "Unsupported flavor: $FLAVOR" >&2
        exit 1
        ;;
esac

OUT_DIR="$ROOT_DIR/out/$FLAVOR"
mkdir -p "$OUT_DIR" "$DIST_DIR/$FLAVOR"

echo "=================================================================="
echo " Building OnePlus 8 (sm8250) LineageOS 24.0 Kali NetHunter Kernel"
echo " Flavor : $FLAVOR"
echo " KSU Src: $KSU_SRC"
echo " Output : $OUT_DIR"
echo " Jobs   : $JOBS (ccache enabled)"
echo "=================================================================="

cd "$KERNEL_DIR"

# Link active KernelSU driver into drivers/kernelsu
rm -rf drivers/kernelsu
ln -s "$KSU_SRC" drivers/kernelsu

if [[ "$CLEAN" -eq 1 ]]; then
    rm -rf "$OUT_DIR"
    mkdir -p "$OUT_DIR"
fi

export ARCH=arm64
export SUBARCH=arm64
export CCACHE_DIR="$ROOT_DIR/.ccache"
export CCACHE_BASEDIR="$ROOT_DIR"
export CCACHE_NOHASHDIR=1
mkdir -p "$CCACHE_DIR"

MAKE_ARGS=(
    -j"$JOBS"
    O="$OUT_DIR"
    ARCH=arm64
    LLVM=1
    LLVM_IAS=1
    CC="ccache clang"
    LD=ld.lld
    AR=llvm-ar
    NM=llvm-nm
    OBJCOPY=llvm-objcopy
    OBJDUMP=llvm-objdump
    READELF=llvm-readelf
    STRIP=llvm-strip
    CROSS_COMPILE=aarch64-linux-gnu-
    CROSS_COMPILE_ARM32=arm-linux-gnueabi-
    CROSS_COMPILE_COMPAT=arm-linux-gnueabi-
    DTC_EXT="$(command -v dtc)"
)

# Merge base LineageOS 24.0 + Oplus + NetHunter + KSU flavor configs
CONFIG_LIST=(
    arch/arm64/configs/vendor/kona-perf_defconfig
    arch/arm64/configs/vendor/oplus.config
    arch/arm64/configs/vendor/nethunter_oneplus8_los24.config
    "$KSU_CFG"
)

if [[ "$THINLTO" -eq 1 ]]; then
    THINLTO_FRAG="$OUT_DIR/thinlto.config"
    cat > "$THINLTO_FRAG" <<'EOF'
CONFIG_LTO_CLANG=y
CONFIG_THINLTO=y
EOF
    CONFIG_LIST+=("$THINLTO_FRAG")
fi

echo "[1/5] Generating merged .config..."
KCONFIG_CONFIG="$OUT_DIR/.config.merged" scripts/kconfig/merge_config.sh -m -r "${CONFIG_LIST[@]}" >/dev/null
if [[ ! -f "$OUT_DIR/.config" ]] || ! cmp -s "$OUT_DIR/.config.merged" "$OUT_DIR/.config.last_merged"; then
    cp -f "$OUT_DIR/.config.merged" "$OUT_DIR/.config"
    cp -f "$OUT_DIR/.config.merged" "$OUT_DIR/.config.last_merged"
    make "${MAKE_ARGS[@]}" olddefconfig
else
    echo "  -> Existing .config up-to-date, resuming incrementally"
fi

# Install UAPI headers into $OUT_DIR/usr so BakaSU/KSUN preinit runner can build if supported
if [[ ! -f "$OUT_DIR/usr/include/linux/unistd.h" ]]; then
    echo "[2/5] Installing kernel UAPI headers..."
    make "${MAKE_ARGS[@]}" headers_install INSTALL_HDR_PATH="$OUT_DIR/usr" || true
else
    echo "[2/5] UAPI headers already installed"
fi

echo "[3/5] Compiling Image, Image.gz, dtbs, and modules..."
make "${MAKE_ARGS[@]}" Image Image.gz dtbs modules

echo "[4/5] Collecting build artifacts..."
cp -f "$OUT_DIR/arch/arm64/boot/Image" "$DIST_DIR/$FLAVOR/Image"
cp -f "$OUT_DIR/arch/arm64/boot/Image.gz" "$DIST_DIR/$FLAVOR/Image.gz"
cp -f "$OUT_DIR/.config" "$DIST_DIR/$FLAVOR/defconfig.final"

# Concatenate Kona DTBs if present
DTB_FILES=$(find "$OUT_DIR/arch/arm64/boot/dts" -name 'kona*.dtb' 2>/dev/null | sort || true)
if [[ -n "$DTB_FILES" ]]; then
    cat $DTB_FILES > "$DIST_DIR/$FLAVOR/dtb"
    echo "  -> Concatenated DTBs: $(echo "$DTB_FILES" | wc -l) files"
fi

# Collect any built loadable .ko modules (e.g., mac80211_hwsim.ko)
MOD_STAGE="$DIST_DIR/$FLAVOR/modules"
rm -rf "$MOD_STAGE"
mkdir -p "$MOD_STAGE"
find "$OUT_DIR" -name '*.ko' -exec cp -f {} "$MOD_STAGE/" \;

echo "[5/5] Verifying built vmlinux symbols..."
VMLINUX="$OUT_DIR/vmlinux"
SYMS_FILE="$DIST_DIR/$FLAVOR/vmlinux_symbols.txt"
llvm-nm "$VMLINUX" > "$SYMS_FILE"

check_sym() {
    local label="$1"
    local pattern="$2"
    if grep -qE "$pattern" "$SYMS_FILE"; then
        echo "  [PASS] $label"
    else
        echo "  [FAIL] $label (missing pattern: $pattern)" >&2
        return 1
    fi
}

check_sym "QCA6390 Internal Wi-Fi + Injection" "hdd_frame_inject_enable|wma_send_injection_frame_to_fw"
check_sym "QCA6390 Monitor Mode (con_mode)" "con_mode_handler"
check_sym "mac80211 + cfg80211 stack" "ieee80211_tx_status"
check_sym "RTW88 8812AU/8814AU/8821CU/8822BU" "rtw_usb_probe"
check_sym "ATH9K_HTC external Wi-Fi" "ath9k_htc_probe_device"
check_sym "MT7601U / MT76x2U external Wi-Fi" "mt7601u_probe"
check_sym "RT2800USB external Wi-Fi" "rt2800usb_probe"
check_sym "USB ConfigFS HID Gadget" "hidg_write"
check_sym "USB ConfigFS Mass Storage (CDROM)" "fsg_store_cdrom"
check_sym "Bluetooth USB (BTUSB + UB500)" "btusb_probe"
check_sym "Bluetooth RFCOMM & VHCI" "rfcomm_init"
check_sym "SocketCAN (GS_USB / PEAK / SLCAN)" "gs_usb_probe"
check_sym "SDR (Airspy / HackRF / RTL28XXU)" "hackrf_probe|airspy_probe"
check_sym "Oplus OnePlus 8 Hardware (Charger/FP/Haptic)" "oplus_chg_init|oplus_fp_common_init|aw8697_i2c_init"

if [[ "$FLAVOR" != "none" ]]; then
    check_sym "KernelSU Core ($FLAVOR)" "ksu_supercall_handle_ioctl|ksu_install_fd"
fi

echo "=================================================================="
echo " BUILD & VERIFICATION SUCCEEDED for flavor: $FLAVOR"
ls -lh "$DIST_DIR/$FLAVOR/Image" "$DIST_DIR/$FLAVOR/Image.gz" "$DIST_DIR/$FLAVOR/dtb" 2>/dev/null || true
echo "=================================================================="
