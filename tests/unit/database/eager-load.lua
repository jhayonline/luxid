local db = require("engine.database.database")
local Issue = require("examples.issues.model")
local json = require("cjson")

db.transaction(function(execute)
    execute("CREATE TEMP TABLE users (id integer PRIMARY KEY, name text)")
    execute("CREATE TEMP TABLE issues (id integer PRIMARY KEY, title text, author_id integer, description text, status text)")
    for id = 1, 5 do execute("INSERT INTO users VALUES ($1, $2)", id, "Author " .. id) end
    for id = 1, 50 do
        execute("INSERT INTO issues (id, title, author_id) VALUES ($1, $2, $3)", id, "Issue " .. id, id % 5 + 1)
    end
    local queries = 0
    local query = db.query
    db.query = function(...)
        queries = queries + 1
        return query(...)
end
end
)
