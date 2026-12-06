#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
. scripts/lua_path.sh

runtime=$(mktemp -d)
trap 'rm -rf "$runtime"' EXIT
export LUXID_SQLITE_PATH="$runtime/test.db"
export LUA_INIT='os.time = function() return 1800000000 end'
./bin/luxid migrate
active_token=$(luajit - <<'LUA'
local auth = require("engine.auth.auth")
local user = require("examples.users.model"):create({ name = "Prune test" })
local db = require("engine.database.database")
local digest = require("engine.database.drivers.sqlite_token").digest
for offset = -1, 1 do
    local token = auth.issue(user.id)
    db.query("UPDATE luxid_api_tokens SET expires_at = $1 WHERE digest = $2", os.time() + offset, digest(token))
    if offset == 1 then print(token) end
end
LUA
)
test "$(./bin/luxid tokens prune)" = "2 tokens pruned"
LUXID_TEST_TOKEN="$active_token" luajit - <<'LUA'
local token = assert(os.getenv("LUXID_TEST_TOKEN"))
local client = require("engine.testing.test").client(require("engine.core.project").load()):bearer(token)
assert(client:post("/issues", { title = "Still authorized" }).status == 201)
LUA
test "$(./bin/luxid tokens prune)" = "0 tokens pruned"
export LUA_INIT='os.time = function() return 1800000001 end'
test "$(./bin/luxid tokens prune)" = "1 token pruned"
echo "Token pruning checks passed"
