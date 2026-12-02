# The checks of the vprobe self-tests, sourced by selftest.sh and root_selftest.sh. Each counts one
# case in `cases`, and a failed one in `fails` with what it saw.
fails=0
cases=0

# expect_exit <case> <wanted exit> <output file> <actual exit>
expect_exit() {
  cases=$((cases + 1))
  if [ "$4" != "$2" ]; then
    echo "FAIL $1: exit $4, wanted $2"
    sed 's/^/    | /' "$3" | head -12
    fails=$((fails + 1))
  fi
}
# has <case> <output file> <extended regex that must match>
has() {
  cases=$((cases + 1))
  if ! grep -Eq -- "$3" "$2"; then
    echo "FAIL $1: no line matches: $3"
    sed 's/^/    | /' "$2" | head -12
    fails=$((fails + 1))
  fi
}
# lacks <case> <output file> <extended regex that must not match>
lacks() {
  cases=$((cases + 1))
  if grep -Eq -- "$3" "$2"; then
    echo "FAIL $1: a line matches: $3"
    grep -E -- "$3" "$2" | sed 's/^/    | /' | head -4
    fails=$((fails + 1))
  fi
}
# same_file <case> <file> <wanted content>
same_file() {
  cases=$((cases + 1))
  if [ "$(cat "$2")" != "$3" ]; then
    echo "FAIL $1: $2 was not restored"
    fails=$((fails + 1))
  fi
}
