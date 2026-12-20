# context-file.sh: sourced by the scripts that hand a sweep definition's
# context file to census (scripts/sweep, scripts/excerpts). Reads one the same
# way for both.

# context_field DEFINITION: its `context:`, as written (a path relative to the
# definition), without a trailing comment or quotes; empty if it has none.
context_field() {
  sed -n "s/^context: *//p" "$1" | sed "s/ #.*//; s/ *\$//; s/^[\"']\(.*\)[\"']\$/\1/"
}
