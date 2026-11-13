-- Formato .rsvp do RSVP Nano (IndexedBook::processRsvpLine): @title, @author, @chapter, @para,
-- "@@" escapa uma linha de texto que começa com "@"; outras diretivas são ignoradas.
local normalize = require("normalize")
local txt = require("formats.txt")
local bookbuilder = require("bookbuilder")

local M = {}

function M.parse(bytes, name)
    local text = txt.decode(bytes)
    local b = bookbuilder.new()
    local title, author
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        line = line:gsub("\r$", "")
        local trimmed = normalize.stripBom(line)
        if trimmed == "" then
            b:newParagraph()
        elseif trimmed:sub(1, 2) == "@@" then
            b:text(trimmed:sub(2))
        elseif trimmed:sub(1, 1) == "@" then
            if normalize.prefixHasBoundary(trimmed, "@para") then
                b:newParagraph()
            elseif normalize.prefixHasBoundary(trimmed, "@chapter") then
                local value = normalize.directiveValue(trimmed, "@chapter")
                b:chapter(value ~= "" and value or "Capítulo")
            elseif not title and normalize.prefixHasBoundary(trimmed, "@title") then
                title = normalize.directiveValue(trimmed, "@title")
            elseif not author and normalize.prefixHasBoundary(trimmed, "@author") then
                author = normalize.directiveValue(trimmed, "@author")
            end
        else
            b:text(line)
        end
    end
    if not title or title == "" then title = normalize.baseName(name) end
    return b:build({ title = title, author = author or "" })
end

return M
