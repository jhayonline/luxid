local Router = require("engine.http.router")

local Issues = {}

function Issues.show(context)
    if context.params.id == "1" then
        return context:json({ id = 1, title = "First issue" })
    end
    return context:json({ error = "Issue not found" }, 404)
end

function Issues.route()
    local routes = Router.new()
    routes:get("/:id", Issues.show)
    return routes
end

return Issues
