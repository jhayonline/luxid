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
end
