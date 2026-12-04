#!/system/bin/sh
# Samsung Galaxy Book 12 (SM-W720) IPU3 Camera Bridge Service
# Bridges front (imx241 / imx258 5-0037) and rear (imx258 2-001a) CSI-2 sensors
# to Android's USB Camera HAL via v4l2loopback (/dev/video64, /dev/video65).
G=/postinstall/gbos
BIN="$G/galaxybook12/ipu3-loopback"
KMOD="$G/kmod/v4l2loopback.ko"
SURFACE="$G/surface"

[ -x "$BIN" ] && [ -f "$KMOD" ] && [ -e /dev/media0 ] || exit 0

echo "=== Starting Galaxy Book 12 Camera Bridge ($(date)) ==="

# Clean up any stale bind-mounts
for d in /sys/devices/virtual/video4linux/video64 /sys/devices/virtual/video4linux/video65; do
  grep -q " $d " /proc/mounts 2>/dev/null && umount -l "$d" 2>/dev/null
done

# Load v4l2loopback for front (64) and rear (65) at 1280x720
if [ ! -e /dev/video64 ] || [ ! -e /dev/video65 ]; then
  rmmod v4l2loopback 2>/dev/null || true
  insmod "$KMOD" video_nr=64,65 card_label="GalaxyBook12 Front,GalaxyBook12 Rear" \
    exclusive_caps=1,1 min_width=1280 max_width=1280 min_height=720 max_height=720 || {
    echo "ERROR: v4l2loopback insmod failed"
    exit 1
  }
fi

chmod 666 /dev/video* /dev/media* /dev/v4l-subdev* 2>/dev/null
chown cameraserver:camera /dev/video* /dev/media* /dev/v4l-subdev* 2>/dev/null
chcon u:object_r:video_device:s0 /dev/video* /dev/media* /dev/v4l-subdev* 2>/dev/null

setup_fake_uvc() {
  _nr=$1
  _prod=$2
  _desc=$3
  _real="/sys/devices/virtual/video4linux/video$_nr"
  _fake="/data/local/tmp/fake_sys_gb12_$_nr"
  [ -d "$_real" ] && [ -f "$_desc" ] || return 1

  mkdir -p "$_fake/usb_dev/intf/video4linux/video$_nr" 2>/dev/null
  cp -f "$_desc" "$_fake/descriptors" 2>/dev/null
  chmod 644 "$_fake/descriptors" 2>/dev/null
  ln -sf ../descriptors "$_fake/usb_dev/descriptors" 2>/dev/null
  ln -sf ../../descriptors "$_fake/usb_dev/intf/descriptors" 2>/dev/null

  cat > "$_fake/usb_dev/intf/uevent" <<EOF
DRIVER=uvcvideo
PRODUCT=$_prod
TYPE=239/2/1
INTERFACE=14/1/0
MODALIAS=usb:v0408p4052d0100dcEFdsc02dp01ic0Eisc01ip00in00
EOF
  for attr in "$_real"/*; do
    [ -f "$attr" ] && cp -f "$attr" "$_fake/usb_dev/intf/video4linux/video$_nr/" 2>/dev/null
  done
  rm -f "$_fake/usb_dev/intf/video4linux/video$_nr/device" 2>/dev/null
  ln -sf "$_fake/usb_dev/intf" "$_fake/usb_dev/intf/video4linux/video$_nr/device" 2>/dev/null
  chmod -R 755 "$_fake" 2>/dev/null
  chmod 644 "$_fake/descriptors" "$_fake/usb_dev/intf/uevent" 2>/dev/null
  mount -o bind "$_fake/usb_dev/intf/video4linux/video$_nr" "$_real" 2>/dev/null
}

FRONT_DESC="$SURFACE/latitude_fake_uvc_desc-1280x720.bin"
REAR_DESC="$SURFACE/latitude_rear_fake_uvc_desc-1280x720.bin"
[ -f "$FRONT_DESC" ] || FRONT_DESC="$SURFACE/fake_uvc_desc.bin"
[ -f "$REAR_DESC" ] || REAR_DESC="$SURFACE/fake_uvc_desc.bin"

setup_fake_uvc 64 "408/4052/100" "$FRONT_DESC"
setup_fake_uvc 65 "408/4053/100" "$REAR_DESC"

# Launch front & rear bridges (on-demand streaming via v4l2loopback CID_READERS)
# Keep this script in the foreground so Android init does not SIGKILL the process group on exit.
PID_FRONT=""
PID_REAR=""

start_front() {
  "$BIN" --media /dev/media0 --sensor "imx258 5-0037" --csi2 "ipu3-csi2 1" --cio2 "ipu3-cio2 1" \
    --video /dev/video1 --width 2592 --height 1944 --out /dev/video64 --out-width 1280 --out-height 720 \
    > /data/local/tmp/ipu3-front.log 2>&1 &
  PID_FRONT=$!
}

start_rear() {
  "$BIN" --media /dev/media0 --sensor "imx258 2-001a" --csi2 "ipu3-csi2 0" --cio2 "ipu3-cio2 0" \
    --video /dev/video0 --width 1048 --height 780 --out /dev/video65 --out-width 1280 --out-height 720 \
    > /data/local/tmp/ipu3-rear.log 2>&1 &
  PID_REAR=$!
}

trap 'kill "$PID_FRONT" "$PID_REAR" 2>/dev/null; exit 0' TERM INT

killall ipu3-loopback 2>/dev/null || true
start_front
start_rear

sleep 1
killall -9 android.hardware.camera.provider-usb-service.android-desktop 2>/dev/null
killall -9 cameraserver 2>/dev/null
echo "=== Galaxy Book 12 Camera Bridge initialized (front=$PID_FRONT rear=$PID_REAR) ==="

while true; do
  if [ -z "$PID_FRONT" ] || ! kill -0 "$PID_FRONT" 2>/dev/null; then
    echo "Restarting front ipu3-loopback..."
    start_front
  fi
  if [ -z "$PID_REAR" ] || ! kill -0 "$PID_REAR" 2>/dev/null; then
    echo "Restarting rear ipu3-loopback..."
    start_rear
  fi
  sleep 5
done
