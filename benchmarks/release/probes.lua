local database = require("engine.database.database")
local router = require("engine.http.router").new()
local Issue = require("src.models.issues")

router:post("/isolation/:marker", function(context)
    local marker = context.params.marker
    ngx.sleep(0.02)
    return database.transaction(function(execute)
        local issue = Issue:create({title = marker})
        if not database.sqlite then
            local tx = execute("SELECT txid_current() AS id")[1].id
            ngx.sleep(0.03)
            assert(tx == execute("SELECT txid_current() AS id")[1].id)
        end
        assert(context.params.marker == marker and Issue:find(issue.id).title == marker)
        if marker:match("^rollback") then error("intentional rollback") end
        return context:json({marker = marker}, 201)
    end)
end)

router:get("/hold", function(context)
    database.query("SELECT pg_sleep(0.75)")
    return context:json({ok = true})
end)

return router
