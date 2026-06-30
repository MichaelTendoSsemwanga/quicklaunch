#!/bin/bash
set -e
cd "$(dirname "$0")"
APP="QuickLaunch.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/Info.plist"
swiftc -O main.swift -framework Carbon -o "$APP/Contents/MacOS/QuickLaunch"
echo "built $APP"
