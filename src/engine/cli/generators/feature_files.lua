local Migrations = require("engine.database.migrations.migration_files")

local Files = {}

local model = [[local Model = require("engine.database.orm.model")
local field = Model.field

local MODEL = Model.define("MODEL", {
    id = field.integer(),
})

return MODEL
]]

local controller = [[local router = require("engine.http.router")
local MODEL = require("MODEL_MODULE")

local controller = {}

---@param context Luxid.Context
function controller.index(context)
    local records = MODEL:order_by("id"):limit(50):all()
    return context:json_array(records)
end

function controller.route()
    local routes = router.new()
    routes:get("/", controller.index)
    return routes
end

return controller
]]

local test = [[local Test = require("engine.testing.test")
local client = Test.client()

local response = client:get("/FEATURE")
assert(response.status == 200, "GET /FEATURE: expected 200, got " .. tostring(response.status))
assert(response.is_array and type(response.body) == "table" and next(response.body) == nil,
    "GET /FEATURE: expected an empty array")
]]

local migration = [[local migration = {}

---@param schema Luxid.Schema
function migration.up(schema)
    schema:create_table("FEATURE", function(columns)
        columns:id()
    end)
end

---@param schema Luxid.Schema
function migration.down(schema)
    schema:drop_table("FEATURE")
end

return migration
]]

function Files.paths(name)
    if require("engine.core.project").application_path() == "src/application.lua" then
        return {
            model = "src/models/" .. name .. ".lua",
            controller = "src/controllers/" .. name .. ".lua",
            test = "src/tests/" .. name .. ".lua",
        }
    end
    local directory = "features/" .. name .. "/"
    return { model = directory .. "model.lua", controller = directory .. "controller.lua", test = directory .. "test.lua" }
end

function Files.module(path)
    return (path:gsub("%.lua$", ""):gsub("/", "."))
end

local function read_file(path)
    local file = assert(io.open(path, "rb"))
    local source = assert(file:read("*a"))
    assert(file:close())
    return source
end

local function publish(paths, migrations_dir, files, migration_name, contents, prefix)
    local ffi = require("ffi")
    ffi.cdef[[int open(const char *, int, ...); int flock(int, int); int close(int); int mkstemp(char *);]]
    local lock = ffi.C.open(".", 0)
    assert(lock >= 0, "cannot open the application directory")
    local created = {}
    local temporary, migration
    local ok, result = pcall(function()
        assert(ffi.C.flock(lock, 2) == 0, "cannot lock the application directory")
        for _, target in pairs(paths) do
            assert(os.execute("test ! -e " .. target .. " && test ! -L " .. target) == 0,
                "file already exists: " .. target)
        end
        local project = require("engine.core.project")
        local application = project.application_path()
        assert(os.execute("test ! -L " .. application) == 0, "expected a regular file at " .. application)
        local original = read_file(application)
        local padded = "\n" .. original
        local spot = padded:match("\n()[ \t]*return[ \t]+app[ \t]*;?%s*$")
            or padded:match("\n()[ \t]*return[ \t]+app[ \t]*;?[ \t]*%-%-[^\n]*%s*$")
        assert(spot, "expected " .. application .. " to end with return app so Luxid can add the controller mount")
        local newline = original:find("\r\n", 1, true) and "\r\n" or "\n"
        local module = Files.module(paths.controller)
        local line = string.format("app:mount(%q, require(%q).route())", prefix, module)
        local updated = original:sub(1, spot - 2) .. line .. newline .. original:sub(spot - 1)
        assert(loadstring(updated, "@" .. application))

        for kind, source in pairs(files) do
            local target = paths[kind]
            assert(os.execute("mkdir -p " .. target:match("^(.+)/")) == 0, "cannot create directory for " .. target)
            local file = assert(io.open(target, "w"))
            created[#created + 1] = target
            local written, err = file:write(source)
            local closed, close_err = file:close()
            assert(written and closed, err or close_err)
        end
        project.load():mount(prefix, require(module).route())

        local pattern = application .. ".gen-XXXXXX"
        local buffer = ffi.new("char[?]", #pattern + 1, pattern)
        local descriptor = ffi.C.mkstemp(buffer)
        assert(descriptor >= 0, "cannot stage " .. application)
        temporary = ffi.string(buffer)
        assert(ffi.C.close(descriptor) == 0, "cannot close " .. temporary)
        assert(os.execute("cp -p " .. application .. " " .. temporary) == 0, "cannot preserve " .. application)
        local file = assert(io.open(temporary, "wb"))
        local written, err = file:write(updated)
        local closed, close_err = file:close()
        assert(written and closed, err or close_err)
        migration = Migrations.generate(migrations_dir, migration_name, contents)
        assert(read_file(application) == original, application .. " changed during generation; run the command again")
        assert(os.rename(temporary, application))
        return migration
    end)
    if temporary then os.remove(temporary) end
    if not ok then
        if migration then os.remove(migration) end
        for _, target in ipairs(created) do os.remove(target) end
    end
    ffi.C.close(lock)
    if not ok then error(result, 0) end
    return result
end

function Files.generate(migrations_dir, name)
    assert(type(name) == "string" and #name <= 63 and name:match("^[a-z][a-z_]*s$")
        and not name:find("__", 1, true), "expected a plural controller name such as projects or project_tasks")
    local singular = name:sub(1, -2)
    local class = singular:gsub("^%l", string.upper):gsub("_(%l)", string.upper)
    local inferred = class:gsub("(%l)(%u)", "%1_%2"):lower() .. "s"
    assert(class:match("^[A-Z][A-Za-z]*$") and inferred == name, "expected a controller name matching the model table convention")

    local paths = Files.paths(name)
    local function render(template)
        return (template:gsub("MODEL_MODULE", Files.module(paths.model)):gsub("MODEL", class):gsub("FEATURE", name))
    end
    return publish(paths, migrations_dir, {
        model = render(model),
        controller = render(controller),
        test = render(test),
    }, "create_" .. name, render(migration), "/" .. name)
end

function Files.auth(migrations_dir)
    local templates = require("engine.core.project").framework_root() .. "/resources/templates/auth/"
    local function read(name)
        local file = assert(io.open(templates .. name .. ".lua"))
        local source = assert(file:read("*a"))
        file:close()
        return source
    end
    local paths = Files.paths("auth")
    return publish(paths, migrations_dir, {
        model = read("model"),
        controller = (read("controller"):gsub("AUTH_MODEL_MODULE", Files.module(paths.model))),
        test = read("test"),
    }, "create_auth", read("migration"), "/")
end

return Files
