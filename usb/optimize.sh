#!/system/bin/sh
# GBOS System, Performance, RAM and CPU Optimization
# Configured for PC hardware running gbOS86

sleep 4

# ==============================================================================
# 1. HARDWARE & CPU PERFORMANCE / POWER BALANCE
# ==============================================================================
IS_GB12=0
if grep -qi 'SAMSUNG' /sys/class/dmi/id/sys_vendor 2>/dev/null; then
    case "$(cat /sys/class/dmi/id/product_name 2>/dev/null)" in
        *Galaxy*Book*12*|*GalaxyBook12*|*SM-W72*) IS_GB12=1 ;;
    esac
fi

# Force performance governor/EPP only during software rendering; on Galaxy Book 12 allow
# responsive single-core turbo bursts (90% cap + HWP dynamic boost + balance_performance),
# and on other battery laptops let Intel HWP scale down at idle with balance_power.
if [ "$(getprop ro.gbos.software_rendering)" = 1 ]; then
    for g in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
        echo performance > "$g" 2>/dev/null
    done
    for g in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
        echo performance > "$g" 2>/dev/null
    done
elif [ "$IS_GB12" = 1 ]; then
    [ -w /sys/devices/system/cpu/intel_pstate/no_turbo ] && echo 0 > /sys/devices/system/cpu/intel_pstate/no_turbo 2>/dev/null
    [ -w /sys/devices/system/cpu/intel_pstate/hwp_dynamic_boost ] && echo 1 > /sys/devices/system/cpu/intel_pstate/hwp_dynamic_boost 2>/dev/null
    [ -w /sys/devices/system/cpu/intel_pstate/max_perf_pct ] && echo 90 > /sys/devices/system/cpu/intel_pstate/max_perf_pct 2>/dev/null
    for g in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
        echo balance_performance > "$g" 2>/dev/null
    done
elif ls /sys/class/power_supply/BAT* >/dev/null 2>&1; then
    for g in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
        echo balance_power > "$g" 2>/dev/null
    done
fi

# Enable HDA audio codec runtime power saving when idle, except on Samsung Galaxy Book 12
# where D3 wipes ALC298's external I2C smart amplifiers and resets Node 0x02/0x1a.
if [ "$IS_GB12" = 1 ]; then
    [ -w /sys/module/snd_hda_intel/parameters/power_save ] && echo 0 > /sys/module/snd_hda_intel/parameters/power_save 2>/dev/null
    [ -w /sys/bus/pci/devices/0000:00:1f.3/power/control ] && echo on > /sys/bus/pci/devices/0000:00:1f.3/power/control 2>/dev/null
elif [ -w /sys/module/snd_hda_intel/parameters/power_save ]; then
    echo 1 > /sys/module/snd_hda_intel/parameters/power_save 2>/dev/null
fi

# On Galaxy Book 12 without DEBUG_LOGS=1, stop the 5 s global sync loops (gbos_sync + stage0 sync)
# which otherwise issue SSD CACHE FLUSH barriers every 5 s and cause periodic 100-150 ms UI stalls.
if [ "$IS_GB12" = 1 ]; then
    GB12_DEBUG_LOGS=0
    if [ -f /postinstall/gbos/gbos.cfg ] &&
       tr -d '\r' < /postinstall/gbos/gbos.cfg 2>/dev/null | grep -Eq '^[[:space:]]*DEBUG_LOGS="?1"?([[:space:]]*(#.*)?)?$'; then
        GB12_DEBUG_LOGS=1
    fi
    if [ "$GB12_DEBUG_LOGS" != 1 ]; then
        stop gbos_sync 2>/dev/null
        _gb12_sleep=$(ps -eo pid,ppid,args 2>/dev/null | awk '$3 == "busybox" && $4 == "sleep" && $5 == "5" && $2 != 1 { print $1 ":" $2; exit }')
        if [ -n "$_gb12_sleep" ]; then
            _gb12_slp_pid=${_gb12_sleep%%:*}
            _gb12_sub_pid=${_gb12_sleep#*:}
            _gb12_sub_cmd=$(ps -eo pid,args 2>/dev/null | awk -v p="$_gb12_sub_pid" '$1 == p { $1=""; sub(/^[[:space:]]+/, ""); print; exit }')
            case "$_gb12_sub_cmd" in
                "busybox sh /init"*)
                    kill -TERM "$_gb12_sub_pid" "$_gb12_slp_pid" 2>/dev/null
                    ;;
            esac
        fi
    fi
fi

# Ensure all cpusets are valid for the actual online CPU count (e.g. 0-3 on a 4-thread CPU)
# Google's powerhint assumes 8 cores (4-7) which fails with EINVAL and starves background tasks
NUM_CPUS=$(nproc 2>/dev/null || echo 4)
VALID_CPUS="0-$((NUM_CPUS - 1))"
for cs in /dev/cpuset/*/cpus /dev/cpuset/cpus; do
    echo "$VALID_CPUS" > "$cs" 2>/dev/null
done
setprop vendor.sys_tuner.disable_cpuset_config true

# Stop OEM proprietary touchpad inhibitor if it is spinning in a 1-second busy loop
stop touchpad-inhibitor 2>/dev/null

# Suppress drmhwc 60 FPS gamma log spam and libperfmgr 8-core cpuset warning spam
setprop log.tag.drmhwc WARN
setprop persist.log.tag.drmhwc WARN
setprop log.tag.libperfmgr E
setprop persist.log.tag.libperfmgr E

TOTAL_MEM_KB=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null)
[ -n "$TOTAL_MEM_KB" ] || TOTAL_MEM_KB=8000000

# ==============================================================================
# 2. DISABLE WINDOW BLURS & STREAMLINE ANIMATIONS
# ==============================================================================
# On software rendering or <=4 GB RAM devices, disable window blurs to reduce compositor load.
if [ "$(getprop ro.gbos.software_rendering)" = 1 ]; then
    settings put global disable_window_blurs 1 2>/dev/null
    cmd window disable-blur 1 2>/dev/null
    setprop persist.sys.sf.disable_blurs 1 2>/dev/null
    settings put global window_animation_scale 0 2>/dev/null
    settings put global transition_animation_scale 0 2>/dev/null
    settings put global animator_duration_scale 0 2>/dev/null
elif [ "$TOTAL_MEM_KB" -le 4800000 ]; then
    settings put global disable_window_blurs 1 2>/dev/null
    cmd window disable-blur 1 2>/dev/null
    setprop persist.sys.sf.disable_blurs 1 2>/dev/null
elif [ "$(getprop persist.gbos.anim_restored)" != 1 ]; then
    # One-time repair for installs that already got the values above written into /data by the 2026-11-04 builds.
    settings put global disable_window_blurs 0 2>/dev/null
    cmd window disable-blur 0 2>/dev/null
    setprop persist.sys.sf.disable_blurs 0 2>/dev/null
    settings put global window_animation_scale 1 2>/dev/null
    settings put global transition_animation_scale 1 2>/dev/null
    settings put global animator_duration_scale 1 2>/dev/null
    setprop persist.gbos.anim_restored 1 2>/dev/null
fi
if [ "$IS_GB12" = 1 ]; then
    # DesktopToFullscreenTaskAnimator & EnterDesktopTaskAnimator use ValueAnimator,
    # which obeys animator_duration_scale rather than transition_animation_scale.
    settings put global window_animation_scale 0 2>/dev/null
    settings put global transition_animation_scale 0 2>/dev/null
    settings put global animator_duration_scale 0 2>/dev/null
fi

# ==============================================================================
# 3. SWAP / ZRAM TUNING (RAM-only zram on <=4 GB devices; disabled on 8+ GB)
# ==============================================================================
swapoff -a 2>/dev/null
if [ -e /sys/block/zram0/reset ]; then
    echo 1 > /sys/block/zram0/reset 2>/dev/null
fi
rm -rf /data/per_boot/zram_swap /data/vendor/swap 2>/dev/null

if [ "$TOTAL_MEM_KB" -le 4800000 ] && [ -e /dev/block/zram0 ]; then
    echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null
    echo 2147483648 > /sys/block/zram0/disksize 2>/dev/null
    if mkswap /dev/block/zram0 >/dev/null 2>&1 && swapon /dev/block/zram0 >/dev/null 2>&1; then
        sysctl -w vm.swappiness=100 2>/dev/null
        sysctl -w vm.page-cluster=0 2>/dev/null
    fi
else
    sysctl -w vm.swappiness=0 2>/dev/null
fi
sysctl -w vm.dirty_background_ratio=5 2>/dev/null
sysctl -w vm.dirty_ratio=10 2>/dev/null
sysctl -w vm.vfs_cache_pressure=100 2>/dev/null

# ==============================================================================
# 4. OPTIMIZE HEADLESS USER 0 (Frees 2.5 - 3.0 GB of RAM)
# User 0 is headless (system only); User 10 is the interactive human user.
# Disable duplicate client apps & Google services in User 0 ONLY.
# User 10 remains 100% untouched so the user can run all apps normally.
# NOT com.android.vending: Play Store in user 10 binds its MultiUserCoordinatorService in user 0 before every download, and with
# the user-0 copy disabled every update and "system services" update stayed "Pending" (HANDOFF.md 2026-11-17).
# ==============================================================================
# Installs that ran this script from 2026-11-04 on keep the user-0 disable in /data, so undo it (no-op when already enabled).
pm enable --user 0 com.android.vending >/dev/null 2>&1
USER0_BLOAT="
com.google.android.apps.messaging
com.google.android.apps.photos
com.google.android.youtube
com.google.android.keep
com.google.android.apps.recorder
com.google.android.apps.bard
com.google.android.retaildemo
com.google.android.federatedcompute
com.google.android.ondevicepersonalization.services
com.google.android.aicore
com.google.android.marvin.talkback
com.google.android.googlequicksearchbox
com.android.chrome
"
for pkg in $USER0_BLOAT; do
    am force-stop --user 0 "$pkg" 2>/dev/null
    pm disable-user --user 0 "$pkg" 2>/dev/null
done

# ==============================================================================
# 5. DISABLE GLOBAL SYSTEM BLOATWARE & TELEMETRY (For All Users)
# Things that serve zero purpose on a laptop PC (retail demo, telemetry trackers)
# ==============================================================================
GLOBAL_BLOAT="
com.google.android.retaildemo
com.google.android.federatedcompute
com.google.android.ondevicepersonalization.services
com.google.android.snapshotservice
com.android.simappdialog
com.android.emergency
com.android.eyedropper
"
for pkg in $GLOBAL_BLOAT; do
    am force-stop "$pkg" 2>/dev/null
    pm disable-user --user 10 "$pkg" 2>/dev/null
done

# ==============================================================================
# 6. SUPPORT USER BACKGROUND PROCESSES & MULTITASKING (User 10)
# ==============================================================================
if [ "$TOTAL_MEM_KB" -le 4800000 ]; then
    setprop persist.sys.max_cached_processes 20
    setprop ro.sys.fw.bg_apps_limit 20
else
    setprop persist.sys.max_cached_processes 64
    setprop ro.sys.fw.bg_apps_limit 64
fi
setprop sys.use_fifo_ui 1

pm grant --user 10 com.google.ambient.streaming android.permission.ACCESS_LOCAL_NETWORK 2>/dev/null

sync
