-- Capas dos livros: acha a imagem de capa do EPUB, reduz para no máximo 120×170 (proporção mantida, sem cortar) e
-- grava dados/capas/<chave>.png. Se não der, grava <chave>.sem e não tenta de novo; a tela desenha uma capa com as
-- iniciais. Gerar e carregar usam o LÖVE.
local fsutil = require("fsutil")
local zip = require("zip")

local M = {}
M.W, M.H = 120, 170

M.coverHref = function(archive) return require("formats.epub").coverHref(archive) end

function M.file(dataDir, key) return dataDir .. "/capas/" .. key .. ".png" end
local function failFile(dataDir, key) return dataDir .. "/capas/" .. key .. ".sem" end

-- Só EPUB tem capa a gerar; os outros formatos (e quem já falhou) ficam com a capa desenhada.
function M.missing(item, dataDir)
    if item.ext ~= "epub" or not dataDir then return false end
    return not fsutil.exists(M.file(dataDir, item.key)) and not fsutil.exists(failFile(dataDir, item.key))
end

function M.markFailed(item, dataDir)
    fsutil.mkdirp(dataDir .. "/capas")
    fsutil.writeAtomic(failFile(dataDir, item.key), "")
end

-- Gera a capa do item. true se gravou o PNG.
function M.make(item, dataDir)
    local ok = pcall(function()
        local a = assert(zip.open(item.path))
        local href = M.coverHref(a)
        local data = href and a:read(href)
        a:close()
        assert(data, "sem capa")
        local imageData = love.image.newImageData(love.filesystem.newFileData(data, href))
        local w, h = imageData:getDimensions()
        local limit = love.graphics.getSystemLimits().texturesize
        assert(w <= limit and h <= limit, "maior que a textura")
        local scale = math.min(M.W / w, M.H / h, 1)
        local tw, th = math.max(1, math.floor(w * scale + 0.5)), math.max(1, math.floor(h * scale + 0.5))
        local okImg, img = pcall(love.graphics.newImage, imageData, { mipmaps = true })
        if okImg then img:setMipmapFilter("linear") else img = love.graphics.newImage(imageData) end
        img:setFilter("linear", "linear")
        local canvas = love.graphics.newCanvas(tw, th)
        love.graphics.push("all")
        love.graphics.setCanvas(canvas)
        love.graphics.clear(0, 0, 0, 0)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(img, 0, 0, 0, tw / w, th / h)
        love.graphics.pop()
        local out = canvas:newImageData()
        local png = out:encode("png"):getString()
        out:release(); canvas:release(); img:release(); imageData:release()
        fsutil.mkdirp(dataDir .. "/capas")
        assert(fsutil.writeAtomic(M.file(dataDir, item.key), png))
    end)
    if not ok then M.markFailed(item, dataDir) end
    return ok
end

-- Imagem da capa já gerada, ou nil.
function M.load(item, dataDir)
    if not dataDir then return nil end
    local file = M.file(dataDir, item.key)
    local data = fsutil.exists(file) and fsutil.readAll(file)
    if not data then return nil end
    local ok, img = pcall(function()
        return love.graphics.newImage(love.image.newImageData(love.filesystem.newFileData(data, "capa.png")))
    end)
    return ok and img or nil
end

return M
