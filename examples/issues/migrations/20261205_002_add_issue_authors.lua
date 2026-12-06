local migration = {}

function migration.up(schema)
    schema:create_table("users", function(columns)
        columns:id()
        columns:string("name")
    end)
    schema:add_column("issues", function(columns)
        columns:integer("author_id"):nullable():references("users")
    end)
end

function migration.down(schema)
    schema:drop_column("issues", "author_id", { references = true })
    schema:drop_table("users")
end

return migration
