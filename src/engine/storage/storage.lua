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

local C = ffi.C
local mac = ffi.os == "OSX"
local arm = ffi.arch == "arm64" or ffi.arch == "arm"
local nofollow = mac and 0x100 or arm and 0x8000 or 0x20000
local directory = mac and 0x100000 or arm and 0x4000 or 0x10000
local cloexec = mac and 0x1000000 or 0x80000
local nonblock = mac and 0x4 or 0x800
local create = mac and 0x200 or 0x40
local exclusive = mac and 0x800 or 0x80
local directory_flags = directory + nofollow + cloexec
local file_flags = nofollow + cloexec + nonblock
local Disk = {}
Disk.__index = Disk

local function detail(operation, errno)
    return operation .. ": " .. ffi.string(C.strerror(errno or ffi.errno()))
end

local function segments(key)
    assert(type(key) == "string" and #key > 0 and #key <= 1024, "expected a relative storage key")
    local parts = {}
    for part in (key .. "/"):gmatch("(.-)/") do
        assert(#part <= 255 and part:match("^[A-Za-z0-9_][A-Za-z0-9_.-]*$"),
            "invalid storage key; use relative path segments made of letters, digits, underscores, hyphens, and dots")
        parts[#parts + 1] = part
    end
    return parts
end

local function parent(root, parts, create_dirs)
    local fd = C.open(root, directory_flags)
    local code = ffi.errno()
    if fd < 0 and code == 2 and create_dirs then
        if C.mkdir(root, 448) ~= 0 then
            code = ffi.errno()
            if code == 2 then
                local quoted = "'" .. root:gsub("'", "'\\''") .. "'"
                local created = os.execute("mkdir -p -m 700 -- " .. quoted)
                if created ~= 0 and created ~= true then return nil, "cannot create storage root" end
            elseif code ~= 17 then
                return nil, detail("cannot create storage root", code)
            end
        end
        fd = C.open(root, directory_flags)
        code = ffi.errno()
    end
    if fd < 0 then return nil, detail("cannot open storage root", code), code end
    for index = 1, #parts - 1 do
        local part = parts[index]
        local child = C.openat(fd, part, directory_flags)
        code = ffi.errno()
        if child < 0 and code == 2 and create_dirs then
            if C.mkdirat(fd, part, 448) ~= 0 and ffi.errno() ~= 17 then
                local err = detail("cannot create storage directory")
                C.close(fd)
                return nil, err
            end
            child = C.openat(fd, part, directory_flags)
            code = ffi.errno()
        end
        C.close(fd)
        if child < 0 then return nil, detail("cannot open storage directory", code), code end
        fd = child
    end
    return fd, parts[#parts]
end

local function temporary_name()
    local file, err = io.open("/dev/urandom", "rb")
    if not file then return nil, err end
    local bytes = file:read(12)
    file:close()
    if not bytes or #bytes ~= 12 then return nil, "cannot generate storage temporary name" end
    return ".upload-" .. bytes:gsub(".", function(byte) return ("%02x"):format(byte:byte()) end)
end

local function fake_disk(disk)
    local scope = package.loaded["engine.testing.test_scope"]
    local storage = scope and scope.get("storage")
    return storage and storage:disk(disk)
end

function Disk:put(key, data)
    assert(type(data) == "string", "storage data must be a string")
    local parts = segments(key)
    local fake = fake_disk(self)
    if fake then return fake:put(key, data) end
    local temp, err = temporary_name()
    if not temp then return nil, err end
    local folder, name = parent(self.root, parts, true)
    if not folder then return nil, name end
    local fd = C.openat(folder, temp, 1 + file_flags + create + exclusive, ffi.cast("unsigned int", 384))
    if fd < 0 then
        local failure = detail("cannot stage storage object")
        C.close(folder)
        return nil, failure
    end
    local bytes = ffi.cast("const char *", data)
    local offset, failure = 0, nil
    while offset < #data do
        local written = tonumber(C.write(fd, bytes + offset, #data - offset))
        if written > 0 then
            offset = offset + written
        elseif written == 0 or ffi.errno() ~= 4 then
            failure = detail("cannot write storage object")
            break
        end
    end
    if C.close(fd) ~= 0 and not failure then failure = detail("cannot close storage object") end
    if not failure and C.renameat(folder, temp, folder, name) ~= 0 then
        failure = detail("cannot save storage object")
    end
    if failure then C.unlinkat(folder, temp, 0) end
    C.close(folder)
    if failure then return nil, failure end
    return true
end

function Disk:get(key)
    local parts = segments(key)
    local fake = fake_disk(self)
    if fake then return fake:get(key) end
    local folder, name, code = parent(self.root, parts)
    if not folder then return nil, code == 2 and "not found" or name end
    local fd = C.openat(folder, name, file_flags)
    code = ffi.errno()
    C.close(folder)
    if fd < 0 then return nil, code == 2 and "not found" or detail("cannot open storage object", code) end
    local buffer = ffi.new("char[?]", 65536)
    local chunks, failure = {}, nil
    while true do
        local size = tonumber(C.read(fd, buffer, 65536))
        if size == 0 then break end
        if size > 0 then
            chunks[#chunks + 1] = ffi.string(buffer, size)
        elseif ffi.errno() ~= 4 then
            failure = detail("cannot read storage object")
            break
        end
    end
    C.close(fd)
    if failure then return nil, failure end
    return table.concat(chunks)
end

function Disk:delete(key)
    local parts = segments(key)
    local fake = fake_disk(self)
    if fake then return fake:delete(key) end
    local folder, name, code = parent(self.root, parts)
    if not folder then
        if code == 2 then return false end
        return nil, name
    end
    local status = C.unlinkat(folder, name, 0)
    code = ffi.errno()
    C.close(folder)
    if status == 0 then return true end
    if code == 2 then return false end
    return nil, detail("cannot delete storage object", code)
end

local Storage = {}

function Storage.local_disk(root)
    assert(mac or (ffi.os == "Linux" and (arm or ffi.arch == "x64" or ffi.arch == "x86")),
        "local storage supports macOS and Linux on ARM or x86")
    root = root or os.getenv("LUXID_STORAGE_PATH") or "storage/files"
    assert(type(root) == "string" and root ~= "" and not root:find("%z"), "expected a storage root directory")
    root = root:gsub("/+$", "")
    if root == "" then root = "/" end
    if root:sub(1, 1) ~= "/" then root = "./" .. root end
    return setmetatable({ root = root }, Disk)
end

local default
function Storage.disk()
    if not default then default = Storage.local_disk() end
    return default
end

return Storage
