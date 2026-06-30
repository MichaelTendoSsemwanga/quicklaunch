#!/bin/bash
# Scenario A: free ⌘Space from Spotlight so it opens QuickLaunch instead.
# Reversible with ./spotlight-on.sh
set -e

# 64 = "Show Spotlight search" (⌘Space). Disable it, preserving its parameters.
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 64 \
  '{ enabled = 0; value = { parameters = ( 32, 49, 1048576 ); type = standard; }; }'

# Reload symbolic hotkeys live (may still need one logout for Spotlight to let go).
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u 2>/dev/null || true

echo "✓ Spotlight's ⌘Space disabled. ⌘Space now opens QuickLaunch."
echo "  If Spotlight still appears on ⌘Space, log out and back in once."
echo "  (⌥Space works immediately regardless.)"
