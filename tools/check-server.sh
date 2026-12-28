#!/usr/bin/env bash
# Whether the four server values in the environment can ship in the official app. Names a bad one, never prints it.
set -euo pipefail
bad() { echo "::error::The repository variable $1 $2."; exit 1; }
google='^[0-9]+-[a-z0-9]{32}\.apps\.googleusercontent\.com$'
[[ "${SUPABASE_URL-}" =~ ^https://[a-z0-9]{20}\.supabase\.co$ ]] || bad SUPABASE_URL "is not https://<project>.supabase.co"
[[ "${SUPABASE_KEY-}" =~ ^sb_publishable_[A-Za-z0-9_-]{20,}$ ]] || bad SUPABASE_KEY "is not a publishable key"
[[ "${GOOGLE_CLIENT_ID-}" =~ $google ]] || bad GOOGLE_CLIENT_ID "is not a Google client ID"
[[ "${GOOGLE_IOS_CLIENT_ID-}" =~ $google ]] || bad GOOGLE_IOS_CLIENT_ID "is not a Google client ID"
[ "$GOOGLE_CLIENT_ID" != "$GOOGLE_IOS_CLIENT_ID" ] || bad GOOGLE_IOS_CLIENT_ID "is the same as GOOGLE_CLIENT_ID"

for wait in 5 15 30 60 0; do
  code=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -H "apikey: $SUPABASE_KEY" "$SUPABASE_URL/auth/v1/settings") || code=000
  case $code in
    200) echo "The server accepts the key."; exit 0 ;;
    000 | 408 | 429 | 5??) echo "No answer from the server (HTTP $code)."; sleep "$wait" ;;
    401 | 403) bad SUPABASE_KEY "is not a key of the project in SUPABASE_URL (HTTP $code)" ;;
    *) bad SUPABASE_URL "does not lead to a Supabase project (HTTP $code)" ;;
  esac
done
echo "::error::The server did not answer in 5 tries, so the values are not checked. Run this job again; if it fails again, check that the project in SUPABASE_URL exists and is not paused."
exit 1
