-- Marcadores: cada marca é o início de uma frase. Ficam em dados/marcas/<chave>.txt (formato do store, uma linha
-- por marca: índice = "criada|texto") e são exportados a cada mudança em dados/marcas/<título>.txt, legível no PC.
local fsutil = require("fsutil")
local store = require("store")

local M = {}
M.MAX_WORDS = 60

local function dir(dataDir) return dataDir .. "/marcas" end

function M.load(dataDir, key)
    local list = {}
    if not dataDir then return list end
    local t = store.parse(fsutil.readAll(dir(dataDir) .. "/" .. key .. ".txt")) or {}
    for k, v in pairs(t) do
        local index = tonumber(k)
        local created, text = tostring(v):match("^(%d+)|(.*)$")
        if index and created then list[#list + 1] = { index = index, created = tonumber(created), text = text } end
    end
    table.sort(list, function(a, b) return a.index < b.index end)
    return list
end

-- Posição da marca da frase que começa em `index`, ou nil.
function M.find(list, index)
    for k, m in ipairs(list) do
        if m.index == index then return k end
    end
    return nil
end

-- Texto da frase que começa em `first` (até 60 palavras).
local function sentenceText(book, first)
    local n, last = book:count(), first
    while last < n and not book:endsSentence(last) and last - first + 1 < M.MAX_WORDS do last = last + 1 end
    local text = table.concat(book.words, " ", first, last)
    if last - first + 1 >= M.MAX_WORDS and not book:endsSentence(last) then text = text .. "…" end
    return text
end

-- Marca a frase da palavra i, ou desmarca se já estava marcada. Devolve true se marcou.
function M.toggle(list, book, i, now)
    local first = book:sentenceStart(i)
    local k = M.find(list, first)
    if k then
        table.remove(list, k)
        return false
    end
    local pos = #list + 1
    for j, m in ipairs(list) do
        if m.index > first then pos = j break end
    end
    table.insert(list, pos, { index = first, created = now, text = sentenceText(book, first) })
    return true
end

-- Nome de arquivo a partir do título: sem / \ : * ? " < > | nem controles, espaços simples, até 80 bytes.
local function fileName(title)
    local s = (title or ""):gsub("[%c/\\:%*%?\"<>|]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if #s > 80 then
        s = s:sub(1, 80)
        s = s:sub(1, require("utf8util").lastStart(s) - 1)
    end
    return s ~= "" and s or "Livro"
end

-- Grava a lista do livro `key` e o texto legível. info = { title, author, label = function(index) }.
function M.save(dataDir, key, list, info)
    if not dataDir then return false end
    local d = dir(dataDir)
    fsutil.mkdirp(d)
    local t = {}
    for _, m in ipairs(list) do t[tostring(m.index)] = string.format("%d|%s", m.created or 0, m.text or "") end
    local ok = fsutil.writeAtomic(d .. "/" .. key .. ".txt", store.serialize(t))
    local readable = d .. "/" .. fileName(info.title) .. ".txt"
    if #list == 0 then
        os.remove(readable)
        return ok
    end
    local out = { "Marcas — " .. (info.title or "") .. ((info.author or "") ~= "" and (" (" .. info.author .. ")") or ""), "" }
    for _, m in ipairs(list) do
        out[#out + 1] = info.label(m.index) .. " · " .. os.date("%d/%m/%Y %H:%M", m.created or 0)
        out[#out + 1] = m.text or ""
        out[#out + 1] = ""
    end
    fsutil.writeAtomic(readable, table.concat(out, "\n"))
    return ok
end

return M
