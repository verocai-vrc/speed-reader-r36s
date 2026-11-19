-- Ajustes: ↑/↓ escolhe, ←/→ muda (com prévia ao vivo). Grava ao sair com B.
local draw = require("draw")
local theme = require("theme")
local pacing = require("pacing")
local registro = require("registro")

local M = {}
M.__index = M
M.PREVIEW_WORD = "inexplicável"
M.ROW_H, M.Y0 = 30, 160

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
        label = label,
        value = function(cfg) return cfg[key] .. " ms" end,
        change = function(cfg, dir) cfg[key] = pacing.clampDelay(step(cfg[key], dir, 50, 0, 600)) end,
    }
end

-- Linha de escolha entre opções fixas: { {valor, "Rótulo"}, ... }.
local function choiceRow(label, key, options)
    local values = {}
    for i, o in ipairs(options) do values[i] = o[1] end
    return {
        label = label,
        value = function(cfg)
            for _, o in ipairs(options) do if o[1] == cfg[key] then return o[2] end end
            return options[1][2]
        end,
        change = function(cfg, dir) cfg[key] = cycle(values, cfg[key], dir) end,
    }
end

local VISIBILITY = { { "pausado", "Só pausado" }, { "sempre", "Sempre" }, { "nunca", "Nunca" } }

M.ROWS = {
    { label = "Tamanho da fonte", value = function(cfg) return tostring(cfg.fontSize) end,
        change = function(cfg, dir) cfg.fontSize = step(cfg.fontSize, dir, 8, 40, 88) end },
    { label = "Fonte", value = function(cfg) return (draw.FONTS[cfg.font] or draw.FONTS.literata).label end,
        change = function(cfg, dir) cfg.font = cycle(draw.FONT_ORDER, cfg.font, dir) end },
    { label = "Tema", value = function(cfg) return theme.labels[cfg.theme] or theme.labels.grafite end,
        change = function(cfg, dir) cfg.theme = cycle(theme.order, cfg.theme, dir) end },
    { label = "Destacar letra de foco", value = function(cfg) return cfg.focusHighlight and "Sim" or "Não" end,
        change = function(cfg) cfg.focusHighlight = not cfg.focusHighlight end },
    { label = "Posição da letra de foco", value = function(cfg) return cfg.anchor .. "%" end,
        change = function(cfg, dir) cfg.anchor = step(cfg.anchor, dir, 1, 25, 50) end },
    choiceRow("Guias", "guides", { { "discretas", "Discretas" }, { "linhas", "Linhas" }, { "nenhuma", "Nenhuma" } }),
    { label = "Palavras vizinhas na pausa", value = function(cfg) return cfg.phantomWords and "Sim" or "Não" end,
        change = function(cfg) cfg.phantomWords = not cfg.phantomWords end },
    choiceRow("Botão A pausa", "pauseMode", { { "frase", "No fim da frase" }, { "imediata", "Na hora" } }),
    choiceRow("Rodapé", "footer", { { "porcentagem", "Porcentagem" }, { "capitulo", "Tempo do capítulo" },
        { "livro", "Tempo do livro" } }),
    choiceRow("Mostrar capítulo", "showChapter", VISIBILITY),
    choiceRow("Mostrar progresso", "showProgress", VISIBILITY),
    choiceRow("Mostrar bateria e hora", "showStatus", VISIBILITY),
    delayRow("Pausa na pontuação", "punctuationDelayMs"),
    delayRow("Palavras longas", "longWordDelayMs"),
    delayRow("Palavras complexas", "complexWordDelayMs"),
    { label = "Parar em imagens e tabelas", value = function(cfg) return cfg.showImages and "Sim" or "Não" end,
        change = function(cfg) cfg.showImages = not cfg.showImages end },
    { label = "Pausa na virada de página",
        value = function(cfg) return cfg.pageDelayMs == 0 and "Desligada" or (cfg.pageDelayMs .. " ms") end,
        change = function(cfg, dir) cfg.pageDelayMs = step(cfg.pageDelayMs, dir, 50, 0, 1000) end },
    { label = "Remover sistema Livros", action = "remover" },
}

function M.new()
    return setmetatable({ selected = 1, top = 1 }, M)
end

function M:move(delta)
    self.selected = math.max(1, math.min(#M.ROWS, self.selected + delta))
    self.top = draw.scrollTop(self.selected, self.top, self:visibleRows(), #M.ROWS)
end

function M:visibleRows() return math.floor((draw.H - 44 - M.Y0) / M.ROW_H) end

function M:leave()
    self.ctx.store:saveConfig(self.ctx.cfg)
end

function M:button(name)
    local row = M.ROWS[self.selected]
    if name == "up" then self:move(-1)
    elseif name == "down" then self:move(1)
    elseif name == "l1" then self:move(-self:visibleRows())
    elseif name == "r1" then self:move(self:visibleRows())
    elseif (name == "left" or name == "right") and row.change then
        row.change(self.ctx.cfg, name == "left" and -1 or 1)
    elseif name == "a" and row.change and not row.action then
        row.change(self.ctx.cfg, 1)
    elseif name == "a" and row.action == "remover" then
        self:confirmRemove()
    elseif name == "b" then self.app:pop()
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
    local font = Reader.wordFont(cfg, M.PREVIEW_WORD)
    local pre, fch, post, x = Reader.layoutWord(font, M.PREVIEW_WORD, anchorX)
    local fg = t.foreground
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.setFont(font)
    love.graphics.print({ fg, pre, cfg.focusHighlight and t.accent or fg, fch, fg, post }, x,
        math.floor((top + bottom) / 2 - font:getHeight() / 2 + 0.5))
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    draw.header("Ajustes", t, self.selected .. "/" .. #M.ROWS)
    self:drawPreview(t)
    local f = draw.ui(18)
    draw.list(M.ROWS, self.selected, self.top, M.Y0, M.ROW_H, self:visibleRows(), t, function(row, x, y, w, h, selected)
        local ty = y + (h - f:getHeight()) / 2
        if row.action then
            draw.text(f, row.label, x, ty, w, "left", selected and t.accent or t.subtle)
            return
        end
        draw.print(f, row.label, x, ty, selected and t.foreground or t.muted)
        local value = row.value(self.ctx.cfg)
        local vw = f:getWidth(value)
        local vx = x + w - vw - (selected and 18 or 0)
        draw.print(f, value, vx, ty, selected and t.foreground or t.muted)
        if selected then
            draw.triangle(vx - 12, y + h / 2, 10, "left", t.accent)
            draw.triangle(x + w - 6, y + h / 2, 10, "right", t.accent)
        end
    end)
    local row = M.ROWS[self.selected]
    if row.action then
        draw.hints({ { "A", "remover…" }, { "ud", "escolher" }, { "B", "voltar" } }, t)
    else
        draw.hints({ { "lr", "mudar" }, { "ud", "escolher" }, { "B", "voltar e gravar" } }, t)
    end
end

return M
