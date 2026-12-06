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
