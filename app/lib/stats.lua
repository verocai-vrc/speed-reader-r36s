-- Estatísticas de leitura em dados/estatisticas.txt (formato do store): por dia, tempo lendo e palavras
-- ("d.AAAA-MM-DD.ms", "d.AAAA-MM-DD.w"); por livro, quando terminou ("f.<chave>" = "hora|título").
local fsutil = require("fsutil")
local store = require("store")

local M = {}
M.STREAK_MIN_MS = 60000
M.AVG_DAYS = 30
M.RECENT = 5

local S = {}
S.__index = S

function M.day(time) return os.date("%Y-%m-%d", time) end

-- 7200 → "7.200"
function M.thousands(n)
    local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1."):reverse()
    return (s:gsub("^%.", ""))
end

-- Tempo que falta: "faltam 3h10", "faltam 12 min", "fim".
function M.remaining(ms)
    local minutes = math.ceil(ms / 60000)
    if minutes >= 60 then return string.format("faltam %dh%02d", math.floor(minutes / 60), minutes % 60) end
    if minutes <= 0 then return "fim" end
    return "faltam " .. minutes .. " min"
end

local function file(dataDir) return dataDir .. "/estatisticas.txt" end

function M.load(dataDir)
    local self = setmetatable({ dir = dataDir, days = {}, finished = {} }, S)
    local t = dataDir and store.parse(fsutil.readAll(file(dataDir))) or nil
    for k, v in pairs(t or {}) do
        local day, field = k:match("^d%.(%d%d%d%d%-%d%d%-%d%d)%.(%a+)$")
        if day and type(v) == "number" then
            local d = self:dayEntry(day)
            if field == "ms" then d.ms = v elseif field == "w" then d.words = v end
        else
            local key = k:match("^f%.(.+)$")
            local time, title = tostring(v):match("^(%d+)|(.*)$")
            if key and time then self.finished[key] = { time = tonumber(time), title = title } end
        end
    end
    return self
end

function S:dayEntry(day)
    local d = self.days[day]
    if not d then
        d = { ms = 0, words = 0 }
        self.days[day] = d
    end
    return d
end

function S:add(day, ms, words)
    local d = self:dayEntry(day)
    d.ms, d.words = d.ms + (ms or 0), d.words + (words or 0)
    self.dirty = true
end

-- Livro terminado agora (uma releitura terminada atualiza a data).
function S:finish(key, title, time)
    self.finished[key] = { time = time, title = title or "" }
    self.dirty = true
end

function S:save()
    if not self.dir then return false end
    local t = {}
    for day, d in pairs(self.days) do
        t["d." .. day .. ".ms"], t["d." .. day .. ".w"] = d.ms, d.words
    end
    for key, f in pairs(self.finished) do t["f." .. key] = string.format("%d|%s", f.time or 0, f.title or "") end
    local ok = fsutil.writeAtomic(file(self.dir), store.serialize(t))
    if ok then self.dirty = false end
    return ok
end

function S:get(day) return self.days[day] or { ms = 0, words = 0 } end

function S:summary(today)
    -- meio-dia de hoje: voltar 24 h por dia não pula nem repete dias na troca de horário de verão
    local noonT = os.date("*t", today)
    noonT.hour, noonT.min, noonT.sec = 12, 0, 0
    local noon = os.time(noonT)
    local function dayAgo(k) return M.day(noon - k * 86400) end
    local todayD = self:get(dayAgo(0))
    local week, weekMs = {}, 0
    for k = 6, 0, -1 do
        local ms = self:get(dayAgo(k)).ms
        week[#week + 1] = ms
        weekMs = weekMs + ms
    end
    local streak, k = 0, 0
    if todayD.ms < M.STREAK_MIN_MS then k = 1 end
    while self:get(dayAgo(k)).ms >= M.STREAK_MIN_MS do
        streak, k = streak + 1, k + 1
    end
    local ms, words = 0, 0
    for j = 0, M.AVG_DAYS - 1 do
        local d = self:get(dayAgo(j))
        ms, words = ms + d.ms, words + d.words
    end
    local recent = {}
    for _, f in pairs(self.finished) do recent[#recent + 1] = f end
    table.sort(recent, function(a, b) return (a.time or 0) > (b.time or 0) end)
    local count = #recent
    for j = #recent, M.RECENT + 1, -1 do recent[j] = nil end
    return { todayMs = todayD.ms, todayWords = todayD.words, week = week, weekMs = weekMs, streak = streak,
        avgWpm = ms > 0 and math.floor(words / (ms / 60000) + 0.5) or 0, finished = count, recent = recent }
end

return M
