#!/bin/sh
set -eu

mode=${1:---sqlite}
case "$mode" in
    --sqlite|--sqlite-dispatch) tools="luajit python3" ;;
    --postgres) tools="luajit python3 createdb dropdb psql" ;;
    *) echo "Usage: $0 [--sqlite|--sqlite-dispatch|--postgres]" >&2; exit 2 ;;
esac
if [ "$mode" != --sqlite-dispatch ]; then tools="$tools openresty curl"; fi
for tool in $tools; do
    command -v "$tool" >/dev/null || { echo "Missing benchmark dependency: $tool" >&2; exit 1; }
done
root=$(CDPATH= cd "$(dirname "$0")/../../.." && pwd)
cd "$root"
. scripts/lua_path.sh
runtime=$(mktemp -d)
created=false
server=
export PGHOST=${PGHOST:-127.0.0.1}
export PGUSER=${PGUSER:-$(id -un)}
export PGDATABASE="luxid_write_$(date +%s)_$$"
cleanup() {
    status=$?
    if [ -n "$server" ]; then
        kill -TERM "$server" 2>/dev/null || :
        wait "$server" 2>/dev/null || :
    fi
    if [ "$created" = true ]; then
        dropdb --maintenance-db=postgres "$PGDATABASE" || status=1
    fi
    rm -rf "$runtime"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
if [ "$mode" = --postgres ]; then
    unset LUXID_SQLITE_PATH
    luajit -e 'require("pgmoon")'
    createdb --maintenance-db=postgres "$PGDATABASE"
    created=true
else
    export LUXID_SQLITE_PATH="$runtime/issues.db"
    luajit -e 'local db=require("engine.database.database"); assert(db.query("PRAGMA journal_mode=WAL")[1].journal_mode=="wal")'
fi
./bin/luxid migrate
token=$(luajit -e 'local user = require("examples.users.model"):create({name = "Benchmark"}); print(require("engine.auth.auth").issue(user.id))')
export LUXID_WRITE_TOKEN="$token"
if [ "$mode" = --sqlite-dispatch ]; then
    python3 benchmarks/workloads/issues/issues-write.py --dispatch
    exit
fi
mkdir "$runtime/logs"
ln -s "$root" "$runtime/source"
sed -e 's/@PORT@/18083/' -e 's/@DOTENV_DIRECTIVES@//' -e 's/@DOTENV_HTTP_DIRECTIVES@//' -e 's|access_log /dev/stderr;|access_log off;|' config/openresty/serve.conf > "$runtime/nginx.conf"
openresty -e stderr -p "$runtime/" -c nginx.conf > "$runtime/server.log" 2>&1 &
server=$!
tries=0
until [ -s "$runtime/logs/nginx.pid" ] && curl -q --noproxy '*' -fsS --max-time 1 http://127.0.0.1:18083/issues >/dev/null 2>&1; do
    tries=$((tries + 1))
    if ! kill -0 "$server" 2>/dev/null || [ "$tries" -ge 50 ]; then
        cat "$runtime/server.log" >&2
        exit 1
    fi
    sleep 0.1
done
python3 benchmarks/workloads/issues/issues-write.py || { cat "$runtime/server.log" >&2; exit 1; }
