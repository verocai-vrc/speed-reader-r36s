local zip = require("zip")
local inflate = require("inflate")

local FIXTURE = "tests/fixtures/mini.epub"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local function biggestDesktopEpub()
    local p = io.popen("ls -S \"$HOME\"/Desktop/*.epub 2>/dev/null | head -1")
    local path = p:read("*l")
    p:close()
    return path
end

return {
    ["lê entrada armazenada (mimetype)"] = function()
        local a = assert(zip.open(FIXTURE))
        T.eq(a:read("mimetype"), "application/epub+zip")
        a:close()
    end,
    ["lê entrada comprimida igual ao arquivo-fonte"] = function()
        local a = assert(zip.open(FIXTURE))
        T.eq(a:read("OEBPS/cap1.xhtml"), readFile("tests/fixtures/epub3-src/OEBPS/cap1.xhtml"))
        T.eq(a:read("OEBPS/texto/cap 2.xhtml"), readFile("tests/fixtures/epub3-src/OEBPS/texto/cap 2.xhtml"))
        a:close()
    end,
    ["lista, has e busca sem diferenciar caixa"] = function()
        local a = assert(zip.open(FIXTURE))
        T.ok(a:has("META-INF/container.xml"))
        T.ok(not a:has("nada.xhtml"))
        local names = {}
        for _, n in ipairs(a:list()) do names[n] = true end
        T.ok(names["OEBPS/content.opf"])
        T.ok(a:read("oebps/CAP1.XHTML") ~= nil)
        local missing, err = a:read("nada.xhtml")
        T.eq(missing, nil)
        T.ok(type(err) == "string")
        a:close()
    end,
    ["arquivo inexistente ou que não é zip"] = function()
        T.eq(zip.open("tests/fixtures/nao-existe.epub"), nil)
        local a, err = zip.open("tests/run.lua")
        T.eq(a, nil)
        T.ok(type(err) == "string")
    end,
    ["inflate cresce o buffer quando o tamanho informado é pequeno"] = function()
        local a = assert(zip.open(FIXTURE))
        local entry = a.entries["OEBPS/content.opf"]
        local raw = a:rawCompressed(entry)
        T.eq(inflate.raw(raw, 10), readFile("tests/fixtures/epub3-src/OEBPS/content.opf"))
        T.eq(inflate.raw("lixo que não é deflate", 100), nil)
        a:close()
    end,
    ["livro gigante: lê só o container sem carregar o arquivo"] = function()
        local path = biggestDesktopEpub()
        if not path then return end
        collectgarbage("collect")
        local before = collectgarbage("count")
        local a = assert(zip.open(path))
        local container = assert(a:read("META-INF/container.xml"))
        T.ok(container:find("rootfile", 1, true) ~= nil)
        a:close()
        local grew = (collectgarbage("count") - before) / 1024
        T.ok(grew < 20, ("memória cresceu %.1f MB"):format(grew))
    end,
    ["readHead: começo de entrada guardada e comprimida, e entrada inexistente"] = function()
        local a = assert(zip.open("tests/fixtures/mini.epub"))
        T.eq(a:readHead("mimetype", 5), "appli")                  -- método 0
        local full = assert(a:read("OEBPS/content.opf"))           -- método 8
        T.eq(a:readHead("OEBPS/content.opf", 40), full:sub(1, 40))
        T.eq(a:readHead("OEBPS/content.opf", 10 ^ 7), full)
        T.eq(a:readHead("nao/existe", 10), nil)
        a:close()
    end,
    ["inflate.rawPrefix: corta a saída e aceita entrada truncada"] = function()
        local a = assert(zip.open("tests/fixtures/mini.epub"))
        local raw = a:rawCompressed(a.entries["OEBPS/content.opf"])
        local full = inflate.raw(raw, 10)
        T.eq(inflate.rawPrefix(raw, 30), full:sub(1, 30))
        local part = inflate.rawPrefix(raw:sub(1, math.floor(#raw / 2)), 10 ^ 6)
        T.ok(part and #part > 0 and full:sub(1, #part) == part, "prefixo da entrada truncada")
        a:close()
    end,
}
