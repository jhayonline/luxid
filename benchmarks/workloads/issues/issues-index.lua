local Database = require("engine.database.database")
local Schema = require("engine.database.schema")
local issues = require("examples.issues.migrations.20261205_001_create_issues")
local authors = require("examples.issues.migrations.20261205_002_add_issue_authors")
local index = require("examples.issues.migrations.20261205_004_index_issue_status_id")

local select_page = 'SELECT "author_id", "description", "id", "status", "title" FROM "issues" WHERE "status" = $1'
local pages = {
    { name = "first page", sql = select_page .. ' ORDER BY "id" DESC LIMIT $2', args = { "open", 21 } },
    { name = "later page", sql = select_page .. ' AND "id" < $2 ORDER BY "id" DESC LIMIT $3', args = { "open", 50000, 21 } },
}

local function measure(execute, stage)
    for _, page in ipairs(pages) do
        execute(page.sql, unpack(page.args))
        local samples = {}
        for sample = 1, 5 do
            local plan = execute("EXPLAIN (ANALYZE, BUFFERS) " .. page.sql, unpack(page.args))
            local lines = {}
            for i, row in ipairs(plan) do lines[i] = row["QUERY PLAN"] end
            local text = table.concat(lines, "\n")
            samples[sample] = { text = text, ms = assert(tonumber(text:match("Execution Time: ([%d.]+) ms"))) }
        end
        table.sort(samples, function(a, b) return a.ms < b.ms end)
        print(stage .. " / " .. page.name .. " (median of 5)")
        print(samples[3].text)
    end
end

Database.transaction(function(execute)
    execute("CREATE TEMP TABLE luxid_index_session (id integer) ON COMMIT DROP")
    execute("SET LOCAL search_path TO pg_temp")
    local schema = Schema.new(execute)
    issues.up(schema)
    authors.up(schema)
    execute([[
        INSERT INTO issues (title, status)
        SELECT 'Issue ' || n, CASE WHEN n % 100 = 0 THEN 'open' ELSE 'closed' END
        FROM generate_series(1, 100000) AS n
    ]])
    execute("ANALYZE issues")
    print(execute("SELECT version() AS version")[1].version)
    measure(execute, "Before index")
    index.up(schema)
    measure(execute, "After index")
    index.down(schema)
    assert(execute("SELECT to_regclass('pg_temp.issues_status_id_idx') IS NULL AS removed")[1].removed)
end)
