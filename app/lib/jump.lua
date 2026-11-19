-- Saltos do "Ir para": página pelo rótulo e porcentagem do livro.
local M = {}

-- Primeira palavra da página com rótulo n; sem ela, da primeira página (na ordem de leitura) com rótulo numérico
-- maior que n. nil se o livro não tem páginas ou nenhuma serve.
function M.page(book, n)
    local pages = book.pages or {}
    local label = tostring(n)
    for _, p in ipairs(pages) do
        if p.label == label then return p.first end
    end
    for _, p in ipairs(pages) do
        local v = tonumber(p.label)
        if v and v > n then return p.first end
    end
    return nil
end

-- Palavra ceil(p/100 × total), recuada para o início da frase.
function M.percent(book, p)
    local n = book:count()
    if n == 0 then return 1 end
    local i = math.max(1, math.min(n, math.ceil(p / 100 * n)))
    return book:sentenceStart(i)
end

-- Maior rótulo numérico de página (para o número de dígitos do "Ir para"), ou nil.
function M.lastPage(book)
    local best
    for _, p in ipairs(book.pages or {}) do
        local v = tonumber(p.label)
        if v and v == math.floor(v) and (not best or v > best) then best = v end
    end
    return best
end

return M
