local Database = require("engine.database.database")
local identifier = Database.identifier

local Schema = {}
Schema.__index = Schema
local Columns = {}
Columns.__index = Columns
local Column = {}
Column.__index = Column

function Schema.new(execute)
    return setmetatable({ execute = execute }, Schema)
end

function Column:nullable()
    self.optional = true
    return self
end

function Column:references(table_name, key, options)
    self.reference = { table = table_name, key = key or "id" }
    self.reference_sql = " REFERENCES " .. identifier(table_name) .. " (" .. identifier(key or "id") .. ")"
    if options and options.on_delete then
        assert(options.on_delete == "cascade", "expected cascade")
        self.reference_sql = self.reference_sql .. " ON DELETE CASCADE"
        self.reference.on_delete = "cascade"
    end
    return self
end

function Column:primary_key()
    self.is_primary = true
    return self
end

function Column:unique()
    self.is_unique = true
    return self
end

function Column:default(value)
    if type(value) == "boolean" then
        self.default_sql = value and "TRUE" or "FALSE"
        return self
    end
    if require("engine.validation.validation").integer(value) then
        self.default_sql = string.format("%d", value)
        return self
    end
    assert(type(value) == "string" and not value:find("%z"), "expected a text default")
    if Database.sqlite or Database.mysql then
        self.default_sql = "'" .. value:gsub("'", "''") .. "'"
        return self
    end
    self.default_sql = "E'" .. value:gsub("\\", "\\\\"):gsub("'", "''") .. "'"
    return self
end

local function add(columns, name, sql_type)
    local column = setmetatable({ name = identifier(name), raw_name = name, sql_type = sql_type }, Column)
    columns[#columns + 1] = column
    return column
end
