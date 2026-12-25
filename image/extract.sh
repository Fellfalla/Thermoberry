#!/bin/bash
# Entpackt Boot- und Root-Partition des offiziellen Images nach /boot-fs und /root-fs
set -euo pipefail
xz -dc /os.img.xz >/os.img
start() { sfdisk -J /os.img | grep -oP '"start": *\K\d+' | sed -n "$1p"; }
mkdir -p /boot-fs /root-fs
mcopy -s -m -i "/os.img@@$(($(start 1) * 512))" '::*' /boot-fs/
root="/os.img?offset=$(($(start 2) * 512))"
debugfs -R 'rdump / /root-fs' "$root" 2>/tmp/log
rmdir /root-fs/lost+found

# debugfs verliert setuid/setgid und Capabilities, daher aus dem Original nachtragen
cd /root-fs
find . -xdev -type f -perm /111 -printf 'stat "/%P"\n' >/tmp/cmds
debugfs -f /tmp/cmds "$root" 2>/dev/null | awk '
    /^debugfs: stat/ { f = $0; sub(/^debugfs: stat "/, "", f); sub(/"$/, "", f) }
    / Mode: / { m = $0; sub(/.* Mode: */, "", m); sub(/ .*/, "", m); if (length(m) > 4) m = substr(m, length(m) - 3); if (m ~ /^[2-7]/) print m, f }
' | while read -r mode file; do chmod "$mode" ".$file"; echo "$mode $file"; done
[ "$(stat -c %a usr/bin/sudo)" = 4755 ] || { echo "setuid von sudo fehlt" >&2; exit 1; }
# Hier statt in build.sh, sonst kopiert Docker dafür jede Datei in einen neuen Layer
find /root-fs /boot-fs -newermt "@$SOURCE_DATE_EPOCH" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
rm /os.img
