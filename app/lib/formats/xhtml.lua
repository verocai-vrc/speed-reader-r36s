-- Extrai blocos de texto de XHTML/HTML sem parser XML completo (como o EpubContentParser do Nano):
-- ignora head/script/style/svg/math/nav; tags de bloco e <br> separam blocos; h1–h6 viram títulos.
local normalize = require("normalize")

local M = {}

local SKIP = { head = true, script = true, style = true, svg = true, math = true, nav = true, title = true }
local BLOCK = {}
for _, n in ipairs({ "address", "article", "aside", "blockquote", "body", "br", "dd", "div", "dl", "dt",
    "figcaption", "figure", "footer", "header", "hr", "li", "main", "ol", "p", "pre", "section", "table",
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

-- Lista de blocos {text=string, heading=1..6|nil, anchors={id,...}|nil}.
-- onProgress(fração do texto já lida) é chamado a cada PROGRESS_BLOCKS blocos (documentos enormes).
function M.blocks(s, onProgress)
    local blocks = {}
    local parts, np = {}, 0
    local heading = nil
    local anchors = nil
    local skipDepth, skipName = 0, nil
    local pos, len = 1, #s

    local function flush()
        if np > 0 then
            local text = normalize.text(normalize.decodeEntities(table.concat(parts, "", 1, np)))
            np = 0
            if text ~= "" then
                blocks[#blocks + 1] = { text = text, heading = heading, anchors = anchors }
                anchors = nil
                if onProgress and #blocks % M.PROGRESS_BLOCKS == 0 then onProgress(pos / (len + 1)) end
            end
        end
    end

    while pos <= len do
        local lt = find(s, "<", pos, true)
        if skipDepth == 0 then
            local stop = (lt or len + 1) - 1
            if stop >= pos then
                np = np + 1
                parts[np] = sub(s, pos, stop)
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
                np = np + 1
                parts[np] = (sub(s, lt + 9, e - 1):gsub("&", "&amp;"))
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
            if skipDepth > 0 then
                if name == skipName and not selfClosing then
                    skipDepth = skipDepth + (closing and -1 or 1)
                end
            elseif SKIP[name] then
                if not closing and not selfClosing then
                    flush()
                    skipDepth, skipName = 1, name
                end
            else
                if BLOCK[name] then flush() end
                local level = name:match("^h([1-6])$")
                if level then heading = (not closing) and tonumber(level) or nil end
                if not closing then
                    local id = M.attr(tag, "id") or M.attr(tag, "name")
                    if id and id ~= "" then
                        anchors = anchors or {}
                        anchors[#anchors + 1] = id
                    end
                end
            end
        end
    end
    flush()
    return blocks
end

return M
