#!/bin/sh
# One-shot build helper (local or CI).
# Usage: scripts/build.sh [openwrt-source-dir]
set -e
REPO="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
SRC="${1:-$REPO/openwrt}"
UPSTREAM_COMMIT="${UPSTREAM_COMMIT:-b02886bdd49254bf9f7427d0eb9221cf088ed217}"

if [ "$(id -u)" = 0 ]; then
	export FORCE_UNSAFE_CONFIGURE=1
fi

if [ ! -d "$SRC/target/linux/qualcommbe" ]; then
	mkdir -p "$SRC"
	curl -fL --retry 3 -o /tmp/vk-immortalwrt.tar.gz \
		"https://github.com/VIKINGYFY/immortalwrt/archive/${UPSTREAM_COMMIT}.tar.gz"
	tar -xzf /tmp/vk-immortalwrt.tar.gz --strip-components=1 -C "$SRC"
fi

"$REPO/scripts/apply.sh" "$SRC"
cd "$SRC"
./scripts/feeds update -a
./scripts/feeds install -a
"$REPO/scripts/patch-feeds.sh"
cp "$REPO/config/sbe1v1k.config" .config
make defconfig
make -j"$(nproc)" download
make -j"$(nproc)" V=s
