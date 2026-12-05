#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
swift build -c release --product MacMediaPlayer
app=.build/MacMediaPlayer.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/MacMediaPlayer "$app/Contents/MacOS/MacMediaPlayer"
# バージョンは git のタグから決める（v1.3.0 なら 1.3.0、タグのあとのコミットなら 1.3.0-2-gabc1234）。タグがなければ 0.0.0。
version=$(git describe --tags 2>/dev/null || echo 0.0.0)
version=${version#v}
# 開けるのは MP4 だけ。既定のアプリにはならないよう Alternate にしておく。
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>ja</string>
  <key>CFBundleExecutable</key>
  <string>MacMediaPlayer</string>
  <key>CFBundleIdentifier</key>
  <string>local.MacMediaPlayer</string>
  <key>CFBundleName</key>
  <string>MacMediaPlayer</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$version</string>
  <key>LSMinimumSystemVersion</key>
  <string>15.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key>
      <string>MPEG-4 Movie</string>
      <key>CFBundleTypeRole</key>
      <string>Viewer</string>
      <key>LSHandlerRank</key>
      <string>Alternate</string>
      <key>LSItemContentTypes</key>
      <array>
        <string>public.mpeg-4</string>
      </array>
    </dict>
  </array>
</dict>
</plist>
PLIST
echo "$app"
