local Model = require("engine.database.orm.model")
local field = Model.field

local User = Model.define("User", {
    id = field.integer(),
    name = field.string(),
})

return User
