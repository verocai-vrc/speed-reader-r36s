local registro = require("registro")
local paths = require("paths")
local fsutil = require("fsutil")

local function fixture() return fsutil.readAll("tests/fixtures/es_systems.cfg") end
local function count(s, pat)
    local n = 0
    for _ in s:gmatch(pat) do n = n + 1 end
    return n
end

local function tempDir()
    local p = os.tmpname()
    os.remove(p)
    fsutil.mkdirp(p)
    return p
end

local function fakeEnv()
    local root = tempDir()
    local p = paths.detect(root .. "/roms/ports/leitor-rsvp", {
        HOME = root .. "/home/ark", ES_SYSTEMS = root .. "/etc/emulationstation/es_systems.cfg",
        ETC_THEMES = root .. "/etc/emulationstation/themes", TMP = root .. "/tmp" })
    fsutil.mkdirp(root .. "/etc/emulationstation")
    fsutil.mkdirp(root .. "/home/ark/.emulationstation")
    fsutil.mkdirp(root .. "/roms/themes/R36S-theme-epicnoir/videos")
    fsutil.mkdirp(root .. "/tmp")
    fsutil.writeAtomic(p.esSystems, fixture())
    fsutil.writeAtomic(p.esSettings, '<?xml version="1.0"?>\n<string name="ThemeSet" value="R36S-theme-epicnoir" />\n')
    -- app mínimo: tema e livro de exemplo
    fsutil.mkdirp(p.app .. "/tema-es/books")
    fsutil.writeAtomic(p.app .. "/tema-es/books/theme.xml", "<theme/>")
    fsutil.mkdirp(p.app .. "/exemplo")
    fsutil.writeAtomic(p.app .. "/exemplo/Bem-vindo ao Leitor RSVP.txt", "Olá.")
    local log = {}
    local function run(cmd)
        log[#log + 1] = cmd
        local plain = cmd:gsub("^sudo ", "")
        local ok = os.execute(plain)
        return ok == true or ok == 0
    end
    return p, run, log, root
end

return {
    ["paths.detect deriva a raiz do app"] = function()
        local p = paths.detect("/roms/ports/leitor-rsvp", { HOME = "/home/ark" })
        T.eq(p.root, "/roms")
        T.eq(p.books, "/roms/books")
        T.eq(p.data, "/roms/ports/leitor-rsvp/dados")
        T.eq(p.esSystems, "/etc/emulationstation/es_systems.cfg")
        T.eq(p.esSettings, "/home/ark/.emulationstation/es_settings.cfg")
        T.eq(p.themesDirs[1], "/roms/themes")
        T.eq(p.themesDirs[2], "/etc/emulationstation/themes")
        T.eq(paths.detect("/roms2/ports/leitor-rsvp", {}).root, "/roms2")
    end,
    ["has, insert e remove fazem ida e volta exata"] = function()
        local xml = fixture()
        T.ok(not registro.has(xml))
        local p = paths.detect("/roms/ports/leitor-rsvp", {})
        local entry = registro.entry(p)
        T.ok(entry:find("<command>bash /roms/ports/leitor-rsvp/abrir.sh %ROM%</command>", 1, true), entry)
        T.ok(entry:find("<path>/roms/books/</path>", 1, true))
        local with = assert(registro.insert(xml, entry))
        T.ok(registro.has(with))
        T.eq(count(with, "<system>"), count(xml, "<system>") + 1)
        T.eq(count(with, "</systemList>"), 1)
        local back, removed = registro.remove(with)
        T.ok(removed)
        T.eq(back, xml)
        local same, removedAgain = registro.remove(xml)
        T.ok(not removedAgain)
        T.eq(same, xml)
    end,
    ["insert recusa XML sem </systemList> único"] = function()
        local bad, err = registro.insert("<systemList><system/>", "x")
        T.eq(bad, nil)
        T.ok(type(err) == "string")
        T.eq((registro.insert("</systemList></systemList>", "x")), nil)
    end,
    ["activeTheme"] = function()
        T.eq(registro.activeTheme('<string name="ThemeSet" value="R36S-theme-epicnoir" />'), "R36S-theme-epicnoir")
        T.eq(registro.activeTheme("<config/>"), nil)
    end,
    ["ensure instala uma vez e é idempotente"] = function()
        local p, run, log = fakeEnv()
        local r = registro.ensure(p, run)
        T.ok(r.changed)
        T.ok(registro.has(fsutil.readAll(p.esSystems)))
        T.ok(fsutil.exists(p.esSystems .. ".antes-leitor-rsvp"))
        T.eq(fsutil.readAll(p.esSystems .. ".antes-leitor-rsvp"), fixture())
        T.ok(fsutil.exists(p.root .. "/themes/R36S-theme-epicnoir/books/theme.xml"))
        T.ok(fsutil.exists(p.books .. "/Bem-vindo ao Leitor RSVP.txt"))
        local usedSudo = false
        for _, c in ipairs(log) do if c:find("^sudo cp ") then usedSudo = true end end
        T.ok(usedSudo, table.concat(log, "\n"))
        T.ok(r.msgs[1]:find("Reinicie", 1, true), r.msgs[1])
        local again = registro.ensure(p, run)
        T.eq(again.changed, false)
        T.eq(count(fsutil.readAll(p.esSystems), "<name>books</name>"), 1)
    end,
    ["ensure restaura o original se a gravação sair errada"] = function()
        local p, run = fakeEnv()
        local function brokenRun(cmd)
            if cmd:find(p.tmp, 1, true) and cmd:find("^sudo cp ") then
                fsutil.writeAtomic(p.esSystems, "<systemList>quebrado")
                return true
            end
            return run(cmd)
        end
        local r = registro.ensure(p, brokenRun)
        T.eq(fsutil.readAll(p.esSystems), fixture())
        T.ok(r.msgs[1]:find("Não consegui", 1, true), r.msgs[1])
    end,
    ["uninstall remove o bloco"] = function()
        local p, run = fakeEnv()
        registro.ensure(p, run)
        T.ok(registro.uninstall(p, run))
        T.eq(fsutil.readAll(p.esSystems), fixture())
        T.eq(registro.uninstall(p, run), false)
    end,
}
