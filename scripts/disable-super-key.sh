#!/usr/bin/env bash
# Disable Super/Windows keys for kiosk session (best-effort).
set -euo pipefail

if command -v xmodmap &>/dev/null; then
    xmodmap -e "keycode 133 = NoSymbol" 2>/dev/null || true
    xmodmap -e "keycode 134 = NoSymbol" 2>/dev/null || true
    xmodmap -e "keycode 206 = NoSymbol" 2>/dev/null || true
fi

if command -v setxkbmap &>/dev/null; then
    setxkbmap -option altwin:meta_alt 2>/dev/null || true
fi
