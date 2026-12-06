#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
. scripts/lua_path.sh
unset LUXID_SQLITE_PATH

for tool in createdb dropdb luajit openresty python3; do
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
luajit -e 'local db = require("engine.database.database"); assert(#db.query("SELECT 1 FROM information_schema.columns WHERE table_schema = current_schema() AND table_name = $1 AND column_name = $2", "luxid_api_tokens", "expires_at") == 0); assert(require("examples.issues.model"):find(1).title == "First issue")'
test "$(./bin/luxid migrate)" = "1 migration applied"
mkdir "$runtime/logs"
ln -s "$PWD" "$runtime/source"
openresty -p "$runtime/" -c "$PWD/examples/issues/nginx.conf"
server_started=true
python3 - <<'PY'
import json
from urllib.error import HTTPError
from urllib.request import urlopen

def get(path):
    with urlopen("http://127.0.0.1:18081" + path, timeout=5) as response:
        return json.load(response)

assert get("/issues/1") == {"id": 1, "title": "First issue", "status": "closed"}
assert get("/issues") == {"data": [], "next_cursor": None}
try:
    get("/issues/2")
except HTTPError as error:
    assert error.code == 404
else:
    raise AssertionError("Expected 404")
PY
luajit -e 'local user = require("examples.users.model"):create({name = "Sam"}); require("engine.auth.auth").add_credentials(user.id, "http@example.test", "smoke test passphrase")'
LUXID_TEST_TOKEN=$(python3 - <<'PYLOGIN'
import json
from urllib.error import HTTPError
from urllib.request import Request, urlopen

request = Request("http://127.0.0.1:18081/tokens",
                  data=json.dumps({"email": "http@example.test", "password": "smoke test passphrase"}).encode(),
                  headers={"Content-Type": "application/json"})
with urlopen(request, timeout=5) as response:
    assert response.status == 201
    print(json.load(response)["token"])
for attempt in range(2, 12):
    request = Request("http://127.0.0.1:18081/tokens", data=b"{}",
                      headers={"Content-Type": "application/json"})
    try:
        urlopen(request, timeout=5)
    except HTTPError as error:
        with error:
            if attempt <= 10:
                assert error.code == 422
            else:
                assert error.code == 429 and 1 <= int(error.headers["Retry-After"]) <= 60
    else:
        raise AssertionError("Expected rejected sign-in")
PYLOGIN
)
export LUXID_TEST_TOKEN
export LUXID_SIBLING_TOKEN=$(luajit -e 'print(require("engine.auth.auth").issue(1))')
export LUXID_OTHER_TOKEN=$(luajit -e 'local user = require("examples.users.model"):create({name = "Lee"}); print(require("engine.auth.auth").issue(user.id))')
python3 - <<'PYTHON'
import json
import os
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

url = "http://127.0.0.1:18081/issues"
headers = {"Content-Type": "application/json"}
credential = {"Authorization": "Bearer " + os.environ["LUXID_TEST_TOKEN"]}

def send(body, extra_headers, path="", method="POST"):
    request = Request(url + path, data=body, headers={**headers, **extra_headers}, method=method)
    try:
        response = urlopen(request, timeout=5)
    except HTTPError as error:
        response = error
    with response:
        return response.status, json.load(response)

assert send(b"{}", {})[0] == 401
assert send(b"{", credential)[0] == 400
assert send(b"[]", credential)[0] == 400
assert send(b"{}", {**credential, "Content-Type": "text/plain"})[0] == 415
assert send(b"{}", credential)[0] == 422
assert send(b'{"title":"Open issue","author_id":999}', credential) == (
    201, {"id": 2, "title": "Open issue", "status": "open"}
)
with urlopen(url, timeout=5) as response:
    assert json.load(response) == {"data": [{"id": 2, "title": "Open issue", "status": "open", "author": {"id": 1, "name": "Sam"}}], "next_cursor": None}
path = "/2/close"
assert send(b"", {}, path)[0] == 401
assert send(b"", credential, "/999/close")[0] == 404
other = {"Authorization": "Bearer " + os.environ["LUXID_OTHER_TOKEN"]}
def edit(fields, auth):
    return send(json.dumps(fields).encode(), auth, "/2", method="PATCH")

assert edit({"description": "Keep"}, credential)[1]["description"] == "Keep"
assert edit({"description": None}, other)[0] == 403
assert edit({"title": "Renamed"}, credential)[1]["description"] == "Keep"
assert edit({"title": None}, credential)[0] == 422
assert edit({"title": "Discard", "author_id": 2}, credential)[0] == 422
with urlopen(url + "/2", timeout=5) as response:
    assert json.load(response) == {"id": 2, "title": "Renamed", "description": "Keep", "status": "open"}
assert edit({"description": None}, credential) == (200, {"id": 2, "title": "Renamed", "status": "open"})
assert send(b"", other, path)[0] == 403
with urlopen(url + "/2", timeout=5) as response:
    assert json.load(response)["status"] == "open"
closed = (200, {"id": 2, "title": "Renamed", "status": "closed"})
assert send(b"", credential, path) == closed
assert send(b"", credential, path) == closed
with urlopen(url, timeout=5) as response:
    assert json.load(response) == {"data": [], "next_cursor": None}

ids = []
for index in range(21):
    status, issue = send(json.dumps({"title": f"Page {index}"}).encode(), credential)
    assert status == 201
    ids.append(issue["id"])

with urlopen(url, timeout=5) as response:
    first = json.load(response)
assert [row["id"] for row in first["data"]] == ids[:0:-1]
assert isinstance(first["next_cursor"], str)
assert send(b'{"title":"New between pages"}', credential)[0] == 201
with urlopen(url + "?" + urlencode({"after": first["next_cursor"]}), timeout=5) as response:
    second = json.load(response)
assert [row["id"] for row in second["data"]] == ids[:1] and second["next_cursor"] is None
try:
    urlopen(url + "?after=bad", timeout=5)
except HTTPError as error:
    assert error.code == 400
else:
    raise AssertionError("Expected 400")

revoke = Request("http://127.0.0.1:18081/tokens/current", headers=credential, method="DELETE")
with urlopen(revoke, timeout=5) as response:
    assert response.status == 204 and response.read() == b""
assert send(b'{"title":"Revoked"}', credential)[0] == 401
sibling = {"Authorization": "Bearer " + os.environ["LUXID_SIBLING_TOKEN"]}
assert send(b'{"title":"Still active"}', sibling)[0] == 201
PYTHON
luajit tests/integration/issues-client.lua
echo "Migration replay, persistence and HTTP checks passed"
