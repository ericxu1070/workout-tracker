#!/usr/bin/env bash
# The phone's requests from supabase/README.md, sent over HTTP to the local stack (`supabase start`).
# The pgTAP tests prove the rules in SQL; this proves the same calls work through the Data API.
# Users are made in SQL and their tokens signed with the local stack's JWT secret: local only.
# Needs curl, jq, psql and python3. Safe to run again: it first removes the two users it makes.
set -euo pipefail
cd "$(dirname "$0")/.."
eval "$(supabase status -o env)"
KEY=${PUBLISHABLE_KEY:-$ANON_KEY}
fail=0

token() { # token <uuid>: an access token for that user, as Supabase Auth would sign it
  python3 - "$1" "$JWT_SECRET" <<'EOF'
import base64, hashlib, hmac, json, sys, time
b = lambda d: base64.urlsafe_b64encode(json.dumps(d, separators=(",", ":")).encode()).rstrip(b"=")
head = b({"alg": "HS256", "typ": "JWT"})
body = b({"sub": sys.argv[1], "role": "authenticated", "aud": "authenticated", "exp": int(time.time()) + 600})
sig = base64.urlsafe_b64encode(hmac.new(sys.argv[2].encode(), head + b"." + body, hashlib.sha256).digest()).rstrip(b"=")
print((head + b"." + body + b"." + sig).decode())
EOF
}

# call <name> <expected status> <token or -> <method> <path> [body] [extra header]: prints the response body
call() {
  local name=$1 want=$2 tok=$3 method=$4 path=$5 data=${6:-} extra=${7:-X-Smoke: 1}
  local auth=(-H "apikey: $KEY")
  [ "$tok" != - ] && auth+=(-H "Authorization: Bearer $tok")
  local out code
  out=$(curl -sS -o /tmp/smoke.body -w '%{http_code}' -X "$method" "$API_URL/rest/v1/$path" "${auth[@]}" \
    -H 'Content-Type: application/json' -H "$extra" ${data:+--data "$data"})
  code=$out
  if [ "$code" = "$want" ]; then echo "ok - $name ($code)"; else echo "not ok - $name: got $code, want $want: $(cat /tmp/smoke.body)"; fail=1; fi
  cat /tmp/smoke.body > /tmp/smoke.last
}
sid() { # sid <lift key> <phone session id>: the opaque lifts.session_id, as README.md defines it
  python3 -c 'import hashlib, hmac, sys; print(hmac.new(bytes.fromhex(sys.argv[1]), sys.argv[2].encode(), hashlib.sha256).hexdigest()[:32])' "$1" "$2"
}
expect() { # expect <name> <jq filter that must print true>
  if jq -e "$2" /tmp/smoke.last > /dev/null; then echo "ok - $1"; else echo "not ok - $1: $(cat /tmp/smoke.last)"; fail=1; fi
}

ADA=00000000-0000-4000-8000-00000000000a
BEN=00000000-0000-4000-8000-00000000000b
psql "$DB_URL" -qX -v ON_ERROR_STOP=1 -c "delete from auth.users where id in ('$ADA', '$BEN')" -c "insert into auth.users (id, aud, role) values ('$ADA', 'authenticated', 'authenticated'), ('$BEN', 'authenticated', 'authenticated')"
A=$(token $ADA)
B=$(token $BEN)
line() { printf '{"v":2,"seq":%s,"ts":"2026-11-10T18:42:05-08:00","type":"water","ml":250%s}' "$1" "${2:-}"; }
row() { jq -cn --argjson seq "$1" --arg line "$(line "$1" "${2:-}")" '{seq: $seq, line: $line}'; }

call 'signed out: log_lines refused' 401 - GET 'log_lines?select=seq'
call 'signed out: request_friend refused' 401 - POST 'rpc/request_friend' '{"friend_code":"AAAAAAAA"}'

call 'create profile' 201 "$A" POST profiles '{"display_name":"Ada"}'
call 'friend create profile' 201 "$B" POST profiles '{"display_name":"Ben"}'
call 'read own friend code' 200 "$A" GET 'friend_codes?select=code'
CODE=$(jq -r '.[0].code' /tmp/smoke.last)
call 'request by code' 200 "$B" POST rpc/request_friend "{\"friend_code\":\"$CODE\"}"
expect 'request_friend returns requested' '. == "requested"'
call 'addressee sees the request' 200 "$A" GET "friendships?select=requester,status&addressee=eq.$ADA"
expect 'one pending request from ben' "length == 1 and .[0].requester == \"$BEN\" and .[0].status == \"pending\""
call 'addressee sees the requester name' 200 "$A" GET "profiles?select=display_name&user_id=eq.$BEN"
expect 'name is Ben' '.[0].display_name == "Ben"'
call 'accept' 204 "$A" PATCH "friendships?requester=eq.$BEN&addressee=eq.$ADA" '{"status":"accepted"}'

call 'server head of an empty backup' 200 "$A" GET 'log_lines?select=seq,line&order=seq.desc&limit=1'
expect 'no lines yet' 'length == 0'
call 'upload a batch' 201 "$A" POST log_lines "[$(row 1),$(row 2),$(row 3)]" 'Prefer: return=minimal'
call 'upload the same batch again' 201 "$A" POST log_lines "[$(row 1),$(row 2),$(row 3)]" 'Prefer: return=minimal'
call 'server head' 200 "$A" GET 'log_lines?select=seq,line&order=seq.desc&limit=1'
expect 'head is seq 3, byte for byte' ".[0].seq == 3 and .[0].line == $(jq -Rn --arg l "$(line 3)" '$l')"
call "another phone's line 3 is refused" 400 "$A" POST log_lines "[$(row 3 ',"x":1')]"
expect 'error says log_conflict' '.message == "log_conflict"'
call 'a gap is refused' 400 "$A" POST log_lines "[$(row 5)]"
expect 'error says log_gap' '.message == "log_gap"'
call 'restore reads in pages' 200 "$A" GET 'log_lines?select=seq,line&seq=gt.1&order=seq&limit=1000'
expect 'lines 2 and 3' 'map(.seq) == [2, 3]'
call 'friend cannot read lines' 200 "$B" GET "log_lines?select=seq&user_id=eq.$ADA"
expect 'none' 'length == 0'
call 'cannot delete a line' 403 "$A" DELETE 'log_lines?seq=eq.1'

call 'read own lift key' 200 "$A" GET 'lift_keys?select=key'
LIFT_KEY=$(jq -r '.[0].key' /tmp/smoke.last)
expect 'one 64-hex-digit key' 'length == 1 and (.[0].key | test("^[0-9a-f]{64}$"))'
call "friend cannot read the owner's lift key" 200 "$B" GET "lift_keys?select=key&user_id=eq.$ADA"
expect 'none' 'length == 0'
SID=$(sid "$LIFT_KEY" s1794191725)
lift() { jq -cn --arg sid "$1" --argjson e1rm "$2" '{session_id: $sid, exercise: "squat", name: "Squat", day: "2026-11-02", top_weight_lb: 215, top_reps: 3, e1rm_lb: $e1rm}'; }
call "the phone's own session id is refused" 400 "$A" POST lifts "[$(lift s1794191725 237)]"
call 'upsert a lift' 201 "$A" POST lifts "[$(lift "$SID" 237)]" 'Prefer: resolution=merge-duplicates,return=minimal'
call 'upsert it again, corrected' 200 "$A" POST lifts "[$(lift "$SID" 240)]" 'Prefer: resolution=merge-duplicates,return=minimal'
call 'friend reads lifts' 200 "$B" GET "lifts?user_id=eq.$ADA"
expect 'one row, corrected, with the day and the opaque id' "length == 1 and .[0].e1rm_lb == 240 and .[0].day == \"2026-11-02\" and .[0].session_id == \"$SID\""
expect 'no column holds a time of day' '[.[0][] | strings | select(test("T[0-9]{2}:|[0-9]{2}:[0-9]{2}"))] == []'
call 'remove friend' 204 "$B" DELETE "friendships?requester=eq.$BEN&addressee=eq.$ADA"
call 'removed friend reads lifts' 200 "$B" GET "lifts?select=exercise&user_id=eq.$ADA"
expect 'none' 'length == 0'

call 'delete backup' 204 "$A" POST rpc/delete_backup
call 'delete account' 204 "$A" POST rpc/delete_account
call 'old token after deletion' 200 "$A" GET 'profiles?select=user_id'
expect 'sees nothing' 'length == 0'

exit $fail
