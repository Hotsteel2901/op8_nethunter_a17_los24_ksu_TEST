#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

# Packages the Unified Kali NetHunter KernelSU / SukiSU Nova / BakaSU / KernelSU-Next / APatch / Magisk
# module ZIP for OnePlus 8 (instantnoodle) on LineageOS 24.0 (Android 17).

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MOD_SRC="$ROOT_DIR/module"
REF_KSU="$ROOT_DIR/sources/ref-nh-ksu"
REF_UNI="$ROOT_DIR/sources/ref-nh-unified"
OUT_ZIP_DIR="$ROOT_DIR/releases"

WITH_APKS=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --with-apks) WITH_APKS=1; shift ;;
        *) echo "Usage: $0 [--with-apks]"; exit 1 ;;
    esac
done

DATE_TAG="$(date +%Y%m%d)"
WORK_DIR="$ROOT_DIR/out/module_stage"
rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR" "$OUT_ZIP_DIR"

# 1. Copy module skeleton & scripts
cp -a "$MOD_SRC"/. "$WORK_DIR/"

# 2. Add META-INF standard Magisk/KernelSU module-installer shim
mkdir -p "$WORK_DIR/META-INF/com/google/android"
cat > "$WORK_DIR/META-INF/com/google/android/update-binary" <<'EOF'
#!/sbin/sh
#################
# Initialization
#################
umask 022
ui_print() { echo "$1"; }
require_new_magisk() {
  ui_print "*******************************"
  ui_print " Please install Magisk v20.4+  "
  ui_print " or KernelSU / SukiSU / BakaSU "
  ui_print "*******************************"
  exit 1
}
OUTFD=$2
ZIPFILE=$3
mount /data 2>/dev/null
[ -f /data/adb/magisk/util_functions.sh ] || require_new_magisk
. /data/adb/magisk/util_functions.sh
[ $MAGISK_VER_CODE -lt 20400 ] && require_new_magisk
install_module
exit 0
EOF
printf '#MAGISK\n' > "$WORK_DIR/META-INF/com/google/android/updater-script"

# 3. Prepare system/bin & system/xbin (bootkali* relative symlinks are created by customize.sh at install time
#    so Android toybox unzip never corrupts ZIP-embedded symlinks)
mkdir -p "$WORK_DIR/system/bin" "$WORK_DIR/system/xbin" "$WORK_DIR/firmware"
chmod 0755 "$WORK_DIR/system/bin/bootkali-wrapper" \
           "$WORK_DIR/system/bin/nh-wlan-mon" \
           "$WORK_DIR/system/bin/nh-usb-gadget" \
           "$WORK_DIR/system/bin/nh-bt-arsenal" \
           "$WORK_DIR/system/bin/nh-ksu-check"

# 4. Copy verified ARM64 Kali NetHunter binaries (busybox_nh, hid-keyboard, screenres)
if [[ ! -f "$WORK_DIR/system/xbin/busybox_nh-1.38.0" && -f "$REF_KSU/system/xbin/busybox_nh-1.38.0" ]]; then
    cp -f "$REF_KSU/system/xbin/busybox_nh-1.38.0" "$WORK_DIR/system/xbin/busybox_nh-1.38.0"
fi
if [[ ! -f "$WORK_DIR/system/xbin/hid-keyboard" && -f "$REF_KSU/system/xbin/hid-keyboard" ]]; then
    cp -f "$REF_KSU/system/xbin/hid-keyboard" "$WORK_DIR/system/xbin/hid-keyboard"
fi
if [[ ! -f "$WORK_DIR/system/bin/screenres" && -f "$REF_KSU/tools/screenres" ]]; then
    cp -f "$REF_KSU/tools/screenres" "$WORK_DIR/system/bin/screenres"
fi
chmod 0755 "$WORK_DIR/system/xbin/busybox_nh-1.38.0" "$WORK_DIR/system/xbin/hid-keyboard" "$WORK_DIR/system/bin/screenres"

# 5. Merge comprehensive external Wi-Fi / BT / SDR firmware (rtw88, rtlwifi, rtl_bt, ath9k_htc, ath10k, mt7601u, rt2870, brcm, zd1211, hackrf)
#    If module/firmware is not pre-populated, merge ref-nh-unified first, then ref-nh-ksu so valid binaries override text stubs.
if [[ -z "$(ls -A "$WORK_DIR/firmware" 2>/dev/null || true)" ]]; then
    cp -aL "$REF_UNI/kernelsu-module/vendor/firmware"/. "$WORK_DIR/firmware/"
    cp -aL "$REF_KSU/system/etc/firmware"/. "$WORK_DIR/firmware/"
fi
if [[ -f "$WORK_DIR/firmware/rt2870.bin" && $(stat -c%s "$WORK_DIR/firmware/rt3070.bin" 2>/dev/null || echo 0) -lt 100 ]]; then
    cp -f "$WORK_DIR/firmware/rt2870.bin" "$WORK_DIR/firmware/rt3070.bin"
fi

# 6. Optionally bundle verified 2026 NetHunter APKs
SUFFIX="Slim"
if [[ "$WITH_APKS" -eq 1 ]]; then
    SUFFIX="WithAPKs"
    mkdir -p "$WORK_DIR/data/app"
    if [[ -d "$REF_KSU/data/app" ]]; then
        cp -f "$REF_KSU/data/app"/*.apk "$WORK_DIR/data/app/"
    else
        echo "Error: --with-apks requires NetHunter APKs in $REF_KSU/data/app" >&2
        exit 1
    fi
fi

# 7. Validate syntax of EVERY shell script in the module before zipping
echo "- Validating POSIX sh syntax of all module scripts..."
for shfile in "$WORK_DIR/customize.sh" "$WORK_DIR/post-fs-data.sh" "$WORK_DIR/service.sh" \
              "$WORK_DIR/action.sh" "$WORK_DIR/uninstall.sh" \
              "$WORK_DIR/system/bin/bootkali-wrapper" "$WORK_DIR/system/bin/nh-wlan-mon" \
              "$WORK_DIR/system/bin/nh-usb-gadget" "$WORK_DIR/system/bin/nh-bt-arsenal" \
              "$WORK_DIR/system/bin/nh-ksu-check"; do
    sh -n "$shfile"
done
echo "  [PASS] All module shell scripts passed POSIX sh -n validation"

ZIP_NAME="Kali-NetHunter-OnePlus8-LOS24-KSU-Unified-${SUFFIX}-${DATE_TAG}.zip"
ZIP_PATH="$OUT_ZIP_DIR/$ZIP_NAME"
rm -f "$ZIP_PATH"

(
    cd "$WORK_DIR"
    zip -r9 -q "$ZIP_PATH" .
)

sha256sum "$ZIP_PATH" > "$ZIP_PATH.sha256"
FW_COUNT=$(find "$WORK_DIR/firmware" -type f | wc -l)
echo "[OK] Packaged Unified KSU Module: $ZIP_PATH ($(du -h "$ZIP_PATH" | awk '{print $1}'), $FW_COUNT firmware files)"
