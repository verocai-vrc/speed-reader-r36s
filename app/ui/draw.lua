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
M.FONT_ORDER = { "literata", "atkinson", "andika", "opendyslexic" }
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

-- Ícone da bateria; `state` "charging" desenha um raio por cima da carga, "full" desenha cheio.
function M.battery(x, y, pct, theme, state)
    M.color(theme.subtle)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", x, y, 30, 15, 2, 2)
    love.graphics.rectangle("fill", x + 30, y + 4, 3, 7)
    local fill = state == "full" and 1 or math.max(0, math.min(1, pct / 100))
    M.color((pct <= 15 and state == nil) and theme.accent or theme.subtle)
    love.graphics.rectangle("fill", x + 3, y + 3, 24 * fill, 9)
    if state == "charging" then
        -- raio dentro do contorno, com borda na cor do fundo para aparecer sobre a carga e sobre o vazio
        local bolt = { x + 17.5, y + 2.5, x + 10, y + 8, x + 14.5, y + 8, x + 12.5, y + 12.5, x + 20, y + 7,
            x + 15.5, y + 7 }
        M.color(theme.background)
        love.graphics.setLineWidth(2)
        love.graphics.polygon("line", bolt)
        M.color(theme.accent)
        for _, tri in ipairs(love.math.triangulate(bolt)) do love.graphics.polygon("fill", tri) end
    end
end

function M.progressBar(x, y, w, h, frac, theme)
    M.color(theme.progressTrack)
    love.graphics.rectangle("fill", x, y, w, h, h / 2, h / 2)
    local fw = math.max(h, w * math.max(0, math.min(1, frac)))
    M.color(theme.accent)
    love.graphics.rectangle("fill", x, y, fw, h, h / 2, h / 2)
end

-- Selo de botão ("A", "L1", "Start", ou os ícones "ud", "lr") discreto; devolve a largura usada.
function M.badge(label, x, y, theme)
    local f = M.ui(14)
    if label == "ud" or label == "lr" then
        M.color(theme.surfaceActive)
        love.graphics.rectangle("fill", x, y, 30, 22, 6, 6)
        if label == "ud" then
            M.triangle(x + 15, y + 6, 8, "up", theme.muted)
            M.triangle(x + 15, y + 16, 8, "down", theme.muted)
        else
            M.triangle(x + 9, y + 11, 8, "left", theme.muted)
            M.triangle(x + 21, y + 11, 8, "right", theme.muted)
        end
        return 30
    end
    if label == "rs" then
        -- analógico direito: o círculo do analógico com um R dentro
        local small = M.ui(11)
        M.color(theme.surfaceActive)
        love.graphics.rectangle("fill", x, y, 30, 22, 6, 6)
        M.color(theme.muted)
        love.graphics.setLineWidth(1.5)
        love.graphics.circle("line", x + 15, y + 11, 8)
        M.print(small, "R", x + 15 - small:getWidth("R") / 2, y + 11 - small:getHeight() / 2, theme.muted)
        return 30
    end
    local w = math.max(22, f:getWidth(label) + 12)
    M.color(theme.surfaceActive)
    love.graphics.rectangle("fill", x, y, w, 22, 6, 6)
    M.print(f, label, x + (w - f:getWidth(label)) / 2, y + (22 - f:getHeight()) / 2, theme.muted)
    return w
end

-- Barra de dicas no rodapé: { {"A", "ler"}, {"B", "voltar"} }.
function M.hints(list, theme, y)
    y = y or (M.H - 34)
    local f = M.ui(16)
    local x = M.MARGIN
    for _, h in ipairs(list) do
        local bw = M.badge(h[1], x, y, theme)
        M.print(f, h[2], x + bw + 7, y + (22 - f:getHeight()) / 2, theme.subtle)
        x = x + bw + 7 + f:getWidth(h[2]) + 20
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

-- Cabeçalho com abas (a ativa sublinhada na cor de destaque) e um texto opcional à direita.
function M.tabs(labels, active, theme, right)
    local f, small = M.ui(20), M.ui(18)
    local x = M.MARGIN
    for k, label in ipairs(labels) do
        local w = f:getWidth(label)
        M.print(f, label, x, 16, k == active and theme.foreground or theme.subtle)
        if k == active then
            M.color(theme.accent)
            love.graphics.rectangle("fill", x, 44, w, 3, 1, 1)
        end
        x = x + w + 22
    end
    if right then M.print(small, right, M.W - M.MARGIN - small:getWidth(right), 18, theme.subtle) end
    M.color(theme.outline)
    love.graphics.setLineWidth(1)
    love.graphics.line(M.MARGIN, 48, M.W - M.MARGIN, 48)
end

-- Capa do livro em w×h: a imagem ajustada e centrada, ou um retângulo na cor de destaque com as iniciais.
function M.cover(image, title, x, y, w, h, theme)
    if image then
        local s = math.min(w / image:getWidth(), h / image:getHeight())
        local iw, ih = image:getWidth() * s, image:getHeight() * s
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(image, math.floor(x + (w - iw) / 2 + 0.5), math.floor(y + (h - ih) / 2 + 0.5), 0, s, s)
        return
    end
    M.color(theme.accent)
    love.graphics.rectangle("fill", x, y, w, h, 3, 3)
    local initials = {}
    for word in (title or ""):gmatch("[^%s%p]+") do
        local first = word:match("^[%z\1-\127\194-\244][\128-\191]*")
        if first then initials[#initials + 1] = first:upper() end
        if #initials == 2 then break end
    end
    local f = M.ui(math.max(12, math.floor(h * 0.3)))
    M.text(f, table.concat(initials), x, y + (h - f:getHeight()) / 2, w, "center", theme.onAccent)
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

-- Texto de leitura (string ou lista colorida) com itálico desenhado: inclinação kx em torno do meio da linha.
M.ITALIC_KX = -0.2
function M.wordPrint(font, colored, x, y, italic)
    love.graphics.setFont(font)
    if italic then
        local h = font:getHeight() / 2
        love.graphics.print(colored, x, y + h, 0, 1, 1, 0, h, M.ITALIC_KX, 0)
    else
        love.graphics.print(colored, x, y)
    end
end

-- Aviso curto numa pílula no alto, no centro.
function M.toast(text, theme)
    local f = M.ui(18)
    local w, h = f:getWidth(text) + 36, f:getHeight() + 14
    local x, y = math.floor((M.W - w) / 2), 44
    M.color(theme.surfaceActive)
    love.graphics.rectangle("fill", x, y, w, h, h / 2, h / 2)
    M.color(theme.outline)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", x, y, w, h, h / 2, h / 2)
    M.print(f, text, x + 18, y + 7, theme.foreground)
end

-- Nível (brilho) numa pílula no alto: o texto e uma barra com `frac` preenchido.
function M.level(text, frac, theme)
    local f = M.ui(18)
    local w, h = 220, f:getHeight() + 30
    local x, y = math.floor((M.W - w) / 2), 44
    M.color(theme.surfaceActive)
    love.graphics.rectangle("fill", x, y, w, h, 12, 12)
    M.text(f, text, x, y + 7, w, "center", theme.foreground)
    M.progressBar(x + 20, y + h - 12, w - 40, 4, frac, theme)
end

-- Ponto de nota no alto, à direita de uma palavra de altura h que termina em x; ocupa noteDotW(h) px.
local function dotR(h) return math.max(3, h * 0.07) end
function M.noteDotW(h) return 2 * dotR(h) + 4 end
function M.noteDot(x, y, h, theme)
    M.color(theme.accent)
    love.graphics.circle("fill", x + 2 + dotR(h), y + h * 0.28, dotR(h))
end

-- Quebra `text` em linhas que cabem em `w`.
function M.wrap(font, text, w)
    local _, lines = font:getWrap(text, w)
    return lines
end

return M
