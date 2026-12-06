local migration = {}

function migration.up(schema)
    schema:create_index("issues", { "status", "id" }, { name = "issues_status_id_idx" })
end

function migration.down(schema)
    schema:drop_index("issues_status_id_idx", "issues")
end

return migration
