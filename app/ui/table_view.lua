-- Tabela de dados desenhada em grade: colunas com a largura do conteúdo (até maxColW, com quebra de linha),
-- linhas finas e cabeçalho em destaque.
local utf8util = require("utf8util")

local M = {}
M.PAD_X, M.PAD_Y = 8, 6

-- Quebra o texto em linhas de até w px: por palavras; palavra maior que w é cortada por letras.
local function wrap(font, text, w)
    local lines, line = {}, ""
    local function pushWord(word)
        while font:getWidth(word) > w do
            local cut = 0
            for pos in utf8util.iter(word) do
                if pos > 1 and font:getWidth(word:sub(1, pos - 1)) > w then break end
                cut = pos - 1
            end
            if cut < 1 then
                local _, nxt = utf8util.decodeAt(word, 1)
                cut = nxt - 1
            end
            -- o último candidato pode ter passado: recua até caber
            while cut > 1 and font:getWidth(word:sub(1, cut)) > w do cut = utf8util.lastStart(word:sub(1, cut)) - 1 end
            lines[#lines + 1] = word:sub(1, cut)
            word = word:sub(cut + 1)
        end
        line = word
    end
    for word in (text or ""):gmatch("%S+") do
        if line == "" then pushWord(word)
        elseif font:getWidth(line .. " " .. word) <= w then line = line .. " " .. word
        else
            lines[#lines + 1] = line
            pushWord(word)
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    return lines
end
M.wrap = wrap

-- rows = { {célula, ...}, ... }. Devolve { colW, rowH, width, height, lines[r][c] = {linhas} }.
function M.layout(rows, font, maxColW)
    local cols = 0
    for _, row in ipairs(rows) do cols = math.max(cols, #row) end
    local colW = {}
    for c = 1, cols do
        local w = 0
        for _, row in ipairs(rows) do
            if row[c] then w = math.max(w, font:getWidth(row[c])) end
        end
        colW[c] = math.min(maxColW, w)
    end
    local lineH = math.floor(font:getHeight() * 1.2)
    local lines, rowH, height = {}, {}, 0
    for r, row in ipairs(rows) do
        lines[r] = {}
        local most = 1
        for c = 1, cols do
            lines[r][c] = row[c] and wrap(font, row[c], math.max(1, colW[c])) or {}
            most = math.max(most, #lines[r][c])
        end
        rowH[r] = most * lineH + 2 * M.PAD_Y
        height = height + rowH[r]
    end
    local width = 0
    for c = 1, cols do width = width + colW[c] + 2 * M.PAD_X end
    return { colW = colW, rowH = rowH, width = width, height = height, lines = lines, lineH = lineH }
end

-- Desenha a tabela com o canto em (x, y). As `head` primeiras linhas (pelo menos 1) são o cabeçalho.
function M.draw(l, x, y, theme, font, head)
    head = math.max(1, head or 1)
    local draw = require("draw")
    love.graphics.setLineWidth(1)
    local ry = y
    for r, h in ipairs(l.rowH) do
        if r <= head then
            draw.color(theme.surfaceActive)
            love.graphics.rectangle("fill", x, ry, l.width, h)
        end
        local cx = x
        for c, w in ipairs(l.colW) do
            for k, line in ipairs(l.lines[r][c]) do
                draw.print(font, line, cx + M.PAD_X, ry + M.PAD_Y + (k - 1) * l.lineH,
                    r <= head and theme.accent or theme.foreground)
            end
            cx = cx + w + 2 * M.PAD_X
        end
        ry = ry + h
    end
    draw.color(theme.outline)
    ry = y
    love.graphics.line(x, y, x + l.width, y)
    for _, h in ipairs(l.rowH) do
        ry = ry + h
        love.graphics.line(x, ry, x + l.width, ry)
    end
    local cx = x
    love.graphics.line(x, y, x, y + l.height)
    for _, w in ipairs(l.colW) do
        cx = cx + w + 2 * M.PAD_X
        love.graphics.line(cx, y, cx, y + l.height)
    end
end

return M
