# Sourced by a9-watch; counters are local to the watcher process.
fw_dir=/data/local/a9-fw
fw_trace(){ if command -v trace >/dev/null 2>&1; then trace "$@"; fi; }
fw_next=0
fw_due=0
fw_alert(){
    [ "$fw_now" -ge "$fw_next" ] || return 0
    fw_next=$((fw_now + 60))
    printf 'a9-firewall: %s\n' "$1" >&2
}
fw_clock(){
    read -r fw_now fw_idle </proc/uptime || return 1
    fw_now=${fw_now%%.*}
}
fw_verify(){
    if /system/bin/sh "$fw_dir/check-stateful.sh" "$1" >/dev/null 2>&1; then return 0
    else fw_rc=$?; fi
    case "$fw_rc" in
        1) fw_alert "DRIFT ($1)";;
        75) :;;
        *) fw_alert "UNKNOWN ($1), check exit=$fw_rc";;
    esac
    return "$fw_rc"
}
fw_transition(){
    fw_clock || return 74
    [ ! -e "$fw_dir/pending" ] || return 75
    fw_trace "sync_begin mode=$1"
    if /system/bin/sh "$fw_dir/sync-stateful.sh" "$1" >/dev/null 2>&1; then
        fw_trace "sync_ok mode=$1"
        fw_result=0
        fw_verify "$1" || fw_result=$?
        fw_trace "verify_done mode=$1 exit=$fw_result"
        return "$fw_result"
    else
        fw_rc=$?
        fw_trace "sync_failed mode=$1 exit=$fw_rc"
        fw_alert "SYNC FAILED ($1), exit=$fw_rc"
        return "$fw_rc"
    fi
}
fw_periodic(){
    fw_verified=no
    fw_clock || return 0
    [ "$fw_now" -ge "$fw_due" ] || return 0
    fw_due=$((fw_now + 15))
    [ ! -e "$fw_dir/pending" ] || return 0
    if fw_verify auto; then fw_verified=yes; fi
}
