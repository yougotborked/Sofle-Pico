#!/usr/bin/env bash
set -e

DEV_TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
SOFLE_PICO_DIR="$(dirname "$DEV_TOOLS_DIR")"
WORKSPACE_DIR="$(dirname "$SOFLE_PICO_DIR")"
QMK_FIRMWARE_DIR="$WORKSPACE_DIR/qmk_firmware_soflepico"
FIRMWARE_OUT="$DEV_TOOLS_DIR/firmware"

KEYMAP="via"

echo "=== Sofle Pico Build Script ==="
echo "Building keymap: $KEYMAP (official factory firmware + power-on bugfix)"
echo "Producing separate LH and RH firmware files."

if [ ! -d "$QMK_FIRMWARE_DIR" ]; then
    echo "Cloning JellyTitan fork of qmk_firmware (upgraded fancy branch)..."
    git clone -b sofle_pico_fancy https://github.com/JellyTitan/qmk_firmware.git "$QMK_FIRMWARE_DIR"
else
    echo "qmk_firmware directory found at $QMK_FIRMWARE_DIR."
    # Ensure we are on the upgraded branch
    git -C "$QMK_FIRMWARE_DIR" checkout sofle_pico_fancy 2>/dev/null || echo "Warning: Could not checkout sofle_pico_fancy branch"
fi

# ── Helper: reset, patch, and build for a given hand ──
build_for_hand() {
    local HAND="$1"  # LEFT or RIGHT
    local DEFINE="INIT_EE_HANDS_${HAND}"
    local SUFFIX
    if [ "$HAND" = "LEFT" ]; then SUFFIX="LH"; else SUFFIX="RH"; fi

    echo ""
    echo "=== Preparing $HAND HAND build ==="

    # Reset to clean state
    git -C "$QMK_FIRMWARE_DIR" reset --hard
    git -C "$QMK_FIRMWARE_DIR" clean -fd keyboards/sofle_pico

    # Patch config.h
    local CFG="$QMK_FIRMWARE_DIR/keyboards/sofle_pico/config.h"

    # 1. Power-on bugfix + Split features
    sed -i '/SERIAL_USART_PIN_SWAP/a\\n// Fix for RP2040 VBUS USB detection power-on bug\n#define SPLIT_WATCHDOG_ENABLE\n#define SPLIT_WATCHDOG_TIMEOUT 3000\n#define SPLIT_USB_TIMEOUT 2500\n#define SPLIT_USB_TIMEOUT_POLL 10\n\n// Split Sync Features\n#define SPLIT_LAYER_STATE_ENABLE\n#define SPLIT_WPM_ENABLE\n#define SPLIT_TRANSPORT_MIRROR' "$CFG"

    # 2. Bake in EEPROM handedness
    echo "" >> "$CFG"
    echo "// Set EEPROM handedness on first boot" >> "$CFG"
    echo "#define $DEFINE" >> "$CFG"

    # 3. Apply improved config.h settings (RGB timeout, mouse tuning)
    local LOCAL_CFG="$SOFLE_PICO_DIR/qmk/sofle_pico/config.h"
    if [ -f "$LOCAL_CFG" ]; then
        # Copy mouse tuning and RGB timeout from local config
        grep -q "RGB_MATRIX_TIMEOUT" "$CFG" || sed -i '/RGB_DISABLE_WHEN_USB_SUSPENDED/a\\n/* Auto-off RGB after 5 minutes idle */\n#    define RGB_MATRIX_TIMEOUT 300000' "$CFG"
        grep -q "MOUSEKEY_MAX_SPEED" "$CFG" || sed -i '/MOUSEKEY_MOVE_DELTA/a\#define MOUSEKEY_MAX_SPEED 10\n#define MOUSEKEY_TIME_TO_MAX 40\n#define MOUSEKEY_DELAY 100' "$CFG"
        # Enable Chordal Hold for home row mods
        grep -q "CHORDAL_HOLD" "$CFG" || echo "#define CHORDAL_HOLD" >> "$CFG"
        # Bump layer count from 5 to 6 for Dvorak
        sed -i 's/DYNAMIC_KEYMAP_LAYER_COUNT 5/DYNAMIC_KEYMAP_LAYER_COUNT 6/' "$CFG"
    fi

    # 4. Copy the improved keymap directory (OLED, encoders, json, rules, keymap.c)
    local KEYMAP_DIR="$QMK_FIRMWARE_DIR/keyboards/sofle_pico/keymaps/$KEYMAP"
    local IMPROVED_KEYMAP_DIR="$SOFLE_PICO_DIR/qmk/sofle_pico/keymaps/$KEYMAP"
    if [ -d "$IMPROVED_KEYMAP_DIR" ]; then
        mkdir -p "$KEYMAP_DIR"
        cp -r "$IMPROVED_KEYMAP_DIR/"* "$KEYMAP_DIR/"
        echo "  -> Copied custom $KEYMAP keymap directory"
    fi

    echo "  -> Patches applied (bugfix + $DEFINE + features)"

    # Build (distrobox handles qmk venv)
    distrobox-enter -n audiobookshelf-dev -- bash -c "
        set -e
        export PATH=\"\$HOME/.local/bin:\$PATH\"

        if ! command -v qmk &> /dev/null; then
            sudo apt-get update
            DEBIAN_FRONTEND=noninteractive sudo apt-get install -y git python3-pip python3-venv curl build-essential
            python3 -m venv ~/.qmk_venv
            source ~/.qmk_venv/bin/activate
            pip install qmk
            qmk setup -H \"$QMK_FIRMWARE_DIR\" -y
        fi

        if [ -f ~/.qmk_venv/bin/activate ]; then
            source ~/.qmk_venv/bin/activate
        fi

        qmk config user.qmk_home=\"$QMK_FIRMWARE_DIR\"

        cd \"$QMK_FIRMWARE_DIR\"
        make clean
        echo '=== Compiling $HAND HAND firmware ==='
        make sofle_pico:$KEYMAP
    "

    cp "$QMK_FIRMWARE_DIR/sofle_pico_${KEYMAP}.uf2" "$FIRMWARE_OUT/sofle_pico_via_${SUFFIX}.uf2"
    echo "  -> Saved as sofle_pico_via_${SUFFIX}.uf2"
}

mkdir -p "$FIRMWARE_OUT"

build_for_hand "LEFT"
build_for_hand "RIGHT"

echo ""
echo "=== Build Complete! ==="
echo "  dev_tools/firmware/sofle_pico_via_LH.uf2  (flash to LEFT half)"
echo "  dev_tools/firmware/sofle_pico_via_RH.uf2  (flash to RIGHT half)"
echo ""
echo "Each file contains the bugfix + EEPROM handedness. Only 2 flashes needed!"
