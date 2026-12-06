local Files = {}

local function path_for(directory, name)
    assert(directory == "src" or directory:match("^src/[a-z_]+$"), "expected a directory under src/")
    assert(type(name) == "string" and #name <= 63 and name:match("^[a-z][a-z0-9_]*$"),
        "expected a lowercase name using letters, digits, and underscores")
    return directory .. "/" .. name .. ".lua"
end
