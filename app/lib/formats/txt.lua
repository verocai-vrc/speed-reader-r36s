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

M.PROGRESS_LINES = 2000

-- Chama fn(linha) para cada linha (sem \r) e avisa onProgress(fração) a cada PROGRESS_LINES linhas,
-- para a tela de carregamento não congelar num arquivo grande.
function M.eachLine(text, fn, onProgress)
    local n, total = 0, #text + 1
    for line, nextPos in (text .. "\n"):gmatch("([^\n]*)\n()") do
        fn((line:gsub("\r$", "")))
        n = n + 1
        if onProgress and n % M.PROGRESS_LINES == 0 then onProgress(math.min(1, (nextPos - 1) / total)) end
    end
end

function M.parse(bytes, name, onProgress)
    local text = M.decode(bytes)
    local b = bookbuilder.new()
    M.eachLine(text, function(line)
        if normalize.stripBom(line) == "" then
            b:newParagraph()
        else
            local title = normalize.chapterTitleFromLine(line)
            if title then b:chapter(title) end
            b:text(line)
        end
    end, onProgress)
    return b:build({ title = normalize.baseName(name), author = "" })
end

return M
