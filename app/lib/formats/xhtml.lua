-- Extrai blocos de texto de XHTML/HTML sem parser XML completo (como o EpubContentParser do Nano):
-- ignora head/script/style/svg/math/nav; tags de bloco e <br> separam blocos; h1–h6 viram títulos.
local normalize = require("normalize")
local marks = require("marks")

local M = {}

local SKIP = { head = true, script = true, style = true, svg = true, math = true, nav = true, title = true }
local BLOCK = {}
for _, n in ipairs({ "address", "article", "aside", "blockquote", "body", "br", "dd", "div", "dl", "dt",
    "caption", "figcaption", "figure", "footer", "header", "hr", "li", "main", "ol", "p", "pre", "section", "table",
    "tbody", "td", "tfoot", "th", "thead", "tr", "ul", "h1", "h2", "h3", "h4", "h5", "h6" }) do
    BLOCK[n] = true
end

local find, sub, lower = string.find, string.sub, string.lower

-- Valor de um atributo dentro do texto de uma tag.
function M.attr(tag, name)
    local pattern = "[%s\"']" .. name:gsub("[%-:]", "%%%0") .. "%s*=%s*([\"'])(.-)%1"
    local _, _, _, value = find(" " .. tag, pattern)
    return value
end

-- Remove tags e decodifica entidades de um trecho (títulos de sumário, metadados).
function M.plainText(fragment)
    local text = fragment:gsub("<!%[CDATA%[(.-)%]%]>", "%1"):gsub("<[^>]*>", " ")
    return normalize.text(normalize.decodeEntities(text))
end

M.PROGRESS_BLOCKS = 500

-- Ênfase que vira itálico (marcas invisíveis no texto).
local EMPHASIS = { em = true, i = true, cite = true, dfn = true, var = true }
-- Elementos em linha cujo id identifica a chamada de nota que eles envolvem (<sup id="r1"><a href="#n1">).
local INLINE_ID = { sup = true, span = true, small = true }

M.stripMarks = marks.strip

-- Contêineres que agrupam uma imagem e a sua legenda.
local GROUP = { figure = true, div = true, section = true, aside = true }
local NOTE_SYMBOLS = { ["*"] = true, ["**"] = true, ["***"] = true, ["†"] = true, ["‡"] = true, ["§"] = true,
    ["††"] = true }

-- Texto visível de uma chamada de nota: "1", "[12]", "(3)", "*", "†"…
local function isNoteLabel(text)
    if text:match("^[%[%(]?%d+[%]%)]?$") then return true end
    return NOTE_SYMBOLS[text] == true
end

local function hasToken(value, token)
    return value ~= nil and (" " .. lower(value) .. " "):find("[%s:]" .. token .. "[%s]") ~= nil
end

-- Legenda pela tag e pela classe: "caption", "credit" ou nil.
local function classKind(tagName, class)
    local c = lower(class or "")
    if c:find("credit", 1, true) or c:find("credito", 1, true) or c:find("crédito", 1, true) then return "credit" end
    if tagName == "figcaption" or c:find("caption", 1, true) or c:find("legenda", 1, true) then return "caption" end
    return nil
end

-- Legenda que começa com © ou (c) é crédito.
local function captionKind(kind, text)
    if kind == "caption" and (text:sub(1, 2) == "\194\169" or text:match("^%([cC]%)")) then return "credit" end
    return kind
end

-- Elementos de bloco sem conteúdo: separam blocos mas não abrem contexto.
local VOID_BLOCK = { br = true, hr = true }

-- Posição logo depois do fechamento `</name>` correspondente (sem aninhamento da mesma tag), e o miolo.
local closePatterns = {}
local function closeOf(s, from, name)
    local pattern = closePatterns[name]
    if not pattern then
        pattern = "</%s*" .. name:gsub("%a", function(c) return "[" .. c:lower() .. c:upper() .. "]" end)
            :gsub("[%-:]", "%%%0") .. "%s*>"
        closePatterns[name] = pattern
    end
    local cs, ce = find(s, pattern, from)
    if not cs then return nil end
    return ce + 1, sub(s, from, cs - 1)
end

local function number(v)
    local n = v and tonumber(v)
    if n and n > 0 then return math.floor(n) end
    return nil
end

-- Lista de blocos {text, heading, anchors, parts, caption, group, chain}.
--   caption: "caption"/"credit" pelo bloco aberto mais próximo que é legenda (figcaption, classe caption,
--   legenda, crédito); chain: grupos abertos, do mais externo ao bloco (só em legendas e blocos com imagem).
--   text: texto do bloco sem marcas de página/imagem (com as marcas invisíveis de itálico e nota, ver marks.lua);
--   parts (só com marcas): textos e marcas
--   {mark="page", label, source} / {mark="image", src, width, height, alt, figure} na ordem.
--   cell (blocos dentro de td/th): {table, row, col, head}; tableCaption: id da tabela da <caption>.
-- O resultado tem também `calls`: chamadas de nota { href, id, label }, na ordem das marcas marks.note(k).
-- opts.pageLabel(id) -> rótulo, origem: ids que são páginas (lista de páginas ou padrão de id).
-- opts.callBase: as marcas de nota são numeradas a partir de callBase + 1 (numeração do livro inteiro).
-- onProgress(fração do texto já lida) é chamado a cada PROGRESS_BLOCKS blocos (documentos enormes).
function M.blocks(s, onProgress, opts)
    opts = opts or {}
    local pageLabel = opts.pageLabel
    local blocks = {}
    local segs, cur, nc = {}, {}, 0
    local hasMarks = false
    local heading = nil
    local anchors = nil
    local skipDepth, skipName = 0, nil
    local groups, groupCount, figureDepth = {}, 0, 0
    local open = {} -- blocos abertos: { name, kind }
    local svgW, svgH
    local pos, len = 1, #s
    local calls, lastOpenId = {}, nil
    local emDepth, blockEmDepth = 0, 0
    local tableDepth, tableCount, curTable, cell, inCaption, inHead = 0, 0, nil, nil, false, false

    local function pushText()
        if nc > 0 then
            segs[#segs + 1] = table.concat(cur, "", 1, nc)
            nc = 0
        end
    end

    local function addMark(m)
        pushText()
        segs[#segs + 1] = m
        hasMarks = true
    end

    local function clean(raw) return normalize.text(normalize.decodeEntities(raw)) end

    local function marker(m)
        nc = nc + 1
        cur[nc] = m
    end

    local function addCall(href, id, label)
        calls[#calls + 1] = { href = href, id = id, label = label }
        marker(marks.note((opts.callBase or 0) + #calls))
        -- o id da chamada também é âncora: a nota pode apontar para o link de volta dela
        if id and id ~= "" then
            anchors = anchors or {}
            anchors[#anchors + 1] = id
        end
    end

    local function visible(t) return (marks.strip(t):match("^%s*(.-)%s*$")) end

    local function flush()
        pushText()
        -- itálico que atravessa blocos: cada bloco fecha o seu trecho e o seguinte reabre
        local carryIn, carryOut = blockEmDepth > 0, emDepth > 0
        blockEmDepth = emDepth
        if #segs == 0 then return end
        local raw = {}
        for _, seg in ipairs(segs) do
            if type(seg) == "string" then raw[#raw + 1] = seg end
        end
        local text = clean(table.concat(raw))
        if visible(text) == "" then text = "" end
        if text ~= "" then
            if carryIn then text = marks.EM_OPEN .. text end
            if carryOut then text = text .. marks.EM_CLOSE end
        end
        local parts
        if hasMarks then
            parts = {}
            local firstText, lastText
            for _, seg in ipairs(segs) do
                if type(seg) == "string" then
                    local t = clean(seg)
                    if visible(t) ~= "" then
                        parts[#parts + 1] = t
                        firstText = firstText or #parts
                        lastText = #parts
                    end
                else
                    parts[#parts + 1] = seg
                end
            end
            if firstText and carryIn then parts[firstText] = marks.EM_OPEN .. parts[firstText] end
            if lastText and carryOut then parts[lastText] = parts[lastText] .. marks.EM_CLOSE end
        end
        local withImage = false
        for _, seg in ipairs(segs) do
            if type(seg) == "table" and seg.mark == "image" then withImage = true break end
        end
        segs, hasMarks = {}, false
        if text ~= "" or parts then
            local group = groups[#groups]
            local kind
            if text ~= "" then
                for k = #open, 1, -1 do
                    if open[k].kind then kind = captionKind(open[k].kind, text) break end
                end
            end
            local chain
            if kind or withImage then
                chain = {}
                for k, g in ipairs(groups) do chain[k] = g.id end
            end
            blocks[#blocks + 1] = { text = text, heading = heading, anchors = anchors, parts = parts,
                caption = kind, group = group and group.id or 0, chain = chain, cell = cell,
                tableCaption = (inCaption and curTable) and curTable.id or nil }
            anchors = nil
            if onProgress and #blocks % M.PROGRESS_BLOCKS == 0 then onProgress(pos / (len + 1)) end
        end
    end

    local function imageMark(tag, w, h)
        local src = M.attr(tag, "src") or M.attr(tag, "xlink:href") or M.attr(tag, "href")
        if not src or src == "" then return end
        addMark({ mark = "image", src = src, width = number(M.attr(tag, "width")) or w,
            height = number(M.attr(tag, "height")) or h, alt = clean(M.attr(tag, "alt") or ""),
            figure = figureDepth > 0 })
    end

    while pos <= len do
        local lt = find(s, "<", pos, true)
        if skipDepth == 0 then
            local stop = (lt or len + 1) - 1
            if stop >= pos then
                nc = nc + 1
                cur[nc] = sub(s, pos, stop)
                if find(cur[nc], "%S") then lastOpenId = nil end
            end
        end
        if not lt then break end
        local second = sub(s, lt + 1, lt + 1)
        if sub(s, lt, lt + 3) == "<!--" then
            local e = find(s, "-->", lt + 4, true)
            pos = e and e + 3 or len + 1
        elseif sub(s, lt, lt + 8) == "<![CDATA[" then
            local e = find(s, "]]>", lt + 9, true) or len + 1
            if skipDepth == 0 then
                nc = nc + 1
                cur[nc] = (sub(s, lt + 9, e - 1):gsub("&", "&amp;"))
            end
            pos = e + 3
        elseif second == "!" or second == "?" then
            local e = find(s, ">", lt + 1, true)
            pos = e and e + 1 or len + 1
        else
            local gt = find(s, ">", lt + 1, true)
            if not gt then break end
            local tag = sub(s, lt + 1, gt - 1)
            pos = gt + 1
            local closing = sub(tag, 1, 1) == "/"
            local name = lower(tag:match("^/?%s*([%w:_%-]+)") or "")
            name = name:gsub("^.*:", "")
            local selfClosing = sub(tag, -1) == "/"
            local epubType = (not closing) and M.attr(tag, "epub:type") or nil
            local role = (not closing) and M.attr(tag, "role") or nil
            if skipDepth > 0 then
                if name == skipName and not selfClosing then
                    skipDepth = skipDepth + (closing and -1 or 1)
                elseif skipName == "svg" and name == "image" and not closing then
                    imageMark(tag, svgW, svgH)
                end
            elseif SKIP[name] then
                if not closing and not selfClosing then
                    flush()
                    skipDepth, skipName = 1, name
                    if name == "svg" then svgW, svgH = number(M.attr(tag, "width")), number(M.attr(tag, "height")) end
                end
            elseif hasToken(epubType, "backlink") or role == "doc-backlink" then
                -- link de volta da nota para o texto: some sem virar chamada
                if not selfClosing then pos = closeOf(s, pos, name) or pos end
            elseif hasToken(epubType, "noteref") or role == "doc-noteref" then
                -- chamada de nota marcada: some com o conteúdo e deixa a marca invisível
                -- sem fechamento, só a tag sai (o resto do documento fica)
                local body = ""
                if not selfClosing then
                    local after, inner = closeOf(s, pos, name)
                    if after then pos, body = after, inner end
                end
                local href = M.attr(tag, "href") or body:match("[Hh][Rr][Ee][Ff]%s*=%s*[\"']([^\"']*)[\"']")
                addCall(href, M.attr(tag, "id") or lastOpenId, M.plainText(body))
            elseif hasToken(epubType, "pagebreak") or role == "doc-pagebreak" then
                if BLOCK[name] then flush() end
                local inner = ""
                if not selfClosing then
                    local after, body = closeOf(s, pos, name)
                    pos = after or pos
                    inner = body and M.plainText(body) or ""
                end
                local label = M.attr(tag, "title") or M.attr(tag, "aria-label") or inner
                label = clean(label or "")
                if label ~= "" then addMark({ mark = "page", label = label, source = "quebra" }) end
                local id = M.attr(tag, "id")
                if id and id ~= "" then
                    anchors = anchors or {}
                    anchors[#anchors + 1] = id
                end
            elseif name == "a" and not closing and not selfClosing and (M.attr(tag, "href") or ""):find("#", 1, true)
                and (function()
                    local after, body = closeOf(s, pos, "a")
                    local label = after and M.plainText(body)
                    if label and isNoteLabel(label) then
                        pos = after
                        addCall(M.attr(tag, "href"), M.attr(tag, "id") or lastOpenId, label)
                        return true
                    end
                    return false
                end)() then
                -- chamada de nota por link ("1", "[12]", "*"): some e deixa a marca invisível
            else
                if BLOCK[name] then
                    flush()
                    if closing then
                        for k = #open, 1, -1 do
                            if open[k].name == name then
                                for _ = k, #open do table.remove(open) end
                                break
                            end
                        end
                    elseif not (VOID_BLOCK[name] or selfClosing) then
                        -- <p> sem fechamento termina no próximo <p>, como no HTML
                        if name == "p" and open[#open] and open[#open].name == "p" then table.remove(open) end
                        open[#open + 1] = { name = name, kind = classKind(name, M.attr(tag, "class")) }
                    end
                end
                if GROUP[name] and not selfClosing then
                    if closing then
                        for k = #groups, 1, -1 do
                            if groups[k].name == name then
                                for _ = k, #groups do table.remove(groups) end
                                break
                            end
                        end
                    else
                        groupCount = groupCount + 1
                        groups[#groups + 1] = { name = name, id = groupCount }
                    end
                end
                if name == "figure" and not selfClosing then
                    figureDepth = math.max(0, figureDepth + (closing and -1 or 1))
                end
                if EMPHASIS[name] and not selfClosing then
                    if closing then
                        if emDepth > 0 then
                            emDepth = emDepth - 1
                            if emDepth == 0 then marker(marks.EM_CLOSE) end
                        end
                    else
                        emDepth = emDepth + 1
                        if emDepth == 1 then marker(marks.EM_OPEN) end
                    end
                end
                if name == "table" and not selfClosing then
                    if closing then
                        tableDepth = math.max(0, tableDepth - 1)
                        if tableDepth == 0 then curTable, cell, inCaption, inHead = nil, nil, false, false end
                    else
                        tableDepth = tableDepth + 1
                        if tableDepth == 1 then
                            tableCount = tableCount + 1
                            curTable = { id = tableCount, row = 0, col = 0 }
                        end
                    end
                elseif curTable and tableDepth == 1 and not selfClosing then
                    if name == "tr" and not closing then
                        curTable.row, curTable.col = curTable.row + 1, 0
                    elseif name == "td" or name == "th" then
                        if closing then
                            cell = nil
                        else
                            curTable.row = math.max(1, curTable.row)
                            curTable.col = curTable.col + 1
                            cell = { table = curTable.id, row = curTable.row, col = curTable.col,
                                head = name == "th" or inHead }
                        end
                    elseif name == "thead" then
                        inHead = not closing
                    elseif name == "caption" then
                        inCaption = not closing
                    end
                end
                local level = name:match("^h([1-6])$")
                if level then heading = (not closing) and tonumber(level) or nil end
                if not closing then
                    local id = M.attr(tag, "id") or M.attr(tag, "name")
                    if INLINE_ID[name] then lastOpenId = id end
                    if id and id ~= "" then
                        anchors = anchors or {}
                        anchors[#anchors + 1] = id
                        local label, source
                        if pageLabel then label, source = pageLabel(id) end
                        if label then addMark({ mark = "page", label = label, source = source }) end
                    end
                    if name == "img" then imageMark(tag) end
                end
            end
        end
    end
    flush()
    blocks.calls = calls
    return blocks
end

return M
