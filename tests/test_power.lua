-- Energia: descanso (escurece e suspende quando largado), acordar e desligar depois de dormir demais.
local power = require("power")
local fsutil = require("fsutil")

-- `run` falso: anota os comandos; `results` diz o que devolver para os que contêm um trecho (padrão: true).
local function fakeRun(results)
    local log = {}
    local run = function(cmd)
        log[#log + 1] = cmd
        for part, r in pairs(results or {}) do
            if cmd:find(part, 1, true) then return r end
        end
        return true
    end
    return run, log
end

local function tmpDir()
    local p = os.tmpname()
    os.remove(p)
    assert(fsutil.mkdirp(p))
    return p
end

local function fakeRtc()
    local dir = tmpDir()
    assert(fsutil.writeAtomic(dir .. "/wakealarm", "\n"))
    return dir
end

local NO_FILE, NO_RTC = "/nao/existe/.TIMEOUT", "/nao/existe/rtc0"

-- O comando que arma o despertador: zera e grava "+segundos" (relativo ao relógio do próprio RTC) num sudo só;
-- lendo, roda em segundo plano para não travar o quadro.
local function armed(rtc, seconds, background)
    local q = fsutil.shellQuote(rtc .. "/wakealarm")
    local cmd = "sudo -n sh -c " .. fsutil.shellQuote("echo 0 > " .. q .. " && echo +" .. seconds .. " > " .. q)
    return background and (cmd .. " >/dev/null 2>&1 &") or cmd
end

local function new(cfg, run, opts)
    opts = opts or {}
    return power.new({ run = run or fakeRun(), cfg = cfg, timeoutFile = opts.timeoutFile or NO_FILE,
        rtc = opts.rtc or NO_RTC })
end

-- Eventos de tick de `from` a `to` ms, de segundo em segundo: { [t] = evento }.
local function ticks(p, from, to, state)
    local out = {}
    for t = from, to, 1000 do
        local e = p:tick(t, math.floor(t / 1000), state or {})
        if e then out[#out + 1] = t .. ":" .. e end
    end
    return table.concat(out, ",")
end

local function count(log, part)
    local n = 0
    for _, cmd in ipairs(log) do if cmd:find(part, 1, true) then n = n + 1 end end
    return n
end

return {
    ["acorda: relógio de parede pulou"] = function()
        local p = new({ sleepAfter = "5", poweroffAfterH = 0 })
        T.eq(p:frame(1000, 100), nil)
        T.eq(p:frame(2016, 101), nil)
        T.eq(p:frame(14016, 113), nil) -- quadro demorado (12 s), sem dormir
        local w = p:frame(14032, 3713)
        T.ok(w and math.abs(w.slept - 3600) < 1, w and w.slept)
        T.eq(p:frame(14048, 3713), nil)
        T.eq(p:frame(14064, 100), nil) -- relógio acertado para trás não é sono
    end,
    ["não dorme lendo; escurece 30 s antes; dorme no tempo"] = function()
        local p = new({ sleepAfter = "5", poweroffAfterH = 0 })
        T.eq(ticks(p, 0, 600000, { reading = true }), "")
        -- a leitura parou sozinha em 600 s: a contagem começa ali
        T.eq(ticks(p, 601000, 1000000), "870000:dim,900000:sleep")
        -- largado desde o início, sem ler
        p = new({ sleepAfter = "5", poweroffAfterH = 0 })
        T.eq(ticks(p, 0, 300000), "270000:dim,300000:sleep")
    end,
    ["carregando só escurece"] = function()
        local p = new({ sleepAfter = "5", poweroffAfterH = 0 })
        T.eq(ticks(p, 0, 3600000, { charging = true }), "270000:dim")
        -- tirou da tomada: já passou do tempo, dorme
        T.eq(p:tick(3601000, 3601, {}), "sleep")
    end,
    ["botão no escuro volta o brilho e é engolido"] = function()
        local p = new({ sleepAfter = "5", poweroffAfterH = 0 })
        T.eq(p:activity(1000), false)
        T.eq(ticks(p, 1000, 271000), "271000:dim")
        T.eq(p:activity(280000), true)
        T.eq(p:tick(280016, 280, {}), "undim")
        T.eq(p:activity(281000), false)
        -- a contagem recomeçou no botão
        T.eq(ticks(p, 282000, 600000), "551000:dim,581000:sleep")
    end,
    ["suspensão que falha não vira laço"] = function()
        local run, log = fakeRun({ ["systemctl suspend"] = false })
        local p = new({ sleepAfter = "5", poweroffAfterH = 0 }, run)
        T.eq(ticks(p, 0, 300000), "270000:dim,300000:sleep")
        T.eq(p:suspend(), false)
        T.eq(count(log, "sudo -n systemctl suspend"), 1)
        -- continua escuro (o botão só acende) e a próxima tentativa espera o tempo inteiro
        T.eq(ticks(p, 301000, 600000), "600000:sleep")
        -- suspensão que volta na hora: o mesmo, sem laço
        p = new({ sleepAfter = "5", poweroffAfterH = 0 })
        T.eq(ticks(p, 0, 300000), "270000:dim,300000:sleep")
        T.eq(p:suspend(), true)
        T.eq(p:frame(300016, 300), nil)
        T.eq(ticks(p, 301000, 600000), "570000:dim,600000:sleep")
    end,
    ["sem sudo, só escurece"] = function()
        local run, log = fakeRun({ ["sudo"] = false })
        local p = new({ sleepAfter = "5", poweroffAfterH = 0 }, run)
        T.eq(ticks(p, 0, 3600000), "270000:dim")
        T.eq(count(log, "sudo -n true"), 1)
        T.eq(count(log, "systemctl suspend"), 0)
    end,
    ["igual ao sistema lê o .TIMEOUT"] = function()
        local dir = tmpDir()
        local file = dir .. "/.TIMEOUT"
        assert(fsutil.writeAtomic(file, "7\n"))
        local p = new({ sleepAfter = "sistema" }, nil, { timeoutFile = file })
        T.eq(p:timeoutMs(), 420000); T.eq(p:systemMinutes(), 7)
        T.eq(new({ sleepAfter = "sistema" }):timeoutMs(), 600000)
        T.eq(new({ sleepAfter = "sistema" }):systemMinutes(), 10)
        T.eq(new({ sleepAfter = "15" }):timeoutMs(), 900000)
        T.eq(new({ sleepAfter = "nunca" }):timeoutMs(), nil)
        assert(fsutil.writeAtomic(file, "0\n"))
        T.eq(new({ sleepAfter = "sistema" }, nil, { timeoutFile = file }):timeoutMs(), 600000)
        -- "nunca": nem escurece
        T.eq(ticks(new({ sleepAfter = "nunca" }), 0, 3600000), "")
    end,
    ["despertador regravado a cada minuto e desliga depois de dormir demais"] = function()
        local rtc = fakeRtc()
        local run, log = fakeRun()
        local p = new({ sleepAfter = "nunca", poweroffAfterH = 12 }, run, { rtc = rtc })
        T.ok(p:hasRtc())
        local q = fsutil.shellQuote(rtc .. "/wakealarm")
        T.eq(p:tick(0, 1000, {}), nil)
        T.eq(#log, 1); T.eq(log[1], armed(rtc, 12 * 3600))
        T.eq(p:tick(30000, 1030, {}), nil); T.eq(#log, 1)
        T.eq(p:tick(60000, 1060, { reading = true }), nil); T.eq(#log, 2)
        T.eq(log[2], armed(rtc, 12 * 3600, true))
        -- o despertador acordou o console: grava e desliga
        p:frame(60000, 1060)
        local w = p:frame(60016, 1060 + 12 * 3600 - 60)
        T.ok(w)
        T.eq(p:tick(60032, 1060 + 12 * 3600 - 60, {}), "poweroff")
        T.eq(p:poweroff(), true); T.eq(log[#log], "sudo -n systemctl poweroff")
        -- dormiu 1 h: segue e reprograma na hora
        p = new({ sleepAfter = "nunca", poweroffAfterH = 12 }, run, { rtc = rtc })
        p:tick(0, 1000, {})
        p:frame(10000, 1010)
        T.ok(p:frame(10016, 1010 + 3600))
        local before = #log
        T.eq(p:tick(10032, 1010 + 3600, {}), nil)
        T.eq(#log, before + 1); T.eq(log[#log], armed(rtc, 12 * 3600))
        -- acordado à mão muito depois da hora (o despertador não funcionou): não desliga
        p = new({ sleepAfter = "nunca", poweroffAfterH = 12 }, run, { rtc = rtc })
        p:frame(0, 1000)
        T.ok(p:frame(16, 1000 + 13 * 3600))
        T.eq(p:tick(32, 1000 + 13 * 3600, {}), nil)
        -- ao sair, limpa (também logo depois de acordar, antes de reprogramar)
        p:clearAlarm(); T.eq(log[#log], "echo 0 | sudo -n tee " .. q)
        p = new({ sleepAfter = "nunca", poweroffAfterH = 12 }, run, { rtc = rtc })
        p:tick(0, 1000, {}); p:frame(10000, 1010); p:frame(10016, 1010 + 3600)
        before = #log
        p:clearAlarm(); T.eq(#log, before + 1); T.eq(log[#log], "echo 0 | sudo -n tee " .. q)
        p:clearAlarm(); T.eq(#log, before + 1)
        -- "Nunca": sem despertador e sem desligar
        local run2, log2 = fakeRun()
        p = new({ sleepAfter = "nunca", poweroffAfterH = 0 }, run2, { rtc = rtc })
        p:frame(0, 1000); p:frame(16, 1000 + 12 * 3600 - 60)
        T.eq(p:tick(32, 1000 + 12 * 3600 - 60, {}), nil); T.eq(#log2, 0)
    end,
    ["sem RTC, sem desligar"] = function()
        local run, log = fakeRun()
        local p = new({ sleepAfter = "nunca", poweroffAfterH = 12 }, run)
        T.eq(p:hasRtc(), false)
        p:frame(0, 1000); p:frame(16, 1000 + 12 * 3600 - 60)
        T.eq(p:tick(32, 1000 + 12 * 3600 - 60, {}), nil)
        p:clearAlarm()
        T.eq(#log, 0)
    end,
    ["acertar o relógio não conta como sono"] = function()
        local p = new({ sleepAfter = "nunca", poweroffAfterH = 0 })
        p:frame(1000, 100)
        p:resync()
        T.eq(p:frame(1016, 100 + 12 * 3600), nil)
        T.ok(p:frame(1032, 100 + 24 * 3600))
    end,
    ["desligado fora do console: nada roda"] = function()
        local run, log = fakeRun()
        local p = power.new({ run = run, cfg = { sleepAfter = "5", poweroffAfterH = 12 }, timeoutFile = NO_FILE,
            rtc = fakeRtc(), enabled = false })
        T.eq(ticks(p, 0, 3600000), "")
        p:clearAlarm()
        T.eq(p:suspend(), false)
        T.eq(#log, 0)
    end,
}
