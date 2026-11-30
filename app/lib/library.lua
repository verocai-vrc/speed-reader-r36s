-- Lista os livros da pasta de livros com o progresso salvo de cada um.
local fsutil = require("fsutil")
local loader = require("loader")
local normalize = require("normalize")

local M = {}

function M.scan(booksDir, store)
    local items = {}
    for _, rel in ipairs(fsutil.walk(booksDir, 4)) do
        local base = rel:match("([^/]+)$") or rel
        if base:sub(1, 1) ~= "." and loader.supported(rel) then
            local path = booksDir .. "/" .. rel
            local key = store:key(rel, fsutil.size(path))
            local p = store:loadProgress(key)
            local item = { path = path, rel = rel, key = key, ext = loader.extension(rel),
                title = normalize.baseName(rel) }
            item.author, item.finished = "", false
            if p then
                if type(p.title) == "string" and p.title ~= "" then item.title = p.title end
                if type(p.count) == "number" and p.count > 0 then
                    item.progress = math.min(1, p.index / p.count)
                    item.words = p.count
                end
                item.lastRead = p.lastRead
                if type(p.author) == "string" then item.author = p.author end
                if type(p.remainingMs) == "number" then item.remainingMs = p.remainingMs end
                -- progresso de antes da rodada 2 não tem "finished": chegou à última palavra, terminou
                if type(p.finished) == "boolean" then item.finished = p.finished
                else item.finished = item.progress ~= nil and p.index >= p.count end
                if type(p.chapters) == "number" then item.chapters = p.chapters end
                if type(p.pagesLabel) == "string" then item.pagesLabel = p.pagesLabel end
                if type(p.pageLabel) == "string" then item.pageLabel = p.pageLabel end
                if type(p.images) == "number" then item.images = p.images end
            end
            items[#items + 1] = item
        end
    end
    table.sort(items, function(a, b)
        if (a.lastRead or 0) ~= (b.lastRead or 0) then return (a.lastRead or 0) > (b.lastRead or 0) end
        local ta, tb = normalize.lower(a.title), normalize.lower(b.title)
        if ta ~= tb then return ta < tb end
        return a.rel < b.rel
    end)
    return items
end

-- Linhas da biblioteca: "Continuar" (o último livro, se ainda em leitura) e as seções Lendo (por leitura mais
-- recente), Novos (por título) e Terminados (por leitura mais recente). Seção vazia não aparece.
function M.sections(items, lastRel)
    local reading, new, done = {}, {}, {}
    for _, it in ipairs(items) do
        if it.finished then done[#done + 1] = it
        elseif it.progress then reading[#reading + 1] = it
        else new[#new + 1] = it end
    end
    local function byTitle(a, b)
        local ta, tb = normalize.lower(a.title), normalize.lower(b.title)
        if ta ~= tb then return ta < tb end
        return a.rel < b.rel
    end
    local function byRecent(a, b)
        if (a.lastRead or 0) ~= (b.lastRead or 0) then return (a.lastRead or 0) > (b.lastRead or 0) end
        return byTitle(a, b)
    end
    table.sort(reading, byRecent); table.sort(new, byTitle); table.sort(done, byRecent)
    local rows = {}
    for _, it in ipairs(reading) do
        if lastRel and it.rel == lastRel then rows[1] = { item = it, continue = true } break end
    end
    for _, s in ipairs({ { "Lendo", reading }, { "Novos", new }, { "Terminados", done } }) do
        if #s[2] > 0 then
            rows[#rows + 1] = { header = s[1] }
            for _, it in ipairs(s[2]) do rows[#rows + 1] = { item = it } end
        end
    end
    return rows
end

-- Item de um livro aberto pelo caminho (pelo ES): caminho limpo ("//" e "/./"), relativo à pasta de
-- livros quando estiver nela, para a chave de progresso ser a mesma da biblioteca.
function M.itemFor(path, booksDir, store)
    local function clean(p) return (p:gsub("/%./", "/"):gsub("/+", "/")) end
    path = clean(path)
    local prefix = clean(booksDir .. "/")
    local rel = path:sub(1, #prefix) == prefix and path:sub(#prefix + 1) or path
    return { path = path, rel = rel, key = store:key(rel, fsutil.size(path)), ext = loader.extension(path),
        title = normalize.baseName(path) }
end

return M
