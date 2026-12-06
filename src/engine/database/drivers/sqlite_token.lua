local ffi = require("ffi")
ffi.cdef[[
int RAND_bytes(unsigned char *, int);
unsigned char *SHA256(const unsigned char *, size_t, unsigned char *);
]]
local function load_crypto()
    if ffi.os ~= "OSX" then return ffi.load("crypto") end
    local candidates = {
        "/opt/homebrew/opt/openresty-openssl3/lib/libcrypto.3.dylib",
        "/usr/local/opt/openresty-openssl3/lib/libcrypto.3.dylib",
        "/opt/homebrew/opt/openssl@3/lib/libcrypto.3.dylib",
        "/usr/local/opt/openssl@3/lib/libcrypto.3.dylib",
    }
    local configured = os.getenv("LUXID_OPENSSL_LIB")
end
