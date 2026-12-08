#!/bin/sh
# Builds dist/Sleepwalker.app (ad-hoc signed, not notarized) and dist/Sleepwalker-<version>.dmg.
set -eu
cd "$(dirname "$0")/.."

version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Packaging/Info.plist)
app=dist/Sleepwalker.app

swift build -c release --product SleepwalkerApp
bin=$(swift build -c release --show-bin-path)

rm -rf dist
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp Packaging/Info.plist "$app/Contents/"
cp Packaging/AppIcon.icns "$app/Contents/Resources/"
cp "$bin/SleepwalkerApp" "$app/Contents/MacOS/Sleepwalker"
# Sparkle compares CFBundleVersion, so it always follows the version that names the release.
/usr/libexec/PlistBuddy -c "Set CFBundleVersion $version" "$app/Contents/Info.plist"

ditto "$bin/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
cp .build/artifacts/sparkle/Sparkle/LICENSE "$app/Contents/Resources/Sparkle-LICENSE.txt"

# Inside out: Sparkle's helpers, then the framework, then the app.
fw=$app/Contents/Frameworks/Sparkle.framework
for item in "$fw/Versions/B/XPCServices/"*.xpc "$fw/Versions/B/Autoupdate" "$fw/Versions/B/Updater.app" "$fw"; do
    codesign --force --sign - --preserve-metadata=entitlements "$item"
done
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

# The disk image holds the app and a shortcut to drag it into.
mkdir dist/dmg
ditto "$app" dist/dmg/Sleepwalker.app
ln -s /Applications dist/dmg/Applications
hdiutil create -quiet -volname Sleepwalker -srcfolder dist/dmg -format UDZO "dist/Sleepwalker-$version.dmg"
rm -rf dist/dmg

echo "dist/Sleepwalker-$version.dmg"
