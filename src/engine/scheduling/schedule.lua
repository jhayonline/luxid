local Database = require("engine.database.database")
local Jobs = require("engine.queue.jobs")
local Schedule = {}

local migration = [[local migration = {}

---@param schema Luxid.Schema
function migration.up(schema)
    schema:create_table("luxid_schedule_runs", function(columns)
        columns:string("name", 100):primary_key()
        columns:bigint("slot")
    end)
end

---@param schema Luxid.Schema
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
        assert(hour and hour < 24 and minute < 60, "daily_at must be a UTC time in HH:MM for " .. task.name)
        local seconds = hour * 3600 + minute * 60
        local today = now - now % 86400
        if now >= today + seconds then return today + seconds end
        return nil
    end
    local every = task.every
    assert(type(every) == "number" and every >= 1 and every <= 31536000 and every == math.floor(every),
        "every must be a whole number of seconds from 1 to 31536000 for " .. task.name)
    return now - now % every
end

local function enqueue(task, slot)
    return Database.transaction(function(execute)
        local insert = "INSERT INTO luxid_schedule_runs (name, slot) VALUES ($1, -1)"
        if Database.mysql then
            insert = insert .. " ON DUPLICATE KEY UPDATE name = name"
        else
            insert = insert .. " ON CONFLICT (name) DO NOTHING"
        end
        execute(insert, task.name)
        local lock = Database.sqlite and "" or " FOR UPDATE"
        local row = execute("SELECT slot FROM luxid_schedule_runs WHERE name = $1" .. lock, task.name)[1]
        if tonumber(row.slot) >= slot then return false end
        Jobs.push(task.job, task.payload, { queue = task.queue, attempts = task.attempts })
        execute("UPDATE luxid_schedule_runs SET slot = $1 WHERE name = $2", slot, task.name)
        return true
    end)
end

---@param tasks? Luxid.ScheduledJob[]
---@param now? integer
---@return integer
function Schedule.run(tasks, now)
    if tasks == nil then
        local load, err = loadfile("src/schedule.lua")
        assert(load, "cannot load src/schedule.lua; run luxid gen schedule: " .. tostring(err))
        tasks = load()
    end
    assert(type(tasks) == "table", "src/schedule.lua must return a list of scheduled jobs")
    now = now or os.time()
    local names, due, size = {}, {}, 0
    for key in pairs(tasks) do
        assert(type(key) == "number" and key >= 1 and key <= #tasks and key == math.floor(key),
            "src/schedule.lua must return a list of scheduled jobs")
        size = size + 1
    end
    assert(size == #tasks, "src/schedule.lua must return a list without gaps")
    for _, task in ipairs(tasks) do
        assert(type(task) == "table" and schedule_name(task.name), "expected a lowercase schedule name")
        assert(not names[task.name], "schedule name already used: " .. task.name)
        names[task.name] = true
        assert(schedule_name(task.job), "expected a job name for schedule " .. task.name)
        local slot = slot_for(task, now)
        if slot then due[#due + 1] = { task = task, slot = slot } end
    end
    local count = 0
    for _, item in ipairs(due) do
        if enqueue(item.task, item.slot) then count = count + 1 end
    end
    return count
end

return Schedule
