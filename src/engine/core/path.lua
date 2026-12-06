local Path = {}

function Path.compile(path)
    local segments, names, seen = {}, {}, {}
    for segment in path:gmatch("/([^/]*)") do
        if segment:sub(1, 1) == ":" then
            local name = segment:match("^:([A-Za-z_][A-Za-z0-9_]*)$")
            assert(name, "invalid parameter in route: " .. path)
            assert(not seen[name], "repeated parameter in route: " .. path)
end
end
end
