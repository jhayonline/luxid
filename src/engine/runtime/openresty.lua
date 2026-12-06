local Errors = require("engine.core.errors")
local json = require("cjson")
local decoder = json.new()
decoder.decode_invalid_numbers(false)
local max_json_bytes = 64 * 1024

local function read_json()
    local content_type = ngx.var.content_type or ""
    local media = content_type:lower():match("^%s*([^;%s]+)%s*")
    if media ~= "application/json" then return nil, 415, "Expected application/json" end

    if (tonumber(ngx.var.content_length) or 0) > max_json_bytes then
        return nil, 413, "Request body too large"
    end
    ngx.req.read_body()
    local body = ngx.req.get_body_data()
    if not body and ngx.req.get_body_file() then return nil, 413, "Request body too large" end
    if body and #body > max_json_bytes then return nil, 413, "Request body too large" end
    if not body or not body:match("^%s*{") then return nil, 400, "Expected a JSON object" end
    local ok, value = pcall(decoder.decode, body)
    if not ok then return nil, 400, "Invalid JSON" end
    return value
end
