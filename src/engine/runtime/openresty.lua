local Errors = require("engine.core.errors")
local json = require("cjson")
local decoder = json.new()
decoder.decode_invalid_numbers(false)
local max_json_bytes = 64 * 1024

local function read_json()
    local content_type = ngx.var.content_type or ""
    local media = content_type:lower():match("^%s*([^;%s]+)%s*")
    if media ~= "application/json" then return nil, 415, "Expected application/json" end
end
