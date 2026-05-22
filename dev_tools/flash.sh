#!/usr/bin/env bash
set -e

DEV_TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
SOFLE_PICO_DIR="$(dirname "$DEV_TOOLS_DIR")"
FIRMWARE_LH="$DEV_TOOLS_DIR/firmware/sofle_pico_via_LH.uf2"
FIRMWARE_RH="$DEV_TOOLS_DIR/firmware/sofle_pico_via_RH.uf2"

DRY_RUN=false
if [ "$1" = "--dry-run" ]; then
    DRY_RUN=true
    echo "=== DRY RUN MODE ENABLED ==="
fi

echo "=== Sofle Pico Flash Script ==="
echo ""

# Build if firmware missing
if [ ! -f "$FIRMWARE_LH" ] || [ ! -f "$FIRMWARE_RH" ]; then
    echo "Firmware files not found! Running build script first..."
    "$DEV_TOOLS_DIR/build.sh"
fi

for f in "$FIRMWARE_LH" "$FIRMWARE_RH"; do
    if [ ! -f "$f" ]; then
        echo "ERROR: Missing firmware file: $f"
        exit 1
    fi
done

echo "This script will flash your Sofle Pico in 2 steps:"
echo "  1. Flash LEFT  half (firmware + EEPROM handedness baked in)"
echo "  2. Flash RIGHT half (firmware + EEPROM handedness baked in)"
echo ""
echo "BEFORE YOU START: Disconnect the TRRS cable between the two halves!"
echo "  Flash each half individually with only USB connected."
echo ""
echo "To enter bootloader, use Bootmagic:"
echo "  LEFT  half: unplug → hold top-left key (~) → plug in USB"
echo "  RIGHT half: unplug → hold top-right key (-) → plug in USB"
echo ""

# ──────────────────────────────────────────────────────────────
# Helper: wait for RPI-RP2 to appear and mount it
# ──────────────────────────────────────────────────────────────
wait_for_rp2() {
    RP2_MOUNT=""
    if [ "$DRY_RUN" = true ]; then
        echo "[Dry Run] Mocking the RP2040 mount point..." >&2
        RP2_MOUNT="/tmp/mock_rp2_mount"
        mkdir -p "$RP2_MOUNT"
        echo "$RP2_MOUNT"
        return
    fi

    echo "Waiting for RPI-RP2 drive to appear..." >&2
    while [ -z "$RP2_MOUNT" ]; do
        if [ -e "/dev/disk/by-label/RPI-RP2" ]; then
            RP2_MOUNT=$(lsblk -n -o MOUNTPOINT /dev/disk/by-label/RPI-RP2 | grep -v "^$" | head -n1 || true)
            if [ -z "$RP2_MOUNT" ]; then
                echo -e "\nFound RP2040 block device. Attempting to mount via udisksctl..." >&2
                udisksctl mount -b /dev/disk/by-label/RPI-RP2 >/dev/null 2>&1 || true
                sleep 1
                RP2_MOUNT=$(lsblk -n -o MOUNTPOINT /dev/disk/by-label/RPI-RP2 | grep -v "^$" | head -n1 || true)
                if [ -z "$RP2_MOUNT" ]; then
                    echo "udisksctl failed. Falling back to sudo mount..." >&2
                    mkdir -p /tmp/RPI-RP2
                    sudo mount /dev/disk/by-label/RPI-RP2 /tmp/RPI-RP2
                    RP2_MOUNT="/tmp/RPI-RP2"
                fi
            fi
        fi
        if [ -z "$RP2_MOUNT" ]; then
            sleep 1
            echo -n "." >&2
        fi
    done
    echo "" >&2
    echo "Found RP2040 at $RP2_MOUNT!" >&2
    echo "$RP2_MOUNT"
}

# ──────────────────────────────────────────────────────────────
# Helper: flash firmware
# ──────────────────────────────────────────────────────────────
flash_fw() {
    local fw_file="$1"
    local mount_point="$2"

    if [ "$DRY_RUN" = true ]; then
        echo "[Dry Run] Would execute: cp $fw_file $mount_point/"
        return
    fi

    sleep 1
    cp "$fw_file" "$mount_point/"
    sync || true
    echo "Flashed successfully! Waiting for keyboard to reboot..."
    sleep 3
}

# ═══════════════════════════════════════════════════
# Step 1: Flash LEFT half
# ═══════════════════════════════════════════════════
echo "════════════════════════════════════════════════════════"
echo "  STEP 1 of 2: Flash LEFT half"
echo "════════════════════════════════════════════════════════"
echo "Unplug LEFT half, hold top-left key (~), plug in USB."
MOUNT=$(wait_for_rp2)
flash_fw "$FIRMWARE_LH" "$MOUNT"
echo "✓ Left half flashed (firmware + EEPROM = LEFT)"
echo ""

# ═══════════════════════════════════════════════════
# Step 2: Flash RIGHT half
# ═══════════════════════════════════════════════════
echo "════════════════════════════════════════════════════════"
echo "  STEP 2 of 2: Flash RIGHT half"
echo "════════════════════════════════════════════════════════"
echo "Unplug the left half."
echo "Unplug RIGHT half, hold top-right key (-), plug in USB."
MOUNT=$(wait_for_rp2)
flash_fw "$FIRMWARE_RH" "$MOUNT"
echo "✓ Right half flashed (firmware + EEPROM = RIGHT)"
echo ""

echo "════════════════════════════════════════════════════════"
echo "  ALL DONE! 🎉"
echo "════════════════════════════════════════════════════════"
echo "Both halves flashed with bugfix firmware + correct handedness."
echo "Reconnect TRRS cable. You can plug USB into EITHER side!"
