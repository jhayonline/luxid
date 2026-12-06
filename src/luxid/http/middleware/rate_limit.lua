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

local function memory_counter(window)
    local entries, size, sweep_at = {}, 0, 0
    return function(key)
        local now = os.time()
        if now >= sweep_at then
            for id, entry in pairs(entries) do
                if entry.expires <= now then
                    entries[id] = nil
                    size = size - 1
                end
            end
            sweep_at = now + math.min(window, 10)
        end
        local entry = entries[key]
        if not entry then
            if size >= 4096 then return nil end
            size = size + 1
        end
        if not entry or entry.expires <= now then
            entry = { count = 0, expires = now + window }
            entries[key] = entry
        end
        entry.count = entry.count + 1
        return entry.count, entry.expires - now
    end
end

local function client_ip(context)
    if ngx and ngx.var then return ngx.var.remote_addr end
    return context.request and context.request.client_ip or "127.0.0.1"
end

function RateLimit.new(options)
    assert(type(options) == "table", "expected rate limit options")
    local name, limit, window = options.name, options.limit, options.window
    assert(type(name) == "string" and #name <= 64 and name:match("^[a-z][a-z0-9_.-]*$"),
        "expected a lowercase rate limiter name")
    assert(positive_integer(limit, 1000000000), "rate limit must be a positive integer up to 1000000000")
    assert(positive_integer(window, 31536000), "rate limit window must be a whole number of seconds from 1 to 31536000")
    local identity = options.key or client_ip
    assert(type(identity) == "function", "rate limit key must be a function")
    local dictionary = options.dictionary or "luxid_rate_limits"
    local limited = options.message or "Too many requests"
    local unavailable = options.unavailable_message or "Rate limiter temporarily unavailable"
    local increment_memory = memory_counter(window)
    local prefix = name .. ":"

    return function(context)
        local id = identity(context)
        if type(id) == "number" and id > -math.huge and id < math.huge then id = tostring(id) end
        assert(type(id) == "string" and #id >= 1 and #id <= 256 and not id:find("%z"),
            "rate limit key must return a string of 1 to 256 bytes or a finite number")
        local key = prefix .. id
        local count, retry
        if ngx and ngx.shared then
            count, retry = increment_shared(ngx.shared[dictionary], key, limit, window)
        else
            count, retry = increment_memory(key)
        end
        if not count then return { status = 503, retry_after = 1, body = { error = unavailable } } end
        if count > limit then return { status = 429, retry_after = retry, body = { error = limited } } end
    end
end

return RateLimit
