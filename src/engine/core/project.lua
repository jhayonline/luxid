local Project = {}
local application_path
local application
local framework_root = debug.getinfo(1, "S").source:match("^@(.*)/src/engine/core/project%.lua$") or "."

function Project.framework_root()
    return framework_root
end

local legacy_modules = {
    ["engine.account"] = "engine.auth.account",
    ["engine.auth"] = "engine.auth.auth",
    ["engine.password"] = "engine.auth.password",
    ["engine.sign_in_limit"] = "engine.auth.sign_in_limit",
    ["engine.cache"] = "engine.cache.cache",
    ["engine.doctor"] = "engine.cli.doctor",
    ["engine.feature_files"] = "engine.cli.generators.feature_files",
    ["engine.repl"] = "engine.cli.repl",
    ["engine.upgrade"] = "engine.cli.upgrade",
    ["engine.app"] = "engine.core.app",
    ["engine.env"] = "engine.core.env",
    ["engine.errors"] = "engine.core.errors",
    ["engine.path"] = "engine.core.path",
    ["engine.project"] = "engine.core.project",
    ["engine.database"] = "engine.database.database",
    ["engine.mysql"] = "engine.database.drivers.mysql",
    ["engine.sqlite"] = "engine.database.drivers.sqlite",
    ["engine.sqlite_token"] = "engine.database.drivers.sqlite_token",
    ["engine.migration_files"] = "engine.database.migrations.migration_files",
    ["engine.migrations"] = "engine.database.migrations.migrations",
    ["engine.model"] = "engine.database.orm.model",
    ["engine.relations"] = "engine.database.orm.relations",
    ["engine.query"] = "engine.database.query",
    ["engine.schema"] = "engine.database.schema",
    ["engine.factory"] = "engine.database.seeding.factory",
    ["engine.seeder"] = "engine.database.seeding.seeder",
    ["engine.cors"] = "engine.http.middleware.cors",
    ["engine.rate_limit"] = "engine.http.middleware.rate_limit",
    ["engine.rejection"] = "engine.http.rejection",
    ["engine.router"] = "engine.http.router",
    ["engine.mail"] = "engine.mail.mail",
    ["engine.mail_worker"] = "engine.mail.mail_worker",
    ["engine.jobs"] = "engine.queue.jobs",
    ["engine.worker"] = "engine.queue.worker",
    ["engine.openresty"] = "engine.runtime.openresty",
    ["engine.schedule"] = "engine.scheduling.schedule",
    ["engine.data_files"] = "engine.storage.data_files",
    ["engine.storage"] = "engine.storage.storage",
    ["engine.upload"] = "engine.storage.upload",
    ["engine.test"] = "engine.testing.test",
    ["engine.test_fakes"] = "engine.testing.test_fakes",
    ["engine.test_scope"] = "engine.testing.test_scope",
    ["engine.validation"] = "engine.validation.validation",
}
for alias, target in pairs(legacy_modules) do
    if package.preload[alias] == nil then
        local module = target
        package.preload[alias] = function() return require(module) end
    end
end

function Project.application_path()
    if application_path then return application_path end
    local file = io.open("src/application.lua", "r")
    application_path = file and "src/application.lua" or "application.lua"
    if file then file:close() end
    return application_path
end

local function register_policies(app)
    local files = assert(io.popen([[for path in src/policies/*.lua; do
        if [ -f "$path" ]; then printf '%s\0' "$path"; fi
    done
    printf done]], "r"), "cannot scan src/policies")
    local output = assert(files:read("*a"))
    files:close()
    assert(output:sub(-4) == "done", "cannot scan src/policies")

    for path in output:gmatch("([^%z]+)%z") do
        local name = path:match("^src/policies/([a-z][a-z0-9_]*)%.lua$")
        assert(name, "expected a lowercase policy filename such as src/policies/todos.lua: " .. path)
        local model_path = "src/models/" .. name .. ".lua"
        local file = assert(io.open(model_path, "r"), path .. " needs a matching model at " .. model_path)
        file:close()
        local model = require("src.models." .. name)
        assert(type(model) == "table", model_path .. " must return a model")
        if not app.policies[model] then
            local rules = require("src.policies." .. name)
            assert(type(rules) == "table", path .. " must return a table of policy rules")
            app:policy(model, rules)
        end
    end
end

function Project.load()
    if application == nil then
        local path = Project.application_path()
        local module = path:gsub("%.lua$", ""):gsub("/", ".")
        local app = require(module)
        if path == "src/application.lua" and type(app) == "table" and type(app.policy) == "function" then
            register_policies(app)
        end
        application = app
    end
    return application
end

return Project
