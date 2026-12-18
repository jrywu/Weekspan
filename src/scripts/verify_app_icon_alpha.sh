#!/bin/sh
# Purpose: fail the app build when either required 1024 px icon has alpha or the wrong dimensions.
# Usage: src/scripts/verify_app_icon_alpha.sh [asset-directory]
set -eu

icon_dir="${1:-$(dirname "$0")/../Weekspan/Assets.xcassets/AppIcon.appiconset}"
for name in appicon-1024.png appicon-1024-tinted.png; do
    icon="$icon_dir/$name"
    metadata="$(sips -g hasAlpha -g pixelWidth -g pixelHeight "$icon")"
    printf '%s\n' "$metadata"
    printf '%s\n' "$metadata" | grep -q 'hasAlpha: no'
    printf '%s\n' "$metadata" | grep -q 'pixelWidth: 1024'
    printf '%s\n' "$metadata" | grep -q 'pixelHeight: 1024'
done
