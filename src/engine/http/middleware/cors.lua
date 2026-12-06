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
