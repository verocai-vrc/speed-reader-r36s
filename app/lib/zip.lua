-- Leitor de ZIP por seek: lê só o diretório central e as entradas pedidas, nunca o arquivo
-- inteiro (há EPUBs de página escaneada com centenas de MB).
local inflate = require("inflate")

local M = {}
local Archive = {}
Archive.__index = Archive

local byte, sub = string.byte, string.sub

local function u16(s, i) local a, b = byte(s, i, i + 1) return a + b * 256 end
local function u32(s, i) local a, b, c, d = byte(s, i, i + 3) return a + b * 256 + c * 65536 + d * 16777216 end
local function u64(s, i) return u32(s, i) + u32(s, i + 4) * 4294967296 end

local MAX_EOCD_SEARCH = 65557

local function findEocd(f, size)
    local span = math.min(size, MAX_EOCD_SEARCH)
    f:seek("set", size - span)
    local tail = f:read(span) or ""
    local pos
    local from = 1
    while true do
        local p = tail:find("PK\5\6", from, true)
        if not p then break end
        pos, from = p, p + 1
    end
    if not pos or #tail - pos + 1 < 22 then return nil end
    return tail, pos
end

local function parseZip64(f, tail, pos)
    local loc = pos - 20
    if loc < 1 or sub(tail, loc, loc + 3) ~= "PK\6\7" then return nil end
    local offset = u64(tail, loc + 8)
    f:seek("set", offset)
    local rec = f:read(56)
    if not rec or #rec < 56 or sub(rec, 1, 4) ~= "PK\6\6" then return nil end
    return u64(rec, 33), u64(rec, 41), u64(rec, 49)
end

function M.open(path)
    local f, err = io.open(path, "rb")
    if not f then return nil, "não foi possível abrir: " .. tostring(err) end
    local size = f:seek("end")
    if not size or size < 22 then
        f:close()
        return nil, "arquivo não é um ZIP válido"
    end
    local tail, pos = findEocd(f, size)
    if not tail then
        f:close()
        return nil, "arquivo não é um ZIP válido"
    end
    local count, cdSize, cdOffset = u16(tail, pos + 10), u32(tail, pos + 12), u32(tail, pos + 16)
    if count == 0xFFFF or cdSize == 0xFFFFFFFF or cdOffset == 0xFFFFFFFF then
        local c64, s64, o64 = parseZip64(f, tail, pos)
        if not c64 then
            f:close()
            return nil, "ZIP64 inválido"
        end
        count, cdSize, cdOffset = c64, s64, o64
    end
    if cdOffset + cdSize > size then
        f:close()
        return nil, "diretório do ZIP fora do arquivo"
    end
    f:seek("set", cdOffset)
    local cd = f:read(cdSize) or ""
    local self = setmetatable({ file = f, path = path, entries = {}, lower = {}, names = {} }, Archive)
    local i = 1
    for _ = 1, count do
        if sub(cd, i, i + 3) ~= "PK\1\2" then break end
        local flags, method = u16(cd, i + 8), u16(cd, i + 10)
        local csize, usize = u32(cd, i + 20), u32(cd, i + 24)
        local nlen, xlen, clen = u16(cd, i + 28), u16(cd, i + 30), u16(cd, i + 32)
        local offset = u32(cd, i + 42)
        local name = sub(cd, i + 46, i + 45 + nlen)
        -- campo extra ZIP64 (id 0x0001)
        local x, xend = i + 46 + nlen, i + 45 + nlen + xlen
        while x + 3 <= xend do
            local id, len = u16(cd, x), u16(cd, x + 2)
            if id == 1 then
                local k = x + 4
                if usize == 0xFFFFFFFF then usize = u64(cd, k) k = k + 8 end
                if csize == 0xFFFFFFFF then csize = u64(cd, k) k = k + 8 end
                if offset == 0xFFFFFFFF then offset = u64(cd, k) end
            end
            x = x + 4 + len
        end
        local entry = { name = name, flags = flags, method = method, csize = csize, usize = usize, offset = offset }
        if sub(name, -1) ~= "/" then
            self.entries[name] = entry
            self.lower[name:lower()] = self.lower[name:lower()] or entry
            self.names[#self.names + 1] = name
        end
        i = i + 46 + nlen + xlen + clen
    end
    return self
end

function Archive:list() return self.names end

function Archive:find(name)
    return self.entries[name] or self.lower[name:lower()]
end

function Archive:has(name) return self:find(name) ~= nil end

-- Bytes comprimidos de uma entrada, lidos pelo cabeçalho local.
function Archive:rawCompressed(entry)
    local f = self.file
    f:seek("set", entry.offset)
    local header = f:read(30)
    if not header or #header < 30 or sub(header, 1, 4) ~= "PK\3\4" then
        return nil, "cabeçalho local inválido: " .. entry.name
    end
    f:seek("set", entry.offset + 30 + u16(header, 27) + u16(header, 29))
    if entry.csize == 0 then return "" end
    local data = f:read(entry.csize)
    if not data or #data < entry.csize then return nil, "entrada truncada: " .. entry.name end
    return data
end

function Archive:read(name)
    local entry = self:find(name)
    if not entry then return nil, "não existe no arquivo: " .. name end
    if entry.flags % 2 == 1 then return nil, "entrada cifrada: " .. name end
    local data, err = self:rawCompressed(entry)
    if not data then return nil, err end
    if entry.method == 0 then return data end
    if entry.method == 8 then return inflate.raw(data, entry.usize) end
    return nil, "método de compressão não suportado (" .. entry.method .. ")"
end

-- Só o começo de uma entrada (até `maxBytes` bytes descomprimidos), sem ler a entrada inteira.
function Archive:readHead(name, maxBytes)
    local entry = self:find(name)
    if not entry then return nil, "não existe no arquivo: " .. name end
    if entry.flags % 2 == 1 then return nil, "entrada cifrada: " .. name end
    if entry.method ~= 0 and entry.method ~= 8 then
        return nil, "método de compressão não suportado (" .. entry.method .. ")"
    end
    local f = self.file
    f:seek("set", entry.offset)
    local header = f:read(30)
    if not header or #header < 30 or sub(header, 1, 4) ~= "PK\3\4" then
        return nil, "cabeçalho local inválido: " .. entry.name
    end
    f:seek("set", entry.offset + 30 + u16(header, 27) + u16(header, 29))
    if entry.method == 0 then
        local n = math.min(entry.usize, maxBytes)
        if n == 0 then return "" end
        return f:read(n) or ""
    end
    local n = math.min(entry.csize, maxBytes + 4096)
    if n == 0 then return "" end
    local data = f:read(n)
    if not data then return nil, "entrada truncada: " .. entry.name end
    return inflate.rawPrefix(data, maxBytes)
end

function Archive:close()
    if self.file then
        self.file:close()
        self.file = nil
    end
end

return M
