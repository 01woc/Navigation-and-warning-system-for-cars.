#!/usr/bin/env bash
# =============================================================================
# deploy.sh - Deploy Flutter app to Raspberry Pi
# Usage: ./scripts/deploy.sh [--run]
# =============================================================================
set -euo pipefail

# Load .env if exists
if [ -f .env ]; then
  source .env
fi

PI_HOST="${PI_HOST:-ras-car.local}"
PI_USER="${PI_USER:-pi}"
PI_APP_DIR="${PI_APP_DIR:-/home/${PI_USER}/ras-car}"
BUILD_DIR="build/flutter_assets"
RUN_AFTER="${1:-}"

echo "══════════════════════════════════════════"
echo "  RAS Car - Deploy"
echo "══════════════════════════════════════════"
echo ""
echo "  Target: ${PI_USER}@${PI_HOST}:${PI_APP_DIR}"
echo ""

# Check build exists
if [ ! -d "$BUILD_DIR" ]; then
  echo "❌ Build directory not found: $BUILD_DIR"
  echo "   Run 'make build' first."
  exit 1
fi

# Check Pi is reachable
echo "📡 Checking connection to ${PI_HOST}..."
if ! ping -c 1 -W 3 "$PI_HOST" > /dev/null 2>&1; then
  echo "❌ Cannot reach ${PI_HOST}"
  echo "   Make sure your Pi is on and connected to the network."
  exit 1
fi
echo "✅ ${PI_HOST} is reachable"
echo ""

# Create remote directory
echo "📁 Ensuring remote directory exists..."
ssh "${PI_USER}@${PI_HOST}" "mkdir -p ${PI_APP_DIR}"

# Stop existing instance
echo "⏹️  Stopping existing flutter-pi instance..."
ssh "${PI_USER}@${PI_HOST}" "pkill -f flutter-pi 2>/dev/null || true"

# Deploy via rsync
echo "🚀 Syncing files..."
rsync -avz --delete --info=progress2 \
  "${BUILD_DIR}/" \
  "${PI_USER}@${PI_HOST}:${PI_APP_DIR}/"

echo ""
echo "✅ Deploy complete!"

# Run if --run flag is passed
if [ "$RUN_AFTER" = "--run" ]; then
  echo ""
  echo "▶️  Starting flutter-pi..."
  ssh -t "${PI_USER}@${PI_HOST}" "flutter-pi --release ${PI_APP_DIR}"
fi
