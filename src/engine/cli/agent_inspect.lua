local ffi = require("ffi")
local json = require("cjson.safe")
ffi.cdef[[int dup(int); int dup2(int, int); int close(int); int fcntl(int, int, ...);]]

local function array(items)
    if #items == 0 then return json.empty_array or items end
    return items
end

local actions = {
    project_info = function(agent) return agent.project_info() end,
    list_routes = function(agent) return { routes = array(agent.routes()) } end,
    list_migrations = function(agent) return { migrations = array(agent.migrations()) } end,
    database_schema = function(agent, name)
        local tables, err = agent.schema(name)
        if not tables then return nil, err end
        for _, entry in ipairs(tables) do entry.columns = array(entry.columns) end
        return { tables = array(tables) }
    end,
}

local action = assert(actions[arg[1]], "Unknown app inspection action")
local output = ffi.C.dup(1)
assert(output >= 0, "Could not isolate app output.")
local set_descriptor_flags, close_on_exec = 2, 1
assert(ffi.C.fcntl(output, set_descriptor_flags, ffi.new("int", close_on_exec)) >= 0, "Could not isolate app output.")
assert(ffi.C.dup2(2, 1) >= 0, "Could not isolate app output.")
local ok, result, message = pcall(function()
    require("engine.core.env").load(".env")
    return action(require("engine.cli.agent"), arg[2])
end)
io.stdout:flush()
assert(ffi.C.dup2(output, 1) >= 0, "Could not restore app inspection output.")
ffi.C.close(output)
if not ok then result, message = nil, "Luxid could not inspect the project. Run luxid doctor from the app root." end
local encoded = json.encode({ result = result, message = message })
if encoded then io.stdout:write(encoded, "\n") end
