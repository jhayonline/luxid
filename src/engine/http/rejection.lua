local Rejection = {}

function Rejection.raise(status, body)
    error(setmetatable({ status = status, body = body }, Rejection), 0)
end

function Rejection.is_response(value)
    return getmetatable(value) == Rejection
end

return Rejection
