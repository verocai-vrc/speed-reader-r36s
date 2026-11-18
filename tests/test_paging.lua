local paging = require("paging")
local bookbuilder = require("bookbuilder")

-- `count` frases de 7 palavras: fins de frase nas palavras 7, 14, 21…
local function sevenWordBook(count)
    local b = bookbuilder.new()
    b:paragraph(string.rep("Um dois três quatro cinco seis setenta. ", count))
    return b:build({ title = "T" })
end

local function noPunctuationBook(n)
    local b = bookbuilder.new()
    b:paragraph(string.rep("palavra ", n))
    return b:build({ title = "T" })
end

-- `n` âncoras de id, uma a cada `gap` palavras, com rótulos 1..n.
local function ids(n, gap)
    local list = {}
    for k = 1, n do list[k] = { first = 1 + (k - 1) * gap, label = tostring(k), source = "id" } end
    return list
end

-- Grupos de ids que recomeçam em 1 (um por capítulo).
local function restartingIds(groups, gap)
    local list, pos = {}, 1
    for _, size in ipairs(groups) do
        for k = 1, size do
            list[#list + 1] = { first = pos, label = tostring(k), source = "id" }
            pos = pos + gap
        end
    end
    return list
end

return {
    ["virtual: 300 palavras cortadas no fim da frase"] = function()
        local pages = paging.virtual(sevenWordBook(100), 300, 150)
        T.eq(#pages, 3)
        T.eq(pages[1].first, 1); T.eq(pages[2].first, 302); T.eq(pages[3].first, 603)
        T.eq(pages[2].label, "2"); T.eq(pages[2].kind, "virtual")
    end,
    ["virtual: sem fim de frase na folga corta em 300"] = function()
        local pages = paging.virtual(noPunctuationBook(700), 300, 150)
        T.eq(pages[2].first, 301); T.eq(pages[3].first, 601)
    end,
    ["choose: lista e quebra na mesma posição viram uma página impressa"] = function()
        local p = paging.choose({ { first = 1, label = "1", source = "quebra" }, { first = 1, label = "1", source = "lista" },
            { first = 40, label = "2", source = "lista" }, { first = 90, label = "7", source = "id" } }, 1000)
        T.eq(#p, 2); T.eq(p[2].label, "2"); T.eq(p[1].kind, "impressa")
    end,
    ["choose: ids crescentes e espaçados viram páginas"] = function()
        local p = paging.choose(ids(12, 300), 12 * 300)
        T.eq(#p, 12); T.eq(p[12].label, "12"); T.eq(p[12].kind, "impressa")
    end,
    ["choose: ids que recomeçam a cada capítulo não são páginas"] = function()
        T.eq(#paging.choose(restartingIds({ 5, 5, 5 }, 300), 4500), 0)
    end,
    ["choose: ids de parágrafo (20 palavras) e menos de 10 ids não são páginas"] = function()
        T.eq(#paging.choose(ids(40, 20), 800), 0)
        T.eq(#paging.choose(ids(9, 300), 2700), 0)
    end,
    ["choose: escaneadas só quando não há marcas impressas"] = function()
        local p = paging.choose({ { first = 1, label = "1", source = "escaneada" },
            { first = 50, label = "2", source = "escaneada" } }, 100)
        T.eq(#p, 2); T.eq(p[2].kind, "escaneada")
    end,
    ["choose: posição repetida fica com o último rótulo e página fora do livro sai"] = function()
        local p = paging.choose({ { first = 1, label = "1", source = "quebra" }, { first = 1, label = "2", source = "quebra" },
            { first = 50, label = "3", source = "quebra" }, { first = 500, label = "4", source = "quebra" } }, 100)
        T.eq(#p, 2); T.eq(p[1].label, "2"); T.eq(p[2].label, "3")
    end,
    ["label: impressa e virtual"] = function()
        T.eq(paging.label({ label = "89", kind = "impressa" }), "p. 89")
        T.eq(paging.label({ label = "12", kind = "virtual" }), "~p. 12")
    end,
}
