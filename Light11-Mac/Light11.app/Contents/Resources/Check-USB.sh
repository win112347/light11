#!/bin/bash
set -eu
v="$1"
fail(){ echo "$*" >&2; exit 1; }
[[ "$v" == /Volumes/* && -d "$v" && -w "$v" ]] || fail 'Select a writable external USB volume.'
p="$(mktemp)"; trap 'rm -f "$p"' EXIT
/usr/sbin/diskutil info -plist "$v" > "$p" || fail 'Cannot identify selected drive.'
PB=/usr/libexec/PlistBuddy
[[ "$("$PB" -c 'Print :MountPoint' "$p")" == "$v" && "$("$PB" -c 'Print :Internal' "$p")" == false && "$("$PB" -c 'Print :FilesystemType' "$p")" == msdos ]] || fail 'Only the root of an external FAT32 volume is accepted.'
shopt -s nullglob
for entry in "$v"/* "$v"/.[!.]* "$v"/..?*; do
 case "${entry##*/}" in .Spotlight-V100|.Trashes|.fseventsd|.DS_Store|.TemporaryItems) ;; *) fail 'The selected USB is not blank. Back it up before preparing it in Disk Utility.';; esac
done
