local Test = { NULL = require("engine.database.database").NULL }
local Client = {}
Client.__index = Client

function Test.client(app, client_ip)
    if app == nil then app = require("engine.core.project").load() end
    return setmetatable({ app = app, client_ip = client_ip }, Client)
end

---@generic T
---@overload fun<T>(work: fun(fakes: Luxid.TestFakes): T): T
---@param options table
---@param work fun(fakes: Luxid.TestFakes): T
---@return T
function Test.with_fakes(options, work)
    return require("engine.testing.test_fakes").run(options, work)
end

function Client:bearer(token)
    assert(type(token) == "string" and token ~= "", "expected a bearer token")
    return setmetatable({ app = self.app, client_ip = self.client_ip, authorization = "Bearer " .. token }, Client)
end

local function copy(value)
    if type(value) ~= "table" or value == Test.NULL then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = copy(item) end
    return result
end

local function send(client, method, path, body, query)
    assert(type(path) == "string" and path:sub(1, 1) == "/" and not path:find("[?#]"),
        "expected a path; pass query parameters as a table")
    local request = {
        authorization = client.authorization,
        client_ip = client.client_ip,
        json_null = Test.NULL,
        query = copy(query),
        read_json = function()
            if type(body) ~= "table" or body == Test.NULL then return nil, 400, "Expected a JSON object" end
            for key in pairs(body) do
                if type(key) ~= "string" then return nil, 400, "Expected a JSON object" end
            end
            return copy(body)
        end,
    }
    return client.app:dispatch(method, path, request)
end

---@return Luxid.Response
function Client:get(path, query)
    return send(self, "GET", path, nil, query)
end

---@return Luxid.Response
function Client:post(path, body, query)
    return send(self, "POST", path, body, query)
end

---@return Luxid.Response
function Client:patch(path, body, query)
    return send(self, "PATCH", path, body, query)
end

---@return Luxid.Response
function Client:delete(path, query)
    return send(self, "DELETE", path, nil, query)
end

return Test
