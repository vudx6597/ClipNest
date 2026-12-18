#!/bin/bash
set -eu
cd "$(dirname "$0")"
D=ClipNest.app/Contents
mkdir -p "$D/MacOS" "$D/Resources" .build
cat > "$D/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ClipNest</string>
<key>CFBundleIdentifier</key><string>local.daovu.ClipNest</string>
<key>CFBundleName</key><string>ClipNest</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.9.2</string>
<key>CFBundleVersion</key><string>21</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>CFBundleIconFile</key><string>ClipNest</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
archs=("$@")
if [ "$#" -eq 0 ]; then archs=("$(uname -m)"); fi
bins=()
for arch in "${archs[@]}"; do
  case "$arch" in arm64|x86_64) ;; *) echo "Expected arm64 or x86_64"; exit 2 ;; esac
  target="$arch-apple-macosx13.0"
  clang -target "$target" -Os -c Input.c -o ".build/Input-$arch.o"
  swiftc -target "$target" -Osize -module-cache-path .build/modules -import-objc-header Input.h \
    main.swift Preferences.swift Glass.swift Share.swift Archive.swift Shortcuts.swift Translations.swift \
    ".build/Input-$arch.o" -framework Carbon -o ".build/ClipNest-$arch"
  bins+=(".build/ClipNest-$arch")
done
lipo -create "${bins[@]}" -output "$D/MacOS/ClipNest"
if test Icon.swift -nt "$D/Resources/ClipNest.icns"; then
 swift -module-cache-path .build/modules Icon.swift
 iconutil -c icns .build/ClipNest.iconset -o "$D/Resources/ClipNest.icns"
fi
# A stable identity keeps the Accessibility grant (direct paste) across rebuilds; ad hoc changes every build.
identity="${CLIPNEST_SIGN_IDENTITY:-}"
if [ -z "$identity" ] && security find-identity -p codesigning 2>/dev/null | grep -q '"ClipNest Local Signing"'; then
  identity="ClipNest Local Signing"
fi
codesign --force --sign "${identity:--}" ClipNest.app
codesign --verify --strict ClipNest.app
echo "signed with: ${identity:-ad hoc}"
