#!/bin/sh
# flutter-pi-tft: Launch flutter-pi on the TFT DRM card
# Dynamically finds panel-mipi-dbi card and passes its FD via --drm-fd

TFT_CARD=""
for uevent in /sys/class/drm/card*/device/uevent; do
  if grep -q "panel-mipi-dbi" "$uevent" 2>/dev/null; then
    TFT_CARD=$(basename "$(dirname "$(dirname "$uevent")")")
    break
  fi
done

if [ -z "$TFT_CARD" ]; then
  echo "WARNING: TFT card not found, using card0"
  TFT_CARD="card0"
fi

echo "Starting flutter-pi on /dev/dri/$TFT_CARD"

# Open DRM device on fd 3 and pass to flutter-pi
exec 3<>/dev/dri/$TFT_CARD
exec /usr/local/bin/flutter-pi --drm-fd 3 "$@"
