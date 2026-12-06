local Router = require("engine.http.router")

local auth = require("engine.auth.auth")
local Issue = require("examples.issues.model")

local Issues = {}

local function summary(issue)
  return {
    id = issue.id,
    title = issue.title,
    status = issue.status
  }
end

function Issues.index(context)
  local page = Issue:where("status", "open")
      :with("author")
      :paginate({ after = context.query.after, per_page = 20 })
  local items = {}
  for index, issue in ipairs(page.data) do
    local item = summary(issue)
    local author = issue.author
    if author then item.author = { id = author.id, name = author.name } end
    items[index] = item
  end
  return context:json_page(page, items)
end

local function detail(issue)
  local item = summary(issue)
  item.description = issue.description
  return item
end

function Issues.show(context)
  local issue = Issue:find(context.params.id)
  if issue then
    return context:json(detail(issue))
  end
  return context:json({ error = "Issue not found" }, 404)
end

local create_rules = { title = { type = "string", required = true, max = 200 } }

local edit_rules = {
  title = create_rules.title,
  description = { type = "string", nullable = true },
}

function Issues.create(context)
  local input = context:validate(create_rules)
  local issue = Issue:create({ title = input.title, author_id = context.user.id })
  return context:json(summary(issue), 201)
end

function Issues.edit(context)
  return Issue:with_locked(context.params.id, function(issue)
    if not issue then return context:json({ error = "Issue not found" }, 404) end
    context:authorize("edit", issue)
    local changes = context:validate(edit_rules, { partial = true })
    issue:update(changes)
    return context:json(detail(issue))
  end)
end

function Issues.close(context)
  return Issue:with_locked(context.params.id, function(issue)
    if not issue then return context:json({ error = "Issue not found" }, 404) end
    context:authorize("close", issue)
    issue:close()
    return context:json(summary(issue))
  end)
end

function Issues.route()
  local routes = Router.new()
  routes:get("/", Issues.index)
  routes:post("/", auth.required, Issues.create)
  routes:get("/:id", Issues.show)
  routes:patch("/:id", auth.required, Issues.edit)
  routes:post("/:id/close", auth.required, Issues.close)
  return routes
end

return Issues
