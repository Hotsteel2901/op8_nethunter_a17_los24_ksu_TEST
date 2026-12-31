#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

# Packages a compiled OnePlus 8 (instantnoodle / sm8250) LineageOS 24.0 Kali NetHunter kernel
# into a flashable AnyKernel3 ZIP (A/B slot auto, boot header v2, preserves ROM stock DTB).

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AK3_SRC="$ROOT_DIR/sources/AnyKernel3"
DIST_DIR="$ROOT_DIR/dist"
OUT_ZIP_DIR="$ROOT_DIR/releases"

FLAVOR="${1:-bakasu-universal}"
IMAGE_PATH="$DIST_DIR/$FLAVOR/Image"
MODS_DIR="$DIST_DIR/$FLAVOR/modules"

if [[ ! -f "$IMAGE_PATH" ]]; then
    echo "Error: compiled kernel Image not found at $IMAGE_PATH" >&2
    exit 1
fi

DATE_TAG="$(date +%Y%m%d)"
WORK_DIR="$ROOT_DIR/out/ak3_$FLAVOR"
rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR" "$OUT_ZIP_DIR"

cp -a "$AK3_SRC"/. "$WORK_DIR/"
rm -rf "$WORK_DIR/.git" "$WORK_DIR/.github" "$WORK_DIR/README.md" "$WORK_DIR/ramdisk" "$WORK_DIR/patch" "$WORK_DIR/modules"
mkdir -p "$WORK_DIR/ramdisk" "$WORK_DIR/patch"

# Copy uncompressed Image (LineageOS 24.0 OnePlus 8 BoardConfigCommon.mk: BOARD_KERNEL_IMAGE_NAME := Image)
# Deliberately do NOT bundle dtb/dtbo so AnyKernel3 preserves the exact stock LineageOS 24.0 DTB
# for all OnePlus 8 SKUs (IN2010/IN2011/IN2013/IN2015/IN2017) and future nightlies.
cp -f "$IMAGE_PATH" "$WORK_DIR/Image"

cat > "$WORK_DIR/anykernel.sh" <<EOF
### AnyKernel3 Ramdisk Mod Script — OnePlus 8 (instantnoodle / sm8250) LineageOS 24.0
properties() { '
kernel.string=Kali NetHunter + KernelSU ($FLAVOR) for OnePlus 8 — LineageOS 24.0 (4.19.325)
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=OnePlus8
device.name2=instantnoodle
device.name3=OP4A89
device.name4=OnePlus8Pro
device.name5=instantnoodlep
device.name6=instantnoodlev
device.name7=OnePlus8T
device.name8=kebab
device.name9=kebabt
device.name10=kona
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; }

### AnyKernel setup
# Modern osm0sis/AnyKernel3 requires UPPERCASE shell variables (lowercase compat was removed).
BLOCK=boot;
IS_SLOT_DEVICE=auto;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

### AnyKernel methods (DO NOT CHANGE)
. tools/ak3-core.sh;

### AnyKernel install
ui_print "================================================";
ui_print " Kali NetHunter Kernel — OnePlus 8 (LOS 24.0)   ";
ui_print " Flavor: $FLAVOR                                ";
ui_print "================================================";
split_boot;
flash_boot;
ui_print "Done! Reboot and flash the Unified NetHunter KSU Module.";
EOF

chmod 0755 "$WORK_DIR/anykernel.sh"

ZIP_NAME="NetHunter-OnePlus8-LOS24-${FLAVOR}-${DATE_TAG}-AK3.zip"
ZIP_PATH="$OUT_ZIP_DIR/$ZIP_NAME"
rm -f "$ZIP_PATH"

(
    cd "$WORK_DIR"
    zip -r9 -q "$ZIP_PATH" . -x '*.git*'
)

sha256sum "$ZIP_PATH" > "$ZIP_PATH.sha256"
echo "[OK] Packaged AnyKernel3 ZIP: $ZIP_PATH ($(du -h "$ZIP_PATH" | awk '{print $1}'))"
