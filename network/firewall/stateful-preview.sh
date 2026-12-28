#!/usr/bin/env bash
# Parser check only. TEST-NET source is deliberately not a client identity.
set -euo pipefail
: "${ANDROID_SERIAL:?Select the USB lab device first}"
ad=(adb -s "$ANDROID_SERIAL" shell -T)
root(){ "${ad[@]}" "su -c '$1'"; }
[[ $("${ad[@]}" getprop ro.product.model) == SM-A920F ]]
for t in iptables ip6tables; do
 before=$(root "$t -t filter -S")
 [[ $before == *'-P INPUT '* && $before != *A9LAB_IN* ]]
 {
 echo '*filter'
 echo ':A9LAB_IN - [0:0]'
 for p in 2222 8080; do echo "-I INPUT 1 -i swlan0 -p tcp --dport $p -j A9LAB_IN"; done
 echo '-A A9LAB_IN -m conntrack --ctstate INVALID -j DROP'
 if [[ $t == iptables ]]; then
  echo '-A A9LAB_IN -s 192.0.2.1/32 -m conntrack --ctstate ESTABLISHED -j RETURN'
  echo '-A A9LAB_IN -s 192.0.2.1/32 -p tcp --syn -m conntrack --ctstate NEW -j RETURN'
 fi
 echo '-A A9LAB_IN -j DROP'
 echo COMMIT
 } | root "$t-restore --test --noflush"
 after=$(root "$t -t filter -S")
 [[ $after == "$before" ]]
 echo "$t: parser PASS; filter unchanged"
done
