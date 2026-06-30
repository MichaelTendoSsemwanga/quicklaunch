#!/bin/bash
# Restore Spotlight's ⌘Space (undo Scenario A).
set -e

defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 64 \
  '{ enabled = 1; value = { parameters = ( 32, 49, 1048576 ); type = standard; }; }'

/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u 2>/dev/null || true

echo "✓ Spotlight's ⌘Space restored. Use ⌥Space for QuickLaunch."
echo "  A logout/login may be needed for Spotlight to reclaim ⌘Space."
