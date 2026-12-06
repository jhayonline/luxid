local Errors = require("engine.core.errors")
local Path = require("engine.core.path")

local Rejection = require("engine.http.rejection")
local Validation = require("engine.validation.validation")

local App = {}
App.__index = App

---@class Luxid.Context
---@field params table<string, string>
---@field query table<string, string|string[]>
---@field user? Luxid.User
---@field models? table<string, Luxid.Record>
---@field request? Luxid.Request
---@field current_token? string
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

---@return Luxid.Response
function Context:no_content()
    return { status = 204 }
end

---@return Luxid.Response
function Context:json(body, status)
    return { status = status or 200, body = body }
end

---@return Luxid.Response
function Context:json_array(items, status)
    return { status = status or 200, body = items, is_array = true }
end

---@return Luxid.Response
function Context:json_page(page, items)
    return { status = 200, body = { data = items or page.data, next_cursor = page.next_cursor }, is_page = true }
end

---@return Luxid.Response
function Context:download(data, filename)
    assert(type(data) == "string", "download data must be a string")
    assert(type(filename) == "string" and #filename <= 255 and filename:match("^[A-Za-z0-9_][A-Za-z0-9_.-]*$"),
        "expected a download filename made of letters, digits, underscores, hyphens, and dots")
    return { status = 200, body = data, download_name = filename }
end

---@return Luxid.Upload
function Context:upload(name, options)
    assert(type(name) == "string" and name ~= "", "expected an upload field name")
    assert(options == nil or type(options) == "table", "expected upload options as a table")
    local max_bytes = options and options.max_bytes
    assert(max_bytes == nil or (type(max_bytes) == "number" and max_bytes >= 0
        and max_bytes < math.huge and max_bytes == math.floor(max_bytes)), "max_bytes must be a non-negative integer")
    local files = self.uploads
    if not files then
        local read = self.request and self.request.read_uploads
        if not read then Rejection.raise(415, { error = "Expected multipart/form-data" }) end
        local status, message
        files, status, message = read()
        if not files then Rejection.raise(status, { error = message }) end
        self.uploads = files
    end
    local file = files[name]
    if file == nil then Rejection.raise(400, { error = "Missing upload field: " .. name }) end
    if file == false then Rejection.raise(400, { error = "Expected one upload for field: " .. name }) end
    if max_bytes and file.size > max_bytes then
        Rejection.raise(413, { error = "Uploaded file exceeds " .. max_bytes .. " bytes" })
    end
    return file
end

function Context:authorize(action, record)
    local metadata = getmetatable(record)
    local policy = metadata and self.policies[metadata.model]
    local rule = policy and rawget(policy, action)
    if not self.user or type(rule) ~= "function" or rule(self.user, record) ~= true then
        Rejection.raise(403, { error = "Forbidden" })
    end
end

Context.validate = Validation.validate

local function routes_for_method()
    return { exact = {}, dynamic = { children = {} }, shapes = {} }
end

local verbs = { "GET", "POST", "PATCH", "DELETE" }

function App.new(options)
    options = options or {}
    local database = options.database or {}
    require("engine.database.database").configure(database)
    local environment = options.environment or os.getenv("LUXID_ENV") or "development"
    assert(environment == "development" or environment == "production",
        'expected environment to be "development" or "production"')
    local methods = {}
    for _, verb in ipairs(verbs) do methods[verb] = routes_for_method() end
    return setmetatable({ policies = {}, methods = methods, migrations = {}, migrations_dir = "migrations",
        database = database, environment = environment, dev = options.dev,
        cors = options.cors and require("engine.http.middleware.cors").new(options.cors) }, App)
end

function App:policy(model, rules)
    assert(type(model) == "table" and type(rules) == "table", "expected a model and a policy")
    assert(not self.policies[model], "policy already registered")
    self.policies[model] = rules
end

function App:mount(prefix, router)
    assert(prefix:sub(1, 1) == "/", "expected a mount prefix starting with /")
    prefix = prefix:gsub("/$", "")
    local staged = {}
    for method, routes in pairs(router.routes) do
        local index = self.methods[method]
        local shapes = {}
        for path, handlers in pairs(routes) do
            local full_path = prefix .. path
            if path == "/" and prefix ~= "" then full_path = prefix end
            local segments, names = Path.compile(full_path)
            local shape = table.concat(segments, "/")
            assert(not index.shapes[shape] and not shapes[shape], "duplicate " .. method .. " route: " .. full_path)
            shapes[shape] = true
            staged[#staged + 1] = {
                index = index, shape = shape, path = full_path, segments = segments, names = names, handlers = handlers,
            }
        end
    end

    for _, route in ipairs(staged) do
        route.index.shapes[route.shape] = route.path
        if next(route.names) then
            Path.insert(route.index.dynamic, route)
        else
            route.index.exact[route.path] = route
        end
    end
end

function App:routes()
    local mounted = {}
    for method, index in pairs(self.methods) do
        for _, path in pairs(index.shapes) do
            mounted[#mounted + 1] = { method = method, path = path }
        end
    end
    table.sort(mounted, function(a, b)
        if a.path == b.path then return a.method < b.method end
        return a.path < b.path
    end)
    return mounted
end

local function lookup(index, path)
    if index then
        local route = index.exact[path]
        if route then return route end
        return Path.lookup(index.dynamic, path)
    end
end

local function run(handlers, context, method, path)
    for index = 1, #handlers do
        local response = handlers[index](context)
        if response ~= nil then
            assert(type(response) == "table" and type(response.status) == "number", "handler returned an invalid response")
            return response
        end
    end
    error(method .. " " .. path .. " finished without a response")
end

local function dispatch(self, method, path, request)
    local route, params = lookup(self.methods[method], path)
    if not route then
        local allowed = {}
        for _, verb in ipairs(verbs) do
            if verb ~= method and lookup(self.methods[verb], path) then allowed[#allowed + 1] = verb end
        end
        if #allowed > 0 then
            return { status = 405, allow = table.concat(allowed, ", "), body = { error = "Method not allowed" } }
        end
        return { status = 404, body = { error = "Route not found" } }
    end

    local context = setmetatable({ params = params or {}, request = request, policies = self.policies }, Context)
    return run(route.handlers, context, method, path)
end

---@return Luxid.Response
function App:dispatch(method, path, request)
    local cors = self.cors
    if cors and method == "OPTIONS" and request and request.cors_method then
        return require("engine.http.middleware.cors").preflight(cors, request, function(requested_method)
            return lookup(self.methods[requested_method], path) ~= nil
        end)
    end
    local ok, response = xpcall(dispatch, Errors.trace, self, method, path, request)
    if not ok and not Rejection.is_response(response) then
        response = Errors.internal(method, path, response, self.environment)
    end
    if cors then return require("engine.http.middleware.cors").apply(cors, request and request.origin, response) end
    return response
end

return App
