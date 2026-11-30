-- Palavras consultadas no dicionário, por livro: dados/palavras/<chave>.txt (formato do store) e o texto legível
-- dados/palavras/<título>.txt, com "verbete — 1ª acepção — p. 89" por linha. A mais recente fica no topo.
local fsutil = require("fsutil")
local store = require("store")

local M = {}

local function dir(dataDir) return dataDir .. "/palavras" end

-- Campos gravados, separados por tabulação (o store escapa a tabulação nos valores).
local FIELDS = { "lang", "head", "word", "index", "time", "count", "sense" }
local NUMBERS = { index = true, time = true, count = true }

local function sortByTime(list)
    table.sort(list, function(a, b) return (a.time or 0) > (b.time or 0) end)
end

function M.load(dataDir, key)
    local list = {}
    if not dataDir then return list end
    local t = store.parse(fsutil.readAll(dir(dataDir) .. "/" .. key .. ".txt")) or {}
    for _, v in pairs(t) do
        local parts = {}
        for field in (tostring(v) .. "\t"):gmatch("([^\t]*)\t") do parts[#parts + 1] = field end
        local item = {}
        for k, name in ipairs(FIELDS) do
            local value = parts[k]
            if NUMBERS[name] then value = tonumber(value) end
            if value == "" then value = nil end
            item[name] = value
        end
        if item.head and item.lang then
            item.count = item.count or 1
            list[#list + 1] = item
        end
    end
    sortByTime(list)
    return list
end

-- Primeira acepção ("1. ...") do texto de um verbete, sem o número.
function M.firstSense(text)
    return (text or ""):match("\n?%s*1%. ([^\n]+)")
end

-- Acrescenta a palavra, ou atualiza a que tem o mesmo verbete e idioma (soma uma consulta). Devolve o item.
function M.add(list, entry)
    for _, item in ipairs(list) do
        if item.head == entry.head and item.lang == entry.lang then
            item.word, item.index, item.time = entry.word, entry.index, entry.time
            item.sense = entry.sense or item.sense
            item.count = (item.count or 1) + 1
            sortByTime(list)
            return item
        end
    end
    local item = { head = entry.head, word = entry.word, lang = entry.lang, index = entry.index, time = entry.time,
        sense = entry.sense, count = 1 }
    list[#list + 1] = item
    sortByTime(list)
    return item
end

function M.remove(list, k)
    table.remove(list, k)
end

-- Nome de arquivo a partir do título (o mesmo critério das marcas).
local function fileName(title)
    local s = (title or ""):gsub("[%c/\\:%*%?\"<>|]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if #s > 80 then
        s = s:sub(1, 80)
        s = s:sub(1, require("utf8util").lastStart(s) - 1)
    end
    return s ~= "" and s or "Livro"
end

local function oneLine(s) return ((s or ""):gsub("[\t\r\n]+", " ")) end

-- Grava a lista do livro `key` e o texto legível. info = { title, author, label = function(index) }.
function M.save(dataDir, key, list, info)
    if not dataDir then return false end
    local d = dir(dataDir)
    fsutil.mkdirp(d)
    local t = {}
    for k, item in ipairs(list) do
        local parts = {}
        for j, name in ipairs(FIELDS) do parts[j] = oneLine(item[name] ~= nil and tostring(item[name]) or "") end
        t[tostring(k)] = table.concat(parts, "\t")
    end
    local ok = fsutil.writeAtomic(d .. "/" .. key .. ".txt", store.serialize(t))
    local readable = d .. "/" .. fileName(info.title) .. ".txt"
    if #list == 0 then
        os.remove(readable)
        return ok
    end
    local out = { "Palavras — " .. (info.title or "") .. ((info.author or "") ~= "" and (" (" .. info.author .. ")") or ""),
        "" }
    for _, item in ipairs(list) do
        local head = item.head
        if item.word and item.word ~= "" and require("dictionary").normalize(item.word) ~= item.head then
            head = head .. " (" .. item.word .. ")"
        end
        local parts = { head }
        if item.sense then parts[#parts + 1] = oneLine(item.sense) end
        if item.index then parts[#parts + 1] = info.label(item.index) end
        out[#out + 1] = table.concat(parts, " — ")
    end
    fsutil.writeAtomic(readable, table.concat(out, "\n") .. "\n")
    return ok
end

return M
