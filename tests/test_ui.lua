-- Telas sem o LÖVE: um "love" mínimo mede texto com 10 px por byte.
package.path = "app/ui/?.lua;" .. package.path
local fakeFont = {
    getWidth = function(_, s) return #s * 10 end, getHeight = function() return 20 end,
    setFallbacks = function() end, getWrap = function(_, s) return 0, { s } end,
}
_G.love = _G.love or {
    graphics = { newFont = function() return fakeFont end },
    filesystem = { getInfo = function() return nil end },
}
local bookbuilder = require("bookbuilder")
local session = require("session")
local store = require("store")

-- Livro de `paragraph` (por omissão, dois parágrafos de 6 e 4 palavras) com a leitura na palavra 4.
local function reader(paragraph)
    local b = bookbuilder.new()
    if paragraph then
        b:paragraph(paragraph)
    else
        b:paragraph("Primeira frase aqui. Segunda frase também.")
        b:paragraph("Outro parágrafo com palavras.")
    end
    local book = b:build({ title = "T" })
    local cfg = {}
    for k, v in pairs(store.DEFAULT_CONFIG) do cfg[k] = v end
    return { book = book, session = session.new(book, cfg, 4) }, cfg
end

-- Tela de leitura do livro `book`; anota as telas empurradas e o progresso gravado.
local function readerFor(book, progress, overrides)
    local cfg = {}
    for k, v in pairs(store.DEFAULT_CONFIG) do cfg[k] = v end
    for k, v in pairs(overrides or {}) do cfg[k] = v end
    local pushed, saved = {}, {}
    local r = require("reader_screen").new({ path = "x.epub", rel = "x.epub", key = "k", title = "X" }, book)
    r.ctx = { cfg = cfg, now = function() return 0 end, theme = function() return {} end, store = {
        loadProgress = function() return progress end,
        saveProgress = function(_, _, p) saved[#saved + 1] = p end,
        saveConfig = function() end,
    } }
    r.app = { push = function(_, scr) pushed[#pushed + 1] = scr end, pop = function() end }
    r:enter()
    return r, pushed, saved
end

-- Leitor de "a b c d" com uma imagem antes da palavra `at`.
local function readerWithImageAt(at)
    local b = bookbuilder.new()
    b:paragraph("a b c d")
    local book = b:build({ title = "T" })
    book.images = { { at = at, path = "OEBPS/f.png", caption = "", credit = "" } }
    book:numberImages()
    return readerFor(book)
end

-- Um parágrafo de `n` palavras de 4 letras ("w001 w002 ...").
local function fourLetterWords(n)
    local w = {}
    for k = 1, n do w[k] = string.format("w%03d", k % 1000) end
    return table.concat(w, " ")
end

-- Visão de página aberta sobre o leitor `r`.
local function pageFor(r, cfg)
    local s = require("page_screen").new(r)
    s.app = { pop = function() end, push = function() end }
    s.ctx = { cfg = cfg, now = function() return 5000 end }
    s:enter()
    return s
end

-- Dicionários de exemplo (tests/fixtures/dict) convertidos uma vez.
local fixtureDicts
local function dicts()
    if not fixtureDicts then
        local dir = os.tmpname()
        os.remove(dir)
        os.execute("mkdir -p '" .. dir .. "'")
        for _, lang in ipairs({ "pt", "en" }) do
            assert(os.execute("python3 tools/dicionario.py tests/fixtures/dict/mini-" .. lang .. ".df " .. lang
                .. " '" .. dir .. "' >/dev/null"))
        end
        local cache = {}
        fixtureDicts = { get = function(lang)
            if cache[lang] == nil then cache[lang] = require("dictionary").open(dir, lang) or false end
            return cache[lang] or nil
        end }
    end
    return fixtureDicts
end

-- Painel Consultar aberto com `opts`; `dictionaries` padrão: os de exemplo.
local function lookupFor(opts, onPop, dictionaries)
    local s = require("lookup_screen").new(opts)
    s.app = { pop = onPop or function() end }
    s.ctx = { cfg = store.DEFAULT_CONFIG, dictionaries = dictionaries or dicts(), now = function() return 0 end }
    s:enter()
    return s
end

local function sentences()
    local b = bookbuilder.new()
    b:paragraph("Um dois. Três quatro. Cinco seis. Sete oito.")
    return b:build({ title = "T" })
end

local function fakeSession(turn)
    return { lastPageTurn = function() return turn.page, turn.at end }
end

local function row(label)
    for _, r in ipairs(require("settings_screen").ROWS) do if r.label == label then return r end end
end

return {
    ["ajustes: toda chave da configuração está em alguma aba"] = function()
        local Settings = require("settings_screen")
        local used = {}
        for _, tab in ipairs(Settings.TABS) do
            for _, r in ipairs(tab.rows) do if r.key then used[r.key] = true end end
        end
        for k in pairs(store.DEFAULT_CONFIG) do
            if k ~= "wpm" and k ~= "lastBook" then T.ok(used[k], "sem linha: " .. k) end
        end
        T.eq(Settings.TABS[1].name, "Leitura"); T.eq(Settings.TABS[4].name, "Sistema")
    end,
    ["ajustes: L1/R1 trocam de aba e Botões abre o mapa"] = function()
        local Settings = require("settings_screen")
        local s = Settings.new()
        local pushed = {}
        local cfg = {}
        for k, v in pairs(store.DEFAULT_CONFIG) do cfg[k] = v end
        s.ctx = { cfg = cfg, now = function() return 0 end, store = { saveConfig = function() end } }
        s.app = { push = function(_, scr) pushed[#pushed + 1] = scr end, pop = function() end }
        s:enter()
        T.eq(s.tab, 1)
        s:button("r1"); T.eq(s.tab, 2); s:button("l1"); s:button("l1"); T.eq(s.tab, 4)
        T.eq(s:rows()[s.selected].label, "Botões")
        s:button("a"); T.ok(pushed[1] and pushed[1].isControls)
    end,
    ["ajustes: prévia do Ritmo lê a frase e recomeça"] = function()
        local Settings = require("settings_screen")
        local s = Settings.new()
        local cfg = {}
        for k, v in pairs(store.DEFAULT_CONFIG) do cfg[k] = v end
        s.ctx = { cfg = cfg, now = function() return 0 end, store = { saveConfig = function() end } }
        s.app = {}
        s:enter(); s:button("r1")
        s:update(0)
        T.eq(s.preview:word(), "Ele")
        local t = 0
        local seen = {}
        while t < 20000 do t = t + 50; s:update(t); seen[s.preview:word()] = true end
        T.ok(seen["inacreditável!"]); T.ok(seen["frente."])
        T.ok(s.preview:playing() or s.preview:atEnd())
    end,
    ["ajustes: dormir mostra os minutos do sistema; desligar só com RTC"] = function()
        local Settings = require("settings_screen")
        local cfg = {}
        for k, v in pairs(store.DEFAULT_CONFIG) do cfg[k] = v end
        local function sistema(rtc)
            local s = Settings.new()
            s.ctx = { cfg = cfg, now = function() return 0 end, store = { saveConfig = function() end },
                power = { hasRtc = function() return rtc end, systemMinutes = function() return 5 end } }
            s.app = {}
            s:enter(); s:button("l1")
            T.eq(Settings.TABS[s.tab].name, "Sistema")
            local rows = {}
            for _, r in ipairs(s:rows()) do rows[r.label] = r end
            return rows, s
        end
        local rows = sistema(false)
        T.ok(rows["Dormir quando largado"]); T.eq(rows["Desligar se dormir mais de"], nil)
        local s
        rows, s = sistema(true)
        local off, sleep = rows["Desligar se dormir mais de"], rows["Dormir quando largado"]
        T.ok(off); T.eq(off.value(cfg, s.ctx), "12 h")
        off.change(cfg, 1); T.eq(off.value(cfg, s.ctx), "24 h"); off.change(cfg, 1); T.eq(cfg.poweroffAfterH, 0)
        T.eq(off.value(cfg, s.ctx), "Nunca")
        T.eq(sleep.value(cfg, s.ctx), "Igual ao sistema (5 min)")
        sleep.change(cfg, 1); T.eq(cfg.sleepAfter, "5"); T.eq(sleep.value(cfg, s.ctx), "5 min")
        sleep.change(cfg, -1); sleep.change(cfg, -1); T.eq(sleep.value(cfg, s.ctx), "Nunca")
    end,
    ["ajustes: Ao ligar o console chama o gancho"] = function()
        local Settings = require("settings_screen")
        local cfg = {}
        for k, v in pairs(store.DEFAULT_CONFIG) do cfg[k] = v end
        T.eq(cfg.bootMode, "es")
        local calls, answer = {}, { true, "Ao ligar, o leitor abre no último livro" }
        local s = Settings.new()
        s.ctx = { cfg = cfg, now = function() return 0 end, store = { saveConfig = function() end },
            boothook = { apply = function(m) calls[#calls + 1] = m; return answer[1], answer[2] end } }
        s.app = {}
        s:enter(); s:button("l1")
        for _ = 1, 20 do
            if s:rows()[s.selected].label == "Ao ligar o console" then break end
            s:button("down")
        end
        local r = s:rows()[s.selected]
        T.eq(r.value(cfg, s.ctx), "EmulationStation")
        s:button("right")
        T.eq(calls[1], "livro"); T.eq(cfg.bootMode, "livro"); T.eq(r.value(cfg, s.ctx), "Leitor: último livro")
        T.eq(s.toast.text, "Ao ligar, o leitor abre no último livro")
        -- o gancho falhou: o ajuste volta ao que era e o aviso diz por quê
        answer = { false, "Nada foi alterado." }
        s:button("right")
        T.eq(calls[2], "biblioteca"); T.eq(cfg.bootMode, "livro"); T.eq(s.toast.text, "Nada foi alterado.")
    end,
    ["ajustes: Data e hora e Diagnóstico abrem as telas"] = function()
        local Settings = require("settings_screen")
        local cfg = {}
        for k, v in pairs(store.DEFAULT_CONFIG) do cfg[k] = v end
        local pushed = {}
        local s = Settings.new()
        s.ctx = { cfg = cfg, now = function() return 0 end, store = { saveConfig = function() end } }
        s.app = { push = function(_, scr) pushed[#pushed + 1] = scr end }
        s:enter(); s:button("l1")
        for _ = 1, 20 do
            if s:rows()[s.selected].label == "Data e hora" then break end
            s:button("down")
        end
        T.eq(s:rows()[s.selected].label, "Data e hora")
        s:button("a")
        T.ok(pushed[1] and getmetatable(pushed[1]) == require("clock_screen"))
        s:button("down")
        T.eq(s:rows()[s.selected].label, "Diagnóstico")
        s:button("a")
        T.ok(pushed[2] and getmetatable(pushed[2]) == require("diag_screen"))
    end,
    ["data e hora: ←/→ mudam e o dia respeita o mês"] = function()
        local Clock = require("clock_screen")
        local function screen(year)
            local c = Clock.new({ time = os.time({ year = year, month = 1, day = 31, hour = 10, min = 0 }),
                zones = { { "Etc/UTC", "UTC" }, { "America/Sao_Paulo", "Brasília" } }, zone = "Etc/UTC" })
            c.ctx = { cfg = {}, now = function() return 0 end, theme = function() return {} end }
            c.app = { pop = function() end }
            c:enter()
            return c
        end
        local c = screen(2027)
        T.eq(c.values.dia, 31); T.eq(c.values.mes, 1); T.eq(c.values.ano, 2027)
        T.eq(c:utcText(), "Em UTC: 31/01/2027 10:00")
        c:button("down"); c:button("right")
        T.eq(c.values.mes, 2); T.eq(c.values.dia, 28)
        c = screen(2028)
        c:button("down"); c:button("right"); T.eq(c.values.dia, 29)
        -- o dia dá a volta dentro do mês
        c:button("up"); c:button("right"); T.eq(c.values.dia, 1); c:button("left"); T.eq(c.values.dia, 29)
        -- minuto dá a volta, e a repetição (botão segurado) também muda
        for _ = 1, 4 do c:button("down") end
        c:button("left"); T.eq(c.values.minuto, 59)
        c:button("right", true); T.eq(c.values.minuto, 0)
        -- fuso: Brasília (3 h atrás de UTC)
        c:button("down"); c:button("right")
        T.eq(c:zone(), "America/Sao_Paulo"); T.eq(c:utcText(), "Em UTC: 29/02/2028 13:00")
    end,
    ["data e hora: A aplica com o fuso escolhido e avisa"] = function()
        local Clock = require("clock_screen")
        local clock = require("clock")
        local got, resynced
        local c = Clock.new({ time = os.time({ year = 2026, month = 11, day = 29, hour = 21, min = 0 }),
            zones = { { "America/Sao_Paulo", "Brasília" }, { "Etc/UTC", "UTC" } }, zone = "Etc/UTC" })
        c.ctx = { cfg = {}, now = function() return 0 end, theme = function() return {} end,
            power = { resync = function() resynced = true end },
            clock = { apply = function(req) got = req; return true, "Hora ajustada" end } }
        c.app = { pop = function() end }
        c:enter()
        for _ = 1, 5 do c:button("down") end
        c:button("left")
        T.eq(c:zone(), "America/Sao_Paulo")
        c:button("a")
        T.eq(got.zone, "America/Sao_Paulo"); T.eq(got.oldZone, "Etc/UTC")
        T.eq(got.epoch, clock.epochFor({ 2026, 11, 29, 21, 0 }, "America/Sao_Paulo"))
        T.eq(c.toast.text, "Hora ajustada"); T.ok(resynced)
        -- falhou: avisa e não mexe no relógio do descanso
        resynced = nil
        c.ctx.clock.apply = function() return false, "Não foi possível ajustar a hora (sem permissão)." end
        c:button("a")
        T.eq(c.toast.text, "Não foi possível ajustar a hora (sem permissão)."); T.eq(resynced, nil)
    end,
    ["app: acordar e gravar tudo chegam a todas as telas"] = function()
        local App = require("app")
        local saved, woke = {}, {}
        local ctx = { cfg = {}, store = { saveConfig = function() saved[#saved + 1] = "config" end },
            stats = { save = function() saved[#saved + 1] = "stats" end } }
        local app = App.new(ctx)
        local function screen(name)
            return { wake = function(_, info) woke[#woke + 1] = name .. ":" .. info.slept end,
                persist = function() saved[#saved + 1] = name end }
        end
        app:push(screen("base")); app:push({}); app:push(screen("topo"))
        app:wake({ slept = 60 })
        T.eq(table.concat(woke, ","), "topo:60,base:60")
        app:saveAll()
        T.eq(table.concat(saved, ","), "topo,base,config,stats")
    end,
    ["app: ocupado segue a tela do topo"] = function()
        local App = require("app")
        local app = App.new({})
        T.eq(app:busy(0), false)
        app:push({ busy = function() return true end })
        T.eq(app:busy(0), true)
        local top = {}
        app:push(top)
        T.eq(app:busy(0), false)
        top.toast = { text = "x", untilT = 100 }
        T.eq(app:busy(50), true); T.eq(app:busy(100), false)
        top.level = { untilT = 200 }; T.eq(app:busy(150), true)
        top.summary = { untilT = 300 }; T.eq(app:busy(250), true); T.eq(app:busy(300), false)
    end,
    ["leitura: ocupada lendo e com aviso; parada e sem aviso, não"] = function()
        local r = readerFor(sentences())
        T.eq(r:busy(0), false)
        r:button("a", false, 0); T.eq(r:busy(10), true)
        r.session:pause(20); T.eq(r:busy(30), false)
        -- X apertado: ocupada até o parágrafo aparecer por cima; depois, parada
        r:button("x", false, 100); T.eq(r:busy(110), true)
        r:update(500); T.ok(r.peeking); T.eq(r:busy(510), false)
        r:release("x", 600)
        -- aviso de página por 1,5 s
        r.session.lastPageTurn = function() return { kind = "virtual", label = "2" }, 1000 end
        T.eq(r:busy(1200), true); T.eq(r:busy(2500), false)
    end,
    ["biblioteca: ocupada enquanto gera capas"] = function()
        local lib = require("library_screen").new()
        T.eq(lib:busy(0), false)
        lib.coverQueue = { {} }
        T.eq(lib:busy(0), true)
        lib.coverQueue = {}
        T.eq(lib:busy(0), false)
    end,
    ["telas: carregando, prévia do Ritmo e imagem com direcional segurado ficam ocupadas"] = function()
        T.eq(require("loading_screen").new({}):busy(0), true)
        local Settings = require("settings_screen")
        local s = Settings.new()
        local cfg = {}
        for k, v in pairs(store.DEFAULT_CONFIG) do cfg[k] = v end
        s.ctx = { cfg = cfg, now = function() return 0 end, store = { saveConfig = function() end } }
        s.app = {}
        s:enter()
        T.eq(s:busy(0), false)
        s:button("r1"); T.eq(Settings.TABS[s.tab].name, "Ritmo"); T.eq(s:busy(0), true)
        local held = {}
        local im = require("image_screen").new({ images = {} })
        im.ctx = { held = function(name) return held[name] end }
        im.image, im.zoom = {}, 2
        T.eq(im:busy(0), false)
        held.rright = true; T.eq(im:busy(0), true)
        im.zoom = 1; T.eq(im:busy(0), false)
        im.table = {}; T.eq(im:busy(0), true)
    end,
    ["leitura: acordar pausa a leitura e mostra o contexto na hora"] = function()
        local r = readerFor(sentences())
        r:button("a", false, 0); r:update(10)
        T.ok(r.session:playing()); T.eq(r.ctx.readingNow, true)
        r:wake({ slept = 600 })
        T.ok(not r.session:playing()); T.eq(r.ctx.readingNow, false)
        T.ok(r.session:pausedFor(20) >= session.RESUME_CONTEXT_MS)
        -- ao continuar, volta ao início da frase, como depois de uma pausa longa
        r.session:seek(4)
        r:button("a", false, 30)
        T.eq(r.session:index(), 3)
        -- gravar tudo antes de dormir: o progresso do leitor
        local r2, _, saved = readerFor(sentences())
        local before = #saved
        r2:persist()
        T.eq(#saved, before + 1)
    end,
    ["leitura: timer de 5 min pede pausa no fim do parágrafo e avisa"] = function()
        local b = bookbuilder.new()
        for _ = 1, 40 do b:paragraph(string.rep("casa ", 99) .. "fim.") end
        local r = readerFor(b:build({ title = "T" }), nil, { readingTimerMin = 5 })
        r.session:play(0)
        local t, asked = 0, false
        while t < 12 * 60000 and (r.session:playing()) do
            t = t + 1000
            r:update(t)
            if r.session:pausePending() == "paragrafo" then asked = true end
        end
        T.ok(asked, "não pediu pausa no parágrafo")
        T.ok(not r.session:playing())
        local i = r.session:index()
        T.ok(r.book:paragraphOf(i) ~= r.book:paragraphOf(i + 1), "não parou no fim do parágrafo")
        T.eq(r:timerNote(), "5 min de leitura · A continua")
        r:button("a", false, t + 10)
        r:update(t + 20)
        T.eq(r:timerNote(), nil)
    end,
    ["leitura: resumo da sessão"] = function()
        local Reader = require("reader_screen")
        T.eq(Reader.summaryText(24 * 60000, 7200, 3, 5), "Nesta leitura: 24 min · 7.200 palavras · cap. 3–5")
        T.eq(Reader.summaryText(61000, 300, 2, 2), "Nesta leitura: 1 min · 300 palavras · cap. 2")
        T.eq(Reader.summaryText(61000, 300, nil, nil), "Nesta leitura: 1 min · 300 palavras")
    end,
    ["leitura: sair depois de 1 min lendo deixa o resumo para a biblioteca"] = function()
        local b = bookbuilder.new()
        for _ = 1, 5 do b:paragraph(string.rep("casa ", 99) .. "fim.") end
        local r = readerFor(b:build({ title = "T" }))
        r.session:play(0)
        for t = 1000, 70000, 1000 do r:update(t) end
        r:leave()
        T.ok(r.ctx.sessionSummary and r.ctx.sessionSummary:find("^Nesta leitura: "), tostring(r.ctx.sessionSummary))
        local r2 = readerFor(sentences())
        r2:leave()
        T.eq(r2.ctx.sessionSummary, nil)
    end,
    ["estatísticas: rótulos em maiúsculas com acento e semana vazia com 0 min"] = function()
        local g = love.graphics
        local mt = getmetatable(g)
        local printed = {}
        setmetatable(g, { __index = function(_, k)
            if k == "print" then return function(text) printed[#printed + 1] = tostring(text) end end
            return function() end
        end })
        local s = require("stats_screen").new()
        local t = require("theme").get("grafite")
        s.ctx = { theme = function() return t end, stats = require("stats").load(nil) }
        s:enter()
        local ok, err = pcall(function() s:draw() end)
        setmetatable(g, mt)
        T.ok(ok, err)
        local all = table.concat(printed, "|")
        T.ok(all:find("|SEQUÊNCIA|", 1, true), all)
        T.ok(all:find("|MÉDIA (30 DIAS)|", 1, true), all)
        T.ok(all:find("|SEMANA|0 min|", 1, true), all) -- semana sem leitura não é "1 min"
    end,
    ["mapa dos botões: desenha por cima da leitura e como tela"] = function()
        local g = love.graphics
        local mt = getmetatable(g)
        setmetatable(g, { __index = function() return function() end end }) -- desenho sem tela
        local Controls = require("controls_screen")
        local t = require("theme").get("grafite")
        local ok, err = pcall(function() Controls.drawMap(t) end)
        local s = Controls.new()
        s.ctx = { theme = function() return t end }
        local ok2, err2 = pcall(function() s:draw() end)
        setmetatable(g, mt)
        T.ok(ok, err); T.ok(ok2, err2)
    end,
    ["leitura: Select+↑ muda o brilho; sem backlight, aviso"] = function()
        local r = readerFor(sentences())
        r:button("select+up", false, 10)
        T.eq(r.toast.text, "Brilho não disponível aqui")
        local steps = {}
        r.ctx.brightness = { step = function(_, d) steps[#steps + 1] = d return 60 end }
        r:button("select+down", false, 20)
        T.eq(steps[1], -1); T.eq(r.level.text, "Brilho 60%")
    end,
    ["leitura: segurar Select mostra o mapa até soltar"] = function()
        local r = readerFor(sentences())
        r:button("selecthold", false, 700)
        T.ok(r.showControls)
        r:release("select", 900)
        T.ok(not r.showControls)
    end,
    ["leitura: barra e porcentagem por capítulo"] = function()
        local Reader = require("reader_screen")
        local b = bookbuilder.new()
        b:chapter("A"); b:paragraph("a b c d e f g h i j")
        b:chapter("B"); b:paragraph("k l m n o p q r s t")
        local book = b:build({ title = "T" })
        local cfg = {}
        for k, v in pairs(store.DEFAULT_CONFIG) do cfg[k] = v end
        local s = session.new(book, cfg, 16)
        cfg.footer = "porcentagem"
        T.eq(cfg.progressBar, "livro")
        T.eq(Reader.footerText(cfg, s), "80%"); T.eq(Reader.barFraction(cfg, s), 0.8)
        cfg.progressBar = "capitulo"
        T.eq(Reader.footerText(cfg, s), "60% do capítulo"); T.eq(Reader.barFraction(cfg, s), 0.6)
        T.ok(row("Barra de progresso"), "sem linha de ajuste")
    end,
    ["leitura: pausado mostra a porcentagem; lendo, só o ícone"] = function()
        local draw = require("draw")
        local r = readerFor(sentences(), nil, { showStatus = "sempre" })
        local bat = { value = 62, est = "~5 h", state = nil }
        r.ctx.battery = {
            pct = function() return bat.value end, estimateText = function() return bat.est end,
            charging = function() return bat.state == "charging" end, full = function() return bat.state == "full" end,
        }
        local printed, icons = {}, {}
        local origPrint, origBattery = draw.print, draw.battery
        draw.print = function(_, text) printed[#printed + 1] = text return 0 end
        draw.battery = function(_, _, pct, _, state) icons[#icons + 1] = { pct = pct, state = state } end
        local g = love.graphics
        local mt = getmetatable(g)
        setmetatable(g, { __index = function() return function() end end })
        local t = require("theme").get("grafite")
        local ok, err = pcall(function()
            r:drawTop(t, 0, false)
            local paused = table.concat(printed, "|")
            T.ok(paused:find("62% · ~5 h", 1, true), paused)
            printed = {}
            r:drawTop(t, 0, true)
            T.ok(not table.concat(printed, "|"):find("%", 1, true), table.concat(printed, "|"))
            T.eq(#icons, 2); T.eq(icons[2].pct, 62); T.eq(icons[2].state, nil)
            bat.est, bat.state = nil, "charging"
            printed = {}
            r:drawTop(t, 0, false)
            T.ok(table.concat(printed, "|"):find("|62%|", 1, true) or table.concat(printed, "|"):find("^62%|"),
                table.concat(printed, "|"))
            T.eq(icons[3].state, "charging")
            bat.state = "full"
            r:drawTop(t, 0, false)
            T.eq(icons[4].state, "full")
        end)
        draw.print, draw.battery = origPrint, origBattery
        setmetatable(g, mt)
        T.ok(ok, err)
    end,
    ["leitura: aviso de bateria fraca grava o progresso e aparece por 4 s"] = function()
        local r, _, saved = readerFor(sentences())
        local warnings = { "Bateria em 10%" }
        r.ctx.battery = { update = function() return table.remove(warnings, 1) end }
        local before = #saved
        r:update(1000)
        T.eq(r.toast.text, "Bateria em 10%"); T.eq(r.toast.untilT, 1000 + 4000)
        T.ok(#saved > before, "não gravou o progresso")
    end,
    ["leitura: progresso grava autor, tempo restante, fim e números do livro"] = function()
        local r, _, saved = readerFor(sentences())
        local p = saved[#saved]
        T.eq(p.author, ""); T.eq(type(p.remainingMs), "number"); T.eq(p.finished, false)
        T.eq(p.chapters, 0); T.eq(p.images, 0)
        T.eq(p.pageLabel, nil) -- livro sem páginas
        r.session:seek(8); r.session:play(0); r:update(5000)
        T.ok(r.session:atEnd())
        r:save(5000)
        T.eq(saved[#saved].finished, true)
    end,
    ["leitura: progresso grava a página atual"] = function()
        local book = sentences()
        book.pages = { { first = 1, label = "1", kind = "virtual" }, { first = 5, label = "2", kind = "virtual" } }
        local r, _, saved = readerFor(book)
        T.eq(saved[#saved].pageLabel, "~1")
        r.session:seek(6); r:save(10)
        T.eq(saved[#saved].pageLabel, "~2"); T.eq(saved[#saved].pagesLabel, "~2")
        local Reader = require("reader_screen")
        book.pages = { { first = 3, label = "89", kind = "impressa" } }
        T.eq(Reader.currentPageLabel(book, 3), "89"); T.eq(Reader.currentPageLabel(book, 2), nil)
    end,
    ["biblioteca: porcentagem, página atual e total"] = function()
        local Lib = require("library_screen")
        T.eq(Lib.progressText({ progress = 0.42, pageLabel = "89", pagesLabel = "624" }), "42% · p. 89/624")
        T.eq(Lib.progressText({ progress = 0.42, pageLabel = "~12", pagesLabel = "~412" }), "42% · ~p. 12/412")
        T.eq(Lib.progressText({ progress = 0.42, pagesLabel = "624" }), "42%")
        T.eq(Lib.progressText({ progress = 0.42, pageLabel = "89", pagesLabel = "624", finished = true }), "")
        T.eq(Lib.progressText({}), "")
    end,
    ["leitura: Select marca a frase atual e desmarca"] = function()
        local r = readerFor(sentences())
        r.session:seek(4)
        r:button("select", false, 10)
        T.eq(#r.marks, 1); T.eq(r.marks[1].index, 3); T.eq(r.toast.text, "Marcado"); T.ok(r:marked())
        r:button("select", false, 20)
        T.eq(#r.marks, 0); T.eq(r.toast.text, "Marca removida"); T.ok(not r:marked())
    end,
    ["leitura: toque em X abre a página ao soltar"] = function()
        local r, pushed = readerFor(sentences())
        r:button("x", false, 100)
        T.eq(#pushed, 0)
        r:update(200)
        r:release("x", 300)
        T.eq(#pushed, 1); T.eq(pushed[1].reader, r); T.ok(not r.peeking)
    end,
    ["leitura: segurar X espia, soltar volta a ler"] = function()
        local r, pushed = readerFor(sentences())
        r.session:play(0)
        r:button("x", false, 100)
        r:update(460)
        T.ok(r.peeking); T.ok(not r.session:playing())
        r:release("x", 600)
        T.ok(not r.peeking); T.ok(r.session:playing()); T.eq(#pushed, 0)
    end,
    ["leitura: espiar com a leitura parada não começa a ler"] = function()
        local r, pushed = readerFor(sentences())
        r:button("x", false, 100)
        r:update(500); T.ok(r.peeking)
        r:release("x", 600)
        T.ok(not r.peeking); T.ok(not r.session:playing()); T.eq(#pushed, 0)
    end,
    ["leitura: segurar A lê só enquanto apertado"] = function()
        local r = readerFor(sentences(), nil, { aButton = "segurar" })
        r:button("a", false, 0); T.ok(r.session:playing())
        r:release("a", 100); T.ok(not r.session:playing()); T.eq(r.session:pausePending(), nil)
    end,
    ["leitura: contexto é a frase anterior"] = function()
        local Reader = require("reader_screen")
        local book = sentences()
        T.eq(Reader.contextText(book, 5), "Três quatro.")
        T.eq(Reader.contextText(book, 6), "Três quatro.")
        T.eq(Reader.contextText(book, 2), "")
    end,
    ["leitura: ao abrir, volta ao início da frase salva (com contexto ligado)"] = function()
        local p = { index = 4, wpm = 300, count = 8, cacheVersion = store.CACHE_VERSION }
        T.eq(readerFor(sentences(), p).session:index(), 3)
        T.eq(readerFor(sentences(), p, { resumeContext = false }).session:index(), 4)
    end,
    ["leitura: linha do cartão de capítulo"] = function()
        local Reader = require("reader_screen")
        T.eq(Reader.cardLine(4, 22, 22 * 60000), "Capítulo 4 de 22 · 22 min")
        T.eq(Reader.cardLine(2, 3, 30000), "Capítulo 2 de 3 · 1 min")
        T.eq(Reader.cardLine(2, 3, 65 * 60000), "Capítulo 2 de 3 · 1h05")
    end,
    ["leitura: palavra longa demais vira pedaços que cabem, com hífen"] = function()
        local Reader = require("reader_screen")
        local font = require("draw").font("literata", 48) -- fonte falsa: 10 px por byte
        local parts = Reader.splitWord(font, string.rep("a", 80), 600)
        T.eq(#parts, 2)
        T.eq(parts[1]:sub(-1), "-"); T.ok(parts[2]:sub(-1) ~= "-")
        for _, p in ipairs(parts) do T.ok(font:getWidth(p) <= 600, p) end
        T.eq((table.concat(parts):gsub("%-", "")), string.rep("a", 80))
        local h = Reader.splitWord(font, string.rep("a", 30) .. "-" .. string.rep("b", 40), 600)
        T.eq(#h, 2); T.eq(h[1], string.rep("a", 30) .. "-"); T.eq(h[2], string.rep("b", 40))
        T.eq(#Reader.splitWord(font, "curta", 600), 1)
        for _, p in ipairs(Reader.splitWord(font, string.rep("é", 40), 600)) do
            T.ok(require("utf8util").isValid((p:gsub("%-$", ""))), "cortou no meio de uma letra")
        end
        T.eq(Reader.chunkAt(2, 0), 1); T.eq(Reader.chunkAt(2, 0.49), 1); T.eq(Reader.chunkAt(2, 0.5), 2)
        T.eq(Reader.chunkAt(2, 1), 2)
    end,
    ["leitura: notas da frase atual e da anterior, não de duas antes"] = function()
        local book = sentences() -- 1 Um 2 dois. 3 Três 4 quatro. 5 Cinco 6 seis. 7 Sete 8 oito.
        book.notes = { { at = 2, label = "1", text = "um" }, { at = 4, label = "2", text = "dois" },
            { at = 6, label = "3", text = "três" } }
        local Reader = require("reader_screen")
        local got = Reader.notesNear(book, 5)
        T.eq(#got, 1); T.eq(got[1].label, "2")
        got = Reader.notesNear(book, 6)
        T.eq(#got, 2); T.eq(got[2].label, "3")
        T.eq(#Reader.notesNear(book, 1), 0)
    end,
    ["consulta: aba Nota, → passa para a próxima, ← volta e B fecha"] = function()
        local popped = false
        local s = lookupFor({ word = "um", lang = "pt", noteStart = 1,
            notes = { { label = "1", text = "um" }, { label = "2", text = "dois" }, { label = "3", text = "três" } } },
            function() popped = true end)
        T.eq(s.tabs[s.tab], "nota"); T.eq(s.k, 1)
        s:button("right"); T.eq(s.k, 2)
        s:button("left"); s:button("left"); T.eq(s.k, 1)
        s:button("right"); s:button("l1"); s:button("r1") -- volta à aba Nota na mesma nota
        T.eq(s.tabs[s.tab], "nota"); T.eq(s.k, 2)
        s:button("b"); T.ok(popped)
    end,
    ["leitura: R3 abre o dicionário da palavra atual"] = function()
        local book = sentences()
        local r, pushed = readerFor(book)
        r.ctx.dictionaries = { get = function() return nil end }
        r.session:seek(3); r.session:play(0)
        r:button("r3", false, 100)
        local s = pushed[1]
        T.eq(s.opts.word, book.words[3]); T.eq(s.opts.lang, "pt"); T.eq(s.opts.notes, nil)
        T.ok(not r.session:playing(), "devia pausar")
        s.app, s.ctx = { pop = function() end }, r.ctx
        s:enter(); T.eq(s.tabs[s.tab], "pt"); T.eq(#s.tabs, 2)
    end,
    ["leitura: R3 com nota na frase abre na aba Nota"] = function()
        local book = sentences()
        local r, pushed = readerFor(book)
        r.ctx.dictionaries = { get = function() return nil end }
        book.notes = { { at = 2, label = "1", text = "a" }, { at = 3, label = "2", text = "b" }, { at = 5, label = "3", text = "c" } }
        r.session:seek(6)
        r:button("r3", false, 200)
        local s = pushed[1]
        T.eq(#s.opts.notes, 2); T.eq(s.opts.noteStart, 2); T.eq(s.opts.notes[2].label, "3")
        s.app, s.ctx = { pop = function() end }, r.ctx
        s:enter(); T.eq(s.tabs[s.tab], "nota"); T.eq(s.k, 2); T.eq(#s.tabs, 3)
    end,
    ["leitura: palavra achada no dicionário entra na lista do livro"] = function()
        local book = sentences()
        local r, pushed = readerFor(book)
        r.ctx.store.dir = nil
        r.session:seek(3)
        r:button("r3", false, 10)
        local res = { key = "três", entries = { { head = "três", text = "# Numeral\n1. o número 3" } } }
        pushed[1].opts.onFound(res, "pt")
        T.eq(#r.vocab, 1); T.eq(r.vocab[1].head, "três"); T.eq(r.vocab[1].word, book.words[3])
        T.eq(r.vocab[1].index, 3); T.eq(r.vocab[1].sense, "o número 3"); T.eq(r.vocab[1].lang, "pt")
    end,
    ["leitura: idioma do dicionário vem do texto e fica gravado"] = function()
        local b = bookbuilder.new()
        b:paragraph("The man and the dog went to the river, and it was cold. He was tired of the road.")
        local r, pushed, saved = readerFor(b:build({ title = "T" }))
        r.ctx.dictionaries = { get = function() return nil end }
        r:button("r3", false, 10)
        T.eq(pushed[1].opts.lang, "en")
        pushed[1].opts.onLang("pt")
        T.eq(saved[#saved].dictLang, "pt")
        local r2, pushed2 = readerFor(r.book, { index = 1, count = r.book:count(), dictLang = "pt" })
        r2.ctx.dictionaries = r.ctx.dictionaries
        r2:button("r3", false, 10)
        T.eq(pushed2[1].opts.lang, "pt")
    end,
    ["consulta: L1/R1 trocam de aba e gravam o idioma"] = function()
        local langs, found = {}, 0
        local s = lookupFor({ word = "foi", lang = "pt", onLang = function(l) langs[#langs + 1] = l end,
            onFound = function() found = found + 1 end })
        T.eq(s.tabs[s.tab], "pt")
        s:button("r1"); T.eq(s.tabs[s.tab], "en"); T.eq(langs[1], "en")
        s:button("r1"); T.eq(s.tabs[s.tab], "en") -- sem aba de nota: para no inglês
        s:button("l1"); T.eq(s.tabs[s.tab], "pt"); T.eq(langs[2], "pt")
        T.eq(found, 1) -- voltar à aba não conta a palavra de novo
    end,
    ["consulta: ←/→ trocam de verbete e B fecha"] = function()
        local found = {}
        local popped = false
        local s = lookupFor({ word = "foi", lang = "pt", onFound = function(res, lang) found[#found + 1] = lang .. ":" .. res.key end },
            function() popped = true end)
        T.eq(s.k, 1); T.eq(#s.entries, 2); T.eq(s.entries[1].head, "ser")
        T.eq(found[1], "pt:foi")
        s:button("right"); T.eq(s.k, 2)
        s:button("right"); T.eq(s.k, 2)
        s:button("left"); T.eq(s.k, 1)
        s:button("down"); s:button("up")
        s:button("b"); T.ok(popped)
    end,
    ["consulta: sem dicionário, aviso"] = function()
        local s = lookupFor({ word = "casa", lang = "pt" }, nil, { get = function() return nil end })
        T.eq(s.message, "Dicionário não instalado. No PC, rode o instalador com os dicionários (veja o README).")
        T.eq(#s.entries, 0)
    end,
    ["consulta: sem definição, parecidas"] = function()
        local s = lookupFor({ word = "Corre,", lang = "pt" })
        T.ok(s.message:find("^Nenhuma definição para "), s.message)
        T.ok(#s.similar >= 1 and #s.similar <= 3, tostring(#s.similar))
        T.ok(table.concat(s.similar, ","):find("correr", 1, true), table.concat(s.similar, ","))
    end,
    ["consulta: desenha verbete, nota e aviso sem erro"] = function()
        local g = love.graphics
        local mt = getmetatable(g)
        setmetatable(g, { __index = function() return function() end end })
        local t = require("theme").get("grafite")
        local ok, err = pcall(function()
            local s = lookupFor({ word = "correram", lang = "pt", notes = { { label = "1", text = "Uma nota." } } })
            s.ctx.theme = function() return t end
            s:draw(); s:button("r1"); s:button("r1"); s:draw()
            local e = lookupFor({ word = "zzz", lang = "en" })
            e.ctx.theme = function() return t end
            e:draw()
        end)
        setmetatable(g, mt)
        T.ok(ok, err)
    end,
    ["leitura: L3 repete a frase devagar"] = function()
        local r = readerFor(sentences())
        r.session:seek(4)
        r:button("l3", false, 100)
        T.eq(r.session:index(), 3); T.ok(r.session:isSlow()); T.ok(r.session:playing())
    end,
    ["página: R3 consulta a palavra do cursor, com as notas do parágrafo"] = function()
        local book = sentences()
        book.notes = { { at = 2, label = "1", text = "a" }, { at = 7, label = "2", text = "b" } }
        local r, pushed = readerFor(book)
        r.ctx.dictionaries = { get = function() return nil end }
        local s = require("page_screen").new(r)
        s.app = { push = function(_, scr) pushed[#pushed + 1] = scr end, pop = function() end }
        s.ctx = r.ctx; s:enter()
        s:button("r3")
        local o = pushed[#pushed].opts
        T.eq(o.word, book.words[1]); T.eq(#o.notes, 2); T.eq(o.tab, nil) -- palavra sem nota: abre no dicionário
        s:button("rright"); s:button("r3")
        o = pushed[#pushed].opts
        T.eq(o.word, book.words[2]); T.eq(o.tab, "nota"); T.eq(o.noteStart, 1) -- palavra com a chamada da nota
    end,
    ["app: soltar um botão vai para a tela do topo"] = function()
        local App = require("app")
        local app = App.new({})
        local got = {}
        app:push({ release = function(_, name, now) got[#got + 1] = name .. "@" .. now end })
        app:release("x", 5)
        T.eq(table.concat(got, ","), "x@5")
        app:push({}) -- tela sem release: ignora
        app:release("a", 6)
    end,
    ["leitura: parada na imagem abre a tela e A no fim continua da palavra seguinte"] = function()
        local r, pushed = readerWithImageAt(3)            -- livro "a b c d", imagem em 3
        r.session:play(0); r:update(200); r:update(400)
        T.eq(pushed[1].opts.images[1].n, 1)
        pushed[1].opts.onDone("fim")
        T.eq(r.session:index(), 3); T.ok(r.session:playing())
    end,
    ["leitura: sair com a tela de imagem aberta grava a palavra antes dela"] = function() -- Review Focus 2
        local r, _, saved = readerWithImageAt(3)
        r.session:play(0); r:update(200); r:update(400)
        r:cover()
        T.eq(saved[#saved].index, 2); T.eq(saved[#saved].cacheVersion, store.CACHE_VERSION)
    end,
    ["leitura: aviso de página por 1,5 s"] = function()
        local Reader = require("reader_screen")
        local s = fakeSession({ page = { label = "89", kind = "impressa" }, at = 1000 })
        T.eq(Reader.pageNotice(s, 2499), "p. 89"); T.eq(Reader.pageNotice(s, 2500), nil)
    end,
    ["ajustes: mostrar imagens e pausa na virada de página"] = function()
        local cfg = { showImages = true, pageDelayMs = 300 }
        local img, page = row("Parar em imagens e tabelas"), row("Pausa na virada de página")
        img.change(cfg, 1); T.eq(cfg.showImages, false); T.eq(img.value(cfg), "Não")
        page.change(cfg, 1); T.eq(cfg.pageDelayMs, 350)
        cfg.pageDelayMs = 0; T.eq(page.value(cfg), "Desligada"); page.change(cfg, -1); T.eq(cfg.pageDelayMs, 0)
        cfg.pageDelayMs = 1000; page.change(cfg, 1); T.eq(cfg.pageDelayMs, 1000)
    end,
    ["página: Y abre a imagem do parágrafo e a leitura não anda"] = function()
        local r, pushed = readerWithImageAt(3)
        local s = require("page_screen").new(r)
        s.app = { push = function(_, scr) pushed[#pushed + 1] = scr end, pop = function() end }
        s.ctx = r.ctx; s:enter()
        T.eq(#s.images, 1); s:button("y")
        pushed[#pushed].opts.onDone("fim")
        T.eq(r.session:index(), 1); T.ok(not r.session:playing())
    end,
    ["imagem: ajuste, centro e contador"] = function()
        local Img = require("image_screen")
        T.eq(Img.fitScale(1000, 500, 600, 300), 0.6)
        T.eq(Img.fitScale(100, 100, 600, 400), 2)
        local cx, cy = Img.clampCenter(0, 0, 1000, 500, 0.6, 600, 300); T.eq(cx, 500); T.eq(cy, 250)
        cx = Img.clampCenter(0, 250, 1000, 500, 1.2, 600, 300); T.eq(cx, 250) -- 600/1.2/2
        T.eq(Img.counter(2, 71), "2 de 71")
    end,
    ["imagem: galeria passa com A, libera a anterior e termina uma vez"] = function()
        local released, done = 0, {}
        local fake = function() return { getWidth = function() return 640 end, getHeight = function() return 400 end,
            release = function() released = released + 1 end } end
        local s = require("image_screen").new({ images = { { n = 1 }, { n = 2 }, { n = 3 } }, total = 3, bookPath = "x",
            load = fake, onDone = function(r) done[#done + 1] = r end })
        s.app = { pop = function() end }; s.ctx = { cfg = {}, held = function() return false end, theme = function() return {} end }
        s:enter(); s:button("a"); s:button("a"); T.eq(released, 2)
        s:button("a"); T.eq(table.concat(done, ","), "fim")
    end,
    ["imagem: galeria começa na escolhida, ←/→ passam e X vai até o texto"] = function()
        local jumped, popped = nil, 0
        local fake = function() return { getWidth = function() return 640 end, getHeight = function() return 400 end } end
        local s = require("image_screen").new({ images = { { n = 1, at = 3 }, { n = 2, at = 9 }, { n = 3, at = 20 } },
            total = 3, bookPath = "x", load = fake, start = 2, gallery = true, onJump = function(at) jumped = at end })
        s.app = { pop = function() popped = popped + 1 end }
        s.ctx = { cfg = {}, held = function() return false end, theme = function() return {} end }
        s:enter(); T.eq(s.k, 2)
        s:button("left"); T.eq(s.k, 1)
        s:button("left"); T.eq(s.k, 1)
        s:button("right"); s:button("right"); s:button("right"); T.eq(s.k, 3)
        s:button("x"); T.eq(jumped, 20); T.eq(popped, 1)
    end,
    ["tabela: colunas pela largura do conteúdo, no máximo 280, com quebra"] = function()
        local tv = require("table_view")
        local font = require("draw").ui(18) -- fonte falsa: 10 px por byte
        local l = tv.layout({ { "abcde", "palavra palavra palavra palavra palavra" }, { "x", "y" } }, font, 280)
        T.eq(l.colW[1], 50); T.eq(l.colW[2], 280)
        T.eq(#l.lines[1][2], 2); T.eq(l.lines[1][2][1], "palavra palavra palavra")
        T.ok(l.rowH[1] > l.rowH[2])
        T.eq(l.width, 50 + 280 + 2 * 2 * tv.PAD_X)
    end,
    ["tabela: linha com menos células e palavra enorme não quebram"] = function()
        local tv = require("table_view")
        local l = tv.layout({ { "a", "b", "c" }, { "d" }, { string.rep("z", 60) } }, require("draw").ui(18), 280)
        T.eq(#l.colW, 3); T.eq(#l.lines[2][3], 0)
        for _, line in ipairs(l.lines[3][1]) do T.ok(#line * 10 <= 280, line) end
    end,
    ["imagem: parada de tabela não carrega imagem; L1/R1 mudam a letra"] = function()
        local loads = 0
        local s = require("image_screen").new({ images = { { n = 4, kind = "table", head = 1, caption = "Preços",
            rows = { { "Ano", "Preço" }, { "1990", "10" } } } }, total = 9, bookPath = "x",
            load = function() loads = loads + 1 end, onDone = function() end })
        s.app = { pop = function() end }
        s.ctx = { cfg = store.DEFAULT_CONFIG, held = function() return false end, theme = function() return {} end }
        s:enter()
        T.eq(loads, 0); T.ok(s.table)
        T.eq(s.tableSize, 2)
        s:button("r1"); T.eq(s.tableSize, 3); s:button("r1"); T.eq(s.tableSize, 3)
        s:button("l1"); s:button("l1"); s:button("l1"); T.eq(s.tableSize, 1)
        T.eq(require("image_screen").counterText({ kind = "table", n = 4 }, 9), "Tabela 4 de 9")
        T.eq(require("image_screen").counterText({ n = 2 }, 9), "2 de 9")
    end,
    ["imagem: B pula e erro de carga não trava"] = function() -- Review Focus 1
        local done
        local s = require("image_screen").new({ images = { { n = 1, caption = "Legenda" } }, total = 1, bookPath = "x",
            load = function() return nil, "Não consigo mostrar esta imagem" end, onDone = function(r) done = r end })
        s.app = { pop = function() end }; s.ctx = { cfg = {}, held = function() return false end }
        s:enter(); T.eq(s.err, "Não consigo mostrar esta imagem")
        s:button("b"); T.eq(done, "pular")
    end,
    ["página: analógico direito anda palavra a palavra e passa de parágrafo"] = function()
        local r, cfg = reader() -- parágrafos 1..6 e 7..10, leitura na palavra 4
        local s = pageFor(r, cfg)
        T.eq(s.cursor, 4); T.eq(s.reading, 4)
        s:button("rright"); T.eq(s.cursor, 5)
        s:button("rright"); T.eq(s.cursor, 6); T.eq(s.p, 1)
        s:button("rright"); T.eq(s.p, 2); T.eq(s.cursor, r.book.paraStarts[2])
        s:button("rleft"); T.eq(s.p, 1); T.eq(s.cursor, 6)
        T.eq(s:cursorWord(), r.book.words[6])
        s:button("right"); T.eq(s.p, 2); T.eq(s.cursor, 7) -- direcional: primeira palavra do parágrafo
        s:button("left"); T.eq(s.p, 1); T.eq(s.cursor, 1)
    end,
    ["página: ↑/↓ do analógico vão para a palavra mais perto na linha vizinha"] = function()
        -- 40 palavras de 4 letras: 12 por linha (fonte falsa de 10 px por byte, espaço de 10)
        local r, cfg = reader(fourLetterWords(40))
        r.session:seek(3) -- linha 1, terceira palavra (x = 100)
        local s = pageFor(r, cfg)
        s:button("rdown"); T.eq(s.cursor, 15)
        s:button("rdown"); s:button("rdown"); T.eq(s.cursor, 39)
        s:button("rup"); T.eq(s.cursor, 27)
        s:button("rdown"); s:button("rdown"); T.eq(s.cursor, 39) -- última linha do último parágrafo: fica
        r.session:seek(12) -- fim da linha 1 (x = 550)
        local e = pageFor(r, cfg)
        for _ = 1, 3 do e:button("rdown") end
        T.eq(e.cursor, 40) -- a última linha só tem 4 palavras: a mais perto é a última
    end,
    ["página: A lê a partir do cursor"] = function()
        local r, cfg = reader()
        local s = pageFor(r, cfg)
        s:button("rright"); s:button("rright"); s:button("a")
        T.eq(r.session:index(), 6); T.ok(r.session:playing())
    end,
    ["página: rolar puxa o cursor para a tela"] = function()
        local r, cfg = reader(fourLetterWords(720)) -- 60 linhas
        r.session:seek(1)
        local s = pageFor(r, cfg)
        T.eq(s.top, 1)
        s:button("r1")
        T.eq(s.top, 1 + s.visible); T.eq(s.cursor, s.visible * 12 + 1) -- primeira palavra da primeira linha visível
        s:button("l1"); s:button("l1")
        T.eq(s.top, 1); T.eq(s.cursor, (s.visible - 1) * 12 + 1) -- última linha visível
        s:button("rdown"); s:button("rdown")
        T.ok(s.top > 1, "a rolagem devia acompanhar o cursor")
    end,
    ["página: parágrafo maior que WINDOW move a janela com o cursor"] = function()
        local Page = require("page_screen")
        local saved = Page.WINDOW
        Page.WINDOW = 50
        local ok, err = pcall(function()
            local r, cfg = reader(fourLetterWords(120))
            r.session:seek(4)
            local s = pageFor(r, cfg)
            for _ = 1, 60 do s:button("rright") end
            T.eq(s.cursor, 64); T.ok(s.first <= 64 and 64 <= s.last, s.first .. ".." .. s.last)
            for _ = 1, 62 do s:button("rleft") end
            T.eq(s.cursor, 2); T.ok(s.first <= 2, tostring(s.first))
        end)
        Page.WINDOW = saved
        T.ok(ok, err)
    end,
    ["leitura: analógico direito anda uma palavra só pausado"] = function()
        local r = readerFor(sentences())
        r.session:seek(4)
        r:button("rright", false, 10); T.eq(r.session:index(), 5)
        r:button("rleft", false, 20); T.eq(r.session:index(), 4)
        r:button("rup", false, 30); T.eq(r.session:index(), 4)
        r.session:play(200000) -- pausado há muito: a palavra escolhida vale, sem voltar ao começo da frase
        T.eq(r.session:index(), 4)
        r:button("rright", false, 200050); T.eq(r.session:index(), 4)
    end,
    ["imagem: analógico direito move a imagem com zoom"] = function()
        local fake = function() return { getWidth = function() return 2000 end, getHeight = function() return 1000 end } end
        local held = "rright"
        local s = require("image_screen").new({ images = { { n = 1 } }, total = 1, bookPath = "x", load = fake,
            onDone = function() end })
        s.app = { pop = function() end }
        s.ctx = { cfg = {}, held = function(n) return n == held end, theme = function() return {} end }
        s:enter(); s:button("r1"); s:button("r1")
        local cx = s.cx
        s:update(0); s:update(100)
        T.ok(s.cx > cx, "rright devia mover para a direita")
        held = "rdown"
        local cy = s.cy
        s:update(200)
        T.ok(s.cy > cy, "rdown devia mover para baixo")
    end,
    ["página: A volta a ler a partir da palavra marcada"] = function()
        local r, cfg = reader()
        local Page = require("page_screen")
        local s = Page.new(r)
        local popped = false
        s.app = { pop = function() popped = true end }
        s.ctx = { cfg = cfg, now = function() return 5000 end }
        s:enter()
        s:button("a")
        T.ok(popped)
        T.eq(r.session:index(), 4)
        T.ok(r.session:playing(), "devia voltar a ler")
    end,
    ["página: A em outro parágrafo lê do início dele"] = function()
        local r, cfg = reader()
        local s = require("page_screen").new(r)
        s.app = { pop = function() end }
        s.ctx = { cfg = cfg, now = function() return 5000 end }
        s:enter()
        s:button("right")
        s:button("a")
        T.eq(r.session:index(), r.book.paraStarts[2])
        T.ok(r.session:playing())
    end,
    ["leitura: a dica do B diz voltar, ou sair quando aberto direto pelo ES"] = function()
        local Reader = require("reader_screen")
        T.eq(Reader.backLabel({ direct = false }), "voltar")
        T.eq(Reader.backLabel({ direct = true }), "sair")
    end,
    ["carregando: B cancela a preparação do livro"] = function()
        local Loading = require("loading_screen")
        local s = Loading.new({ path = "x.txt", rel = "x.txt", key = "k", title = "X" })
        local popped = false
        s.app = { pop = function() popped = true end }
        s.co = coroutine.create(function() end)
        s:button("b")
        T.ok(popped, "devia voltar")
        T.eq(s.co, nil)
    end,
}
