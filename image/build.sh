#!/bin/bash
# Macht aus dem entpackten Raspberry Pi OS das fertige Image: Root schreibgeschützt, /data beschreibbar
set -euo pipefail
R=/root-fs; DISKID=76657273
env() { sed -n "s/^$1=//p" /run/secrets/env; }
user=$(env USER); password=$(env PASSWORD)
[[ $user =~ ^[a-z][a-z0-9_-]*$ && -n $password ]] || { echo "USER oder PASSWORD fehlt in .env.local" >&2; exit 1; }

cp -r --no-preserve=ownership /overlay/. $R/
cp /node/flows.json $R/opt/node-red/
sed -i "s/@DISKID@/$DISKID/; s/@NODE@/$NODE/" $R/etc/{fstab,hosts,hostname}
chmod 440 $R/etc/sudoers.d/010_user
tar -xJf /node.tar.xz -C $R/usr/local --strip-components=1 --no-same-owner --wildcards '*/bin/node'
ln -sf /usr/share/zoneinfo/Europe/Berlin $R/etc/localtime
echo "$NODE" | md5sum | cut -c1-32 >$R/etc/machine-id
mkdir -p $R/data

hash=$(openssl passwd -6 -salt "$NODE" -stdin <<<"$password")
sed -i "s|^pi:[^:]*:|pi:$hash:|" $R/etc/shadow
grep -q '^pi:\$6\$' $R/etc/shadow
# Macht sonst der Einrichtungsdialog
sed -i '/^pi:/s|/usr/sbin/nologin$|/bin/bash|' $R/etc/passwd
grep -q '^pi:.*:/bin/bash$' $R/etc/passwd
rm $R/etc/ssh/sshd_config.d/rename_user.conf
# Benutzer umbenennen, die UID 1000 und /home/pi bleiben
sed -i -E "s/^pi:/$user:/; s/([:,])pi(,|$)/\1$user\2/g" $R/etc/{passwd,shadow,group,gshadow,subuid,subgid}

# Die Kernel laden ihre Treiber für die SD-Karte selbst
rm -f /boot-fs/initramfs*

systemctl --root=$R enable data-init node-red systemd-networkd log-flush.timer
# "systemctl enable ssh" würde ARM-Programme aufrufen
ln -sf /usr/lib/systemd/system/ssh.service $R/etc/systemd/system/multi-user.target.wants/
touch $R/etc/cloud/cloud-init.disabled
systemctl --root=$R mask \
    NetworkManager NetworkManager-wait-online systemd-networkd-wait-online wpa_supplicant bluetooth \
    rpi-resize regenerate_ssh_host_keys userconfig sshswitch rpi-eeprom-update cron udisks2 console-setup keyboard-setup \
    apt-daily.timer apt-daily-upgrade.timer dpkg-db-backup.timer e2scrub_all.timer e2scrub_reap \
    fstrim.timer logrotate.timer man-db.timer

cat /node/config.txt - >/boot-fs/config.txt <<'C'
gpu_mem=16
disable_splash=1
C
echo "console=serial0,115200 console=tty1 root=PARTUUID=$DISKID-02 rootfstype=ext4 ro rootwait fsck.repair=yes panic=10" >/boot-fs/cmdline.txt

# Partitionen bauen, Zeitstempel und IDs fest
find $R /boot-fs -newermt "@$SOURCE_DATE_EPOCH" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
ext4() { mke2fs -q -t ext4 -L "$1" -U "$2" -E "hash_seed=$2,lazy_itable_init=0" "${@:3}"; }
truncate -s 128M /p1; mkfs.vfat -F 32 -n BOOT -i $DISKID --invariant /p1 >/dev/null
(cd /boot-fs && mcopy -s -m -i /p1 $(ls | LC_ALL=C sort) ::)
ext4 root 7e550001-0000-4000-8000-000000000002 -m 0 -d $R /p2 2560M
ext4 data 7e550001-0000-4000-8000-000000000003 /p3 1024M
e2fsck -fn /p2 >/dev/null

img=/heizung.img; truncate -s 3840M $img
sfdisk -q $img <<S
label: dos
label-id: 0x$DISKID
start=4MiB, size=128MiB, type=c
start=132MiB, size=2560MiB, type=83
start=2692MiB, size=1024MiB, type=83
S
dd if=/p1 of=$img bs=1M seek=4 conv=notrunc,sparse status=none
dd if=/p2 of=$img bs=1M seek=132 conv=notrunc,sparse status=none
dd if=/p3 of=$img bs=1M seek=2692 conv=notrunc,sparse status=none
