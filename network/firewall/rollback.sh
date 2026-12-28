#!/system/bin/sh
# Remove only the two exact hooks and our reserved chain. Never flush Android tables.
set -eu
[ "$(getprop ro.product.model)" = SM-A920F ] && [ "$(id -u)" = 0 ] || exit 1
for t in iptables ip6tables; do
  rules=$($t -w 3 -S)
  if ! echo "$rules" | grep -qx -- '-N A9LAB_IN'; then echo "$t: no A9LAB_IN; unchanged"; continue; fi
  for port in 2222 8080; do
    while $t -w 3 -C INPUT -i swlan0 -p tcp --dport $port -j A9LAB_IN 2>/dev/null; do
      $t -w 3 -D INPUT -i swlan0 -p tcp --dport $port -j A9LAB_IN
    done
  done
  rest=$($t -w 3 -S)
  if echo "$rest" | grep -qE ' (-j|-g) A9LAB_IN'; then exit 2; fi
  $t -w 3 -F A9LAB_IN
  $t -w 3 -X A9LAB_IN
done
