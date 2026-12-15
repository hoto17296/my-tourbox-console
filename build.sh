#!/bin/sh
# Build "dist/My TourBox Console.app". Needs Xcode.
set -eu
cd "$(dirname "$0")"

APP="dist/My TourBox Console.app"

swift build -c release
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/"
cp "$(swift build -c release --show-bin-path)/MyTourBoxConsole" "$APP/Contents/MacOS/"
codesign --force --sign - "$APP"
echo "Built: $APP"
