-- Páginas do livro: escolha entre as marcas do EPUB (impressas ou escaneadas) e páginas virtuais.
local M = {}

M.VIRTUAL_SIZE, M.VIRTUAL_SLACK = 300, 150
M.MIN_ID_PAGES, M.MIN_INCREASING, M.MIN_WORDS_PER_ID_PAGE = 10, 0.8, 100

-- Páginas virtuais de `size` palavras, cortadas no fim da próxima frase dentro de `slack` palavras.
function M.virtual(book, size, slack)
    local n = #book.words
    if n == 0 then return {} end
    local pages = { { first = 1, label = "1", kind = "virtual" } }
    local start = 1
    while true do
        local t = start + size
        if t > n then break end
        local j, limit = t - 1, math.min(n, t - 1 + slack)
        while j < limit and not book:endsSentence(j) do j = j + 1 end
        local nextStart = book:endsSentence(j) and (j + 1) or t
        if nextStart > n then break end
        pages[#pages + 1] = { first = nextStart, label = tostring(#pages + 1), kind = "virtual" }
        start = nextStart
    end
    return pages
end

local function idsLookLikePages(list, wordCount)
    if #list < M.MIN_ID_PAGES or wordCount / #list < M.MIN_WORDS_PER_ID_PAGE then return false end
    -- "crescem na ordem de leitura": a maior parte dos rótulos é um novo máximo. Pares consecutivos não
    -- bastam: numeração que recomeça a cada capítulo sobe em quase todos os pares.
    local records, best = 0, -math.huge
    for _, p in ipairs(list) do
        local v = tonumber(p.label)
        if v and v > best then records, best = records + 1, v end
    end
    return records / #list >= M.MIN_INCREASING
end

-- Ordena por posição (estável) e deixa uma página por posição: a de rótulo mais tardio.
local function normalize(list, kind, wordCount)
    local items = {}
    for k, p in ipairs(list) do
        if p.first >= 1 and p.first <= wordCount then items[#items + 1] = { p = p, k = k } end
    end
    table.sort(items, function(a, b)
        if a.p.first ~= b.p.first then return a.p.first < b.p.first end
        return a.k < b.k
    end)
    local out = {}
    for _, it in ipairs(items) do
        local page = { first = it.p.first, label = it.p.label, kind = kind }
        if out[#out] and out[#out].first == page.first then out[#out] = page else out[#out + 1] = page end
    end
    return out
end

-- Escolhe as páginas entre as marcas do livro (spec 8.4): lista/quebra > ids > escaneadas.
function M.choose(pages, wordCount)
    local printed, ids, scanned = {}, {}, {}
    for _, p in ipairs(pages or {}) do
        if p.source == "lista" or p.source == "quebra" then printed[#printed + 1] = p
        elseif p.source == "id" then ids[#ids + 1] = p
        elseif p.source == "escaneada" then scanned[#scanned + 1] = p end
    end
    if #printed > 0 then return normalize(printed, "impressa", wordCount) end
    if #ids > 0 then
        local list = normalize(ids, "impressa", wordCount)
        if idsLookLikePages(list, wordCount) then return list end
        return {}
    end
    if #scanned > 0 then return normalize(scanned, "escaneada", wordCount) end
    return {}
end

function M.label(page)
    if page.kind == "virtual" then return "~p. " .. page.label end
    return "p. " .. page.label
end

return M
