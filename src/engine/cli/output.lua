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

function Output.error(text, prefix)
    if prefix == "" then return Output.line(text, "error", io.stderr) end
    io.stderr:write(Output.style(prefix or "Error: ", "error", io.stderr), text, "\n")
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
