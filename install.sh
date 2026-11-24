#!/bin/sh
set -eu

repository=${TG_WS_PROXY_REPOSITORY:-qb60/tg-ws-proxy-go}

fail() {
	printf '%s\n' "$*" >&2
	exit 1
}

download() {
	if command -v curl >/dev/null 2>&1; then
		curl -fsSL --retry 2 -o "$2" "$1"
	else
		wget -q -O "$2" "$1"
	fi
}

valid_tag() {
	printf '%s\n' "$1" | grep -Eq '^v[0-9][A-Za-z0-9._+-]*$'
}

[ "$#" -le 1 ] || fail 'Usage: sh install.sh [release-tag]'
release_file=${TG_WS_PROXY_OPENWRT_RELEASE:-/etc/openwrt_release}
[ -r "$release_file" ] || fail 'OpenWrt release metadata is missing.'
# shellcheck source=/dev/null
. "$release_file"
case "${DISTRIB_RELEASE:-}" in
	25.12|25.12.*) series=25.12 ;;
	*) fail 'Supported OpenWrt release series: 25.12.' ;;
esac
[ "${DISTRIB_ARCH:-}" = aarch64_cortex-a53 ] || fail 'Supported architecture: aarch64_cortex-a53.'
for tool in apk jsonfilter sha256sum; do
	command -v "$tool" >/dev/null 2>&1 || fail "Missing required tool: $tool"
done
[ "$(id -u)" = 0 ] || fail 'Run this installer as root on the router.'
if [ -e /etc/init.d/tg-ws-proxy-go ] && ! apk info -e tg-ws-proxy-go >/dev/null 2>&1; then
	fail 'A legacy service already uses this name. Use a clean installation.'
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
api=https://api.github.com/repos/$repository/releases
manifest=SHA256SUMS-openwrt-$series-$DISTRIB_ARCH

select_assets() {
	tag=$1
	valid_tag "$tag" || return 1
	base=tg-ws-proxy-go-$tag-openwrt-$series-$DISTRIB_ARCH.apk
	luci=luci-app-tg-ws-proxy-go-$tag-openwrt-$series-all.apk
	for asset in "$base" "$luci" "$manifest"; do
		printf '%s\n' "$assets" | grep -Fxq -- "$asset" || return 1
	done
}

if [ "$#" = 1 ]; then
	valid_tag "$1" || fail 'Invalid release tag.'
	download "$api/tags/$1" "$work/release.json" || fail "Could not read release $1."
	assets=$(jsonfilter -i "$work/release.json" -e '@.assets[*].name')
	select_assets "$1" || fail "Release $1 does not contain both packages and their checksums."
else
	page=1
	while :; do
		download "$api?per_page=100&page=$page" "$work/releases.json" || fail 'Could not read GitHub releases.'
		jsonfilter -i "$work/releases.json" -e '@[*].tag_name' >/dev/null || fail 'No stable release contains both packages for this device.'
		jsonfilter -i "$work/releases.json" -e '@[@.draft=false && @.prerelease=false]' > "$work/stable" || true
		found=0
		while IFS= read -r release; do
			candidate=$(jsonfilter -s "$release" -e '@.tag_name')
			assets=$(jsonfilter -s "$release" -e '@.assets[*].name' || true)
			if select_assets "$candidate"; then
				found=1
				break
			fi
		done < "$work/stable"
		[ "$found" = 0 ] || break
		page=$((page + 1))
	done
fi

url=https://github.com/$repository/releases/download/$tag
for asset in "$base" "$luci" "$manifest"; do
	download "$url/$asset" "$work/$asset" || fail "Could not download $asset."
done

cd "$work"
for asset in "$base" "$luci"; do
	expected=$(awk -v name="$asset" '$2 == name { print $1 }' "$manifest")
	actual=$(sha256sum "$asset")
	[ "${actual%% *}" = "$expected" ] || fail "Checksum mismatch for $asset."
done
apk add --allow-untrusted "./$base" "./$luci" || fail 'Package installation failed.'
printf '%s\n' 'Installed Telegram WS Proxy (Go). Open Services → Telegram WS Proxy (Go) in LuCI.'
