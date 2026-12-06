#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
. scripts/lua_path.sh
unset LUXID_SQLITE_PATH

for tool in createdb dropdb luajit openresty; do
    command -v "$tool" >/dev/null || { echo "Missing dependency: $tool" >&2; exit 1; }
done
luajit -e 'require("pgmoon")'
runtime=$(mktemp -d)
database_created=false
server_started=false
export PGHOST=${PGHOST:-127.0.0.1}
export PGUSER=${PGUSER:-$(id -un)}
export PGDATABASE="luxid_test_$(date +%s)_$$"
cleanup() {
    if [ "$server_started" = true ]; then
        openresty -p "$runtime/" -c "$PWD/examples/issues/nginx.conf" -s stop
    fi
    if [ "$database_created" = true ]; then dropdb --force "$PGDATABASE"; fi
    rm -rf "$runtime"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
createdb "$PGDATABASE"
database_created=true
test "$(./bin/luxid migrate)" = "6 migrations applied"
test "$(./bin/luxid migrate)" = "0 migrations applied"
luajit -e 'local Issue = require("examples.issues.model"); local issue = Issue:create({title = "First issue"}); assert(issue.id == 1); issue:close()'
luajit -e 'assert(require("examples.issues.model"):find(1).status == "closed")'
test "$(./bin/luxid migrate rollback)" = "1 migration rolled back"
luajit -e 'local db = require("luxid.database.database"); assert(#db.query("SELECT 1 FROM information_schema.columns WHERE table_schema = current_schema() AND table_name = $1 AND column_name = $2", "luxid_api_tokens", "expires_at") == 0); assert(require("examples.issues.model"):find(1).title == "First issue")'
test "$(./bin/luxid migrate)" = "1 migration applied"
mkdir "$runtime/logs"
ln -s "$PWD" "$runtime/source"
openresty -p "$runtime/" -c "$PWD/examples/issues/nginx.conf"
server_started=true
luajit tests/e2e/issues-http.lua
luajit tests/integration/issues-client.lua
echo "Migration replay, persistence and HTTP checks passed"
