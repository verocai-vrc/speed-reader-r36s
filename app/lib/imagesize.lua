-- Largura e altura de uma imagem pelo começo do arquivo (sem decodificar): PNG, JPEG, GIF e BMP.
-- WebP só é reconhecido (o LÖVE não o abre). Devolve w, h, formato; ou nil, nil, formato/nil.
local M = {}

M.HEAD_BYTES = 65536
M.DISPLAYABLE = { png = true, jpeg = true, bmp = true, tga = true }

local byte, sub = string.byte, string.sub

local function be16(s, i) local a, b = byte(s, i, i + 1) return a * 256 + b end
local function be32(s, i) return be16(s, i) * 65536 + be16(s, i + 2) end
local function le16(s, i) local a, b = byte(s, i, i + 1) return a + b * 256 end
local function le32(s, i) return le16(s, i) + le16(s, i + 2) * 65536 end

-- Marcadores SOF: C0–CF, exceto C4 (DHT), C8 (JPG) e CC (DAC).
local function isSof(m) return m >= 0xC0 and m <= 0xCF and m ~= 0xC4 and m ~= 0xC8 and m ~= 0xCC end

local function jpeg(s)
    local i, n = 3, #s
    while i + 3 <= n do
        if byte(s, i) ~= 0xFF then return nil end
        local m = byte(s, i + 1)
        if m == 0xFF then
            i = i + 1 -- preenchimento
        elseif m == 0xD8 or m == 0x01 or (m >= 0xD0 and m <= 0xD7) then
            i = i + 2 -- marcadores sem tamanho
        else
            if isSof(m) then
                if i + 8 > n then return nil end
                return be16(s, i + 7), be16(s, i + 5)
            end
            i = i + 2 + be16(s, i + 2)
        end
    end
    return nil
end

function M.of(head)
    if type(head) ~= "string" then return nil, nil, nil end
    if sub(head, 1, 8) == "\137PNG\r\n\26\n" then
        if #head < 24 then return nil, nil, "png" end
        return be32(head, 17), be32(head, 21), "png"
    end
    if sub(head, 1, 2) == "\255\216" then
        local w, h = jpeg(head)
        return w, h, "jpeg"
    end
    if sub(head, 1, 6) == "GIF87a" or sub(head, 1, 6) == "GIF89a" then
        if #head < 10 then return nil, nil, "gif" end
        return le16(head, 7), le16(head, 9), "gif"
    end
    if sub(head, 1, 2) == "BM" then
        if #head < 26 then return nil, nil, "bmp" end
        local h = le32(head, 23)
        if h >= 2147483648 then h = 4294967296 - h end -- altura negativa: imagem de cima para baixo
        return le32(head, 19), h, "bmp"
    end
    if sub(head, 1, 4) == "RIFF" and sub(head, 9, 12) == "WEBP" then return nil, nil, "webp" end
    return nil, nil, nil
end

return M
