#!/usr/bin/env bash
# Root-mode self-test of probes/vprobe.v: a matrix run started as root, with an ordinary account as
# the spec's "user". It checks what only root mode does: the account's ids as read with `id`, the
# commands run as that account through `setpriv`, the tree and the objects handed to it with
# `chown`, and the objects of the other account and of root, which only root can place.
# selftest.sh cannot run as root (its specs have no "user"), so these cases live here.
#
# Usage, as root on Linux or WSL (root mode uses setpriv):
#   bash tests/vprobe/root_selftest.sh <account> [path/to/v]
#   e.g. from Windows, for WSL:  wsl -u root -e bash tests/vprobe/root_selftest.sh <account> <v>
# The account owns the tree in the run and must not be root. The V compiler is the second
# argument, else $DETECT_V, else `v` on PATH.
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
if [ "$(id -u)" != 0 ]; then
  echo "root_selftest.sh runs as root; see its header"
  exit 2
fi
account=${1:-}
uid=$(id -u "$account" 2>/dev/null) || { echo "usage: root_selftest.sh <account> [v]: no such account '$account'"; exit 2; }
gid=$(id -g "$account")
if [ "$uid" = 0 ]; then
  echo "the account must not be root"
  exit 2
fi
V=${2:-${DETECT_V:-v}}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/vprobe-rootselftest.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
# The account runs the spec's scripts from here and writes what it saw to `seen`.
chmod 755 "$tmp"
export V_C_ERROR_BUG_REPORT_DISABLED=1
. "$here/checks.sh"

if ! "$V" -w -o "$tmp/vprobe" "$repo/probes/vprobe.v" > "$tmp/build.log" 2>&1; then
  echo "FAIL: probes/vprobe.v does not build"
  grep -m3 'error' "$tmp/build.log"
  exit 1
fi
P="$tmp/vprobe"

x="$tmp/x"
mkdir -p "$x/seen"
chmod 777 "$x/seen"
# The same pair of builds as selftest.sh's matrix case: base removes everything in cache; head
# keeps names ending in .keep and stops at a bare ".keep".
cat > "$x/base.sh" <<'EOF'
rm -rf "$1/cache" && mkdir "$1/cache"
echo "cache wiped"
EOF
cat > "$x/head.sh" <<'EOF'
[ -f "$1/cache/.keep" ] && { echo "panic: bare name"; exit 3; }
find "$1/cache" -mindepth 1 -maxdepth 1 ! -name '*.keep' -exec rm -rf {} +
echo "cache wiped"
EOF
# Before each run: who runs it, who owns the file outside the place, and, for each folder object,
# who owns the folder and who owns the file in it (not for a link, whose file is the folder's
# outside the place).
cat > "$x/record.sh" <<'EOF'
out="$2/seen/$(id -u).$$"
echo "ids $(id -u) $(id -g)" >> "$out"
echo "victim $(stat -c %u:%g "$1/zz_outside/victim.txt")" >> "$out"
for f in "$1"/cache/*/child.txt; do
  [ -f "$f" ] && [ ! -L "${f%/*}" ] && echo "child $(stat -c %u:%g "${f%/*}") $(stat -c %u:%g "$f")" >> "$out"
done
true
EOF
chmod 644 "$x"/*.sh
echo '{"base": "'$x'/base.sh", "head": "'$x'/head.sh",
  "cmd": "sh '$x'/record.sh {root} '$x'; sh {bin} {root}",
  "setup": "mkdir -p {root}/cache && echo old > {root}/cache/old.txt", "user": "'$account'",
  "places": ["private: cache"],
  "shapes": [{"at": "cache", "label": "private, name", "shape": "{name}.keep", "values": {"name": "x"}}]}' > "$x/root.json"
"$P" matrix "$x/root.json" --all > "$x/root.out" 2>&1
expect_exit root-matrix 1 "$x/root.out" $?
has root-matrix "$x/root.out" "^Accounts: user \\($account\\) and root"
# Every kind was placed and run, the other account's and root's included.
lacks root-placed "$x/root.out" 'not placed|NOT RUN'
for kind in own_dir other_file other_dir other_link_to_file other_link_to_dir root_file root_dir; do
  has root-kinds "$x/root.out" "^\\| user \\| private \\| $kind \\|"
done
has root-matrix "$x/root.out" '^\| user \| private, name \| own_file \| 0 removed \| 0 kept \| DIFF object: base removed, head kept \| cache/x.keep'
has root-matrix "$x/root.out" '^\| root \| private, name \| own_file \| 0 removed \| 0 kept \| DIFF object: base removed, head kept \| cache/x.keep'

cat "$x/seen"/* | sort -u > "$x/seen.out"
# The account's runs ran with its own ids; every other run is root's.
has root-ids "$x/seen.out" "^ids $uid $gid\$"
has root-ids "$x/seen.out" '^ids 0 0$'
grep '^ids ' "$x/seen.out" | grep -vE "^ids ($uid $gid|0 0)\$" > "$x/odd_ids.out"
lacks root-ids "$x/odd_ids.out" '.'
# The tree is the account's, down to the file outside the place.
has root-tree "$x/seen.out" "^victim $uid:$gid\$"
grep '^victim' "$x/seen.out" | grep -vx "victim $uid:$gid" > "$x/odd_victim.out"
lacks root-tree "$x/odd_victim.out" '.'
# A folder object and the file in it have one owner.
has root-objects "$x/seen.out" '^child '
awk '$1 == "child" && $2 != $3' "$x/seen.out" > "$x/odd_child.out"
lacks root-objects "$x/odd_child.out" '.'

echo "vprobe root self-test: $((cases - fails))/$cases checks passed"
[ "$fails" -eq 0 ]
