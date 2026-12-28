#!/system/bin/sh
[ ! -e /data/local/a9-disabled ] || exit 0
umask 022
/system/bin/sh /data/local/a9-watch </dev/null >>/data/local/a9-watch.log 2>&1 &
