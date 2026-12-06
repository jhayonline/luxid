local Project = {}
local application_path
local application
local framework_root = debug.getinfo(1, "S").source:match("^@(.*)/src/luxid/core/project%.lua$") or "."

function Project.framework_root()
    return framework_root
end

local legacy_modules = {
    ["engine.account"] = "luxid.auth.account",
    ["engine.auth"] = "luxid.auth.auth",
    ["engine.password"] = "luxid.auth.password",
    ["engine.sign_in_limit"] = "luxid.auth.sign_in_limit",
    ["engine.cache"] = "luxid.cache.cache",
    ["engine.doctor"] = "luxid.cli.doctor",
    ["engine.feature_files"] = "luxid.cli.generators.feature_files",
    ["engine.repl"] = "luxid.cli.repl",
    ["engine.upgrade"] = "luxid.cli.upgrade",
    ["engine.app"] = "luxid.core.app",
    ["engine.env"] = "luxid.core.env",
    ["engine.errors"] = "luxid.core.errors",
    ["engine.path"] = "luxid.core.path",
    ["engine.project"] = "luxid.core.project",
    ["engine.database"] = "luxid.database.database",
    ["engine.mysql"] = "luxid.database.drivers.mysql",
    ["engine.sqlite"] = "luxid.database.drivers.sqlite",
    ["engine.sqlite_token"] = "luxid.database.drivers.sqlite_token",
    ["engine.migration_files"] = "luxid.database.migrations.migration_files",
    ["engine.migrations"] = "luxid.database.migrations.migrations",
    ["engine.model"] = "luxid.database.orm.model",
    ["engine.relations"] = "luxid.database.orm.relations",
    ["engine.query"] = "luxid.database.query",
    ["engine.schema"] = "luxid.database.schema",
    ["engine.factory"] = "luxid.database.seeding.factory",
    ["engine.seeder"] = "luxid.database.seeding.seeder",
    ["engine.cors"] = "luxid.http.middleware.cors",
    ["engine.rate_limit"] = "luxid.http.middleware.rate_limit",
    ["engine.rejection"] = "luxid.http.rejection",
    ["engine.router"] = "luxid.http.router",
    ["engine.mail"] = "luxid.mail.mail",
    ["engine.mail_worker"] = "luxid.mail.mail_worker",
    ["engine.jobs"] = "luxid.queue.jobs",
    ["engine.worker"] = "luxid.queue.worker",
    ["engine.openresty"] = "luxid.runtime.openresty",
    ["engine.schedule"] = "luxid.scheduling.schedule",
    ["engine.data_files"] = "luxid.storage.data_files",
    ["engine.storage"] = "luxid.storage.storage",
    ["engine.upload"] = "luxid.storage.upload",
    ["engine.test"] = "luxid.testing.test",
    ["engine.test_fakes"] = "luxid.testing.test_fakes",
    ["engine.test_scope"] = "luxid.testing.test_scope",
    ["engine.validation"] = "luxid.validation.validation",
}
local function alias_module(old, current)
    if package.preload[old] == nil then
        package.preload[old] = function() return require(current) end
    end
end

for old, current in pairs(legacy_modules) do
    alias_module(old, current)
    alias_module(current:gsub("^luxid%.", "engine."), current)
end
for _, name in ipairs({ "cli.agent", "cli.agent_mcp", "cli.output" }) do
    alias_module("engine." .. name, "luxid." .. name)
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
