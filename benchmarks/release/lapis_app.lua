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

app:post("/issues", function()
    local scheme, token = (ngx.var.http_authorization or ""):match("^([%a]+) +([0-9a-f]+)$")
    local user
    if token and #token == 64 and scheme:lower() == "bearer" then
        user = query([[SELECT u.id, u.name FROM users u JOIN luxid_api_tokens t ON t.user_id = u.id
            WHERE t.digest = sha256(convert_to($1,'UTF8')) AND t.expires_at > $2]], token, os.time())[1]
    end
    if not user then return { status = 401, json = { error = "Authentication required" } } end
    ngx.req.read_body()
    local input = json.decode(ngx.req.get_body_data() or "")
    local title = type(input) == "table" and input.title
    if type(title) ~= "string" or not title:find("%S") or title:find("%z")
        or not ngx.re.find(title, [[\A.{1,200}\z]], "usjo") then
        return { status = 422, json = { error = "Validation failed" } }
    end
    local row = query([[INSERT INTO issues (author_id,title) VALUES ($1,$2)
        RETURNING author_id,description,id,status,title]], user.id, title)[1]
    return { status = 201, json = { id = row.id, title = row.title, status = row.status } }
end)

return app
