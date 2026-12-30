#!/bin/bash
set -eu
cd "$(dirname "$0")"
swift build -c release
stage=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
app="$stage/Localhost.app"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Localhost" "$app/Contents/MacOS/Localhost"
mkdir -p "$app/Contents/Resources"
cp Assets/Localhost.icns "$app/Contents/Resources/Localhost.icns"
ditto "$(swift build -c release --show-bin-path)/Localhost_Localhost.bundle" "$app/Contents/Resources/Localhost_Localhost.bundle"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.eddy.Localhost</string>
<key>CFBundleExecutable</key><string>Localhost</string>
<key>CFBundleIconFile</key><string>Localhost.icns</string>
<key>CFBundleName</key><string>Localhost</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleDevelopmentRegion</key><string>fr</string>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST
codesign --force --sign - "$app"

codesign --verify --strict "$app"
if [ "${1:-}" != "--install" ]; then
  echo "$app"
  exit 0
fi
target=/Applications/Localhost.app
if [ -e "$target" ]; then
  test ! -L "$target"
  test "$(plutil -extract CFBundleIdentifier raw "$target/Contents/Info.plist")" = local.eddy.Localhost
  swift -e 'import Darwin
    guard renamex_np(CommandLine.arguments[1], CommandLine.arguments[2], UInt32(RENAME_SWAP)) == 0
    else { perror("Installation"); exit(EXIT_FAILURE) }' "$app" "$target"
  mv "$app" "$stage/previous-bundle"
else
  mv "$app" "$target"
fi
codesign --verify --strict "$target"
echo "$target"
