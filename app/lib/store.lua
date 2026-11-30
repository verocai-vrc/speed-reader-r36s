-- Configuração, progresso por livro e cache dos livros já processados (em dados/).
local fsutil = require("fsutil")
local book = require("book")

local M = {}
local Store = {}
Store.__index = Store

-- Versão do conteúdo do cache: mude ao alterar tokenizador ou formatos, para reprocessar os livros.
M.CACHE_VERSION = 3

M.DEFAULT_CONFIG = {
    wpm = 300, longWordDelayMs = 200, complexWordDelayMs = 200, punctuationDelayMs = 200,
    fontSize = 56, font = "literata", theme = "grafite", anchor = 35, focusHighlight = true, lastBook = nil,
    -- como o Nano: pausa no fim da frase, palavras vizinhas ao pausar, informações só com pausa
    pauseMode = "frase", phantomWords = true, footer = "porcentagem",
    showChapter = "pausado", showProgress = "pausado", showStatus = "sempre", guides = "discretas",
    -- pausa curta ao virar a página e parada nas imagens do livro
    pageDelayMs = 300, showImages = true,
    -- rodada 2: ritmo e leitura
    softStart = false, chapterCard = true, chapterPause = false, resumeContext = true, aButton = "alterna",
    longWords = "dividir", readingTimerMin = 0,
    -- rodada 2: tela e sistema
    nightTheme = "", nightStart = 21, nightEnd = 7, esCovers = true,
    -- rodada 3
    progressBar = "livro", sleepAfter = "sistema", poweroffAfterH = 12, bootMode = "es",
}

local function escape(s)
    return (tostring(s):gsub("[\\\n\r\t=]", { ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t",
        ["="] = "\\e" }))
end

local function unescape(s)
    return (s:gsub("\\(.)", { ["\\"] = "\\", n = "\n", r = "\r", t = "\t", e = "=" }))
end

local function serialize(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys)
    local lines = {}
    for _, k in ipairs(keys) do
        local v = t[k]
        local kind = type(v)
        if kind == "number" or kind == "boolean" or kind == "string" then
            local tag = kind == "number" and "n" or (kind == "boolean" and "b" or "s")
            lines[#lines + 1] = escape(k) .. "=" .. tag .. ":" .. escape(v)
        end
    end
    return table.concat(lines, "\n") .. "\n"
end

-- Devolve a tabela, ou nil se alguma linha não tiver o formato chave=tipo:valor.
local function parse(data)
    if not data then return nil end
    local t = {}
    for line in data:gmatch("[^\n]+") do
        local k, tag, v = line:match("^([^=]+)=([nbs]):(.*)$")
        if not k then return nil end
        k, v = unescape(k), unescape(v)
        if tag == "n" then
            v = tonumber(v)
            if not v then return nil end
        elseif tag == "b" then
            v = v == "true"
        end
        t[k] = v
    end
    return t
end

M.serialize, M.parse = serialize, parse

-- Células de tabela no cache: linhas separadas por \30, células por \31 (o texto não tem caracteres de controle).
local function encodeRows(rows)
    local out = {}
    for r, row in ipairs(rows or {}) do
        local cells = {}
        for c, cell in ipairs(row) do cells[c] = escape(cell) end
        out[r] = table.concat(cells, "\31")
    end
    return table.concat(out, "\30")
end

local function decodeRows(s)
    local rows = {}
    if s == "" then return rows end
    for line in (s .. "\30"):gmatch("([^\30]*)\30") do
        local row = {}
        for cell in (line .. "\31"):gmatch("([^\31]*)\31") do row[#row + 1] = unescape(cell) end
        rows[#rows + 1] = row
    end
    return rows
end

function M.new(dataDir)
    local self = setmetatable({ dir = dataDir }, Store)
    fsutil.mkdirp(dataDir .. "/progresso")
    fsutil.mkdirp(dataDir .. "/cache")
    return self
end

function Store:loadConfig()
    local cfg = {}
    for k, v in pairs(M.DEFAULT_CONFIG) do cfg[k] = v end
    local saved = parse(fsutil.readAll(self.dir .. "/config.txt"))
    if saved then
        for k, v in pairs(saved) do
            local default = M.DEFAULT_CONFIG[k]
            if default == nil or type(default) == type(v) then cfg[k] = v end
        end
    end
    return cfg
end

function Store:saveConfig(cfg)
    return fsutil.writeAtomic(self.dir .. "/config.txt", serialize(cfg))
end

-- FNV-1a de 32 bits do caminho relativo, em hexadecimal, mais o tamanho do arquivo.
function Store:key(relPath, size)
    local bit = require("bit")
    local h = 0x811C9DC5
    for i = 1, #relPath do
        h = bit.bxor(h, relPath:byte(i))
        h = bit.tobit(bit.lshift(h, 24) + bit.tobit(h * 403) + 0)
    end
    return bit.tohex(h) .. "-" .. tostring(size or 0)
end

function Store:progressPath(key) return self.dir .. "/progresso/" .. key .. ".txt" end

function Store:loadProgress(key)
    local p = parse(fsutil.readAll(self:progressPath(key)))
    if not p or type(p.index) ~= "number" or p.index < 1 then return nil end
    return p
end

function Store:saveProgress(key, p)
    return fsutil.writeAtomic(self:progressPath(key), serialize(p))
end

function Store:cachePath(key) return self.dir .. "/cache/" .. key .. ".lrsvp" end

-- Formato texto LRSVP1: cabeçalho, capítulos, páginas (v2), paradas (v2; tipo e tabela na v3), notas e itálico
-- (v3) e uma palavra por linha; termina com "FIM". Páginas virtuais não são gravadas: o livro as recalcula ao abrir.
function Store:saveBook(key, b)
    local out = {}
    out[1] = "LRSVP1 " .. M.CACHE_VERSION
    out[2] = escape(b.title)
    out[3] = escape(b.author)
    out[4] = tostring(#b.words)
    out[5] = table.concat(b.paraStarts, ",")
    out[6] = tostring(#b.chapters)
    for _, c in ipairs(b.chapters) do out[#out + 1] = c.first .. "\t" .. escape(c.title) end
    local pages = {}
    for _, pg in ipairs(b.pages or {}) do
        if pg.kind ~= "virtual" then pages[#pages + 1] = pg.first .. "\t" .. escape(pg.kind) .. "\t" .. escape(pg.label) end
    end
    out[#out + 1] = tostring(#pages)
    for _, l in ipairs(pages) do out[#out + 1] = l end
    out[#out + 1] = tostring(#(b.images or {}))
    for _, im in ipairs(b.images or {}) do
        out[#out + 1] = im.at .. "\t" .. escape(im.path or "") .. "\t" .. escape(im.caption or "") .. "\t"
            .. escape(im.credit or "") .. "\t" .. escape(im.kind or "imagem") .. "\t" .. (im.head or 0) .. "\t"
            .. encodeRows(im.rows)
    end
    out[#out + 1] = tostring(#(b.notes or {}))
    for _, n in ipairs(b.notes or {}) do
        out[#out + 1] = n.at .. "\t" .. escape(n.label or "") .. "\t" .. escape(n.text or "")
    end
    local italic = {}
    for k, r in ipairs(b.italic or {}) do italic[k] = r.first .. "-" .. r.last end
    out[#out + 1] = table.concat(italic, ",")
    out[#out + 1] = table.concat(b.words, "\n")
    out[#out + 1] = "FIM\n"
    return fsutil.writeAtomic(self:cachePath(key), table.concat(out, "\n"))
end

-- Lê um cache da versão dada (a 1 não tem páginas nem imagens). Devolve os campos, ou nil.
local function readCache(data, version)
    if not data or data:sub(-5) ~= "\nFIM\n" then return nil end
    local pos = 1
    local function line()
        local e = data:find("\n", pos, true)
        if not e then return nil end
        local l = data:sub(pos, e - 1)
        pos = e + 1
        return l
    end
    if line() ~= "LRSVP1 " .. version then return nil end
    local title, author = unescape(line() or ""), unescape(line() or "")
    local count = tonumber(line())
    local startsLine = line()
    local nChapters = tonumber(line())
    if not count or not startsLine or not nChapters then return nil end
    local paraStarts = {}
    for n in startsLine:gmatch("%d+") do paraStarts[#paraStarts + 1] = tonumber(n) end
    local chapters = {}
    for i = 1, nChapters do
        local first, t = (line() or ""):match("^(%d+)\t(.*)$")
        if not first then return nil end
        chapters[i] = { first = tonumber(first), title = unescape(t) }
    end
    local pages, images = {}, {}
    if version >= 2 then
        local nPages = tonumber(line())
        if not nPages then return nil end
        for i = 1, nPages do
            local first, kind, label = (line() or ""):match("^(%d+)\t([^\t]*)\t(.*)$")
            if not first then return nil end
            pages[i] = { first = tonumber(first), kind = unescape(kind), label = unescape(label) }
        end
        local nImages = tonumber(line())
        if not nImages then return nil end
        for i = 1, nImages do
            local l = line() or ""
            if version >= 3 then
                local at, path, caption, credit, kind, head, rows =
                    l:match("^(%d+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(%d+)\t(.*)$")
                if not at then return nil end
                kind = unescape(kind)
                images[i] = { at = tonumber(at), path = unescape(path), caption = unescape(caption),
                    credit = unescape(credit) }
                if kind == "table" then
                    images[i].kind, images[i].head, images[i].rows = "table", tonumber(head), decodeRows(rows)
                end
            else
                local at, path, caption, credit = l:match("^(%d+)\t([^\t]*)\t([^\t]*)\t(.*)$")
                if not at then return nil end
                images[i] = { at = tonumber(at), path = unescape(path), caption = unescape(caption),
                    credit = unescape(credit) }
            end
        end
    end
    local notes, italic = {}, {}
    if version >= 3 then
        local nNotes = tonumber(line())
        if not nNotes then return nil end
        for i = 1, nNotes do
            local at, label, text = (line() or ""):match("^(%d+)\t([^\t]*)\t(.*)$")
            if not at then return nil end
            notes[i] = { at = tonumber(at), label = unescape(label), text = unescape(text) }
        end
        local italicLine = line()
        if not italicLine then return nil end
        for a, z in italicLine:gmatch("(%d+)%-(%d+)") do italic[#italic + 1] = { first = tonumber(a), last = tonumber(z) } end
    end
    local words, n = {}, 0
    local body = data:sub(pos, #data - 5)
    if count > 0 then
        for w in (body .. "\n"):gmatch("([^\n]*)\n") do
            n = n + 1
            words[n] = w
        end
    end
    if n ~= count then return nil end
    return { title = title, author = author, words = words, paraStarts = paraStarts, chapters = chapters,
        pages = pages, images = images, notes = notes, italic = italic }
end

function Store:loadBook(key)
    local t = readCache(fsutil.readAll(self:cachePath(key)), M.CACHE_VERSION)
    if not t then return nil end
    local b = book.wrap(t)
    b:numberImages()
    return b
end

-- Palavras de um cache de formato antigo, para achar o ponto de leitura no livro reprocessado.
function Store:loadOldWords(key)
    local data = fsutil.readAll(self:cachePath(key))
    for version = M.CACHE_VERSION - 1, 1, -1 do
        local t = readCache(data, version)
        if t then return t.words end
    end
    return nil
end

return M
