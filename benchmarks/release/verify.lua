local json = require("cjson")
local socket = require("socket")
local Host = require("benchmarks.release.host")
local Support = require("benchmarks.support")
local root = Support.root
local cli = root .. "/bin/luxid"

local function fixture(directory)
    local app = directory .. "/app"
    print(Support.run({ cli, "new", "app" }, { cwd = directory }))
    print(Support.run({ cli, "gen", "auth" }, { cwd = app }))
    print(Support.run({ cli, "gen", "controller", "issues" }, { cwd = app }))
    local files = { model = "models/issues", controller = "controllers/issues", policy = "services/issues_policy" }
    for name, target in pairs(files) do
        local source = Support.read(root .. "/examples/issues/" .. name .. ".lua")
            :gsub("examples%.users%.model", "src.models.auth"):gsub("examples%.issues%.model", "src.models.issues")
        Support.write(app .. "/src/" .. target .. ".lua", source)
    end
    Support.write(app .. "/src/tests/issues.lua", [[
local client = require("luxid.testing.test").client(require("luxid.core.project").load())
local response = client:get("/issues")
assert(response.status == 200 and response.is_page and #response.body.data == 0)
]])
    local migration = assert(Support.run({ "ls", app .. "/src/migrations" }):match("([^\n]+_create_issues%.lua)"))
    local source = Support.read(root .. "/examples/issues/migrations/20261205_001_create_issues.lua")
    Support.write(app .. "/src/migrations/" .. migration, (source:gsub("columns:id%(%)",
        'columns:id()\n        columns:integer("author_id"):nullable():references("users")')))
    Support.run({ "cp", root .. "/benchmarks/release/probes.lua", app .. "/probes.lua" })
    local entry = app .. "/src/application.lua"
    Support.write(entry, (Support.read(entry):gsub("return app", [[app:policy(require("src.models.issues"), require("src.services.issues_policy"))
app:mount("/probe", require("probes"))
return app]], 1)))
    return app
end

local function live_flow(port, log)
    local function call(method, path, expected, body, token)
        local status, data = Host.request(port, method, path, body, token)
        assert(status == expected, ("%s %s returned %d, expected %d\n%s"):format(
            method, path, status, expected, Support.read(log):sub(-4000)))
        return data
    end
    local sam = call("POST", "/tokens", 201, { email = "sam@example.test", password = "test password" }).token
    local lee = call("POST", "/tokens", 201, { email = "lee@example.test", password = "test password" }).token
    call("POST", "/issues", 401, { title = "anonymous" })
    call("POST", "/issues", 422, {}, sam)
    local issue = call("POST", "/issues", 201, { title = "Created over HTTP" }, sam)
    local path = "/issues/" .. issue.id
    assert(Host.equal(call("GET", path, 200), issue))
    call("PATCH", path, 403, { title = "Other owner" }, lee)
    call("DELETE", "/tokens/current", 204, nil, sam)
    call("POST", "/issues", 401, { title = "revoked" }, sam)
    assert(Host.equal(call("GET", path, 200), issue))
end

local function with_clients(work)
    local opened = {}
    return Support.scope(function()
        return work(function(port, timeout)
            local connection = Host.connect(port, timeout)
            opened[#opened + 1] = connection
            return connection
        end)
    end, function()
        for _, connection in ipairs(opened) do connection:close() end
    end)
end

local function multiworker(port)
    with_clients(function(connect)
        local function peer()
            local connection = connect(port)
            Host.send(connection, "GET", "/missing")
            local _, _, headers = Host.receive(connection)
            return { connection = connection, pid = assert(tonumber(headers["x-luxid-worker"])) }
        end
        local first = peer()
        Support.run({ "kill", "-STOP", first.pid })
        local second = Support.scope(peer, function()
            Support.run({ "kill", "-CONT", first.pid })
        end)
        assert(first.pid ~= second.pid, "could not pin keep-alive clients to two distinct workers")
        local peers = { first, second }
        for index = 1, 11 do
            local peer = peers[(index - 1) % 2 + 1]
            Host.send(peer.connection, "POST", "/tokens", {
                email = "sam@example.test", password = index <= 2 and "test password" or "wrong",
            })
            local status, body, headers = Host.receive(peer.connection)
            assert(tonumber(headers["x-luxid-worker"]) == peer.pid)
            if index <= 2 then
                assert(status == 201 and #body.token == 64)
            elseif index == 11 then
                local retry = assert(tonumber(headers["retry-after"]))
                assert(status == 429 and retry >= 1 and retry <= 60)
            else
                assert(status == 401)
            end
        end
    end)
    with_clients(function(connect)
        for batch = 0, 1 do
            local pending = {}
            for index = batch * 8, batch * 8 + 7 do
                local commit = index % 2 == 0
                local marker = (commit and "commit" or "rollback") .. index
                local connection = connect(port, 15)
                Host.send(connection, "POST", "/probe/isolation/" .. marker, {})
                pending[#pending + 1] = { connection = connection, marker = marker, commit = commit }
            end
            for _, request in ipairs(pending) do
                local status, body = Host.receive(request.connection)
                assert(status == (request.commit and 201 or 500))
                if request.commit then assert(Host.equal(body, { marker = request.marker })) end
            end
        end
    end)
    assert(tonumber(Host.sql("SELECT count(*) FROM issues WHERE title LIKE 'commit%'")) == 8)
    assert(tonumber(Host.sql("SELECT count(*) FROM issues WHERE title LIKE 'rollback%'")) == 0)
    print("Two worker PIDs shared one sign-in quota; 8 commits and 8 rollbacks verified")
end

local function saturation(port)
    with_clients(function(connect)
        local pending = {}
        for index = 1, 48 do pending[index] = connect(port, 12) end
        for _, connection in ipairs(pending) do Host.send(connection, "GET", "/probe/hold") end
        local peak, statuses = 0, {}
        local deadline = Support.now() + 12
        while #pending > 0 do
            peak = math.max(peak, tonumber(Host.sql([[SELECT count(*) FROM pg_stat_activity WHERE datname=current_database()
                AND state='active' AND query='SELECT pg_sleep(0.75)']])))
            local ready = socket.select(pending, nil, 0.01)
            for _, connection in ipairs(ready) do
                local status = Host.receive(connection)
                statuses[tostring(status)] = (statuses[tostring(status)] or 0) + 1
            end
            for index = #pending, 1, -1 do
                for _, connection in ipairs(ready) do
                    if pending[index] == connection then table.remove(pending, index); break end
                end
            end
            assert(Support.now() < deadline, "PostgreSQL pool probe timed out")
        end
        print(("PostgreSQL pool under 48 simultaneous requests: peak active %d, HTTP statuses %s"):format(
            peak, json.encode(statuses)))
        assert(peak == 10 and (statuses["500"] or 0) > 0 and (statuses["200"] or 0) > 0
            and statuses["200"] + statuses["500"] == 48)
        assert(Host.request(port, "GET", "/probe/hold") == 200)
    end)
end

local kind = arg[1]
local port = #arg == 1 and 18084 or (#arg == 3 and arg[2] == "--port" and tonumber(arg[3]))
assert((kind == "sqlite" or kind == "postgres") and port and port >= 1 and port <= 65535 and port % 1 == 0,
    "Usage: verify.lua sqlite|postgres [--port PORT]")

Support.temp(function(directory)
    local app = fixture(directory)
    Host.database(kind, directory, function()
        print(Support.run({ cli, "test" }, { cwd = app }))
        print(Support.run({ cli, "migrate" }, { cwd = app }))
        local input = directory .. "/password"
        Support.write(input, "test password\n")
        for _, name in ipairs({ "sam", "lee" }) do
            print(Support.run({ cli, "user", "create", name .. "@example.test", name }, { cwd = app, input = input }))
        end
        Host.server({ cli, "dev", "--port", port }, app, directory, port, "/missing", function(_, log)
            live_flow(port, log)
            assert(tonumber(Host.sql("SELECT count(*) FROM issues")) == 1)
            if kind == "postgres" then
                saturation(port)
                assert(Support.read(log):find("too many waiting connect operations", 1, true))
            end
        end)
        local init = [[assert(ngx.run_worker_thread)
            package.loaded["luxid.auth.password"] = setmetatable({}, {__index = function() error("password work ran inline") end})
            require("luxid.core.project").load()
            require("luxid.runtime.openresty")]]
        Host.server(Host.nginx(directory, app, port, 2, init), app, directory, port, "/missing", function()
            multiworker(port)
        end)
        print(Support.run({ "luajit", root .. "/tests/unit/database/eager-load.lua" }))
    end)
end)
