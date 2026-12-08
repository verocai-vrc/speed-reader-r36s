-- Leitor RSVP para o R36S (ArkOS, LÖVE 11.4).
-- Uso: love <pasta do app> [livro]. Sem livro abre a biblioteca; com livro abre direto e o B volta ao ES.
love.filesystem.setRequirePath("lib/?.lua;lib/?/init.lua;ui/?.lua;?.lua")

local appDir = love.filesystem.getSource():gsub("/+$", "")
package.path = appDir .. "/lib/?.lua;" .. appDir .. "/ui/?.lua;" .. package.path

local paths = require("paths")
local store = require("store")
local theme = require("theme")
local input = require("input")
local App = require("app")
local fsutil = require("fsutil")
local power = require("power")
local boothook = require("boothook")
local clock = require("clock")

local ctx, app, inp
local actions, nextActionAt, framesAfterActions
local shotFile
local hourAt = -math.huge -- última leitura da hora para o tema noturno
local dimmedFrom -- brilho bruto de antes do descanso escurecer a tela
local swallowed = {} -- botões cujo aperto só acendeu a tela: a repetição e o soltar também não contam
local statusAt = -math.huge
local drawNow = true -- algo mudou na tela por um botão ou ao acordar: desenhar no próximo quadro

local function now() return math.floor(love.timer.getTime() * 1000) end

local function log(msg)
    io.stderr:write("[leitor] " .. msg .. "\n")
end

local function run(cmd)
    local r = os.execute(cmd .. " >/dev/null 2>&1")
    return r == 0 or r == true
end

-- "a,wait:300,x:down,wait:500,x:up": botão (apertar e soltar), espera em ms, só apertar, só soltar.
local function parseActions(spec)
    local list = {}
    for token in (spec or ""):gmatch("[^,%s]+") do
        local ms = token:match("^wait:(%d+)$")
        local name, edge = token:match("^(.-):(%a+)$")
        if ms then list[#list + 1] = { wait = tonumber(ms) }
        elseif edge == "down" then list[#list + 1] = { button = name }
        elseif edge == "up" then list[#list + 1] = { release = name }
        else list[#list + 1] = { button = token, release = token } end
    end
    return list
end

function love.load(arg)
    love.keyboard.setKeyRepeat(false)
    love.mouse.setVisible(false)
    local p = paths.detect(appDir)
    p.data = os.getenv("LEITOR_DADOS") or p.data
    p.dicts = os.getenv("LEITOR_DICIONARIOS") or p.dicts
    local st = store.new(p.data)
    local cfg = st:loadConfig()
    -- tema noturno: a hora é lida no máximo uma vez por minuto
    local hour = 12
    ctx = {
        paths = p, store = st, cfg = cfg, now = now, log = log, run = run,
        theme = function()
            local t = now()
            if t - hourAt >= 60000 then hourAt, hour = t, tonumber(os.date("%H")) or 12 end
            return theme.get(theme.active(cfg, hour))
        end,
        brightness = require("brightness").new({ run = run }),
        stats = require("stats").load(p.data),
        battery = require("battery").new({ root = os.getenv("LEITOR_BATERIA"), file = p.data .. "/bateria.txt" }),
    }
    -- descanso, acordar e desligar: só no console (no PC não suspende nem mexe no RTC)
    local onDevice = fsutil.exists("/home/ark/.config") and os.getenv("LEITOR_SEM_ENERGIA") ~= "1"
    ctx.power = power.new({ run = run, cfg = cfg, enabled = onDevice,
        rtc = os.getenv("LEITOR_RTC") or (onDevice and power.RTC) or false })
    -- registro de energia (dados/energia.txt) para investigar reinícios: só no console, ou com LEITOR_ENERGIA=1
    local logPower = onDevice or os.getenv("LEITOR_ENERGIA") == "1"
    ctx.powerlog = require("powerlog").new({ file = logPower and (p.data .. "/energia.txt") or nil,
        root = os.getenv("LEITOR_BATERIA") })
    -- data, hora e fuso do sistema (fora do console os comandos não rodam)
    local sysRun = onDevice and run or function() return false end
    ctx.clock = { zoneinfo = clock.ZONEINFO, localtime = os.getenv("LEITOR_LOCALTIME") or clock.LOCALTIME,
        apply = function(req) return clock.apply(req, sysRun) end }
    -- ligar o console direto no leitor (gancho no script do EmulationStation)
    local hookOpts = { abrir = p.app .. "/abrir.sh", run = run, tmp = p.tmp }
    ctx.boothook = {
        apply = function(mode) return boothook.apply(mode, hookOpts) end,
        status = function() return boothook.status(hookOpts) end,
    }
    -- dicionários abertos na primeira consulta de cada idioma
    local dicts = {}
    ctx.dictionaries = { get = function(lang)
        if dicts[lang] == nil then dicts[lang] = require("dictionary").open(p.dicts, lang) or false end
        return dicts[lang] or nil
    end }
    app = App.new(ctx)
    ctx.app = app
    inp = input.new()
    ctx.held = function(name) return inp:isHeld(name) end

    local bookArg
    for _, a in ipairs(arg or {}) do
        if a == "--boot" then ctx.boot = true
        elseif a ~= "" and not a:match("^%-") then bookArg = a end
    end
    if bookArg then
        ctx.direct = true
        app:push(require("loading_screen").new(require("library").itemFor(bookArg, p.books, st)))
    else
        app:push(require("library_screen").new())
        -- aberto pelo boot no "último livro": o livro por cima da biblioteca (B volta à biblioteca)
        local last = cfg.lastBook and (p.books .. "/" .. cfg.lastBook)
        if ctx.boot and cfg.bootMode == "livro" and last and fsutil.exists(last) then
            app:push(require("loading_screen").new(require("library").itemFor(last, p.books, st)))
        end
        if os.getenv("LEITOR_SEM_REGISTRO") ~= "1" then
            local ok, res = pcall(require("registro").ensure, p, run)
            if ok and #res.msgs > 0 then
                app:push(require("message_screen").new(table.concat(res.msgs, "\n\n")))
            elseif not ok then
                log("registro: " .. tostring(res))
            end
        end
    end

    -- uma atualização do ArkOS apagou o gancho: reinstala e avisa; se tirou o ponto do gancho, volta para o ES e avisa
    local okHook, bootMode, hookMsg = pcall(boothook.recheck, cfg.bootMode, hookOpts)
    if okHook then
        if bootMode ~= cfg.bootMode then
            cfg.bootMode = bootMode
            pcall(st.saveConfig, st, cfg)
        end
        if hookMsg then app:push(require("message_screen").new(hookMsg)) end
    else
        log("gancho: " .. tostring(bootMode))
    end

    -- o diagnóstico também vai para o log.txt (bateria, hora, fuso, RTC, suspensão, gancho, dicionários)
    local okDiag, lines = pcall(require("diag").lines, ctx)
    if okDiag then for _, l in ipairs(lines) do log(l) end else log("diagnóstico: " .. tostring(lines)) end
    ctx.powerlog:event("início", nil, ctx.boot and "boot" or (ctx.direct and "livro" or ""))

    -- sem internet o console nunca acerta a hora: relógio claramente errado avisa uma vez
    if clock.looksWrong(tonumber(os.date("%Y")) or 0) then
        app:push(require("message_screen").new("O relógio do console parece errado (" .. os.date("%d/%m/%Y %H:%M") .. ").",
            { confirm = "ajustar", cancel = "ignorar",
                onOk = function() app:push(require("clock_screen").new()) end }))
    end

    actions = parseActions(os.getenv("LEITOR_ACOES"))
    nextActionAt = now() + 300
    shotFile = os.getenv("LEITOR_SCREENSHOT")
end

local function runActions(t)
    while #actions > 0 and t >= nextActionAt do
        local a = table.remove(actions, 1)
        if a.wait then
            nextActionAt = t + a.wait
        else
            if a.button then app:button(a.button, false, t) end
            if a.release then app:release(a.release, t) end
            nextActionAt = t + 120
        end
    end
end

-- O aperto que acende a tela escurecida pelo descanso não chega às telas (nem a repetição, nem o soltar).
local function swallow(e, t)
    if e.name == "quit" then return false end
    if e.release then
        local was = swallowed[e.name]
        swallowed[e.name] = nil
        return was == true
    end
    local lit = ctx.power:activity(t)
    if lit then swallowed[e.name] = true end
    return lit or (e.rep and swallowed[e.name]) or false
end

local function dim()
    dimmedFrom = dimmedFrom or ctx.brightness:raw()
    if dimmedFrom then ctx.brightness:set(0) end
end

local function undim()
    if dimmedFrom then ctx.brightness:set(dimmedFrom) end
    dimmedFrom = nil
end

-- Na tomada? (o status é relido a cada 10 s, também fora da leitura)
local function plugged(t)
    if t - statusAt >= 10000 then
        statusAt = t
        ctx.battery:readStatus()
    end
    return ctx.battery:charging() or ctx.battery:full()
end

-- Descanso do leitor: escurece, acende, grava e suspende, ou desliga depois de dormir demais.
local function rest(t, wall)
    local ev = ctx.power:tick(t, wall, { reading = ctx.readingNow, charging = plugged(t) })
    if ev == "dim" then
        dim()
    elseif ev == "undim" then
        undim()
    elseif ev == "sleep" then
        app:saveAll()
        ctx.battery:save()
        ctx.powerlog:event("dormir")
        undim() -- acorda com a tela normal
        if not ctx.power:suspend() then dim() end
    elseif ev == "poweroff" then
        app:saveAll()
        ctx.battery:save()
        ctx.powerlog:event("desligar", nil, "dormiu demais")
        ctx.power:clearAlarm()
        undim()
        ctx.power:poweroff()
    end
end

-- Erro de Lua: desarma o despertador, acende a tela, grava, e a tela de erro do LÖVE fecha sozinha (ver crash.lua).
love.errorhandler = require("crash").handler({
    default = love.errorhandler or love.errhand,
    log = log,
    clock = function() return love.timer.getTime() end,
    cleanup = {
        function() ctx.powerlog:event("erro") end,
        function() ctx.power:clearAlarm() end,
        function() undim() end,
        function() app:saveAll() end,
        function() ctx.battery:save() end,
    },
})

function love.update()
    local t, wall = now(), os.time()
    local woke = ctx.power:frame(t, wall)
    if woke then
        -- o sistema dormiu: bateria e hora relidas já, botões soltos, leitura pausada
        ctx.battery:sleptFor(woke.slept)
        ctx.battery:refresh()
        hourAt, statusAt = -math.huge, -math.huge
        inp:reset()
        swallowed = {}
        app:wake(woke)
        drawNow = true
        ctx.powerlog:event("acordou", nil, string.format("dormiu %ds", math.floor(woke.slept + 0.5)))
    end
    for _, e in ipairs(inp:poll(t)) do
        drawNow = true
        if not swallow(e, t) then
            if e.release then app:release(e.name, t) else app:button(e.name, e.rep, t) end
        end
    end
    if #actions > 0 then runActions(t) end
    app:update(t)
    ctx.powerlog:tick(t, { reading = ctx.readingNow })
    rest(t, wall)
    if shotFile and #actions == 0 and t >= nextActionAt then
        framesAfterActions = (framesAfterActions or 0) + 1
        if framesAfterActions == 30 then
            local file = shotFile
            shotFile = nil
            love.graphics.captureScreenshot(function(image)
                local f = io.open(file, "wb")
                if f then
                    f:write(image:encode("png"):getString())
                    f:close()
                end
                app:quit()
            end)
        end
    end
end

function love.draw()
    app:draw()
end

-- Laço principal do LÖVE 11 com repouso: com a tela do topo ocupada (lendo, animando, aviso), desenha todo quadro;
-- parada, processa eventos e atualiza a cada 30 ms e só redesenha depois de um botão, de uma troca de tela, quando
-- deixa de estar ocupada, ou uma vez por segundo (relógio e bateria).
local IDLE_S, REDRAW_MS = 0.03, 1000
function love.run()
    if love.load then love.load(love.arg.parseGameArguments(arg), arg) end
    if love.timer then love.timer.step() end
    local lastDraw, wasBusy, lastTop = -math.huge, nil, nil
    return function()
        if love.event then
            love.event.pump()
            for name, a, b, c, d, e, f in love.event.poll() do
                if name == "quit" then
                    if not love.quit or not love.quit() then return a or 0 end
                end
                love.handlers[name](a, b, c, d, e, f)
                -- eixos mexem por ruído do analógico; o que eles fazem chega pelo input (drawNow)
                if name ~= "gamepadaxis" and name ~= "joystickaxis" then drawNow = true end
            end
        end
        local dt = love.timer and love.timer.step() or 0
        if love.update then love.update(dt) end
        local t = now()
        -- a captura de tela conta quadros desenhados: ocupado até ela sair
        local busy = app:busy(t) or #actions > 0 or shotFile ~= nil
        local top = app:top()
        if busy or drawNow or busy ~= wasBusy or top ~= lastTop or t - lastDraw >= REDRAW_MS then
            if love.graphics and love.graphics.isActive() then
                love.graphics.origin()
                love.graphics.clear(love.graphics.getBackgroundColor())
                if love.draw then love.draw() end
                love.graphics.present()
            end
            lastDraw, drawNow = t, false
        end
        wasBusy, lastTop = busy, top
        if love.timer then love.timer.sleep(busy and 0.001 or IDLE_S) end
    end
end

function love.gamepadpressed(_, button) inp:gamepadPressed(button, now()) end
function love.gamepadreleased(_, button) inp:gamepadReleased(button, now()) end
function love.gamepadaxis(_, axis, value) inp:gamepadAxis(axis, value, now()) end
function love.keypressed(key) inp:keyPressed(key, now()) end
function love.keyreleased(key) inp:keyReleased(key, now()) end
function love.focus(focused) if not focused then inp:reset() end end

function love.quit()
    ctx.powerlog:event("saída")
    app:shutdown()
    ctx.battery:save()
    ctx.power:clearAlarm()
    undim()
    -- depois que as telas gravaram o progresso: nomes, descrições e capas no EmulationStation
    if ctx.cfg.esCovers then
        local ok, res = pcall(require("gamelist").sync, ctx.paths.books, ctx.store)
        if not ok or not res then log("gamelist: " .. tostring(res)) end
    end
    return false
end
