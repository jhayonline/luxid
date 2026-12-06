import json
import os
import select
import sqlite3
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CLI = ROOT / "bin/luxid"
VERSION_KEY = "io.modelcontextprotocol/protocolVersion"


def cli(cwd, *arguments):
    return subprocess.check_output([CLI, *arguments], cwd=cwd, text=True, env=ENV)


def request(identifier, method, params=None):
    packet = {"jsonrpc": "2.0", "id": identifier, "method": method}
    if params is not None:
        packet["params"] = params
    return packet


def tool(identifier, name, arguments=None, modern=False):
    params = {"name": name, "arguments": arguments or {}}
    if modern:
        params["_meta"] = {VERSION_KEY: "2026-07-28"}
    return request(identifier, "tools/call", params)


def exchange(folder, app, *packets):
    frames = [packet if isinstance(packet, str) else json.dumps(packet) for packet in packets]
    output = subprocess.run(
        ["../bin/luxid", "agent", "mcp", str(app)],
        cwd=folder,
        input="\n".join(frames) + "\n",
        capture_output=True,
        text=True,
        timeout=15,
        check=True,
        env=ENV,
    )
    messages = [json.loads(line) for line in output.stdout.splitlines()]
    return {message["id"]: message for message in messages}, output.stderr


ENV = os.environ.copy()
ENV.pop("LUXID_SQLITE_PATH", None)
ENV["LUXID_DATABASE"] = "sqlite"
ENV["LUXID_ENV"] = "development"

with tempfile.TemporaryDirectory() as scratch:
    folder = Path(scratch)
    cli(folder, "new", "tracker")
    app = folder / "tracker"
    instructions = app / "AGENTS.md"
    assert "luxid routes" in instructions.read_text()
    instructions.write_text("# Project rules\n")
    assert "already exists" in cli(app, "agent", "install")
    assert instructions.read_text() == "# Project rules\n"
    instructions.unlink()
    cli(app, "agent", "install")
    assert "luxid routes" in instructions.read_text()
    assert "Routing and middleware" in cli(app, "agent", "docs", "routing")
    cli(app, "gen", "controller", "todos")

    entry = app / "src/application.lua"
    entry.write_text('print("App startup output")\n' + entry.read_text())
    (folder / "bin").symlink_to(ROOT / "bin")
    caller = folder / "caller"
    caller.mkdir()
    client_meta = {"_meta": {VERSION_KEY: "2026-07-28"}}
    responses, diagnostics = exchange(
        caller, app,
        "{invalid",
        request(1, "server/discover", client_meta),
        request(2, "tools/list", client_meta),
        tool(3, "project_info", modern=True),
        tool(4, "list_routes", modern=True),
        tool(5, "list_migrations", modern=True),
        tool(6, "database_schema", modern=True),
        tool(7, "search_docs", {"query": "middleware"}, modern=True),
        tool(8, "read_docs", {"topic": "routing"}, modern=True),
        tool(9, "read_docs", {"topic": "../../.env"}, modern=True),
        request(10, "ping", {"_meta": {VERSION_KEY: "2099-01-01"}}),
        tool(11, "search_docs", {"query": "zzznoresult"}, modern=True),
    )
    assert "App startup output" in diagnostics
    assert responses[None]["error"]["code"] == -32700
    assert "2026-07-28" in responses[1]["result"]["supportedVersions"]
    assert responses[1]["result"]["resultType"] == "complete"
    assert all(entry["annotations"]["readOnlyHint"] for entry in responses[2]["result"]["tools"])
    assert responses[3]["result"]["structuredContent"]["database"] == "sqlite"
    assert responses[4]["result"]["structuredContent"]["routes"] == [{"method": "GET", "path": "/todos"}]
    assert responses[5]["result"]["structuredContent"]["migrations"][0].endswith("_create_todos")
    assert responses[6]["result"]["isError"]
    assert responses[7]["result"]["structuredContent"]["topics"][0]["topic"] == "routing"
    assert "function Todos.route()" in responses[8]["result"]["structuredContent"]["markdown"]
    assert responses[9]["result"]["isError"]
    assert responses[10]["error"]["code"] == -32022
    assert responses[11]["result"]["structuredContent"]["topics"] == []

    database = app / "storage/development.sqlite3"
    assert not database.exists()
    cli(app, "migrate")
    with sqlite3.connect(database) as connection:
        connection.execute("INSERT INTO todos DEFAULT VALUES")
    original = database.read_bytes()
    legacy, _ = exchange(
        caller, app,
        request(20, "initialize", {"protocolVersion": "2025-11-25", "capabilities": {},
                                    "clientInfo": {"name": "Luxid test", "version": "1"}}),
        {"jsonrpc": "2.0", "method": "notifications/initialized"},
        tool(21, "database_schema", {"table": "todos"}),
        tool(22, "database_schema", {"table": "todos' OR 1=1 --"}),
        tool(23, "unknown"),
    )
    assert len(legacy) == 4
    assert legacy[20]["result"]["protocolVersion"] == "2025-11-25"
    assert legacy[21]["result"]["structuredContent"]["tables"][0]["columns"][0]["name"] == "id"
    assert legacy[22]["result"]["structuredContent"]["tables"] == []
    assert legacy[23]["error"]["code"] == -32602
    assert database.read_bytes() == original

    with subprocess.Popen(
        [CLI, "agent", "mcp", app], cwd=caller, env=ENV, text=True,
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
    ) as process:
        def route_paths(identifier):
            process.stdin.write(json.dumps(tool(identifier, "list_routes", modern=True)) + "\n")
            process.stdin.flush()
            assert select.select([process.stdout], [], [], 5)[0], "No MCP response"
            response = json.loads(process.stdout.readline())
            return [route["path"] for route in response["result"]["structuredContent"]["routes"]]

        try:
            assert route_paths(30) == ["/todos"]
            cli(app, "gen", "controller", "projects")
            assert route_paths(31) == ["/projects", "/todos"]
        finally:
            process.stdin.close()
            process.wait(timeout=5)

print("Luxid agent scaffold, local guides, and MCP inspection checks passed")
