#!/usr/bin/env bats

setup() {
    export FIXTURE="$BATS_TEST_TMPDIR"
    export PATH="$FIXTURE:$PATH"
    export RPC="$FIXTURE/rpc"
    source_rpc="$BATS_TEST_DIRNAME/../openwrt/luci-app-tg-ws-proxy-go/root/usr/libexec/rpcd/luci.tg-ws-proxy-go"
    sed -e 's|/usr/share/libubox/jshn.sh|"$FIXTURE/jshn.sh"|' -e 's|^init=.*|init="$FIXTURE/init"|' "$source_rpc" > "$RPC"
    cat > "$FIXTURE/jshn.sh" <<'MOCK'
json_init() { result=; }
json_add_boolean() { result="$result$1=$2 "; }
json_add_string() { result="$result$2"; }
json_load() {
    case "$1" in
        '{"action":"'*\"\}) requested=${1#*:\"}; requested=${requested%\"\}} ;;
        *) return 1 ;;
    esac
}
json_get_var() { action=$requested; }
json_dump() { printf '%s\n' "$result"; }
MOCK
    cat > "$FIXTURE/init" <<'MOCK'
#!/bin/sh
printf '%s\n' "$1" >> "$FIXTURE/calls"
case "$1" in
    running) [ "${RUNNING:-0}" = 1 ] ;;
    enabled) [ "${AUTOSTART:-0}" = 1 ] ;;
    enable|disable|start|stop|restart) exit 0 ;;
    *) exit 9 ;;
esac
MOCK
    cat > "$FIXTURE/logread" <<'MOCK'
#!/bin/sh
printf '%s\n' 'other[1]: unrelated tg-ws-proxy-go[1]: message' 'tg-ws-proxy-go[25]: connected' | grep "$2"
MOCK
    cat > "$FIXTURE/apk" <<'MOCK'
#!/bin/sh
[ "$*" = 'list --installed tg-ws-proxy-go' ] || exit 1
printf '%s\n' 'tg-ws-proxy-go-0.1.0_rc7-r1 aarch64_cortex-a53 {feeds/base/tg-ws-proxy-go} (MIT) [installed]'
MOCK
    chmod +x "$FIXTURE/init" "$FIXTURE/logread" "$FIXTURE/apk"
}

@test "RPC status separates process state from autostart" {
    run env RUNNING=1 sh "$RPC" call status
    [ "$status" -eq 0 ]
    [ "$output" = "running=1 autostart=0 0.1.0_rc7-r1" ]
    run env AUTOSTART=1 sh "$RPC" call status
    [ "$status" -eq 0 ]
    [ "$output" = "running=0 autostart=1 0.1.0_rc7-r1" ]
}

@test "autostart actions do not control the current process" {
    run sh -c 'printf "%s" "{\"action\":\"enable\"}" | sh "$RPC" call action'
    [ "$status" -eq 0 ]
    [ "$output" = "ok=1 " ]
    [ "$(cat "$FIXTURE/calls")" = enable ]
    run sh -c 'printf "%s" "{\"action\":\"disable\"}" | sh "$RPC" call action'
    [ "$status" -eq 0 ]
    [ "$(cat "$FIXTURE/calls")" = "$(printf '%s\n' enable disable)" ]
}

@test "RPC rejects arbitrary init actions" {
    run sh -c 'printf "%s" "{\"action\":\"trace\"}" | sh "$RPC" call action'
    [ "$status" -eq 0 ]
    [ "$output" = "ok=0 " ]
    [ ! -f "$FIXTURE/calls" ]
}

@test "RPC logs are scoped to the procd service tag" {
    run sh "$RPC" call logs
    [ "$status" -eq 0 ]
    [ "$output" = "tg-ws-proxy-go[25]: connected" ]
}
