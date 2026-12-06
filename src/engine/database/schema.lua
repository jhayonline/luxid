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
