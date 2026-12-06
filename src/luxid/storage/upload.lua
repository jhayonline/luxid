local Upload = { max_body_bytes = 8 * 1024 * 1024 }

local function parameters(value)
    local head, tail = value:match("^([^;]+)(.*)$")
    if not head then return nil end
    local parsed = {}
    while tail:find("%S") do
        local key, start = tail:match("^%s*;%s*([%w_*-]+)%s*=%s*()")
        if not key then return nil end
        key = key:lower()
        if parsed[key] ~= nil then return nil end
        tail = tail:sub(start)
        local parameter
        if tail:sub(1, 1) == '"' then
            local chunks, index = {}, 2
            while index <= #tail and tail:sub(index, index) ~= '"' do
                local byte = tail:sub(index, index)
                if byte == "\\" and index < #tail then
                    index = index + 1
                    byte = tail:sub(index, index)
                end
                chunks[#chunks + 1] = byte
                index = index + 1
            end
            if index > #tail then return nil end
            parameter, tail = table.concat(chunks), tail:sub(index + 1)
        else
            local last
            parameter, last = tail:match("^([^%s;\"%c]+)()")
            if not parameter then return nil end
            tail = tail:sub(last)
        end
        if parameter:find("%c") then return nil end
        parsed[key] = parameter
    end
    return head:match("^%s*(.-)%s*$"):lower(), parsed
end

function Upload.boundary(content_type)
    local media = content_type:match("^%s*([^;%s]+)")
    if not media or media:lower() ~= "multipart/form-data" then
        return nil, 415, "Expected multipart/form-data"
    end
    local _, values = parameters(content_type)
    local boundary = values and values.boundary
    if not boundary or #boundary == 0 or #boundary > 70 or boundary:sub(-1) == " "
        or boundary:find("[^%w'()+_,./:=? %-]") then
        return nil, 400, "Invalid multipart boundary"
    end
    return boundary
end

local function part_headers(raw)
    local headers = {}
    for line in (raw .. "\r\n"):gmatch("(.-)\r\n") do
        local key, value = line:match("^([%w%-]+):[ \t]*(.-)[ \t]*$")
        if not key or value:find("[%z\r\n]") then return nil end
        key = key:lower()
        if headers[key] ~= nil then return nil end
        headers[key] = value
    end
    return headers
end

function Upload.parse(body, boundary)
    local marker = "--" .. boundary
    local divider = "\r\n" .. marker
    local files, position = {}, #marker + 1
    local function invalid()
        return nil, 400, "Malformed multipart upload"
    end
    if body:sub(1, #marker) ~= marker then return invalid() end
    for _ = 1, 65 do
        local suffix = body:sub(position, position + 1)
        if suffix == "--" then
            if position + 1 == #body or body:sub(position + 2, position + 3) == "\r\n" then return files end
            return invalid()
        end
        if suffix ~= "\r\n" then return invalid() end
        local header_start = position + 2
        local header_end = body:find("\r\n\r\n", header_start, true)
        if not header_end or header_end - header_start > 8192 then return invalid() end
        local headers = part_headers(body:sub(header_start, header_end - 1))
        local kind, attributes = parameters(headers and headers["content-disposition"] or "")
        if kind ~= "form-data" or not attributes.name or attributes.name == "" then return invalid() end
        local start = header_end + 4
        local boundary_start, boundary_end = body:find(divider, start, true)
        while boundary_start do
            local ending = body:sub(boundary_end + 1, boundary_end + 2)
            if ending == "\r\n" or (ending == "--" and
                (boundary_end + 2 == #body or body:sub(boundary_end + 3, boundary_end + 4) == "\r\n")) then break end
            boundary_start, boundary_end = body:find(divider, boundary_end + 1, true)
        end
        if not boundary_start then return invalid() end
        if attributes.filename and attributes.filename ~= "" then
            local filename = attributes.filename:match("[^/\\]+$")
            if not filename or #filename > 255 then return invalid() end
            local name = attributes.name
            if files[name] ~= nil then
                files[name] = false
            else
                files[name] = {
                    filename = filename,
                    content_type = headers["content-type"] or "application/octet-stream",
                    size = boundary_start - start,
                    data = body:sub(start, boundary_start - 1),
                }
            end
        end
        position = boundary_end + 1
    end
    return nil, 400, "Too many multipart parts"
end

return Upload
