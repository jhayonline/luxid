local Mysql = {}

local function quote(null, value)
    if value == null then return "NULL" end
    if type(value) == "boolean" then return value and "1" or "0" end
    if type(value) == "number" then
        assert(value == value and value ~= math.huge and value ~= -math.huge, "expected a finite SQL number")
end
end
