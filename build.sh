#!/bin/bash
# Собирает «Распаковщик RAR.app» в папке build/.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Распаковщик RAR.app"
PB=/usr/libexec/PlistBuddy

rm -rf build
mkdir -p build

echo "• rarx (C + системная libarchive)"
clang -O2 -Wall -Wextra -arch arm64 -arch x86_64 -mmacosx-version-min=12.0 \
  -o build/rarx src/rarx.c -larchive

echo "• приложение (AppleScript)"
osacompile -o "$APP" src/main.applescript
RES="$APP/Contents/Resources"
cp build/rarx src/extract.sh "$RES/"
chmod 755 "$RES/rarx" "$RES/extract.sh"

echo "• значок"
swiftc -O src/make_icon.swift -o build/make_icon
build/make_icon build/icon_1024.png
mkdir build/AppIcon.iconset
for sz in 16 32 128 256 512; do
  sips -z $sz $sz build/icon_1024.png --out "build/AppIcon.iconset/icon_${sz}x${sz}.png" >/dev/null
  d=$((sz * 2))
  sips -z $d $d build/icon_1024.png --out "build/AppIcon.iconset/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$RES/AppIcon.icns"
rm -f "$RES/Assets.car" "$RES/droplet.icns" "$RES/applet.icns"

echo "• Info.plist"
P="$APP/Contents/Info.plist"
$PB -c "Delete :CFBundleIconName" "$P" 2>/dev/null || true
$PB -c "Delete :CFBundleIconFile" "$P" 2>/dev/null || true
$PB -c "Add :CFBundleIconFile string AppIcon" "$P"
$PB -c "Delete :CFBundleIdentifier" "$P" 2>/dev/null || true
$PB -c "Add :CFBundleIdentifier string local.rar-unpacker" "$P"
plutil -replace CFBundleDocumentTypes -json '[
  {"CFBundleTypeName": "Архив RAR", "CFBundleTypeRole": "Viewer", "LSHandlerRank": "Default",
   "LSItemContentTypes": ["com.rarlab.rar-archive"]},
  {"CFBundleTypeName": "Другие архивы", "CFBundleTypeRole": "Viewer", "LSHandlerRank": "Alternate",
   "LSItemContentTypes": ["public.archive"]},
  {"CFBundleTypeName": "Тома архивов (.r00 и др.)", "CFBundleTypeRole": "Viewer", "LSHandlerRank": "None",
   "LSItemContentTypes": ["public.data"]}
]' "$P"
plutil -replace UTImportedTypeDeclarations -json '[
  {"UTTypeIdentifier": "com.rarlab.rar-archive", "UTTypeDescription": "RAR archive",
   "UTTypeConformsTo": ["public.data", "public.archive"],
   "UTTypeTagSpecification": {"public.filename-extension": ["rar"],
                              "public.mime-type": ["application/vnd.rar", "application/x-rar-compressed"]}}
]' "$P"
plutil -lint "$P" >/dev/null

echo "• подпись (ad-hoc)"
codesign --force --sign - "$RES/rarx"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"

echo "Готово: $APP"
