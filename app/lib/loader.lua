-- Abre um livro pelo caminho, escolhendo o formato pela extensão. Erros saem em português.
local M = {}

M.EXTENSIONS = { epub = true, txt = true, rsvp = true }
M.EMPTY_MESSAGE = "Não encontrei texto neste livro."

function M.extension(path)
    return (path:match("%.([^%./\\]+)$") or ""):lower()
end

function M.supported(path) return M.EXTENSIONS[M.extension(path)] == true end

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
end

local function openBook(path, onProgress)
    local ext = M.extension(path)
    if ext == "epub" then
        local archive, err = require("zip").open(path)
        if not archive then return nil, "Não consegui abrir este arquivo (" .. tostring(err) .. ")." end
        local ok, book, perr = pcall(require("formats.epub").parse, archive, path, onProgress)
        archive:close()
        if not ok then return nil, "Não consegui ler este EPUB." end
        return book, perr
    end
    local data = readFile(path)
    if not data then return nil, "Não consegui abrir este arquivo." end
    if onProgress then onProgress(1) end
    if ext == "txt" then return require("formats.txt").parse(data, path) end
    return require("formats.rsvpfile").parse(data, path)
end

-- Devolve Book ou nil e a mensagem para mostrar.
function M.open(path, onProgress)
    if not M.supported(path) then
        return nil, "O formato ." .. M.extension(path) .. " não é suportado. Use EPUB, TXT ou RSVP."
    end
    local book, err = openBook(path, onProgress)
    if not book then return nil, err or "Não consegui abrir este arquivo." end
    if book:count() == 0 then return nil, M.EMPTY_MESSAGE end
    return book
end

return M
