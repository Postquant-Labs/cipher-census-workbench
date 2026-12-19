# census-inputs.sh: sourced by the scripts that run a locally built census
# (scripts/sweep, scripts/excerpts). Checks what the presenter passed, and
# sets `bin` and `license` to the two files.
#
# CENSUS_BIN_PATH is the census binary (the Makefile sets it from
# CENSUS_BIN), and CENSUS_LICENSE_PATH the licence file it runs under (from
# CENSUS_LICENSE). The script that sources this has set `usage`, and defined
# `die`.

# The binary first: without it nothing else is looked at, so this fails
# clearly anywhere, with no workbench up (CI checks it).
bin=${CENSUS_BIN_PATH-}
[ -n "$bin" ] || die "CENSUS_BIN is not set: pass a census you built yourself, the licensed
product's binary for Linux on this machine's architecture (the workbench never
includes it). $usage"
[ -f "$bin" ] && [ -x "$bin" ] || die "CENSUS_BIN=$bin is not an executable file (a locally built census)"
[ "$(od -An -tx1 -N4 "$bin" | tr -d ' \n')" = 7f454c46 ] \
  || die "CENSUS_BIN=$bin is not a Linux (ELF) binary: the sweeper and the hosts are Linux containers, so build census for Linux (a static musl build runs on every one)"

# The licence next, for the same reason: census refuses to run without one.
# It is the licensee's, so it is only ever copied into the sweeper for the one
# run, never into the repository or census-out/. Only its form is checked
# here: census itself checks it offline, in the sweeper, before anything else
# (sweeper/sweep-run, sweeper/excerpts-run).
license=${CENSUS_LICENSE_PATH-}
[ -n "$license" ] || die "CENSUS_LICENSE is not set: pass the licence file census runs under (the
licensee's own; the workbench never includes it). $usage"
[ -f "$license" ] && [ -r "$license" ] || die "CENSUS_LICENSE=$license is not a readable file"
grep -q -- '-----BEGIN CIPHER-CENSUS LICENSE-----' "$license" \
  || die "CENSUS_LICENSE=$license is not a census licence file (no BEGIN CIPHER-CENSUS LICENSE block)"
