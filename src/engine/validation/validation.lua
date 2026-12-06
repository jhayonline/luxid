local NULL = require("engine.database.database").NULL
local Rejection = require("engine.http.rejection")
local reject = Rejection.raise
local Validation = { is_response = Rejection.is_response }
local Definition = {}

local function supported(rule)
    return type(rule) == "table" and (rule.type == "string" or rule.type == "integer" or rule.type == "boolean")
end
