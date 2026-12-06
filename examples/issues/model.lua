local Model = require("engine.database.orm.model")
require("examples.users.model")
local field = Model.field

local Issue = Model.define("Issue", {
    id = field.integer(),
    author_id = field.integer():nullable(),
    title = field.string(),
    description = field.string():nullable(),
    status = field.string(),
})
