#!/bin/sh
# Build the Tawaki AppImage. Every release uses this same script.
#
# Use the Godot you want:
#   GODOT=/path/to/godot packaging/build_appimage.sh
#
# The script needs curl. It uses mksquashfs from your system when you have it.
# Without it, the script takes mksquashfs from the appimagetool AppImage.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
GODOT=${GODOT:-godot}
WORK=${WORK:-/tmp/tawaki-appimage}
# Keep the folder outside the project, so the editor does not import it.
APPDIR="$WORK/Tawaki.AppDir"
OUT="$ROOT/builds/Tawaki-linux-x86_64.AppImage"

VERSION=$(sed -n 's/^const VERSION := "\(.*\)"/\1/p' "$ROOT/scripts/app_info.gd")
if [ -z "$VERSION" ]; then
	echo "Could not read the version from scripts/app_info.gd." >&2
	exit 1
fi
echo "Tawaki $VERSION"

mkdir -p "$WORK" "$APPDIR/usr/bin"

# The small start program every AppImage needs.
if [ ! -f "$WORK/runtime-x86_64" ]; then
	echo "Downloading the AppImage runtime..."
	curl -fsSL -o "$WORK/runtime-x86_64" \
		https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64
fi

# The tool that packs the folder into one file.
if command -v mksquashfs >/dev/null 2>&1; then
	MKS=mksquashfs
else
	if [ ! -x "$WORK/mksquashfs" ]; then
		echo "mksquashfs is missing. Taking it from appimagetool..."
		curl -fsSL -o "$WORK/appimagetool" \
			https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage
		chmod +x "$WORK/appimagetool"
		(cd "$WORK" && ./appimagetool --appimage-extract >/dev/null 2>&1)
		cp "$WORK/squashfs-root/usr/bin/mksquashfs" "$WORK/mksquashfs"
		rm -rf "$WORK/squashfs-root"
	fi
	MKS="$WORK/mksquashfs"
fi

# The app itself, with the whole game inside one file.
"$GODOT" --headless --path "$ROOT" --export-release "Linux" "$APPDIR/usr/bin/Tawaki"

cp "$ROOT/packaging/AppRun" "$ROOT/packaging/tawaki.desktop" "$ROOT/packaging/tawaki.png" "$APPDIR/"
ln -sf tawaki.png "$APPDIR/.DirIcon"
chmod +x "$APPDIR/AppRun" "$APPDIR/usr/bin/Tawaki"

rm -f "$WORK/tawaki.squashfs" "$OUT"
"$MKS" "$APPDIR" "$WORK/tawaki.squashfs" -root-owned -noappend -quiet
cat "$WORK/runtime-x86_64" "$WORK/tawaki.squashfs" > "$OUT"
chmod +x "$OUT"

echo "$OUT"
