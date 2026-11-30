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

lift() { jq -cn --argjson e1rm "$1" '{session_id: "s1794191725", exercise: "squat", name: "Squat", started_at: "2026-11-02T18:42:05-08:00", duration_sec: 3300, top_weight_lb: 215, top_reps: 3, set_count: 5, e1rm_lb: $e1rm}'; }
call 'upsert a lift when the session ends' 201 "$A" POST lifts "[$(lift 237)]" 'Prefer: resolution=merge-duplicates,return=minimal'
call 'upsert it again, corrected' 200 "$A" POST lifts "[$(lift 240)]" 'Prefer: resolution=merge-duplicates,return=minimal'
call 'friend reads lifts' 200 "$B" GET "lifts?select=session_id,started_at,duration_sec,top_weight_lb,top_reps,set_count,e1rm_lb&user_id=eq.$ADA"
expect 'one row, corrected: when, how long, top set, sets and estimated 1RM' \
  'length == 1 and .[0].session_id == "s1794191725" and (.[0].started_at | startswith("2026-11-03T02:42:05")) and .[0].duration_sec == 3300 and .[0].top_weight_lb == 215 and .[0].top_reps == 3 and .[0].set_count == 5 and .[0].e1rm_lb == 240'

# The feed: ordered, paged, and never more than 1,000 rows a request, however many there are.
psql "$DB_URL" -qX -v ON_ERROR_STOP=1 -c "insert into public.lifts (user_id, session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb)
  select '$ADA', 'f' || i, 'squat', 'Squat', '2026-10-01T00:00:00Z'::timestamptz + i * interval '1 hour', 3000, 225, 3, 5, 248 from generate_series(1, 1001) as i"
call 'friend reads 1,002 rows with no limit' 200 "$B" GET "lifts?select=session_id&user_id=eq.$ADA"
expect 'gets 1,000: every read is bounded' 'length == 1000'
FEED="lifts?select=session_id,started_at&user_id=in.($ADA)&started_at=gte.2026-10-01T00:00:00Z&order=started_at.desc,user_id,session_id,exercise&limit=2"
call 'feed, page 1' 200 "$B" GET "$FEED&offset=0"
expect 'the two newest sessions, newest first' 'map(.session_id) == ["f1001", "f1000"]'
call 'feed, page 2' 200 "$B" GET "$FEED&offset=2"
expect 'the next two' 'map(.session_id) == ["f999", "f998"]'
psql "$DB_URL" -qX -v ON_ERROR_STOP=1 -c "delete from public.lifts where user_id = '$ADA' and session_id like 'f%'"

# A row's hidden columns say when it was written: xmin is its transaction, ctid its place in the table.
call "friend cannot read when a lift was written (xmin)" 403 "$B" GET "lifts?select=exercise,xmin&user_id=eq.$ADA"
call "friend cannot read where a lift sits in the table (ctid)" 403 "$B" GET "lifts?select=exercise,ctid&user_id=eq.$ADA"
call "friend cannot order lifts by where they sit in the table" 403 "$B" GET "lifts?select=exercise&order=ctid"
call "friend cannot read when a profile was written" 403 "$B" GET "profiles?select=display_name,xmin"
call "friend cannot read when a friendship was written" 403 "$B" GET "friendships?select=status,xmin"
call 'a lift starting at infinity is refused' 400 "$A" POST lifts "[$(lift 237 | jq -c '.started_at = "infinity"')]" 'Prefer: resolution=merge-duplicates,return=minimal'
call 'request_friend cannot be called with GET, which could not record a miss' 405 "$B" GET "rpc/request_friend?friend_code=$CODE"
# Challenges: the five requests, as the phone sends them.
TODAY=$(TZ=America/Los_Angeles date +%F)
start() { jq -cn --arg day "$TODAY" --arg zone "${2:-America/Los_Angeles}" --arg who "$1" '{kind: "days", starts_on: $day, weeks: 1, time_zone: $zone, invite: [$who]}'; }
call 'signed out: start_challenge refused' 401 - POST rpc/start_challenge "$(start $BEN)"
call 'start a challenge today' 200 "$A" POST rpc/start_challenge "$(start $BEN)"
expect 'answers its id' 'type == "string" and length == 36'
CH=$(jq -r . /tmp/smoke.last)
call 'a zone a phone would read differently is refused' 400 "$A" POST rpc/start_challenge "$(start $BEN UTC+3)"
expect 'error says bad_time_zone' '.message == "bad_time_zone"'
call 'invitee lists their challenges' 200 "$B" POST rpc/my_challenges '{}'
expect 'invited by Ada, one in so far' ".[0].id == \"$CH\" and .[0].state == \"invited\" and .[0].starter_name == \"Ada\" and .[0].members == 1"
call 'invitee asks for the board' 200 "$B" POST rpc/challenge_board "{\"challenge\":\"$CH\"}"
expect 'nothing until they join' 'length == 0'
call 'join' 204 "$B" POST rpc/join_challenge "{\"challenge\":\"$CH\"}"
call 'board' 200 "$B" POST rpc/challenge_board "{\"challenge\":\"$CH\"}"
expect 'both members, with name, score, place and me only' 'length == 2 and (map(keys) | unique) == [["display_name", "me", "place", "score"]] and (map(.display_name) | sort) == ["Ada", "Ben"]'
call 'board over GET, as it only reads' 200 "$B" GET "rpc/challenge_board?challenge=$CH"
call 'leave' 204 "$B" POST rpc/leave_challenge "{\"challenge\":\"$CH\"}"
call 'the starter cancels' 204 "$A" POST rpc/leave_challenge "{\"challenge\":\"$CH\"}"
call 'starter lists theirs' 200 "$A" POST rpc/my_challenges '{}'
expect 'none left' 'length == 0'
call 'join a cancelled challenge' 400 "$B" POST rpc/join_challenge "{\"challenge\":\"$CH\"}"
expect 'error says not_invited' '.message == "not_invited"'

call 'remove friend' 204 "$B" DELETE "friendships?requester=eq.$BEN&addressee=eq.$ADA"
call 'removed friend reads lifts' 200 "$B" GET "lifts?select=exercise&user_id=eq.$ADA"
expect 'none' 'length == 0'

# Two connections at once. A test in one transaction cannot show these, so each check holds one
# request's transaction open and sends a second request while it is.
sql() { psql "$DB_URL" -qXAt -v ON_ERROR_STOP=1 -c "$1"; }
as_user() { echo "set role authenticated; select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\"}', false)"; }
as_ada=$(as_user "$ADA")
hold() { # hold <sql> [user id]: run it as ada, or the user, in a transaction that stays open 2 more seconds; returns once it has run
  psql "$DB_URL" -qXAt -c "$(as_user "${2:-$ADA}")" -c "begin; $1; select pg_sleep(2) /* smoke hold */; commit" > /dev/null 2>&1 &
  local tries=0
  until [ "$(sql "select count(*) from pg_stat_activity where wait_event = 'PgSleep' and query like '%smoke hold%'")" = 1 ]; do
    sleep 0.1; tries=$((tries + 1)); [ $tries -lt 100 ] || { echo "not ok - held request never ran: $1"; fail=1; return; }
  done
}
meanwhile() { psql "$DB_URL" -qXAt -c "$(as_user "${2:-$ADA}")" -c "$1" > /tmp/smoke.meanwhile 2>&1 || true; wait; } # a second request as ada, or the user, then both finish
check() { if [ "$(sql "$2")" = t ]; then echo "ok - $1"; else echo "not ok - $1"; fail=1; fi; }
lifts() { echo "insert into public.lifts (session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb) select '$1' || i, 'squat', 'Squat', '2026-11-02T18:42:05-08:00', 3300, 215, 3, 5, 237 from generate_series(1, 6000) as i"; }
lines() { echo "insert into public.log_lines (seq, line) select s, format('{\"seq\":%s}', s) from generate_series($1, $2) as s"; }
# The stored log is lines 1 to N with none missing, and the kept count says N.
whole="select count(*) = coalesce(max(seq), 0) and count(*) = coalesce((select lines from private.log_usage where user_id = '$ADA'), 0) from public.log_lines where user_id = '$ADA'"

hold "$(lifts a)"; meanwhile "$(lifts b)"
check 'two uploads of 6,000 lifts at once: the 10,000 row limit holds' "select count(*) <= 10000 from public.lifts where user_id = '$ADA'"
sql "delete from public.lifts where user_id = '$ADA'"

hold "$(lines 4 6)"; meanwhile 'select public.delete_backup()'
check 'delete_backup during an upload: no lines are left without their start' "$whole"
sql "select public.delete_backup()" > /dev/null 2>&1 || sql "delete from public.log_lines where user_id = '$ADA'; delete from private.log_usage where user_id = '$ADA'"
psql "$DB_URL" -qXAt -c "$as_ada" -c "$(lines 1 3)" > /dev/null
hold 'select public.delete_backup()'; meanwhile "$(lines 4 6)"
check 'an upload during delete_backup: the next lines are not kept alone' "$whole"
hold 'select public.delete_backup()'; meanwhile "$(lines 1 3)"
check 'a first upload during delete_backup of an empty backup is whole' "$whole"

# Ada in 9 challenges that have not ended, so one more is her last. Starts and joins sent in pairs must not make 11.
sql "insert into public.friendships (requester, addressee, status) values ('$ADA', '$BEN', 'accepted')"
nine="insert into private.challenges (starter, kind, starts_on, weeks, time_zone) select '$ADA', 'days', current_date + 2, 1, 'America/Los_Angeles' from generate_series(1, 9);
  insert into private.challenge_members (challenge_id, user_id, status) select id, '$ADA', 'joined' from private.challenges where starter = '$ADA'"
open10="select private.open_challenges('$ADA') = 10"
challenge="select public.start_challenge('days', current_date + 2, 1, 'America/Los_Angeles', array['$BEN'::uuid])"
sql "$nine"
hold "$challenge"; meanwhile "$challenge"
check 'two challenges started at once from 9: the limit of 10 holds' "$open10"
sql "delete from private.challenges where starter = '$ADA'"
sql "$nine"
sql "insert into private.challenges (starter, kind, starts_on, weeks, time_zone) select '$BEN', 'days', current_date + 2, 1, 'America/Los_Angeles' from generate_series(1, 2);
  insert into private.challenge_members (challenge_id, user_id, status) select id, '$BEN'::uuid, 'joined' from private.challenges where starter = '$BEN'
  union all select id, '$ADA'::uuid, 'invited' from private.challenges where starter = '$BEN'"
J1=$(sql "select id from private.challenges where starter = '$BEN' order by id limit 1")
J2=$(sql "select id from private.challenges where starter = '$BEN' order by id desc limit 1")
hold "select public.join_challenge('$J1')"; meanwhile "select public.join_challenge('$J2')"
check 'two joins at once from 9: the limit of 10 holds' "$open10"
sql "delete from private.challenges where starter in ('$ADA', '$BEN')"

# Ben joins Ada's challenge while she cancels it. Either way round, it ends cancelled with no one in it,
# and a join that comes second is told the invite is gone.
invite="select public.start_challenge('days', current_date + 2, 1, 'America/Los_Angeles', array['$BEN'::uuid])"
gone() { echo "select not exists (select 1 from private.challenge_members where challenge_id = '$1') and not exists (select 1 from private.challenges where id = '$1')"; }
C=$(psql "$DB_URL" -qXAt -c "$as_ada" -c "$invite" | tail -n 1)
hold "select public.leave_challenge('$C')"; meanwhile "select public.join_challenge('$C')" "$BEN"
check 'a join while the starter cancels: cancelled, no one left in it' "$(gone "$C")"
check 'and the join is told not_invited' "select $(grep -c not_invited /tmp/smoke.meanwhile) = 1"
C=$(psql "$DB_URL" -qXAt -c "$as_ada" -c "$invite" | tail -n 1)
hold "select public.join_challenge('$C')" "$BEN"; meanwhile "select public.leave_challenge('$C')"
check 'the starter cancels while a join is in: cancelled, no one left in it' "$(gone "$C")"
sql "delete from public.friendships where requester = '$ADA'"

# GraphQL would be a second way into the same tables, and the app does not use it: it stays off.
curl -sS -X POST "$API_URL/graphql/v1" -H "apikey: $KEY" -H "Authorization: Bearer $A" -H 'Content-Type: application/json' \
  --data '{"query":"{ __typename }"}' > /tmp/smoke.last
expect 'GraphQL answers no query' 'has("data") | not'

call 'delete backup' 204 "$A" POST rpc/delete_backup
call 'delete account' 204 "$A" POST rpc/delete_account
call 'old token after deletion' 200 "$A" GET 'profiles?select=user_id'
expect 'sees nothing' 'length == 0'

exit $fail
