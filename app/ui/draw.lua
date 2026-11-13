-- Primitivas de desenho: fontes (com reserva CJK), texto cortado, ícones e barras.
local M = {}

M.W, M.H = 640, 480
M.MARGIN = 20

M.FONTS = {
    atkinson = { label = "Atkinson Hyperlegible", file = "fonts/atkinson-hyperlegible/AtkinsonHyperlegible-Regular.ttf" },
    literata = { label = "Literata", file = "fonts/literata/Literata-Regular.ttf" },
    andika = { label = "Andika", file = "fonts/andika/Andika-Regular.ttf" },
    opendyslexic = { label = "OpenDyslexic", file = "fonts/opendyslexic/OpenDyslexic-Regular.ttf" },
}
M.FONT_ORDER = { "atkinson", "literata", "opendyslexic" }
local CJK_FILE = "fonts/noto-serif-japanese/NotoSerifJP-Regular.otf"

local fonts, cjkFonts = {}, {}
local cjkData

local function cjkFont(size)
    if cjkFonts[size] == nil then
        cjkFonts[size] = false
        if love.filesystem.getInfo(CJK_FILE) then
            local ok, font = pcall(function()
                cjkData = cjkData or love.filesystem.newFileData(CJK_FILE)
                return love.graphics.newFont(love.font.newTrueTypeRasterizer(cjkData, size))
            end)
            if ok then cjkFonts[size] = font end
        end
    end
    return cjkFonts[size] or nil
end

function M.font(name, size)
    local def = M.FONTS[name] or M.FONTS.atkinson
    local key = def.file .. ":" .. size
    local f = fonts[key]
    if not f then
        f = love.graphics.newFont(def.file, size)
        local fallback = cjkFont(size)
        if fallback then f:setFallbacks(fallback) end
        fonts[key] = f
    end
    return f
end

function M.ui(size) return M.font("atkinson", size) end

function M.color(c, alpha)
    love.graphics.setColor(c[1], c[2], c[3], alpha or 1)
end

-- Corta `text` com reticências para caber em `maxW`.
function M.fit(font, text, maxW)
    if font:getWidth(text) <= maxW then return text end
    local utf8util = require("utf8util")
    local ell = "…"
    local s = text
    while #s > 0 do
        s = s:sub(1, utf8util.lastStart(s) - 1)
        if font:getWidth(s .. ell) <= maxW then return s .. ell end
    end
    return ell
end

function M.print(font, text, x, y, color, alpha)
    love.graphics.setFont(font)
    M.color(color, alpha)
    love.graphics.print(text, math.floor(x + 0.5), math.floor(y + 0.5))
    return font:getWidth(text)
end

-- Texto alinhado ("left", "center", "right") dentro de [x, x+w], cortado se preciso.
function M.text(font, text, x, y, w, align, color, alpha)
    text = M.fit(font, text, w)
    local tw = font:getWidth(text)
    local tx = x
    if align == "center" then tx = x + (w - tw) / 2 elseif align == "right" then tx = x + w - tw end
    M.print(font, text, tx, y, color, alpha)
    return tw
end

-- Triângulo cheio apontando para dir ("right", "left", "up", "down"), centrado em (x, y).
function M.triangle(x, y, size, dir, color)
    M.color(color)
    local h = size / 2
    local pts
    if dir == "right" then pts = { x - h * 0.8, y - h, x + h, y, x - h * 0.8, y + h }
    elseif dir == "left" then pts = { x + h * 0.8, y - h, x - h, y, x + h * 0.8, y + h }
    elseif dir == "up" then pts = { x - h, y + h * 0.8, x, y - h, x + h, y + h * 0.8 }
    else pts = { x - h, y - h * 0.8, x, y + h, x + h, y - h * 0.8 } end
    love.graphics.polygon("fill", pts)
end

function M.battery(x, y, pct, theme)
    M.color(theme.subtle)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", x, y, 30, 15, 2, 2)
    love.graphics.rectangle("fill", x + 30, y + 4, 3, 7)
    local fill = math.max(0, math.min(1, pct / 100))
    M.color(pct <= 15 and theme.accent or theme.subtle)
    love.graphics.rectangle("fill", x + 3, y + 3, 24 * fill, 9)
end

function M.progressBar(x, y, w, h, frac, theme)
    M.color(theme.progressTrack)
    love.graphics.rectangle("fill", x, y, w, h, h / 2, h / 2)
    local fw = math.max(h, w * math.max(0, math.min(1, frac)))
    M.color(theme.accent)
    love.graphics.rectangle("fill", x, y, fw, h, h / 2, h / 2)
end

-- Selo de botão ("A", "L1", "Start", ou os ícones "ud", "lr") e devolve a largura usada.
function M.badge(label, x, y, theme)
    local f = M.ui(15)
    if label == "ud" or label == "lr" then
        M.color(theme.subtle)
        love.graphics.setLineWidth(2)
        love.graphics.rectangle("line", x, y, 30, 22, 5, 5)
        if label == "ud" then
            M.triangle(x + 15, y + 6, 8, "up", theme.subtle)
            M.triangle(x + 15, y + 16, 8, "down", theme.subtle)
        else
            M.triangle(x + 9, y + 11, 8, "left", theme.subtle)
            M.triangle(x + 21, y + 11, 8, "right", theme.subtle)
        end
        return 30
    end
    local w = math.max(22, f:getWidth(label) + 12)
    M.color(theme.subtle)
    love.graphics.rectangle("fill", x, y, w, 22, 5, 5)
    M.print(f, label, x + (w - f:getWidth(label)) / 2, y + (22 - f:getHeight()) / 2, theme.background)
    return w
end

-- Barra de dicas no rodapé: { {"A", "ler"}, {"B", "voltar"} }.
function M.hints(list, theme, y)
    y = y or (M.H - 34)
    local f = M.ui(17)
    local x = M.MARGIN
    for _, h in ipairs(list) do
        local bw = M.badge(h[1], x, y, theme)
        M.print(f, h[2], x + bw + 6, y + (22 - f:getHeight()) / 2, theme.subtle)
        x = x + bw + 6 + f:getWidth(h[2]) + 18
    end
end

function M.header(title, theme, right)
    local f, small = M.ui(22), M.ui(18)
    local rw = right and small:getWidth(right) or 0
    local w = M.W - 2 * M.MARGIN - (right and (rw + 16) or 0)
    M.text(f, title, M.MARGIN, 14, w, "left", theme.foreground)
    if right then M.print(small, right, M.W - M.MARGIN - rw, 18, theme.subtle) end
    M.color(theme.outline)
    love.graphics.setLineWidth(1)
    love.graphics.line(M.MARGIN, 48, M.W - M.MARGIN, 48)
end

-- Lista rolável. `rows` = itens; `render(item, x, y, w, h, selected)`.
function M.list(rows, selected, top, y0, rowH, visible, theme, render)
    for k = 0, visible - 1 do
        local i = top + k
        local item = rows[i]
        if not item then break end
        local y = y0 + k * rowH
        if i == selected then
            M.color(theme.surfaceActive)
            love.graphics.rectangle("fill", M.MARGIN - 8, y, M.W - 2 * M.MARGIN + 16, rowH - 4, 6, 6)
            M.color(theme.accent)
            love.graphics.rectangle("fill", M.MARGIN - 8, y, 4, rowH - 4, 2, 2)
        end
        render(item, M.MARGIN + 4, y, M.W - 2 * M.MARGIN - 8, rowH - 4, i == selected)
    end
    if #rows > visible then
        local trackH = visible * rowH - 8
        local thumbH = math.max(18, trackH * visible / #rows)
        local thumbY = y0 + (trackH - thumbH) * ((top - 1) / math.max(1, #rows - visible))
        M.color(theme.progressTrack)
        love.graphics.rectangle("fill", M.W - 8, y0, 3, trackH)
        M.color(theme.subtle)
        love.graphics.rectangle("fill", M.W - 8, thumbY, 3, thumbH)
    end
end

-- Ajusta `top` para manter `selected` visível.
function M.scrollTop(selected, top, visible, count)
    if selected < top then top = selected end
    if selected > top + visible - 1 then top = selected - visible + 1 end
    return math.max(1, math.min(top, math.max(1, count - visible + 1)))
end

-- Quebra `text` em linhas que cabem em `w`.
function M.wrap(font, text, w)
    local _, lines = font:getWrap(text, w)
    return lines
end

return M
