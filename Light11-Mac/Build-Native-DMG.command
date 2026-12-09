#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -s)" == Darwin ]] || { echo 'Run on macOS.'; exit 1; }
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
/usr/bin/ditto Light11.app "$work/Light11.app"
chmod +x "$work/Light11.app/Contents/MacOS/Light11" "$work/Light11.app/Contents/Resources/Kit/makeusb.command" "$work/Light11.app/Contents/Resources/Kit/Embed-Light11.sh" "$work/Light11.app/Contents/Resources/Check-USB.sh"
ln -s /Applications "$work/Applications"
output="$HOME/Desktop/Light11-v0.10.6-native.dmg"
/usr/bin/hdiutil create -srcfolder "$work" -volname Light11 -format UDZO -fs HFS+ "$output"
echo "Created $output"
