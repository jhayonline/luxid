# Luxid

Luxid is a planned batteries-included MVC web framework written in Lua. Its ambition is to be one of the fastest backend frameworks while making everyday applications easy to learn, build, and ship.

Luxid takes inspiration from Laravel’s integrated approach to application development. Controllers, views, an Active Record ORM, migrations, authentication, authorization, and validation should work together out of the box. Each common task should have one documented way to do it. A developer or coding agent who understands one feature should be able to find and change the next one by following the same conventions.

## Controllers and routes

Each controller owns its endpoints. Inspired by Axum’s composable routers, a controller exports a `route()` function that returns its routes. The application mounts the returned router under a prefix. Opening the controller shows which URLs it handles and what runs for each one.

This sketch shows a complete issues controller using Luxid’s proposed API.

```lua
local Router = require("engine.http.router")
local auth = require("engine.auth.auth")
local Issue = require("issues.model")

local Issues = {}

function Issues.show(context)
    local issue = Issue:find(context.params.id)
    if not issue then
        return context:not_found()
    end

    return context:json({ id = issue.id, title = issue.title })
end

function Issues.create(context)
    local input = context:validate({
        title = { type = "string", required = true, max = 200 },
    })

    local issue = Issue:create({
        title = input.title,
        author_id = context.user.id,
    })

    return context:json({ id = issue.id, title = issue.title }, 201)
end

function Issues.route()
    local routes = Router.new()

    routes:get("/:id", Issues.show)
    routes:post("/", auth.required, Issues.create)

    return routes
end

return Issues
```
