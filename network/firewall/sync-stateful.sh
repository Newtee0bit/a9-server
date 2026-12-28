#!/system/bin/sh
# Idempotent stateful firewall sync for A9LAB_IN on SM-A920F.
# Usage: sync-stateful.sh <on|off>
# Respects /data/local/a9-fw/pending (skips during active guard transactions).
set -eu
export PATH=/system/bin:/system/xbin

D=/data/local/a9-fw
B=/data/adb/magisk/busybox

[ "$(id -u)" = 0 ] && [ "$(getprop ro.product.model)" = SM-A920F ] || exit 1
[ "${1:-}" = locked ] || exec "$B" flock -x "$D/lock" /system/bin/sh "$D/sync-stateful.sh" locked "$@"
shift

mode="${1:-off}"
# Never interfere with an active guard transaction
[ ! -e "$D/pending" ] || exit 0

if [ "$mode" = off ]; then
  exec sh "$D/rollback.sh"
fi

now=$(date +%s)
nb_mac=$(cat /data/local/.a9-notebook 2>/dev/null || :)
cl_mac=$(cat /data/local/.a9-client 2>/dev/null || :)

nb_ips=""
cl_ips=""

if [ -r /data/misc/dhcp/dnsmasq.leases ]; then
  while read -r exp mac ip rest; do
    [ -n "$mac" ] || continue
    case "$exp" in ''|*[!0-9]*) continue;; esac
    [ "$exp" = 0 ] || [ "$exp" -gt "$now" ] || continue
    case "$ip" in
      192.168.43.*)
        if [ -n "$nb_mac" ] && [ "$mac" = "$nb_mac" ]; then
          nb_ips="$nb_ips $ip"
        elif [ -n "$cl_mac" ] && [ "$mac" = "$cl_mac" ]; then
          cl_ips="$cl_ips $ip"
        fi
        ;;
    esac
  done </data/misc/dhcp/dnsmasq.leases
fi

ensure_chain_and_hooks() {
  t=$1
  if ! $t -w 3 -S | grep -qx -- '-N A9LAB_IN'; then
    $t -w 3 -N A9LAB_IN
  fi
  for p in 2222 8080; do
    if ! $t -w 3 -C INPUT -i swlan0 -p tcp --dport "$p" -j A9LAB_IN 2>/dev/null; then
      $t -w 3 -I INPUT 1 -i swlan0 -p tcp --dport "$p" -j A9LAB_IN
    fi
  done
}

# IPv4: update A9LAB_IN atomically via flush+repopulate inside lock
ensure_chain_and_hooks iptables
{
  echo '*filter'
  echo ':A9LAB_IN - [0:0]'
  echo '-F A9LAB_IN'
  echo '-A A9LAB_IN -m conntrack --ctstate INVALID -j DROP'
  for ip in $nb_ips; do
    echo "-A A9LAB_IN -s ${ip}/32 -p tcp --dport 2222 -m conntrack --ctstate ESTABLISHED -j RETURN"
    echo "-A A9LAB_IN -s ${ip}/32 -p tcp --dport 2222 --syn -m conntrack --ctstate NEW -j RETURN"
    echo "-A A9LAB_IN -s ${ip}/32 -p tcp --dport 8080 -m conntrack --ctstate ESTABLISHED -j RETURN"
    echo "-A A9LAB_IN -s ${ip}/32 -p tcp --dport 8080 --syn -m conntrack --ctstate NEW -j RETURN"
  done
  for ip in $cl_ips; do
    echo "-A A9LAB_IN -s ${ip}/32 -p tcp --dport 8080 -m conntrack --ctstate ESTABLISHED -j RETURN"
    echo "-A A9LAB_IN -s ${ip}/32 -p tcp --dport 8080 --syn -m conntrack --ctstate NEW -j RETURN"
  done
  echo '-A A9LAB_IN -m limit --limit 5/min --limit-burst 10 -j LOG --log-prefix "A9LAB_DROP: " --log-level 4'
  echo '-A A9LAB_IN -j DROP'
  echo 'COMMIT'
} | iptables-restore --noflush

# IPv6: ensure hooks and default DROP on swlan0 TCP 2222/8080
ensure_chain_and_hooks ip6tables
{
  echo '*filter'
  echo ':A9LAB_IN - [0:0]'
  echo '-F A9LAB_IN'
  echo '-A A9LAB_IN -m conntrack --ctstate INVALID -j DROP'
  echo '-A A9LAB_IN -m limit --limit 5/min --limit-burst 10 -j LOG --log-prefix "A9LAB_DROP: " --log-level 4'
  echo '-A A9LAB_IN -j DROP'
  echo 'COMMIT'
} | ip6tables-restore --noflush
