local migration = {}

function migration.up(schema)
    schema:create_table("issues", function(columns)
        columns:id()
        columns:string("title", 200)
        columns:text("description"):nullable()
        columns:string("status", 20):default("open")
    end)
end

function migration.down(schema)
    schema:drop_table("issues")
end

return migration
