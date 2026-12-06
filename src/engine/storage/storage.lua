local ffi = require("ffi")
ffi.cdef[[
    int open(const char *, int, ...);
    int openat(int, const char *, int, ...);
    int mkdir(const char *, unsigned int);
    int mkdirat(int, const char *, unsigned int);
    int renameat(int, const char *, int, const char *);
    int unlinkat(int, const char *, int);
    long read(int, void *, unsigned long);
    long write(int, const void *, unsigned long);
    int close(int);
    char *strerror(int);
]]
