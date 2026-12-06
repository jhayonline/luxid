import contextlib
import getpass
import http.client
import json
import os
from pathlib import Path
import signal
import socket
import sqlite3
import subprocess
import time
import uuid

ROOT = Path(__file__).resolve().parents[2]


def run(args, **kwargs):
    return subprocess.run(args, check=True, text=True, **kwargs)


def output(args, **kwargs):
    return run(args, stdout=subprocess.PIPE, **kwargs).stdout.strip()


@contextlib.contextmanager
def database(kind, directory):
    env = os.environ.copy()
    if kind == "sqlite":
        env["LUXID_SQLITE_PATH"] = str(directory / "database.sqlite")
        with contextlib.closing(sqlite3.connect(env["LUXID_SQLITE_PATH"])) as db:
            assert db.execute("PRAGMA journal_mode=WAL").fetchone()[0] == "wal"
        yield env
    else:
        env.pop("LUXID_SQLITE_PATH", None)
        env.setdefault("PGHOST", "127.0.0.1")
        env.setdefault("PGUSER", getpass.getuser())
        name = "luxid_release_" + uuid.uuid4().hex
        env["PGDATABASE"] = name
        run(["createdb", "--maintenance-db=postgres", name], env=env)
        try:
            yield env
        finally:
            run(["dropdb", "--maintenance-db=postgres", name], env=env)


def sql(env, statement):
    if "LUXID_SQLITE_PATH" in env:
        with contextlib.closing(sqlite3.connect(env["LUXID_SQLITE_PATH"])) as db, db:
            row = db.execute(statement).fetchone()
            return row[0] if row else None
    return output(["psql", "-XAt", "-v", "ON_ERROR_STOP=1", "-c", statement], env=env)


def request(conn, method, path, body=None, token=None):
    headers = {}
    if token:
        headers["Authorization"] = "Bearer " + token
    if body is not None:
        headers["Content-Type"] = "application/json"
    conn.request(method, path, None if body is None else json.dumps(body), headers)
    response = conn.getresponse()
    data = response.read()
    return response.status, json.loads(data) if data else None, response.headers


@contextlib.contextmanager
def server(command, cwd, env, directory, port, ready_path):
    with socket.socket() as probe:
        probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        probe.bind(("127.0.0.1", port))
    log = directory / "server.log"
    with log.open("w") as stream:
        proc = subprocess.Popen(command, cwd=cwd, env=env, stdout=stream, stderr=stream, start_new_session=True)
    try:
        for _ in range(100):
            if proc.poll() is not None:
                raise RuntimeError(log.read_text()[-4000:])
            try:
                with contextlib.closing(http.client.HTTPConnection("127.0.0.1", port, timeout=1)) as conn:
                    request(conn, "GET", ready_path)
                break
            except OSError:
                time.sleep(.1)
        else:
            raise RuntimeError("server did not become ready: " + log.read_text()[-4000:])
        yield proc
    finally:
        if proc.poll() is None:
            os.killpg(proc.pid, signal.SIGTERM)
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                os.killpg(proc.pid, signal.SIGKILL)
                proc.wait()


def nginx(directory, source, port, workers=1, init=None, handler=None):
    prefix = directory / ("nginx-" + uuid.uuid4().hex)
    prefix.mkdir()
    (prefix / "source").symlink_to(source, target_is_directory=True)
    (prefix / "logs").mkdir()
    config = (ROOT / "config/openresty/serve.conf").read_text().replace("@PORT@", str(port))
    config = config.replace("@DOTENV_DIRECTIVES@", "").replace("@DOTENV_HTTP_DIRECTIVES@", "")
    config = config.replace("access_log /dev/stderr;", "access_log off;")
    if workers > 1:
        config = config.replace("master_process off;", "master_process on;")
        config = config.replace("worker_processes 1;", f"worker_processes {workers};")
        config = config.replace("default_type application/json;", 'default_type application/json;\n        add_header X-Luxid-Worker $pid always;')
    if init is not None:
        config = config.replace('require("engine.core.project").load()\n        require("engine.runtime.openresty")', init)
    if handler is not None:
        config = config.replace('require("engine.runtime.openresty").serve(require("engine.core.project").load())', handler)
    (prefix / "nginx.conf").write_text(config)
    return ["openresty", "-e", "stderr", "-p", str(prefix) + "/", "-c", "nginx.conf"]
