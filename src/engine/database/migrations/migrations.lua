local Database = require("engine.database.database")
local Schema = require("engine.database.schema")

local Migrations = {}

local function ordered_modules(modules)
    if type(modules) == "string" then modules = require("engine.database.migrations.migration_files").discover(modules) end
    local ordered = {}
    for index, module in ipairs(modules) do
        ordered[index] = module
    end
    table.sort(ordered)
    return ordered
end
