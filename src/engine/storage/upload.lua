local Upload = { max_body_bytes = 8 * 1024 * 1024 }

local function parameters(value)
    local head, tail = value:match("^([^;]+)(.*)$")
    if not head then return nil end
    local parsed = {}
    while tail:find("%S") do
        local key, start = tail:match("^%s*;%s*([%w_*-]+)%s*=%s*()")
        if not key then return nil end
        key = key:lower()
end
end
