local Cache = {}

local memory = {}
local memory_size = 0
local sequence = 0
local memory_limit = 1000

local function mode()
    local configured = os.getenv("LUXID_CACHE_DRIVER")
    if configured == "memory" then return "memory" end
    if configured and configured ~= "shared" then
        error('LUXID_CACHE_DRIVER must be "memory" or "shared"', 2)
    end
    if ngx and ngx.shared and ngx.shared.luxid_cache then return "shared" end
    if configured == "shared" then
        error("shared cache is unavailable; use OpenResty with the luxid_cache shared dictionary", 2)
    end
    return "memory"
end

local function validate_key(key)
    assert(type(key) == "string" and key ~= "", "cache keys must be non-empty strings")
end

local function validate_ttl(ttl)
    assert(ttl == nil or (type(ttl) == "number" and ttl > 0), "cache expiration must be a positive number of seconds")
end

local function now()
    if ngx and ngx.now then return ngx.now() end
    return os.time()
end

local function shared_dictionary()
    local dictionary = ngx and ngx.shared and ngx.shared.luxid_cache
    assert(dictionary, "shared cache is unavailable; use OpenResty with the luxid_cache shared dictionary")
    return dictionary
end

local function json_codec()
    local ok, codec = pcall(require, "cjson.safe")
    assert(ok, "shared cache requires OpenResty's cjson.safe module")
    return codec
end

local function clear_expired_memory()
    local current = now()
    for key, entry in pairs(memory) do
        if entry.expires_at and entry.expires_at <= current then
            memory[key] = nil
            memory_size = memory_size - 1
        end
    end
end

local function make_memory_room(key)
    if memory[key] or memory_size < memory_limit then return end
    local oldest_key, oldest_sequence
    for candidate, entry in pairs(memory) do
        if not oldest_sequence or entry.sequence < oldest_sequence then
            oldest_key, oldest_sequence = candidate, entry.sequence
        end
    end
    if oldest_key then
        memory[oldest_key] = nil
        memory_size = memory_size - 1
    end
end

function Cache.driver()
    return mode()
end

function Cache.get(key)
    validate_key(key)
    if mode() == "shared" then
        local encoded = shared_dictionary():get(key)
        if encoded == nil then return nil end
        local value, err = json_codec().decode(encoded)
        assert(value ~= nil, "could not decode cached value: " .. tostring(err))
        return value
    end

    local entry = memory[key]
    if not entry then return nil end
    if entry.expires_at and entry.expires_at <= now() then
        memory[key] = nil
        memory_size = memory_size - 1
        return nil
    end
    return entry.value
end

function Cache.put(key, value, ttl)
    validate_key(key)
    validate_ttl(ttl)
    assert(value ~= nil, "cache values cannot be nil; use delete to remove a key")

    if mode() == "shared" then
        local encoded, err = json_codec().encode(value)
        assert(encoded, "could not encode cached value: " .. tostring(err))
        local ok, set_error = shared_dictionary():set(key, encoded, ttl)
        if not ok then error("could not store cache value: " .. tostring(set_error), 2) end
        return true
    end

    clear_expired_memory()
    make_memory_room(key)
    sequence = sequence + 1
    if not memory[key] then memory_size = memory_size + 1 end
    memory[key] = { value = value, expires_at = ttl and now() + ttl, sequence = sequence }
    return true
end

function Cache.delete(key)
    validate_key(key)
    if mode() == "shared" then return shared_dictionary():delete(key) end
    local existed = memory[key] ~= nil
    if existed then
        memory[key] = nil
        memory_size = memory_size - 1
    end
    return existed
end

function Cache.remember(key, ttl, work)
    validate_key(key)
    validate_ttl(ttl)
    assert(type(work) == "function", "cache remember requires a function")
    local value = Cache.get(key)
    if value ~= nil then return value end
    value = work()
    if value ~= nil then Cache.put(key, value, ttl) end
    return value
end

function Cache.clear()
    if mode() == "shared" then
        shared_dictionary():flush_all()
        return true
    end
    memory = {}
    memory_size = 0
    return true
end

return Cache
