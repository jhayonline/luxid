local Database = require("engine.database.database")
local Issue = require("examples.issues.model")
local app = require("examples.issues.application")
local Migrations = require("engine.database.migrations.migrations")

local expected = {}
local connections, closed = 0, 0
local null = {}
local function expect(sql, args, result)
    expected[#expected + 1] = { sql = sql, args = args or {}, result = result }
end

package.loaded.pgmoon = {
    new = function(options)
        connections = connections + 1
        assert(options.pool_size == 10 and options.backlog == 20)
        return {
            NULL = null,
            connect = function() return true end,
            settimeout = function(_, timeout) assert(timeout == 5000) end,
            disconnect = function() closed = closed + 1 end,
            query = function(_, sql, ...)
                local entry = assert(table.remove(expected, 1), sql)
                if type(entry.sql) == "function" then
                    assert(entry.sql(sql), sql)
                else
                    assert(sql == entry.sql, sql)
                end
                assert(select("#", ...) == #entry.args, sql)
                for index, value in ipairs(entry.args) do assert(select(index, ...) == value, sql) end
                if entry.result == false then return nil, "query failed" end
                return entry.result or true
            end,
        }
    end,
}

local projection = '"author_id", "description", "id", "status", "title"'
local lookup = 'SELECT ' .. projection .. ' FROM "issues" WHERE "id" = $1'
local title = "Sam's issue"
expect("BEGIN")
expect('INSERT INTO "issues" ("title") VALUES ($1) RETURNING ' .. projection,
    { title }, { { id = 7, title = title, status = "open" } })
expect('UPDATE "issues" SET "status" = $1 WHERE "id" = $2 RETURNING ' .. projection,
    { "closed", 7 }, { { id = 7, title = title, status = "closed" } })
expect('UPDATE "issues" SET "description" = $1 WHERE "id" = $2 RETURNING ' .. projection,
    { null, 7 }, { { id = 7, title = title, status = "closed" } })
expect("COMMIT")
Database.transaction(function()
    local issue = Issue:create({ title = title })
    assert(issue.description == nil and issue.status == "open")
    assert(issue:close() == issue and issue.status == "closed")
    issue:update({ description = Database.NULL })
    assert(not pcall(issue.update, issue, { title = Database.NULL }))
    assert(not pcall(issue.update, issue, { status = 42 }))
end)
assert(connections == 1 and closed == 1)
expect(lookup, { 7 }, { { id = 7, title = title, status = "closed" } })
assert(app:dispatch("GET", "/issues/007").body.title == title)
expect(lookup, { 8 }, {})
assert(app:dispatch("GET", "/issues/8").status == 404)
assert(app:dispatch("GET", "/issues/invalid").status == 404)

local now = 1800000000
os.time = function() return now end
local token = string.rep("a", 64)
local auth = require("engine.auth.auth")
expect("DELETE FROM luxid_api_tokens WHERE expires_at <= $1", { now }, { affected_rows = 2 })
assert(auth.prune() == 2)
local function authenticates(sql)
    return sql:find("JOIN luxid_api_tokens", 1, true) and sql:find("sha256(convert_to($1", 1, true)
        and sql:find("t.expires_at > $2", 1, true)
end
local function authorize()
    expect(authenticates, { token, now }, { { id = 17, name = "Sam" } })
end
local function post(input, status, message)
    return app:dispatch("POST", "/issues", {
        authorization = "Bearer " .. token,
        read_json = function() return input, status, message end,
    })
end
expect(function(sql) return sql:find("INSERT INTO luxid_api_tokens", 1, true) end, { 17, now + 2592000 }, { { token = token } })
assert(auth.issue(17) == token)
local denied = app:dispatch("POST", "/issues", { read_json = function() error("unexpected body read") end })
assert(denied.status == 401 and denied.challenge == "Bearer")
expect(authenticates, { token, now }, {})
assert(post({ title = "ignored" }).status == 401)
for _, title_value in ipairs({ false, "", "  ", string.rep("é", 201), "a" .. string.char(0), string.char(255) }) do
    authorize()
    local invalid = post({ title = title_value })
    assert(invalid.status == 422 and invalid.body.errors.title)
end
authorize()
assert(post({}).body.errors.title == "Required")
for _, status in ipairs({ 400, 413, 415 }) do
    authorize()
    assert(post(nil, status, "Invalid body").status == status)
end
authorize()
local valid_title = string.rep("é", 200)
expect('INSERT INTO "issues" ("author_id", "title") VALUES ($1, $2) RETURNING ' .. projection,
    { 17, valid_title }, { { id = 12, title = valid_title, status = "open", author_id = 17 } })
local created = post({ title = valid_title, author_id = 99, status = "closed" })
assert(created.status == 201 and created.body.id == 12 and created.body.status == "open")
assert(app:dispatch("PATCH", "/issues").allow == "GET, POST")

local function close_issue()
    return app:dispatch("POST", "/issues/12/close", { authorization = "Bearer " .. token })
end

assert(app:dispatch("POST", "/issues/12/close").status == 401)
local function lock_issue(rows)
    authorize()
    expect("BEGIN")
    expect(lookup .. " FOR UPDATE", { 12 }, rows)
end
lock_issue({})
expect("COMMIT")
assert(close_issue().status == 404)
for _, owner in ipairs({ 19, Database.NULL }) do
    local row = { id = 12, title = title, status = "open" }
    if owner ~= Database.NULL then row.author_id = owner end
    lock_issue({ row })
    expect("ROLLBACK")
    assert(close_issue().status == 403)
end
local closed_issue = { id = 12, title = title, status = "closed", author_id = 17 }
lock_issue({ { id = 12, title = title, status = "open", author_id = 17 } })
expect('UPDATE "issues" SET "status" = $1 WHERE "id" = $2 RETURNING ' .. projection,
    { "closed", 12 }, { closed_issue })
expect("COMMIT")
local close_result = close_issue()
assert(close_result.status == 200 and close_result.body.status == "closed")
lock_issue({ closed_issue })
expect("COMMIT")
assert(close_issue().status == 200)

local function edit_issue(input)
    return app:dispatch("PATCH", "/issues/12", {
        authorization = "Bearer " .. token,
        read_json = function() return input end,
        json_null = null,
    })
end

assert(app:dispatch("PATCH", "/issues/12").status == 401)
assert(app:dispatch("PUT", "/issues/12").allow == "GET, PATCH")
lock_issue({})
expect("COMMIT")
assert(edit_issue({ title = title }).status == 404)
lock_issue({ { id = 12, author_id = 19 } })
expect("ROLLBACK")
assert(edit_issue({ title = title }).status == 403)

local function editable()
    lock_issue({ { id = 12, author_id = 17, title = title, description = "Keep", status = "open" } })
end
for _, invalid in ipairs({
    { title = null }, { title = "  " }, { title = string.rep("x", 201) }, { description = false },
    { author_id = 42, title = "Ignored" }, { status = "closed" }, { id = 9 },
}) do
    editable()
    expect("ROLLBACK")
    assert(edit_issue(invalid).status == 422)
end
editable()
expect("COMMIT")
assert(edit_issue({}).body.description == "Keep")
editable()
expect('UPDATE "issues" SET "title" = $1 WHERE "id" = $2 RETURNING ' .. projection,
    { "Edited", 12 }, { { id = 12, title = "Edited", description = "Keep", status = "open", author_id = 17 } })
expect("COMMIT")
local edited = edit_issue({ title = "Edited" })
assert(edited.status == 200 and edited.body.title == "Edited" and edited.body.description == "Keep")
editable()
expect('UPDATE "issues" SET "description" = $1 WHERE "id" = $2 RETURNING ' .. projection,
    { null, 12 }, { { id = 12, title = title, status = "open", author_id = 17 } })
expect("COMMIT")
local cleared = edit_issue({ description = null })
assert(cleared.status == 200 and cleared.body.title == title and cleared.body.description == nil)

local sibling = string.rep("b", 64)
assert(app:dispatch("GET", "/tokens/current").allow == "DELETE")
assert(app:dispatch("DELETE", "/tokens/current").status == 401)
authorize()
expect(function(sql)
    return sql:match("DELETE FROM luxid_api_tokens%s+WHERE digest = sha256%(convert_to%(%$1, 'UTF8'%)%) AND user_id = %$2")
end, { token, 17 }, { affected_rows = 1 })
local revoked = app:dispatch("DELETE", "/tokens/current", { authorization = "Bearer " .. token })
assert(revoked.status == 204 and revoked.body == nil)
expect(authenticates, { token, now }, {})
assert(post({ title = title }).status == 401)
expect(authenticates, { sibling, now }, { { id = 17, name = "Sam" } })
expect('INSERT INTO "issues" ("author_id", "title") VALUES ($1, $2) RETURNING ' .. projection,
    { 17, title }, { { id = 13, author_id = 17, title = title, status = "open" } })
local sibling_result = app:dispatch("POST", "/issues", {
    authorization = "Bearer " .. sibling,
    read_json = function() return { title = title } end,
})
assert(sibling_result.status == 201 and sibling_result.body.id == 13)

local selection = 'SELECT ' .. projection .. ' FROM "issues"'
local listing = selection .. ' WHERE "status" = $1 ORDER BY "id" DESC LIMIT $2'
local before = connections
local base = Issue:where("status", "open")
local filtered = base:where("id", ">=", 3):order_by("title"):order_by("id", "desc"):limit(5)
assert(not pcall(Issue.where, Issue, "missing", "x"))
assert(not pcall(Issue.where, Issue, "id", "invalid", 3))
assert(not pcall(Issue.order_by, Issue, "id", "sideways"))
assert(not pcall(Issue.limit, Issue, -1))
assert(connections == before)
expect(selection .. ' WHERE "status" = $1 AND "id" >= $2 ORDER BY "title" ASC, "id" DESC LIMIT $3',
    { "open", 3, 5 }, { { id = 7, title = title, status = "open" } })
local records = filtered:all()
assert(#records == 1 and records[1].close == Issue.close)
expect(selection .. ' WHERE "status" = $1', { "open" }, {})
assert(#base:all() == 0)
expect(selection .. ' WHERE "description" IS NULL AND "title" = $1 LIMIT $2', { title, 0 }, {})
assert(#Issue:where("description", Database.NULL):where("title", title):limit(0):all() == 0)
expect(listing, { "open", 21 }, { { id = 9, title = title, status = "open", description = "internal" } })
local list = app:dispatch("GET", "/issues")
assert(list.status == 200 and list.is_page and list.body.data[1].id == 9 and list.body.data[1].description == nil)
expect(listing, { "open", 21 }, {})
local empty = app:dispatch("GET", "/issues")
assert(empty.is_page and #empty.body.data == 0 and empty.body.next_cursor == nil)

local author_lookup = 'SELECT "id", "name" FROM "users" WHERE "id" = ANY($1::integer[])'
local open = Issue:where("status", "open")
local included = open:with("author"):with("author"):limit(20)
local issue_rows = {}
for id = 1, 20 do
    issue_rows[id] = { id = id, title = title, status = "open", author_id = id % 2 + 1 }
end
issue_rows[20].author_id = nil
local count_before = connections
expect(selection .. ' WHERE "status" = $1 LIMIT $2', { "open", 20 }, issue_rows)
expect(author_lookup, { "{2,1}" }, { { id = 1, name = "Sam" }, { id = 2, name = "Lee" } })
local with_authors = included:all()
assert(#with_authors == 20 and connections == count_before + 2)
for index, issue in ipairs(with_authors) do
    if index == 20 then
        assert(issue.author == nil)
    else
        assert(issue.author.id == issue.author_id)
    end
end
assert(with_authors[1].author == with_authors[3].author)
assert(connections == count_before + 2)
expect(selection .. ' WHERE "author_id" = $1 AND "status" = $2', { 2, "open" }, {})
assert(#with_authors[1].author:issues():where("status", "open"):all() == 0)

expect(selection .. ' WHERE "status" = $1', { "open" }, { { id = 1, author_id = 2 } })
local unloaded = open:all()[1]
local ok_read, read_error = pcall(function() return unloaded.author end)
assert(not ok_read and read_error:find(':with("author")', 1, true))
expect('UPDATE "issues" SET "author_id" = $1 WHERE "id" = $2 RETURNING ' .. projection,
    { 1, 1 }, { { id = 1, author_id = 1 } })
with_authors[1]:update({ author_id = 1 })
assert(not pcall(function() return with_authors[1].author end))
expect(listing, { "open", 21 }, { { id = 9, author_id = 1, status = "open", title = title } })
expect(author_lookup, { "{1}" }, { { id = 1, name = "Sam" } })
local serialized = app:dispatch("GET", "/issues")
assert(serialized.body.data[1].author.id == 1 and serialized.body.data[1].author.name == "Sam")
assert(not pcall(Issue.with, Issue, "missing"))

local page_rows = {}
for id = 21, 1, -1 do
    page_rows[#page_rows + 1] = { id = id, title = title, status = "open", author_id = id == 1 and 9 or 8 }
end
expect(listing, { "open", 21 }, page_rows)
expect(author_lookup, { "{8}" }, { { id = 8, name = "Sam" } })
local first_page = app:dispatch("GET", "/issues").body
assert(#first_page.data == 20 and first_page.data[20].id == 2 and type(first_page.next_cursor) == "string")
expect(selection .. ' WHERE "status" = $1 AND "id" < $2 ORDER BY "id" DESC LIMIT $3',
    { "open", 2, 21 }, { { id = 1, status = "open", title = title } })
local second_page = app:dispatch("GET", "/issues", { query = { after = first_page.next_cursor } }).body
assert(#second_page.data == 1 and second_page.data[1].id == 1 and second_page.next_cursor == nil)

for _, invalid in ipairs({ "", true, { "a", "b" }, "v2_80000002", "v1_8000000z", "v1_123" }) do
    assert(app:dispatch("GET", "/issues", { query = { after = invalid } }).status == 400)
end
assert(app:dispatch("GET", "/issues", { read_query = function() return {}, "truncated" end }).status == 400)

local scoped = with_authors[3].author:issues():where("status", "open"):order_by("id", "desc")
local where = ' FROM "issues" WHERE "author_id" = $1 AND "status" = $2'
local start = connections
expect("SELECT " .. projection .. where .. ' ORDER BY "id" DESC LIMIT $3', { 2, "open", 1 },
    { { id = 7, author_id = 2 } })
local newest = scoped:first()
assert(newest.id == 7 and newest.close == Issue.close)
expect("SELECT 1" .. where .. " LIMIT $3", { 2, "open", 1 }, { {} })
assert(scoped:with("author"):exists() == true)
expect("SELECT COUNT(*) AS total" .. where, { 2, "open" }, { { total = "25" } })
assert(scoped:with("author"):count() == 25)
assert(connections == start + 3)
expect("SELECT COUNT(*) AS total FROM (SELECT 1" .. where .. " LIMIT $3) AS matched",
    { 2, "open", 5 }, { { total = 5 } })
assert(scoped:limit(5):count() == 5)
expect(selection .. ' LIMIT $1', { 0 }, {})
assert(Issue:limit(0):first() == nil)
expect('SELECT 1 FROM "issues" LIMIT $1', { 0 }, {})
assert(Issue:limit(0):exists() == false)
expect('SELECT COUNT(*) AS total FROM "issues"', {}, { { total = 0 } })
assert(Issue:count() == 0)
expect(selection .. ' LIMIT $1', { 1 }, { { id = 7, author_id = 2 } })
expect(author_lookup, { "{2}" }, { { id = 2, name = "Lee" } })
assert(Issue:with("author"):first().author.name == "Lee")

local name = "examples.issues.migrations.20261205_001_create_issues"
local function history(rows)
    expect("BEGIN")
    expect("SELECT pg_advisory_xact_lock(1280661577, 1)")
    expect("CREATE TABLE IF NOT EXISTS luxid_migrations (name text PRIMARY KEY)")
    expect('SELECT name FROM luxid_migrations ORDER BY name COLLATE "C"', {}, rows)
end

history({})
expect([[CREATE TABLE "issues" ("id" integer GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY NOT NULL, "title" varchar(200) NOT NULL, "description" text, "status" varchar(20) NOT NULL DEFAULT E'open')]])
expect("INSERT INTO luxid_migrations (name) VALUES ($1)", { name })
expect("COMMIT")
assert(Migrations.run({ name }, "up") == 1)
history({ { name = name } })
expect("COMMIT")
assert(Migrations.run({ name }, "up") == 0)
history({ { name = name } })
expect('DROP TABLE "issues"')
expect("DELETE FROM luxid_migrations WHERE name = $1", { name })
expect("COMMIT")
assert(Migrations.run({ name }, "down") == 1)

local author_migration = "examples.issues.migrations.20261205_002_add_issue_authors"
local modules = { name, author_migration }
history({ { name = name } })
expect('CREATE TABLE "users" ("id" integer GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY NOT NULL, "name" varchar(255) NOT NULL)')
expect('ALTER TABLE "issues" ADD COLUMN "author_id" integer REFERENCES "users" ("id")')
expect("INSERT INTO luxid_migrations (name) VALUES ($1)", { author_migration })
expect("COMMIT")
assert(Migrations.run(modules, "up") == 1)
history({ { name = name }, { name = author_migration } })
expect("COMMIT")
assert(Migrations.run(modules, "up") == 0)
history({ { name = name }, { name = author_migration } })
expect('ALTER TABLE "issues" DROP COLUMN "author_id"')
expect('DROP TABLE "users"')
expect("DELETE FROM luxid_migrations WHERE name = $1", { author_migration })
expect("COMMIT")
assert(Migrations.run(modules, "down") == 1)

local index_migration = "examples.issues.migrations.20261205_004_index_issue_status_id"
local token_migration = "examples.issues.migrations.20261205_003_create_api_tokens"
local all_modules = { name, author_migration, token_migration, index_migration }
local previous = { { name = name }, { name = author_migration }, { name = token_migration } }
history(previous)
expect('CREATE INDEX "issues_status_id_idx" ON "issues" ("status", "id")')
expect("INSERT INTO luxid_migrations (name) VALUES ($1)", { index_migration })
expect("COMMIT")
assert(Migrations.run(all_modules, "up") == 1)
previous[4] = { name = index_migration }
history(previous)
expect('DROP INDEX "issues_status_id_idx"')
expect("DELETE FROM luxid_migrations WHERE name = $1", { index_migration })
expect("COMMIT")
assert(Migrations.run(all_modules, "down") == 1)
local schema = require("engine.database.schema").new(function() error("unexpected SQL") end)
for _, columns in ipairs({ {}, { "status", "bad column" }, { [1] = "status", [3] = "id" } }) do
    local ok, message = pcall(schema.create_index, schema, "issues", columns, { name = "issues_idx" })
    assert(not ok and not tostring(message):find("unexpected SQL", 1, true))
end

expect("BEGIN")
expect("SELECT broken", {}, false)
expect("ROLLBACK")
local ok, err = pcall(Database.transaction, function()
    pcall(Database.query, "SELECT broken")
end)
assert(not ok and tostring(err):find("query failed", 1, true))
assert(#expected == 0 and connections == closed)
print("Model, controller, migration and transaction checks passed")
