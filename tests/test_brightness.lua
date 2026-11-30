-- Brilho da tela pelo backlight do Linux, numa pasta falsa.
local brightness = require("brightness")
local fsutil = require("fsutil")

local function fakeBacklight(value, max)
    local p = os.tmpname()
    os.remove(p)
    assert(fsutil.mkdirp(p))
    assert(fsutil.writeAtomic(p .. "/brightness", value .. "\n"))
    assert(fsutil.writeAtomic(p .. "/max_brightness", max .. "\n"))
    return p
end

local function read(dir) return tonumber((fsutil.readAll(dir .. "/brightness"):match("%d+"))) end

return {
    ["brilho: lê a porcentagem e sobe 10% do máximo"] = function()
        local dir = fakeBacklight(100, 255)
        local b = brightness.new({ dir = dir })
        T.eq(b:get(), 39)
        T.eq(b:step(1), 49)
        T.eq(read(dir), 126)
    end,
    ["brilho: nunca abaixo de 5% nem acima do máximo"] = function()
        local dir = fakeBacklight(20, 255)
        local b = brightness.new({ dir = dir })
        b:step(-1); T.eq(read(dir), 13)
        b:step(-1); T.eq(read(dir), 13)
        assert(fsutil.writeAtomic(dir .. "/brightness", "250\n"))
        T.eq(b:step(1), 100); T.eq(read(dir), 255)
    end,
    ["brilho: set grava o valor exato, nunca abaixo de 5%"] = function()
        local dir = fakeBacklight(100, 255)
        local b = brightness.new({ dir = dir })
        T.eq(b:set(0), 5); T.eq(read(dir), 13)
        T.eq(b:set(100), 39); T.eq(read(dir), 100)
        T.eq(b:set(999), 100); T.eq(read(dir), 255)
        T.eq(brightness.new({ dir = "/nao/existe" }):set(10), nil)
    end,
    ["brilho: sem backlight, nil"] = function()
        local b = brightness.new({ dir = "/nao/existe" })
        T.eq(b:get(), nil); T.eq(b:step(1), nil)
        T.eq(brightness.new({ root = "/nao/existe" }):get(), nil)
    end,
}
