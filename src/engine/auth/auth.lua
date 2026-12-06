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
        return token, expires_at
    end
    local rows = Database.query([[
        WITH credential AS MATERIALIZED (
            SELECT replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '') AS token
        )
        INSERT INTO luxid_api_tokens (digest, user_id, expires_at)
        SELECT sha256(convert_to(token, 'UTF8')), $1, $2 FROM credential
        RETURNING (SELECT token FROM credential) AS token
    ]], user_id, expires_at)
    return rows[1].token, expires_at
end

function Auth.issue(user_id)
    local token = issue(user_id)
    return token
end

local dummy_hash = "$argon2id$v=19$m=65536,t=2,p=1$zn45ct+R5fhrIJ1WvpDxXQ$qdenzY63Eq0Cuyvf6XF1vQij6SCuI63cm/YtODV8VkQ"

local function password_work(method, ...)
    if ngx and ngx.run_worker_thread then
        local ok, result = ngx.run_worker_thread("luxid_passwords", "engine.auth.password", method, ...)
        assert(ok, result)
        return result
    end
    return require("engine.auth.password")[method](...)
end

local function normalized_email(email)
    return email:match("^%s*(.-)%s*$"):lower()
end

local function hash_password(password)
    assert(type(password) == "string" and password:find("%S") and #password <= 1024
        and text_length(password), "expected a nonblank UTF-8 password of at most 1024 bytes")
    return password_work("hash", password)
end

local function login_email(email)
    email = normalized_email(email)
    assert(#email <= 254 and email:match("^[^%s@%c]+@[^%s@%c]+$")
        and text_length(email), "expected an email address")
    return email
end

local function credentials(user_id, email, hash)
    Database.query("INSERT INTO luxid_credentials (user_id, email, password_hash) VALUES ($1, $2, $3)",
        user_id, email, hash)
end

function Auth.add_credentials(user_id, email, password)
    credentials(user_id, login_email(email), hash_password(password))
end

function Auth.provision(name, email, password)
    local length = type(name) == "string" and text_length(name)
    assert(length and length <= 255 and name:find("%S"), "expected a user name of at most 255 characters")
    email = login_email(email)
    local hash = hash_password(password)
    return Database.transaction(function(execute)
        local id
        if Database.mysql then
            execute("INSERT INTO users (name) VALUES ($1)", name)
            id = tonumber(execute("SELECT LAST_INSERT_ID() AS id")[1].id)
        else
            id = execute("INSERT INTO users (name) VALUES ($1) RETURNING id", name)[1].id
        end
        credentials(id, email, hash)
        return id
    end)
end

function Auth.reset_password(email, password)
    email = login_email(email)
    local hash = hash_password(password)
    return Database.transaction(function(execute)
        local row
        if Database.mysql then
            execute("UPDATE luxid_credentials SET password_hash = $1 WHERE email = $2", hash, email)
            row = execute("SELECT user_id FROM luxid_credentials WHERE email = $1", email)[1]
            if row then row.user_id = tonumber(row.user_id) end
        else
            row = execute("UPDATE luxid_credentials SET password_hash = $1 WHERE email = $2 RETURNING user_id",
                hash, email)[1]
        end
        assert(row, "no account for this email")
        execute("DELETE FROM luxid_api_tokens WHERE user_id = $1", row.user_id)
    end)
end

function Auth.change_password(user_id, current, replacement)
    local row = Database.query("SELECT password_hash FROM luxid_credentials WHERE user_id = $1", user_id)[1]
    if not row or not password_work("verify", row.password_hash, current) then return false end
    local hash = hash_password(replacement)
    return Database.transaction(function(execute)
        local updated
        if Database.mysql then
            updated = execute([[UPDATE luxid_credentials SET password_hash = $1
                WHERE user_id = $2 AND password_hash = $3]], hash, user_id, row.password_hash)
            if updated.affected_rows == 0 then return false end
        else
            updated = execute([[UPDATE luxid_credentials SET password_hash = $1
                WHERE user_id = $2 AND password_hash = $3 RETURNING user_id]], hash, user_id, row.password_hash)
        end
        if not Database.mysql and not updated[1] then return false end
        execute("DELETE FROM luxid_api_tokens WHERE user_id = $1", user_id)
        return true
    end)
end

function Auth.sign_in(email, password)
    local credential = Database.query("SELECT user_id, password_hash FROM luxid_credentials WHERE email = $1",
        normalized_email(email))[1]
    if not password_work("verify", credential and credential.password_hash or dummy_hash, password)
        or not credential then return end
    credential.user_id = tonumber(credential.user_id)
    local issued = Database.transaction(function(execute)
        local sql = "SELECT password_hash FROM luxid_credentials WHERE user_id = $1"
        local row = execute(Database.sqlite and sql or sql .. " FOR UPDATE", credential.user_id)[1]
        if row and row.password_hash == credential.password_hash then return { issue(credential.user_id) } end
    end)
    if issued then return unpack(issued) end
end

function Auth.required(context)
    local header = context.request and context.request.authorization
    if type(header) == "string" then
        local scheme, token = header:match("^([%a]+) +([0-9a-f]+)$")
        if token and #token == 64 and scheme:lower() == "bearer" then
            context.user = Database.query([[
                SELECT u.id, u.name FROM users u
                JOIN luxid_api_tokens t ON t.user_id = u.id
                WHERE t.digest = ]] .. digest_sql .. " AND t.expires_at > $2",
                tokens and tokens.digest(token) or token, os.time())[1]
            if context.user then
                context.user.id = tonumber(context.user.id)
                context.current_token = token
                return
            end
        end
    end
    return { status = 401, challenge = "Bearer", body = { error = "Authentication required" } }
end

function Auth.prune()
    local cutoff = os.time()
    local sql = "DELETE FROM luxid_api_tokens WHERE expires_at <= $1"
    if Database.sqlite then
        return Database.transaction(function(execute)
            execute(sql, cutoff)
            return execute("SELECT changes() AS count")[1].count
        end)
    end
    return Database.query(sql, cutoff).affected_rows
end

function Auth.revoke_current(context)
    assert(context.user and context.current_token, "token revocation requires authentication")
    Database.query([[
        DELETE FROM luxid_api_tokens
        WHERE digest = ]] .. digest_sql .. " AND user_id = $2",
        tokens and tokens.digest(context.current_token) or context.current_token, context.user.id)
end

return Auth
