local migration = {}

function migration.up(schema)
    schema:create_table("luxid_credentials", function(columns)
        columns:integer("user_id"):primary_key():references("users", "id", { on_delete = "cascade" })
        columns:string("email", 254):unique()
        columns:text("password_hash")
    end)
end

function migration.down(schema)
    schema:drop_table("luxid_credentials")
end

return migration
