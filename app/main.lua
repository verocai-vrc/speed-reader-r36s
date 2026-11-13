-- Leitor RSVP para o R36S (ArkOS, LÖVE 11.4).
-- Uso: love <pasta do app> [livro]. Sem livro abre a biblioteca; com livro abre direto e o B volta ao ES.
love.filesystem.setRequirePath("lib/?.lua;lib/?/init.lua;ui/?.lua;?.lua")

local appDir = love.filesystem.getSource():gsub("/+$", "")
package.path = appDir .. "/lib/?.lua;" .. appDir .. "/ui/?.lua;" .. package.path

local fsutil = require("fsutil")
local paths = require("paths")
local store = require("store")
local theme = require("theme")
local input = require("input")
local App = require("app")

local ctx, app, inp
local actions, nextActionAt, framesAfterActions
local shotFile

local function now() return math.floor(love.timer.getTime() * 1000) end

local function log(msg)
    io.stderr:write("[leitor] " .. msg .. "\n")
end

local function run(cmd)
    local r = os.execute(cmd .. " >/dev/null 2>&1")
    return r == 0 or r == true
end

-- Item para abrir um livro pelo caminho (relativo à pasta de livros quando estiver nela).
local function itemFor(path)
    local normalize = require("normalize")
    local rel = path
    local books = ctx.paths.books .. "/"
    if path:sub(1, #books) == books then rel = path:sub(#books + 1) end
    return { path = path, rel = rel, key = ctx.store:key(rel, fsutil.size(path)), title = normalize.baseName(path) }
end

local function parseActions(spec)
    local list = {}
    for token in (spec or ""):gmatch("[^,%s]+") do
        local ms = token:match("^wait:(%d+)$")
        list[#list + 1] = ms and { wait = tonumber(ms) } or { button = token }
    end
    return list
end

function love.load(arg)
    love.keyboard.setKeyRepeat(false)
    love.mouse.setVisible(false)
    local p = paths.detect(appDir)
    p.data = os.getenv("LEITOR_DADOS") or p.data
    local st = store.new(p.data)
    local cfg = st:loadConfig()
    ctx = {
        paths = p, store = st, cfg = cfg, now = now, log = log, run = run,
        theme = function() return theme.get(cfg.theme) end,
    }
    app = App.new(ctx)
    ctx.app = app
    inp = input.new()

    local bookArg
    for _, a in ipairs(arg or {}) do
        if a ~= "" and not a:match("^%-") then bookArg = a end
    end
    if bookArg then
        ctx.direct = true
        app:push(require("loading_screen").new(itemFor(bookArg)))
    else
        app:push(require("library_screen").new())
        if os.getenv("LEITOR_SEM_REGISTRO") ~= "1" then
            local ok, res = pcall(require("registro").ensure, p, run)
            if ok and #res.msgs > 0 then
                app:push(require("message_screen").new(table.concat(res.msgs, "\n\n")))
            elseif not ok then
                log("registro: " .. tostring(res))
            end
        end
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
            app:button(a.button, false, t)
            nextActionAt = t + 120
        end
    end
end

function love.update()
    local t = now()
    for _, e in ipairs(inp:poll(t)) do app:button(e.name, e.rep, t) end
    if #actions > 0 then runActions(t) end
    app:update(t)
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

function love.gamepadpressed(_, button) inp:gamepadPressed(button, now()) end
function love.gamepadreleased(_, button) inp:gamepadReleased(button) end
function love.gamepadaxis(_, axis, value) inp:gamepadAxis(axis, value, now()) end
function love.keypressed(key) inp:keyPressed(key, now()) end
function love.keyreleased(key) inp:keyReleased(key) end
function love.focus(focused) if not focused then inp:reset() end end

function love.quit()
    app:shutdown()
    return false
end
