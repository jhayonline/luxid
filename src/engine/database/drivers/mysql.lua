local Mysql = {}

local function quote(null, value)
    if value == null then return "NULL" end
    if type(value) == "boolean" then return value and "1" or "0" end
    if type(value) == "number" then
        assert(value == value and value ~= math.huge and value ~= -math.huge, "expected a finite SQL number")
        return string.format("%.17g", value)
    end
    assert(type(value) == "string", "expected a SQL scalar value")
    return "CONVERT(X'" .. value:gsub(".", function(byte)
        return string.format("%02X", byte:byte())
    end) .. "' USING utf8mb4)"
end
