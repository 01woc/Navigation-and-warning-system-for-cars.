#!/usr/bin/env bash
# =============================================================================
# setup-touch.sh - Setup XPT2046 touch controller on Raspberry Pi
# Run via: make setup-touch
# =============================================================================
set -euo pipefail

# Touch GPIO defaults (can be overridden via env vars)
TOUCH_CS="${TOUCH_CS:-1}"
TOUCH_IRQ_PIN="${TOUCH_IRQ_PIN:-17}"
TOUCH_SPEED="${TOUCH_SPEED:-50000}"

echo "══════════════════════════════════════════"
echo "  RAS Car - XPT2046 Touch Setup"
echo "══════════════════════════════════════════"
echo ""
echo "  CS:      SPI0 CE${TOUCH_CS}"
echo "  IRQ pin: GPIO${TOUCH_IRQ_PIN}"
echo "  Speed:   ${TOUCH_SPEED} Hz"
echo ""

# ─── 1. Configure device tree overlay ───────────────────────────────────────
echo "🔧 Configuring touch overlay..."

CONFIG="/boot/firmware/config.txt"
[ ! -f "$CONFIG" ] && CONFIG="/boot/config.txt"

# Remove any existing touch config
sudo sed -i '/# RAS Car - Touch/d' "$CONFIG"
sudo sed -i '/dtoverlay=ads7846/d' "$CONFIG"

# Add XPT2046 overlay (uses ads7846 kernel driver)
sudo tee -a "$CONFIG" > /dev/null <<EOF

# RAS Car - Touch
dtoverlay=ads7846,cs=${TOUCH_CS},penirq=${TOUCH_IRQ_PIN},penirq_pull=2,speed=${TOUCH_SPEED},keep_vref_on=0,swapxy=1,pmax=255,xohms=150,xmin=200,xmax=3900,ymin=200,ymax=3900
EOF

echo "✅ Touch overlay added to config.txt"

# ─── 2. Install calibration tools ───────────────────────────────────────────
echo "📦 Installing touch tools..."
sudo apt-get update -y
sudo apt-get install -y evtest libinput-tools

# ─── 3. Create udev rule for touch permissions ──────────────────────────────
echo "🔧 Setting up touch permissions..."

sudo tee /etc/udev/rules.d/99-touch.rules > /dev/null <<EOF
# XPT2046 touch input - allow access + calibration for landscape
SUBSYSTEM=="input", ATTRS{name}=="ADS7846 Touchscreen", MODE="0666", ENV{LIBINPUT_CALIBRATION_MATRIX}="-1 0 1 0 -1 1"
EOF

sudo udevadm control --reload-rules

# Ensure pi user can access input devices (required for flutter-pi)
sudo usermod -a -G input "$USER" 2>/dev/null || true

echo "✅ Touch permissions configured"

# ─── Done ────────────────────────────────────────────────────────────────────
echo ""
echo "══════════════════════════════════════════"
echo "  ✅ Touch setup complete!"
echo ""
echo "  Wiring (XPT2046 → Raspberry Pi):"
echo "  ┌──────────┬────────────┬────────┐"
echo "  │ Touch Pin│ Pi Pin     │ GPIO   │"
echo "  ├──────────┼────────────┼────────┤"
echo "  │ T_CLK    │ Pin 23     │ GPIO11 │"
echo "  │ T_CS     │ Pin 26     │ GPIO7  │"
echo "  │ T_DIN    │ Pin 19     │ GPIO10 │"
echo "  │ T_DO     │ Pin 21     │ GPIO9  │"
echo "  │ T_IRQ    │ Pin 11     │ GPIO17 │"
echo "  └──────────┴────────────┴────────┘"
echo ""
echo "  Next steps:"
echo "  1. Reboot:  sudo reboot"
echo "  2. Test:    evtest /dev/input/event*"
echo "══════════════════════════════════════════"
