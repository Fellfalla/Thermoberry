#!/bin/bash
# Schreibt das Image auf eine SD-Karte und vergleicht es danach mit dem Original
set -euo pipefail
dev=${1:?Aufruf: make flash NODE=... DEV=/dev/sdX}; img=$(dirname "$0")/build/$NODE.img
[ -f "$img" ] || { echo "Image fehlt, zuerst: make image NODE=$NODE"; exit 1; }
[ "$(lsblk -dno TYPE "$dev")" = disk ] || { echo "$dev ist kein ganzes Laufwerk"; exit 1; }
[[ "$(lsblk -dno RM "$dev")" == *1* || "$(lsblk -dno NAME "$dev")" == mmcblk* ]] || { echo "$dev ist kein Wechseldatenträger"; exit 1; }
size=$(lsblk -bdno SIZE "$dev")
[ "$size" -ge "$(stat -c %s "$img")" ] && [ "$size" -le 137438953472 ] || { echo "Größe von $dev passt nicht (4 bis 128 GB)"; exit 1; }
lsblk -o NAME,SIZE,MODEL,LABEL,MOUNTPOINT "$dev"
read -rp "ALLES auf $dev wird gelöscht. Zum Fortfahren 'ja' eingeben: " answer
[ "$answer" = ja ] || exit 1
for part in $(lsblk -lnpo NAME,MOUNTPOINT "$dev" | awk '$2 { print $1 }'); do sudo umount "$part"; done
sudo dd if="$img" of="$dev" bs=4M oflag=direct conv=fsync status=progress
echo "Prüfe ..."
sudo dd if="$dev" bs=4M iflag=direct count="$(stat -c %s "$img")" iflag=direct,count_bytes status=progress | cmp - "$img"
echo "Fertig, Karte kann in den Pi."
