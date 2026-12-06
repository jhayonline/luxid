local Errors = require("engine.core.errors")
local Path = require("engine.core.path")

local Rejection = require("engine.http.rejection")
local Validation = require("engine.validation.validation")

local App = {}
App.__index = App

local Context = {}
function Context:__index(key)
    if key ~= "query" then return Context[key] end
    local request = rawget(self, "request")
    local query = request and request.query
    if not query and request and request.read_query then
        local err
        query, err = request.read_query()
        if err then Rejection.raise(400, { error = "Invalid or truncated query parameters" }) end
    end
    self.query = query or {}
    return self.query
end

function Context:no_content()
    return { status = 204 }
end

function Context:json(body, status)
    return { status = status or 200, body = body }
end

function Context:json_array(items, status)
    return { status = status or 200, body = items, is_array = true }
end
