local json = require("cjson.safe").new()
if json.decode_array_with_array_mt then json.decode_array_with_array_mt(true) end
json.decode_invalid_numbers(false)

local Agent = require("engine.cli.agent")
local MCP = {}
local modern = "2026-07-28"
local legacy = "2025-11-25"
local versions = { modern, legacy, "2025-06-18", "2025-03-26", "2024-11-05" }
local version_key = "io.modelcontextprotocol/protocolVersion"
local identity_key = "io.modelcontextprotocol/serverInfo"
local instructions = "Read AGENTS.md for project conventions. Use Luxid's bundled guides and inspect routes and migrations before changing code."

local function array(items)
    if #items == 0 then return json.empty_array or items end
    return items
end

local function object(value)
    return type(value) == "table" and not (json.array_mt and getmetatable(value) == json.array_mt)
end

local function quote(value)
    return "'" .. value:gsub("'", "'\\''") .. "'"
end

local function inspect(action)
    return function(argument)
        local script = require("engine.core.project").framework_root() .. "/src/engine/cli/agent_inspect.lua"
        local command = "LUA_PATH=" .. quote(package.path) .. " LUA_CPATH=" .. quote(package.cpath)
            .. " luajit " .. quote(script) .. " " .. quote(action)
        if argument then command = command .. " " .. quote(argument) end
        local child = assert(io.popen(command, "r"))
        local raw = child:read("*a")
        child:close()
        local response = raw and json.decode(raw)
        if not object(response) or not (response.result or response.message) then
            return nil, "Luxid could not inspect the project. Run luxid doctor from the app root."
        end
        return response.result, response.message
    end
end

local tools = {
    { name = "project_info", description = "Read the active Luxid version, app entry point, database driver and environment.",
        run = inspect("project_info") },
    { name = "list_routes", description = "List the HTTP methods and paths mounted by this app.",
        run = inspect("list_routes") },
    { name = "list_migrations", description = "List migration modules in order without applying them or accessing the database.",
        run = inspect("list_migrations") },
    { name = "database_schema", description = "List tables and columns from the development SQLite database without reading records.",
        parameter = "table", run = inspect("database_schema") },
    { name = "search_docs", description = "Find bundled Luxid reference topics with a short keyword query.",
        parameter = "query", required = true,
        run = function(query) return { topics = array(Agent.search(query)) } end },
    { name = "read_docs", description = "Read a bundled Luxid guide by topic. Omit the topic to list the guides.",
        parameter = "topic", run = function(topic)
            if not topic then return { topics = Agent.topics() } end
            local document, err = Agent.doc(topic)
            if not document then return nil, err end
            return { topic = topic, markdown = document }
        end },
}

local definitions, by_name = {}, {}
for index, tool in ipairs(tools) do
    local schema = { type = "object", additionalProperties = false }
    if tool.parameter then
        schema.properties = { [tool.parameter] = { type = "string", minLength = 1, maxLength = 200 } }
        if tool.required then schema.required = { tool.parameter } end
    end
    definitions[index] = {
        name = tool.name, description = tool.description, inputSchema = schema,
        annotations = { readOnlyHint = true, destructiveHint = false, openWorldHint = false },
    }
    by_name[tool.name] = tool
end

local function call_tool(tool, arguments)
    for key in pairs(arguments) do
        if key ~= tool.parameter then return nil, "Unexpected tool argument: " .. tostring(key) end
    end
    local value = tool.parameter and arguments[tool.parameter]
    if (value ~= nil and (type(value) ~= "string" or #value > 200 or not value:find("%S") or value:find("%z"))) or
        (value == nil and tool.required) then
        return nil, "Provide " .. tool.parameter .. " as a nonblank string of at most 200 bytes."
    end
    return tool.run(value)
end

function MCP.run()
    Agent.require_project()
    local server = { name = "luxid", version = Agent.version() }
    local capabilities = { tools = {} }
    local initialized = false

    local function write(message)
        local encoded, err = json.encode(message)
        assert(encoded, err)
        io.stdout:write(encoded, "\n")
        io.stdout:flush()
    end

    local function fail(id, code, message, data)
        write({ jsonrpc = "2.0", id = id or json.null, error = { code = code, message = message, data = data } })
    end

    local function reply(id, result, version)
        if version == modern then
            result.resultType = "complete"
            result._meta = { [identity_key] = server }
        end
        write({ jsonrpc = "2.0", id = id, result = result })
    end

    local function dispatch(request)
        if not object(request) or request.jsonrpc ~= "2.0" or type(request.method) ~= "string" then
            return fail(nil, -32600, "Invalid request")
        end
        local id, method = request.id, request.method
        if id == nil then return end
        if type(id) ~= "string" and not (type(id) == "number" and id == math.floor(id)) then
            return fail(nil, -32600, "Invalid request ID")
        end
        local params = request.params
        if params ~= nil and not object(params) then return fail(id, -32602, "Invalid params") end
        params = params or {}

        if method == "initialize" then
            if type(params.protocolVersion) ~= "string" then return fail(id, -32602, "Expected protocolVersion") end
            local negotiated = legacy
            for index = 2, #versions do
                if versions[index] == params.protocolVersion then negotiated = versions[index] end
            end
            initialized = true
            return reply(id, { protocolVersion = negotiated, serverInfo = server,
                capabilities = capabilities, instructions = instructions })
        end

        local meta = params._meta
        if meta ~= nil and not object(meta) then return fail(id, -32602, "Invalid metadata") end
        local version = meta and meta[version_key]
        if version ~= nil and version ~= modern then
            return fail(id, -32022, "Unsupported protocol version", { supported = versions, requested = version })
        end

        if method == "server/discover" then
            if version ~= modern then return fail(id, -32602, "Expected protocol version metadata") end
            return reply(id, { supportedVersions = versions, capabilities = capabilities, instructions = instructions }, version)
        end
        if method == "ping" then return reply(id, {}, version) end
        if not initialized and version ~= modern then return fail(id, -32600, "MCP server is not initialized") end

        if method == "tools/list" then return reply(id, { tools = definitions }, version) end
        if method == "tools/call" then
            local tool = type(params.name) == "string" and by_name[params.name]
            if not tool then return fail(id, -32602, "Unknown tool") end
            local arguments = params.arguments
            if arguments ~= nil and not object(arguments) then return fail(id, -32602, "Invalid arguments") end
            local ok, result, message = pcall(call_tool, tool, arguments or {})
            if not ok then result, message = nil, "Luxid could not complete the tool call." end
            if not result then
                return reply(id, { isError = true, content = { { type = "text", text = message } } }, version)
            end
            local text = result.markdown or json.encode(result)
            return reply(id, { content = { { type = "text", text = text } }, structuredContent = result }, version)
        end
        return fail(id, -32601, "Method not found")
    end

    for line in io.stdin:lines() do
        local request = json.decode(line)
        if request ~= nil then dispatch(request) else fail(nil, -32700, "Parse error") end
    end
    return 0
end

return MCP
