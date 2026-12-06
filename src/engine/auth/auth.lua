local Database = require("engine.database.database")

local text_length = require("engine.validation.validation").text_length
local Auth = {}
local tokens = (Database.sqlite or Database.mysql) and require("engine.database.drivers.sqlite_token")
local digest_sql = tokens and "$1" or "sha256(convert_to($1, 'UTF8'))"

local function issue(user_id)
    local expires_at = os.time() + 30 * 24 * 60 * 60
    if tokens then
        local token = tokens.new()
        Database.query("INSERT INTO luxid_api_tokens (digest, user_id, expires_at) VALUES ($1, $2, $3)",
            tokens.digest(token), user_id, expires_at)
end
end
