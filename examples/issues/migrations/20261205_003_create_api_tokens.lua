local migration = {}

function migration.up(schema)
    schema:create_table("luxid_api_tokens", function(columns)
        columns:binary("digest", 64):primary_key()
        columns:integer("user_id"):references("users", "id", { on_delete = "cascade" })
    end)
end

function migration.down(schema)
    schema:drop_table("luxid_api_tokens")
end

return migration
