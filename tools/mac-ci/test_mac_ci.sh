#!/usr/bin/env bash
# Runs `mac-ci watch` with a made-up GitHub. Only the owner's pull requests from this repo may reach the Mac,
# and each of them gets a status at once and a build in turn, also when it was already open or is opened again.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d); pid=
trap '[ -z "$pid" ] || kill "$pid" 2>/dev/null; touch "$t/release"; wait; rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/home/repo"
cat > "$t/bin/gh" <<'G'
#!/bin/bash
case $2 in
  */statuses/*) echo "${2##*/} $4" >> "$T/posted" ;;
  *state=open*) jq -r "$4" "$T/open.json" ;;
esac
G
# A build is the fetch of its head, which lasts until the test releases it. No head changes anything for iOS.
cat > "$t/bin/git" <<'G'
#!/bin/bash
case " $* " in
  *' fetch '*) echo "${@: -1}" >> "$T/built"; until [ -e "$T/release" ]; do /bin/sleep 0.1; done ;;
  *' merge-base '*) echo base ;;
esac
G
printf '#!/bin/bash\nexec /bin/sleep 0.1\n' > "$t/bin/sleep"
chmod +x "$t"/bin/*
pr() { printf '{"number":%s,"head":{"sha":"%s","repo":%s},"user":{"login":"%s"}}' "$1" "$2" "$3" "$4"; }
opened() { local IFS=,; echo "[$*]" > "$t/new.json"; mv "$t/new.json" "$t/open.json"; }
fail() { echo "FAIL $1"; head -50 "$t/posted" "$t/built" "$t/watch.log"; exit 1; }
until_() { local what=$1; shift; for _ in {1..100}; do ! "$@" 2>/dev/null || return 0; /bin/sleep 0.1; done; fail "$what"; }
repo='{"full_name":"ericxu1070/workout-tracker"}' fork='{"full_name":"stranger/workout-tracker"}'
one=$(pr 1 sha1 "$repo" ericxu1070) two=$(pr 2 sha2 "$repo" ericxu1070) three=$(pr 3 sha3 "$repo" ericxu1070)
others=("$(pr 4 bad4 "$fork" stranger)" "$(pr 5 bad5 "$fork" ericxu1070)" "$(pr 6 bad6 "$repo" stranger)" "$(pr 7 bad7 null stranger)")

opened "$one" "$two" "$three" "${others[@]}"
T=$t MAC_CI_HOME=$t/home PATH=$t/bin:$PATH "$here/mac-ci" watch > "$t/watch.log" 2>&1 & pid=$!
until_ 'a head that waits has a status' grep -qx 'sha3 state=pending' "$t/posted"
until_ 'a pull request that was already open is built' grep -qx sha1 "$t/built"
opened "$one" "$two" "${others[@]}"  # 3 is closed before its turn
/bin/sleep 0.5; [ "$(cat "$t/built")" = sha1 ] || fail 'one build at a time'
touch "$t/release"
until_ 'the next head is built' grep -qx 'sha2 state=success' "$t/posted"
/bin/sleep 0.5; ! grep -q sha3 "$t/built" || fail 'a closed pull request is not built'
opened "$one" "$two" "$three" "${others[@]}"
until_ 'a pull request that is opened again is built' grep -qx 'sha3 state=success' "$t/posted"
/bin/sleep 0.5; [ "$(sort "$t/built" | xargs)" = 'sha1 sha2 sha3' ] || fail 'each head is built once, and nobody else gets one'
! grep -q bad "$t/posted" || fail 'nobody else gets a status'
echo "ok: only the owner's open pull requests from this repo run on the Mac, each head once"
