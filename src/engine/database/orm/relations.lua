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

function Relations:register(name, model, query, owner_key)
    assert(not models[name], "duplicate model: " .. name)
    models[name] = query

    local function check_name(relation)
        Database.identifier(relation)
        assert(not (query.fields[relation] or model[relation] or self.parents[relation]),
            "relationship name already in use: " .. relation)
    end

    function model.belongs_to(_, relation, options)
        check_name(relation)
        options = options or {}
        local key = options.foreign_key or relation .. "_id"
end
end
