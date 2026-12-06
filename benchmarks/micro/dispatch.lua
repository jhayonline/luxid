-- From the repository root, source scripts/lua_path.sh before starting LuaJIT.
local app = require("benchmarks.micro.application")

local function direct()
    return { status = 200, body = { id = 1, title = "First issue" } }
end
