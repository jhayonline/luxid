local Path = {}

function Path.compile(path)
    local segments, names, seen = {}, {}, {}
    for segment in path:gmatch("/([^/]*)") do
        if segment:sub(1, 1) == ":" then
            local name = segment:match("^:([A-Za-z_][A-Za-z0-9_]*)$")
            assert(name, "invalid parameter in route: " .. path)
            assert(not seen[name], "repeated parameter in route: " .. path)
            seen[name] = true
            names[#segments + 1] = name
            segment = ":"
        end
        segments[#segments + 1] = segment
    end
    return segments, names
end

function Path.insert(root, route)
    local node = root
    for depth, segment in ipairs(route.segments) do
        if route.names[depth] then
            node.parameter = node.parameter or { children = {} }
            node = node.parameter
        else
            node.children[segment] = node.children[segment] or { children = {} }
            node = node.children[segment]
        end
    end
    node.route = route
end

local function match(node, path, start, depth)
    if start == nil then
        if node.route then
            return node.route, {}
        end
        return
    end

    local slash = path:find("/", start, true)
    local segment = path:sub(start, slash and slash - 1)
    local following = slash and slash + 1
    local literal = node.children[segment]
    if literal then
        local route, params = match(literal, path, following, depth + 1)
        if route then
            return route, params
        end
    end

    local parameter = node.parameter
    if parameter and segment ~= "" then
        local route, params = match(parameter, path, following, depth + 1)
        if route then
            params[route.names[depth]] = segment
            return route, params
        end
    end
end

function Path.lookup(root, path)
    if path:sub(1, 1) == "/" then
        return match(root, path, 2, 1)
    end
end

return Path
