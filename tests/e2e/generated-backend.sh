#!/bin/sh
set -eu

root=$(cd "$(dirname "$0")/../.." && pwd)
runtime=$(mktemp -d)
trap 'rm -rf "$runtime"' EXIT
cd "$runtime"
"$root/bin/luxid" new tracker > created.log
cat created.log
rg -Fx "$("$root/bin/luxid" --version)" created.log
cd tracker
rg -Fx '# tracker' README.md
rg -Fx 'luxid migrate' README.md
test ! -e engine && test ! -L engine
test ! -e luxid && test ! -L luxid
test -f .luxid/current/src/luxid/VERSION
test ! -e .luxid/current/src/engine
test -f .env && test -f .env.example
for directory in controllers migrations models policies jobs tests services factories seeders requests; do
    test -d "src/$directory"
done
"$root/bin/luxid" gen controller todos
"$root/bin/luxid" gen auth
cp src/application.lua "$runtime/mounted.lua"
if "$root/bin/luxid" gen auth 2>/dev/null; then exit 1; fi
cmp src/application.lua "$runtime/mounted.lua"
export LUA_PATH="./?.lua;.luxid/current/src/?.lua;${LUA_PATH:-;;}"
export LUXID_SQLITE_PATH="$runtime/development.db"
"$root/bin/luxid" test
test ! -e "$LUXID_SQLITE_PATH"
"$root/bin/luxid" migrate
printf '%s\n' 'initial passphrase' | "$root/bin/luxid" user create member@example.test Member
if printf '%s\n' 'other passphrase' | "$root/bin/luxid" user create MEMBER@example.test Duplicate 2>/dev/null; then exit 1; fi
luajit - <<'LUA'
local client = require("luxid.testing.test").client(require("luxid.core.project").load())
local login = { email = "member@example.test", password = "initial passphrase" }
local member = client:bearer(client:post("/tokens", login).body.token)
assert(require("src.models.auth"):count() == 1)
assert(member:patch("/me/password", { current_password = "wrong", password = "changed passphrase" }).status == 401)
assert(member:get("/me").status == 200)
assert(member:patch("/me/password", { current_password = login.password, password = "changed passphrase" }).status == 204)
assert(member:get("/me").status == 401)
assert(client:post("/tokens", login).status == 401)
login.password = "changed passphrase"
assert(client:post("/tokens", login).status == 201)
LUA
printf '%s\n' 'reset passphrase' | "$root/bin/luxid" user reset-password member@example.test
luajit - <<'LUA'
local db = require("luxid.database.database")
assert(db.query("SELECT COUNT(*) AS n FROM luxid_api_tokens")[1].n == 0)
local client = require("luxid.testing.test").client(require("luxid.core.project").load())
assert(client:post("/tokens", { email = "member@example.test", password = "changed passphrase" }).status == 401)
assert(client:post("/tokens", { email = "member@example.test", password = "reset passphrase" }).status == 201)
LUA
luajit "$root/tests/unit/database/record-fields.lua"
mkdir "$runtime/original"
cp -R src "$runtime/original/"
cp README.md "$runtime/original/"
mkdir -p "$runtime/release/src"
cp -R "$root/bin" "$root/scripts" "$root/config" "$root/resources" "$runtime/release/"
cp -R "$root/src/luxid" "$runtime/release/src/luxid"
printf '%s\n' 'fixture.2' > "$runtime/release/src/luxid/VERSION"
"$runtime/release/bin/luxid" upgrade .
test "$("$root/bin/luxid" --version)" = "Luxid fixture.2"
"$runtime/release/bin/luxid" upgrade .
"$root/bin/luxid" routes
test "$("$root/bin/luxid" migrate)" = "0 migrations applied"
"$root/bin/luxid" test
diff -r src "$runtime/original/src"
cmp README.md "$runtime/original/README.md"
cd "$runtime"
mkdir -p old-bundle/src old-bundle/.luxid/releases/bundled/engine
cd old-bundle
ln -s releases/bundled .luxid/current
printf '#!/bin/sh\nprintf "Luxid old-bundle\\n"\n' > .luxid/current/luxid
chmod +x .luxid/current/luxid
cat > src/application.lua <<'LUA'
local App = require("engine.core.app")
local Router = require("engine.http.router")
assert(App == require("luxid.core.app"))
assert(require("engine.cli.agent") == require("luxid.cli.agent"))
local app = App.new()
local routes = Router.new()
routes:get("/previous", function(context)
    return context:json({ ready = true })
end)
app:mount("/", routes)
return app
LUA
test "$("$root/bin/luxid" --version)" = "Luxid old-bundle"
"$runtime/release/bin/luxid" upgrade .
test "$("$root/bin/luxid" --version)" = "Luxid fixture.2"
test ! -e engine && test ! -L engine
test ! -e luxid && test ! -L luxid
"$root/bin/luxid" routes | rg -F /previous
cd "$runtime"
mkdir flat
cd flat
mkdir engine features
printf '#!/bin/sh\nexit 0\n' > luxid
chmod +x luxid
cp luxid "$runtime/original-flat-cli"
cat > application.lua <<'LUA'
local app = require("engine.app").new()
assert(require("engine.app") == require("luxid.core.app"))
return app
LUA
"$runtime/release/bin/luxid" upgrade .
./luxid gen auth
test "$("$root/bin/luxid" --version)" = "Luxid fixture.2"
cmp .luxid/legacy/luxid "$runtime/original-flat-cli"
test -f features/auth/controller.lua
"$root/bin/luxid" test
echo "Generated backend and upgrade checks passed"
