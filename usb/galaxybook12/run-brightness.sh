#!/system/bin/sh
# Launcher for Samsung Galaxy Book 12 OLED DP-AUX brightness/color-profile daemon
G=/postinstall/gbos
BIN="$G/galaxybook12/galaxybook-brightness"
[ -x "$BIN" ] || exit 0

PROF=3
if [ -f "$G/gbos.cfg" ]; then
  _p=$(tr -d '\r"' < "$G/gbos.cfg" 2>/dev/null | sed -n 's/^[[:space:]]*GB12_COLOR_PROFILE=\([0-6]\)[[:space:]]*\(#.*\)\?$/\1/p' | tail -n 1)
  [ -n "$_p" ] && PROF=$_p
fi

i=0
while [ $i -lt 30 ]; do
  [ -e /dev/drm_dp_aux0 ] && [ -e /sys/class/backlight/intel_backlight/brightness ] && break
  sleep 1
  i=$((i + 1))
done

[ -e /dev/drm_dp_aux0 ] && [ -e /sys/class/backlight/intel_backlight/brightness ] || exit 0
exec "$BIN" watch "$PROF"
