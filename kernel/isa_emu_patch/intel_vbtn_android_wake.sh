#!/bin/sh
# Keep KEY_POWER evdev delivery and hold a brief wakeup window when waking
# from s2idle on Android. Without this, intel-vbtn swallows KEY_POWER in
# wakeup_mode, leaving PowerManagerService asleep after kernel resume.
set -e
F=${1:-/build/src/drivers/platform/x86/intel/vbtn.c}
[ -f "$F" ] || { echo "missing $F" >&2; exit 1; }
grep -q 'pm_wakeup_dev_event(&device->dev, 2000, true)' "$F" && { echo "intel_vbtn_android_wake: already applied"; exit 0; }
python3 - "$F" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()

anchor_fresh = """\tif (priv->wakeup_mode) {
\t\tpm_wakeup_hard_event(&device->dev);

\t\t/*
\t\t * Skip reporting an evdev event for button wake events,
\t\t * mirroring how the drivers/acpi/button.c code skips this too.
\t\t */
\t\tif (ke->type == KE_KEY)
\t\t\treturn;
\t}"""

anchor_prev = """\tif (priv->wakeup_mode) {
\t\tpm_wakeup_hard_event(&device->dev);

\t\t/*
\t\t * Skip reporting an evdev event for button wake events,
\t\t * mirroring how the drivers/acpi/button.c code skips this too.
\t\t */
\t\t/* Android s2idle needs KEY_POWER delivered to wake the screen. */
\t\tif (ke->type == KE_KEY && ke->keycode != KEY_POWER)
\t\t\treturn;
\t}"""

repl = """\tif (priv->wakeup_mode) {
\t\tif (ke->type == KE_KEY && ke->keycode == KEY_POWER) {
\t\t\t/* Android s2idle needs KEY_POWER delivered + a brief wakeup hold. */
\t\t\tpm_wakeup_dev_event(&device->dev, 2000, true);
\t\t} else {
\t\t\tpm_wakeup_hard_event(&device->dev);

\t\t\t/*
\t\t\t * Skip reporting an evdev event for button wake events,
\t\t\t * mirroring how the drivers/acpi/button.c code skips this too.
\t\t\t */
\t\t\tif (ke->type == KE_KEY)
\t\t\t\treturn;
\t\t}
\t}"""

if anchor_fresh in s:
    s = s.replace(anchor_fresh, repl, 1)
elif anchor_prev in s:
    s = s.replace(anchor_prev, repl, 1)
else:
    raise AssertionError("missing wakeup_mode block in vbtn.c")

open(p, "w").write(s)
print("intel_vbtn_android_wake: applied")
PY
