#!/bin/sh
# Builds dist/Sleepwalker.app (ad-hoc signed, not notarized) and dist/Sleepwalker-<version>.dmg.
set -eu
cd "$(dirname "$0")/.."

version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Packaging/Info.plist)
app=dist/Sleepwalker.app

swift build -c release --product SleepwalkerApp
binary="$(swift build -c release --show-bin-path)/SleepwalkerApp"

rm -rf dist
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Packaging/Info.plist "$app/Contents/"
cp Packaging/AppIcon.icns "$app/Contents/Resources/"
cp "$binary" "$app/Contents/MacOS/Sleepwalker"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

# The disk image holds the app and a shortcut to drag it into.
mkdir dist/dmg
cp -R "$app" dist/dmg/
ln -s /Applications dist/dmg/Applications
hdiutil create -quiet -volname Sleepwalker -srcfolder dist/dmg -format UDZO "dist/Sleepwalker-$version.dmg"
rm -rf dist/dmg

echo "dist/Sleepwalker-$version.dmg"
