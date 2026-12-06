local Router = require("engine.http.router")
local sign_in_limit = require("engine.auth.sign_in_limit")
local auth = require("engine.auth.auth")

local Tokens = {}

local credentials = {
    email = { type = "string", required = true, max = 254 },
    password = { type = "string", required = true, max = 1024 },
}
