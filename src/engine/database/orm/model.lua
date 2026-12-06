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
