local ffi = require("ffi")
local Output = require("engine.cli.output")
ffi.cdef[[int open(const char *, int, ...); int flock(int, int); int symlink(const char *, const char *);]]
local source = arg[1]
local function quote(path)
    return "'" .. path:gsub("'", "'\\''") .. "'"
end

local function run(command)
    assert(os.execute(command) == 0, "upgrade failed: " .. command)
end

local function link(target, path)
    assert(ffi.C.symlink(target, path) == 0, "cannot create " .. path)
end

local function exists(path)
    return os.execute("test -e " .. quote(path) .. " || test -L " .. quote(path)) == 0
end

local function managed(path)
    return os.execute("test \"$(readlink " .. path .. ")\" = .luxid/current/" .. path) == 0
end

local function upgrade()
    local lock = ffi.C.open(".", 0)
    assert(lock >= 0 and ffi.C.flock(lock, 2) == 0, "cannot lock app directory")
    for _, dir in ipairs({ ".luxid", ".luxid/releases", ".luxid/legacy" }) do
        assert(not exists(dir) or os.execute("test -d " .. dir .. " && test ! -L " .. dir) == 0,
            "unexpected framework storage path: " .. dir)
    end
    if exists(".luxid/current") then
        assert(os.execute("test -L .luxid/current") == 0, "expected a framework release link")
    end
    local modern = exists("src/application.lua")
    local cli = exists("luxid") and "luxid" or "gen"
    local legacy_paths = modern and {} or { "engine", cli }
    for _, path in ipairs(legacy_paths) do
        assert(exists(path) or exists(".luxid/legacy/" .. path), "missing app " .. path)
        if not managed(path) and exists(path) then
            assert(os.execute("test ! -L " .. path) == 0 and not exists(".luxid/legacy/" .. path),
                "unexpected app path: " .. path)
        end
    end
    run("mkdir -p .luxid/releases")
    local release_paths = { "bin", "scripts", "config", "resources", "src/engine" }
    local current = ".luxid/current/"
    local unchanged = true
    for _, path in ipairs(release_paths) do
        if os.execute("diff -qr " .. quote(current .. path) .. " " .. quote(source .. "/" .. path) .. " >/dev/null 2>&1") ~= 0 then
            unchanged = false
            break
        end
    end
    if unchanged then
        Output.line("Already running the supplied Luxid release", "heading")
        return
    end
    local pipe = assert(io.popen("mktemp -d .luxid/releases/build.XXXXXX"))
    local stage = assert(pipe:read("*l"), "cannot stage release")
    pipe:close()
    local staged, err = pcall(function()
        run("mkdir " .. quote(stage .. "/src"))
        for _, path in ipairs(release_paths) do
            run("cp -R " .. quote(source .. "/" .. path) .. " " .. quote(stage .. "/" .. path))
        end
        if not modern then
            link("bin/luxid", stage .. "/luxid")
            link("src/engine", stage .. "/engine")
        end
        run("(cd " .. quote(stage) .. " && ./bin/luxid --version)")
    end)
    if not staged then
        run("rm -rf " .. stage)
        error(err, 0)
    end
    local next_link = stage .. "/activate"
    link(stage:sub(#".luxid/" + 1), next_link)
    if modern then
        assert(os.rename(next_link, ".luxid/current"))
        Output.line("Upgraded Luxid", "success")
        return
    end
    if not exists(".luxid/current") then
        run("mkdir -p .luxid/legacy")
        link("legacy", ".luxid/current")
    end
    if cli == "gen" then
        if managed("gen") then
            assert(os.remove("gen"))
        else
            run("mkdir -p .luxid/legacy")
            assert(os.rename("gen", ".luxid/legacy/gen"))
        end
        link(".luxid/current/luxid", "luxid")
    end
    for _, path in ipairs({ "engine", "luxid" }) do
        if not managed(path) then
            if exists(path) then assert(os.rename(path, ".luxid/legacy/" .. path)) end
            link(".luxid/current/" .. path, path)
        end
    end
    assert(os.rename(next_link, ".luxid/current"))
    Output.line("Upgraded Luxid", "success")
end

local ok, err = pcall(upgrade)
if not ok then Output.error(tostring(err), "luxid: "); os.exit(1) end
