#!/bin/bash
# Läuft im Test-Container, siehe test.sh
set -uo pipefail
cd /tmp
user=$(sed -n "s/^USER=//p" /env); export SSHPASS=$(sed -n "s/^PASSWORD=//p" /env)
# cache=writethrough unten: Sonst verliert der harte Abbruch auch Daten, die der Pi schon geschrieben hatte
# Umgeht Lücken im Emulator, auf dem echten Pi nicht nötig
qemu_args="initcall_blacklist=bcm2835_power_driver_init,bcm2835_wdt_driver_init dwc_otg.fiq_enable=0 dwc_otg.fiq_fsm_enable=0"
qemu-img create -q -f qcow2 -b /heizung.img -F raw sd.qcow2 4G
mcopy -i /heizung.img@@4M ::kernel.img ::bcm2708-rpi-b-plus.dtb ::cmdline.txt .
boot() {
    qemu-system-arm -M raspi1ap -kernel kernel.img -dtb bcm2708-rpi-b-plus.dtb -append "$(sed 's/serial0/ttyAMA0/' cmdline.txt) $qemu_args" \
        -drive file=sd.qcow2,if=sd,format=qcow2,cache=writethrough -display none -monitor none -serial file:"$1" -no-reboot 2>>qemu.log \
        -usb -device usb-net,netdev=n -netdev user,id=n,hostfwd=tcp::2222-:22,hostfwd=tcp::1880-:1880 &
    qemu=$!
    for _ in $(seq 100); do
        curl -sf -m 5 -o node-red.json localhost:1880/flows && return 0
        kill -0 $qemu 2>/dev/null || break; sleep 5
    done
    echo "Start fehlgeschlagen:"; tail -60 "$1"; exit 1
}
pi() { sshpass -e ssh -q -p 2222 -o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=60 "$user@localhost" "$@"; }
fail=0
check() { if pi "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fail=1; fi; }

if [ "$1" = ohne-daten ]; then
    # Datenpartition unbrauchbar machen: Die Steuerung muss trotzdem laufen
    qemu-io -f qcow2 -c 'write -P 0 2692M 64M' sd.qcow2 >/dev/null
    boot boot.log
    check "ohne Datenpartition: läuft im RAM weiter" 'findmnt -no FSTYPE /data | grep -q tmpfs'
    exit $fail
fi

boot boot1.log
check "Hostname stimmt" "[ \$(hostname) = $NODE ]"
check "Root ist schreibgeschützt" 'findmnt -no OPTIONS / | grep -q ^ro, && ! sudo touch /x 2>/dev/null'
check "Datenpartition eingehängt" 'findmnt -no SOURCE /data | grep -q mmcblk0p3'
check "keine fehlgeschlagenen Dienste" 'f=$(systemctl list-units --failed --no-legend); echo -n "$f"; [ -z "$f" ]'
check "kein Swap" '[ $(wc -l </proc/swaps) = 1 ]'
check "Watchdog konfiguriert" 'systemd-analyze cat-config systemd/system.conf | grep -E "^RuntimeWatchdogSec=.*[1-9]"'
check "Node-RED kennt alle Knoten" '! journalctl -u node-red | grep -iE "missing types|not loaded|Error loading|ignored"'
check "Log landet auf /data" 'logger -p user.crit testeintrag && ! grep -qs testeintrag /data/log/system.log && sudo systemctl start log-flush && sudo grep -q testeintrag /data/log/system.log'
key=$(pi 'sudo cat /data/ssh/ssh_host_ed25519_key.pub')

pi 'echo "{kaputt" >/data/node-red/flows.json; sync'
kill -9 $qemu; wait $qemu 2>/dev/null
boot boot2.log
check "nach Stromausfall: Datenpartition eingehängt" 'findmnt -no SOURCE /data | grep -q mmcblk0p3'
check "nach Stromausfall: defekte flows.json ersetzt" 'grep -q kaputt /data/node-red/flows.json.defekt && cmp /data/node-red/flows.json /opt/node-red/flows.json'
check "nach Stromausfall: Logs vom vorigen Lauf da" 'sudo grep -q testeintrag /data/log/system.log'
check "nach Stromausfall: gleicher SSH-Schlüssel" "[ -n '$key' ] && [ '$key' = \"\$(sudo cat /data/ssh/ssh_host_ed25519_key.pub)\" ]"
exit $fail
