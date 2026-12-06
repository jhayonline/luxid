local Update = {}

local function version(value)
    local major, minor, patch, suffix = value:match("^(%d+)%.(%d+)%.(%d+)(.*)$")
    if not major or (suffix ~= "" and not suffix:match("^%-[%w][%w.%-]*$")) then return end
    local result = { tonumber(major), tonumber(minor), tonumber(patch), identifiers = {} }
    if suffix:find("..", 1, true) or suffix:sub(-1) == "." then return end
    for part in suffix:sub(2):gmatch("[^.]+") do
        local number = part:match("^%d+$") and tonumber(part)
        result.identifiers[#result.identifiers + 1] = number or part
    end
    return result
end

local function newer(left, right)
    for index = 1, 3 do
        if left[index] ~= right[index] then return left[index] > right[index] end
    end
    local a, b = left.identifiers, right.identifiers
    if #a == 0 or #b == 0 then return #a == 0 and #b ~= 0 end
    for index = 1, math.min(#a, #b) do
        if a[index] ~= b[index] then
            if type(a[index]) ~= type(b[index]) then return type(a[index]) == "string" end
            return a[index] > b[index]
        end
    end
    return #a > #b
end

local function releases(page)
    local url = "https://api.github.com/repos/jhayonline/luxid/releases?per_page=100&page=" .. page
    local pipe = assert(io.popen("curl -fsS --max-time 30 '" .. url .. "'", "r"))
    local body = pipe:read("*a")
    pipe:close()
    local ok, list = pcall(require("cjson").decode, body)
    assert(ok and type(list) == "table" and body:match("^%s*%["), "Could not read GitHub releases. Check your connection and try again.")
    return list
end

local function complete(release)
    local archive = "luxid-" .. release.tag_name .. ".tar.gz"
    local assets = {}
    for _, asset in ipairs(release.assets or {}) do assets[asset.name] = true end
    return assets["install.sh"] and assets[archive] and assets[archive .. ".sha256"]
end

function Update.latest(current)
    local best = assert(version(current), "Invalid installed Luxid version")
    local selected, page = nil, 1
    repeat
        local list = releases(page)
        for _, release in ipairs(list) do
            if release.prerelease == true and release.draft == false and type(release.tag_name) == "string" then
                local name = release.tag_name:match("^v(.+)$")
                local candidate = name and version(name)
                if candidate and #candidate.identifiers > 0 and newer(candidate, best) and complete(release) then
                    selected, best = name, candidate
                end
            end
        end
        if #list < 100 then return selected end
        page = page + 1
    until false
end

return Update
