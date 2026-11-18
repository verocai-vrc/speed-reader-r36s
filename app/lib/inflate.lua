-- Descompressão DEFLATE "crua" (método 8 do ZIP). Usa a zlib do sistema via FFI e,
-- se ela não existir, love.data.decompress.
local M = {}

local ok, ffi = pcall(require, "ffi")
local z

if ok then
    pcall(ffi.cdef, [[
        typedef struct lrsvp_z_stream {
            const unsigned char *next_in; unsigned int avail_in; unsigned long total_in;
            unsigned char *next_out; unsigned int avail_out; unsigned long total_out;
            const char *msg; void *state; void *zalloc; void *zfree; void *opaque;
            int data_type; unsigned long adler; unsigned long reserved;
        } lrsvp_z_stream;
        int inflateInit2_(lrsvp_z_stream *strm, int windowBits, const char *version, int stream_size);
        int inflate(lrsvp_z_stream *strm, int flush);
        int inflateEnd(lrsvp_z_stream *strm);
        const char *zlibVersion(void);
    ]])
    for _, name in ipairs({ "libz.so.1", "z", "libz.so" }) do
        local good, lib = pcall(ffi.load, name)
        if good then z = lib break end
    end
end

local Z_OK, Z_STREAM_END, Z_NO_FLUSH = 0, 1, 0

local function inflateFfi(data, expected)
    local strm = ffi.new("lrsvp_z_stream[1]")
    local rc = z.inflateInit2_(strm, -15, z.zlibVersion(), ffi.sizeof("lrsvp_z_stream"))
    if rc ~= Z_OK then return nil, "zlib: inflateInit falhou (" .. rc .. ")" end
    local input = ffi.cast("const unsigned char *", data)
    strm[0].next_in = input
    strm[0].avail_in = #data
    local cap = math.max(expected or 0, 256)
    local out = ffi.new("unsigned char[?]", cap)
    local produced = 0
    while true do
        strm[0].next_out = out + produced
        strm[0].avail_out = cap - produced
        rc = z.inflate(strm, Z_NO_FLUSH)
        produced = cap - strm[0].avail_out
        if rc == Z_STREAM_END then break end
        if rc ~= Z_OK then
            z.inflateEnd(strm)
            return nil, "dados comprimidos corrompidos (" .. rc .. ")"
        end
        if strm[0].avail_out == 0 then
            local bigger = ffi.new("unsigned char[?]", cap * 2)
            ffi.copy(bigger, out, produced)
            out, cap = bigger, cap * 2
        elseif strm[0].avail_in == 0 then
            z.inflateEnd(strm)
            return nil, "dados comprimidos truncados"
        end
    end
    z.inflateEnd(strm)
    local result = ffi.string(out, produced)
    local _ = input -- mantém `data` vivo até aqui
    return result
end

local function inflateLove(data)
    if not (love and love.data and love.data.decompress) then
        return nil, "sem zlib disponível"
    end
    local good, result = pcall(love.data.decompress, "string", "deflate", data)
    if not good then return nil, "dados comprimidos corrompidos" end
    return result
end

-- Até `maxBytes` bytes de saída. Entrada truncada não é erro: devolve o que já saiu.
local function inflatePrefixFfi(data, maxBytes)
    local strm = ffi.new("lrsvp_z_stream[1]")
    local rc = z.inflateInit2_(strm, -15, z.zlibVersion(), ffi.sizeof("lrsvp_z_stream"))
    if rc ~= Z_OK then return nil, "zlib: inflateInit falhou (" .. rc .. ")" end
    local input = ffi.cast("const unsigned char *", data)
    strm[0].next_in = input
    strm[0].avail_in = #data
    local cap = math.max(maxBytes, 1)
    local out = ffi.new("unsigned char[?]", cap)
    strm[0].next_out = out
    strm[0].avail_out = cap
    rc = z.inflate(strm, Z_NO_FLUSH)
    local produced = cap - strm[0].avail_out
    z.inflateEnd(strm)
    if rc ~= Z_OK and rc ~= Z_STREAM_END and rc ~= -5 then -- -5: Z_BUF_ERROR (sem progresso possível)
        return nil, "dados comprimidos corrompidos (" .. rc .. ")"
    end
    local result = ffi.string(out, math.min(produced, maxBytes))
    local _ = input
    return result
end

function M.rawPrefix(compressed, maxBytes)
    if z then return inflatePrefixFfi(compressed, maxBytes) end
    local full, err = inflateLove(compressed)
    if not full then return nil, err end
    return full:sub(1, maxBytes)
end

M.backend = z and "zlib" or "love"

-- Descomprime `compressed` (DEFLATE sem cabeçalho). `expectedSize` é só uma dica de tamanho.
function M.raw(compressed, expectedSize)
    if z then return inflateFfi(compressed, expectedSize) end
    return inflateLove(compressed)
end

return M
