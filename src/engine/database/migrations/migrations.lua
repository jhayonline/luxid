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

local function applied_migrations(execute, ordered)
    local order = Database.sqlite and "name" or Database.mysql and "BINARY name" or 'name COLLATE "C"'
    local applied = execute("SELECT name FROM luxid_migrations ORDER BY " .. order)
    for index, row in ipairs(applied) do
        assert(row.name == ordered[index], "migration history differs at " .. row.name)
    end
    return applied
end
