local Output = require("engine.cli.output")
local Doctor = {}

local failed = false
local tones = { PASS = "success", FAIL = "error", INFO = "command" }

local function report(status, name, detail)
    Output.status(status, name .. ": " .. detail, tones[status], 5)
    if status == "FAIL" then failed = true end
end

local function check_module(name)
    local ok, result = pcall(require, name)
    if ok then
        report("PASS", name, "available")
        return true
    end
    report("FAIL", name, tostring(result):match("^[^\n]+"))
    return false
end

local function command_version(command, args)
    local pipe = io.popen(command .. " " .. args .. " 2>&1")
    if not pipe then return nil end
    local output = pipe:read("*a")
    local ok = pipe:close()
    if ok == true or ok == 0 then return output:gsub("%s+$", "") end
end

local function check_database(Database)
    if Database.sqlite then
        local path = Database.sqlite_path
        if path ~= ":memory:" then
            local file = io.open(path, "rb")
            if not file then
                report("INFO", "SQLite database", path .. " does not exist yet; Luxid will create it on first database use")
                return
            end
            file:close()
        end
    end
    local ok, rows = pcall(Database.query, "SELECT 1 AS luxid_doctor")
    if ok and rows[1] and tonumber(rows[1].luxid_doctor) == 1 then
        report("PASS", "database connection", Database.driver .. " query succeeded")
    else
        local detail = ok and "connection returned an unexpected result" or tostring(rows):match("^[^\n]+")
        report("FAIL", "database connection", detail .. "; check the database settings and server")
    end
end

function Doctor.run()
    failed = false
    if Output.interactive() then Output.line("Environment checks", "heading") end
    local openresty_lua = ";/opt/homebrew/opt/openresty/lualib/?.lua;/usr/local/opt/openresty/lualib/?.lua;/usr/local/openresty/lualib/?.lua"
    local openresty_c = ";/opt/homebrew/opt/openresty/lualib/?.so;/usr/local/opt/openresty/lualib/?.so;/usr/local/openresty/lualib/?.so"
    package.path = package.path .. openresty_lua
    package.cpath = package.cpath .. openresty_c

    local project = require("engine.core.project")
    local path = project.application_path()
    local app_file = io.open(path, "r")
    if not app_file then
        report("FAIL", "application configuration", "run this command from the app root containing src/application.lua")
        return 1
    end
    app_file:close()

    local ok, app = pcall(project.load)
    if not ok then
        report("FAIL", "application configuration", tostring(app):match("^[^\n]+"))
        return 1
    end
    if type(app) ~= "table" then
        report("FAIL", "application configuration", path .. " must return an app")
        return 1
    end
    report("PASS", "application configuration", "loaded")

    if jit and jit.version then
        report("PASS", "LuaJIT", jit.version)
    else
        report("FAIL", "LuaJIT", "Luxid requires LuaJIT")
    end

    local openresty = command_version("openresty", "-v")
    if openresty then
        report("PASS", "OpenResty", openresty)
    else
        report("FAIL", "OpenResty", "not found on PATH; install OpenResty and add its bin directory to PATH")
    end

    check_module("cjson")
    if check_module("engine.auth.password") then
        report("PASS", "password hashing", "libsodium is available")
    end

    local Database = require("engine.database.database")
    report("PASS", "database driver", Database.driver)
    if Database.driver == "postgres" then
        check_module("pgmoon")
        check_database(Database)
    elseif Database.driver == "mysql" then
        check_module("luasql.mysql")
        if check_module("resty.mysql") then
            report("PASS", "MySQL request driver", "resty.mysql is available")
        else
            report("FAIL", "MySQL request driver", "install or configure lua-resty-mysql for OpenResty")
        end
        check_database(Database)
    else
        if check_module("engine.database.drivers.sqlite") then
            check_module("engine.database.drivers.sqlite_token")
        end
        check_database(Database)
    end

    return failed and 1 or 0
end

return Doctor
