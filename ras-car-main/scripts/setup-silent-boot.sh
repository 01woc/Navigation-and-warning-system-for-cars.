#!/usr/bin/env bash
# =============================================================================
# setup-silent-boot.sh - Configure Pi to boot silently straight into app
# Usage: ssh pi@ras-car.local 'bash -s' < scripts/setup-silent-boot.sh
# =============================================================================
set -euo pipefail

echo "══════════════════════════════════════════"
echo "  RAS Car - Silent Boot Setup"
echo "══════════════════════════════════════════"
echo ""

CMDLINE="/boot/firmware/cmdline.txt"
CONFIG="/boot/firmware/config.txt"

# Fallback for older Pi OS
[ ! -f "$CMDLINE" ] && CMDLINE="/boot/cmdline.txt"
[ ! -f "$CONFIG" ] && CONFIG="/boot/config.txt"

# ── 1. Kernel: silent boot (NO consoleblank!) ──
echo "⚙️  Configuring kernel for silent boot..."
# Clean all previous options first
sudo sed -i 's/ quiet//g; s/ splash//g; s/ loglevel=[0-9]//g; s/ logo.nologo//g; s/ vt.global_cursor_default=[0-9]//g; s/ plymouth.ignore-serial-consoles//g; s/ consoleblank=[0-9]*//g' "$CMDLINE"
# Add clean options (NO consoleblank - it kills the framebuffer!)
sudo sed -i 's/$/ quiet loglevel=0 logo.nologo vt.global_cursor_default=0/' "$CMDLINE"
echo "   ✅ Updated cmdline.txt"

# ── 2. Config: disable rainbow + boot delay ──
echo "⚙️  Disabling rainbow screen..."
if ! grep -q "disable_splash" "$CONFIG"; then
  sudo bash -c "cat >> $CONFIG << EOF

# RAS Car - Silent boot
disable_splash=1
boot_delay=0
EOF"
  echo "   ✅ Added to config.txt"
else
  echo "   ⏭️  Already configured"
fi

# ── 3. Disable console on tty1 ──
echo "⚙️  Hiding console login..."
sudo systemctl mask getty@tty1.service 2>/dev/null || true
echo "   ✅ getty@tty1 masked"

# ── 4. Hide login messages ──
touch ~/.hushlogin
echo "   ✅ .hushlogin created"

# ── 5. Cleanup old broken services ──
for svc in blank-screen.service; do
  if [ -f /etc/systemd/system/$svc ]; then
    sudo systemctl disable $svc 2>/dev/null || true
    sudo rm -f /etc/systemd/system/$svc
    echo "   ✅ Removed old $svc"
  fi
done
sudo systemctl daemon-reload

echo ""
echo "══════════════════════════════════════════"
echo "  ✅ Silent boot configured!"
echo ""
echo "  Boot flow: Power on → Splash → App"
echo "  Reboot to apply: sudo reboot"
echo ""
echo "  To revert: make boot-revert"
echo "══════════════════════════════════════════"
