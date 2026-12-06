local Database = require("engine.database.database")

local Rejection = require("engine.http.rejection")

local Query = {}
Query.__index = Query

local operators = { ["="] = true, ["<>"] = true, ["!="] = true, ["<"] = true,
    ["<="] = true, [">"] = true, [">="] = true }

function Query.new(table_name, projection, fields, record, relations)
    return setmetatable({
        table_name = table_name,
        select_sql = "SELECT " .. projection .. " FROM " .. table_name,
        fields = fields,
        record = record,
        relations = relations,
    }, Query)
end

local function refine(query)
    return setmetatable({
        table_name = query.table_name,
        select_sql = query.select_sql,
        fields = query.fields,
        record = query.record,
        relations = query.relations,
        includes = query.includes,
        selected = query.selected,
        filters = query.filters,
        ordering = query.ordering,
        maximum = query.maximum,
    }, Query)
end

local function column(query, name)
    assert(query.fields[name], "unknown query column: " .. tostring(name))
    return Database.identifier(name)
end
