-- From the repository root, source scripts/lua_path.sh before starting LuaJIT.
local app = require("benchmarks.micro.application")

local function direct()
    return { status = 200, body = { id = 1, title = "First issue" } }
end

local function dispatch()
    return app:dispatch("GET", "/issues/1")
end

local iterations = 2000000
local rounds = 9

local function sample(handler, count)
    collectgarbage("collect")
    local responses = {}
    local start = os.clock()
    for index = 1, count do
        -- Keep recent responses observable so the JIT materializes the tables.
        responses[index % 256 + 1] = handler()
end
end
