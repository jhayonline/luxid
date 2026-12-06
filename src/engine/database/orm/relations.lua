local Database = require("engine.database.database")

local Relations = {}
Relations.__index = Relations

local models = {}

local function target(name)
    return assert(models[name], "load the related model before querying: " .. name)
end

local function model_name(name)
    return (name:gsub("^%l", string.upper):gsub("_(%l)", string.upper))
end

function Relations.new()
    return setmetatable({ parents = {}, loaded = setmetatable({}, { __mode = "k" }) }, Relations)
end
