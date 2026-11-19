-- gamelist.xml do EmulationStation: os livros ganham nome, descrição, autor e capa; o resto fica como estava.
local gamelist = require("gamelist")
local fsutil = require("fsutil")
local store = require("store")

local function tempDir()
    local p = os.tmpname()
    os.remove(p)
    assert(fsutil.mkdirp(p))
    return p
end

local EXISTING = [[<?xml version="1.0"?>
<gameList>
	<game>
		<path>./a.epub</path>
		<name>a</name>
		<favorite>true</favorite>
		<playcount>3</playcount>
		<lastplayed>20261118T210000</lastplayed>
	</game>
	<game>
		<path>./outro.zip</path>
		<name>Outro jogo</name>
		<rating>0.8</rating>
	</game>
</gameList>
]]

local function entryA()
    return { path = "./a.epub", name = "Livro A", desc = "Ana · 45% lido", developer = "Ana", image = "/d/capas/k.png" }
end

local function block(xml, path)
    for g in xml:gmatch("<game>.-</game>") do
        if g:find("<path>" .. path .. "</path>", 1, true) then return g end
    end
end

return {
    ["gamelist: sem arquivo, lista nova com o livro"] = function()
        local xml = gamelist.merge(nil, { entryA() })
        T.ok(xml:find("^<%?xml"), xml); T.ok(xml:find("<gameList>", 1, true))
        local g = block(xml, "./a.epub")
        T.ok(g, xml)
        T.ok(g:find("<name>Livro A</name>", 1, true)); T.ok(g:find("<image>/d/capas/k.png</image>", 1, true))
        T.ok(g:find("<developer>Ana</developer>", 1, true))
    end,
    ["gamelist: livro existente mantém favorito, contagem e última vez e ganha descrição e capa"] = function()
        local g = block(gamelist.merge(EXISTING, { entryA() }), "./a.epub")
        for _, keep in ipairs({ "<favorite>true</favorite>", "<playcount>3</playcount>", "<lastplayed>20261118T210000</lastplayed>" }) do
            T.ok(g:find(keep, 1, true), keep)
        end
        T.ok(g:find("<name>Livro A</name>", 1, true)); T.ok(not g:find("<name>a</name>", 1, true))
        T.ok(g:find("<desc>Ana · 45% lido</desc>", 1, true)); T.ok(g:find("<image>/d/capas/k.png</image>", 1, true))
    end,
    ["gamelist: jogo que não é livro fica intacto"] = function()
        local before = block(EXISTING, "./outro.zip")
        T.eq(block(gamelist.merge(EXISTING, { entryA() }), "./outro.zip"), before)
    end,
    ["gamelist: caracteres especiais escapados"] = function()
        local e = entryA()
        e.name, e.desc = 'Tom & "Jerry" <1>', "a&b"
        local xml = gamelist.merge(nil, { e })
        T.ok(xml:find("<name>Tom &amp; &quot;Jerry&quot; &lt;1&gt;</name>", 1, true), xml)
        T.ok(xml:find("<desc>a&amp;b</desc>", 1, true))
    end,
    ["gamelist: mesclar duas vezes dá o mesmo texto"] = function()
        local once = gamelist.merge(EXISTING, { entryA(), { path = "./b.txt", name = "B", desc = "novo" } })
        T.eq(gamelist.merge(once, { entryA(), { path = "./b.txt", name = "B", desc = "novo" } }), once)
    end,
    ["gamelist: entrada sem capa não apaga a imagem que já estava"] = function()
        local xml = gamelist.merge(EXISTING, { entryA() })
        local e = entryA()
        e.image = nil
        T.ok(block(gamelist.merge(xml, { e }), "./a.epub"):find("<image>/d/capas/k.png</image>", 1, true))
    end,
    ["gamelist: entrada de livro descreve progresso, autor e tempo"] = function()
        local e = gamelist.entry({ rel = "x/a.epub", title = "A", author = "Ana", progress = 0.45, remainingMs = 190 * 60000 },
            "/d/capas/k.png")
        T.eq(e.path, "./x/a.epub"); T.eq(e.name, "A"); T.eq(e.developer, "Ana"); T.eq(e.image, "/d/capas/k.png")
        T.eq(e.desc, "Ana · 45% lido · faltam 3h10")
        T.eq(gamelist.entry({ rel = "b.txt", title = "B", author = "" }).desc, "novo")
        T.eq(gamelist.entry({ rel = "c.txt", title = "C", author = "", finished = true, progress = 1 }).desc, "lido")
    end,
    ["gamelist: cópia de segurança só na primeira escrita"] = function()
        local dir = tempDir()
        T.ok(gamelist.write(dir, { entryA() }))
        T.ok(not fsutil.exists(dir .. "/gamelist.xml.antes-leitor-rsvp")) -- não havia arquivo antes
        local dir2 = tempDir()
        assert(fsutil.writeAtomic(dir2 .. "/gamelist.xml", EXISTING))
        T.ok(gamelist.write(dir2, { entryA() }))
        T.eq(fsutil.readAll(dir2 .. "/gamelist.xml.antes-leitor-rsvp"), EXISTING)
        local e = entryA()
        e.desc = "outra"
        T.ok(gamelist.write(dir2, { e }))
        T.eq(fsutil.readAll(dir2 .. "/gamelist.xml.antes-leitor-rsvp"), EXISTING)
        T.ok(fsutil.readAll(dir2 .. "/gamelist.xml"):find("<desc>outra</desc>", 1, true))
    end,
    ["gamelist: arquivo estragado não é sobrescrito"] = function()
        T.eq(gamelist.merge("<gameList><game><path>./a.epub</path>", { entryA() }), nil)
        local dir = tempDir()
        assert(fsutil.writeAtomic(dir .. "/gamelist.xml", "lixo"))
        T.ok(not gamelist.write(dir, { entryA() }))
        T.eq(fsutil.readAll(dir .. "/gamelist.xml"), "lixo")
    end,
    ["gamelist: sync escreve um jogo por livro da pasta, com capa quando existe"] = function()
        local books, data = tempDir(), tempDir()
        assert(fsutil.writeAtomic(books .. "/um.txt", "Uma frase."))
        assert(fsutil.writeAtomic(books .. "/dois.txt", "Outra frase."))
        local st = store.new(data)
        local key = st:key("um.txt", fsutil.size(books .. "/um.txt"))
        assert(fsutil.mkdirp(data .. "/capas"))
        assert(fsutil.writeAtomic(data .. "/capas/" .. key .. ".png", "png"))
        T.ok(gamelist.sync(books, st))
        local xml = fsutil.readAll(books .. "/gamelist.xml")
        T.ok(block(xml, "./um.txt"):find("<image>" .. data .. "/capas/" .. key .. ".png</image>", 1, true), xml)
        T.ok(not block(xml, "./dois.txt"):find("<image>", 1, true))
        T.ok(block(xml, "./dois.txt"):find("<desc>novo</desc>", 1, true))
    end,
}
