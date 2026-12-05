#!/bin/sh
# Build usb/galaxybook12/gb12-colorprofile.apk from gb12-color-app/ (no Gradle/deps).
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/.." && pwd)
OUT=$ROOT/build/gb12-color-app
APK=${APK_OUT:-$ROOT/usb/galaxybook12/gb12-colorprofile.apk}

JAR=${ANDROID_JAR:-/usr/lib/android-sdk/platforms/android-23/android.jar}
AAPT2=${AAPT2:-/usr/bin/aapt2}
DX=${DX:-/usr/bin/dalvik-exchange}
ZIPALIGN=${ZIPALIGN:-/usr/bin/zipalign}
APKSIGNER=${APKSIGNER:-/usr/bin/apksigner}

JAVAC=${JAVAC:-}
if [ -z "$JAVAC" ]; then
  if command -v javac >/dev/null 2>&1; then
    JAVAC=$(command -v javac)
  elif [ -x "/mnt/c/Program Files/Java/jdk-17/bin/javac.exe" ]; then
    JAVAC="/mnt/c/Program Files/Java/jdk-17/bin/javac.exe"
  fi
fi

KEYTOOL=${KEYTOOL:-}
if [ -z "$KEYTOOL" ]; then
  if command -v keytool >/dev/null 2>&1; then
    KEYTOOL=$(command -v keytool)
  elif [ -x "/mnt/c/Program Files/Java/jdk-17/bin/keytool.exe" ]; then
    KEYTOOL="/mnt/c/Program Files/Java/jdk-17/bin/keytool.exe"
  fi
fi

for f in "$JAR" "$AAPT2" "$DX" "$ZIPALIGN" "$APKSIGNER" "$JAVAC" "$KEYTOOL"; do
  [ -e "$f" ] || { echo "missing tool/jar: $f" >&2; exit 1; }
done

to_tool_path() {
  case "$1" in
    *.exe) wslpath -w "$2" ;;
    *) echo "$2" ;;
  esac
}

rm -rf "$OUT"
mkdir -p "$OUT/classes" "$OUT/stubclasses" "$OUT/dex" "$OUT/gen"

echo "== aapt2 compile"
"$AAPT2" compile --dir "$HERE/res" -o "$OUT/res.zip"

echo "== aapt2 link"
"$AAPT2" link -o "$OUT/base.apk" -I "$JAR" "$OUT/res.zip" \
  --manifest "$HERE/AndroidManifest.xml" \
  --java "$OUT/gen" \
  --min-sdk-version 30 \
  --target-sdk-version 35 \
  --version-code 4 \
  --version-name 1.3

JAR_ARG=$(to_tool_path "$JAVAC" "$JAR")
STUB_OUT_ARG=$(to_tool_path "$JAVAC" "$OUT/stubclasses")
CLS_OUT_ARG=$(to_tool_path "$JAVAC" "$OUT/classes")
STUB_SRCS=""
for s in $(find "$HERE/stubs" -name '*.java' | sort); do
  STUB_SRCS="$STUB_SRCS $(to_tool_path "$JAVAC" "$s")"
done
APP_SRCS=""
for s in $(find "$HERE/src" "$OUT/gen" -name '*.java' | sort); do
  APP_SRCS="$APP_SRCS $(to_tool_path "$JAVAC" "$s")"
done

echo "== javac (stubs + app)"
# shellcheck disable=SC2086
"$JAVAC" -encoding UTF-8 -source 1.8 -target 1.8 -Xlint:-options \
  -bootclasspath "$JAR_ARG" -d "$STUB_OUT_ARG" $STUB_SRCS
# shellcheck disable=SC2086
"$JAVAC" -encoding UTF-8 -source 1.8 -target 1.8 -Xlint:-options \
  -bootclasspath "$JAR_ARG" -classpath "$STUB_OUT_ARG" -d "$CLS_OUT_ARG" $APP_SRCS

echo "== dx"
"$DX" --dex --output="$OUT/dex/classes.dex" "$OUT/classes"

python3 -I - "$OUT/base.apk" "$OUT/dex/classes.dex" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], 'a', zipfile.ZIP_DEFLATED) as z:
    z.write(sys.argv[2], 'classes.dex')
PY

"$ZIPALIGN" -p -f 4 "$OUT/base.apk" "$OUT/aligned.apk"

KS=${GB12_COLOR_KEYSTORE:-$ROOT/build/gb12-color-keystore.p12}
PASS=${GB12_COLOR_KEYSTORE_PASS:-gbos86-gb12-color}
if [ ! -f "$KS" ]; then
  "$KEYTOOL" -genkeypair -keystore "$(to_tool_path "$KEYTOOL" "$KS")" \
    -storetype PKCS12 -storepass "$PASS" -alias gb12color \
    -keyalg RSA -keysize 3072 -validity 10000 -dname "CN=gbOS86 GB12 Color" >/dev/null
fi

echo "== apksigner"
"$APKSIGNER" sign --ks "$KS" --ks-pass "pass:$PASS" --ks-key-alias gb12color \
  --v4-signing-enabled false --out "$APK" "$OUT/aligned.apk"
"$APKSIGNER" verify --print-certs "$APK" | head -n 3
echo "built $APK ($(stat -c %s "$APK") bytes)"
