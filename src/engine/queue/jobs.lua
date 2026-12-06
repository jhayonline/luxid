local Database = require("engine.database.database")
local Jobs = { handlers = {} }
local active_job

local function file_for(name)
    if type(name) == "string" and #name <= 100 and name:match("^[a-z][a-z0-9_]*$") then
        return "src/jobs/" .. name .. ".lua"
    end
end
