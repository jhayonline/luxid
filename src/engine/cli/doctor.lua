local Doctor = {}

local failed = false

local function report(status, name, detail)
    io.write(string.format("%-5s %s: %s\n", status, name, detail))
    if status == "FAIL" then failed = true end
end
