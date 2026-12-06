local RateLimit = {}

local function positive_integer(value, maximum)
    return type(value) == "number" and value >= 1 and value <= maximum and value == math.floor(value)
end
