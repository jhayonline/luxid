local ffi = require("ffi")
ffi.cdef[[
int RAND_bytes(unsigned char *, int);
unsigned char *SHA256(const unsigned char *, size_t, unsigned char *);
]]
local function load_crypto()
    local candidates = ffi.os == "OSX" and {
        "/opt/homebrew/opt/openresty-openssl3/lib/libcrypto.3.dylib",
        "/usr/local/opt/openresty-openssl3/lib/libcrypto.3.dylib",
        "/opt/homebrew/opt/openssl@3/lib/libcrypto.3.dylib",
        "/usr/local/opt/openssl@3/lib/libcrypto.3.dylib",
    } or { "crypto", "libcrypto.so.3", "libcrypto.so.1.1" }
    local configured = os.getenv("LUXID_OPENSSL_LIB")
    if configured then table.insert(candidates, 1, configured) end
    for _, path in ipairs(candidates) do
        local ok, library = pcall(ffi.load, path)
        if ok then return library end
    end
    error("cannot load a versioned OpenSSL 3 libcrypto; set LUXID_OPENSSL_LIB")
end

local crypto = load_crypto()
local Token = {}

local function hex(buffer)
    return (ffi.string(buffer, 32):gsub(".", function(byte)
        return string.format("%02x", byte:byte())
    end))
end

function Token.new()
    local buffer = ffi.new("unsigned char[32]")
    assert(crypto.RAND_bytes(buffer, 32) == 1, "cannot generate token")
    return hex(buffer)
end

function Token.digest(value)
    local buffer = ffi.new("unsigned char[32]")
    assert(crypto.SHA256(value, #value, buffer) ~= nil, "cannot hash token")
    return hex(buffer)
end

return Token
