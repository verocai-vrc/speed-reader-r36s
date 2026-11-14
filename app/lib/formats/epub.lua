-- EPUB 2 e 3: container → OPF (metadados, manifest, spine) → sumário (nav ou toc.ncx) → texto.
-- Segue EpubConverter/EpubPackage do Nano, com âncoras do sumário mapeadas para o bloco certo.
local xhtml = require("formats.xhtml")
local normalize = require("normalize")
local utf8util = require("utf8util")
local bookbuilder = require("bookbuilder")

local M = {}
M.DRM_MESSAGE = "Este livro tem DRM e não pode ser aberto."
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

-- Título de página escaneada ("Page 12") vira "Página 12".
local function translatePage(title)
    local n = title:match("^Page (%d+)$")
    return n and ("Página " .. n) or title
end

function M.parse(archive, name, onProgress)
    if hasDrm(archive) then return nil, M.DRM_MESSAGE end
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
    if not opfPath then return nil, "EPUB sem pacote OPF." end
    opfPath = resolve("", opfPath)
    local opf = readText(archive, opfPath)
    if not opf then return nil, "EPUB sem pacote OPF." end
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
    local spine = {}
    for _, tag in ipairs(tagsOf(opf, "itemref")) do
        local item = byId[xhtml.attr(tag, "idref") or ""]
        if item then
            local ext = lower(item.path:match("%.(%w+)$") or "")
            if CONTENT_TYPES[lower(item.mediaType)] or CONTENT_EXT[ext] then spine[#spine + 1] = item end
        end
    end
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

    local b = bookbuilder.new()
    for i, item in ipairs(spine) do
        local data = readText(archive, item.path)
        if data then
            -- metade do tempo do documento é a leitura do HTML, metade a montagem das palavras
            local blocks = xhtml.blocks(data, onProgress and function(f)
                onProgress((i - 1 + 0.5 * f) / #spine)
            end)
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
            if #toc == 0 then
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
                if #toc == 0 and block.heading and block.heading <= 2 then b:chapter(translatePage(block.text)) end
                b:paragraph(block.text)
            end
            if #blocks == 0 then
                for _, t in ipairs(startsAt[1] or {}) do b:chapter(t) end
            end
        end
        if onProgress then onProgress(i / #spine) end
    end
    return b:build({ title = title, author = author })
end

return M
