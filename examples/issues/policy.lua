local function is_author(user, issue)
    return user.id ~= nil and user.id == issue.author_id
end

return { close = is_author, edit = is_author }
