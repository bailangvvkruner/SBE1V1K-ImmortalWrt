#!/bin/sh
# Apply the SBE1V1K overlay to a VIKINGYFY/immortalwrt owrt tree.
# Usage: apply.sh [openwrt-source-dir]
set -e
SRC="${1:-/workspace/openwrt}"
REPO="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
[ -d "$SRC/target/linux/qualcommbe" ] || { echo "not an OpenWrt qualcommbe tree: $SRC" >&2; exit 1; }
cd "$SRC"

# When the upstream tree was extracted from a tarball (CI) there is no .git,
# so scripts/getver.sh falls back to "unknown" and apk rejects the base-files
# version (261224.54164~unknown).  Pin a valid revision instead.
if [ ! -d .git ] && [ ! -e version ]; then
	echo "r1-b02886bdd" > version
fi

echo "== target patches =="
for p in "$REPO"/patches/*.patch; do
	[ -e "$p" ] || continue
	echo "  $(basename "$p")"
	patch -p1 --forward --batch < "$p"
done

echo "== kernel / PPE patches =="
for p in "$REPO"/patches/kernel/*.patch; do
	[ -e "$p" ] || continue
	base="$(basename "$p")"
	if [ ! -e "target/linux/qualcommbe/patches-6.18/$base" ]; then
		cp "$p" "target/linux/qualcommbe/patches-6.18/$base"
		echo "  + $base"
	fi
done

echo "== ath12k patches =="
for p in "$REPO"/patches/ath12k/*.patch; do
	[ -e "$p" ] || continue
	base="$(basename "$p")"
	if [ ! -e "package/kernel/mac80211/patches/ath12k/$base" ]; then
		cp "$p" "package/kernel/mac80211/patches/ath12k/$base"
		echo "  + $base"
	fi
done

echo "== feeds: istore =="
if ! grep -q '^src-git istore ' feeds.conf.default 2>/dev/null; then
echo 'src-git istore https://github.com/linkease/istore.git' >> feeds.conf.default
fi

echo "== rootfs overlay =="
mkdir -p files
cp -a "$REPO"/overlay/. files/
echo "apply done"
