local RateLimit = {}

local function positive_integer(value, maximum)
    return type(value) == "number" and value >= 1 and value <= maximum and value == math.floor(value)
end

local function increment_shared(store, key, limit, window)
    if not store then return nil end
    for _ = 1, 2 do
        local added, err = store:safe_add(key, 1, window)
        if added then return 1 end
        if err ~= "exists" then return nil end
        local count, increment_error = store:incr(key, 1)
end
end
