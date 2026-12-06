local RateLimit = require("engine.http.middleware.rate_limit")

return function()
    return RateLimit.new({
        name = "sign_in",
        limit = 10,
        window = 60,
        dictionary = "luxid_sign_in",
        message = "Too many sign-in attempts",
        unavailable_message = "Sign-in temporarily unavailable",
    })
end
