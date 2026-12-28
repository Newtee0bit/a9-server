#!/system/bin/sh
# Read-only verifier. Return: 0 match, 1 drift, 74 unknown, 75 pending.
set -eu
export PATH=/system/bin:/system/xbin
D=/data/local/a9-fw
B=/data/adb/magisk/busybox
[ "$(id -u)" = 0 ] && [ "$(getprop ro.product.model)" = SM-A920F ] || exit 74
[ "${1:-}" = locked ] || exec "$B" flock -x "$D/lock" /system/bin/sh "$D/check-stateful.sh" locked "$@"
shift
[ ! -e "$D/pending" ] || exit 75
mode=${1:-auto}
if [ "$mode" = auto ]; then
 addr=$(ip -o -4 addr show) || exit 74
 if printf '%s\n' "$addr" | grep -Eq '^[0-9]+: swlan0 +inet 192\.168\.43\.1/24 '; then mode=on; else mode=off; fi
fi
case "$mode" in on|off) ;; *) exit 74;; esac
nb= web=
if [ "$mode" = on ]; then
 n=$(cat /data/local/.a9-notebook) || exit 74
 w=$(cat /data/local/.a9-client) || exit 74
 now=$(date +%s) || exit 74
 if [ -e /data/misc/dhcp/dnsmasq.leases ]; then
  while read -r expires mac addr rest; do
   case "$expires" in ''|*[!0-9]*) continue;; esac
   [ "$expires" = 0 ] || [ "$expires" -gt "$now" ] || continue
   case "$addr" in 192.168.43.*) ;; *) continue;; esac
   if [ -n "$n" ] && [ "$mac" = "$n" ]; then nb="$nb $addr"
   elif [ -n "$w" ] && [ "$mac" = "$w" ]; then web="$web $addr"; fi
  done </data/misc/dhcp/dnsmasq.leases || exit 74
 fi
fi
expected(){
 echo '-N A9LAB_IN'
 for p in 8080 2222; do echo "-A INPUT -i swlan0 -p tcp -m tcp --dport $p -j A9LAB_IN"; done
 echo '-A A9LAB_IN -m conntrack --ctstate INVALID -j DROP'
 if [ "$1" = iptables ]; then
  for role in notebook web; do
   if [ "$role" = notebook ]; then ips=$nb; ports='2222 8080'; else ips=$web; ports=8080; fi
   for addr in $ips; do for port in $ports; do
    s="-A A9LAB_IN -s $addr/32 -p tcp -m tcp --dport $port"
    echo "$s -m conntrack --ctstate ESTABLISHED -j RETURN"
    echo "$s --tcp-flags FIN,SYN,RST,ACK SYN -m conntrack --ctstate NEW -j RETURN"
   done; done
  done
 fi
 echo '-A A9LAB_IN -m limit --limit 5/min --limit-burst 10 -j LOG --log-prefix "A9LAB_DROP: "'
 echo '-A A9LAB_IN -j DROP'
}
result=0
for t in iptables ip6tables; do
 rules=$("$t" -w 3 -t filter -S) || exit 74
 printf '%s\n' "$rules" | grep -q '^-P INPUT ' || exit 74
 actual=$(printf '%s\n' "$rules" | grep -w A9LAB_IN || :)
 wanted=
 if [ "$mode" = on ]; then wanted=$(expected "$t"); fi
 if [ "$actual" != "$wanted" ]; then result=1
 elif [ "$mode" = on ]; then
  head=$(printf '%s\n' "$rules" | grep '^-A INPUT ' | head -n 2)
  hooks=$(printf '%s\n' "$wanted" | grep '^-A INPUT ')
  [ "$head" = "$hooks" ] || result=1
 fi
done
exit "$result"
