local Migrations = require("engine.database.migrations.migration_files")

local Files = {}

local model = [[local Model = require("engine.database.orm.model")
local field = Model.field

local MODEL = Model.define("MODEL", {
    id = field.integer(),
})

return MODEL
]]
