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
