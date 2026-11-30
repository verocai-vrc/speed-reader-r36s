-- Brilho da tela: /sys/class/backlight/<o primeiro>/brightness, em passos de 10% do máximo, nunca abaixo de 5%.
-- Grava direto (a regra do udev do firmware dá escrita ao grupo video) ou, sem permissão, com sudo -n tee.
local fsutil = require("fsutil")

local M = {}
M.ROOT = "/sys/class/backlight"
M.STEP, M.MIN = 0.10, 0.05

local B = {}
B.__index = B

-- opts.dir: pasta do backlight (testes); opts.root: onde procurar; opts.run(cmd) → ok, para o sudo.
function M.new(opts)
    opts = opts or {}
    local dir = opts.dir
    if not dir then
        local root = opts.root or M.ROOT
        local names = fsutil.list(root) or {}
        table.sort(names)
        if names[1] then dir = root .. "/" .. names[1] end
    end
    return setmetatable({ dir = dir, run = opts.run }, B)
end

local function readNumber(path)
    local data = fsutil.readAll(path)
    return data and tonumber(data:match("%d+")) or nil
end

function B:raw()
    if not self.dir then return nil end
    local value, max = readNumber(self.dir .. "/brightness"), readNumber(self.dir .. "/max_brightness")
    if not value or not max or max <= 0 then return nil end
    return value, max
end

local function pct(value, max) return math.floor(value / max * 100 + 0.5) end

function B:get()
    local value, max = self:raw()
    return value and pct(value, max) or nil
end

-- Grava o valor bruto `target` (entre 5% e o máximo). Devolve a nova porcentagem, ou nil sem backlight.
function B:set(target)
    local _, max = self:raw()
    if not max then return nil end
    target = math.max(math.ceil(max * M.MIN), math.min(max, math.floor(target + 0.5)))
    local path = self.dir .. "/brightness"
    local f = io.open(path, "w")
    local ok = f and f:write(tostring(target)) and true
    if f then f:close() end
    if not ok and self.run then
        ok = self.run("echo " .. target .. " | sudo -n tee " .. fsutil.shellQuote(path))
    end
    if not ok then return nil end
    return pct(target, max)
end

-- Sobe (dir = 1) ou desce (-1) um passo. Devolve a nova porcentagem, ou nil sem backlight.
function B:step(dir)
    local value, max = self:raw()
    if not value then return nil end
    return self:set(value + dir * max * M.STEP)
end

return M
