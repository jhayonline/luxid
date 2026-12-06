local ffi = require("ffi")
ffi.cdef[[
int RAND_bytes(unsigned char *, int);
unsigned char *SHA256(const unsigned char *, size_t, unsigned char *);
]]
