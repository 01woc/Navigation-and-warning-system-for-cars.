#!/usr/bin/env bash
# =============================================================================
# setup-splash.sh - Install custom boot splash screen on Raspberry Pi
# Uses fbi (framebuffer imageviewer) - works reliably on Pi 3/4/5
# Usage: ssh pi@ras-car.local 'bash -s' < scripts/setup-splash.sh
# =============================================================================
set -euo pipefail

SPLASH_FILE="/tmp/ras-car-splash.png"
SPLASH_DEST="/opt/ras-car/splash.png"

echo "══════════════════════════════════════════"
echo "  RAS Car - Boot Splash Setup"
echo "══════════════════════════════════════════"
echo ""

# Check splash image was uploaded
if [ ! -f "$SPLASH_FILE" ]; then
  echo "❌ Splash image not found at $SPLASH_FILE"
  echo "   Upload it first via: make boot-splash"
  exit 1
fi

# Install fbi if not present
if ! command -v fbi &> /dev/null; then
  echo "📦 Installing fbi..."
  sudo apt-get update -y
  sudo apt-get install -y fbi
fi

# Copy splash image
echo "🎨 Installing splash image..."
sudo mkdir -p /opt/ras-car
sudo cp "$SPLASH_FILE" "$SPLASH_DEST"

# Create splash systemd service
echo "⚙️  Creating splash service..."
sudo bash -c "cat > /etc/systemd/system/ras-car-splash.service << 'EOF'
[Unit]
Description=RAS Car Boot Splash
DefaultDependencies=no
After=local-fs.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/bin/fbi --noverbose --once --autozoom --device /dev/fb0 /opt/ras-car/splash.png
ExecStop=/usr/bin/killall fbi
StandardInput=tty
TTYPath=/dev/tty1

[Install]
WantedBy=sysinit.target
EOF"

sudo systemctl daemon-reload
sudo systemctl enable ras-car-splash.service

echo ""
echo "══════════════════════════════════════════"
echo "  ✅ Splash screen installed!"
echo "  Reboot to see: sudo reboot"
echo "══════════════════════════════════════════"
