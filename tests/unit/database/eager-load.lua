local db = require("engine.database.database")
local Issue = require("examples.issues.model")
local json = require("cjson")

db.transaction(function(execute)
    execute("CREATE TEMP TABLE users (id integer PRIMARY KEY, name text)")
    execute("CREATE TEMP TABLE issues (id integer PRIMARY KEY, title text, author_id integer, description text, status text)")
    for id = 1, 5 do execute("INSERT INTO users VALUES ($1, $2)", id, "Author " .. id) end
end
)
