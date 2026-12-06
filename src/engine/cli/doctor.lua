local Doctor = {}

local failed = false

local function report(status, name, detail)
    io.write(string.format("%-5s %s: %s\n", status, name, detail))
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
end
