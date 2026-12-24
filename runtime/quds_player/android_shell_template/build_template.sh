#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_TOOLS="/opt/android-sdk/build-tools/36.0.0"
ANDROID_JAR="/opt/android-sdk/platforms/android-35/android.jar"
AAPT2="$BUILD_TOOLS/aapt2"
D8="$BUILD_TOOLS/d8"

OUT_APK="$SCRIPT_DIR/../assets/templates/quds_webapk_shell.apk"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

# Generate minimal valid placeholder PNGs (192x192 legacy, 432x432 adaptive fg/bg)
mkdir -p "$TMP_DIR/res/mipmap-xxxhdpi" "$TMP_DIR/res/mipmap-anydpi-v26"
cp "$SCRIPT_DIR/res/mipmap-anydpi-v26/ic_launcher.xml" "$TMP_DIR/res/mipmap-anydpi-v26/ic_launcher.xml"

python3 - "$TMP_DIR/res/mipmap-xxxhdpi" <<'PY'
import os, struct, zlib, sys

out_dir = sys.argv[1]

def write_solid_png(path, w, h, rgba):
    raw = bytearray()
    row = bytes([0]) + bytes(rgba) * w
    for _ in range(h):
        raw.extend(row)
    def chunk(tag, data):
        return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
    ihdr = struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)
    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', ihdr) + chunk(b'IDAT', zlib.compress(bytes(raw), 9)) + chunk(b'IEND', b'')
    with open(path, 'wb') as f:
        f.write(png)

write_solid_png(os.path.join(out_dir, 'ic_launcher.png'), 192, 192, (13, 148, 136, 255))
write_solid_png(os.path.join(out_dir, 'ic_launcher_fg.png'), 432, 432, (255, 255, 255, 255))
write_solid_png(os.path.join(out_dir, 'ic_launcher_bg.png'), 432, 432, (13, 148, 136, 255))
PY

# 1. Compile Java source -> .class -> classes.dex
mkdir -p "$TMP_DIR/classes" "$TMP_DIR/dex"
javac --release 11 -classpath "$ANDROID_JAR" -d "$TMP_DIR/classes" \
    "$SCRIPT_DIR/src/dev/quds/shell/LaunchActivity.java"
"$D8" --min-api 24 --lib "$ANDROID_JAR" --output "$TMP_DIR/dex" \
    "$TMP_DIR/classes/dev/quds/shell/LaunchActivity.class"

# 2. Compile & link Android resources + binary AndroidManifest.xml with aapt2
"$AAPT2" compile --dir "$TMP_DIR/res" -o "$TMP_DIR/compiled_res.zip"
"$AAPT2" link \
    -I "$ANDROID_JAR" \
    --manifest "$SCRIPT_DIR/AndroidManifest.xml" \
    --min-sdk-version 24 \
    --target-sdk-version 35 \
    -o "$TMP_DIR/base.apk" \
    "$TMP_DIR/compiled_res.zip"

# 3. Package classes.dex into the template APK
mkdir -p "$(dirname "$OUT_APK")"
python3 - "$TMP_DIR/base.apk" "$TMP_DIR/dex/classes.dex" "$OUT_APK" <<'PY'
import sys, zipfile
base_apk, dex_path, out_apk = sys.argv[1], sys.argv[2], sys.argv[3]
with zipfile.ZipFile(base_apk, 'r') as zin, zipfile.ZipFile(out_apk, 'w') as zout:
    for item in zin.infolist():
        data = zin.read(item.filename)
        zi = zipfile.ZipInfo(item.filename)
        zi.compress_type = zipfile.ZIP_STORED if item.filename == 'resources.arsc' else zipfile.ZIP_DEFLATED
        zout.writestr(zi, data)
    with open(dex_path, 'rb') as f:
        zi = zipfile.ZipInfo('classes.dex')
        zi.compress_type = zipfile.ZIP_DEFLATED
        zout.writestr(zi, f.read())
PY

echo "Built template APK: $OUT_APK ($(stat -c%s "$OUT_APK") bytes)"
"$AAPT2" dump badging "$OUT_APK"
echo "=== ZIP ENTRIES ==="
unzip -l "$OUT_APK"
