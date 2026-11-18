local imagesize = require("imagesize")

local function be32(n)
    return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
end

local function png(w, h) -- assinatura + IHDR
    return "\137PNG\r\n\26\n" .. be32(13) .. "IHDR" .. be32(w) .. be32(h) .. "\8\2\0\0\0"
end

return {
    ["png pelo IHDR"] = function()
        local w, h, f = imagesize.of(png(664, 971))
        T.eq(w, 664); T.eq(h, 971); T.eq(f, "png")
    end,
    ["jpeg pelo SOF0 depois de um APP1"] = function()
        local app1 = "\255\225\0\8EXIF\0\0" -- segmento de 8 bytes
        local sof = "\255\192\0\17\8\3\203\2\152" -- altura 971, largura 664
        local w, h, f = imagesize.of("\255\216" .. app1 .. sof)
        T.eq(w, 664); T.eq(h, 971); T.eq(f, "jpeg")
    end,
    ["gif e bmp"] = function()
        local w, h = imagesize.of("GIF89a\32\3\88\2")
        T.eq(w, 800); T.eq(h, 600)
        local bmp = "BM" .. string.rep("\0", 16) .. "\128\2\0\0" .. "\224\1\0\0"
        w, h = imagesize.of(bmp)
        T.eq(w, 640); T.eq(h, 480)
    end,
    ["webp sem tamanho e lixo"] = function()
        local w, _, f = imagesize.of("RIFF\0\0\0\0WEBPVP8 ")
        T.eq(w, nil); T.eq(f, "webp")
        T.eq(select(3, imagesize.of("nada disso")), nil)
    end,
    ["jpeg truncado antes do SOF não quebra"] = function()
        local w, _, f = imagesize.of("\255\216\255\225\0\200EXIF")
        T.eq(w, nil); T.eq(f, "jpeg")
    end,
}
