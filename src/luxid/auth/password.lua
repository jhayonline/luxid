local ffi = require("ffi")
ffi.cdef[[
int sodium_init(void);
size_t crypto_pwhash_strbytes(void);
unsigned long long crypto_pwhash_opslimit_interactive(void);
size_t crypto_pwhash_memlimit_interactive(void);
int crypto_pwhash_alg_argon2id13(void);
int crypto_pwhash_str_alg(char *, const char *, unsigned long long, unsigned long long, size_t, int);
int crypto_pwhash_str_verify(const char *, const char *, unsigned long long);
]]
local function load_sodium()
    local candidates = ffi.os == "OSX" and {
        "/opt/homebrew/opt/libsodium/lib/libsodium.dylib",
        "/usr/local/opt/libsodium/lib/libsodium.dylib",
    } or { "sodium", "libsodium.so.26", "libsodium.so.23" }
    local configured = os.getenv("LUXID_SODIUM_LIB")
    if configured then table.insert(candidates, 1, configured) end
    for _, path in ipairs(candidates) do
        local ok, library = pcall(ffi.load, path)
        if ok then return library end
    end
    error("cannot load libsodium; set LUXID_SODIUM_LIB")
end

local sodium = load_sodium()
assert(sodium.sodium_init() >= 0, "cannot initialize libsodium")

local Password = {}

function Password.hash(value)
    local encoded = ffi.new("char[?]", sodium.crypto_pwhash_strbytes())
    local result = sodium.crypto_pwhash_str_alg(encoded, value, #value, sodium.crypto_pwhash_opslimit_interactive(),
        sodium.crypto_pwhash_memlimit_interactive(), sodium.crypto_pwhash_alg_argon2id13())
    assert(result == 0, "cannot hash password")
    return ffi.string(encoded)
end

function Password.verify(encoded, value)
    return sodium.crypto_pwhash_str_verify(encoded, value, #value) == 0
end

return Password
