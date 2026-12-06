local Router = require("engine.http.router")
local sign_in_limit = require("engine.auth.sign_in_limit")
local auth = require("engine.auth.auth")

require("AUTH_MODEL_MODULE")

local Tokens = {}

local credentials = {
    email = { type = "string", required = true, max = 254 },
    password = { type = "string", required = true, max = 1024 },
}

---@param context Luxid.Context
function Tokens.create(context)
    local input = context:validate(credentials)
    local token, expires_at = auth.sign_in(input.email, input.password)
    if not token then return context:json({ error = "Invalid email or password" }, 401) end
    return context:json({ token = token, expires_at = expires_at }, 201)
end

---@param context Luxid.Context
function Tokens.revoke(context)
    auth.revoke_current(context)
    return context:no_content()
end

---@param context Luxid.Context
function Tokens.me(context)
    return context:json(context.user)
end

---@param context Luxid.Context
function Tokens.change_password(context)
    local input = context:validate({
        current_password = credentials.password,
        password = credentials.password,
    })
    if #input.password > 1024 then return context:json({ error = "Password exceeds 1024 bytes" }, 422) end
    if not auth.change_password(context.user.id, input.current_password, input.password) then
        return context:json({ error = "Invalid current password" }, 401)
    end
    return context:no_content()
end

function Tokens.route()
    local routes = Router.new()
    routes:post("/tokens", sign_in_limit(), Tokens.create)
    routes:get("/me", auth.required, Tokens.me)
    routes:patch("/me/password", auth.required, Tokens.change_password)
    routes:delete("/tokens/current", auth.required, Tokens.revoke)
    return routes
end

return Tokens
