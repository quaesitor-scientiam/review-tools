#!/bin/bash
# trace: run.sh <base tree> <head tree> <planted tree>: each program here is built as a directory by the C backend (head) and by FastC of the three trees; prints the output or the first error
# controls: ok.v prints 5 in all four; bad.v fails in all four
P=$(cd "$(dirname "$0")" && pwd); unset VFLAGS VEXE; t=$(mktemp -d); mkdir "$t/d"; cd "$t" || exit 1
one() { l=$1; shift; rm -f out.bin; if timeout -k 5 60 "$@" > o.txt 2>&1; then echo "  $l: $(timeout -k 2 5 ./out.bin 2>&1 | tr '\n' ' ')"; else echo "  $l: FAIL $(grep -m1 -oE "(undeclared type|undefined ident:|cannot convert|'nope' undeclared).*" o.txt | cut -c1-60)"; fi; }
for f in ok bad header_one_line header_wrapped struct_argument; do
  echo "$f.v"; cp "$P/$f.v" d/main.v
  one 'C backend' "$2/vnew" -o out.bin d
  one 'base' "$1/vnew" -b fastc -gc none -o out.bin d; one 'head' "$2/vnew" -b fastc -gc none -o out.bin d
  one 'head, pending struct local cleared at a generic call' "$3/vnew" -b fastc -gc none -o out.bin d
done; rm -rf "$t"
