# Changes Made for gbOS86 (2026-12-01 – 2026-12-05)

- **Upstream source**: [francescomosca/galaxybook12-w720-linux-drivers](https://github.com/francescomosca/galaxybook12-w720-linux-drivers)
- **License**: GNU General Public License v2 (see [LICENSE](LICENSE))

In accordance with GNU GPL v2 §2(a), the following source files in this tree were modified between `2026-12-01` and `2026-12-05` to adapt the drivers for `gbOS86` (`android17-6.18` kernel and Android/initramfs userspace):

1. `cameras/bridge-mod/ipu-bridge.c` (`2026-12-03`):
   - Updated allocation helpers for Linux 6.18 `kzalloc` / `struct_size` API compatibility.
2. `cameras/int3472-mod/discrete.c` (`2026-12-03`):
   - Adapted `INT3472_GPIO_TYPE_DOVDD` handling for Linux 6.18 `intel_skl_int3472`.
3. `screen/src/main.c` (`2026-12-01` – `2026-12-05`):
   - Removed `libudev` dependency and replaced `fcntl(..., F_NOTIFY, ...)` (`dnotify`) with sysfs polling on `/sys/class/backlight/intel_backlight/brightness` (50 ms while screen on, 200 ms while screen off) for Android compatibility and lower standby wakeups.
   - Added live hot-switching of AMOLED hardware color profiles (`0`–`6`) via `readLatestColorProfile()` (watching Device-Protected app storage and `/data/misc/gbos/gb12_color_profile`) and `applyColorProfileOnly()`.
4. `audio/src/alc298_init.c` (`2026-12-01` – `2026-12-03`):
   - Added explicit initialization of `Node 0x02` (DAC output amplifier gain `0x7f`) and unmuting of `Node 0x17`.

The compiled kernel modules (`.ko`) and static userspace binaries (`alc298_init`, `galaxybook-brightness`) built from this modified tree, along with the runtime helper scripts and Quick Settings color app (`run-audio.sh`, `run-brightness.sh`, `install-color-app.sh`, `gb12-colorprofile.apk`, `galaxybook12-camera.sh`, `ipu3-loopback`, `android.hardware.sensors@2.1-trogdor-subhal.so`), are stored in [../usb/galaxybook12/](../usb/galaxybook12/).
