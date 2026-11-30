-- Ajustes em abas (Leitura · Ritmo · Tela · Sistema): L1/R1 trocam de aba, ↑/↓ escolhem, ←/→ mudam (com prévia
-- ao vivo; na aba Ritmo a prévia lê uma frase de verdade). Grava ao sair com B.
local draw = require("draw")
local theme = require("theme")
local pacing = require("pacing")
local registro = require("registro")

local M = {}
M.__index = M
M.PREVIEW_WORD = "inexplicável"
M.PREVIEW_SENTENCE = "Ele parou, olhou — e disse: inacreditável! Depois, com calma, seguiu em frente."
M.PREVIEW_RESTART_MS = 600
M.ROW_H, M.Y0 = 30, 160
M.TOAST_MS = 2500

local function cycle(list, value, dir)
    local idx = 1
    for i, v in ipairs(list) do if v == value then idx = i end end
    return list[(idx - 1 + dir) % #list + 1]
end

local function step(value, dir, stepSize, lo, hi)
    return math.max(lo, math.min(hi, value + dir * stepSize))
end

local function delayRow(label, key)
    return {
        label = label, key = key,
        value = function(cfg) return cfg[key] .. " ms" end,
        change = function(cfg, dir) cfg[key] = pacing.clampDelay(step(cfg[key], dir, 50, 0, 600)) end,
    }
end

-- Linha de escolha entre opções fixas: { {valor, "Rótulo"}, ... }.
local function choiceRow(label, key, options)
    local values = {}
    for i, o in ipairs(options) do values[i] = o[1] end
    return {
        label = label, key = key,
        value = function(cfg)
            for _, o in ipairs(options) do if o[1] == cfg[key] then return o[2] end end
            return options[1][2]
        end,
        change = function(cfg, dir) cfg[key] = cycle(values, cfg[key], dir) end,
    }
end

local function yesNo(label, key)
    return { label = label, key = key, value = function(cfg) return cfg[key] and "Sim" or "Não" end,
        change = function(cfg) cfg[key] = not cfg[key] end }
end

local function hours(from, to)
    local list = {}
    for h = from, to do list[#list + 1] = { h, h .. "h" } end
    return list
end

-- "Dormir quando largado": o primeiro valor mostra os minutos do ArkOS (~/.config/.TIMEOUT).
local SLEEP = { "sistema", "5", "10", "15", "30", "nunca" }
local sleepRow = {
    label = "Dormir quando largado", key = "sleepAfter",
    value = function(cfg, ctx)
        local v = cfg.sleepAfter
        if v == "nunca" then return "Nunca" end
        if tonumber(v) then return v .. " min" end
        local m = ctx and ctx.power and ctx.power:systemMinutes()
        return m and ("Igual ao sistema (" .. m .. " min)") or "Igual ao sistema"
    end,
    change = function(cfg, dir) cfg.sleepAfter = cycle(SLEEP, cfg.sleepAfter, dir) end,
}

-- "Ao ligar o console": grava o gancho no script do ES; se falhar, o ajuste volta ao que era. O aviso diz o resultado.
local bootRow = choiceRow("Ao ligar o console", "bootMode",
    { { "es", "EmulationStation" }, { "livro", "Leitor: último livro" }, { "biblioteca", "Leitor: biblioteca" } })
bootRow.after = function(screen, cfg, before)
    local hook = screen.ctx.boothook
    if not hook then return end
    local ok, msg = hook.apply(cfg.bootMode)
    if not ok then cfg.bootMode = before end
    screen:showToast(msg)
end

-- Só aparece se o console tem o despertador do RTC.
local function hasRtc(ctx) return ctx and ctx.power and ctx.power:hasRtc() or false end

local VISIBILITY = { { "pausado", "Só pausado" }, { "sempre", "Sempre" }, { "nunca", "Nunca" } }

local NIGHT = { { "", "Desligado" } }
for _, name in ipairs(theme.order) do NIGHT[#NIGHT + 1] = { name, theme.labels[name] } end

local TIMER = { { 0, "Desligado" } }
for _, m in ipairs({ 5, 10, 15, 20, 30, 45, 60 }) do TIMER[#TIMER + 1] = { m, m .. " min" } end

M.TABS = {
    { name = "Leitura", rows = {
        choiceRow("Botão A pausa", "pauseMode", { { "frase", "No fim da frase" }, { "imediata", "Na hora" } }),
        choiceRow("Botão A", "aButton", { { "alterna", "Ler e pausar" }, { "segurar", "Segurar para ler" } }),
        yesNo("Contexto ao retomar", "resumeContext"),
        yesNo("Início suave", "softStart"),
        yesNo("Cartão de capítulo", "chapterCard"),
        yesNo("Pausar no fim do capítulo", "chapterPause"),
        yesNo("Parar em imagens e tabelas", "showImages"),
        choiceRow("Timer de leitura", "readingTimerMin", TIMER),
    } },
    { name = "Ritmo", rows = {
        delayRow("Pausa na pontuação", "punctuationDelayMs"),
        delayRow("Palavras longas", "longWordDelayMs"),
        delayRow("Palavras complexas", "complexWordDelayMs"),
        { label = "Pausa na virada de página", key = "pageDelayMs",
            value = function(cfg) return cfg.pageDelayMs == 0 and "Desligada" or (cfg.pageDelayMs .. " ms") end,
            change = function(cfg, dir) cfg.pageDelayMs = step(cfg.pageDelayMs, dir, 50, 0, 1000) end },
    } },
    { name = "Tela", rows = {
        { label = "Tamanho da fonte", key = "fontSize", value = function(cfg) return tostring(cfg.fontSize) end,
            change = function(cfg, dir) cfg.fontSize = step(cfg.fontSize, dir, 8, 40, 88) end },
        { label = "Fonte", key = "font", value = function(cfg) return (draw.FONTS[cfg.font] or draw.FONTS.literata).label end,
            change = function(cfg, dir) cfg.font = cycle(draw.FONT_ORDER, cfg.font, dir) end },
        { label = "Tema", key = "theme", value = function(cfg) return theme.labels[cfg.theme] or theme.labels.grafite end,
            change = function(cfg, dir) cfg.theme = cycle(theme.order, cfg.theme, dir) end },
        choiceRow("Tema noturno", "nightTheme", NIGHT),
        choiceRow("Noite começa", "nightStart", hours(18, 23)),
        choiceRow("Noite termina", "nightEnd", hours(5, 9)),
        yesNo("Destacar letra de foco", "focusHighlight"),
        { label = "Posição da letra de foco", key = "anchor", value = function(cfg) return cfg.anchor .. "%" end,
            change = function(cfg, dir) cfg.anchor = step(cfg.anchor, dir, 1, 25, 50) end },
        choiceRow("Guias", "guides", { { "discretas", "Discretas" }, { "linhas", "Linhas" }, { "nenhuma", "Nenhuma" } }),
        yesNo("Palavras vizinhas na pausa", "phantomWords"),
        choiceRow("Palavras longas demais", "longWords", { { "dividir", "Dividir" }, { "diminuir", "Diminuir" } }),
        choiceRow("Rodapé", "footer", { { "porcentagem", "Porcentagem" }, { "capitulo", "Tempo do capítulo" },
            { "livro", "Tempo do livro" } }),
        choiceRow("Barra de progresso", "progressBar", { { "livro", "Livro inteiro" }, { "capitulo", "Capítulo atual" } }),
        choiceRow("Mostrar capítulo", "showChapter", VISIBILITY),
        choiceRow("Mostrar progresso", "showProgress", VISIBILITY),
        choiceRow("Mostrar bateria e hora", "showStatus", VISIBILITY),
    } },
    { name = "Sistema", rows = {
        { label = "Botões", action = "botoes" },
        bootRow,
        sleepRow,
        (function()
            local r = choiceRow("Desligar se dormir mais de", "poweroffAfterH",
                { { 0, "Nunca" }, { 6, "6 h" }, { 12, "12 h" }, { 24, "24 h" } })
            r.shown = hasRtc
            return r
        end)(),
        { label = "Data e hora", action = "relogio" },
        { label = "Diagnóstico", action = "diagnostico" },
        yesNo("Capas no EmulationStation", "esCovers"),
        { label = "Remover sistema Livros", action = "remover" },
    } },
}

-- Todas as linhas, em ordem (para procurar por rótulo).
M.ROWS = {}
for _, tab in ipairs(M.TABS) do
    for _, r in ipairs(tab.rows) do M.ROWS[#M.ROWS + 1] = r end
end

function M.new()
    return setmetatable({ tab = 1, selected = 1, top = 1 }, M)
end

function M:enter() self:openTab(self.tab) end

-- Linhas da aba atual que se aplicam a este console.
function M:rows()
    local out = {}
    for _, r in ipairs(M.TABS[self.tab].rows) do
        if not r.shown or r.shown(self.ctx) then out[#out + 1] = r end
    end
    return out
end

function M:openTab(k)
    self.tab, self.selected, self.top = k, 1, 1
    self.preview = nil
end

function M:move(delta)
    local n = #self:rows()
    self.selected = math.max(1, math.min(n, self.selected + delta))
    self.top = draw.scrollTop(self.selected, self.top, self:visibleRows(), n)
end

function M:visibleRows() return math.floor((draw.H - 44 - M.Y0) / M.ROW_H) end

function M:leave()
    self.ctx.store:saveConfig(self.ctx.cfg)
end

function M:button(name)
    local row = self:rows()[self.selected]
    if name == "l1" or name == "r1" then
        self:openTab((self.tab - 1 + (name == "r1" and 1 or -1)) % #M.TABS + 1)
    elseif name == "up" then self:move(-1)
    elseif name == "down" then self:move(1)
    elseif (name == "left" or name == "right") and row.change then
        self:changeRow(row, name == "left" and -1 or 1)
    elseif name == "a" and row.change and not row.action then
        self:changeRow(row, 1)
    elseif name == "a" and row.action == "remover" then
        self:confirmRemove()
    elseif name == "a" and row.action == "botoes" then
        self.app:push(require("controls_screen").new())
    elseif name == "a" and row.action == "relogio" then
        self.app:push(require("clock_screen").new())
    elseif name == "a" and row.action == "diagnostico" then
        self.app:push(require("diag_screen").new())
    elseif name == "b" then self.app:pop()
    end
end

function M:changeRow(row, dir)
    local cfg = self.ctx.cfg
    local before = cfg[row.key]
    row.change(cfg, dir)
    if row.after then row.after(self, cfg, before) end
end

function M:showToast(text)
    self.toast = { text = text, untilT = self.ctx.now() + M.TOAST_MS }
end

-- A prévia da aba Ritmo está sempre lendo.
function M:busy() return M.TABS[self.tab].name == "Ritmo" end

-- Na aba Ritmo, a prévia lê a frase de exemplo com o ritmo de verdade e recomeça 600 ms depois do fim.
function M:update(now)
    if M.TABS[self.tab].name ~= "Ritmo" then return end
    local s = self.preview
    if not s then
        local b = require("bookbuilder").new()
        b:paragraph(M.PREVIEW_SENTENCE)
        s = require("session").new(b:build({ title = "" }), self.ctx.cfg, 1)
        self.preview, self.restartAt = s, nil
        s:play(now)
    end
    s:update(now)
    if s:atEnd() then
        self.restartAt = self.restartAt or (now + M.PREVIEW_RESTART_MS)
        if now >= self.restartAt then
            self.restartAt = nil
            s:play(now)
        end
    end
end

function M:confirmRemove()
    local ctx = self.ctx
    local Message = require("message_screen")
    self.app:push(Message.new(
        "O sistema Livros sai da lista do EmulationStation. Seus livros e o atalho em Ports continuam.",
        {
            title = "Remover sistema Livros?", confirm = "remover", cancel = "cancelar",
            onOk = function()
                local ok = registro.uninstall(ctx.paths, ctx.run)
                ctx.app:push(Message.new(ok
                    and "Sistema Livros removido. Reinicie o EmulationStation: Start › Quit › Restart EmulationStation."
                    or "O sistema Livros não estava registrado, ou não consegui alterar o arquivo."))
            end,
        }))
end

function M:drawPreview(t)
    local cfg = self.ctx.cfg
    local Reader = require("reader_screen")
    local top, bottom = 56, 150
    draw.color(t.surfaceMuted)
    love.graphics.rectangle("fill", draw.MARGIN, top, draw.W - 2 * draw.MARGIN, bottom - top, 8, 8)
    local anchorX = math.floor(draw.W * cfg.anchor / 100 + 0.5)
    draw.color(t.guideFocus)
    love.graphics.setLineWidth(2)
    love.graphics.line(anchorX, top, anchorX, top + 10)
    love.graphics.line(anchorX, bottom - 10, anchorX, bottom)
    local word = self.preview and self.preview:word() or M.PREVIEW_WORD
    local font = Reader.wordFont(cfg, word)
    local pre, fch, post, x = Reader.layoutWord(font, word, anchorX)
    local fg = t.foreground
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.setFont(font)
    love.graphics.print({ fg, pre, cfg.focusHighlight and t.accent or fg, fch, fg, post }, x,
        math.floor((top + bottom) / 2 - font:getHeight() / 2 + 0.5))
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    local labels = {}
    for k, tab in ipairs(M.TABS) do labels[k] = tab.name end
    local rows = self:rows()
    draw.tabs(labels, self.tab, t, self.selected .. "/" .. #rows)
    self:drawPreview(t)
    local f = draw.ui(18)
    draw.list(rows, self.selected, self.top, M.Y0, M.ROW_H, self:visibleRows(), t, function(row, x, y, w, h, selected)
        local ty = y + (h - f:getHeight()) / 2
        if row.action then
            draw.text(f, row.label, x, ty, w, "left", selected and t.accent or t.subtle)
            return
        end
        draw.print(f, row.label, x, ty, selected and t.foreground or t.muted)
        local value = row.value(self.ctx.cfg, self.ctx)
        local vw = f:getWidth(value)
        local vx = x + w - vw - (selected and 18 or 0)
        draw.print(f, value, vx, ty, selected and t.foreground or t.muted)
        if selected then
            draw.triangle(vx - 12, y + h / 2, 10, "left", t.accent)
            draw.triangle(x + w - 6, y + h / 2, 10, "right", t.accent)
        end
    end)
    local row = rows[self.selected]
    if row.action then
        draw.hints({ { "A", row.action == "remover" and "remover…" or "abrir" }, { "ud", "escolher" },
            { "L1/R1", "aba" }, { "B", "voltar" } }, t)
    else
        draw.hints({ { "lr", "mudar" }, { "ud", "escolher" }, { "L1/R1", "aba" }, { "B", "voltar e gravar" } }, t)
    end
    if self.toast and self.ctx.now() < self.toast.untilT then draw.toast(self.toast.text, t) end
end

return M
