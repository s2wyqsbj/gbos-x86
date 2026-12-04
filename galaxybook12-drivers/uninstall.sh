#!/usr/bin/env bash
# Master uninstallation script for Samsung Galaxy Book 12 (SM-W720) Linux Drivers
# Safely uninstalls all hardware components and restores clean system state.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=========================================================="
echo " Samsung Galaxy Book 12 (SM-W720) - Driver Uninstaller"
echo "=========================================================="
echo ""

# Ensure sudo credentials
sudo -v

echo ">>> [1/5] Uninstalling Cameras..."
if [ -f "${SCRIPT_DIR}/cameras/uninstall.sh" ]; then
    (cd "${SCRIPT_DIR}/cameras" && ./uninstall.sh)
fi
echo ""

echo ">>> [2/5] Uninstalling Ambient Light Sensor..."
if [ -f "${SCRIPT_DIR}/light-sensor/uninstall.sh" ]; then
    (cd "${SCRIPT_DIR}/light-sensor" && ./uninstall.sh)
fi
echo ""

echo ">>> [3/5] Uninstalling Accelerometer..."
if [ -f "${SCRIPT_DIR}/accel-sensor/uninstall.sh" ]; then
    (cd "${SCRIPT_DIR}/accel-sensor" && ./uninstall.sh)
fi
echo ""

echo ">>> [4/5] Uninstalling Audio (ALC298 Initializer)..."
if [ -f "${SCRIPT_DIR}/audio/uninstall.sh" ]; then
    (cd "${SCRIPT_DIR}/audio" && ./uninstall.sh)
fi
echo ""

echo ">>> [5/5] Uninstalling Screen (OLED Brightness & Profiles)..."
if [ -f "${SCRIPT_DIR}/screen/uninstall.sh" ]; then
    (cd "${SCRIPT_DIR}/screen" && ./uninstall.sh)
fi
echo ""

echo "=========================================================="
echo " ALL GALAXY BOOK 12 DRIVERS UNINSTALLED SUCCESSFULLY."
echo " System services and DKMS modules have been cleanly removed."
echo "=========================================================="
