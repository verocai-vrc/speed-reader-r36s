-- Estatísticas (Y na biblioteca): hoje, barras dos últimos 7 dias, semana, sequência, ppm médio e livros
-- terminados. B volta.
local draw = require("draw")
local stats = require("stats")

local M = {}
M.__index = M
M.WEEKDAYS = { "D", "S", "T", "Q", "Q", "S", "S" }

function M.new() return setmetatable({ isStats = true }, M) end

function M:enter()
    local s = self.ctx.stats or stats.load(self.ctx.store and self.ctx.store.dir)
    self.now = os.time()
    self.sum = s:summary(self.now)
end

function M:button(name)
    if name == "b" or name == "a" then self.app:pop() end
end

-- minutesText é de tempo que falta (no mínimo 1 min); aqui zero é zero.
local function minutes(ms) return ms <= 0 and "0 min" or require("reader_screen").minutesText(ms) end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    draw.header("Estatísticas", t)
    local sum = self.sum
    local big, f, small = draw.ui(26), draw.ui(17), draw.ui(14)
    local x = draw.MARGIN
    draw.print(small, "HOJE", x, 62, t.accent)
    local today = sum.todayMs > 0 and (minutes(sum.todayMs) .. " · " .. stats.thousands(sum.todayWords) .. " palavras")
        or "nada lido ainda"
    draw.print(big, today, x, 80, t.foreground)

    -- barras dos últimos 7 dias
    local chartX, chartY, chartW, chartH = x, 132, 300, 120
    local most = 60000
    for _, ms in ipairs(sum.week) do most = math.max(most, ms) end
    local bw = math.floor(chartW / 7) - 10
    local noonT = os.date("*t", self.now)
    noonT.hour = 12
    local noon = os.time(noonT)
    for k, ms in ipairs(sum.week) do
        local bx = chartX + (k - 1) * (bw + 10)
        local h = math.floor((chartH - 20) * ms / most + 0.5)
        draw.color(t.progressTrack)
        love.graphics.rectangle("fill", bx, chartY, bw, chartH - 20, 4, 4)
        if h > 0 then
            draw.color(k == 7 and t.accent or t.muted)
            love.graphics.rectangle("fill", bx, chartY + chartH - 20 - h, bw, h, 4, 4)
        end
        local wd = M.WEEKDAYS[tonumber(os.date("%w", noon - (7 - k) * 86400)) + 1]
        draw.text(small, wd, bx, chartY + chartH - 14, bw, "center", k == 7 and t.foreground or t.subtle)
    end

    -- números ao lado do gráfico
    local nx = chartX + chartW + 20
    local lines = {
        -- já em maiúsculas: string.upper não muda letras acentuadas
        { "SEMANA", minutes(sum.weekMs) },
        { "SEQUÊNCIA", sum.streak == 1 and "1 dia" or (sum.streak .. " dias") },
        { "MÉDIA (30 DIAS)", sum.avgWpm > 0 and (sum.avgWpm .. " ppm") or "—" },
    }
    for k, l in ipairs(lines) do
        local y = chartY - 4 + (k - 1) * 42
        draw.print(small, l[1], nx, y, t.subtle)
        draw.print(f, l[2], nx, y + 16, t.foreground)
    end

    -- terminados
    local y = 272
    draw.print(small, "LIVROS TERMINADOS: " .. sum.finished, x, y, t.accent)
    y = y + 22
    if #sum.recent == 0 then
        draw.print(f, "Nenhum ainda.", x, y, t.subtle)
    end
    for _, r in ipairs(sum.recent) do
        local date = os.date("%d/%m/%Y", r.time)
        local dw = small:getWidth(date)
        draw.text(f, r.title, x, y, draw.W - 2 * draw.MARGIN - dw - 16, "left", t.foreground)
        draw.print(small, date, draw.W - draw.MARGIN - dw, y + 3, t.subtle)
        y = y + 24
    end
    draw.hints({ { "B", "voltar" } }, t)
end

return M
