#!/usr/bin/env bash
# =============================================================================
# setup-tft.sh - Install ILI9488 3.5" TFT via panel-mipi-dbi (DRM, RGB666)
# Run via: make setup-tft
# =============================================================================
set -euo pipefail

TFT_DC_PIN="${TFT_DC_PIN:-24}"
TFT_RESET_PIN="${TFT_RESET_PIN:-25}"

echo "══════════════════════════════════════════"
echo "  RAS Car - ILI9488 TFT Display Setup"
echo "  (panel-mipi-dbi + RGB666)"
echo "══════════════════════════════════════════"
echo ""
echo "  DC pin:    GPIO${TFT_DC_PIN}"
echo "  RESET pin: GPIO${TFT_RESET_PIN}"
echo ""

# ─── 1. Enable SPI ──────────────────────────────────────────────────────────
echo "📦 Enabling SPI..."
sudo raspi-config nonint do_spi 0

# ─── 2. Install mipi-dbi-cmd tool ───────────────────────────────────────────
echo "📦 Installing mipi-dbi-cmd..."
if [ ! -f /usr/local/bin/mipi-dbi-cmd ]; then
  sudo wget -q -O /usr/local/bin/mipi-dbi-cmd \
    https://raw.githubusercontent.com/notro/panel-mipi-dbi/main/mipi-dbi-cmd
  sudo chmod +x /usr/local/bin/mipi-dbi-cmd
  echo "  ✅ Downloaded"
else
  echo "  ✅ Already installed"
fi

# ─── 3. Create ILI9488 firmware (18-bit RGB666) ─────────────────────────────
echo "📦 Building ILI9488 firmware..."
cat > /tmp/ili9488-init.txt <<'FWEOF'
command 0x01
delay 150
command 0x11
delay 120
command 0x3A 0x66
command 0x36 0x20
command 0xC0 0x10 0x10
command 0xC1 0x41
command 0xC5 0x00 0x22 0x80
command 0xB0 0x00
command 0xB1 0xB0 0x11
command 0xB4 0x02
command 0xB6 0x02 0x02
command 0xE9 0x00
command 0xF7 0xA9 0x51 0x2C 0x82
command 0xE0 0x00 0x03 0x09 0x08 0x16 0x0A 0x3F 0x78 0x4C 0x09 0x0A 0x08 0x16 0x1A 0x0F
command 0xE1 0x00 0x16 0x19 0x03 0x0F 0x05 0x32 0x45 0x46 0x04 0x0E 0x0D 0x35 0x37 0x0F
command 0x29
FWEOF
mipi-dbi-cmd /tmp/panel.bin /tmp/ili9488-init.txt
sudo cp /tmp/panel.bin /lib/firmware/panel.bin
echo "  ✅ Firmware installed"

# ─── 4. Build custom DT overlay (stock + RGB666 format) ─────────────────────
echo "📦 Building custom DT overlay with RGB666..."
dtc -I dtb -O dts -o /tmp/mipi-stock.dts /boot/overlays/mipi-dbi-spi.dtbo 2>/dev/null

# Inject format property after first height-mm (in panel@0 node only)
# Uses 0,/pattern/ to match only the FIRST occurrence
sed -i '0,/height-mm/{/height-mm/a\\t\t\t\t\t\tformat = "b6x2g6x2r6x2";
}' /tmp/mipi-stock.dts

# Verify: must have exactly 1 injection
FMT_COUNT=$(grep -c 'b6x2g6x2r6x2' /tmp/mipi-stock.dts)
if [ "$FMT_COUNT" = "1" ]; then
  echo "  ✅ RGB666 format injected"
elif [ "$FMT_COUNT" -gt 1 ]; then
  echo "  ⚠️  Multiple format injections ($FMT_COUNT), cleaning..."
  # Keep only the first, remove the rest
  sed -i '0,/b6x2g6x2r6x2/{n}; /b6x2g6x2r6x2/d' /tmp/mipi-stock.dts
  echo "  ✅ Cleaned to 1 injection"
else
  echo "  ❌ Failed to inject format. Overlay may not support RGB666."
fi

dtc -@ -I dts -O dtb -o /tmp/ili9488.dtbo /tmp/mipi-stock.dts 2>/dev/null
sudo cp /tmp/ili9488.dtbo /boot/overlays/ili9488.dtbo
echo "  ✅ Overlay installed: /boot/overlays/ili9488.dtbo"

# ─── 5. Configure /boot/firmware/config.txt ─────────────────────────────────
echo "🔧 Configuring boot config..."
CONFIG="/boot/firmware/config.txt"
[ ! -f "$CONFIG" ] && CONFIG="/boot/config.txt"

# Remove old TFT config
sudo sed -i '/# RAS Car - TFT Display/d' "$CONFIG"
sudo sed -i '/dtoverlay=mipi-dbi-spi/d' "$CONFIG"
sudo sed -i '/dtoverlay=ili9488/d' "$CONFIG"
sudo sed -i '/dtoverlay=fbcp-ili9341/d' "$CONFIG"
sudo sed -i '/^hdmi_group=2$/d' "$CONFIG"
sudo sed -i '/^hdmi_mode=87$/d' "$CONFIG"
sudo sed -i '/^hdmi_cvt=480 320/d' "$CONFIG"
sudo sed -i '/^hdmi_force_hotplug=1$/d' "$CONFIG"
sudo sed -i '/^dtparam=width=480,height=320$/d' "$CONFIG"
sudo sed -i '/^dtparam=dc-gpio=.*reset-gpio=/d' "$CONFIG"
sudo sed -i '/^dtparam=speed=/d' "$CONFIG"

# Ensure SPI is on
grep -q "^dtparam=spi=on" "$CONFIG" || echo "dtparam=spi=on" | sudo tee -a "$CONFIG" > /dev/null

# Append new config
sudo tee -a "$CONFIG" > /dev/null <<EOF

# RAS Car - TFT Display (ILI9488 RGB666 via panel-mipi-dbi)
dtoverlay=ili9488
dtparam=width=480,height=320
dtparam=dc-gpio=${TFT_DC_PIN},reset-gpio=${TFT_RESET_PIN}
dtparam=speed=48000000
EOF
echo "  ✅ Boot config updated"

# ─── 6. Enable console on TFT (boot log) ────────────────────────────────────
echo "📺 Enabling boot console on TFT..."
CMDLINE="/boot/firmware/cmdline.txt"
[ ! -f "$CMDLINE" ] && CMDLINE="/boot/cmdline.txt"
if ! grep -q 'fbcon=map:1' "$CMDLINE"; then
  sudo sed -i 's/$/ fbcon=map:1/' "$CMDLINE"
  echo "  ✅ Boot console enabled (fbcon=map:1)"
else
  echo "  ✅ Already enabled"
fi

# ─── 6. Cleanup old fbcp-ili9341 ────────────────────────────────────────────
echo "🧹 Cleaning up legacy drivers..."
sudo systemctl stop fbcp-ili9341.service 2>/dev/null || true
sudo systemctl disable fbcp-ili9341.service 2>/dev/null || true
sudo rm -f /etc/systemd/system/fbcp-ili9341.service
sudo systemctl daemon-reload 2>/dev/null || true
echo "  ✅ Legacy drivers cleaned"

# ─── 7. Add /opt/vc/lib to ldconfig (if exists) ─────────────────────────────
if [ -d /opt/vc/lib ] && ! /sbin/ldconfig -p 2>/dev/null | grep -q vchiq; then
  echo "/opt/vc/lib" | sudo tee /etc/ld.so.conf.d/vc.conf > /dev/null
  sudo /sbin/ldconfig 2>/dev/null || true
fi

# ─── Done ────────────────────────────────────────────────────────────────────
echo ""
echo "══════════════════════════════════════════"
echo "  ✅ ILI9488 TFT setup complete!"
echo ""
echo "  Driver:  panel-mipi-dbi (DRM)"
echo "  Color:   RGB666 (18-bit, full color)"
echo "  Pins:    DC=GPIO${TFT_DC_PIN}, RESET=GPIO${TFT_RESET_PIN}"
echo ""
echo "  Wiring:"
echo "  ┌──────────┬────────────┬────────┐"
echo "  │ TFT Pin  │ Pi Pin     │ GPIO   │"
echo "  ├──────────┼────────────┼────────┤"
echo "  │ VCC      │ Pin 2 (5V) │ —      │"
echo "  │ GND      │ Pin 6      │ —      │"
echo "  │ CS       │ Pin 24     │ GPIO8  │"
echo "  │ RESET    │ Pin 22     │ GPIO25 │"
echo "  │ DC/RS    │ Pin 18     │ GPIO24 │"
echo "  │ MOSI     │ Pin 19     │ GPIO10 │"
echo "  │ SCK      │ Pin 23     │ GPIO11 │"
echo "  │ LED      │ Pin 1(3.3V)│ —      │"
echo "  └──────────┴────────────┴────────┘"
echo ""
echo "  Next: sudo reboot"
echo "══════════════════════════════════════════"
