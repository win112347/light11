#!/bin/bash
# Build a native UEFI Windows USB. Requires macOS and wimlib.
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
export COPYFILE_DISABLE=1
cd "$(dirname "$0")"
KIT="$PWD"
fail() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }
[[ "$(uname -s)" == Darwin ]] || fail "Run this on macOS."
command -v wimlib-imagex >/dev/null || fail "Run brew install wimlib first."
[[ -x "$KIT/Embed-Light11.sh" ]] || fail "Extract the complete Light11 folder."
WORK="$(mktemp -d)"
MOUNT="$WORK/iso"
mkdir "$MOUNT"
mounted=0
cleanup() {
  if [[ "$mounted" == 1 ]]; then
    if ! /usr/bin/hdiutil detach "$MOUNT" >/dev/null; then
      echo "Could not detach ISO at $MOUNT; leaving its mount directory intact." >&2
      return
    fi
  fi
  rmdir "$MOUNT" 2>/dev/null || true
  rm -f "$WORK/info.plist" "$WORK/install.wim"
  if [[ -d "$WORK/stage" ]]; then rm -rf "$WORK/stage"; fi
  rmdir "$WORK" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
echo 'LIGHT11 - NATIVE UEFI USB MAKER'
echo 'Requires a blank external FAT32 USB (Master Boot Record recommended).'
echo 'No disk formatting or original ISO modifications are performed.'
shopt -s nullglob nocasematch
if [[ $# -eq 1 || $# -eq 2 ]]; then
  ISO="$1"
elif [[ $# -eq 0 ]]; then
  isos=("$HOME"/Downloads/*.iso)
  if [[ ${#isos[@]} -eq 0 ]]; then
    echo 'No ISO found in Downloads. Run this command with the ISO path as its only argument.'
    exit 1
  fi
  echo 'Choose your original Windows x64 ISO:'
  for ((i=0;i<${#isos[@]};i++)); do printf '%d) %s\n' "$((i+1))" "${isos[i]}"; done
  read -r -p 'ISO number (0 cancels): ' n
  [[ "$n" != 0 ]] || exit 0
  [[ "$n" =~ ^[1-9][0-9]{0,4}$ && "$n" -le "${#isos[@]}" ]] || fail "Invalid ISO number."
  ISO="${isos[n-1]}"
else
  fail "Usage: bash makeusb.command /path/to/Windows.iso [/Volumes/USB]"
fi
[[ -f "$ISO" ]] || fail "ISO not found."
PB=/usr/libexec/PlistBuddy
is_target() {
  local candidate="$1" mp internal fs
  [[ -d "$candidate" && -w "$candidate" ]] || return 1
  /usr/sbin/diskutil info -plist "$candidate" > "$WORK/info.plist" 2>/dev/null || return 1
  mp="$("$PB" -c 'Print :MountPoint' "$WORK/info.plist" 2>/dev/null)" || return 1
  internal="$("$PB" -c 'Print :Internal' "$WORK/info.plist" 2>/dev/null)" || return 1
  fs="$("$PB" -c 'Print :FilesystemType' "$WORK/info.plist" 2>/dev/null)" || return 1
  [[ "$candidate" == "$mp" && "$internal" == false && "$fs" == msdos ]]
}
is_empty() {
  local entry name
  for entry in "$1"/* "$1"/.[!.]* "$1"/..?*; do
    name="${entry##*/}"
    case "$name" in .Spotlight-V100|.Trashes|.fseventsd|.DS_Store|.TemporaryItems) ;; *) return 1;; esac
  done
  return 0
}
if [[ $# -eq 2 ]]; then
  USB="$2"
  [[ "$USB" == /Volumes/* ]] && is_target "$USB" && is_empty "$USB" || fail "Selected drive must be a blank, writable, external FAT32 volume."
else
volumes=()
for v in /Volumes/*; do
  if is_target "$v" && is_empty "$v"; then volumes+=("$v"); fi
done
[[ ${#volumes[@]} -gt 0 ]] || fail "No blank external FAT32 USB found. Back up and format your intended USB in Disk Utility first."
echo 'Select the blank USB by number:'
for ((i=0;i<${#volumes[@]};i++)); do
  printf '%d) %s\n' "$((i+1))" "${volumes[i]}"
  df -h "${volumes[i]}" | tail -1
done
read -r -p 'USB number (0 cancels): ' n
[[ "$n" != 0 ]] || exit 0
[[ "$n" =~ ^[1-9][0-9]{0,4}$ && "$n" -le "${#volumes[@]}" ]] || fail "Invalid USB number."
USB="${volumes[n-1]}"
fi
echo "Mounting $ISO read-only..."
/usr/bin/hdiutil attach -readonly -nobrowse -mountpoint "$MOUNT" "$ISO"
mounted=1
[[ -f "$MOUNT/setup.exe" && -f "$MOUNT/sources/boot.wim" && -f "$MOUNT/efi/boot/bootx64.efi" ]] || fail "Not a complete Windows x64 installer."
[[ ! -e "$MOUNT/autounattend.xml" && ! -e "$MOUNT/sources/\$OEM\$" ]] || fail "Use an original, unmodified Windows ISO."
[[ -f "$MOUNT/sources/install.wim" || -f "$MOUNT/sources/install.esd" ]] || fail "Windows install image missing."
if [[ -f "$MOUNT/sources/install.wim" ]]; then
  source_image="$MOUNT/sources/install.wim"
else
  source_image="$MOUNT/sources/install.esd"
fi
boot_image="$MOUNT/sources/boot.wim"
while IFS= read -r -d '' file; do
  bytes="$(stat -f %z "$file")"
  if [[ "$bytes" -gt 4294967295 && "$file" != "$source_image" ]]; then
    fail "Cannot fit this file on FAT32: ${file#"$MOUNT"/}."
  fi
done < <(find "$MOUNT" -type f -print0)
needed="$(du -sk "$MOUNT" | awk '{print $1}')"
avail="$(df -Pk "$USB" | awk 'NR==2 {print $4}')"
local_avail="$(df -Pk "$WORK" | awk 'NR==2 {print $4}')"
[[ "$needed" =~ ^[0-9]+$ && "$avail" =~ ^[0-9]+$ && "$avail" -gt $((needed + 1000000)) ]] || fail "Not enough USB space."
[[ "$local_avail" =~ ^[0-9]+$ && "$local_avail" -gt 20000000 ]] || fail "Need at least 20 GB free on the Mac for the temporary Home image."
is_target "$USB" && is_empty "$USB" || fail "USB no longer blank or mounted."
echo "ISO: $ISO"
echo "Target: $USB"
echo "Light11 builds the English Windows 11 Home edition only."
echo 'First sign-in also attempts forced Edge browser and Copilot removal (WebView2 retained). Internet required; Edge removal may affect Windows features.'
read -r -p 'Type YES to build Light11: ' confirm
[[ "$confirm" == YES ]] || exit 0
mkdir "$WORK/stage"
for f in Apply-Lite.ps1 Apply-Lite.cmd autounattend.xml SetupComplete.cmd Local-Account.cmd Update-Mode.cmd Light11-Welcome.ps1 Reremove.ico; do
  cp "$KIT/payload/$f" "$WORK/stage/"
done
echo 'Building the customized Home WIM and checking embedded setup files. This can take a while.'
(cd "$WORK" && /bin/bash "$KIT/Embed-Light11.sh" "$source_image" "$WORK/install.wim" "$WORK/stage")
is_target "$USB" && is_empty "$USB" || fail "Target changed during image build."
echo 'Copying signed original boot files...'
/usr/bin/rsync -r --progress --exclude="/${source_image#"$MOUNT"/}" --exclude="/sources/boot.wim" "$MOUNT/" "$USB/"
cp "$boot_image" "$USB/sources/boot.wim"
cmp "$boot_image" "$USB/sources/boot.wim" || fail "Boot WIM copy verification failed."
if [[ "$(stat -f %z "$WORK/install.wim")" -gt 4294967295 ]]; then
  echo 'Splitting customized WIM into FAT32-compatible parts...'
  (cd "$WORK" && wimlib-imagex split "$WORK/install.wim" "$USB/sources/install.swm" 3800)
  [[ -f "$USB/sources/install.swm" && -f "$USB/sources/install2.swm" ]] || fail "Split image incomplete."
else
  cp "$WORK/install.wim" "$USB/sources/install.wim"
  cmp "$WORK/install.wim" "$USB/sources/install.wim"
fi
for f in setup.exe efi/boot/bootx64.efi; do
  cmp "$MOUNT/$f" "$USB/$f" || fail "Copy verification failed for $f."
done
# Keep a second copy for standard Windows Setup OEM processing and explicit answer-file discovery.
DEST="$USB/sources/\$OEM\$/\$\$/Setup/Scripts/LiteGaming"
mkdir -p "$DEST"
for f in Apply-Lite.ps1 Apply-Lite.cmd Local-Account.cmd Update-Mode.cmd Light11-Welcome.ps1 Reremove.ico; do
  cp "$WORK/stage/$f" "$DEST/"
  cmp "$WORK/stage/$f" "$DEST/$f"
done
cp "$WORK/stage/Local-Account.cmd" "$USB/Local-Account.cmd"
cp "$WORK/stage/autounattend.xml" "$USB/autounattend.xml"
cmp "$WORK/stage/autounattend.xml" "$USB/autounattend.xml"
sync
echo 'Installation media created successfully.'
