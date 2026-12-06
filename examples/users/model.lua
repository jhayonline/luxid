local Model = require("engine.database.orm.model")
local field = Model.field

local User = Model.define("User", {
    id = field.integer(),
    name = field.string(),
})

User:has_many("issues", { foreign_key = "author_id" })

return User
