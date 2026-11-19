-- Estatísticas de leitura: tempo e palavras por dia, sequência, ppm médio e livros terminados.
local stats = require("stats")
local fsutil = require("fsutil")

local function tempDir()
    local p = os.tmpname()
    os.remove(p)
    assert(fsutil.mkdirp(p))
    return p
end

local function at(y, m, d, h) return os.time({ year = y, month = m, day = d, hour = h or 15 }) end

return {
    ["estatísticas: dia no formato AAAA-MM-DD"] = function()
        T.eq(stats.day(at(2026, 11, 19)), "2026-11-19")
    end,
    ["estatísticas: somas por dia e semana"] = function()
        local s = stats.load(nil)
        s:add("2026-11-19", 1000, 10); s:add("2026-11-19", 500, 5); s:add("2026-11-18", 60000, 300)
        s:add("2026-11-10", 99000, 1)
        local sum = s:summary(at(2026, 11, 19))
        T.eq(sum.todayMs, 1500); T.eq(sum.todayWords, 15)
        T.eq(#sum.week, 7); T.eq(sum.week[7], 1500); T.eq(sum.week[6], 60000); T.eq(sum.weekMs, 61500)
    end,
    ["estatísticas: sequência conta até hoje, ou até ontem se hoje ainda não leu"] = function()
        local s = stats.load(nil)
        for _, d in ipairs({ "2026-11-15", "2026-11-17", "2026-11-18" }) do s:add(d, 60000, 100) end
        s:add("2026-11-16", 59000, 100) -- menos de 1 min não conta
        T.eq(s:summary(at(2026, 11, 19)).streak, 2)
        s:add("2026-11-19", 60000, 1)
        T.eq(s:summary(at(2026, 11, 19)).streak, 3)
        T.eq(s:summary(at(2026, 11, 21)).streak, 0)
    end,
    ["estatísticas: ppm médio dos últimos 30 dias"] = function()
        local s = stats.load(nil)
        s:add("2026-11-19", 5 * 60000, 1500); s:add("2026-11-01", 5 * 60000, 1500)
        s:add("2026-09-01", 60000, 99999) -- fora dos 30 dias
        T.eq(s:summary(at(2026, 11, 19)).avgWpm, 300)
        T.eq(stats.load(nil):summary(at(2026, 11, 19)).avgWpm, 0)
    end,
    ["estatísticas: terminados recentes, do mais novo ao mais antigo, e gravação"] = function()
        local dir = tempDir()
        local s = stats.load(dir)
        s:finish("k1", "Primeiro", at(2026, 10, 1)); s:finish("k2", "Segundo", at(2026, 11, 1))
        s:add("2026-11-19", 1234, 5)
        T.ok(s:save())
        local back = stats.load(dir):summary(at(2026, 11, 19))
        T.eq(back.finished, 2); T.eq(back.recent[1].title, "Segundo"); T.eq(back.recent[2].title, "Primeiro")
        T.eq(back.todayMs, 1234)
    end,
    ["estatísticas: milhares com ponto"] = function()
        T.eq(stats.thousands(7200), "7.200"); T.eq(stats.thousands(217098), "217.098"); T.eq(stats.thousands(12), "12")
    end,
}
