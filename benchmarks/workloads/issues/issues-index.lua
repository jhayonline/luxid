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
