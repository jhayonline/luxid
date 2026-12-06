local json = require("cjson")
local Support = require("benchmarks.support")
local root = Support.root
local cli = root .. "/bin/luxid"
local version_key = "io.modelcontextprotocol/protocolVersion"

local function run(cwd, ...)
    local command = { cli, ... }
    return Support.run(command, { cwd = cwd })
end

local function request(id, method, params)
    return { jsonrpc = "2.0", id = id, method = method, params = params }
end

local function tool(id, name, arguments, modern)
    local params = { name = name, arguments = arguments or {} }
    if modern then params._meta = { [version_key] = "2026-07-28" } end
    return request(id, "tools/call", params)
end

local function start(folder, caller, executable, app)
    return Support.start({ executable, "agent", "mcp", app }, {
        cwd = caller, stdin = true, output = folder .. "/mcp.stdout", stderr = folder .. "/mcp.stderr",
    })
end

local function exchange(folder, caller, app, ...)
    local process = start(folder, caller, "../bin/luxid", app)
    local frames = { ... }
    return Support.scope(function()
        for _, packet in ipairs(frames) do
            process:send((type(packet) == "string" and packet or json.encode(packet)) .. "\n")
        end
        process:close_input()
        assert(process:wait(15) == 0, Support.read(folder .. "/mcp.stderr"))
        local messages = {}
        for line in Support.read(folder .. "/mcp.stdout"):gmatch("[^\n]+") do
            local message = json.decode(line)
            assert(messages[message.id] == nil, "duplicate MCP response ID")
            messages[message.id] = message
        end
        return { messages = messages, diagnostics = Support.read(folder .. "/mcp.stderr") }
    end, function() process:stop() end)
end

Support.env({ LUXID_SQLITE_PATH = false, LUXID_DATABASE = "sqlite", LUXID_ENV = "development" }, function()
    Support.temp(function(folder)
        run(folder, "new", "tracker")
        local app = folder .. "/tracker"
        local instructions = app .. "/AGENTS.md"
        assert(Support.read(instructions):find("luxid routes", 1, true))
        Support.write(instructions, "# Project rules\n")
        assert(run(app, "agent", "install"):find("already exists", 1, true))
        assert(Support.read(instructions) == "# Project rules\n")
        assert(os.remove(instructions))
        run(app, "agent", "install")
        assert(Support.read(instructions):find("luxid routes", 1, true))
        assert(run(app, "agent", "docs", "routing"):find("Routing and middleware", 1, true))
        run(app, "gen", "controller", "todos")

        local entry = app .. "/src/application.lua"
        Support.write(entry, 'print("App startup output")\n' .. Support.read(entry))
        Support.run({ "ln", "-s", root .. "/bin", folder .. "/bin" })
        local caller = folder .. "/caller"
        Support.run({ "mkdir", caller })
        local meta = { _meta = { [version_key] = "2026-07-28" } }
        local result = exchange(folder, caller, app, "{invalid",
            request(1, "server/discover", meta),
            request(2, "tools/list", meta),
            tool(3, "project_info", nil, true),
            tool(4, "list_routes", nil, true),
            tool(5, "list_migrations", nil, true),
            tool(6, "database_schema", nil, true),
            tool(7, "search_docs", { query = "middleware" }, true),
            tool(8, "read_docs", { topic = "routing" }, true),
            tool(9, "read_docs", { topic = "../../.env" }, true),
            request(10, "ping", { _meta = { [version_key] = "2099-01-01" } }),
            tool(11, "search_docs", { query = "zzznoresult" }, true))
        local responses = result.messages
        assert(result.diagnostics:find("App startup output", 1, true))
        assert(responses[json.null].error.code == -32700)
        assert(responses[1].result.resultType == "complete")
        local versions = {}
        for _, version in ipairs(responses[1].result.supportedVersions) do versions[version] = true end
        assert(versions["2026-07-28"])
        for _, item in ipairs(responses[2].result.tools) do assert(item.annotations.readOnlyHint) end
        assert(responses[3].result.structuredContent.database == "sqlite")
        local routes = responses[4].result.structuredContent.routes
        assert(#routes == 1 and routes[1].method == "GET" and routes[1].path == "/todos")
        assert(responses[5].result.structuredContent.migrations[1]:match("_create_todos$"))
        assert(responses[6].result.isError)
        assert(responses[7].result.structuredContent.topics[1].topic == "routing")
        assert(responses[8].result.structuredContent.markdown:find("function Todos.route()", 1, true))
        assert(responses[9].result.isError)
        assert(responses[10].error.code == -32022)
        assert(next(responses[11].result.structuredContent.topics) == nil)

        local database = app .. "/storage/development.sqlite3"
        local existing = io.open(database, "rb")
        if existing then existing:close() end
        assert(not existing)
        run(app, "migrate")
        Support.env({ LUXID_SQLITE_PATH = database }, function()
            Support.run({ "luajit", "-e",
                'require("luxid.database.database").query("INSERT INTO todos DEFAULT VALUES")' })
        end)
        local original = Support.read(database)
        local legacy = exchange(folder, caller, app, request(20, "initialize", {
            protocolVersion = "2025-11-25", capabilities = {}, clientInfo = { name = "Luxid test", version = "1" },
        }), { jsonrpc = "2.0", method = "notifications/initialized" },
            tool(21, "database_schema", { table = "todos" }),
            tool(22, "database_schema", { table = "todos' OR 1=1 --" }),
            tool(23, "unknown")).messages
        local count = 0
        for _ in pairs(legacy) do count = count + 1 end
        assert(count == 4)
        assert(legacy[20].result.protocolVersion == "2025-11-25")
        assert(legacy[21].result.structuredContent.tables[1].columns[1].name == "id")
        assert(next(legacy[22].result.structuredContent.tables) == nil)
        assert(legacy[23].error.code == -32602)
        assert(Support.read(database) == original)

        local process = start(folder, caller, cli, app)
        Support.scope(function()
            local function paths(id)
                process:send(json.encode(tool(id, "list_routes", nil, true)) .. "\n")
                local line = assert(process:line(5), "No MCP response")
                local response = json.decode(line)
                assert(response.result and response.result.structuredContent,
                    line .. "\n" .. Support.read(folder .. "/mcp.stderr"))
                local result_paths = {}
                for index, route in ipairs(response.result.structuredContent.routes) do result_paths[index] = route.path end
                return table.concat(result_paths, ",")
            end
            assert(paths(30) == "/todos")
            run(app, "gen", "controller", "projects")
            assert(paths(31) == "/projects,/todos")
            process:close_input()
            assert(process:wait(5) == 0)
        end, function() process:stop() end)
    end)
end)
print("Luxid agent scaffold, local guides, and MCP inspection checks passed")
