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
