#!/bin/zsh
# Builds build/Kertik.app for this Mac's architecture. Needs only the Command Line Tools.
set -e
cd "$(dirname "$0")"
app=build/Kertik.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -module-name Kertik Sources/Kertik/*.swift -o "$app/Contents/MacOS/Kertik"
# The system perl that loads this runs as arm64e on Apple silicon.
clang -dynamiclib -fobjc-arc -O2 -Wall -arch x86_64 -arch arm64e -mmacosx-version-min=14.0 -framework Foundation -framework ImageIO -framework CoreGraphics \
    -F/System/Library/PrivateFrameworks -framework MediaRemote Sources/NowPlayingHelper.m -o "$app/Contents/Resources/nowplaying.dylib"
"$app/Contents/MacOS/Kertik" --self-check
cp Info.plist "$app/Contents/"
codesign --force --sign - "$app"
echo "$PWD/$app"
