local ffi = require("ffi")
ffi.cdef[[
    struct curl_slist;
    void *curl_easy_init(void);
    int curl_easy_setopt(void *, int, ...);
    int curl_easy_perform(void *);
    const char *curl_easy_strerror(int);
    void curl_easy_cleanup(void *);
    struct curl_slist *curl_slist_append(struct curl_slist *, const char *);
    void curl_slist_free_all(struct curl_slist *);
    void *tmpfile(void);
    unsigned long fwrite(const void *, unsigned long, unsigned long, void *);
    int fseek(void *, long, int);
    int fclose(void *);
]]

local option = {
    url = 10002, proxy = 10004, read_data = 10009, error_buffer = 10010,
    upload = 46, verify_peer = 64, ca_file = 10065, verify_host = 81,
    no_signal = 99, use_ssl = 119, timeout_ms = 155, connect_timeout_ms = 156,
    username = 10173, password = 10174, mail_from = 10186, recipients = 10187,
}

local Transport = {}

function Transport.send(settings, content)
    local available, curl = pcall(ffi.load, "curl")
    if not available and ffi.os == "Linux" then available, curl = pcall(ffi.load, "libcurl.so.4") end
    if not available then return nil, "worker email requires libcurl with SMTP support" end
    local host = settings.host
    if host:find(":", 1, true) then
        if not host:match("^[0-9a-fA-F:%.]+$") then return nil, "MAIL_HOST must be a hostname or IP address" end
        host = "[" .. host .. "]"
    elseif not host:match("^[A-Za-z0-9%.%-]+$") then
        return nil, "MAIL_HOST must be a hostname or IP address"
    end
    local scheme = settings.security == "implicit" and "smtps://" or "smtp://"
    local handle = curl.curl_easy_init()
    if handle == nil then return nil, "could not initialize SMTP transport" end

    local file, recipients
    local error_buffer = ffi.new("char[256]")
    local function check(code)
        if code ~= 0 then error(ffi.string(curl.curl_easy_strerror(code)), 0) end
    end
    local function set(name, value)
        if type(value) == "number" then value = ffi.cast("long", value) end
        check(curl.curl_easy_setopt(handle, option[name], value))
    end
    local ok, err = pcall(function()
        file = ffi.C.tmpfile()
        assert(file ~= nil, "could not buffer the SMTP message")
        content = content .. "\r\n"
        assert(tonumber(ffi.C.fwrite(content, 1, #content, file)) == #content and ffi.C.fseek(file, 0, 0) == 0,
            "could not buffer the SMTP message")
        for _, recipient in ipairs(settings.to) do
            local item = curl.curl_slist_append(recipients, "<" .. recipient .. ">")
            assert(item ~= nil, "could not allocate SMTP recipients")
            recipients = item
        end
        set("url", scheme .. host .. ":" .. settings.port)
        set("proxy", "")
        set("read_data", file)
        set("upload", 1)
        set("no_signal", 1)
        set("connect_timeout_ms", settings.timeout)
        set("timeout_ms", settings.timeout)
        set("mail_from", "<" .. settings.from .. ">")
        set("recipients", recipients)
        if settings.security ~= "none" then
            set("use_ssl", 3)
            set("verify_peer", 1)
            set("verify_host", 2)
            local ca = os.getenv("LUA_SSL_TRUSTED_CERTIFICATE")
            if ca and ca ~= "" then set("ca_file", ca) end
        end
        if settings.username and settings.username ~= "" then
            set("username", settings.username)
            set("password", settings.password)
        end
        set("error_buffer", error_buffer)
        local status = curl.curl_easy_perform(handle)
        if status ~= 0 and error_buffer[0] ~= 0 then error(ffi.string(error_buffer), 0) end
        check(status)
    end)
    curl.curl_easy_cleanup(handle)
    if recipients ~= nil then curl.curl_slist_free_all(recipients) end
    if file ~= nil then ffi.C.fclose(file) end
    if not ok then return nil, "SMTP delivery failed: " .. tostring(err) end
    return true
end

return Transport
