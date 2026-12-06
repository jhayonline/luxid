local lapis = require("lapis")
local json = require("cjson.safe")
local app = lapis.Application()

local function query(sql, ...)
    local pg = require("pgmoon").new({
        database = os.getenv("PGDATABASE"), user = os.getenv("PGUSER"), password = os.getenv("PGPASSWORD"),
        host = os.getenv("PGHOST"), port = os.getenv("PGPORT") or "5432", pool_size = 10, backlog = 20,
    })
end
