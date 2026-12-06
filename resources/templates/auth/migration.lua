local migration = {}

---@param schema Luxid.Schema
function migration.up(schema)
    schema:create_table("users", function(columns)
        columns:id()
        columns:string("name")
    end)
    schema:create_table("luxid_credentials", function(columns)
        columns:integer("user_id"):primary_key():references("users", "id", { on_delete = "cascade" })
        columns:string("email", 254):unique()
        columns:text("password_hash")
    end)
    schema:create_table("luxid_api_tokens", function(columns)
        columns:binary("digest", 64):primary_key()
        columns:integer("user_id"):references("users", "id", { on_delete = "cascade" })
        columns:bigint("expires_at")
    end)
end

---@param schema Luxid.Schema
function migration.down(schema)
    schema:drop_table("luxid_api_tokens")
    schema:drop_table("luxid_credentials")
    schema:drop_table("users")
end

return migration
