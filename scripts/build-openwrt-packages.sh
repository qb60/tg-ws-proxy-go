#!/usr/bin/env bash
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
output=$(realpath -m "${1:?usage: build-openwrt-packages.sh OUTPUT_DIR}")
: "${OPENWRT_VERSION:?}" "${OPENWRT_TARGET:?}" "${OPENWRT_ARCH:?}" "${OPENWRT_SDK_ARCHIVE:?}" "${OPENWRT_SDK_SHA256:?}" "${GOARCH:?}"
tag=${TG_RELEASE_TAG:-v0.0.0}
[[ "$tag" =~ ^v[0-9][A-Za-z0-9._+-]*$ ]] || { echo "Invalid release tag: $tag" >&2; exit 1; }
# Convert a SemVer prerelease such as -rc.1 to the APK spelling _rc1.
export TG_PACKAGE_VERSION
TG_PACKAGE_VERSION=$(sed -E 's/^v//; s/-(alpha|beta|rc)\.?([0-9]*)$/_\1\2/' <<< "$tag")
series=${OPENWRT_VERSION%.*}
work=${TG_OPENWRT_WORKDIR:-$(mktemp -d)}
mkdir -p "$work" "$output"
work=$(realpath "$work")
sdk=$work/${OPENWRT_SDK_ARCHIVE%.tar.zst}
if [[ ! -d "$sdk" ]]; then
	curl -fsSL --retry 3 "https://downloads.openwrt.org/releases/$OPENWRT_VERSION/targets/$OPENWRT_TARGET/$OPENWRT_SDK_ARCHIVE" -o "$work/$OPENWRT_SDK_ARCHIVE"
	printf '%s  %s\n' "$OPENWRT_SDK_SHA256" "$work/$OPENWRT_SDK_ARCHIVE" | sha256sum -c
	tar --zstd -xf "$work/$OPENWRT_SDK_ARCHIVE" -C "$work"
fi

cd "$sdk"
apk=$sdk/staging_dir/host/bin/apk
"$apk" version -c "$TG_PACKAGE_VERSION"
for package in tg-ws-proxy-go luci-app-tg-ws-proxy-go; do
	mkdir -p "package/$package"
	cp -a "$repo/openwrt/$package/." "package/$package/"
done
cp "$repo/LICENSE" package/tg-ws-proxy-go/LICENSE
install -Dm0644 "$repo/LICENSE" package/luci-app-tg-ws-proxy-go/root/usr/share/licenses/luci-app-tg-ws-proxy-go/LICENSE
(cd "$repo" && CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o "$sdk/package/tg-ws-proxy-go/files/tg-ws-proxy-go" ./cmd/tg-ws-proxy)
file package/tg-ws-proxy-go/files/tg-ws-proxy-go
sed -n '/^src-git .* base /p; /^src-git packages /p; /^src-git luci /p' feeds.conf.default > feeds.conf
if [[ "${TG_OPENWRT_FEEDS_READY:-0}" != 1 ]]; then
	./scripts/feeds update -a
	./scripts/feeds install ca-bundle luci-base
fi

printf '%s\n' 'CONFIG_PACKAGE_tg-ws-proxy-go=m' 'CONFIG_PACKAGE_luci-app-tg-ws-proxy-go=m' > .config
make defconfig
make package/tg-ws-proxy-go/clean package/luci-app-tg-ws-proxy-go/clean
make package/tg-ws-proxy-go/compile V=s
make package/luci-app-tg-ws-proxy-go/compile V=s

base=tg-ws-proxy-go-$tag-openwrt-$series-$OPENWRT_ARCH.apk
luci=luci-app-tg-ws-proxy-go-$tag-openwrt-$series-all.apk
verify=$(mktemp -d)
trap 'rm -rf "$verify"' EXIT
for entry in "tg-ws-proxy-go:$OPENWRT_ARCH:$base" "luci-app-tg-ws-proxy-go:noarch:$luci"; do
	IFS=: read -r name arch asset <<< "$entry"
	path=$(find bin/packages -type f -name "$name-$TG_PACKAGE_VERSION-r1.apk")
	test -f "$path"
	metadata=$("$apk" adbdump "$path")
	grep -Fx "  name: $name" <<< "$metadata"
	grep -Fx "  version: $TG_PACKAGE_VERSION-r1" <<< "$metadata"
	grep -Fx "  arch: $arch" <<< "$metadata"
	mkdir "$verify/$name"
	"$apk" extract --allow-untrusted --no-chown --destination "$verify/$name" "$path"
	cmp "$repo/LICENSE" "$verify/$name/usr/share/licenses/$name/LICENSE"
	if [[ "$name" = tg-ws-proxy-go ]]; then
		test -x "$verify/$name/usr/bin/$name"
		test -x "$verify/$name/etc/init.d/$name"
		test "$(stat -c '%a' "$verify/$name/etc/config/$name")" = 600
		grep -Fx "/etc/config/$name" "$verify/$name/lib/apk/packages/$name.conffiles"
	else
		grep -Fx '    - tg-ws-proxy-go' <<< "$metadata"
		grep -Fx '    - luci-base' <<< "$metadata"
		test -x "${verify:?}/$name/usr/libexec/rpcd/luci.tg-ws-proxy-go"
		test -f "$verify/$name/usr/share/luci/menu.d/$name.json"
		test -f "$verify/$name/usr/share/rpcd/acl.d/$name.json"
		node --check "$verify/$name/www/luci-static/resources/view/tg-ws-proxy-go.js"
	fi
	cp "$path" "$output/$asset"
done
(cd "$output" && sha256sum "$base" "$luci" > "SHA256SUMS-openwrt-$series-$OPENWRT_ARCH")
