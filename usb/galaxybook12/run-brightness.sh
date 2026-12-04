#!/system/bin/sh
# Launcher for Samsung Galaxy Book 12 OLED DP-AUX brightness/color-profile daemon
G=/postinstall/gbos
BIN="$G/galaxybook12/galaxybook-brightness"
[ -x "$BIN" ] || exit 0

i=0
while [ $i -lt 30 ]; do
  [ -e /dev/drm_dp_aux0 ] && [ -e /sys/class/backlight/intel_backlight/brightness ] && break
  sleep 1
  i=$((i + 1))
done

[ -e /dev/drm_dp_aux0 ] && [ -e /sys/class/backlight/intel_backlight/brightness ] || exit 0
exec "$BIN" watch
