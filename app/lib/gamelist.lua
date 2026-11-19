-- gamelist.xml do sistema Livros no EmulationStation: cada livro ganha nome, descrição ("Autor · 45% lido ·
-- faltam 3h10"), autor e capa. Mescla no arquivo que já existe: o resto de cada <game> (favorito, contagem,
-- última vez, nota) e os jogos que não são livros ficam como estavam. A primeira versão vira uma cópia de segurança.
local fsutil = require("fsutil")
local stats = require("stats")

local M = {}
M.FILE = "gamelist.xml"
M.BACKUP = "gamelist.xml.antes-leitor-rsvp"
M.FIELDS = { "name", "desc", "developer", "image" }
local EMPTY = '<?xml version="1.0"?>\n<gameList>\n</gameList>\n'

local function escape(s)
    return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

local function unescape(s)
    return (s:gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&apos;", "'"):gsub("&amp;", "&"))
end

-- "./x/a.epub" e "x/a.epub" são o mesmo arquivo.
local function samePath(p) return (unescape(p):gsub("^%./", "")) end

function M.entry(item, coverFile)
    local status
    if item.finished then status = "lido"
    elseif not item.progress then status = "novo"
    else
        status = math.floor(item.progress * 100) .. "% lido"
        if item.remainingMs then status = status .. " · " .. stats.remaining(item.remainingMs) end
    end
    local author = (item.author or "") ~= "" and item.author or nil
    return {
        path = "./" .. item.rel,
        name = item.title,
        desc = author and (author .. " · " .. status) or status,
        developer = author,
        image = coverFile,
    }
end

-- Troca (ou acrescenta antes de </game>) os campos do livro dentro de um bloco <game>…</game>.
local function updateBlock(block, e)
    local indent = block:match("\n([ \t]*)<path>") or "\t\t"
    for _, field in ipairs(M.FIELDS) do
        local value = e[field]
        if value then
            local text = "<" .. field .. ">" .. escape(value) .. "</" .. field .. ">"
            local a, b = block:find("<" .. field .. ">.-</" .. field .. ">")
            if a then
                block = block:sub(1, a - 1) .. text .. block:sub(b + 1)
            else
                local close = block:find("[ \t]*</game>%s*$")
                block = block:sub(1, close - 1) .. indent .. text .. "\n" .. block:sub(close)
            end
        end
    end
    return block
end

local function newBlock(e)
    local lines = { "\t<game>", "\t\t<path>" .. escape(e.path) .. "</path>" }
    for _, field in ipairs(M.FIELDS) do
        if e[field] then lines[#lines + 1] = "\t\t<" .. field .. ">" .. escape(e[field]) .. "</" .. field .. ">" end
    end
    lines[#lines + 1] = "\t</game>\n"
    return table.concat(lines, "\n")
end

-- Devolve o texto novo, ou nil se o arquivo não parece um gamelist (aí ele não é tocado).
function M.merge(xml, entries)
    xml = xml or EMPTY
    local listEnd = xml:find("</gameList>%s*$")
    if not listEnd or not xml:find("<gameList>", 1, true) then return nil end
    local byPath = {}
    for _, e in ipairs(entries) do byPath[samePath(e.path)] = e end
    local out, used, pos = {}, {}, 1
    while true do
        local a = xml:find("<game[%s>]", pos)
        if not a or a > listEnd then break end
        local _, b = xml:find("</game>", a, true)
        if not b then return nil end
        local block = xml:sub(a, b)
        local path = block:match("<path>(.-)</path>")
        local e = path and byPath[samePath(path)]
        if e then
            used[e] = true
            block = updateBlock(block, e)
        end
        out[#out + 1] = xml:sub(pos, a - 1)
        out[#out + 1] = block
        pos = b + 1
    end
    -- livros novos entram no fim da lista, um por linha
    local rest = xml:sub(pos, listEnd - 1)
    local lineStart = rest:find("[ \t]*$")
    out[#out + 1] = rest:sub(1, lineStart - 1)
    if out[#out]:sub(-1) ~= "\n" and #entries > 0 then out[#out + 1] = "\n" end
    for _, e in ipairs(entries) do
        if not used[e] then out[#out + 1] = newBlock(e) end
    end
    out[#out + 1] = rest:sub(lineStart)
    out[#out + 1] = xml:sub(listEnd)
    return table.concat(out)
end

function M.write(booksDir, entries)
    local path = booksDir .. "/" .. M.FILE
    local old = fsutil.exists(path) and fsutil.readAll(path) or nil
    local new = M.merge(old, entries)
    if not new then return false end
    if new == old then return true end
    if old and not fsutil.exists(booksDir .. "/" .. M.BACKUP) then
        if not fsutil.writeAtomic(booksDir .. "/" .. M.BACKUP, old) then return false end
    end
    return fsutil.writeAtomic(path, new)
end

-- Lê a pasta de livros e grava uma entrada por livro, com a capa de dados/capas quando ela existe.
function M.sync(booksDir, store)
    local covers = require("covers")
    local entries = {}
    for _, it in ipairs(require("library").scan(booksDir, store)) do
        local cover = covers.file(store.dir, it.key)
        entries[#entries + 1] = M.entry(it, fsutil.exists(cover) and cover or nil)
    end
    return M.write(booksDir, entries)
end

return M
