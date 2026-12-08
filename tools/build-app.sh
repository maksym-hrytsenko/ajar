#!/bin/sh
# Builds dist/Ajar.app. SIGN_IDENTITY selects the signing identity; the default "-" means ad-hoc.
set -eu
cd "$(dirname "$0")/.."
identity=${SIGN_IDENTITY:--}
app=dist/Ajar.app

swift build -c release --arch arm64 --arch x86_64
products=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources"
cp "$products/Ajar" "$app/Contents/MacOS/"
cp "$products/AjarHelper" "$app/Contents/Helpers/"
cp -R Resources/ "$app/Contents/Resources/"
mv "$app/Contents/Resources/Info.plist" "$app/Contents/"

# The hardened runtime blocks code injection, so other processes cannot borrow the app's identity.
codesign --force --options runtime --identifier com.maksymhrytsenko.ajar.helper --sign "$identity" "$app/Contents/Helpers/AjarHelper"
codesign --force --options runtime --sign "$identity" "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
