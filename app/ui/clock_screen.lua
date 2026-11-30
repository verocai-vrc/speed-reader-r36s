-- Ajustes › Sistema › Data e hora: dia, mês, ano, hora, minuto e fuso. ↑/↓ escolhem o campo, ←/→ mudam (com
-- repetição), A aplica, B sai sem mudar. Embaixo, a data escolhida e como fica em UTC.
local clock = require("clock")
local draw = require("draw")

local M = {}
M.__index = M
M.FIELDS = { "dia", "mes", "ano", "hora", "minuto", "fuso" }
M.LABELS = { dia = "Dia", mes = "Mês", ano = "Ano", hora = "Hora", minuto = "Minuto", fuso = "Fuso" }
M.MONTHS = { "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro",
    "novembro", "dezembro" }
M.YEAR_MIN, M.YEAR_MAX = 2020, 2099
M.ROW_H, M.Y0 = 34, 66
M.TOAST_MS = 3000

-- opts (testes): time (epoch para começar), zones ({ {id, nome} }), zone (fuso atual).
function M.new(opts)
    return setmetatable({ opts = opts or {}, selected = 1 }, M)
end

local function daysIn(month, year)
    if month == 2 then
        local leap = (year % 4 == 0 and year % 100 ~= 0) or year % 400 == 0
        return leap and 29 or 28
    end
    return ({ 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 })[month]
end

function M:enter()
    local o, c = self.opts, self.ctx.clock or {}
    local now = os.date("*t", o.time or os.time())
    self.values = { dia = now.day, mes = now.month, ano = now.year, hora = now.hour, minuto = now.min }
    self.zones = {}
    for _, z in ipairs(o.zones or clock.available(c.zoneinfo)) do self.zones[#self.zones + 1] = z end
    local current = o.zone
    if current == nil and not o.zones then current = clock.currentZone(c.localtime) end
    self.oldZone = current
    self.zoneK = nil
    for k, z in ipairs(self.zones) do if z[1] == current then self.zoneK = k end end
    if current and not self.zoneK then
        -- fuso fora da lista: continua sendo opção, com o nome do arquivo
        self.zones[#self.zones + 1] = { current, current }
        self.zoneK = #self.zones
    end
    if not self.zoneK then
        self.zoneK = #self.zones
        for k, z in ipairs(self.zones) do if z[1] == "Etc/UTC" then self.zoneK = k end end
    end
    self.utcKey = nil
end

function M:zone()
    local z = self.zones[self.zoneK]
    return z and z[1] or nil
end

local function wrap(v, lo, hi, d)
    return (v - lo + d) % (hi - lo + 1) + lo
end

function M:change(d)
    local v, field = self.values, M.FIELDS[self.selected]
    if field == "dia" then v.dia = wrap(v.dia, 1, daysIn(v.mes, v.ano), d)
    elseif field == "mes" then v.mes = wrap(v.mes, 1, 12, d)
    elseif field == "ano" then v.ano = math.max(M.YEAR_MIN, math.min(M.YEAR_MAX, v.ano + d))
    elseif field == "hora" then v.hora = wrap(v.hora, 0, 23, d)
    elseif field == "minuto" then v.minuto = wrap(v.minuto, 0, 59, d)
    elseif field == "fuso" and #self.zones > 0 then self.zoneK = wrap(self.zoneK, 1, #self.zones, d)
    end
    v.dia = math.min(v.dia, daysIn(v.mes, v.ano)) -- 31/01 → fevereiro: 28 ou 29
end

function M:fields()
    local v = self.values
    return { v.ano, v.mes, v.dia, v.hora, v.minuto }
end

-- Epoch da data escolhida no fuso escolhido (guardado enquanto nada muda: cada cálculo roda o `date`).
function M:epoch()
    local v = self.values
    local key = table.concat(self:fields(), ",") .. "," .. tostring(self:zone())
    if self.utcKey ~= key then
        self.utcKey = key
        self.utcEpoch = self:zone() and clock.epochFor(self:fields(), self:zone()) or nil
    end
    return self.utcEpoch, v
end

function M:utcText()
    local e = self:epoch()
    return "Em UTC: " .. (e and os.date("!%d/%m/%Y %H:%M", e) or "—")
end

function M:showToast(text)
    self.toast = { text = text, untilT = self.ctx.now() + M.TOAST_MS }
end

function M:apply()
    local epoch = self:epoch()
    local zone = self:zone()
    if not epoch or not zone then return self:showToast("Data inválida. Nada foi alterado.") end
    local c = self.ctx.clock
    if not c or not c.apply then return self:showToast(clock.FAILED) end
    local ok, msg = c.apply({ epoch = epoch, zone = zone, oldZone = self.oldZone })
    if ok then
        self.oldZone = zone
        if self.ctx.power then self.ctx.power:resync() end -- o salto do relógio não é sono
    end
    self:showToast(msg)
end

function M:button(name)
    if name == "up" then self.selected = math.max(1, self.selected - 1)
    elseif name == "down" then self.selected = math.min(#M.FIELDS, self.selected + 1)
    elseif name == "left" or name == "right" then self:change(name == "left" and -1 or 1)
    elseif name == "a" then self:apply()
    elseif name == "b" then self.app:pop()
    end
end

function M:valueText(field)
    local v = self.values
    if field == "mes" then return string.format("%02d · %s", v.mes, M.MONTHS[v.mes]) end
    if field == "fuso" then
        local z = self.zones[self.zoneK]
        return z and z[2] or "—"
    end
    if field == "ano" then return tostring(v.ano) end
    return string.format("%02d", v[field])
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    draw.header("Data e hora", t)
    local f = draw.ui(20)
    draw.list(M.FIELDS, self.selected, 1, M.Y0, M.ROW_H, #M.FIELDS, t, function(field, x, y, w, h, selected)
        local ty = y + (h - f:getHeight()) / 2
        draw.print(f, M.LABELS[field], x, ty, selected and t.foreground or t.muted)
        local value = self:valueText(field)
        local vw = f:getWidth(value)
        local vx = x + w - vw - (selected and 18 or 0)
        draw.print(f, value, vx, ty, selected and t.foreground or t.muted)
        if selected then
            draw.triangle(vx - 12, y + h / 2, 10, "left", t.accent)
            draw.triangle(x + w - 6, y + h / 2, 10, "right", t.accent)
        end
    end)
    local v = self.values
    local y = M.Y0 + #M.FIELDS * M.ROW_H + 14
    draw.text(draw.ui(30), string.format("%02d/%02d/%04d  %02d:%02d", v.dia, v.mes, v.ano, v.hora, v.minuto),
        draw.MARGIN, y, draw.W - 2 * draw.MARGIN, "center", t.foreground)
    draw.text(draw.ui(18), self:utcText(), draw.MARGIN, y + 46, draw.W - 2 * draw.MARGIN, "center", t.subtle)
    draw.hints({ { "lr", "mudar" }, { "ud", "escolher" }, { "A", "aplicar" }, { "B", "voltar" } }, t)
    if self.toast and self.ctx.now() < self.toast.untilT then draw.toast(self.toast.text, t) end
end

return M
