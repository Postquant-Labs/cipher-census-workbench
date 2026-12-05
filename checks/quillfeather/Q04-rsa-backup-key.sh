# Q04: the shop's backup job authenticates to SFTP with an RSA key that it
# generates in code. Proved on the codebase as the sweeper sees it: cloned from
# the forge with Quillfeather's repository token.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clone_codebase quillfeather shop "$work/shop"

file=src/quillfeather_shop/backup.py
[ -f "$work/shop/$file" ] || fail "shop has no $file"

# The key is generated in code, as RSA, in generate_backup_key().
gen=$(python_function "$work/shop/$file" generate_backup_key)
[ -n "$gen" ] || fail "$file has no generate_backup_key()"
grep -qE 'rsa\.generate_private_key\(' <<<"$gen" \
  || fail "generate_backup_key() in $file does not generate an RSA key"
say "shop $file generates an RSA key in code:"
grep -E 'def generate_backup_key|rsa\.generate_private_key|key_size' <<<"$gen" | while read -r line; do say "  $line"; done

# That key is what the backup authenticates to SFTP with.
upload=$(python_function "$work/shop/$file" upload_backup)
[ -n "$upload" ] || fail "$file has no upload_backup()"
{ grep -qE 'paramiko\.RSAKey' <<<"$upload" && grep -qE 'pkey=' <<<"$upload" \
    && grep -qE 'SFTPClient' <<<"$upload"; } \
  || fail "upload_backup() in $file does not authenticate to SFTP with the RSA key"
say "and upload_backup() authenticates to SFTP with it:"
grep -E 'paramiko\.RSAKey|pkey=|SFTPClient' <<<"$upload" | while read -r line; do say "  $line"; done
