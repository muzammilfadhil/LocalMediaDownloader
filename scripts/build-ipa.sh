#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.cargo/bin:$PATH"
command -v xcodegen >/dev/null || { echo "Install XcodeGen: brew install xcodegen"; exit 1; }
xcodegen generate
mkdir -p dist
rm -rf build/ios build/package
xcodebuild -project LocalDownloaderMudil.xcodeproj -scheme LocalDownloaderMudil \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build/ios CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  COMPILER_INDEX_STORE_ENABLE=NO build
app="build/ios/Build/Products/Release-iphoneos/LocalDownloaderMudil.app"
test -f "$app/Info.plist"
mkdir -p build/package/Payload
ditto "$app" build/package/Payload/LocalDownloaderMudil.app
rm -f dist/LocalDownloaderMudil.ipa
(cd build/package && ditto -c -k --keepParent Payload ../../dist/LocalDownloaderMudil.ipa)
unzip -t dist/LocalDownloaderMudil.ipa
echo "Created unsigned dist/LocalDownloaderMudil.ipa (requires signing before installation)."
