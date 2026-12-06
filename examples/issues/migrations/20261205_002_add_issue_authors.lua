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
