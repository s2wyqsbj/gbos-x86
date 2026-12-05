#!/system/bin/sh
# Supervisor for Samsung Galaxy Book 12 ALC298 smart amplifiers.
# Disables HDA runtime power saving (D3 wipes the I2C smart amp registers)
# and re-runs alc298_init after every s2idle suspend/resume cycle.
G=/postinstall/gbos
BIN="$G/galaxybook12/alc298_init"
[ -x "$BIN" ] || exit 0

SUSPEND_STAT=/sys/power/suspend_stats/success
HDA_POWER_SAVE=/sys/module/snd_hda_intel/parameters/power_save
HDA_PCI_CTRL=/sys/bus/pci/devices/0000:00:1f.3/power/control

gb12_audio_apply() {
  [ -w "$HDA_POWER_SAVE" ] && echo 0 > "$HDA_POWER_SAVE" 2>/dev/null || :
  [ -w "$HDA_PCI_CTRL" ] && echo on > "$HDA_PCI_CTRL" 2>/dev/null || :
  "$BIN" >/dev/null 2>&1 || :
}

gb12_audio_apply
LAST_SUSPEND=$(cat "$SUSPEND_STAT" 2>/dev/null)

while true; do
  sleep 2
  CUR_SUSPEND=$(cat "$SUSPEND_STAT" 2>/dev/null)
  if [ -n "$CUR_SUSPEND" ] && [ "$CUR_SUSPEND" != "$LAST_SUSPEND" ]; then
    LAST_SUSPEND="$CUR_SUSPEND"
    sleep 1
    gb12_audio_apply
  fi
done
