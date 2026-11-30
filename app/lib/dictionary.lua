-- Dicionário no formato de tools/dicionario.py: LANG.dat (verbetes em texto), LANG.idx e LANG.fold (chave<TAB>
-- desloc,tam[;...], em ordem de bytes). Busca binária direto no arquivo, sem carregar o índice na memória.
local unicode = require("unicode")
local utf8util = require("utf8util")

local M = {}
local D = {}
D.__index = D

M.LANGS = { "pt", "en" }
M.LABELS = { pt = "Português", en = "English" }

-- Caracteres invisíveis que o livro pode ter dentro da palavra: hífen suave, espaços de largura zero, BOM.
local INVISIBLE = { [0xAD] = true, [0x200B] = true, [0x200C] = true, [0x200D] = true, [0x2060] = true,
    [0xFEFF] = true }

-- Letras acentuadas -> sem acento (a mesma decomposição NFD do tools/dicionario.py).
local FOLD_FROM = "ÀÁÂÃÄÅÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝàáâãäåçèéêëìíîïñòóôõöùúûüýÿĀāĂăĄąĆćĈĉĊċČčĎďĒēĔĕĖėĘęĚěĜĝĞğĠġĢģĤĥĨĩĪī"
    .. "ĬĭĮįİĴĵĶķĹĺĻļĽľŃńŅņŇňŌōŎŏŐőŔŕŖŗŘřŚśŜŝŞşŠšŢţŤťŨũŪūŬŭŮůŰűŲųŴŵŶŷŸŹźŻżŽžƠơƯưǍǎǏǐǑǒǓǔǕǖǗǘǙǚǛǜǞǟǠǡǦǧǨǩǪǫǬǭǰǴǵǸǹǺǻȀȁ"
    .. "ȂȃȄȅȆȇȈȉȊȋȌȍȎȏȐȑȒȓȔȕȖȗȘșȚțȞȟȦȧȨȩȪȫȬȭȮȯȰȱȲȳḀḁḂḃḄḅḆḇḈḉḊḋḌḍḎḏḐḑḒḓḔḕḖḗḘḙḚḛḜḝḞḟḠḡḢḣḤḥḦḧḨḩḪḫḬḭḮḯḰḱḲḳḴḵḶḷḸḹḺḻ"
    .. "ḼḽḾḿṀṁṂṃṄṅṆṇṈṉṊṋṌṍṎṏṐṑṒṓṔṕṖṗṘṙṚṛṜṝṞṟṠṡṢṣṤṥṦṧṨṩṪṫṬṭṮṯṰṱṲṳṴṵṶṷṸṹṺṻṼṽṾṿẀẁẂẃẄẅẆẇẈẉẊẋẌẍẎẏẐẑẒẓẔẕẖẗẘẙẠạẢảẤấẦầẨẩẪẫ"
    .. "ẬậẮắẰằẲẳẴẵẶặẸẹẺẻẼẽẾếỀềỂểỄễỆệỈỉỊịỌọỎỏỐốỒồỔổỖỗỘộỚớỜờỞởỠỡỢợỤụỦủỨứỪừỬửỮữỰựỲỳỴỵỶỷỸỹ"
local FOLD_TO = "AAAAAACEEEEIIIINOOOOOUUUUYaaaaaaceeeeiiiinooooouuuuyyAaAaAaCcCcCcCcDdEeEeEeEeEeGgGgGgGgHhIiIiIiIiIJjKkLlLl"
    .. "LlNnNnNnOoOoOoRrRrRrSsSsSsSsTtTtUuUuUuUuUuUuWwYyYZzZzZzOoUuAaIiOoUuUuUuUuUuAaAaGgKkOoOojGgNnAaAaAaEeEeIiIiOoOo"
    .. "RrRrUuUuSsTtHhAaEeOoOoOoOoYyAaBbBbBbCcDdDdDdDdDdEeEeEeEeEeFfGgHhHhHhHhHhIiIiKkKkKkLlLlLlLlMmMmMmNnNnNnNnOoOoOoOo"
    .. "PpPpRrRrRrRrSsSsSsSsSsTtTtTtTtUuUuUuUuUuVvVvWwWwWwWwWwXxXxYyZzZzZzhtwyAaAaAaAaAaAaAaAaAaAaAaAaEeEeEeEeEeEeEeEe"
    .. "IiIiOoOoOoOoOoOoOoOoOoOoOoOoUuUuUuUuUuUuUuYyYyYyYy"
local FOLD = {}
do
    local to = {}
    for _, cp in utf8util.iter(FOLD_TO) do to[#to + 1] = string.char(cp) end
    local k = 0
    for _, cp in utf8util.iter(FOLD_FROM) do
        k = k + 1
        FOLD[cp] = to[k]
    end
end

-- Chave de busca da palavra do livro: sem invisíveis, sem pontuação nas pontas, em minúsculas; nil se não sobra
-- letra nem número.
function M.normalize(word)
    local cps = {}
    for _, cp in utf8util.iter(word or "") do
        if not INVISIBLE[cp] then cps[#cps + 1] = cp end
    end
    local a, b = 1, #cps
    while a <= b and not unicode.isWordCharacter(cps[a]) do a = a + 1 end
    while b >= a and not unicode.isWordCharacter(cps[b]) do b = b - 1 end
    if a > b then return nil end
    local out = {}
    for k = a, b do out[#out + 1] = utf8util.encode(unicode.toLowercase(cps[k])) end
    return table.concat(out)
end

function M.fold(key)
    local out = {}
    for _, cp in utf8util.iter(key) do out[#out + 1] = FOLD[cp] or utf8util.encode(cp) end
    return table.concat(out)
end

local function size(f)
    local n = f:seek("end")
    f:seek("set", 0)
    return n
end

function M.open(dir, lang)
    local files = {}
    for _, ext in ipairs({ "dat", "idx", "fold" }) do
        local f = io.open(dir .. "/" .. lang .. "." .. ext, "rb")
        if not f then
            for _, g in pairs(files) do g:close() end
            return nil, "faltando " .. lang .. "." .. ext
        end
        files[ext] = f
    end
    return setmetatable({ lang = lang, dat = files.dat, idx = files.idx, fold = files.fold,
        idxSize = size(files.idx), foldSize = size(files.fold), datSize = size(files.dat) }, D)
end

function D:close()
    for _, k in ipairs({ "dat", "idx", "fold" }) do
        if self[k] then self[k]:close(); self[k] = nil end
    end
end

-- Primeira linha inteira que começa em `pos` ou depois: início e texto (nil no fim do arquivo).
local function lineAt(f, pos)
    if pos > 0 then
        f:seek("set", pos - 1)
        if f:read(1) ~= "\n" then f:read("*l") end
    else
        f:seek("set", 0)
    end
    local start = f:seek()
    return start, f:read("*l")
end

local function keyOf(line) return line:match("^([^\t]*)") end

-- Início da primeira linha com chave >= key (busca binária nas posições do arquivo). LuaJIT compara strings byte a
-- byte, a mesma ordem do LC_ALL=C sort.
local function lowerBound(f, n, key)
    local lo, hi = 0, n
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        local _, line = lineAt(f, mid)
        if not line or keyOf(line) >= key then hi = mid else lo = mid + 1 end
    end
    return lineAt(f, lo)
end

local function pairsFor(f, n, key)
    if n == 0 then return nil end
    local _, line = lowerBound(f, n, key)
    if not line or keyOf(line) ~= key then return nil end
    local list = {}
    for off, len in (line:match("\t(.*)$") or ""):gmatch("(%d+),(%d+)") do
        list[#list + 1] = { tonumber(off), tonumber(len) }
    end
    return #list > 0 and list or nil
end

function D:read(pair)
    local off, len = pair[1], pair[2]
    if off + len > self.datSize then return nil end
    self.dat:seek("set", off)
    local data = self.dat:read(len)
    if not data or #data ~= len then return nil end
    local head, text = data:match("^([^\n]*)\n(.*)$")
    if not head or head == "" then return nil end
    return { head = head, text = (text:gsub("\n+$", "")) }
end

-- Alvo da remissão quando todas as acepções do verbete só mandam ver outro ("vide X", "o mesmo que X", "see X").
local REMISSIONS = { "^vide (%S+)$", "^o mesmo que (%S+)$", "^[Ss]ee (%S+)$" }
local function remissionTarget(text)
    local target
    for line in text:gmatch("[^\n]+") do
        local sense = line:match("^%s*%w+%. (.*)$")
        if sense and not line:match("^#") then
            local t
            for _, pat in ipairs(REMISSIONS) do
                t = sense:match(pat)
                if t then break end
            end
            t = t and M.normalize(t)
            if not t or (target and t ~= target) then return nil end
            target = t
        end
    end
    return target
end

function D:entriesFor(key)
    local list = pairsFor(self.idx, self.idxSize, key)
    if not list then
        local f = M.fold(key)
        list = pairsFor(self.fold, self.foldSize, f) or (f ~= key and pairsFor(self.idx, self.idxSize, f)) or nil
    end
    local entries = {}
    for _, pair in ipairs(list or {}) do entries[#entries + 1] = self:read(pair) end
    return entries
end

-- Verbetes da palavra: a chave, sem acento, a parte antes do hífen e (inglês) sem o 's. Remissão traz o alvo junto.
function D:lookup(word)
    local t0 = os.clock()
    local res = self:find(word)
    self.lastMs = (os.clock() - t0) * 1000 -- para o diagnóstico
    return res
end

function D:find(word)
    local res = { entries = {}, tried = {} }
    local key = M.normalize(word)
    if not key then return res end
    local candidates = { key }
    local before = key:match("^([^-]+)-")
    if before then candidates[#candidates + 1] = before end
    if self.lang == "en" then
        local base = key:match("^(.+)'s$") or key:match("^(.+)\226\128\153s$")
        if base then candidates[#candidates + 1] = base end
    end
    for _, k in ipairs(candidates) do
        res.tried[#res.tried + 1] = k
        local entries = self:entriesFor(k)
        if #entries > 0 then
            res.key, res.entries = k, entries
            break
        end
    end
    if #res.entries > 0 then
        local seen = {}
        for _, e in ipairs(res.entries) do seen[e.head] = true end
        local extra = {}
        for _, e in ipairs(res.entries) do
            local target = remissionTarget(e.text)
            if target and not seen[target] then
                for _, t in ipairs(pairsFor(self.idx, self.idxSize, target) and self:entriesFor(target) or {}) do
                    if not seen[t.head] then seen[t.head] = true; extra[#extra + 1] = t end
                end
            end
        end
        for _, e in ipairs(extra) do res.entries[#res.entries + 1] = e end
    end
    return res
end

-- As `n` chaves do índice em volta de onde a palavra entraria (uma parte antes, o resto depois).
function D:neighbors(word, n)
    local key = M.normalize(word) or ""
    local out = {}
    if self.idxSize == 0 then return out end
    local start = lowerBound(self.idx, self.idxSize, key)
    local before = math.floor((n - 1) / 2)
    if before > 0 and start > 0 then
        local from = math.max(0, start - 4096)
        self.idx:seek("set", from)
        local chunk = self.idx:read(start - from) or ""
        local lines = {}
        for line in chunk:gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
        if from > 0 then table.remove(lines, 1) end -- primeira linha do pedaço pode estar cortada
        for k = math.max(1, #lines - before + 1), #lines do out[#out + 1] = keyOf(lines[k]) end
    end
    local _, line = lineAt(self.idx, start)
    while line and #out < n do
        out[#out + 1] = keyOf(line)
        line = self.idx:read("*l")
    end
    return out
end

local PT = { "de", "que", "não", "uma", "para", "com", "os", "as", "é", "da", "do", "em", "no", "na", "se", "por" }
local EN = { "the", "and", "of", "to", "is", "that", "it", "with", "was", "for", "in", "he", "she", "you", "on",
    "as" }
local function set(list)
    local t = {}
    for _, w in ipairs(list) do t[w] = true end
    return t
end
local PT_SET, EN_SET = set(PT), set(EN)

-- Idioma do livro pelas palavras mais comuns nas primeiras `maxN` palavras; empate = português.
function M.detect(words, maxN)
    local pt, en = 0, 0
    for k = 1, math.min(#words, maxN or 3000) do
        local w = M.normalize(words[k])
        if w then
            if PT_SET[w] then pt = pt + 1 end
            if EN_SET[w] then en = en + 1 end
        end
    end
    return en > pt and "en" or "pt"
end

return M
