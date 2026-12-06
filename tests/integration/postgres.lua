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
end
)
