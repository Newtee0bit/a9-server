#!/system/bin/sh
# Magisk late_start: run outside Magisk's busybox shell.
[ ! -e /data/local/a9-disabled ] || exit 0
umask 022
# Mount 1 MiB RAM tmpfs for frequent status.json updates (zero flash wear)
mkdir -p /data/local/debian/var/www/a9/live
mountpoint -q /data/local/debian/var/www/a9/live 2>/dev/null || mount -t tmpfs -o size=1m,nosuid,noexec,nodev,mode=755 tmpfs /data/local/debian/var/www/a9/live 2>/dev/null || :
/system/bin/sh /data/local/a9-start </dev/null >/data/local/a9-start.log 2>&1 &
