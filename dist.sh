#!/bin/bash
# Build a Universal, ad-hoc signed macOS disk image. Not notarized.
# Usage: ./dist.sh [output-directory]
set -euo pipefail

cd "$(dirname "$0")"
root="$PWD"
out="${1:-$root/dist}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp/}/thors-dist.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
args=()
if [[ -n "${THORS_PACKAGE_CACHE:-}" ]]; then
  args+=(-clonedSourcePackagesDirPath "$THORS_PACKAGE_CACHE" -disableAutomaticPackageResolution -skipPackageUpdates)
fi

echo "==> Build Universal Release"
xcodebuild -project Thor.xcodeproj -scheme Thor -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$work/build" \
  CODE_SIGN_IDENTITY="-" DEVELOPMENT_TEAM="" \
  ENABLE_DEBUG_DYLIB=NO ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  ${args[@]+"${args[@]}"} build

app="$work/build/Build/Products/Release/Thors.app"
helper="$app/Contents/Library/LoginItems/LaunchAtLoginHelper.app"
test -d "$app"
test -d "$helper"
/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
dmg="$out/Thors-${version}-universal.dmg"
if [[ -e "$dmg" || -e "$dmg.sha256" ]]; then
  echo "Refusing to overwrite existing release artifacts: $dmg" >&2
  exit 1
fi

# Retain license with the application, and re-sign nested helper and outer app.
cp "$root/LICENSE" "$app/Contents/Resources/LICENSE.txt"
codesign --force --sign - --options runtime "$helper"
codesign --force --sign - --options runtime "$app"
codesign --verify --deep --strict "$app"
for executable in "$app/Contents/MacOS/Thors" "$helper/Contents/MacOS/LaunchAtLoginHelper"; do
  archs="$(lipo -archs "$executable")"
  echo "$(basename "$executable"): $archs"
  case " $archs " in *" arm64 "*) ;; *) echo "Missing arm64" >&2; exit 1 ;; esac
  case " $archs " in *" x86_64 "*) ;; *) echo "Missing x86_64" >&2; exit 1 ;; esac
done

mkdir "$work/staging"
ditto "$app" "$work/staging/Thors.app"
ln -s /Applications "$work/staging/Applications"
cp "$root/LICENSE" "$work/staging/LICENSE.txt"
hdiutil create -volname Thors -srcfolder "$work/staging" -format UDZO "$work/Thors.dmg"
hdiutil verify "$work/Thors.dmg"
mv "$work/Thors.dmg" "$dmg"
(cd "$out" && shasum -a 256 "$(basename "$dmg")" > "$(basename "$dmg").sha256")
echo "Created: $dmg"
echo "This community build is ad-hoc signed, not Developer ID-signed or notarized."
