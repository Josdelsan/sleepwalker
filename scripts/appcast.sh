#!/bin/sh
# Writes dist/appcast.xml for the DMG built by package.sh, signed with the EdDSA private key read from stdin.
# usage: scripts/appcast.sh <owner/repo> < private-key
set -eu
cd "$(dirname "$0")/.."

repo=$1
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Packaging/Info.plist)

# generate_appcast describes every archive in the folder, so give it only this one.
rm -rf dist/appcast
mkdir dist/appcast
cp "dist/Sleepwalker-$version.dmg" dist/appcast/
.build/artifacts/sparkle/Sparkle/bin/generate_appcast --ed-key-file - \
    --download-url-prefix "https://github.com/$repo/releases/download/v$version/" \
    --link "https://github.com/$repo/releases/tag/v$version" \
    -o "$PWD/dist/appcast.xml" dist/appcast
rm -rf dist/appcast
grep -q 'sparkle:edSignature' dist/appcast.xml || { echo "appcast.xml has no signature" >&2; exit 1; }
