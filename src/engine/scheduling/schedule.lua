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
