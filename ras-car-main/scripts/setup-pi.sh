#!/usr/bin/env bash
# =============================================================================
# setup-pi.sh - Install flutter-pi dependencies on Raspberry Pi
# Run via: make setup  (or: ssh pi@ras-car.local 'bash -s' < scripts/setup-pi.sh)
# =============================================================================
set -euo pipefail

echo "══════════════════════════════════════════"
echo "  RAS Car - Raspberry Pi Setup"
echo "══════════════════════════════════════════"
echo ""

# Update system
echo "📦 Updating system packages..."
sudo apt-get update -y
sudo apt-get upgrade -y

# Install flutter-pi dependencies
echo "📦 Installing flutter-pi dependencies..."
sudo apt-get install -y \
  git \
  cmake \
  libgl1-mesa-dev \
  libgles2-mesa-dev \
  libegl1-mesa-dev \
  libdrm-dev \
  libgbm-dev \
  ttf-mscorefonts-installer \
  fontconfig \
  libsystemd-dev \
  libinput-dev \
  libudev-dev \
  libxkbcommon-dev

# Build and install flutter-pi
if [ ! -d "$HOME/flutter-pi" ]; then
  echo "📦 Cloning flutter-pi..."
  git clone --depth 1 https://github.com/ardera/flutter-pi.git "$HOME/flutter-pi"
fi

echo "🔨 Building flutter-pi..."
cd "$HOME/flutter-pi"
git pull
mkdir -p build && cd build
cmake ..
make -j$(nproc)
sudo make install

# Setup permissions
echo "🔧 Setting up permissions..."
sudo usermod -a -G render "$USER" 2>/dev/null || true

# Create app directory
mkdir -p "$HOME/ras-car"

# Setup console autologin (optional)
echo ""
echo "══════════════════════════════════════════"
echo "  ✅ Setup complete!"
echo ""
echo "  Recommended next steps:"
echo "  1. sudo raspi-config → Boot to Console"
echo "  2. sudo raspi-config → GPU Memory → 64"
echo "  3. Reboot: sudo reboot"
echo "══════════════════════════════════════════"
