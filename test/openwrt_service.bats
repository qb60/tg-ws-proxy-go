#!/usr/bin/env bats

setup() {
    export INIT="$BATS_TEST_DIRNAME/../openwrt/tg-ws-proxy-go/files/service.init"
    export CONFIG="$BATS_TEST_DIRNAME/../openwrt/tg-ws-proxy-go/files/service.config"
    export STUBS="$BATS_TEST_TMPDIR/stubs"
    cat > "$STUBS" <<'STUB'
config_load() { [ "$1" = tg-ws-proxy-go ]; }
config_get() {
    local value
    value=$(awk -v key="$3" '$1 == "option" && $2 == key { sub(/^[^\047]*\047/, ""); sub(/\047$/, ""); print }' "$CONFIG")
    export "$1=${value:-${4:-}}"
}
config_get_bool() { config_get "$@"; }
config_list_foreach() {
    local option=$2 callback=$3 flag=${4:-} value
    awk -v key="$option" '$1=="list" && $2==key { sub(/^[^\047]*\047/, ""); sub(/\047$/, ""); print }' "$CONFIG" > "$BATS_TEST_TMPDIR/list"
    while IFS= read -r value; do "$callback" "$value" "$flag"; done < "$BATS_TEST_TMPDIR/list"
}
procd_open_instance() { [ "$1" = main ]; }
procd_close_instance() { :; }
procd_set_param() {
    if [ "$1" = command ]; then shift; printf '%s\n' "$@"; fi
}
procd_append_param() { shift; printf '%s\n' "$@"; }
service_running() { [ "${RUNNING:-0}" = 1 ]; }
start() { printf '%s\n' start; }
logger() { printf '%s\n' "$3" >&2; }
STUB
}

@test "package starts SOCKS5 with built-in Cloudflare first" {
    run sh -c '. "$STUBS"; . "$INIT"; start_service'
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\n' /usr/bin/tg-ws-proxy-go --mode socks5 --host 127.0.0.1 --port 1080 --pool-size 4 --fwmark 0 --cf-proxy --cf-proxy-first)" ]
}

@test "MTProto forwards each list entry and combines custom domains" {
    export CONFIG="$BATS_TEST_TMPDIR/custom"
    cat > "$CONFIG" <<'CONFIG'
config proxy 'main'
    option mode 'mtproto'
    option secret '0123456789abcdef0123456789abcdef'
    option link_ip '192.0.2.1'
    list dc_ip '1:192.0.2.2'
    list dc_ip '2:192.0.2.3'
    list cf_domain 'abc.example'
    list cf_domain 'def.example'
    list upstream_proxy 'proxy.example:443:0123456789abcdef0123456789abcdef'
CONFIG
    run sh -c '. "$STUBS"; . "$INIT"; start_service'
    [ "$status" -eq 0 ]
    [[ "$output" == *$'--dc-ip\n1:192.0.2.2\n--dc-ip\n2:192.0.2.3'* ]]
    [[ "$output" == *$'--cf-domain\nabc.example,def.example'* ]]
    [[ "$output" == *$'--link-ip\n192.0.2.1\n--mtproto-proxy\nproxy.example:443:0123456789abcdef0123456789abcdef'* ]]
}

@test "SOCKS5 credentials remain individual arguments" {
    config="$CONFIG"
    export CONFIG="$BATS_TEST_TMPDIR/custom"
    cp "$config" "$CONFIG"
    printf "%s\n" "option username 'user with spaces'" "option password 'value \$(false);*'" >> "$CONFIG"
    run sh -c '. "$STUBS"; . "$INIT"; start_service'
    [ "$status" -eq 0 ]
    [[ "$output" == *$'--username\nuser with spaces\n--password\nvalue $(false);*'* ]]
}

@test "reload and upgrade respect a stopped service" {
    run sh -c '. "$STUBS"; . "$INIT"; reload_service; PKG_UPGRADE=1 start_service'
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    run env RUNNING=1 sh -c '. "$STUBS"; . "$INIT"; reload_service'
    [ "$status" -eq 0 ]
    [ "$output" = start ]
}

@test "SSH UCI writes cannot start the service with an invalid port" {
    config="$CONFIG"
    export CONFIG="$BATS_TEST_TMPDIR/invalid"
    sed "s/'1080'/'0'/" "$config" > "$CONFIG"
    run sh -c '. "$STUBS"; . "$INIT"; start_service'
    [ "$status" -eq 1 ]
    [ "$output" = "Listen port must be between 1 and 65535." ]
}
