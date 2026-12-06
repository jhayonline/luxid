local Router = require("engine.http.router")
local sign_in_limit = require("engine.auth.sign_in_limit")
local auth = require("engine.auth.auth")

local Tokens = {}

local credentials = {
    email = { type = "string", required = true, max = 254 },
    password = { type = "string", required = true, max = 1024 },
}

function Tokens.create(context)
    local input = context:validate(credentials)
    local token, expires_at = auth.sign_in(input.email, input.password)
    if not token then return context:json({ error = "Invalid email or password" }, 401) end
    return context:json({ token = token, expires_at = expires_at }, 201)
end

function Tokens.revoke(context)
    auth.revoke_current(context)
    return context:no_content()
end

function Tokens.route()
    local routes = Router.new()
    routes:post("/", sign_in_limit(), Tokens.create)
    routes:delete("/current", auth.required, Tokens.revoke)
    return routes
end

return Tokens
