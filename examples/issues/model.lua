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

Issue:belongs_to("author", { model = "User", foreign_key = "author_id" })

function Issue:close()
    if self.status == "closed" then return self end
    return self:update({ status = "closed" })
end

return Issue
