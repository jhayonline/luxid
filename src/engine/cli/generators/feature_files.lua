local Migrations = require("engine.database.migrations.migration_files")

local Files = {}

local model = [[local Model = require("engine.database.orm.model")
local field = Model.field

local MODEL = Model.define("MODEL", {
    id = field.integer(),
})

return MODEL
]]

local controller = [[local router = require("engine.http.router")
local MODEL = require("MODEL_MODULE")

local controller = {}

function controller.index(context)
    local records = MODEL:order_by("id"):limit(50):all()
    return context:json_array(records)
end

function controller.route()
    local routes = router.new()
    routes:get("/", controller.index)
    return routes
end

return controller
]]
