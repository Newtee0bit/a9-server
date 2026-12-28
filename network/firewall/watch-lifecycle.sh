# Sourced by a9-watch. OFF acknowledgement comes from a9-ap after wait.
lifecycle_dir=/data/local/debian/var/lib/a9-lifecycle
lifecycle_acks=20
lifecycle_off(){
    if ! lifecycle_token=$(cat /proc/sys/kernel/random/uuid); then
        echo off
        return 1
    fi
    trace send_event_off
    printf 'event-off %s\n' "$lifecycle_token"
    lifecycle_n=0
    while [ "$lifecycle_n" -lt "$lifecycle_acks" ]; do
        if [ "$(cat "$lifecycle_dir/off-ack" 2>/dev/null || :)" = "$lifecycle_token" ]; then
            trace recv_off_ack
            fw_transition off
            return $?
        fi
        lifecycle_n=$((lifecycle_n + 1))
        sleep 0.1
    done
    if fw_clock; then fw_alert 'UNKNOWN (off), AP close ACK timeout; rules retained'; fi
    return 1
}
lifecycle_on(){
    fw_transition on || return 1
    [ ! -e "$fw_dir/pending" ] || return 1
    # The address may have gone away while sync or readback was running.
    ip -4 -o addr show swlan0 2>/dev/null | grep -q 'inet 192\.168\.43\.1/24 ' || return 1
    printf '%s\n' "$1"
}
