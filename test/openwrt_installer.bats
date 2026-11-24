#!/usr/bin/env bats

setup() {
    export FIXTURE="$BATS_TEST_TMPDIR"
    export PATH="$FIXTURE/bin:$PATH"
    export TG_WS_PROXY_OPENWRT_RELEASE="$FIXTURE/openwrt_release"
    export INSTALLER="$BATS_TEST_DIRNAME/../install.sh"
    mkdir "$FIXTURE/bin" "$FIXTURE/assets"
    printf '%s\n' "DISTRIB_RELEASE='25.12.5'" "DISTRIB_ARCH='aarch64_cortex-a53'" > "$TG_WS_PROXY_OPENWRT_RELEASE"

    export CORE=tg-ws-proxy-go-v1.2.3-openwrt-25.12-aarch64_cortex-a53.apk
    export LUCI=luci-app-tg-ws-proxy-go-v1.2.3-openwrt-25.12-all.apk
    export SUMS=SHA256SUMS-openwrt-25.12-aarch64_cortex-a53
    printf '%s' core > "$FIXTURE/assets/$CORE"
    printf '%s' luci > "$FIXTURE/assets/$LUCI"
    (cd "$FIXTURE/assets" && sha256sum "$CORE" "$LUCI" > "$SUMS")

    cat > "$FIXTURE/bin/id" <<'MOCK'
#!/bin/sh
printf '0\n'
MOCK
    cat > "$FIXTURE/bin/curl" <<'MOCK'
#!/bin/sh
[ "$4" = -o ] || exit 99
printf '%s\n' "$6" >> "$FIXTURE/downloads"
case "$6" in
    https://api.github.com/repos/qb60/tg-ws-proxy-go/releases\?*) printf 'stable releases\n' > "$5" ;;
    https://api.github.com/repos/qb60/tg-ws-proxy-go/releases/tags/v1.2.3) printf 'v1.2.3\n' > "$5" ;;
    https://github.com/qb60/tg-ws-proxy-go/releases/download/v1.2.3/*) cp "$FIXTURE/assets/${6##*/}" "$5" ;;
    *) exit 1 ;;
esac
MOCK
    cat > "$FIXTURE/bin/jsonfilter" <<'MOCK'
#!/bin/sh
case "$4" in
    '@[*].tag_name'|'@[@.draft=false && @.prerelease=false]')
        printf '%s\n' v1.2.4 v1.2.3 ;;
    '@.tag_name') printf '%s\n' "$2" ;;
    '@.assets[*].name')
        [ "$2" != v1.2.4 ] || exit 1
        printf '%s\n' "$CORE" "$SUMS"
        [ "${MISSING_METADATA:-0}" = 1 ] || printf '%s\n' "$LUCI" ;;
    *) exit 99 ;;
esac
MOCK
    cat > "$FIXTURE/bin/apk" <<'MOCK'
#!/bin/sh
[ "$1" != info ] || exit 0
printf '%s\n' "$@" > "$FIXTURE/apk-args"
[ -f "$3" ] && [ -f "$4" ] && [ "${APK_FAIL:-0}" = 0 ]
MOCK
    chmod +x "$FIXTURE"/bin/*
}

@test "installer selects the newest compatible stable pair and calls apk once" {
    run sh "$INSTALLER"
    [ "$status" -eq 0 ]
    [ "$(cat "$FIXTURE/apk-args")" = "$(printf '%s\n' add --allow-untrusted "./$CORE" "./$LUCI")" ]
    ! grep -Fq /download/v1.2.4/ "$FIXTURE/downloads"
}

@test "installer selects an explicit tag" {
    run sh "$INSTALLER" v1.2.3
    [ "$status" -eq 0 ]
    grep -Fq /releases/tags/v1.2.3 "$FIXTURE/downloads"
}

@test "unsupported OpenWrt fails before downloading" {
    printf '%s\n' "DISTRIB_RELEASE='24.10.0'" >> "$TG_WS_PROXY_OPENWRT_RELEASE"
    run sh "$INSTALLER"
    [ "$status" -ne 0 ]
    [[ "$output" == *"Supported OpenWrt release series"* ]]
    [ ! -f "$FIXTURE/downloads" ]
    [ ! -f "$FIXTURE/apk-args" ]
}

@test "a release missing one of the two assets cannot be installed" {
    run env MISSING_METADATA=1 sh "$INSTALLER" v1.2.3
    [ "$status" -ne 0 ]
    [[ "$output" == *"does not contain both packages"* ]]
    [ ! -f "$FIXTURE/apk-args" ]
}

@test "a download failure leaves apk untouched" {
    rm "$FIXTURE/assets/$LUCI"
    run sh "$INSTALLER" v1.2.3
    [ "$status" -ne 0 ]
    [[ "$output" == *"Could not download"* ]]
    [ ! -f "$FIXTURE/apk-args" ]
}

@test "a checksum mismatch leaves apk untouched" {
    printf '%s' broken > "$FIXTURE/assets/$LUCI"
    run sh "$INSTALLER" v1.2.3
    [ "$status" -ne 0 ]
    [[ "$output" == *"Checksum mismatch"* ]]
    [ ! -f "$FIXTURE/apk-args" ]
}

@test "apk failure is reported" {
    run env APK_FAIL=1 sh "$INSTALLER" v1.2.3
    [ "$status" -ne 0 ]
    [[ "$output" == *"Package installation failed"* ]]
    [ -f "$FIXTURE/apk-args" ]
}
