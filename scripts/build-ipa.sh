#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
for file in project.yml Sources/TendiesStudioApp.swift Sources/StudioMath.swift Tests/main.swift; do
  [[ -f "$file" ]] || { echo "Missing project file: $file" >&2; exit 1; }
done
command -v xcodebuild >/dev/null || { echo 'Xcode on macOS is required.' >&2; exit 1; }
command -v xcodegen >/dev/null || brew install xcodegen
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
xcrun swiftc Sources/StudioMath.swift Tests/main.swift -o "$scratch/geometry-tests"
"$scratch/geometry-tests"
xcodegen generate --spec project.yml
xcodebuild -project TendiesStudio.xcodeproj -scheme TendiesStudio \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$scratch/Build" CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= build
app="$scratch/Build/Build/Products/Release-iphoneos/TendiesStudio.app"
test -f "$app/Info.plist"
test -f "$app/TendiesStudio"
mkdir -p "$scratch/Payload" dist
ditto "$app" "$scratch/Payload/TendiesStudio.app"
(cd "$scratch" && /usr/bin/zip -qry TendiesStudio-unsigned.ipa Payload)
/usr/bin/unzip -tq "$scratch/TendiesStudio-unsigned.ipa"
/usr/bin/unzip -Z1 "$scratch/TendiesStudio-unsigned.ipa" > "$scratch/entries.txt"
grep -Fxq 'Payload/TendiesStudio.app/Info.plist' "$scratch/entries.txt"
grep -Fxq 'Payload/TendiesStudio.app/TendiesStudio' "$scratch/entries.txt"
mv -f "$scratch/TendiesStudio-unsigned.ipa" dist/TendiesStudio-unsigned.ipa
echo 'Created dist/TendiesStudio-unsigned.ipa'
