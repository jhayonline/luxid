local Router = {}
Router.__index = Router
local Rejection = require("engine.http.rejection")

function Router.new()
    return setmetatable({ routes = {} }, Router)
end

---@return Luxid.Handler
function Router.bind(parameter, model)
    assert(type(parameter) == "string" and parameter:match("^[A-Za-z_][A-Za-z0-9_]*$"),
        "expected a route parameter name for model binding")
    assert(type(model) == "table" and type(model.find) == "function", "expected a model for route binding")
    return function(context)
        local id = context.params[parameter]
        assert(id ~= nil, "route model binding has no parameter :" .. parameter)
        local record = model:find(id)
        if not record then Rejection.raise(404, { error = "Record not found" }) end
        local records = context.models
        if not records then
            records = {}
            context.models = records
        end
        records[parameter] = record
    end
end

local function add(self, method, path, ...)
    assert(type(path) == "string" and path:sub(1, 1) == "/", "expected a route starting with /")
    local routes = self.routes[method] or {}
    assert(not routes[path], "duplicate " .. method .. " route: " .. path)

    local count = select("#", ...)
    assert(count > 0, "expected at least one handler")
    local handlers = { ... }
    for index = 1, count do
        assert(type(handlers[index]) == "function", "expected a handler function")
    end
    routes[path] = handlers
    self.routes[method] = routes
end

---@param ... Luxid.Handler
function Router:get(path, ...)
    add(self, "GET", path, ...)
end

---@param ... Luxid.Handler
function Router:post(path, ...)
    add(self, "POST", path, ...)
end

---@param ... Luxid.Handler
function Router:patch(path, ...)
    add(self, "PATCH", path, ...)
end

---@param ... Luxid.Handler
function Router:delete(path, ...)
    add(self, "DELETE", path, ...)
end

return Router
