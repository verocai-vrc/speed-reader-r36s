local dictionary = require("dictionary")

-- Converte os dicionários de exemplo uma vez para uma pasta temporária.
local dir = os.tmpname()
os.remove(dir)
os.execute("mkdir -p '" .. dir .. "'")
for _, lang in ipairs({ "pt", "en" }) do
    assert(os.execute("python3 tools/dicionario.py tests/fixtures/dict/mini-" .. lang .. ".df " .. lang .. " '"
        .. dir .. "' >/dev/null"))
end

local function heads(res)
    local t = {}
    for _, e in ipairs(res.entries) do t[#t + 1] = e.head end
    return table.concat(t, ",")
end

local pt = assert(dictionary.open(dir, "pt"))
local en = assert(dictionary.open(dir, "en"))

return {
    ["normaliza palavra do livro"] = function()
        T.eq(dictionary.normalize("«Casa»,"), "casa")
        T.eq(dictionary.normalize("Disse-lhe"), "disse-lhe")
        T.eq(dictionary.normalize("“ÁGUA!”"), "água")
        T.eq(dictionary.normalize("pa\194\173la\226\128\139vra"), "palavra") -- hífen suave e espaço de largura zero
        T.eq(dictionary.normalize("..."), nil)
        T.eq(dictionary.normalize(""), nil)
        T.eq(dictionary.fold("água-pé"), "agua-pe")
    end,
    ["acha por verbete e por forma"] = function()
        local r = pt:lookup("Correram,")
        T.eq(r.entries[1].head, "correr"); T.eq(r.key, "correram")
        T.ok(r.entries[1].text:find("^~ /koˈʁe%(ɾ%)/\n# Verbo\n1%. andar com rapidez"), r.entries[1].text)
        T.eq(heads(pt:lookup("foi")), "ser,ir") -- o verbete maior primeiro (Task 6)
    end,
    ["sem acento na segunda tentativa"] = function()
        T.eq(heads(pt:lookup("agua")), "água")
        T.eq(heads(pt:lookup("AGUA")), "água")
    end,
    ["hífen e 's"] = function()
        T.eq(heads(pt:lookup("correr-lhe")), "correr")
        T.eq(heads(pt:lookup("pé-de-moleque")), "pé-de-moleque") -- a palavra inteira antes da parte
        T.eq(heads(en:lookup("World's")), "world")
        T.eq(heads(en:lookup("world’s")), "world")
        T.eq(heads(pt:lookup("world's")), "") -- o 's é só do inglês
    end,
    ["remissão mostra o verbete alvo"] = function()
        T.eq(heads(pt:lookup("adjectivação")), "adjectivação,adjetivação")
        T.eq(heads(pt:lookup("adjetivação")), "adjetivação")
    end,
    ["sem resultado, vizinhas"] = function()
        local r = pt:lookup("zzz")
        T.eq(#r.entries, 0); T.eq(r.tried[1], "zzz")
        local near = table.concat(pt:neighbors("corre", 3), ",")
        T.ok(near:find("correr", 1, true), near)
        T.eq(#pt:neighbors("corre", 3), 3)
        T.eq(table.concat(pt:neighbors("aaa", 3), ","), "adjectivação,adjetivação,correr") -- nada antes: só depois
        T.ok(#pt:neighbors("zzzz", 3) >= 1)
    end,
    ["dicionário ausente ou quebrado"] = function()
        local empty = os.tmpname()
        os.remove(empty)
        os.execute("mkdir -p '" .. empty .. "'")
        local d, err = dictionary.open(empty, "pt")
        T.eq(d, nil); T.ok(err)
        -- índice cortado no meio de uma linha e .dat menor que o índice diz
        os.execute("cp '" .. dir .. "'/pt.* '" .. empty .. "'/")
        local f = io.open(empty .. "/pt.idx", "rb")
        local data = f:read("*a")
        f:close()
        f = io.open(empty .. "/pt.idx", "wb")
        f:write(data:sub(1, #data - 5))
        f:close()
        f = io.open(empty .. "/pt.dat", "wb")
        f:write("x")
        f:close()
        local broken = assert(dictionary.open(empty, "pt"))
        for _, w in ipairs({ "água", "correr", "zzz", "a", "ser" }) do
            local ok, res = pcall(function() return broken:lookup(w) end)
            T.ok(ok, res); T.eq(#res.entries, 0, w)
        end
        broken:close()
    end,
    ["idioma pelo texto"] = function()
        local function words(s)
            local t = {}
            for w in s:gmatch("%S+") do t[#t + 1] = w end
            return t
        end
        T.eq(dictionary.detect(words("The man and the dog went to the river, and it was cold."), 3000), "en")
        T.eq(dictionary.detect(words("O homem e o cão foram para o rio, que não era longe da casa."), 3000), "pt")
        T.eq(dictionary.detect({}, 3000), "pt")
        T.eq(dictionary.LABELS.en, "English"); T.eq(dictionary.LANGS[1], "pt")
    end,
    ["busca rápida"] = function()
        local t0 = os.clock()
        for k = 1, 1000 do pt:lookup(k % 2 == 0 and "correram" or "agua") end
        T.ok(os.clock() - t0 < 0.5, "1000 buscas em " .. (os.clock() - t0) .. " s")
    end,
}
