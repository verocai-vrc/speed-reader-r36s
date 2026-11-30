-- Painel Consultar (R3): a palavra no dicionário português e no inglês, e as notas do livro numa terceira aba.
-- L1/R1 trocam de aba, ↑/↓ rolam, ←/→ trocam de verbete (ou de nota), A e B voltam.
local dictionary = require("dictionary")
local draw = require("draw")

local M = {}
M.__index = M
M.TOP, M.BOTTOM = 62, 430
M.BODY_SIZE, M.HEAD_SIZE = 22, 26
M.INDENT = 24
M.NO_DICT = "Dicionário não instalado. No PC, rode o instalador com os dicionários (veja o README)."
M.SIMILAR = 3

-- opts: word, notes (lista ou nil), noteStart, lang ("pt"/"en"), tab (aba inicial, opcional), onLang(lang),
-- onFound(resultado, lang).
function M.new(opts)
    return setmetatable({ opts = opts }, M)
end

function M:enter()
    local o = self.opts
    self.tabs = { "pt", "en" }
    if o.notes and #o.notes > 0 then self.tabs[#self.tabs + 1] = "nota" end
    local start = o.tab or ((o.notes and #o.notes > 0) and "nota" or o.lang or "pt")
    self.tab = 1
    for k, name in ipairs(self.tabs) do if name == start then self.tab = k end end
    self:showTab()
end

function M:current() return self.tabs[self.tab] end

-- Monta as linhas da aba atual.
function M:showTab()
    local name = self:current()
    self.message, self.similar, self.entries = nil, {}, {}
    if name == "nota" then
        local notes = self.opts.notes
        self.k = math.max(1, math.min(self.notesK or self.opts.noteStart or #notes, #notes))
        self.notesK = self.k
    else
        local d = self.ctx.dictionaries and self.ctx.dictionaries.get(name)
        if not d then
            self.message = M.NO_DICT
        else
            local res = d:lookup(self.opts.word)
            self.entries = res.entries
            if #res.entries == 0 then
                self.message = "Nenhuma definição para «" .. (dictionary.normalize(self.opts.word) or self.opts.word) .. "»"
                self.similar = d:neighbors(self.opts.word, M.SIMILAR)
            elseif self.opts.onFound and not (self.reported and self.reported[name]) then
                -- conta a palavra uma vez por idioma enquanto o painel está aberto
                self.reported = self.reported or {}
                self.reported[name] = true
                self.opts.onFound(res, name)
            end
        end
        self.k = 1
    end
    self:layout()
end

local function addWrapped(rows, font, text, x, color, hang)
    local width = draw.W - 2 * draw.MARGIN - 8 - x
    local lines = draw.wrap(font, text, width)
    if hang and hang > 0 and #lines > 1 then
        -- recuo pendurado: a continuação alinha com o texto depois do "1. "
        local first = lines[1]
        local rest = text:sub(#first + 1):gsub("^%s+", "")
        rows[#rows + 1] = { text = first, font = font, x = x, color = color }
        for _, l in ipairs(draw.wrap(font, rest, width - hang)) do
            rows[#rows + 1] = { text = l, font = font, x = x + hang, color = color }
        end
        return
    end
    for _, l in ipairs(lines) do rows[#rows + 1] = { text = l, font = font, x = x, color = color } end
end

-- Linhas desenháveis: { text, font, x, color, right?, gap? }.
function M:layout()
    local cfg = self.ctx.cfg or {}
    local body = draw.font(cfg.font, M.BODY_SIZE)
    local head = draw.font(cfg.font, M.HEAD_SIZE)
    local small = draw.ui(18)
    local ipa = draw.font("andika", 18) -- a fonte da interface não tem os símbolos do alfabeto fonético
    local rows = {}
    if self:current() == "nota" then
        local note = self.opts.notes[self.k] or {}
        rows[#rows + 1] = { text = (note.label and note.label ~= "") and ("Nota " .. note.label) or "Nota",
            font = small, x = 0, color = "accent" }
        addWrapped(rows, body, note.text or "", 0, "foreground")
    elseif self.message then
        addWrapped(rows, draw.ui(20), self.message, 0, "muted")
        if #self.similar > 0 then
            rows[#rows + 1] = { gap = 10 }
            addWrapped(rows, draw.ui(20), "Parecidas: " .. table.concat(self.similar, ", "), 0, "subtle")
        end
    else
        local e = self.entries[self.k]
        local headRow = { text = e.head, font = head, x = 0, color = "foreground" }
        rows[#rows + 1] = headRow
        for line in (e.text .. "\n"):gmatch("([^\n]*)\n") do
            local pron = line:match("^~ (.*)$")
            local class = line:match("^# (.*)$")
            if pron then
                headRow.right = pron
            elseif class then
                rows[#rows + 1] = { gap = 6 }
                rows[#rows + 1] = { text = class, font = small, x = 0, color = "accent" }
            elseif line ~= "" then
                local spaces = #line:match("^( *)")
                local depth = math.floor(spaces / 3)
                local text = line:sub(spaces + 1)
                local marker = text:match("^(%w+%. )") or ""
                addWrapped(rows, body, text, depth * M.INDENT, "foreground", body:getWidth(marker))
            end
        end
        if headRow.right and head:getWidth(e.head) + ipa:getWidth(headRow.right) + 16 > draw.W - 2 * draw.MARGIN then
            -- pronúncia comprida: vai para a linha de baixo
            table.insert(rows, 2, { text = headRow.right, font = ipa, x = 0, color = "subtle" })
            headRow.right = nil
        end
        headRow.rightFont = ipa
    end
    for _, r in ipairs(rows) do r.h = r.gap or math.floor(r.font:getHeight() * 1.3) end
    self.rows, self.top = rows, 1
end

-- Linhas que cabem a partir de `top`.
function M:fits(top)
    local y, n = M.TOP, 0
    for k = top, #self.rows do
        y = y + self.rows[k].h
        if y > M.BOTTOM then break end
        n = n + 1
    end
    return n
end

function M:scroll(d)
    local last = #self.rows
    while last > 1 and self:fits(last - 1) > #self.rows - last + 1 do last = last - 1 end
    self.top = math.max(1, math.min(self.top + d, last))
end

function M:count()
    if self:current() == "nota" then return #self.opts.notes end
    return #self.entries
end

function M:button(name)
    if name == "l1" or name == "r1" then
        local k = self.tab + (name == "r1" and 1 or -1)
        if k >= 1 and k <= #self.tabs then
            if self:current() == "nota" then self.notesK = self.k end
            self.tab = k
            local now = self:current()
            if now ~= "nota" and self.opts.onLang then self.opts.onLang(now) end
            self:showTab()
        end
    elseif name == "up" or name == "down" then self:scroll(name == "down" and 1 or -1)
    elseif (name == "left" or name == "right") and self:count() > 1 then
        local k = self.k + (name == "right" and 1 or -1)
        if k >= 1 and k <= self:count() then
            self.k = k
            if self:current() == "nota" then self.notesK = k end
            self:layout()
        end
    elseif name == "a" or name == "b" then self.app:pop()
    end
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    local labels = {}
    for _, name in ipairs(self.tabs) do labels[#labels + 1] = dictionary.LABELS[name] or "Nota" end
    draw.tabs(labels, self.tab, t, dictionary.normalize(self.opts.word) or self.opts.word)
    local y = M.TOP
    local shown = 0
    for k = self.top, #self.rows do
        local r = self.rows[k]
        if y + r.h > M.BOTTOM then break end
        if r.text then
            draw.print(r.font, r.text, draw.MARGIN + r.x, y, t[r.color])
            if r.right then
                local rw = r.rightFont:getWidth(r.right)
                draw.print(r.rightFont, r.right, draw.W - draw.MARGIN - 8 - rw,
                    y + (r.font:getHeight() - r.rightFont:getHeight()) / 2, t.subtle)
            end
        end
        y = y + r.h
        shown = shown + 1
    end
    local scrolls = shown < #self.rows
    if scrolls then
        local trackH = M.BOTTOM - M.TOP
        local thumbH = math.max(18, trackH * shown / #self.rows)
        local thumbY = M.TOP + (trackH - thumbH) * ((self.top - 1) / math.max(1, #self.rows - shown))
        draw.color(t.progressTrack)
        love.graphics.rectangle("fill", draw.W - 8, M.TOP, 3, trackH)
        draw.color(t.subtle)
        love.graphics.rectangle("fill", draw.W - 8, thumbY, 3, thumbH)
    end
    local hints = { { "L1/R1", "aba" } }
    if scrolls then hints[#hints + 1] = { "ud", "rolar" } end
    if self:count() > 1 then
        hints[#hints + 1] = { "lr", (self:current() == "nota" and "nota " or "verbete ") .. self.k .. "/" .. self:count() }
    end
    hints[#hints + 1] = { "B", "voltar" }
    draw.hints(hints, t)
end

return M
