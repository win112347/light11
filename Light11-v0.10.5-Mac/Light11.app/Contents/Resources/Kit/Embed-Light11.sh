#!/bin/bash
# Called with a readonly source image, a new output WIM, and a private staged payload.
set -euo pipefail
[[ $# == 3 ]] || { echo "Usage: Embed-Light11.sh SOURCE OUTPUT STAGE" >&2; exit 2; }
source_image="$1"
output="$2"
stage="$3"
[[ -f "$source_image" && ! -e "$output" ]] || { echo 'Missing input or output already exists.' >&2; exit 2; }
for f in Apply-Lite.ps1 Apply-Lite.cmd autounattend.xml SetupComplete.cmd Local-Account.cmd Update-Mode.cmd Light11-Welcome.ps1; do
  [[ -f "$stage/$f" ]] || { echo "Missing stage file: $f" >&2; exit 2; }
done
# Exact English Home edition. Fail instead of silently choosing Pro or an unknown index.
wimlib-imagex export "$source_image" 'Windows 11 Home' "$output" --compress=LZX
# A full copy of the payload is embedded inside Windows rather than relying on $OEM$.
wimlib-imagex update "$output" 1 <<WIMCOMMANDS
add "$stage" "/Windows/Setup/Scripts/LiteGaming"
add "$stage/autounattend.xml" "/Windows/Panther/Unattend/Unattend.xml"
add "$stage/SetupComplete.cmd" "/Windows/Setup/Scripts/SetupComplete.cmd"
WIMCOMMANDS
# Read the files back from the resulting WIM; verify content before publishing.
for f in Apply-Lite.ps1 Apply-Lite.cmd autounattend.xml SetupComplete.cmd Local-Account.cmd Update-Mode.cmd Light11-Welcome.ps1; do
  wimlib-imagex extract "$output" 1 "/Windows/Setup/Scripts/LiteGaming/$f" --to-stdout | cmp "$stage/$f" -
done
wimlib-imagex extract "$output" 1 '/Windows/Panther/Unattend/Unattend.xml' --to-stdout | cmp "$stage/autounattend.xml" -
wimlib-imagex extract "$output" 1 '/Windows/Setup/Scripts/SetupComplete.cmd' --to-stdout | cmp "$stage/SetupComplete.cmd" -
echo 'Embedded installation payload verified byte-for-byte.'
