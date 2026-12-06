local Database = require("engine.database.database")

local Relations = {}
Relations.__index = Relations

local models = {}

local function target(name)
    return assert(models[name], "load the related model before querying: " .. name)
end
