-- TXT: UTF-8 (com ou sem BOM) ou Windows-1252; parágrafos por linha em branco; capítulos por
-- linhas como "Capítulo 1", "PARTE II", "Chapter One" ou "# Título" (IndexedBook::processBookLine).
local utf8util = require("utf8util")
local normalize = require("normalize")
local bookbuilder = require("bookbuilder")

local M = {}

function M.decode(bytes)
    if bytes:sub(1, 3) == "\239\187\191" then bytes = bytes:sub(4) end
    if not utf8util.isValid(bytes) then bytes = utf8util.fromCp1252(bytes) end
    return bytes
end

function M.parse(bytes, name)
    local text = M.decode(bytes)
    local b = bookbuilder.new()
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        line = line:gsub("\r$", "")
        if normalize.stripBom(line) == "" then
            b:newParagraph()
        else
            local title = normalize.chapterTitleFromLine(line)
            if title then b:chapter(title) end
            b:text(line)
        end
    end
    return b:build({ title = normalize.baseName(name), author = "" })
end

return M
