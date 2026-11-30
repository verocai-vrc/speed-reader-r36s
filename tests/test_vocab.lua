local vocab = require("vocab")
local fsutil = require("fsutil")

local function tmpDir()
    local d = os.tmpname()
    os.remove(d)
    fsutil.mkdirp(d)
    return d
end

local INFO = { title = "Musashi: Livro 1", author = "Eiji Yoshikawa", label = function(i) return "p. " .. i end }

return {
    ["palavras: consultar de novo atualiza sem repetir"] = function()
        local list = {}
        vocab.add(list, { head = "correr", word = "correram", lang = "pt", index = 10, time = 100, sense = "andar" })
        vocab.add(list, { head = "água", word = "água", lang = "pt", index = 20, time = 200, sense = "líquido" })
        local item = vocab.add(list, { head = "correr", word = "corria", lang = "pt", index = 30, time = 300,
            sense = "andar" })
        T.eq(#list, 2); T.eq(item.count, 2); T.eq(item.word, "corria"); T.eq(item.index, 30); T.eq(item.time, 300)
        T.eq(list[1].head, "correr") -- a mais recente primeiro
        vocab.add(list, { head = "correr", word = "correr", lang = "en", index = 5, time = 400 })
        T.eq(#list, 3) -- outro idioma, outro item
        T.eq(vocab.firstSense("~ /x/\n# Verbo\n1. andar com rapidez\n   a. sub\n2. outra"), "andar com rapidez")
        T.eq(vocab.firstSense("# Nada"), nil)
    end,
    ["palavras: grava, relê e exporta texto"] = function()
        local dir = tmpDir()
        local list = {}
        vocab.add(list, { head = "correr", word = "correram", lang = "pt", index = 89, time = 100,
            sense = "andar com rapidez" })
        vocab.add(list, { head = "run", word = "ran", lang = "en", index = 12, time = 200, sense = "To move | fast\tnow" })
        T.ok(vocab.save(dir, "k1", list, INFO))
        local again = vocab.load(dir, "k1")
        T.eq(#again, 2); T.eq(again[1].head, "run"); T.eq(again[1].sense, "To move | fast now"); T.eq(again[2].index, 89) -- tabulação vira espaço
        T.eq(again[2].word, "correram"); T.eq(again[2].lang, "pt"); T.eq(again[2].count, 1)
        local text = fsutil.readAll(dir .. "/palavras/Musashi Livro 1.txt")
        T.ok(text, "sem o texto exportado")
        T.ok(text:find("Palavras — Musashi: Livro 1 (Eiji Yoshikawa)", 1, true), text)
        T.ok(text:find("\ncorrer (correram) — andar com rapidez — p. 89\n", 1, true), text)
        T.ok(text:find("\nrun (ran) — To move | fast now — p. 12\n", 1, true), text)
        T.eq(#vocab.load(dir, "outro"), 0)
        T.eq(#vocab.load(nil, "k1"), 0)
    end,
    ["palavras: apagar"] = function()
        local dir = tmpDir()
        local list = {}
        vocab.add(list, { head = "a", word = "a", lang = "pt", index = 1, time = 1 })
        vocab.add(list, { head = "b", word = "b", lang = "pt", index = 2, time = 2 })
        vocab.remove(list, 1)
        T.eq(#list, 1); T.eq(list[1].head, "a")
        vocab.save(dir, "k", list, INFO)
        T.eq(#vocab.load(dir, "k"), 1)
        vocab.remove(list, 1)
        vocab.save(dir, "k", list, INFO)
        T.eq(#vocab.load(dir, "k"), 0)
        T.eq(fsutil.readAll(dir .. "/palavras/Musashi Livro 1.txt"), nil) -- lista vazia: sem o texto
    end,
}
