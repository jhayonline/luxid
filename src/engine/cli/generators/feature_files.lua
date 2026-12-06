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

local test = [[local Test = require("engine.testing.test")
local client = Test.client()

local response = client:get("/FEATURE")
assert(response.status == 200, "GET /FEATURE: expected 200, got " .. tostring(response.status))
assert(response.is_array and type(response.body) == "table" and next(response.body) == nil,
    "GET /FEATURE: expected an empty array")
]]

local migration = [[local migration = {}

function migration.up(schema)
    schema:create_table("FEATURE", function(columns)
        columns:id()
    end)
end

function migration.down(schema)
    schema:drop_table("FEATURE")
end

return migration
]]
