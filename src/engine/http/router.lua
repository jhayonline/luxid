local Router = {}
Router.__index = Router
local Rejection = require("engine.http.rejection")

function Router.new()
    return setmetatable({ routes = {} }, Router)
end
