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

local function read_uploads()
    local Upload = require("engine.storage.upload")
    local boundary, status, message = Upload.boundary(ngx.var.content_type or "")
    if not boundary then return nil, status, message end
    if (tonumber(ngx.var.content_length) or 0) > Upload.max_body_bytes then
        return nil, 413, "Upload request exceeds 8 MiB"
    end
    ngx.req.read_body()
    local body = ngx.req.get_body_data()
    if not body then
        local path = ngx.req.get_body_file()
        if path then
            local file = assert(io.open(path, "rb"))
            local bytes, err = file:read(Upload.max_body_bytes + 1)
            file:close()
            if err then error(err, 0) end
            body = bytes
        end
    end
    if not body then return nil, 400, "Expected a multipart body" end
    if #body > Upload.max_body_bytes then return nil, 413, "Upload request exceeds 8 MiB" end
    return Upload.parse(body, boundary)
end

local function encode(response)
    local body = response.body
    if response.download_name then return body end
    if response.is_array and #body == 0 then body = json.empty_array end
    if response.is_page then
        body = {
            data = #body.data == 0 and json.empty_array or body.data,
            next_cursor = body.next_cursor or json.null,
        }
    end
    return json.encode(body)
end

local OpenResty = {}

function OpenResty.serve(app)
    local request = { read_query = ngx.req.get_uri_args, read_json = read_json, read_uploads = read_uploads,
        json_null = json.null, authorization = ngx.var.http_authorization }
    local method, path = ngx.req.get_method(), ngx.var.uri
    if app.cors then
        request.origin = ngx.var.http_origin
        if method == "OPTIONS" then
            request.cors_method = ngx.var.http_access_control_request_method
            request.cors_headers = ngx.var.http_access_control_request_headers
        end
    end
    local response = app:dispatch(method, path, request)
    local payload
    if response.status ~= 204 then
        local ok
        ok, payload = xpcall(encode, Errors.trace, response)
        if not ok then
            local headers = response.headers
            response = Errors.internal(method, path, payload, app.environment)
            response.headers = headers
            payload = json.encode(response.body)
        end
    end
    if response.download_name then
        ngx.header["Content-Type"] = "application/octet-stream"
        ngx.header["Content-Disposition"] = 'attachment; filename="' .. response.download_name .. '"'
        ngx.header["X-Content-Type-Options"] = "nosniff"
    else
        ngx.header["Content-Type"] = "application/json"
    end
    ngx.status = response.status
    ngx.header["Allow"] = response.allow
    ngx.header["WWW-Authenticate"] = response.challenge
    if response.retry_after then ngx.header["Retry-After"] = response.retry_after end
    if response.headers then
        for name, value in pairs(response.headers) do ngx.header[name] = value end
    end
    if response.status == 204 then return ngx.exit(204) end
    ngx.print(payload)
end

return OpenResty
