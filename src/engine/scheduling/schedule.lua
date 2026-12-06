local Database = require("engine.database.database")
local Jobs = require("engine.queue.jobs")
local Schedule = {}

local migration = [[local migration = {}

function migration.up(schema)
    schema:create_table("luxid_schedule_runs", function(columns)
        columns:string("name", 100):primary_key()
        columns:bigint("slot")
    end)
end

function migration.down(schema)
    schema:drop_table("luxid_schedule_runs")
end

return migration
]]

function Schedule.install(app)
    assert(not app.migrations or #app.migrations == 0, "configure app.migrations_dir to generate discoverable migrations")
    local files = {}
    local path, created = Jobs.install(app.migrations_dir)
    if created then files[#files + 1] = path end
    path, created = require("engine.database.migrations.migration_files").ensure(app.migrations_dir, "create_luxid_schedule_runs", migration)
    if created then files[#files + 1] = path end
    local file, err, code = io.open("src/schedule.lua", "r")
    if file then
        file:close()
    elseif code == 2 then
        files[#files + 1] = require("engine.storage.data_files").generate("src", "schedule", "return {}\n")
    else
        error(err, 0)
    end
    return files
end

local function schedule_name(value)
    return type(value) == "string" and #value <= 100 and value:match("^[a-z][a-z0-9_.-]*$")
end

local function slot_for(task, now)
    if task.daily_at ~= nil then
        assert(task.every == nil, "set either every or daily_at for " .. task.name)
        local hour, minute
        if type(task.daily_at) == "string" then hour, minute = task.daily_at:match("^(%d%d):(%d%d)$") end
        hour, minute = tonumber(hour), tonumber(minute)
end
end
