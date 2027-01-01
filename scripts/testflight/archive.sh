#!/usr/bin/env bash
# Archives the iPhone app without a signing key. Runs code of the requested
# commit, so it runs in a job that holds no credential (testflight.yml, job
# archive).
#
#   scripts/testflight/archive.sh <checkout to build> <.xcarchive to write> <version> <build number>
set -euo pipefail

source=$1 archive=$2 version=$3 build=$4

(cd "$source" && xcodegen generate --quiet)

project=(-project "$source/SetecUI.xcodeproj" -scheme SetecPhone -configuration Release
  -destination 'generic/platform=iOS')

# The export keeps only entitlements that the archive's signature holds, and
# this archive gets none. Without this stop a later entitlement would be missing
# from the TestFlight build without an error.
build_settings=$(xcodebuild "${project[@]}" -showBuildSettings 2>/dev/null)
if ! grep -q 'PRODUCT_BUNDLE_IDENTIFIER = ' <<<"$build_settings"; then
  echo "xcodebuild printed no build settings" >&2
  exit 1
fi
if grep -qE '^ *CODE_SIGN_ENTITLEMENTS = .' <<<"$build_settings"; then
  echo "SetecPhone has an entitlements file, which this script does not sign into the archive yet;" >&2
  echo "tools/testflight/entitlements.py in meltforce/FreeReps does that" >&2
  exit 1
fi

xcodebuild archive -quiet "${project[@]}" -archivePath "$archive" \
  CODE_SIGNING_ALLOWED=NO MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build"

app="$archive/Products/Applications/SetecPhone.app"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

# What App Store Connect would refuse or ask about only after the upload.
plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Info.plist"; }
expect() { # expect <Info.plist key> <value>
  local got
  got=$(plist "$1") || got="nothing"
  if [ "$got" != "$2" ]; then
    echo "$1 is '$got', expected '$2'" >&2
    exit 1
  fi
}
expect CFBundleShortVersionString "$version"
expect CFBundleVersion "$build"
expect CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName AppIcon
expect ITSAppUsesNonExemptEncryption false
if [ ! -f "$app/PrivacyInfo.xcprivacy" ]; then
  echo "the app carries no privacy manifest" >&2
  exit 1
fi
echo "archived $(plist CFBundleIdentifier) $version ($build)"
