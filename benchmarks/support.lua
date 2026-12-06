local ffi = require("ffi")
local socket = require("socket")

ffi.cdef[[
int fork(void);
int setpgid(int pid, int group);
int execl(const char *path, const char *arg0, ...);
void _exit(int status);
int kill(int pid, int signal);
int waitpid(int pid, int *status, int options);
int setenv(const char *name, const char *value, int overwrite);
int unsetenv(const char *name);
struct luxid_bench_limit { uint64_t current; uint64_t maximum; };
int getrlimit(int resource, struct luxid_bench_limit *limit);
int setrlimit(int resource, const struct luxid_bench_limit *limit);
int pipe(int *descriptors);
int fcntl(int fd, int command, ...);
int dup2(int source, int destination);
int close(int fd);
long write(int fd, const char *data, unsigned long size);
struct luxid_bench_time { long seconds; long nanoseconds; };
int clock_gettime(int clock, struct luxid_bench_time *time);
]]

local C = ffi.C
local clock = ffi.new("struct luxid_bench_time[1]")
local monotonic = ffi.os == "OSX" and 6 or 1
local Support = {}

function Support.now()
    assert(C.clock_gettime(monotonic, clock) == 0)
    return tonumber(clock[0].seconds) + tonumber(clock[0].nanoseconds) / 1e9
end

function Support.limits()
    local resource = ffi.os == "OSX" and 8 or 7
    local limit = ffi.new("struct luxid_bench_limit[1]")
    assert(C.getrlimit(resource, limit) == 0)
    if limit[0].current < 4096 then
        limit[0].current = math.min(4096, tonumber(limit[0].maximum))
        C.setrlimit(resource, limit)
        assert(C.getrlimit(resource, limit) == 0)
    end
    local files = { tonumber(limit[0].current), tonumber(limit[0].maximum) }
    assert(C.getrlimit(ffi.os == "OSX" and 5 or 9, limit) == 0)
    return files, { tonumber(limit[0].current), tonumber(limit[0].maximum) }
end

local function quote(value)
    return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function command(args, cwd)
    local parts = {}
    for index, value in ipairs(args) do parts[index] = quote(value) end
    return (cwd and ("cd " .. quote(cwd) .. " && ") or "") .. "exec " .. table.concat(parts, " ")
end

function Support.run(args, options)
    options = options or {}
    local shell = command(args, options.cwd)
    if options.input then shell = shell .. " < " .. quote(options.input) end
    if options.stderr then shell = shell .. " 2> " .. quote(options.stderr) end
    local output = assert(io.popen("(" .. shell .. "); printf '\\n%d\\n' \"$?\"", "r"))
    local data = output:read("*a")
    output:close()
    local body, code = data:match("^(.*)\n(%d+)\n$")
    assert(code == "0", ("%s failed (%s)\n%s"):format(args[1], tostring(code), body or data))
    return (body:gsub("%s+$", ""))
end

function Support.read(path)
    local file = assert(io.open(path, "rb"))
    local data = file:read("*a")
    file:close()
    return data
end

function Support.write(path, data)
    local file = assert(io.open(path, "wb"))
    assert(file:write(data))
    assert(file:close())
end

function Support.scope(work, cleanup)
    local ok, result = xpcall(work, debug.traceback)
    local clean, err = pcall(cleanup)
    if not ok then
        if not clean then io.stderr:write(tostring(err), "\n") end
        error(result, 0)
    end
    if not clean then error(err, 0) end
    return result
end

function Support.temp(work)
    local directory = Support.run({ "mktemp", "-d", (os.getenv("TMPDIR") or "/tmp") .. "/luxid-bench.XXXXXX" })
    return Support.scope(function() return work(directory) end, function()
        Support.run({ "rm", "-r", "--", directory })
    end)
end

Support.root = Support.run({ "pwd", "-P" })

function Support.env(values, work)
    local previous = {}
    for key, value in pairs(values) do
        previous[key] = os.getenv(key) or false
        assert((value == false and C.unsetenv(key) or C.setenv(key, tostring(value), 1)) == 0)
    end
    return Support.scope(work, function()
        for key, value in pairs(previous) do
            assert((value == false and C.unsetenv(key) or C.setenv(key, tostring(value), 1)) == 0)
        end
    end)
end

function Support.start(args, options)
    Support.write(options.output, "")
    if options.stderr then Support.write(options.stderr, "") end
    local shell = command(args, options.cwd)
    if not options.stdin then shell = shell .. " < /dev/null" end
    shell = shell .. " > " .. quote(options.output)
    shell = shell .. (options.stderr and (" 2> " .. quote(options.stderr)) or " 2>&1")
    local input
    if options.stdin then
        input = ffi.new("int[2]")
        assert(C.pipe(input) == 0)
        local set_fd_flags, close_on_exec = 2, ffi.new("int", 1)
        if C.fcntl(input[1], set_fd_flags, close_on_exec) < 0 then
            C.close(input[0])
            C.close(input[1])
            error("could not configure child stdin")
        end
    end
    local pid = C.fork()
    if pid == 0 then
        C.setpgid(0, 0)
        if input then
            if C.dup2(input[0], 0) < 0 then C._exit(126) end
            C.close(input[0])
            C.close(input[1])
        end
        C.execl("/bin/sh", "sh", "-c", shell, nil)
        C._exit(127)
    end
    if input then C.close(input[0]) end
    if pid < 0 then
        if input then C.close(input[1]) end
        error("could not start " .. args[1])
    end
    C.setpgid(pid, pid)

    local process = { pid = tonumber(pid) }
    local status = ffi.new("int[1]")
    local code
    local offset = 0
    function process:poll()
        if code then return code end
        local result = C.waitpid(pid, status, 1)
        assert(result >= 0 or ffi.errno() == 4, "could not check child exit status")
        if result > 0 then
            local signal = status[0] % 128
            code = signal == 0 and math.floor(status[0] / 256) or 128 + signal
        end
        return code
    end
    function process:wait(timeout)
        local deadline = timeout and Support.now() + timeout
        repeat
            local result = self:poll()
            if result then return result end
            socket.sleep(0.01)
        until deadline and Support.now() >= deadline
    end
    function process:close_input()
        if input then
            C.close(input[1])
            input = nil
        end
    end
    function process:stop()
        self:close_input()
        if self:poll() then return end
        C.kill(-pid, 15)
        if not self:wait(5) then
            C.kill(-pid, 9)
            assert(self:wait(5), "child process did not stop")
        end
    end
    function process:send(data)
        assert(input, "child stdin is closed")
        local written = 0
        while written < #data do
            local chunk = data:sub(written + 1)
            local count = C.write(input[1], chunk, #chunk)
            assert(count > 0, "could not write to child stdin")
            written = written + tonumber(count)
        end
    end
    function process:line(timeout)
        local deadline = Support.now() + timeout
        repeat
            local file = io.open(options.output, "rb")
            if file then
                file:seek("set", offset)
                local data = file:read("*a")
                file:close()
                local finish = data:find("\n", 1, true)
                if finish then
                    offset = offset + finish
                    return data:sub(1, finish - 1)
                end
            end
            if self:poll() then return nil end
            socket.sleep(0.005)
        until Support.now() >= deadline
    end
    return process
end

function Support.free_port(port)
    local listener = assert(socket.tcp4())
    assert(listener:setoption("reuseaddr", true))
    local ok, err = listener:bind("127.0.0.1", port or 0)
    local _, selected
    if ok then _, selected = listener:getsockname() end
    listener:close()
    return selected, err
end

function Support.load_binary()
    local manifest = Support.root .. "/benchmarks/http-load/Cargo.toml"
    Support.run({ "cargo", "build", "--quiet", "--locked", "--release", "--manifest-path", manifest,
        "--target-dir", Support.root .. "/benchmarks/http-load/target" })
    return Support.root .. "/benchmarks/http-load/target/release/luxid-http-load"
end

return Support
