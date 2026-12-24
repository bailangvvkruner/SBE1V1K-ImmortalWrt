#!/bin/sh
# Make dockerd/docker builds independent of GitHub network access.
# Their git-short-commit.sh does `git fetch` during Build/Prepare to verify
# PKG_GIT_SHORT_COMMIT; on hosts where GitHub is slow/blocked the check fails
# even though the expected commit is already pinned in the package Makefile.
# Replace the helper with an offline lookup of that pinned value.
set -e
D="$(pwd)/feeds/packages/utils/dockerd"
[ -d "$D" ] || exit 0
cat > "$D/git-short-commit.sh" <<'HELPER'
#!/bin/sh
case "$1" in
github.com/moby/moby)
	m="$(dirname "$0")/Makefile" ;;
github.com/docker/cli)
	m="$(dirname "$0")/../docker/Makefile" ;;
*)
	exit 1 ;;
esac
sed -n 's/^PKG_GIT_SHORT_COMMIT:=\([0-9a-fA-F]*\).*/\1/p' "$m" | head -n 1
HELPER
chmod +x "$D/git-short-commit.sh"
