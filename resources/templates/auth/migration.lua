local migration = {}

function migration.up(schema)
    schema:create_table("users", function(columns)
        columns:id()
        columns:string("name")
    end)
    schema:create_table("luxid_credentials", function(columns)
        columns:integer("user_id"):primary_key():references("users", "id", { on_delete = "cascade" })
end
)
end
