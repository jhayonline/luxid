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
