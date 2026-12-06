local Database = require("engine.database.database")
local Schema = require("engine.database.schema")
local Issue = require("examples.issues.model")
local app = require("examples.issues.application")
local migration = require("examples.issues.migrations.20261205_001_create_issues")

local authors = require("examples.issues.migrations.20261205_002_add_issue_authors")
local User = require("examples.users.model")

Database.transaction(function(execute)
    execute("CREATE TEMP TABLE luxid_test_session (id integer) ON COMMIT DROP")
    execute("SET LOCAL search_path TO pg_temp")
    local schema = Schema.new(execute)
    migration.up(schema)

    authors.up(schema)
    local user = User:create({ name = "Sam" })
    local issue = Issue:create({ title = "Sam's issue" })
    assert(issue.status == "open" and issue.description == nil)
    assert(Issue:find(issue.id).title == issue.title)
    issue:update({ description = "Working on this" })
    issue:update({ description = Database.NULL })
    assert(Issue:find(issue.id).description == nil)
    issue:close()
    local response = app:dispatch("GET", "/issues/" .. issue.id)
    assert(response.status == 200 and response.body.status == "closed")
    assert(app:dispatch("GET", "/issues/0").status == 404)

    assert(Issue:find(issue.id).status == "closed")
    assert(#app:dispatch("GET", "/issues").body.data == 0)
    for index = 1, 21 do
        Issue:create({ title = "Open " .. index, author_id = user.id })
    end
    local first = app:dispatch("GET", "/issues").body
    local items = first.data
    assert(#items == 20 and items[1].title == "Open 21" and items[20].title == "Open 2")

    local open = user:issues():where("status", "open")
    assert(items[1].author.name == "Sam" and open:count() == 21)
    assert(open:order_by("id", "desc"):first().title == "Open 21")
    assert(open:exists() and open:limit(2):count() == 2)
    local empty = open:where("id", "<", 0)
    assert(empty:first() == nil and empty:exists() == false and empty:count() == 0)
    Issue:create({ title = "New between pages", author_id = user.id })
    local following = app:dispatch("GET", "/issues", { query = { after = first.next_cursor } }).body
    assert(#following.data == 1 and following.data[1].title == "Open 1" and following.next_cursor == nil)
    authors.down(schema)
    migration.down(schema)
end)
print("PostgreSQL migration, persistence and controller checks passed")
