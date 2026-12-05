#!/system/bin/sh
# Boot-completed installer for Samsung Galaxy Book 12 AMOLED color profile switcher
G=/postinstall/gbos
APK="$G/galaxybook12/gb12-colorprofile.apk"
PKG="org.gbos86.gb12color"
TILE="custom(org.gbos86.gb12color/.ColorTileService)"
STAMP="/data/local/tmp/.gb12_color_apk_sha"
QS_MARK="/data/local/tmp/.gb12_color_qs_added"

[ -f "$APK" ] || exit 0

i=0
while [ $i -lt 30 ]; do
  pm path android >/dev/null 2>&1 && break
  sleep 1
  i=$((i + 1))
done
pm path android >/dev/null 2>&1 || exit 0

CUR_SHA=$(sha256sum "$APK" 2>/dev/null | cut -d' ' -f1)
OLD_SHA=$(cat "$STAMP" 2>/dev/null)
if [ -n "$CUR_SHA" ] && [ "$CUR_SHA" != "$OLD_SHA" ]; then
  TMP="/data/local/tmp/gb12-colorprofile.apk"
  cp "$APK" "$TMP" || exit 0
  chmod 0644 "$TMP" 2>/dev/null
  OUT=$(pm install -r "$TMP" 2>&1)
  rm -f "$TMP"
  case "$OUT" in
    *Success*)
      [ -n "$CUR_SHA" ] && echo "$CUR_SHA" > "$STAMP"
      ;;
  esac
fi

for _u in 0 10; do
  [ -d "/data/user_de/$_u" ] || continue
  pm path --user "$_u" "$PKG" >/dev/null 2>&1 || pm install-existing --user "$_u" "$PKG" >/dev/null 2>&1 || true
  pm grant --user "$_u" "$PKG" android.permission.POST_NOTIFICATIONS >/dev/null 2>&1 || true
  appops set --user "$_u" "$PKG" POST_NOTIFICATION allow >/dev/null 2>&1 || true
done

if [ ! -f "$QS_MARK" ]; then
  _j=0
  while [ $_j -lt 15 ]; do
    cmd statusbar check-support >/dev/null 2>&1 && break
    sleep 1
    _j=$((_j + 1))
  done
  TILES=$(settings get --user 10 secure sysui_qs_tiles 2>/dev/null)
  case ",$TILES," in
    *",$TILE,"*) touch "$QS_MARK" 2>/dev/null ;;
    *)
      if cmd statusbar add-tile org.gbos86.gb12color/.ColorTileService >/dev/null 2>&1; then
        touch "$QS_MARK" 2>/dev/null
      fi
      ;;
  esac
fi

exit 0
