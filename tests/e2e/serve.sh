#!/bin/sh
set -eu
unset LUXID_SQLITE_PATH
export LUXID_DATABASE=sqlite

root=$(cd "$(dirname "$0")/../.." && pwd)
app=$(mktemp -d)
server=
stop_server() {
    if [ -n "$server" ]; then
        kill -TERM "$server" 2>/dev/null || :
        wait "$server" 2>/dev/null || :
        server=
    fi
}
cleanup() {
    stop_server
    rm -rf "$app"
}
trap cleanup EXIT
trap 'exit 1' INT TERM
cd "$app"
"$root/bin/luxid" new tracker
cd tracker
"$root/bin/luxid" gen controller projects
"$root/bin/luxid" test
port=${LUXID_TEST_PORT:-18082}
"$root/bin/luxid" dev --port "$port" > pending.log 2>&1 &
server=$!
tries=0
until rg -F '1 unapplied migration. Run `luxid migrate`' pending.log; do
    kill -0 "$server" || { cat pending.log >&2; exit 1; }
    tries=$((tries + 1))
    [ "$tries" -lt 30 ] || { cat pending.log >&2; exit 1; }
    sleep 0.1
done
stop_server
test ! -e storage/development.sqlite3

"$root/bin/luxid" migrate
"$root/bin/luxid" dev --port "$port" > current.log 2>&1 &
server=$!
tries=0
until curl -fsS -o body -w '%{http_code}' "http://127.0.0.1:$port/projects" > status; do
    kill -0 "$server"
    tries=$((tries + 1))
    [ "$tries" -lt 30 ] || exit 1
    sleep 0.1
done
test "$(cat status)" = 200
test "$(cat body)" = '[]'
rg -Fx "$("$root/bin/luxid" --version)" current.log
if rg 'unapplied migration|could not check migration status' current.log; then exit 1; fi
