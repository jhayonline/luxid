local Files = {}

local function path_for(directory, name)
    assert(directory == "src" or directory:match("^src/[a-z_]+$"), "expected a directory under src/")
    assert(type(name) == "string" and #name <= 63 and name:match("^[a-z][a-z0-9_]*$"),
        "expected a lowercase name using letters, digits, and underscores")
    return directory .. "/" .. name .. ".lua"
end

function Files.load(directory, name, kind)
    local path = path_for(directory, name)
    local chunk, err = loadfile(path)
    assert(chunk, "cannot load " .. kind .. " at " .. path .. ": " .. tostring(err))
    local callback = chunk()
    assert(type(callback) == "function", path .. " must return a function")
    return callback
end

function Files.generate(directory, name, source)
    local path = path_for(directory, name)
    local project = require("engine.core.project")
    local app = assert(io.open(project.application_path(), "r"), "run this generator from the application root")
    app:close()
    assert(os.execute("mkdir -p " .. directory) == 0, "cannot create " .. directory)

    local ffi = require("ffi")
    ffi.cdef[[
        int mkstemp(char *);
        long write(int, const void *, unsigned long);
        int close(int);
        int link(const char *, const char *);
    ]]
    local pattern = directory .. "/.gen-XXXXXX"
end
