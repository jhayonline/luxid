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
local function now()
    assert(ffi.C.clock_gettime(monotonic, clock) == 0)
    return tonumber(clock[0].sec) + tonumber(clock[0].nsec) * 1e-9
end
Database.query("SELECT 1")
print("ready")
io.flush()
assert(io.read("*l") == "go")
local start = now()
for i = 1, count do
    local before = now()
    local response = client:post("/issues", title)
    if response.status == 201 then timings[#timings + 1] = now() - before end
end
io.write(string.format("%.9f %.9f\n", start, now()))
for _, latency in ipairs(timings) do io.write(string.format("%.9f\n", latency)) end
