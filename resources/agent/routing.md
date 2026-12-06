# Routing and middleware

Each controller owns its routes. Export a `route()` function that returns an `engine.http.router` router. Mount the router once in `src/application.lua` at the resource prefix. The controller generator adds this mount for you.

```lua
local Router = require("engine.http.router")
local Todos = {}

function Todos.index(context)
    return context:json_array({})
end

function Todos.route()
    local routes = Router.new()
    routes:get("/", Todos.index)
    return routes
end

return Todos
```

Use `:id` in a route to read `context.params.id`. A middleware and a handler both receive `context`. Middleware that returns a response ends the chain. Middleware that returns nothing advances to the next handler. Run `luxid routes` to inspect the mounted routes.
