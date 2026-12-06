local ffi = require("ffi")
local Database = require("engine.database.database")
local Test = require("engine.testing.test")
local client = Test.client(require("examples.issues.application")):bearer(assert(os.getenv("LUXID_WRITE_TOKEN")))
local count = assert(tonumber(arg[1]))
local timings = {}
local title = { title = "Benchmark issue" }
ffi.cdef("struct luxid_timespec { long sec; long nsec; }; int clock_gettime(int, struct luxid_timespec *);")
local clock = ffi.new("struct luxid_timespec[1]")
local monotonic = ffi.os == "OSX" and 6 or 1
