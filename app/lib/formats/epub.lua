-- EPUB 2 e 3: container → OPF (metadados, manifest, spine) → sumário (nav ou toc.ncx) → texto.
-- Segue EpubConverter/EpubPackage do Nano, com âncoras do sumário mapeadas para o bloco certo.
local xhtml = require("formats.xhtml")
local normalize = require("normalize")
local utf8util = require("utf8util")
local bookbuilder = require("bookbuilder")
local imagesize = require("imagesize")
local paging = require("paging")
local invisible = require("marks") -- marcas de itálico e nota ("marks" já é nome local de marcas de imagem)

local M = {}
M.DRM_MESSAGE = "Este livro tem DRM e não pode ser aberto."
local NOTE_SYMBOLS = { ["*"] = true, ["**"] = true, ["***"] = true, ["†"] = true, ["‡"] = true, ["§"] = true,
    ["††"] = true }
local function isNoteSymbol(t) return NOTE_SYMBOLS[t] == true end
M.PROGRESS_BLOCKS = 300 -- avisa o progresso dentro de documentos grandes

local find, lower = string.find, string.lower

local function percentDecode(s)
    return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- Junta `dir` (com / final ou vazio) e `href`, resolvendo "." e "..".
local function resolve(dir, href)
    local path = percentDecode(href):gsub("\\", "/")
    if path:sub(1, 1) ~= "/" then path = dir .. path end
    local parts = {}
    for part in path:gmatch("[^/]+") do
        if part == ".." then
            parts[#parts] = nil
        elseif part ~= "." then
            parts[#parts + 1] = part
        end
    end
    return table.concat(parts, "/")
end
M.resolve = resolve

local function dirOf(path) return path:match("^(.*/)") or "" end

local function splitHref(href)
    local path, fragment = href:match("^([^#]*)#(.*)$")
    if path then return path, percentDecode(fragment) end
    return href, nil
end

local function readText(archive, name)
    local data, err = archive:read(name)
    if not data then return nil, err end
    if data:sub(1, 3) == "\239\187\191" then data = data:sub(4) end
    if not utf8util.isValid(data) then data = utf8util.fromCp1252(data) end
    return data
end

local CONTENT_EXT = { xhtml = true, html = true, htm = true }
local CONTENT_TYPES = { ["application/xhtml+xml"] = true, ["text/html"] = true }

-- Há DRM se algum documento de conteúdo estiver cifrado (fontes ofuscadas não contam), ou se houver rights.xml da Adobe.
local function hasDrm(archive)
    if archive:has("META-INF/rights.xml") then return true end
    local enc = archive:read("META-INF/encryption.xml")
    if not enc then return false end
    for uri in enc:gmatch("[Uu][Rr][Ii]%s*=%s*[\"']([^\"']+)[\"']") do
        local ext = lower(percentDecode(uri):match("%.(%w+)$") or "")
        if CONTENT_EXT[ext] or ext == "opf" or ext == "ncx" then return true end
    end
    return false
end

local function tagsOf(xml, tagName)
    local tags = {}
    local pattern = "<[%w]*:?" .. tagName .. "[%s/>][^>]*>"
    local pos = 1
    while true do
        local s, e = find(xml, "<", pos, true)
        if not s then break end
        local ts, te = find(xml, pattern, s)
        if not ts then break end
        tags[#tags + 1] = xml:sub(ts, te)
        pos = te + 1
        local _ = e
    end
    return tags
end

local function dcValue(opf, name)
    local value = opf:match("<dc:" .. name .. "[^>]*>(.-)</dc:" .. name .. ">")
        or opf:match("<" .. name .. "[%s>][^>]*>(.-)</" .. name .. ">")
        or opf:match("<" .. name .. ">(.-)</" .. name .. ">")
    return value and xhtml.plainText(value) or ""
end

-- dc:title vazio ou que é só um identificador (hash, UUID) dá lugar ao nome do arquivo.
function M.chooseTitle(dcTitle, name)
    local t = dcTitle or ""
    local bare = t:gsub("^urn:uuid:", ""):gsub("%-", "")
    if t == "" or (#bare >= 16 and bare:match("^%x+$")) then return normalize.baseName(name) end
    return t
end

local IGNORED_TOC = {
    contents = true, cover = true, ["title page"] = true, ["table of contents"] = true,
    ["sumário"] = true, sumario = true, capa = true, ["índice"] = true, indice = true,
    ["folha de rosto"] = true,
}

local function labelKey(s)
    return normalize.lower(s):gsub("[%s%p]", "")
end

local function usableTocTitle(title, bookTitle)
    if title == "" then return false end
    if IGNORED_TOC[normalize.lower(title)] then return false end
    local key, bookKey = labelKey(title), labelKey(bookTitle)
    if key == "" or key == "tableofcontents" then return false end
    if bookKey ~= "" and (key == bookKey or bookKey:sub(1, #key) == key) then return false end
    return true
end

local function navEntries(markup, navPath, bookTitle)
    local entries = {}
    local lowered = lower(markup)
    local scanStart, scanEnd = 1, #markup
    local pos = 1
    while true do
        local s, e = find(lowered, "<nav[%s>][^>]*>", pos)
        if not s then break end
        local tag = lowered:sub(s, e)
        if tag:find("toc", 1, true) and (tag:find("epub:type", 1, true) or tag:find("type", 1, true)) then
            scanStart = e + 1
            scanEnd = (find(lowered, "</nav", scanStart, true) or #markup + 1) - 1
            break
        end
        pos = e + 1
    end
    local dir = dirOf(navPath)
    pos = scanStart
    while pos <= scanEnd do
        local s, e = find(lowered, "<a[%s>][^>]*>", pos)
        if not s or s > scanEnd then break end
        local close = find(lowered, "</a", e + 1, true)
        if not close or close > scanEnd + 1 then break end
        local href = xhtml.attr(markup:sub(s, e), "href")
        local title = xhtml.plainText(markup:sub(e + 1, close - 1))
        if href and href ~= "" and usableTocTitle(title, bookTitle) then
            local path, fragment = splitHref(href)
            entries[#entries + 1] = { title = title, path = resolve(dir, path), fragment = fragment }
        end
        pos = close + 3
    end
    return entries
end

local function ncxEntries(xml, ncxPath, bookTitle)
    local entries = {}
    local dir = dirOf(ncxPath)
    local lowered = lower(xml)
    local pos = 1
    while true do
        local s = find(lowered, "<navpoint", pos, true)
        if not s then break end
        local nextPoint = find(lowered, "<navpoint", s + 9, true)
        local closePoint = find(lowered, "</navpoint", s + 9, true)
        local sectionEnd = (nextPoint and (not closePoint or nextPoint < closePoint)) and nextPoint or closePoint
        if not sectionEnd then break end
        local ts = find(lowered, "<text", s, true)
        local cs = find(lowered, "<content", s, true)
        if ts and cs and ts < sectionEnd and cs < sectionEnd then
            local textOpenEnd = find(lowered, ">", ts, true)
            local textClose = find(lowered, "</text", textOpenEnd + 1, true)
            local contentEnd = find(lowered, ">", cs, true)
            if textClose and textClose < sectionEnd and contentEnd then
                local title = xhtml.plainText(xml:sub(textOpenEnd + 1, textClose - 1))
                local href = xhtml.attr(xml:sub(cs, contentEnd), "src")
                if href and href ~= "" and usableTocTitle(title, bookTitle) then
                    local path, fragment = splitHref(href)
                    entries[#entries + 1] = { title = title, path = resolve(dir, path), fragment = fragment }
                end
            end
        end
        pos = s + 9
    end
    return entries
end

local function readToc(archive, manifest, epub3, bookTitle)
    local navs, ncxs = {}, {}
    for _, item in ipairs(manifest) do
        if item.properties and (" " .. item.properties .. " "):find("%snav%s") then navs[#navs + 1] = item end
        if lower(item.mediaType or "") == "application/x-dtbncx+xml" then ncxs[#ncxs + 1] = item end
    end
    local function first(list, parser)
        for _, item in ipairs(list) do
            local data = readText(archive, item.path)
            if data then
                local entries = parser(data, item.path, bookTitle)
                if #entries > 0 then return entries end
            end
        end
        return {}
    end
    local entries = epub3 and first(navs, navEntries) or first(ncxs, ncxEntries)
    if #entries > 0 then return entries end
    return epub3 and first(ncxs, ncxEntries) or first(navs, navEntries)
end

-- Lista de páginas (nav page-list do EPUB 3 e pageList do NCX), por documento em minúsculas:
-- { ids = { id → rótulo }, starts = { rótulos das páginas que começam no início do documento } }.
local function readPageList(archive, manifest)
    local list = {}
    local function add(dir, href, label)
        label = label and xhtml.plainText(label) or ""
        if not href or href == "" or label == "" then return end
        local path, fragment = splitHref(href)
        local key = lower(resolve(dir, path))
        local entry = list[key] or { ids = {}, starts = {} }
        list[key] = entry
        if fragment and fragment ~= "" then entry.ids[fragment] = label else entry.starts[#entry.starts + 1] = label end
    end
    for _, item in ipairs(manifest) do
        local isNav = item.properties and (" " .. item.properties .. " "):find("%snav%s")
        local isNcx = lower(item.mediaType or "") == "application/x-dtbncx+xml"
        local data = (isNav or isNcx) and readText(archive, item.path)
        if data then
            local dir, lowered, pos = dirOf(item.path), lower(data), 1
            if isNav then
                while true do
                    local s, e = find(lowered, "<nav[%s>][^>]*>", pos)
                    if not s then break end
                    local stop = find(lowered, "</nav", e + 1, true) or #data + 1
                    if lowered:sub(s, e):find("page-list", 1, true) then
                        local p = e + 1
                        while true do
                            local as, ae = find(lowered, "<a[%s>][^>]*>", p)
                            if not as or as > stop then break end
                            local close = find(lowered, "</a", ae + 1, true)
                            if not close or close > stop then break end
                            add(dir, xhtml.attr(data:sub(as, ae), "href"), data:sub(ae + 1, close - 1))
                            p = close + 3
                        end
                    end
                    pos = e + 1
                end
            else
                while true do
                    local s, e = find(lowered, "<pagetarget[%s>][^>]*>", pos)
                    if not s then break end
                    local stop = find(lowered, "</pagetarget", e + 1, true) or #data + 1
                    local label, src
                    local ts = find(lowered, "<text[%s>]", e + 1)
                    if ts and ts < stop then
                        local te = find(lowered, ">", ts, true)
                        local tc = find(lowered, "</text", te + 1, true)
                        if tc and tc < stop then label = data:sub(te + 1, tc - 1) end
                    end
                    local cs = find(lowered, "<content[%s/>]", e + 1)
                    if cs and cs < stop then
                        local ce = find(lowered, ">", cs, true)
                        src = xhtml.attr(data:sub(cs, ce), "src")
                    end
                    add(dir, src, label)
                    pos = e + 1
                end
            end
        end
    end
    return list
end

-- Página de um id do documento: lista de páginas ("lista") ou padrão page_12, pg12, p-12 ("id").
local function pageLabelFor(listed)
    return function(id)
        local label = listed and listed.ids[id]
        if label then return label, "lista" end
        local l = lower(id)
        local n = l:match("^page[_-]?(%d+)$") or l:match("^pg[_-]?(%d+)$") or l:match("^p[_-]?(%d+)$")
        if n then return tostring(tonumber(n)), "id" end
    end
end

M.SCAN_TITLE_RATIO = 0.5
-- Título só com número também é o de capítulos numerados: só conta em documento do tamanho de uma página
-- (as páginas escaneadas medidas têm de 1,3 a 4 KB; capítulos, de 12 a 200 KB, e um capítulo curto de
-- ~1200 palavras já passa de 9 KB).
M.SCAN_BARE_MAX_BYTES = 6144

-- Número da página escaneada pelo <title> do documento: "Page 12", "Página 12" ou só "12" (bare = true).
local function scannedNumber(head)
    local raw = head and head:match("<[Tt][Ii][Tt][Ll][Ee][^>]*>(.-)</[Tt][Ii][Tt][Ll][Ee]>")
    if not raw then return nil end
    if not utf8util.isValid(raw) then raw = utf8util.fromCp1252(raw) end
    local t = xhtml.plainText(raw)
    local n = t:match("^[Pp]age%s+(%d+)$") or t:match("^[Pp]ágina%s+(%d+)$")
    if n then return tonumber(n), false end
    n = t:match("^(%d+)$")
    return n and tonumber(n), true
end

-- Título de página escaneada ("Page 12") vira "Página 12".
local function translatePage(title)
    local n = title:match("^Page (%d+)$")
    return n and ("Página " .. n) or title
end

M.MIN_IMAGE_SIDE = 200
M.SCAN_DOC_RATIO = 0.8

-- Documentos cujas imagens são fotos de página: se ≥ 80% dos documentos têm exatamente uma imagem e
-- texto, as imagens desses documentos. stats[k] = { images = n, hasText = bool }.
function M.scanImageDocs(stats)
    local set, count = {}, 0
    for k, st in ipairs(stats) do
        if st.images == 1 and st.hasText then
            set[k] = true
            count = count + 1
        end
    end
    if #stats == 0 or count / #stats < M.SCAN_DOC_RATIO then return {} end
    return set
end

local function imageMarksOf(block)
    local list = {}
    for _, part in ipairs(block.parts or {}) do
        if type(part) == "table" and part.mark == "image" then list[#list + 1] = part end
    end
    return list
end

M.CAPTION_MAX_CHARS = 1500 -- legenda maior que isso é texto do livro marcado por engano

-- O grupo `id` contém o bloco (0 é o corpo do documento, que contém tudo)?
local function inside(block, id)
    if id == 0 or block.group == id then return true end
    for _, g in ipairs(block.chain or {}) do if g == id then return true end end
    return false
end

-- Liga cada imagem às legendas vizinhas (depois dela; senão, antes) no mesmo grupo, num grupo que a contém ou
-- num grupo dentro do dela, e devolve o conjunto dos blocos de legenda usados, que saem do fluxo de palavras.
local function attachCaptions(blocks)
    local used = {}
    local function collect(from, step, image)
        local found, chars = {}, 0
        local j = from
        while blocks[j] and blocks[j].caption and not used[j] and #imageMarksOf(blocks[j]) == 0
            and (inside(image, blocks[j].group) or inside(blocks[j], image.group)) do
            chars = chars + #blocks[j].text
            if chars > M.CAPTION_MAX_CHARS then break end
            found[#found + 1] = j
            j = j + step
        end
        return found
    end
    for k, block in ipairs(blocks) do
        local marks = imageMarksOf(block)
        if #marks > 0 then
            local idx = collect(k + 1, 1, block)
            if #idx == 0 then idx = collect(k - 1, -1, block) end
            table.sort(idx)
            local caption, credit = {}, {}
            for _, j in ipairs(idx) do
                used[j] = true
                local list = blocks[j].caption == "credit" and credit or caption
                list[#list + 1] = invisible.strip(blocks[j].text)
            end
            local m = marks[#marks]
            m.caption = table.concat(caption, " ")
            m.credit = table.concat(credit, " ")
        end
    end
    return used
end

-- "Image", "Imagem 3", "capa.jpg", "ROSTO00011o": textos alternativos que não servem de legenda.
function M.usefulAlt(alt)
    if not alt or alt == "" then return false end
    local l = normalize.lower(alt)
    if l:match("^image%s*%d*$") or l:match("^imagem%s*%d*$") then return false end
    if l:match("%.%a%a%a%a?$") then return false end
    if not l:find("%s") and l:find("%d") then return false end -- identificador de arquivo
    return true
end
local usefulAlt = M.usefulAlt

-- Capa: <meta name="cover">, item cover-image e documentos de <guide> type="cover".
local function coverInfo(opf, byId, opfDir)
    local paths, docs = {}, {}
    for _, tag in ipairs(tagsOf(opf, "meta")) do
        if lower(xhtml.attr(tag, "name") or "") == "cover" then
            local item = byId[xhtml.attr(tag, "content") or ""]
            if item then paths[lower(item.path)] = true end
        end
    end
    for _, item in pairs(byId) do
        if item.properties and (" " .. item.properties .. " "):find("%scover%-image%s") then
            paths[lower(item.path)] = true
        end
    end
    for _, tag in ipairs(tagsOf(opf, "reference")) do
        if lower(xhtml.attr(tag, "type") or "") == "cover" then
            local href = xhtml.attr(tag, "href")
            if href then docs[lower(resolve(opfDir, (splitHref(href))))] = true end
        end
    end
    return paths, docs
end

-- Escolhe as imagens que param a leitura (spec 8.3) entre as marcas de imagem do livro.
M.NOTE_MAX_CHARS = 2000
M.NOTE_MAX_BLOCKS = 3

-- Texto que é só o rótulo de uma nota ("81.", "[3]", "*"): a nota continua nos blocos seguintes.
local function labelOnly(t)
    t = t:match("^%s*(.-)%s*$")
    return t:match("^[%[%(]?%d+[%]%)%.]?$") ~= nil or isNoteSymbol(t)
end

-- Texto de nota de cada bloco com âncora: o bloco, ou, se for só o rótulo, ele e os seguintes até outra âncora,
-- um título, NOTE_MAX_BLOCKS blocos ou NOTE_MAX_CHARS caracteres.
local function trim(t) return (t:match("^%s*(.-)%s*$")) end

local function anchorTexts(blocks, docPath, out)
    local prefix = lower(docPath) .. "#"
    for k, block in ipairs(blocks) do
        if block.anchors then
            local text = trim(invisible.strip(block.text))
            if labelOnly(text) then
                local j = k + 1
                while blocks[j] and j - k <= M.NOTE_MAX_BLOCKS - 1 and not blocks[j].anchors and not blocks[j].heading
                    and #text < M.NOTE_MAX_CHARS do
                    local t = trim(invisible.strip(blocks[j].text))
                    if t ~= "" then text = text .. " " .. t end
                    j = j + 1
                end
            end
            if #text > M.NOTE_MAX_CHARS then text = text:sub(1, M.NOTE_MAX_CHARS):gsub("[\128-\191]*$", "") .. "…" end
            for _, id in ipairs(block.anchors) do
                local key = prefix .. id
                if out[key] == nil then out[key] = text end
            end
        end
    end
end

-- Tabelas do documento: { [id] = { rows = {{células}}, head = linhas de cabeçalho, caption, data = bool } }.
-- De dados: pelo menos 2 linhas com pelo menos 2 células.
local function tablesOf(blocks)
    local tables = {}
    for _, block in ipairs(blocks) do
        local c, capId = block.cell, block.tableCaption
        local id = c and c.table or capId
        if id then
            local t = tables[id] or { cells = {}, heads = {}, caption = nil }
            tables[id] = t
            local text = invisible.strip(block.text)
            if c then
                t.cells[c.row] = t.cells[c.row] or {}
                local old = t.cells[c.row][c.col]
                t.cells[c.row][c.col] = (old and old ~= "") and (old .. " " .. text) or text
                if c.head then t.heads[c.row] = t.heads[c.row] ~= false else t.heads[c.row] = false end
            elseif text ~= "" then
                t.caption = t.caption and (t.caption .. " " .. text) or text
            end
        end
    end
    for _, t in pairs(tables) do
        local maxRow, wide = 0, 0
        for r in pairs(t.cells) do maxRow = math.max(maxRow, r) end
        t.rows, t.head = {}, 0
        local leading = true
        for r = 1, maxRow do
            local row = t.cells[r]
            if row then
                local maxCol = 0
                for col in pairs(row) do maxCol = math.max(maxCol, col) end
                local list = {}
                for col = 1, maxCol do list[col] = row[col] or "" end
                t.rows[#t.rows + 1] = list
                if maxCol >= 2 then wide = wide + 1 end
                if leading and t.heads[r] then t.head = t.head + 1 else leading = false end
            end
        end
        t.data = #t.rows >= 2 and wide >= 2
        t.cells, t.heads = nil, nil
    end
    return tables
end

local function chooseImages(book, archive, docs, stats, cover, scanned)
    local scanDocs = M.scanImageDocs(stats)
    local frontDocs = {} -- documentos do começo só com imagens (capa, folha de rosto ilustrada)
    for k, st in ipairs(stats) do
        if st.hasText then break end
        if st.images > 0 then frontDocs[k] = true end
    end
    local uses = {}
    for _, im in ipairs(book.images) do uses[im.path] = (uses[im.path] or 0) + 1 end
    local chosen = {}
    for _, im in ipairs(book.images) do
        local d = im.doc
        local keep = true
        if cover.paths[lower(im.path)] or cover.docs[lower(docs[d] or "")] or frontDocs[d] then keep = false end
        if keep and (scanDocs[d] or (scanned and scanned[d])) then keep = false end
        if keep and uses[im.path] > 1 then keep = false end
        local caption, credit = im.caption or "", im.credit or ""
        if keep and not archive:has(im.path) then keep = caption ~= "" or credit ~= "" end
        if keep and not im.figure and caption == "" and credit == "" then
            local w, h = im.width, im.height
            if not (w and h) then
                local head = archive:readHead(im.path, imagesize.HEAD_BYTES)
                w, h = imagesize.of(head)
            end
            keep = w ~= nil and h ~= nil and math.min(w, h) >= M.MIN_IMAGE_SIDE
        end
        if im.kind == "table" then
            chosen[#chosen + 1] = { at = im.at, kind = "table", path = "", rows = im.rows, head = im.head,
                caption = im.caption or "", credit = "" }
        elseif keep then
            if caption == "" and usefulAlt(im.alt) then caption = im.alt end
            chosen[#chosen + 1] = { at = im.at, path = im.path, caption = caption, credit = credit }
        end
    end
    book.images = chosen
    book:numberImages()
end

-- Pacote OPF do EPUB: texto, caminho, pasta, manifesto (lista e por id). nil se não houver.
local function openPackage(archive)
    local container = archive:read("META-INF/container.xml")
    local opfPath
    if container then
        local tag = container:match("<rootfile[%s][^>]*>")
        opfPath = tag and xhtml.attr(tag, "full-path")
    end
    if not opfPath then
        for _, n in ipairs(archive:list()) do
            if lower(n):match("%.opf$") then opfPath = n break end
        end
    end
    if not opfPath then return nil end
    opfPath = resolve("", opfPath)
    local opf = readText(archive, opfPath)
    if not opf then return nil end
    local opfDir = dirOf(opfPath)
    local manifest, byId = {}, {}
    for _, tag in ipairs(tagsOf(opf, "item")) do
        local id, href = xhtml.attr(tag, "id"), xhtml.attr(tag, "href")
        if id and href then
            local item = { id = id, path = resolve(opfDir, href), mediaType = xhtml.attr(tag, "media-type") or "",
                properties = xhtml.attr(tag, "properties") }
            manifest[#manifest + 1] = item
            byId[id] = item
        end
    end
    return { opf = opf, opfPath = opfPath, opfDir = opfDir, manifest = manifest, byId = byId }
end

local function spineOf(pkg)
    local spine = {}
    for _, tag in ipairs(tagsOf(pkg.opf, "itemref")) do
        local item = pkg.byId[xhtml.attr(tag, "idref") or ""]
        if item then
            local ext = lower(item.path:match("%.(%w+)$") or "")
            if CONTENT_TYPES[lower(item.mediaType)] or CONTENT_EXT[ext] then spine[#spine + 1] = item end
        end
    end
    return spine
end

-- Primeira imagem (<img src> ou <image xlink:href>) de um documento, resolvida a partir dele.
local function firstImage(markup, docPath)
    local best, bestPos
    for _, pat in ipairs({ "<[iI][mM][gG]%s[^>]*>", "<[%w]*:?image%s[^>]*>" }) do
        local s, e = markup:find(pat)
        if s and (not bestPos or s < bestPos) then
            local tag = markup:sub(s, e)
            local src = xhtml.attr(tag, "src") or xhtml.attr(tag, "xlink:href") or xhtml.attr(tag, "href")
            if src then best, bestPos = src, s end
        end
    end
    return best and resolve(dirOf(docPath), (splitHref(best))) or nil
end

-- Caminho da capa no zip: <meta name="cover">, item cover-image, a imagem do documento de capa do <guide>;
-- senão a primeira imagem dos primeiros documentos (até 3: há livros cujo 1º item do spine não existe e o
-- seguinte é o sumário). nil se não houver.
M.COVER_SPINE_DOCS = 3
function M.coverHref(archive)
    local pkg = openPackage(archive)
    if not pkg then return nil end
    local paths, docs = coverInfo(pkg.opf, pkg.byId, pkg.opfDir)
    for _, item in ipairs(pkg.manifest) do
        if paths[lower(item.path)] then return item.path end
    end
    local candidates = {}
    for _, item in ipairs(pkg.manifest) do
        if docs[lower(item.path)] then candidates[#candidates + 1] = item end
    end
    local spine = spineOf(pkg)
    for k = 1, math.min(M.COVER_SPINE_DOCS, #spine) do candidates[#candidates + 1] = spine[k] end
    for _, item in ipairs(candidates) do
        local markup = readText(archive, item.path)
        local href = markup and firstImage(markup, item.path)
        if href then return href end
    end
    return nil
end

function M.parse(archive, name, onProgress)
    if hasDrm(archive) then return nil, M.DRM_MESSAGE end
    local pkg = openPackage(archive)
    if not pkg then return nil, "EPUB sem pacote OPF." end
    local opf, opfDir, manifest, byId = pkg.opf, pkg.opfDir, pkg.manifest, pkg.byId
    local spine = spineOf(pkg)
    if #spine == 0 then return nil, "Não encontrei texto neste livro." end

    local title = M.chooseTitle(dcValue(opf, "title"), name)
    local author = dcValue(opf, "creator")
    local version = (opf:match("<package[^>]-version%s*=%s*[\"']([^\"']+)") or "")
    local toc = readToc(archive, manifest, version:sub(1, 1) == "3", title)
    for _, e in ipairs(toc) do e.title = translatePage(e.title) end

    -- entradas do sumário agrupadas por documento, na ordem do sumário
    local tocByPath = {}
    for _, e in ipairs(toc) do
        local key = lower(e.path)
        tocByPath[key] = tocByPath[key] or {}
        table.insert(tocByPath[key], e)
    end

    local cover = {}
    cover.paths, cover.docs = coverInfo(opf, byId, opfDir)
    local docs, stats = {}, {}
    local pageList = readPageList(archive, manifest)

    -- livro escaneado (um documento por página): ≥ 50% dos documentos com <title> de página
    local scanNum, scannedCount = {}, 0
    for i, item in ipairs(spine) do
        local n, bare = scannedNumber((archive:readHead(item.path, 4096)))
        if n and bare then
            local entry = archive:find(item.path)
            if entry and entry.usize > M.SCAN_BARE_MAX_BYTES then n = nil end
        end
        if n then scanNum[i], scannedCount = n, scannedCount + 1 end
    end
    if scannedCount / #spine < M.SCAN_TITLE_RATIO then scanNum, scannedCount = {}, 0 end
    local trailing = {} -- número impresso no fim de cada página escaneada: { index, delta }
    local calls, ownKeys, anchors = {}, {}, {} -- chamadas de nota do livro, ids das chamadas, textos das âncoras

    local b = bookbuilder.new()
    for i, item in ipairs(spine) do
        docs[i] = item.path
        stats[i] = { images = 0, hasText = false }
        local data = readText(archive, item.path)
        if data then
            -- metade do tempo do documento é a leitura do HTML, metade a montagem das palavras
            local listed = pageList[lower(item.path)]
            local blocks = xhtml.blocks(data, onProgress and function(f)
                onProgress((i - 1 + 0.5 * f) / #spine)
            end, { pageLabel = pageLabelFor(listed), callBase = #calls })
            local docDir = dirOf(item.path)
            for _, call in ipairs(blocks.calls or {}) do
                local target
                if call.href and call.href ~= "" then
                    local path, fragment = splitHref(call.href)
                    local targetPath = path == "" and item.path or resolve(docDir, path)
                    -- link para uma página (índice remissivo) não é nota
                    if fragment and fragment ~= "" and not pageLabelFor(pageList[lower(targetPath)])(fragment) then
                        target = lower(targetPath) .. "#" .. fragment
                    end
                end
                calls[#calls + 1] = { target = target, label = call.label }
                local own = call.id and call.id ~= "" and (lower(item.path) .. "#" .. call.id)
                if own and not ownKeys[own] then ownKeys[own] = #calls end
            end
            anchorTexts(blocks, item.path, anchors)
            local tables = tablesOf(blocks)
            local captionsUsed = attachCaptions(blocks)
            for k, block in ipairs(blocks) do
                for _, m in ipairs(imageMarksOf(block)) do
                    m.doc = i
                    m.path = resolve(docDir, (splitHref(m.src)))
                    stats[i].images = stats[i].images + 1
                end
                if block.text ~= "" and not captionsUsed[k] then stats[i].hasText = true end
            end
            local entries = tocByPath[lower(item.path)] or {}
            -- índice do bloco em que cada entrada começa: âncora, ou o primeiro bloco
            local startsAt = {}
            for _, e in ipairs(entries) do
                local at = 1
                if e.fragment then
                    for k, block in ipairs(blocks) do
                        local found = false
                        for _, id in ipairs(block.anchors or {}) do
                            if id == e.fragment then found = true break end
                        end
                        if found then at = k break end
                    end
                end
                startsAt[at] = startsAt[at] or {}
                table.insert(startsAt[at], e.title)
            end
            -- sem sumário: capítulos pelos títulos h1/h2 ou, se o documento não tiver, pelo <title> dele
            local docTitle
            local pageNum = scanNum[i]
            local wordsBefore = #b.words
            if pageNum then b:mark({ mark = "page", label = tostring(pageNum), source = "escaneada" }) end
            for _, label in ipairs(listed and listed.starts or {}) do
                b:mark({ mark = "page", label = label, source = "lista" })
            end
            if #toc == 0 and not pageNum then
                local hasHeading = false
                for _, block in ipairs(blocks) do
                    if block.heading and block.heading <= 2 then hasHeading = true break end
                end
                if not hasHeading then
                    local raw = data:match("<[Tt][Ii][Tt][Ll][Ee][^>]*>(.-)</[Tt][Ii][Tt][Ll][Ee]>")
                    local t = raw and xhtml.plainText(raw) or ""
                    if usableTocTitle(t, title) then docTitle = translatePage(t) end
                end
            end
            for k, block in ipairs(blocks) do
                if onProgress and k % M.PROGRESS_BLOCKS == 0 then onProgress((i - 1 + 0.5 + 0.5 * k / #blocks) / #spine) end
                if k == 1 and docTitle then b:chapter(docTitle) end
                for _, t in ipairs(startsAt[k] or {}) do b:chapter(t) end
                if #toc == 0 and block.heading and block.heading <= 2 then
                    b:chapter(translatePage(invisible.strip(block.text)))
                end
                local tid = block.cell and block.cell.table or block.tableCaption
                local tab = tid and tables[tid]
                if tab and tab.data then
                    -- tabela de dados: sai do fluxo e vira uma parada, na posição do primeiro bloco dela
                    if not tab.marked then
                        tab.marked = true
                        b:mark({ mark = "image", kind = "table", rows = tab.rows, head = tab.head,
                            caption = tab.caption or "", path = "" })
                    end
                elseif not captionsUsed[k] then
                    if block.parts then b:paragraphParts(block.parts) else b:paragraph(block.text) end
                end
            end
            if #blocks == 0 then
                for _, t in ipairs(startsAt[1] or {}) do b:chapter(t) end
            end
            local last = #b.words > wordsBefore and b.words[#b.words]
            if pageNum and last and last:match("^%d+$") then
                trailing[#trailing + 1] = { index = #b.words, delta = tonumber(last) - pageNum }
            end
        end
        if onProgress then onProgress(i / #spine) end
    end
    -- o número impresso no fim da página escaneada sai quando o mesmo desvio aparece em ≥ 50% delas
    local counts, best = {}, nil
    for _, t in ipairs(trailing) do counts[t.delta] = (counts[t.delta] or 0) + 1 end
    for d, c in pairs(counts) do
        if not best or c > counts[best] or (c == counts[best] and d < best) then best = d end
    end
    if best and counts[best] >= M.SCAN_TITLE_RATIO * scannedCount then
        local drop = {}
        for _, t in ipairs(trailing) do if t.delta == best then drop[#drop + 1] = t.index end end
        b:dropWords(drop)
    end

    local book = b:build({ title = title, author = author })
    -- notas: chamada → texto do bloco com a âncora. Um link para outra chamada que veio antes dele é o link de
    -- volta da nota (quando os dois apontam um para o outro, o primeiro na leitura é a chamada).
    local notes = {}
    for _, r in ipairs(book.noteRefs) do
        local call = calls[r.id]
        local back = call and call.target and ownKeys[call.target] and ownKeys[call.target] < r.id
        local text = call and call.target and not back and anchors[call.target]
        if text and text ~= "" then notes[#notes + 1] = { at = r.at, label = call.label or "", text = text } end
    end
    table.sort(notes, function(x, y) return x.at < y.at end)
    book.notes, book.noteRefs = notes, nil
    book.pages = paging.choose(book.pages, #book.words)
    local scannedDocs = {}
    for i in pairs(scanNum) do scannedDocs[i] = true end
    chooseImages(book, archive, docs, stats, cover, scannedDocs)
    return book
end

return M
