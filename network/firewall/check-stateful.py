#!/usr/bin/env python3
"""Read-only A9 firewall drift check. Does not repair rules or print MACs."""
import argparse
import ipaddress
import os
import re
import subprocess
import sys
import time

ADB = ['adb', 'shell', '-T']
PROBE = '''set -eu
[ "$(getprop ro.product.model)" = SM-A920F ]
[ "$(id -u)" = 0 ]
d=/data/local/a9-fw
[ ! -e "$d/pending" ] || exit 75
now=$(date +%s)
addr=$(ip -o -4 addr show dev swlan0 2>/dev/null || :)
if printf '%s\\n' "$addr" | grep -q 'inet 192\\.168\\.43\\.1/24 '; then mode=on; else mode=off; fi
printf 'STATE %s\\n' "$mode"
if [ "$mode" = on ]; then
 nb=$(cat /data/local/.a9-notebook)
 cl=$(cat /data/local/.a9-client)
 if [ -r /data/misc/dhcp/dnsmasq.leases ]; then
  while read -r exp mac ip rest; do
   case "$exp" in ''|*[!0-9]*) continue;; esac
   [ "$exp" = 0 ] || [ "$exp" -gt "$now" ] || continue
   if [ -n "$nb" ] && [ "$mac" = "$nb" ]; then printf 'NB %s\\n' "$ip"
   elif [ -n "$cl" ] && [ "$mac" = "$cl" ]; then printf 'WEB %s\\n' "$ip"; fi
  done </data/misc/dhcp/dnsmasq.leases
 fi
fi
for t in iptables ip6tables; do
 printf 'TABLE %s\\n' "$t"
 "$t" -w 3 -t filter -S
done
[ ! -e "$d/pending" ] || exit 75
'''
TABLES = ('iptables', 'ip6tables')
CHAIN = 'A9LAB_IN'
SUBNET = ipaddress.ip_network('192.168.43.0/24')


def expected(nb, web):
    lines = [f'-N {CHAIN}', f'-A {CHAIN} -m conntrack --ctstate INVALID -j DROP']
    for ips, ports in [(nb, (2222, 8080)), (web, (8080,))]:
        for addr in ips:
            for port in ports:
                stem = f'-A {CHAIN} -s {addr}/32 -p tcp -m tcp --dport {port}'
                lines.extend([f'{stem} -m conntrack --ctstate ESTABLISHED -j RETURN',
                              f'{stem} --tcp-flags FIN,SYN,RST,ACK SYN -m conntrack --ctstate NEW -j RETURN'])
    lines.extend([f'-A {CHAIN} -m limit --limit 5/min --limit-burst 10 -j LOG --log-prefix "A9LAB_DROP: "',
                  f'-A {CHAIN} -j DROP'])
    hooks = [f'-A INPUT -i swlan0 -p tcp -m tcp --dport {p} -j {CHAIN}' for p in (8080, 2222)]
    return lines, hooks


def check(raw):
    header, marker, tail = raw.partition('\nTABLE iptables\n')
    v4, marker6, v6 = tail.partition('\nTABLE ip6tables\n')
    if not marker or not marker6:
        raise ValueError('incomplete IPv4/IPv6 snapshot')
    rows = header.splitlines()
    if rows[:1] not in (['STATE on'], ['STATE off']):
        raise ValueError('missing interface state')
    mode = rows[0].split()[1]
    ips = {'NB': [], 'WEB': []}
    for line in rows[1:]:
        role, value = line.split()
        # Sync considers only this LAN subnet. An invalid in-subnet lease is an error.
        if value.startswith('192.168.43.'):
            addr = ipaddress.ip_address(value)
            if addr not in SUBNET or addr in (SUBNET.network_address, SUBNET.broadcast_address):
                raise ValueError('invalid lab lease address')
            ips[role].append(addr)
    problems = []
    for table, snapshot in zip(TABLES, (v4, v6)):
        rules = snapshot.splitlines()
        if not any(x.startswith('-P INPUT ') for x in rules):
            raise ValueError(f'incomplete {table} filter snapshot')
        relevant = [x for x in rules if re.search(r'\bA9LAB_IN\b', x)]
        if mode == 'off':
            if relevant:
                problems.append(f'{table}: lab rules present while hotspot IP is absent')
            continue
        chain, hooks = expected(ips['NB'], ips['WEB']) if table == 'iptables' else expected([], [])
        declarations = [x for x in relevant if x == f'-N {CHAIN}' or x.startswith(f'-A {CHAIN} ')]
        references = [x for x in relevant if x not in declarations]
        input_head = [x for x in rules if x.startswith('-A INPUT ')][:len(hooks)]
        if declarations != chain:
            problems.append(f'{table}: lab chain differs from expected ordered policy')
        if references != hooks or input_head != hooks:
            problems.append(f'{table}: missing, duplicate or displaced INPUT hook')
    return mode, problems


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--samples', type=int, default=1)
    parser.add_argument('--interval', type=float, default=3)
    args = parser.parse_args()
    if not os.environ.get("ANDROID_SERIAL"):
        parser.error("select the USB lab device: export ANDROID_SERIAL=<serial>")
    if args.samples < 1 or args.interval < 0:
        parser.error('invalid sample count/interval')
    failures = 0
    for n in range(args.samples):
        try:
            proc = subprocess.run(ADB + ['su -c sh'], input=PROBE, text=True, capture_output=True, timeout=15)
            if proc.returncode == 75:
                raise ValueError('guard transaction pending; no conclusion')
            if proc.returncode:
                raise ValueError(f'ADB probe failed (exit {proc.returncode})')
            mode, problems = check(proc.stdout)
            if problems:
                failures += 1
                print(f'{n+1}/{args.samples} DRIFT ({mode}): ' + '; '.join(problems), flush=True)
            else:
                print(f'{n+1}/{args.samples} PASS ({mode}): IPv4 and IPv6 match expected lab policy', flush=True)
        except (ValueError, KeyError, OSError, subprocess.TimeoutExpired) as exc:
            failures += 1
            print(f'{n+1}/{args.samples} UNKNOWN: {exc}', file=sys.stderr, flush=True)
        if n + 1 < args.samples:
            time.sleep(args.interval)
    return bool(failures)


if __name__ == '__main__':
    sys.exit(main())
