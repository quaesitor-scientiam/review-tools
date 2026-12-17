#!/bin/bash
# Runs each program here with the old import on base and on head, and with the new import on head.
# BASE and HEAD are V trees with a built ./vnew: vlang/v ea73235600 and commit f4f35a9002 on it.
# trace: plain.v -> base "true", head old import "true", head new import "true"
# controls: plain must be ok in all three; interface_return must fail only with the old import on head
here=$(cd "$(dirname "$0")" && pwd); tmp=$(mktemp -d)
export V_C_ERROR_BUG_REPORT_DISABLED=1
r() {
	o=$(cd "$1" && timeout 120 ./vnew run "$2" 2>&1)
	if echo "$o" | grep -q '^true'; then echo "ok$(echo "$o" | grep -m1 'warning:' | sed 's/.*warning:/, warning:/')"
	else echo "FAIL $(echo "$o" | grep -m1 -E 'error:|^false' | sed 's/.*error:/error:/')"; fi
}
for p in "$here"/*.v; do
	n=$(basename "$p" .v)
	sed 's/x\.crypto\.curve25519/crypto.x25519/; s/curve25519\./x25519./g' "$p" > "$tmp/$n.v"
	echo "$n"; echo "  base, old import: $(r "$BASE" "$p")"
	echo "  head, old import: $(r "$HEAD" "$p")"; echo "  head, new import: $(r "$HEAD" "$tmp/$n.v")"
done
rm -r "$tmp"