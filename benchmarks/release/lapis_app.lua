local lapis = require("lapis")
local json = require("cjson.safe")
local app = lapis.Application()

local function query(sql, ...)
    local pg = require("pgmoon").new({
        database = os.getenv("PGDATABASE"), user = os.getenv("PGUSER"), password = os.getenv("PGPASSWORD"),
        host = os.getenv("PGHOST"), port = os.getenv("PGPORT") or "5432", pool_size = 10, backlog = 20,
    })
    pg:settimeout(5000)
    assert(pg:connect())
    local rows, err = pg:query(sql, ...)
    if rows then pg:keepalive() else pg:disconnect() end
    return assert(rows, err)
end

app:get("/issues/:id", function(self)
    if self.params.id == "1" then return { json = { id = 1, title = "First issue" } } end
    return { status = 404, json = { error = "Issue not found" } }
end)
