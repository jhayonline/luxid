local ffi = require("ffi")
ffi.cdef[[int setenv(const char *, const char *, int);]]

local Env = {}

local function trim(value)
    return value:match("^%s*(.-)%s*$")
end

local function value_from(raw, path, line_number)
    raw = trim(raw)
    local quote = raw:sub(1, 1)
    if quote == "'" or quote == '"' then
        local close, index = nil, 2
        while index <= #raw do
            local character = raw:sub(index, index)
            if quote == '"' and character == "\\" then
                index = index + 2
            elseif character == quote then
                close = index
                break
            else
                index = index + 1
            end
        end
        if not close or trim(raw:sub(close + 1)) ~= "" then
            error(string.format("%s:%d: unclosed or trailing text after quoted value", path, line_number), 0)
        end
        local value = raw:sub(2, close - 1)
        if quote == '"' then
            value = value:gsub("\\([\\\"nrt])", function(escaped)
                local escapes = { ["\\"] = "\\", ['"'] = '"', n = "\n", r = "\r", t = "\t" }
                return escapes[escaped]
            end)
        end
        return value
    end
    raw = raw:gsub("%s+#.*$", "")
    return trim(raw)
end

local function read(path)
    local file, err = io.open(path, "r")
    if not file then
        if err and err:find("No such file", 1, true) then return {} end
        local exists = io.open(path, "rb")
        if not exists then return {} end
        exists:close()
        error(string.format("cannot read %s: %s", path, tostring(err)), 0)
    end

    local variables, seen = {}, {}
    for line_number, line in ipairs((function()
        local lines = {}
        for value in file:lines() do lines[#lines + 1] = value end
        return lines
    end)()) do
        local content = trim(line)
        if content ~= "" and content:sub(1, 1) ~= "#" then
            local name, raw = content:match("^([A-Za-z_][A-Za-z0-9_]*)%s*=%s*(.*)$")
            if not name then
                file:close()
                error(string.format("%s:%d: expected KEY=value", path, line_number), 0)
            end
            if seen[name] then
                file:close()
                error(string.format("%s:%d: duplicate environment variable %s", path, line_number, name), 0)
            end
            seen[name] = true
            local value = value_from(raw, path, line_number)
            if value:find("%z") then
                file:close()
                error(string.format("%s:%d: environment values cannot contain a NUL byte", path, line_number), 0)
            end
            variables[#variables + 1] = { name = name, value = value }
        end
    end
    file:close()
    return variables
end

function Env.load(path)
    path = path or ".env"
    for _, variable in ipairs(read(path)) do
        if ffi.C.setenv(variable.name, variable.value, 0) ~= 0 then
            error("could not load " .. path .. ": failed to set " .. variable.name, 0)
        end
    end
end

function Env.write_nginx_directives(path, output)
    path = path or ".env"
    output = output or io.stdout
    local written = {}
    for _, variable in ipairs(read(path)) do
        if not written[variable.name] then
            output:write("env ", variable.name, ";\n")
            written[variable.name] = true
        end
    end
end

function Env.write_nginx_http_directives(output)
    output = output or io.stdout
    local resolver = os.getenv("LUA_DNS_RESOLVER")
    if resolver and resolver ~= "" then
        if resolver:find("[^%d%.:%s]") or resolver:find("[\r\n%z]") then
            error("LUA_DNS_RESOLVER must contain DNS server IP addresses separated by spaces", 0)
        end
        output:write("resolver ", resolver, ";\n")
    end
    local certificate = os.getenv("LUA_SSL_TRUSTED_CERTIFICATE")
    if not certificate or certificate == "" then return end
    if certificate:find("[%s;{}\"'\\$\r\n%z]") then
        error("LUA_SSL_TRUSTED_CERTIFICATE must be a path without whitespace or Nginx syntax characters", 0)
    end
    output:write('lua_ssl_trusted_certificate "', certificate, '";\nlua_ssl_verify_depth 5;\n')
end

return Env
