local session = require("session")
local bookbuilder = require("bookbuilder")

local function cfg(wpm, extra)
    local c = { wpm = wpm or 300, longWordDelayMs = 200, complexWordDelayMs = 200, punctuationDelayMs = 200 }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end

local function make(paragraphs, chapters)
    local b = bookbuilder.new()
    for i, p in ipairs(paragraphs) do
        if chapters and chapters[i] then b:chapter(chapters[i]) end
        b:paragraph(p)
    end
    return b:build({ title = "t" })
end

-- Um parágrafo com uma página impressa começando em cada posição de `firsts`.
local function withPages(text, firsts)
    local b = bookbuilder.new()
    b:paragraph(text)
    local book = b:build({ title = "t" })
    book.pages = {}
    for k, f in ipairs(firsts) do book.pages[k] = { first = f, label = tostring(k), kind = "impressa" } end
    return book
end

-- Um parágrafo com uma imagem antes de cada posição de `ats` (#words + 1: depois da última palavra).
local function withImages(text, ats)
    local b = bookbuilder.new()
    b:paragraph(text)
    local book = b:build({ title = "t" })
    book.images = {}
    for k, at in ipairs(ats) do book.images[k] = { at = at, path = "img" .. k .. ".png", caption = "", credit = "" } end
    book:numberImages()
    return book
end

local pacing = require("pacing")

-- Duração que o Nano daria à palavra i do livro com o ppm dado.
local function nano(book, i, wpm)
    return pacing.wordDurationMs(book.words[i], book.words[i + 1], cfg(wpm))
end

return {
    ["ajustes novos desligados: duração idêntica à do Nano"] = function()
        local book = make({ "Uma frase, com pausa. Outra palavra extraordinariamente longa!", "E o fim." })
        local s = session.new(book, cfg(300, { pageDelayMs = 0, softStart = false, chapterCard = false }), 1)
        for i = 1, book:count() do
            s:seek(i)
            T.eq(s:duration(), nano(book, i, 300), "palavra " .. i)
        end
    end,
    ["início suave: começa em 80% do ppm e chega a 100% em 5 s"] = function()
        local book = make({ string.rep("palavra ", 400) })
        local s = session.new(book, cfg(300, { softStart = true }), 1)
        s:play(0)
        T.eq(s:duration(), nano(book, 1, 240))
        for t = 0, 6000, 10 do s:update(t) end
        T.eq(s:duration(), nano(book, s:index(), 300))
        s:pause(6000); s:play(10000)
        T.eq(s:duration(), nano(book, s:index(), 240), "recomeça suave depois da pausa")
    end,
    ["cartão de capítulo: 1500 ms ao avançar para o capítulo seguinte"] = function()
        local book = make({ "a b", "c d" }, { "Um", "Dois" })
        local s = session.new(book, cfg(300, { chapterCard = true }), 1)
        s:play(0); s:update(200); s:update(400)
        T.eq(s:index(), 3)
        T.eq(s:duration(), 200 + session.CARD_MS)
        T.eq(s:cardChapter(400), 2)
        T.eq(s:cardChapter(1899), 2)
        T.eq(s:cardChapter(1900), nil)
        s:update(2099); T.eq(s:index(), 3)
        s:update(2100); T.eq(s:index(), 4)
    end,
    ["cartão de capítulo: saltos e o primeiro capítulo não mostram"] = function()
        local book = make({ "a b", "c d" }, { "Um", "Dois" })
        local s = session.new(book, cfg(300, { chapterCard = true }), 1)
        T.eq(s:cardChapter(0), nil)
        s:chapter(1)
        T.eq(s:index(), 3)
        T.eq(s:cardChapter(0), nil)
        T.eq(s:duration(), 200)
    end,
    ["pausar no fim do capítulo: para na 1ª palavra com o cartão"] = function()
        local book = make({ "a b", "c d" }, { "Um", "Dois" })
        local s = session.new(book, cfg(300, { chapterCard = true, chapterPause = true }), 1)
        s:play(0); s:update(200); s:update(400)
        T.eq(s:index(), 3)
        T.ok(not s:playing())
        T.ok(s:pausedAtChapter())
        T.eq(s:cardChapter(5000), 2)
        s:play(5000)
        T.ok(not s:pausedAtChapter())
        T.eq(s:duration(), 200)
        s:update(5200); T.eq(s:index(), 4)
    end,
    ["repetir devagar: volta ao início da frase e lê a 75% só nela"] = function()
        local book = make({ "Uma frase aqui. Outra frase ali. Mais uma." })
        local s = session.new(book, cfg(300), 5)
        s:replaySlow(0)
        T.eq(s:index(), 4)
        T.ok(s:playing()); T.ok(s:isSlow())
        T.eq(s:duration(), nano(book, 4, 225))
        local t = 0
        while s:index() < 7 and t < 10000 do t = t + 10; s:update(t) end
        T.eq(s:index(), 7)
        T.ok(not s:isSlow()); T.ok(s:playing())
        T.eq(s:duration(), nano(book, 7, 300))
        T.eq(s.cfg.wpm, 300)
    end,
    ["repetir devagar no início da frase volta à anterior"] = function()
        local book = make({ "Uma frase aqui. Outra frase ali. Mais uma." })
        local s = session.new(book, cfg(300), 4)
        s:replaySlow(0)
        T.eq(s:index(), 1)
    end,
    ["pausa no fim do parágrafo"] = function()
        local book = make({ "a b. c d.", "e f" })
        local s = session.new(book, cfg(300), 1)
        s:play(0)
        s:requestPause(0, "paragrafo")
        for t = 0, 5000, 10 do s:update(t) end
        T.eq(s:index(), 4)
        T.ok(not s:playing())
    end,
    ["contexto: play depois de 2 min parado volta ao início da frase"] = function()
        local book = make({ "Uma frase aqui. Outra frase ali." })
        local s = session.new(book, cfg(300, { resumeContext = true }), 5)
        s:play(0)
        T.eq(s:index(), 4, "a primeira leitura da sessão também volta")
        s:seek(5); s:pause(100)
        s:play(100 + 60000)
        T.eq(s:index(), 5, "1 min parado não volta")
        s:pause(60200)
        s:play(60200 + session.RESUME_CONTEXT_MS)
        T.eq(s:index(), 4)
    end,
    ["contexto ligado não atrasa a primeira palavra"] = function()
        local book = make({ "casa casa casa casa" })
        local s = session.new(book, cfg(300, { resumeContext = true }), 1)
        s:play(0); s:update(200)
        T.eq(s:index(), 2)
    end,
    ["contexto desligado não volta"] = function()
        local book = make({ "Uma frase aqui. Outra frase ali." })
        local s = session.new(book, cfg(300), 5)
        s:play(0); s:pause(0)
        s:play(10 * 60000)
        T.eq(s:index(), 5)
    end,
    ["contadores de leitura: tempo lendo e palavras avançadas"] = function()
        local book = make({ string.rep("casa ", 50) })            -- 200 ms cada
        local s = session.new(book, cfg(300), 1)
        s:play(0)
        for t = 0, 1000, 100 do s:update(t) end
        local ms, words = s:takeReadingStats()
        T.eq(ms, 1000); T.eq(words, 5)
        ms, words = s:takeReadingStats()
        T.eq(ms, 0); T.eq(words, 0)
        s:pause(1000)
        s:update(5000)
        s:play(9000); s:update(9100)
        ms = s:takeReadingStats()
        T.eq(ms, 100, "tempo parado não conta")
    end,
    ["página: a pausa entra só na virada, ao avançar"] = function()
        local book = withPages("a b c d", { 1, 3 })      -- páginas começam nas palavras 1 e 3
        local s = session.new(book, cfg(300, { pageDelayMs = 300 }), 1)
        s:play(0); s:update(200); T.eq(s:index(), 2)
        s:update(699); T.eq(s:index(), 2)                 -- 200 + 300
        s:update(700); T.eq(s:index(), 3)
        local page, at = s:lastPageTurn(); T.eq(page.label, "2"); T.eq(at, 700)
    end,
    ["página: desligada não pausa nem avisa; salto não avisa"] = function()
        local s = session.new(withPages("a b c d", { 1, 3 }), cfg(300, { pageDelayMs = 0 }), 1)
        s:play(0); s:update(200); s:update(400); T.eq(s:index(), 3); T.eq(s:lastPageTurn(), nil)
        local s2 = session.new(withPages("a b c d", { 1, 3 }), cfg(300, { pageDelayMs = 300 }), 1)
        s2:seek(3); T.eq(s2:lastPageTurn(), nil)
    end,
    ["imagem no começo da página: sem pausa de página antes, aviso depois"] = function()
        local book = withPages("a b c d", { 1, 3 })
        book.images = { { at = 3, path = "i.png", caption = "", credit = "" } }
        book:numberImages()
        local s = session.new(book, cfg(300, { pageDelayMs = 300, showImages = true }), 1)
        s:play(0); s:update(200); T.eq(s:index(), 2)
        s:update(400); T.eq(s:takeImageStop(), 3) -- a imagem já é a pausa: sem os 300 ms antes dela
        s:continueAfterImages(3, 1000)
        local page, at = s:lastPageTurn(); T.eq(page and page.label, "2"); T.eq(at, 1000)
    end,
    ["imagem: para depois da palavra anterior e continua dela"] = function()
        local s = session.new(withImages("a b c d", { 3 }), cfg(300, { showImages = true }), 1)
        s:play(0); s:update(200); s:update(400)
        T.eq(s:index(), 2); T.ok(not s:playing()); T.eq(s:takeImageStop(), 3); T.eq(s:takeImageStop(), nil)
        s:continueAfterImages(3, 500); T.eq(s:index(), 3); T.ok(s:playing())
    end,
    ["imagem: desligada não para; imagem no fim e no começo"] = function()
        local off = session.new(withImages("a b c", { 3 }), cfg(300, { showImages = false }), 1)
        off:play(0); off:update(200); off:update(400); T.eq(off:index(), 3)
        local fim = session.new(withImages("a b", { 3 }), cfg(300, { showImages = true }), 1)
        fim:play(0); fim:update(200); fim:update(400)
        T.eq(fim:takeImageStop(), 3); T.ok(not fim:atEnd())
        fim:continueAfterImages(3, 500); T.ok(fim:atEnd())
        local ini = session.new(withImages("a b", { 1 }), cfg(300, { showImages = true }), 1)
        ini:play(0); T.ok(not ini:playing()); T.eq(ini:takeImageStop(), 1)
        ini:continueAfterImages(1, 10); T.ok(ini:playing()); T.eq(ini:takeImageStop(), nil)
    end,
    ["TXT: páginas virtuais também pausam"] = function() -- Review Focus 5
        local book = require("formats.txt").parse(string.rep("Uma frase com exatamente sete palavras aqui. ", 100), "x.txt")
        book:ensureVirtualPages()
        T.eq(#book.pages, 3); T.eq(#book.images, 0); T.eq(book.pages[2].first, 302)
        local s = session.new(book, cfg(300, { pageDelayMs = 300 }), 301)
        T.eq(s:duration(), require("pacing").wordDurationMs(book.words[301], book.words[302], s.cfg) + 300)
    end,
    ["avança no ritmo do Nano"] = function()
        local s = session.new(make({ "a b c" }), cfg(), 1)
        s:play(0)
        T.ok(s:playing())
        T.eq(s:update(199), false)
        T.eq(s:index(), 1)
        T.eq(s:update(200), true)
        T.eq(s:index(), 2)
        T.eq(s:word(), "b")
        s:update(400)
        T.eq(s:index(), 3)
    end,
    ["salto de relógio avança no máximo 4 palavras e realinha"] = function()
        local s = session.new(make({ "a b c d e f g h i j k l" }), cfg(), 1)
        s:play(0)
        s:update(10000)
        T.eq(s:index(), 5)
        s:update(10199)
        T.eq(s:index(), 5)
        s:update(10200)
        T.eq(s:index(), 6)
    end,
    ["fim do livro pausa"] = function()
        local s = session.new(make({ "a b" }), cfg(), 1)
        s:play(0)
        s:update(200)
        T.eq(s:index(), 2)
        T.ok(s:playing())
        s:update(400)
        T.ok(not s:playing())
        T.eq(s:index(), 2)
        T.ok(s:atEnd())
        s:play(500) -- recomeçar no fim volta ao início
        T.eq(s:index(), 1)
    end,
    ["pausa e retomada não pulam palavras"] = function()
        local s = session.new(make({ "a b c" }), cfg(), 1)
        s:play(0)
        s:pause(150)
        s:update(5000)
        T.eq(s:index(), 1)
        s:toggle(6000)
        s:update(6199)
        T.eq(s:index(), 1)
        s:update(6200)
        T.eq(s:index(), 2)
    end,
    ["navegação por parágrafo, frase e capítulo"] = function()
        local book = make({ "Um dois. Três.", "Quatro cinco.", "Seis sete." }, { "A", nil, "B" })
        local s = session.new(book, cfg(), 2)
        T.ok(s:paragraph(1))
        T.eq(s:index(), 4)
        T.ok(s:paragraph(-1))
        T.eq(s:index(), 1)
        T.ok(not s:paragraph(-1))
        s:seek(2)
        s:sentence(1)
        T.eq(s:index(), 3)
        s:sentence(-1)
        T.eq(s:index(), 1)
        T.ok(s:chapter(1))
        T.eq(s:index(), 6)
        T.ok(not s:chapter(1))
        T.ok(s:chapter(-1))
        T.eq(s:index(), 1)
        s:seek(999)
        T.eq(s:index(), 7)
        s:seek(-5)
        T.eq(s:index(), 1)
    end,
    ["velocidade, progresso e tempo restante"] = function()
        local s = session.new(make({ "a b c d e f g h i j k" }), cfg(300), 1)
        T.eq(s:remainingMs(), 2000)
        T.eq(s:progress(), 1 / 11)
        s:adjustWpm(1)
        T.eq(s.cfg.wpm, 325)
        T.ok(s:dirty())
        s:seek(11)
        T.eq(s:progress(), 1)
        T.eq(s:remainingMs(), 0)
    end,
    ["seekExact: a palavra escolhida não volta ao começo da frase ao ler"] = function()
        local book = make({ "Uma frase longa aqui. Outra frase bem longa aqui." })
        local s = session.new(book, cfg(300, { resumeContext = true }), 1)
        s:seekExact(7)
        s:play(500000)
        T.eq(s:index(), 7)
        s:pause(500100)
        s:seek(7) -- posição comum: a retomada volta ao começo da frase
        s:play(900000)
        T.eq(s:index(), 5)
    end,
    ["sessão: progresso dentro do capítulo"] = function()
        local book = make({ "a b c d e f g h i j", "k l m n o p q r s t" }, { "A", "B" })
        local s = session.new(book, cfg(), 1)
        s:seek(16)
        T.eq(s:chapterProgress(), (16 - 11 + 1) / 10)
        s:seek(10)
        T.eq(s:chapterProgress(), 1)
        local plain = session.new(make({ "a b c d e" }), cfg(), 1)
        plain:seek(2)
        T.eq(plain:chapterProgress(), plain:progress())
        -- palavras antes do primeiro capítulo contam como um trecho próprio
        local b = bookbuilder.new()
        b:paragraph("a b c d")
        b:chapter("Um")
        b:paragraph("e f g h")
        local pre = session.new(b:build({ title = "t" }), cfg(), 1)
        pre:seek(2)
        T.eq(pre:chapterProgress(), 2 / 4)
    end,
    ["shouldSave: pausado, a cada 10 s e ao trocar de capítulo"] = function()
        local book = make({ "a b c d e f g h i j", "k l m n o p q r s t" }, { "A", "B" })
        local s = session.new(book, cfg(), 1)
        T.ok(not s:shouldSave(0))
        s:play(0)
        s:update(200)
        T.ok(s:dirty())
        T.ok(not s:shouldSave(200))
        s:saved(200)
        s:update(400)
        T.ok(not s:shouldSave(9000))
        T.ok(s:shouldSave(10200))
        s:saved(10200)
        s:seek(11)
        T.ok(s:shouldSave(10300))
        s:saved(10300)
        s:seek(12)
        s:pause(10400)
        T.ok(s:shouldSave(10400))
    end,
    ["pedido de pausa espera o fim da frase"] = function()
        local s = session.new(make({ "Uma frase longa aqui. Outra frase." }), cfg(), 1)
        s:play(0)
        local t = 0
        while s:index() < 2 do t = t + 10; s:update(t) end
        s:requestPause(t, "frase")
        T.ok(s:playing(), "não devia pausar no meio da frase")
        T.ok(s:pausePending())
        for _ = 1, 400 do t = t + 10; s:update(t) end
        T.ok(not s:playing(), "devia pausar no fim da frase")
        T.ok(not s:pausePending())
        T.eq(s:word(), "aqui.")
    end,
    ["segundo pedido de pausa pausa na hora"] = function()
        local s = session.new(make({ "Uma frase longa aqui. Outra frase." }), cfg(), 1)
        s:play(0)
        s:requestPause(10, "frase")
        s:requestPause(20, "frase")
        T.ok(not s:playing())
        T.eq(s:index(), 1)
    end,
    ["pausa imediata"] = function()
        local s = session.new(make({ "Uma frase longa aqui." }), cfg(), 1)
        s:play(0)
        s:requestPause(10, "imediata")
        T.ok(not s:playing())
        T.ok(not s:pausePending())
    end,
    ["pedido de pausa no fim do livro pausa"] = function()
        local s = session.new(make({ "a b c" }), cfg(), 1)
        s:play(0)
        s:requestPause(0, "frase")
        for t = 10, 3000, 10 do s:update(t) end
        T.ok(not s:playing())
    end,
    ["tempo que falta no capítulo"] = function()
        local s = session.new(make({ "a b c d", "e f g h" }, { "Um", "Dois" }), cfg(300), 2)
        T.eq(s:chapterRemainingMs(), 2 * 200)
        s:seek(6)
        T.eq(s:chapterRemainingMs(), 2 * 200)
    end,
    ["sessão: fração da palavra atual já mostrada"] = function()
        local s = session.new(make({ "casa casa" }), cfg(300), 1)
        T.eq(s:wordFraction(0), 0)
        s:play(1000)
        local d = s:duration()
        T.eq(s:wordFraction(1000), 0)
        T.eq(s:wordFraction(1000 + d / 2), 0.5)
        T.eq(s:wordFraction(1000 + d * 3), 1)
    end,
}
