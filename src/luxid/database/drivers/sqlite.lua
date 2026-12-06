local ffi = require("ffi")
ffi.cdef[[
typedef struct sqlite3 sqlite3;
typedef struct sqlite3_stmt sqlite3_stmt;
int sqlite3_open(const char *, sqlite3 **);
int sqlite3_open_v2(const char *, sqlite3 **, int, const char *);
int sqlite3_close(sqlite3 *);
const char *sqlite3_errmsg(sqlite3 *);
int sqlite3_busy_timeout(sqlite3 *, int);
int sqlite3_prepare_v2(sqlite3 *, const char *, int, sqlite3_stmt **, const char **);
int sqlite3_bind_parameter_count(sqlite3_stmt *);
int sqlite3_bind_parameter_index(sqlite3_stmt *, const char *);
int sqlite3_bind_null(sqlite3_stmt *, int);
int sqlite3_bind_double(sqlite3_stmt *, int, double);
int sqlite3_bind_text(sqlite3_stmt *, int, const char *, int, void (*)(void *));
int sqlite3_step(sqlite3_stmt *);
int sqlite3_finalize(sqlite3_stmt *);
int sqlite3_column_count(sqlite3_stmt *);
const char *sqlite3_column_name(sqlite3_stmt *, int);
int sqlite3_stricmp(const char *, const char *);
const char *sqlite3_column_decltype(sqlite3_stmt *, int);
int sqlite3_column_type(sqlite3_stmt *, int);
double sqlite3_column_double(sqlite3_stmt *, int);
const unsigned char *sqlite3_column_text(sqlite3_stmt *, int);
int sqlite3_column_bytes(sqlite3_stmt *, int);
]]
local loaded, lib = pcall(ffi.load, "sqlite3")
if not loaded then
    if ffi.os ~= "Linux" then error(lib, 0) end
    lib = ffi.load("libsqlite3.so.0")
end
local copy = ffi.cast("void (*)(void *)", -1)
local SQLite = {}
local idle

local function check(db, rc)
    if rc ~= 0 then error(ffi.string(lib.sqlite3_errmsg(db)), 0) end
end

function SQLite.query(db, null, sql, ...)
    local out = ffi.new("sqlite3_stmt *[1]")
    local tail = ffi.new("const char *[1]")
    check(db, lib.sqlite3_prepare_v2(db, sql, #sql, out, tail))
    local stmt = out[0]
    assert(stmt ~= nil, "expected an SQL statement")
    local ok, result = pcall(function(...)
        assert(not ffi.string(tail[0]):find("%S"), "expected a single SQL statement")
        assert(lib.sqlite3_bind_parameter_count(stmt) == select("#", ...), "incorrect SQL parameter count")
        for i = 1, select("#", ...) do
            local value = select(i, ...)
            local slot = lib.sqlite3_bind_parameter_index(stmt, "$" .. i)
            if value == null or value == nil then
                check(db, lib.sqlite3_bind_null(stmt, slot))
            elseif type(value) == "boolean" then
                check(db, lib.sqlite3_bind_double(stmt, slot, value and 1 or 0))
            elseif type(value) == "number" then
                check(db, lib.sqlite3_bind_double(stmt, slot, value))
            else
                check(db, lib.sqlite3_bind_text(stmt, slot, value, #value, copy))
            end
        end
        local rows = {}
        local rc = lib.sqlite3_step(stmt)
        while rc == 100 do
            local row = {}
            for i = 0, lib.sqlite3_column_count(stmt) - 1 do
                local key = ffi.string(lib.sqlite3_column_name(stmt, i))
                local kind = lib.sqlite3_column_type(stmt, i)
                if kind == 1 or kind == 2 then
                    local number = lib.sqlite3_column_double(stmt, i)
                    local declared = lib.sqlite3_column_decltype(stmt, i)
                    if declared ~= nil and lib.sqlite3_stricmp(declared, "boolean") == 0 then
                        row[key] = number ~= 0
                    else
                        row[key] = number
                    end
                elseif kind ~= 5 then
                    row[key] = ffi.string(lib.sqlite3_column_text(stmt, i), lib.sqlite3_column_bytes(stmt, i))
                end
            end
            rows[#rows + 1] = row
            rc = lib.sqlite3_step(stmt)
        end
        if rc ~= 101 then check(db, rc) end
        return rows
    end, ...)
    lib.sqlite3_finalize(stmt)
    if not ok then error(result, 0) end
    return result
end

function SQLite.connected(path, work)
    local db = idle
    idle = nil
    if not db then
        local out = ffi.new("sqlite3 *[1]")
        local rc = lib.sqlite3_open(path, out)
        assert(out[0] ~= nil, "cannot allocate SQLite connection")
        db = ffi.gc(out[0], lib.sqlite3_close)
        check(db, rc)
        check(db, lib.sqlite3_busy_timeout(db, 5000))
        SQLite.query(db, nil, "PRAGMA foreign_keys=ON")
    end
    local ok, result = pcall(work, db)
    if ok and not idle then idle = db else lib.sqlite3_close(ffi.gc(db, nil)) end
    if not ok then error(result, 0) end
    return result
end

function SQLite.read_only(path, work)
    local out = ffi.new("sqlite3 *[1]")
    local rc = lib.sqlite3_open_v2(path, out, 1, nil)
    local db = assert(out[0] ~= nil and out[0], "cannot allocate SQLite connection")
    local ok, result = pcall(function()
        check(db, rc)
        check(db, lib.sqlite3_busy_timeout(db, 5000))
        return work(db)
    end)
    lib.sqlite3_close(db)
    if not ok then error(result, 0) end
    return result
end

return SQLite
