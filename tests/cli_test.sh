#!/bin/sh
# cli_test.sh — command-line handling of every demo that was built.
#
#   tests/cli_test.sh DEMO...
#
# Scripts run the demos unattended with `--frames N`. A bad value must be an
# immediate error: ignoring it would leave the demo running forever.
#
# The arguments are checked before SDL starts, so no display or GPU is needed.
set -u

# Run "$@" but give up after 10 seconds. macOS has no `timeout` command; perl is
# preinstalled on both macOS and Linux.
limited() { perl -e 'alarm 10; exec @ARGV or die "exec: $!"' "$@"; }

failures=0
fail() { echo "FAIL: $*"; failures=$((failures + 1)); }

rejects() {
    output=$(limited "$@" 2>&1)
    status=$?
    # Status alone is not enough: a machine without a GPU also exits with 1.
    if [ "$status" -ne 1 ] || ! printf '%s' "$output" | grep -q 'usage:'; then
        fail "'$*' should be rejected with a usage message (exit $status): $output"
    fi
}

for demo in "$@"; do
    for bad in 0 -5 abc 12x '' 99999999999999999999; do
        rejects "$demo" --frames "$bad"
    done
    rejects "$demo" --frames            # value missing
    rejects "$demo" --frmes 5           # misspelled option
    rejects "$demo" --frames 5 extra

    # The 2D demos can go on to run for real, on SDL's invisible video driver.
    case $demo in
    *demo_traditional | *demo_callbacks)
        SDL_VIDEO_DRIVER=dummy limited "$demo" --frames 5 || fail "'$demo --frames 5' should succeed"
        ;;
    esac
done

[ "$failures" -eq 0 ] && echo "cli_test: ok ($# demos)"
exit "$((failures > 0))"
