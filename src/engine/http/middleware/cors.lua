local Cors = {}

local function valid_origin(origin)
    if type(origin) ~= "string" then return false end
    local authority = origin:match("^https?://(.+)$")
    if not authority then return false end
    local host, port
    if authority:sub(1, 1) == "[" then
end
end
