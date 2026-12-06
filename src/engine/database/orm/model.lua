local Database = require("engine.database.database")

local Query = require("engine.database.query")
local Relations = require("engine.database.orm.relations")

local Model = { field = {}, NULL = Database.NULL }
local Field = {}
Field.__index = Field

function Field:nullable()
    self.optional = true
    return self
end

function Model.field.integer()
    return setmetatable({ kind = "integer" }, Field)
end

function Model.field.string()
    return setmetatable({ kind = "string" }, Field)
end

function Model.field.boolean()
    return setmetatable({ kind = "boolean" }, Field)
end

local integer = require("engine.validation.validation").integer
