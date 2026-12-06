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
        assert(query.fields[key] and query.fields[key].kind == "integer", "expected integer foreign key: " .. key)
        self.parents[relation] = { key = key, model = options.model or model_name(relation) }
    end

    function model.has_many(_, relation, options)
        check_name(relation)
        options = options or {}
        local related = options.model or model_name((relation:gsub("s$", "")))
        local key = options.foreign_key or owner_key
        model[relation] = function(record)
            assert(getmetatable(record) == query.record, "relationship requires a loaded record")
            return target(related):where(key, record.id)
        end
    end
end

function Relations:read(record, name)
    local relation = self.parents[name]
    if relation then
        local cache = self.loaded[record]
        local entry = cache and cache[name]
        if entry and entry.id == rawget(record, relation.key) then return entry.value end
        error('load the relationship with :with("' .. name .. '")', 2)
    end
end

function Relations:load(name, records)
    local relation = self.parents[name]
    local ids, seen = {}, {}
    for _, record in ipairs(records) do
        local id = rawget(record, relation.key)
        if id and not seen[id] then
            ids[#ids + 1] = id
            seen[id] = true
        end
    end

    local by_id = {}
    if #ids > 0 then
        local related = target(relation.model)
        local rows
        if Database.sqlite or Database.mysql then
            local slots = {}
            for i = 1, #ids do slots[i] = "$" .. i end
            rows = Database.query(related.select_sql .. " WHERE " .. Database.identifier("id")
                .. " IN (" .. table.concat(slots, ",") .. ")", unpack(ids))
        else
            local sql = related.select_sql .. " WHERE " .. Database.identifier("id") .. " = ANY($1::integer[])"
            rows = Database.query(sql, "{" .. table.concat(ids, ",") .. "}")
        end
        for _, row in ipairs(rows) do
            by_id[tonumber(row.id) or row.id] = related.record.hydrate(row)
        end
    end

    for _, record in ipairs(records) do
        local cache = self.loaded[record] or {}
        local id = rawget(record, relation.key)
        cache[name] = { id = id, value = by_id[id] }
        self.loaded[record] = cache
    end
end

return Relations
