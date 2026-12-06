local Mail = {}

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function base64(value)
    local output = {}
    for index = 1, #value, 3 do
        local first = value:byte(index)
        local second = value:byte(index + 1)
        local third = value:byte(index + 2)
        local number = first * 65536 + (second or 0) * 256 + (third or 0)
        local a = math.floor(number / 262144) % 64 + 1
        local b = math.floor(number / 4096) % 64 + 1
        local c = math.floor(number / 64) % 64 + 1
        local d = number % 64 + 1
        output[#output + 1] = alphabet:sub(a, a)
        output[#output + 1] = alphabet:sub(b, b)
        output[#output + 1] = second and alphabet:sub(c, c) or "="
        output[#output + 1] = third and alphabet:sub(d, d) or "="
    end
    return table.concat(output)
end

local function base64_lines(value)
    local encoded = base64(value)
    local lines = {}
    for index = 1, #encoded, 76 do
        lines[#lines + 1] = encoded:sub(index, index + 75)
    end
    return table.concat(lines, "\r\n")
end

local function safe_header(value, name, required)
    if type(value) ~= "string" or (required and value == "") then
        return nil, name .. " must be " .. (required and "a non-empty string" or "a string")
    end
    if value:find("[\r\n%z]") then return nil, name .. " cannot contain a line break or NUL byte" end
    return value
end

local function address(value, name)
    if type(value) ~= "string" or value == "" or value:find("[%s<>\r\n%z]") then
        return nil, name .. " must be a plain email address without a display name"
    end
    local at = value:find("@", 1, true)
    if not at or at == 1 or at == #value or value:find("@", at + 1, true) then
        return nil, name .. " must be a valid email address"
    end
    return value
end

local function recipients(value)
    if type(value) == "string" then value = { value } end
    if type(value) ~= "table" or #value == 0 then return nil, "to must be an email address or a non-empty list of addresses" end
    local result = {}
    for index, item in ipairs(value) do
        local valid, err = address(item, "to[" .. index .. "]")
        if not valid then return nil, err end
        result[index] = valid
    end
    return result
end

local function encode_subject(value)
    if not value:find("[^\1-\127]") and #value <= 60 then return value end
    local words = {}
    local index = 1
    while index <= #value do
        local finish = math.min(index + 29, #value)
        while finish > index and finish < #value and value:byte(finish + 1) >= 128 and value:byte(finish + 1) <= 191 do
            finish = finish - 1
        end
        words[#words + 1] = "=?UTF-8?B?" .. base64(value:sub(index, finish)) .. "?="
        index = finish + 1
    end
    return table.concat(words, "\r\n ")
end

local function normalize_body(value)
    return (value:gsub("\r\n", "\n"):gsub("\r", "\n"))
end

local function validate_content(options)
    local subject, subject_error = safe_header(options.subject, "subject", true)
    if not subject then return nil, subject_error end
    if options.text ~= nil and type(options.text) ~= "string" then return nil, "text must be a string" end
    if options.html ~= nil and type(options.html) ~= "string" then return nil, "html must be a string" end
    if options.text == nil and options.html == nil then return nil, "provide a text body, an HTML body, or both" end
    return true
end

local function message(options, from, to)
    local headers = {
        "From: " .. from,
        "To: " .. table.concat(to, ", "),
        "Subject: " .. encode_subject(options.subject),
        "Date: " .. os.date("!%a, %d %b %Y %H:%M:%S +0000"),
        "MIME-Version: 1.0",
    }
    local text = options.text and normalize_body(options.text)
    local html = options.html and normalize_body(options.html)
    if text and html then
        local boundary = string.format("luxid_%x_%x", os.time(), math.random(0, 2147483647))
        headers[#headers + 1] = 'Content-Type: multipart/alternative; boundary="' .. boundary .. '"'
        local body = {
            "--" .. boundary,
            "Content-Type: text/plain; charset=UTF-8",
            "Content-Transfer-Encoding: base64",
            "",
            base64_lines(text),
            "--" .. boundary,
            "Content-Type: text/html; charset=UTF-8",
            "Content-Transfer-Encoding: base64",
            "",
            base64_lines(html),
            "--" .. boundary .. "--",
        }
        return table.concat(headers, "\r\n") .. "\r\n\r\n" .. table.concat(body, "\r\n")
    end

    local kind, body = text and "text/plain" or "text/html", text or html
    headers[#headers + 1] = "Content-Type: " .. kind .. "; charset=UTF-8"
    headers[#headers + 1] = "Content-Transfer-Encoding: base64"
    return table.concat(headers, "\r\n") .. "\r\n\r\n" .. base64_lines(body)
end

local function read_reply(connection)
    local lines, code = {}, nil
    for _ = 1, 50 do
        local line, err = connection:receive("*l")
        if not line then error("could not read SMTP response: " .. tostring(err), 0) end
        if #line > 4096 then error("SMTP response line exceeded 4096 bytes", 0) end
        local line_code = tonumber(line:sub(1, 3))
        if not line_code or (code and line_code ~= code) then error("invalid SMTP response: " .. line, 0) end
        code = line_code
        lines[#lines + 1] = line
        if line:sub(4, 4) == " " then return code, table.concat(lines, " | ") end
        if line:sub(4, 4) ~= "-" then error("invalid SMTP response: " .. line, 0) end
    end
    error("SMTP response contained too many lines", 0)
end

local function expect(connection, expected, action)
    local code, response = read_reply(connection)
    if type(expected) == "number" then expected = { [expected] = true } end
    if not expected[code] then
        error(string.format("SMTP %s failed with code %d: %s", action, code, response), 0)
    end
    return response
end

local function command(connection, line, expected, action)
    local sent, err = connection:send(line .. "\r\n")
    if not sent then error("could not send SMTP " .. action .. ": " .. tostring(err), 0) end
    return expect(connection, expected, action)
end

local function tls(connection, host)
    local session, err = connection:sslhandshake(nil, host, true)
    if not session then error("SMTP TLS handshake failed: " .. tostring(err), 0) end
end

---@param options Luxid.MailMessage
---@return boolean?, string?
local function send(options)
    if type(options) ~= "table" then return nil, "mail.send expects a message table" end

    local scope = package.loaded["engine.testing.test_scope"]
    local fake = scope and scope.get("mail")
    local host, from
    if not fake then
        host = os.getenv("MAIL_HOST")
        if not host or host == "" then return nil, "set MAIL_HOST to your SMTP server" end
        if host:find("[%s\r\n%z]") then return nil, "MAIL_HOST cannot contain whitespace or line breaks" end
        local from_error
        from, from_error = address(os.getenv("MAIL_FROM"), "MAIL_FROM")
        if not from then return nil, from_error .. "; set MAIL_FROM in .env" end
    end
    local to, to_error = recipients(options.to)
    if not to then return nil, to_error end
    local valid, content_error = validate_content(options)
    if not valid then return nil, content_error end
    if fake then return fake.send(options, to) end
    local content = message(options, from, to)

    local port = tonumber(os.getenv("MAIL_PORT") or "587")
    if not port or port < 1 or port > 65535 or port ~= math.floor(port) then
        return nil, "MAIL_PORT must be an integer from 1 to 65535"
    end
    local security = os.getenv("MAIL_TLS") or "starttls"
    if security ~= "starttls" and security ~= "implicit" and security ~= "none" then
        return nil, 'MAIL_TLS must be "starttls", "implicit", or "none"'
    end
    local username, password = os.getenv("MAIL_USERNAME"), os.getenv("MAIL_PASSWORD")
    if (username ~= nil and username ~= "") ~= (password ~= nil and password ~= "") then
        return nil, "set both MAIL_USERNAME and MAIL_PASSWORD, or leave both unset"
    end
    if username and username ~= "" and security == "none" then
        return nil, "SMTP authentication requires TLS; set MAIL_TLS=starttls or implicit"
    end
    local timeout = tonumber(os.getenv("MAIL_TIMEOUT") or "10000")
    if not timeout or timeout < 1 or timeout > 60000 or timeout ~= math.floor(timeout) then
        return nil, "MAIL_TIMEOUT must be an integer from 1 to 60000 milliseconds"
    end

    content = content:gsub("\r\n", "\n"):gsub("\r", "\n"):gsub("\n", "\r\n")
    if not ngx or not ngx.socket then
        return require("engine.mail.mail_worker").send({
            host = host, port = port, security = security, username = username, password = password,
            timeout = timeout, from = from, to = to,
        }, content)
    end

    local connection = ngx.socket.tcp()
    connection:settimeout(timeout)
    local ok, err = connection:connect(host, port)
    if not ok then
        connection:close()
        return nil, "could not connect to SMTP server " .. host .. ":" .. port .. ": " .. tostring(err)
    end

    local succeeded, result = pcall(function()
        if security == "implicit" then tls(connection, host) end
        expect(connection, 220, "connection greeting")
        local capabilities = command(connection, "EHLO luxid.local", 250, "EHLO")
        if security == "starttls" then
            if not capabilities:upper():find("STARTTLS", 1, true) then
                error("SMTP server does not advertise STARTTLS; configure a TLS-enabled SMTP server", 0)
            end
            command(connection, "STARTTLS", 220, "STARTTLS")
            tls(connection, host)
            capabilities = command(connection, "EHLO luxid.local", 250, "EHLO after STARTTLS")
        end

        if username and username ~= "" then
            local upper = capabilities:upper()
            if upper:find("AUTH PLAIN", 1, true) or upper:find("AUTH=PLAIN", 1, true) then
                local encoded = base64("\0" .. username .. "\0" .. password)
                local sent, send_error = connection:send("AUTH PLAIN " .. encoded .. "\r\n")
                if not sent then error("could not send SMTP authentication: " .. tostring(send_error), 0) end
                local code, response = read_reply(connection)
                if code == 334 then command(connection, encoded, 235, "PLAIN authentication")
                elseif code ~= 235 then error("SMTP PLAIN authentication failed: " .. response, 0) end
            elseif upper:find("AUTH LOGIN", 1, true) or upper:find("AUTH=LOGIN", 1, true) then
                command(connection, "AUTH LOGIN", 334, "LOGIN authentication")
                command(connection, base64(username), 334, "LOGIN username")
                command(connection, base64(password), 235, "LOGIN password")
            else
                error("SMTP server did not advertise AUTH PLAIN or AUTH LOGIN", 0)
            end
        end

        command(connection, "MAIL FROM:<" .. from .. ">", 250, "MAIL FROM")
        for _, recipient in ipairs(to) do
            command(connection, "RCPT TO:<" .. recipient .. ">", { [250] = true, [251] = true }, "RCPT TO")
        end
        command(connection, "DATA", 354, "DATA")
        local wire_message = content:gsub("\r\n%.", "\r\n..")
        local sent, send_error = connection:send(wire_message .. "\r\n.\r\n")
        if not sent then error("could not send SMTP message body: " .. tostring(send_error), 0) end
        expect(connection, 250, "message delivery")
        pcall(function() command(connection, "QUIT", 221, "QUIT") end)
        return true
    end)
    pcall(connection.close, connection)
    if not succeeded then return nil, tostring(result) end
    return result
end

Mail.send = send

return Mail
