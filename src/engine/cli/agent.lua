local Project = require("engine.core.project")
local Agent = {}
local root = Project.framework_root()
local directory = root .. "/resources/agent/"

local topics = {
    { topic = "routing", title = "Routing and middleware" },
    { topic = "models", title = "Models, migrations, and seed data" },
    { topic = "testing", title = "Request tests and local verification" },
    { topic = "auth", title = "Auth, policies, and validation" },
    { topic = "jobs", title = "Jobs, workers, mail, and scheduling" },
}

local function read(path)
    local file = assert(io.open(path, "rb"))
    local contents, err = file:read("*a")
    file:close()
    return assert(contents, err)
end

function Agent.version()
    return (read(root .. "/src/engine/VERSION"):gsub("%s+$", ""))
end

function Agent.topics()
    return topics
end

function Agent.doc(topic)
    for _, entry in ipairs(topics) do
        if entry.topic == topic then return read(directory .. topic .. ".md") end
    end
    return nil, "Unknown topic. Run luxid agent docs to see the available guides."
end

function Agent.search(query)
    local words = {}
    for word in query:lower():gmatch("[%w_]+") do words[word] = true end
    local matches = {}
    for _, entry in ipairs(topics) do
        local title = (entry.topic .. " " .. entry.title):lower()
        local body = read(directory .. entry.topic .. ".md"):lower()
        local score = 0
        for word in pairs(words) do
            if title:find(word, 1, true) then
                score = score + 3
            elseif body:find(word, 1, true) then
                score = score + 1
            end
        end
        if score > 0 then
            matches[#matches + 1] = { topic = entry.topic, title = entry.title, score = score }
        end
    end
    table.sort(matches, function(a, b)
        if a.score == b.score then return a.topic < b.topic end
        return a.score > b.score
    end)
    local found = {}
    for index = 1, math.min(#matches, 3) do
        local entry = matches[index]
        found[index] = { topic = entry.topic, title = entry.title }
    end
    return found
end

function Agent.require_project()
    local file = assert(io.open(Project.application_path(), "rb"), "Run this command from the Luxid app root.")
    file:close()
end

function Agent.install()
    Agent.require_project()
    local function exists()
        return os.execute("test -e AGENTS.md || test -L AGENTS.md") == 0
    end
    if exists() then return false end
    local content = read(directory .. "AGENTS.md")
    local ffi = require("ffi")
    ffi.cdef[[
        int mkstemp(char *);
        long write(int, const void *, unsigned long);
        int close(int);
        int link(const char *, const char *);
    ]]
    local scratch = ffi.new("char[?]", 32, ".luxid-agents-XXXXXX")
    local fd = ffi.C.mkstemp(scratch)
    assert(fd >= 0, "Could not stage AGENTS.md in the app directory.")
    local written = ffi.C.write(fd, content, #content)
    local closed = ffi.C.close(fd)
    local published = written == #content and closed == 0 and ffi.C.link(scratch, "AGENTS.md") == 0
    os.remove(ffi.string(scratch))
    if published then return true end
    if exists() then return false end
    error("Could not create AGENTS.md. Check permissions on the app directory.", 0)
end

function Agent.project_info()
    local app = Project.load()
    return {
        version = Agent.version(),
        application = Project.application_path(),
        database = require("engine.database.database").driver,
        environment = app.environment,
        migrations_directory = app.migrations_dir,
    }
end

function Agent.routes()
    return Project.load():routes()
end

function Agent.migrations()
    local app = Project.load()
    if app.migrations and #app.migrations > 0 then return app.migrations end
    return require("engine.database.migrations.migration_files").discover(app.migrations_dir)
end

function Agent.schema(table_name)
    local app = Project.load()
    local db = require("engine.database.database")
    if app.environment ~= "development" or not db.sqlite then
        return nil, "Schema inspection is available for development SQLite apps."
    end
    local file = db.sqlite_path ~= ":memory:" and io.open(db.sqlite_path, "rb")
    if not file then
        return nil, "No local SQLite database exists yet. Check the migration files for the intended schema."
    end
    file:close()

    return require("engine.database.drivers.sqlite").read_only(db.sqlite_path, function(connection)
        local sql = "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT GLOB 'sqlite_*'"
        local rows
        if table_name then
            rows = db.query_connection(connection, sql .. " AND name = $1 ORDER BY name", table_name)
        else
            rows = db.query_connection(connection, sql .. " ORDER BY name")
        end
        local tables = {}
        for index, row in ipairs(rows) do
            local columns = db.query_connection(connection,
                'SELECT name, type, "notnull" AS required, pk AS primary_key FROM pragma_table_info($1) ORDER BY cid', row.name)
            tables[index] = { name = row.name, columns = columns }
        end
        return tables
    end)
end

return Agent
