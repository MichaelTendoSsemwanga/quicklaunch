#!/bin/bash
# Build QuickLaunch and register it to start at login (per-user LaunchAgent).
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

echo "› building…"
./build.sh

PLIST="$HOME/Library/LaunchAgents/com.local.quicklaunch.plist"
BIN="$DIR/QuickLaunch.app/Contents/MacOS/QuickLaunch"

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.local.quicklaunch</string>
    <key>ProgramArguments</key>
    <array>
        <string>$BIN</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <false/>
</dict>
</plist>
EOF

launchctl unload "$PLIST" 2>/dev/null || true
launchctl load "$PLIST"

echo "✓ installed. QuickLaunch starts at login and is running now."
echo "  Press ⌥Space (Option+Space) to open it."
echo "  Want ⌘Space instead? Run ./spotlight-off.sh (see README, Scenario A)."
