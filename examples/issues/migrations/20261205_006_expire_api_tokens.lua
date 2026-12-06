local migration = {}

function migration.up(schema)
    local deadline = os.time() + 30 * 24 * 60 * 60
    schema:add_column("luxid_api_tokens", function(columns)
        columns:bigint("expires_at"):default(deadline)
    end)
end

function migration.down(schema)
    schema:drop_column("luxid_api_tokens", "expires_at")
end

return migration
