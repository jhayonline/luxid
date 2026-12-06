import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing, ExitStack
import http.client
from pathlib import Path
import shutil
import tempfile
import threading

from host import ROOT, database, nginx, request, run, server, sql


def fixture(directory):
    cli = ROOT / "bin/luxid"
    run([cli, "new", "app"], cwd=directory)
    app = directory / "app"
    run([cli, "gen", "auth"], cwd=app)
    run([cli, "gen", "controller", "issues"], cwd=app)
    for name, target in (("model", "models/issues"), ("controller", "controllers/issues"),
                         ("policy", "services/issues_policy")):
        text = (ROOT / "examples/issues" / (name + ".lua")).read_text()
        (app / "src" / (target + ".lua")).write_text(
            text.replace("examples.users.model", "src.models.auth")
                .replace("examples.issues.model", "src.models.issues"))
    (app / "src/tests/issues.lua").write_text('''local client = require("engine.testing.test").client(require("engine.core.project").load())
local response = client:get("/issues")
assert(response.status == 200 and response.is_page and #response.body.data == 0)
''')
    first = next((ROOT / "examples/issues/migrations").glob("*_create_issues.lua")).read_text()
    next((app / "src/migrations").glob("*_create_issues.lua")).write_text(first.replace(
        "columns:id()", 'columns:id()\n        columns:integer("author_id"):nullable():references("users")'))
    shutil.copy(ROOT / "benchmarks/release/probes.lua", app / "probes.lua")
    application = app / "src/application.lua"
    application.write_text(application.read_text().replace("return app", '''app:policy(require("src.models.issues"), require("src.services.issues_policy"))
app:mount("/probe", require("probes"))
return app
''', 1))
    return app


def live_flow(port, server_log):
    with closing(http.client.HTTPConnection("127.0.0.1", port, timeout=10)) as conn:
        def call(method, path, status, body=None, token=None):
            actual, data, _ = request(conn, method, path, body, token)
            if actual != status:
                raise AssertionError((method, path, actual, status, body, server_log.read_text()[-4000:]))
            return data
        sam, lee = [call("POST", "/tokens", 201, {"email": name+"@example.test", "password":"test password"})["token"]
                    for name in ("sam", "lee")]
        call("POST", "/issues", 401, {"title": "anonymous"})
        call("POST", "/issues", 422, {}, sam)
        issue = call("POST", "/issues", 201, {"title": "Created over HTTP"}, sam)
        path = "/issues/" + str(issue["id"])
        assert call("GET", path, 200) == issue
        call("PATCH", path, 403, {"title": "Other owner"}, lee)
        call("DELETE", "/tokens/current", 204, token=sam)
        call("POST", "/issues", 401, {"title": "revoked"}, sam)
        assert call("GET", path, 200) == issue


def multiworker(port, env):
    with ExitStack() as stack:
        peers = {}
        for _ in range(128):
            conn = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
            _, _, headers = request(conn, "GET", "/missing")
            pid = headers["X-Luxid-Worker"]
            assert pid
            if pid in peers:
                conn.close()
            else:
                stack.callback(conn.close)
                peers[pid] = conn
            if len(peers) == 2:
                break
        assert len(peers) == 2, "could not pin keep-alive clients to two distinct workers"
        for index in range(11):
            pid, conn = list(peers.items())[index % 2]
            password = "test password" if index < 2 else "wrong"
            status, body, headers = request(conn, "POST", "/tokens", {"email": "sam@example.test", "password": password})
            assert headers["X-Luxid-Worker"] == pid
            if index < 2:
                assert status == 201 and len(body["token"]) == 64
            else:
                assert status == (401 if index < 10 else 429)
        assert 1 <= int(headers["Retry-After"]) <= 60
    def one(index):
        marker = ("rollback" if index % 2 else "commit") + str(index)
        with closing(http.client.HTTPConnection("127.0.0.1", port, timeout=15)) as conn:
            status, body, _ = request(conn, "POST", "/probe/isolation/" + marker, {})
            assert status == (500 if index % 2 else 201)
            if index % 2 == 0:
                assert body == {"marker":marker}
    with ThreadPoolExecutor(8) as pool:
        list(pool.map(one, range(16)))
    assert int(sql(env, "SELECT count(*) FROM issues WHERE title LIKE 'commit%'")) == 8
    assert int(sql(env, "SELECT count(*) FROM issues WHERE title LIKE 'rollback%'")) == 0
    print("Two worker PIDs shared one sign-in quota; 8 commits and 8 rollbacks verified", flush=True)


def saturation(port, env):
    barrier = threading.Barrier(48)
    def hold(_):
        with closing(http.client.HTTPConnection("127.0.0.1", port, timeout=12)) as conn:
            barrier.wait(timeout=10)
            return request(conn, "GET", "/probe/hold")[0]
    with ThreadPoolExecutor(48) as pool:
        pending = [pool.submit(hold, i) for i in range(48)]
        peak = 0
        while not all(f.done() for f in pending):
            peak = max(peak, int(sql(env, "SELECT count(*) FROM pg_stat_activity WHERE datname=current_database() "
                                     "AND state='active' AND query='SELECT pg_sleep(0.75)'")))
        statuses = Counter(f.result() for f in pending)
    print(f"PostgreSQL pool under 48 simultaneous requests: peak active {peak}, HTTP statuses {dict(statuses)}", flush=True)
    assert peak == 10 and statuses[500] > 0 and statuses[200] > 0 and statuses[200] + statuses[500] == 48
    with closing(http.client.HTTPConnection("127.0.0.1", port, timeout=10)) as conn:
        assert request(conn, "GET", "/probe/hold")[0] == 200


def verify(kind, port):
    with tempfile.TemporaryDirectory() as temp:
        directory = Path(temp)
        app = fixture(directory)
        with database(kind, directory) as env:
            env["LUXID_DATABASE"] = kind
            cli = ROOT / "bin/luxid"
            run([cli, "test"], cwd=app, env=env)
            run([cli, "migrate"], cwd=app, env=env)
            for name in ("sam", "lee"):
                run([cli, "user", "create", name+"@example.test", name], input="test password\n", cwd=app, env=env)
            with server([cli, "dev", "--port", str(port)], app, env, directory, port, "/missing"):
                live_flow(port, directory / "server.log")
                assert int(sql(env, "SELECT count(*) FROM issues")) == 1
                if kind == "postgres":
                    saturation(port, env)
                    assert "too many waiting connect operations" in (directory / "server.log").read_text()
            init = '''assert(ngx.run_worker_thread)
            package.loaded["engine.auth.password"] = setmetatable({}, {__index = function() error("password work ran inline") end})
            require("engine.core.project").load()
            require("engine.runtime.openresty")'''
            with server(nginx(directory, app, port, workers=2, init=init), app, env, directory, port, "/missing"):
                multiworker(port, env)
            run(["luajit", ROOT / "tests/unit/database/eager-load.lua"], cwd=ROOT, env=env)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("database", choices=["sqlite", "postgres"])
    parser.add_argument("--port", type=int, default=18084)
    args = parser.parse_args()
    verify(args.database, args.port)
