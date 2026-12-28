#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
export PYTHONDONTWRITEBYTECODE=1
python3 -m unittest discover -s network/firewall -v
for path in debian/scripts/* network/firewall/*.sh network/firewall/guard; do
  [[ -f $path ]] || continue
  IFS= read -r line <"$path"
  case "$line" in
    '#!/system/bin/sh') sh -n "$path" ;;
    '#!/bin/bash'|'#!/usr/bin/env bash'|'# Sourced by a9-watch'*) bash -n "$path" ;;
  esac
done
perl -c debian/scripts/a9-log
tmp=$(mktemp -d)
trap 'rm -f "$tmp/a9.log"; rmdir "$tmp"' EXIT
printf '%s\n' 'accept: Invalid argument' 'accept: Invalid argument' 'another event' | perl debian/scripts/a9-log "$tmp/a9.log"
grep -q 'suppressed=1 ' "$tmp/a9.log"
grep -q 'another event' "$tmp/a9.log"
[[ $(stat -c %a "$tmp/a9.log") == 600 ]]
printf '%s\n' 'Firewall fixtures, shell syntax and logger smoke test passed (no phone touched).'
