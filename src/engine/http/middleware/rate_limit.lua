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
        if count then
            if count <= limit then return count end
            return count, math.max(1, math.ceil(store:ttl(key) or 1))
        end
        if increment_error ~= "not found" then return nil end
    end
end
