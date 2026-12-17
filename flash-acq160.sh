#!/bin/bash
# ACQ160 stock-firmware flash for BlackBerry KEY2 (bbf100 / athena), macOS-adapted.
# Mirrors the community Linux flash.sh, using Homebrew fastboot + a locally-extracted
# ACQ160 autoloader image set. Restores the device to stock from a Mac (no Windows PC).
#
# ONE pass per invocation. Run it TWICE total (it reboots to the bootloader between
# passes) to bring BOTH bootchain slots to ACQ160.
#
# Fails fast (set -e): stops at the first error so nothing proceeds past a problem.
#
# Usage:
#   IMG=/path/to/extracted/img ./flash-acq160.sh
#   # or point FASTBOOT at a specific binary:
#   FASTBOOT=/opt/homebrew/bin/fastboot IMG=./img ./flash-acq160.sh
#
# WARNING: This erases the device. Only run it on a BlackBerry KEY2 you own, with
# battery >50%, on a reliable cable, and NEVER interrupt it mid-flash. No warranty.
set -euo pipefail

IMG="${IMG:-./img}"                 # dir holding the extracted ACQ160 partition images
FB="${FASTBOOT:-fastboot}"          # fastboot binary (defaults to the one on your PATH)
LOG="${LOG:-./logs/flash-$(date +%Y%m%d-%H%M%S).log}"
mkdir -p "$(dirname "$LOG")"
exec > >(tee -a "$LOG") 2>&1

say(){ printf '\n>>> [%s] %s\n' "$(date +%H:%M:%S)" "$*"; }
getv(){ "$FB" getvar "$1" 2>&1 | sed -n "s/^$1: //p" | tr -d '\r' | head -1; }
flash(){ local p="$1" f="$2"; [ -f "$IMG/$f" ] || { echo "MISSING IMAGE: $IMG/$f"; exit 3; }
  say "flash $p  <-  $f  ($(du -h "$IMG/$f" | cut -f1))"; "$FB" flash "$p" "$IMG/$f"; }
wait_fb(){ say "waiting for fastboot device..."; for i in $(seq 1 40); do "$FB" devices | grep -q fastboot && return 0; sleep 1; done; echo "NO FASTBOOT DEVICE"; exit 4; }

wait_fb
PROD=$(getv product); VAR=$(getv variant); SUBV=$(getv subvariant)
SLOTS=$(getv bootchain-slots); SOC=$(getv battery-soc-ok); MV=$(getv battery-voltage)
say "product=$PROD variant=$VAR subvariant='$SUBV' slots=$SLOTS battery_ok=$SOC voltage=${MV}mV"

# --- safety guards ---
case "$PROD" in *bbf100*) : ;; *) echo "WRONG DEVICE ($PROD) - aborting"; exit 2;; esac
[ "$SOC" = "yes" ] || { echo "battery-soc-ok != yes - charge first; aborting"; exit 5; }

SLOT=${SLOTS:1:1}                                              # inactive slot = 2nd char of bootchain-slots
case "$VAR" in tmo|cdma) MVAR=global;; *) MVAR="$VAR";; esac   # flash.sh maps tmo/cdma -> global modem
OEMV=${SUBV:-common}                                           # oem_<subvariant>.img, default common
SIG="$SUBV"                                                    # boot.img<subvariant>.sig  (empty -> boot.img.sig)
say "TARGET slot=$SLOT  modem=NON-HLOS-${MVAR}.bin  oem=oem_${OEMV}.img  sigsuffix='${SIG}'"

say "=== SECUREWIPE (5-15 min; do NOT disturb) ==="
"$FB" oem securewipe
sleep 5

say "=== bootloader partitions -> slot $SLOT ==="
flash "tz_$SLOT"         "tz.mbn"
case "$VAR" in cn) flash "devcfg_$SLOT" "devcfg_cn.mbn";; *) flash "devcfg_$SLOT" "devcfg.mbn";; esac
flash "rpm_$SLOT"        "rpm.mbn"
flash "xbl_$SLOT"        "xbl.elf"
flash "hyp_$SLOT"        "hyp.signed.mbn"
flash "pmic_$SLOT"       "pmic.elf"
flash "abl_$SLOT"        "abl.elf"
flash "cmnlib_$SLOT"     "cmnlib.signed.mbn"
flash "cmnlib64_$SLOT"   "cmnlib64.signed.mbn"
flash "keymaster_$SLOT"  "keymaster64.signed.mbn"
flash "mdtpsecapp_$SLOT" "mdtpsecapp.signed.mbn"

say "=== switch-bootchain:$SLOT + reboot bootloader ==="
"$FB" oem switch-bootchain:"$SLOT"
"$FB" reboot bootloader
sleep 10
wait_fb

say "=== OS partitions ==="
flash "bootsig"     "boot.img${SIG}.sig"
flash "recoverysig" "recovery.img${SIG}.sig"
flash "boot"        "boot.img"
flash "recovery"    "recovery.img"
flash "cache"       "cache.img"
flash "userdata"    "userdata.img"
flash "modem"       "NON-HLOS-${MVAR}.bin"
flash "dsp"         "dspso.bin"
flash "bluetooth"   "BTFM.bin"
flash "vendor"      "vendor.img"
flash "system"      "system.img"
flash "oem"         "oem_${OEMV}.img"

say "=== PASS COMPLETE - rebooting to system ==="
"$FB" reboot
say "DONE. log: $LOG"
