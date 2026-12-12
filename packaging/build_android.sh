#!/bin/sh
# Build the Android APK with the release key.
# Run it from anywhere:  GODOT=/path/to/godot sh packaging/build_android.sh
# The key and its password stay in builds/, which git ignores.
# The script writes the key settings into export_presets.cfg for the build,
# then puts the file back as it was, so no password goes into git.

set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

GODOT="${GODOT:-godot}"
PRESET="Android"
OUT="builds/Tawaki-android.apk"
KEYSTORE="builds/tawaki.keystore"
SECRET="builds/keystore.txt"
ALIAS="tawaki"
PACKAGE="com.epicxchip.tawaki"

VERSION=$(sed -n 's/^const VERSION := "\(.*\)"$/\1/p' scripts/app_info.gd)
if [ -z "$VERSION" ]; then
  echo "Cannot read the version from scripts/app_info.gd" >&2
  exit 1
fi
CODE=$(printf '%s' "$VERSION" | awk -F. '{ printf "%d%02d%02d", $1, $2, $3 }')

mkdir -p builds

# --- The key -------------------------------------------------------------
if [ ! -f "$KEYSTORE" ] && [ -f "$SECRET" ]; then
  echo "$SECRET exists but $KEYSTORE is gone. Put the key back, or delete $SECRET to start a new one." >&2
  exit 1
fi
if [ ! -f "$KEYSTORE" ]; then
  KEYTOOL="${KEYTOOL:-$HOME/.local/share/godot/java-sdk-17/bin/keytool}"
  if [ ! -x "$KEYTOOL" ]; then
    KEYTOOL=$(command -v keytool || true)
  fi
  if [ -z "$KEYTOOL" ] || [ ! -x "$KEYTOOL" ]; then
    echo "keytool not found. Install a JDK 17, or set KEYTOOL." >&2
    exit 1
  fi
  PASS=$(head -c 32 /dev/urandom | base64 | tr -d '/+=' | head -c 24)
  printf 'keystore=%s\nalias=%s\npassword=%s\npackage=%s\n' "$KEYSTORE" "$ALIAS" "$PASS" "$PACKAGE" > "$SECRET"
  chmod 600 "$SECRET"
  "$KEYTOOL" -genkeypair -v -keystore "$KEYSTORE" -alias "$ALIAS" \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass "$PASS" -keypass "$PASS" \
    -dname "CN=Tawaki, O=Tawaki, C=US" >/dev/null
  echo "New key: $KEYSTORE"
  echo "The password is in $SECRET. Keep both safe. Lose them and the app cannot update itself."
fi
PASS=$(sed -n 's/^password=//p' "$SECRET")
if [ -z "$PASS" ]; then
  echo "No password in $SECRET" >&2
  exit 1
fi

# --- The export ----------------------------------------------------------
BAK=$(mktemp)
cp export_presets.cfg "$BAK"
trap 'cp "$BAK" export_presets.cfg; rm -f "$BAK"' EXIT INT TERM

awk -v name="$VERSION" -v code="$CODE" -v pkg="$PACKAGE" '
  /^\[preset\.2\.options\]/ {
    print
    print "version/code=" code
    print "version/name=\"" name "\""
    print "package/unique_name=\"" pkg "\""
    print "permissions/internet=true"
    next
  }
  /^(version\/code=|version\/name=|package\/unique_name=|permissions\/internet=)/ { next }
  { print }
' "$BAK" > export_presets.cfg

if ! grep -q "^package/unique_name=\"$PACKAGE\"" export_presets.cfg; then
  echo "No Android preset [preset.2.options] in export_presets.cfg" >&2
  exit 1
fi

# The key goes in by environment variable, so no password is ever in a file
# that git tracks. Godot reads these three names.
echo "Building $OUT for version $VERSION (code $CODE) ..."
GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$ROOT/builds/tawaki.keystore" \
GODOT_ANDROID_KEYSTORE_RELEASE_USER="$ALIAS" \
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$PASS" \
  "$GODOT" --headless --path . --export-release "$PRESET" "$OUT"

if [ ! -f "$OUT" ]; then
  echo "The export made no file." >&2
  exit 1
fi
ls -l "$OUT"
