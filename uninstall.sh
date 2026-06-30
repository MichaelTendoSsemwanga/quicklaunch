#!/bin/bash
# Stop QuickLaunch and remove its login item. Leaves the built app in place.
PLIST="$HOME/Library/LaunchAgents/com.local.quicklaunch.plist"
launchctl unload "$PLIST" 2>/dev/null || true
rm -f "$PLIST"
pkill -f QuickLaunch 2>/dev/null || true
echo "✓ QuickLaunch stopped and removed from login items."
echo "  If you disabled Spotlight's ⌘Space, run ./spotlight-on.sh to restore it."
