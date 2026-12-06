local database = require("engine.database.database")
local router = require("engine.http.router").new()
local Issue = require("src.models.issues")

router:post("/isolation/:marker", function(context)
    local marker = context.params.marker
    ngx.sleep(0.02)
    return database.transaction(function(execute)
        local issue = Issue:create({title = marker})
        if not database.sqlite then
end
end
)
end
)
