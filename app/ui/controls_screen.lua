-- Mapa dos botões: o console desenhado com formas e a ação de cada botão na leitura. Abre pelo item "Botões"
-- dos ajustes (qualquer botão fecha) e aparece por cima da leitura enquanto o Select está segurado.
local draw = require("draw")

local M = {}
M.__index = M

-- Corpo do console e posição de cada controle.
local BODY = { x = 210, y = 112, w = 220, h = 236 }
local SCREEN = { x = 236, y = 126, w = 168, h = 100 }
local DPAD = { x = 248, y = 262 }
local ABXY = { x = 392, y = 262, gap = 17, r = 9 }
local STICK_L, STICK_R = { x = 286, y = 318 }, { x = 354, y = 318 }
local SELECT, START = { x = 296, y = 240 }, { x = 344, y = 240 }

-- { botão, ação, y do texto, ponto do controle }: à esquerda alinhados à direita, à direita alinhados à esquerda.
-- O botão vira um selo (as setas são desenhadas: a fonte não tem os glifos).
local LEFT = {
    { "L2", "capítulo anterior", 62, { 236, 98 } },
    { "L1", "parágrafo anterior", 88, { 236, 108 } },
    { "ud", "velocidade", 236, { DPAD.x, DPAD.y - 16 } },
    { "lr", "frase", 268, { DPAD.x - 16, DPAD.y } },
    { "Select", "marcar a frase", 204, { SELECT.x - 10, SELECT.y } },
    { "L3", "repetir devagar", 330, { STICK_L.x - 12, STICK_L.y } },
}
local RIGHT = {
    { "R2", "próximo capítulo", 62, { 404, 98 } },
    { "R1", "próximo parágrafo", 88, { 404, 108 } },
    { "X", "página · segurar: espiar", 204, { ABXY.x, ABXY.y - ABXY.gap } },
    { "Start", "ajustes", 232, { START.x + 10, START.y } },
    { "Y", "navegar", 256, { ABXY.x - ABXY.gap, ABXY.y } },
    { "A", "ler e pausar", 280, { ABXY.x + ABXY.gap, ABXY.y } },
    { "B", "voltar", 304, { ABXY.x, ABXY.y + ABXY.gap } },
    { "R3", "consultar", 330, { STICK_R.x + 12, STICK_R.y } },
    { "rs", "palavra (pausado)", 356, { STICK_R.x + 10, STICK_R.y + 8 } },
}
M.FOOTER = "Segurar Select: este mapa · Select + cima ou baixo: brilho · Select + Start: sair"

local function badgeW(label)
    if label == "ud" or label == "lr" or label == "rs" then return 30 end
    return math.max(22, draw.ui(14):getWidth(label) + 12)
end

function M.new() return setmetatable({ isControls = true }, M) end

function M:button() self.app:pop() end

local function shoulder(x, y, w, h, t)
    draw.color(t.surfaceActive)
    love.graphics.rectangle("fill", x, y, w, h, 4, 4)
end

-- Desenha o mapa na tela inteira (fundo incluído).
function M.drawMap(t)
    love.graphics.clear(t.background)
    draw.text(draw.ui(22), "Botões na leitura", draw.MARGIN, 18, draw.W - 2 * draw.MARGIN, "center", t.foreground)
    shoulder(BODY.x + 14, BODY.y - 20, 56, 10, t); shoulder(BODY.x + 14, BODY.y - 8, 56, 10, t)
    shoulder(BODY.x + BODY.w - 70, BODY.y - 20, 56, 10, t); shoulder(BODY.x + BODY.w - 70, BODY.y - 8, 56, 10, t)
    draw.color(t.surfaceMuted)
    love.graphics.rectangle("fill", BODY.x, BODY.y, BODY.w, BODY.h, 26, 26)
    draw.color(t.outline)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", BODY.x, BODY.y, BODY.w, BODY.h, 26, 26)
    draw.color(t.background)
    love.graphics.rectangle("fill", SCREEN.x, SCREEN.y, SCREEN.w, SCREEN.h, 4, 4)
    draw.text(draw.ui(15), "leitura", SCREEN.x, SCREEN.y + SCREEN.h / 2 - 9, SCREEN.w, "center", t.subtle)
    draw.color(t.foreground)
    love.graphics.rectangle("fill", DPAD.x - 6, DPAD.y - 18, 12, 36, 2, 2)
    love.graphics.rectangle("fill", DPAD.x - 18, DPAD.y - 6, 36, 12, 2, 2)
    for _, b in ipairs({ { 0, -1, "X" }, { -1, 0, "Y" }, { 1, 0, "A" }, { 0, 1, "B" } }) do
        local bx, by = ABXY.x + b[1] * ABXY.gap, ABXY.y + b[2] * ABXY.gap
        draw.color(b[3] == "A" and t.accent or t.foreground)
        love.graphics.circle("fill", bx, by, ABXY.r)
        local f = draw.ui(12)
        draw.print(f, b[3], bx - f:getWidth(b[3]) / 2, by - f:getHeight() / 2, t.background)
    end
    for _, s in ipairs({ STICK_L, STICK_R }) do
        draw.color(t.outline)
        love.graphics.circle("fill", s.x, s.y, 13)
        draw.color(t.surfaceActive)
        love.graphics.circle("fill", s.x, s.y, 9)
    end
    for _, s in ipairs({ SELECT, START }) do
        draw.color(t.foreground)
        love.graphics.rectangle("fill", s.x - 9, s.y - 3, 18, 6, 3, 3)
    end
    local f = draw.ui(15)
    love.graphics.setLineWidth(1)
    for _, side in ipairs({ { LEFT, true }, { RIGHT, false } }) do
        for _, l in ipairs(side[1]) do
            local badge, text, y, p = l[1], l[2], l[3], l[4]
            local bw = badgeW(badge)
            local w = bw + 6 + f:getWidth(text)
            local tx = side[2] and (BODY.x - 14 - w) or (BODY.x + BODY.w + 14)
            draw.badge(badge, tx, y - 11, t)
            draw.print(f, text, tx + bw + 6, y - f:getHeight() / 2, t.foreground)
            draw.color(t.guide)
            local lx = side[2] and (BODY.x - 8) or (BODY.x + BODY.w + 8)
            love.graphics.line(lx, y, p[1], p[2])
        end
    end
    draw.text(f, M.FOOTER, draw.MARGIN, 384, draw.W - 2 * draw.MARGIN, "center", t.muted)
end

function M:draw()
    local t = self.ctx.theme()
    M.drawMap(t)
    draw.hints({ { "B", "fechar" } }, t)
end

return M
