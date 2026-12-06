local ffi = require("ffi")
ffi.cdef("int isatty(int);")

local Output = {}
local colors = {
    heading = "1",
    command = "36",
    success = "1;32",
    warning = "1;33",
    error = "1;31",
}

function Output.interactive(stream)
    local terminal = os.getenv("TERM")
    return terminal and terminal ~= "" and terminal ~= "dumb"
        and ffi.C.isatty(stream == io.stderr and 2 or 1) == 1
end

function Output.style(text, tone, stream)
    local no_color = os.getenv("NO_COLOR")
    if tone and Output.interactive(stream) and (not no_color or no_color == "") then
        return "\27[" .. colors[tone] .. "m" .. text .. "\27[0m"
    end
    return text
end

function Output.line(text, tone, stream)
    (stream or io.stdout):write(Output.style(text, tone, stream), "\n")
end

function Output.error(text, prefix, hint)
    if not Output.interactive(io.stderr) then
        io.stderr:write(prefix or "Error: ", text, "\n")
        if hint then io.stderr:write(hint, "\n") end
        return
    end

    local heading = prefix and prefix:gsub(":?%s*$", "")
    if not heading or heading == "" or heading == "luxid" then heading = "Error" end
    local location, detail = text:match("^([^\n]+%.lua:%d+): (.+)$")
    if not location then location, detail = text:match("^([^\n]*/bin/luxid:%d+): (.+)$") end
    detail = (detail or text):gsub("\n+$", ""):gsub("\n", "\n  ")
    Output.line(heading, "error", io.stderr)
    io.stderr:write("  ", detail, "\n")
    if location then io.stderr:write("  ", Output.style(location, "command", io.stderr), "\n") end
    if hint then
        io.stderr:write("\n")
        Output.line("Next step", "heading", io.stderr)
        io.stderr:write("  ", hint, "\n")
    end
end

function Output.status(label, detail, tone, width, stream, separator)
    local field = string.format("%-" .. (width or #label) .. "s", label)
    local target = stream or io.stdout
    target:write(Output.style(field, tone, stream), separator or " ", detail, "\n")
end

function Output.usage(text, stream)
    for line in text:gmatch("([^\n]*)\n") do
        Output.line(line, line:match("^  ") and "command" or "heading", stream)
    end
end

function Output.created(paths)
    if #paths == 1 and not Output.interactive() then
        Output.line("Created " .. paths[1])
        return
    end
    Output.line("Created:", "success")
    for _, path in ipairs(paths) do
        Output.line("  " .. path, "command")
    end
end

function Output.next_steps(steps)
    local interactive = Output.interactive()
    if interactive then Output.line("") end
    Output.line("Next steps:", "heading")
    for index, step in ipairs(steps) do
        local prefix = string.format("%s%d.", interactive and "  " or "", index)
        io.stdout:write(Output.style(prefix, "command"), " ", step, "\n")
    end
end

return Output
