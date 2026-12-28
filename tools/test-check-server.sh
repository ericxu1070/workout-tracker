#!/usr/bin/env bash
# Runs check-server.sh against a made-up server that gives the HTTP codes in $T/codes, one per request.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d); export T; trap 'rm -rf "$T"' EXIT
cat > "$T/curl" <<'C'
#!/bin/bash
code=$(head -1 "$T/codes"); sed 1d "$T/codes" > "$T/rest"; mv "$T/rest" "$T/codes"
echo x >> "$T/asked"; printf '%s' "$code"; [ "$code" != 000 ]
C
printf '#!/bin/bash\n' > "$T/sleep"; chmod +x "$T/curl" "$T/sleep"
url=https://abcdefghijklmnopqrst.supabase.co key=sb_publishable_abcdefghijklmnopqrstuvwx
web=123-abcdefghijklmnopqrstuvwxyz012345.apps.googleusercontent.com ios=123-012345abcdefghijklmnopqrstuvwxyz.apps.googleusercontent.com
# What it is, the codes, the requests made, the exit code, the words printed, the four values.
is() {
  local got=0; printf '%s\n' $2 > "$T/codes"; : > "$T/asked"
  SUPABASE_URL=$6 SUPABASE_KEY=$7 GOOGLE_CLIENT_ID=$8 GOOGLE_IOS_CLIENT_ID=$9 PATH=$T:$PATH "$here/check-server.sh" > "$T/out" 2>&1 || got=$?
  [ "$got" = "$4" ] && [ "$(wc -l < "$T/asked" | tr -d ' ')" = "$3" ] && grep -q "$5" "$T/out" || { echo "FAIL $1 (exit $got)"; cat "$T/out"; exit 1; }
  local shown=${7//[[:space:]]/}
  [ -z "$shown" ] || ! grep -qF -- "$shown" "$T/out" || { echo "FAIL $1: the key is in the log"; exit 1; }
}
is 'right values' 200 1 0 accepts "$url" "$key" "$web" "$ios"
for v in '' ' '; do
  is "URL '$v'" 200 0 1 'SUPABASE_URL is' "$v" "$key" "$web" "$ios"
  is "key '$v'" 200 0 1 'SUPABASE_KEY is' "$url" "$v" "$web" "$ios"
  is "web ID '$v'" 200 0 1 ' GOOGLE_CLIENT_ID is' "$url" "$key" "$v" "$ios"
  is "iOS ID '$v'" 200 0 1 'GOOGLE_IOS_CLIENT_ID is' "$url" "$key" "$web" "$v"
done
is 'a space after the URL' 200 0 1 'SUPABASE_URL is' "$url " "$key" "$web" "$ios"
is 'a new line after the key' 200 0 1 'SUPABASE_KEY is' "$url" "$key"$'\n' "$web" "$ios"
is 'a secret key' 200 0 1 'SUPABASE_KEY is' "$url" sb_secret_abcdefghijklmnopqrstuvwx "$web" "$ios"
is 'one ID twice' 200 0 1 'is the same' "$url" "$key" "$web" "$web"
is 'a key of another project' 401 1 1 'SUPABASE_KEY is not a key' "$url" "$key" "$web" "$ios"
is 'no project there' 404 1 1 'SUPABASE_URL does not' "$url" "$key" "$web" "$ios"
is 'a short failure' '000 503 200' 3 0 accepts "$url" "$key" "$web" "$ios"
is 'no network' '000 000 000 000 000' 5 1 'are not checked' "$url" "$key" "$web" "$ios"
echo "check-server.sh: all cases pass"
