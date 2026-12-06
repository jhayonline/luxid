local Cors = {}

local function valid_origin(origin)
    if type(origin) ~= "string" then return false end
    local authority = origin:match("^https?://(.+)$")
    if not authority then return false end
    local host, port
    if authority:sub(1, 1) == "[" then
        host, port = authority:match("^(%[[0-9A-Fa-f:.]+%]):(%d+)$")
        host = host or authority:match("^(%[[0-9A-Fa-f:.]+%])$")
    else
        host, port = authority:match("^([A-Za-z0-9.-]+):(%d+)$")
        host = host or authority:match("^([A-Za-z0-9.-]+)$")
    end
    return host ~= nil and (port == nil or (tonumber(port) >= 1 and tonumber(port) <= 65535))
end

local function header_name(value)
    return type(value) == "string" and value:match("^[A-Za-z0-9!#$%%&'*+.^_`|~-]+$")
end

local function configured_header(value)
    return value ~= "*" and header_name(value)
end

local function list(values, label, valid, normalize)
    assert(type(values) == "table", label .. " must be a list")
    local set, ordered, count = {}, {}, 0
    for index in pairs(values) do
        assert(type(index) == "number" and index >= 1 and index <= #values and index == math.floor(index),
            label .. " must be a list")
        count = count + 1
    end
    assert(count == #values, label .. " must be a list without gaps")
    for _, value in ipairs(values) do
        assert(valid(value), "invalid " .. label .. " entry: " .. tostring(value))
        local key = normalize and value:lower() or value
        if not set[key] then ordered[#ordered + 1] = value end
        set[key] = true
    end
    return set, ordered
end

function Cors.new(options)
    assert(type(options) == "table", "cors must be a configuration table")
    local origins, origin_list = list(options.origins, "CORS origins", function(origin)
        return origin == "*" or valid_origin(origin)
    end)
    assert(#origin_list > 0, "CORS origins must include at least one origin")
    assert(options.credentials == nil or type(options.credentials) == "boolean", "CORS credentials must be a boolean")
    assert(not origins["*"] or (not options.credentials and #origin_list == 1),
        "CORS wildcard origin cannot be combined with credentials or other origins")
    local allowed = list(options.allow_headers or { "Content-Type", "Authorization" }, "CORS allow_headers", configured_header, true)
    local _, exposed = list(options.expose_headers or {}, "CORS expose_headers", configured_header, true)
    local max_age = options.max_age or 600
    assert(type(max_age) == "number" and max_age >= 0 and max_age <= 86400 and max_age == math.floor(max_age),
        "CORS max_age must be a whole number from 0 to 86400")
    return { origins = origins, credentials = options.credentials, allowed = allowed, exposed = table.concat(exposed, ", "),
        max_age = tostring(max_age) }
end

local function allowed_origin(config, origin)
    if config.origins["*"] then return valid_origin(origin) and "*" or nil end
    if config.origins[origin] then return origin end
end

local function merge_vary(current, additions)
    local values, seen = {}, {}
    if current then
        for part in current:gmatch("[^,]+") do
            local name = part:match("^%s*(.-)%s*$")
            if name == "*" then return "*" end
            local key = name:lower()
            if name ~= "" and not seen[key] then
                values[#values + 1], seen[key] = name, true
            end
        end
    end
    for _, name in ipairs(additions) do
        if not seen[name:lower()] then values[#values + 1] = name end
    end
    return table.concat(values, ", ")
end

local request_vary = { "Origin" }
local preflight_vary = { "Origin", "Access-Control-Request-Method", "Access-Control-Request-Headers" }

function Cors.apply(config, origin, response)
    local decorated, headers, vary = {}, {}, nil
    for key, value in pairs(response) do decorated[key] = value end
    for key, value in pairs(response.headers or {}) do
        local lower = key:lower()
        if lower == "vary" then
            vary = vary and (vary .. ", " .. value) or value
        elseif not lower:match("^access%-control%-") then
            headers[key] = value
        end
    end
    headers.Vary = merge_vary(vary, request_vary)
    local allowed = allowed_origin(config, origin)
    if allowed then
        headers["Access-Control-Allow-Origin"] = allowed
        if config.credentials then headers["Access-Control-Allow-Credentials"] = "true" end
        if config.exposed ~= "" then headers["Access-Control-Expose-Headers"] = config.exposed end
    end
    decorated.headers = headers
    return decorated
end

function Cors.preflight(config, request, route_exists)
    local headers = { Vary = table.concat(preflight_vary, ", ") }
    local origin = allowed_origin(config, request.origin)
    if not origin then return { status = 403, headers = headers, body = { error = "CORS origin is not allowed" } } end
    if not route_exists(request.cors_method) then
        return { status = 404, headers = headers, body = { error = "Route not found for CORS preflight" } }
    end
    local requested = request.cors_headers
    local allowed = {}
    if requested and requested ~= "" then
        for part in (requested .. ","):gmatch("(.-),") do
            local name = part:match("^%s*(.-)%s*$")
            if not header_name(name) or not config.allowed[name:lower()] then
                return { status = 403, headers = headers, body = { error = "CORS request header is not allowed" } }
            end
            allowed[#allowed + 1] = name
        end
    end
    headers["Access-Control-Allow-Origin"] = origin
    headers["Access-Control-Allow-Methods"] = request.cors_method
    headers["Access-Control-Max-Age"] = config.max_age
    if config.credentials then headers["Access-Control-Allow-Credentials"] = "true" end
    if #allowed > 0 then headers["Access-Control-Allow-Headers"] = table.concat(allowed, ", ") end
    return { status = 204, headers = headers }
end

return Cors
