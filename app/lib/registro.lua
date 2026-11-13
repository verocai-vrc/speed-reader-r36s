-- Registra o sistema "Livros" no EmulationStation (es_systems.cfg), instala o tema e a pasta de livros.
-- Idempotente: só altera o que falta. O arquivo original fica salvo como .antes-leitor-rsvp.
local fsutil = require("fsutil")

local M = {}
local q = fsutil.shellQuote

M.RESTART_MESSAGE = "Livros instalado. Reinicie o EmulationStation: Start › Quit › Restart EmulationStation."
M.SAMPLE_BOOK = "Bem-vindo ao Leitor RSVP.txt"

local function xmlEscape(s)
    return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

function M.has(xml)
    return xml:find("<name>%s*books%s*</name>") ~= nil
end

function M.entry(paths)
    return table.concat({
        "\t<system>",
        "\t\t<name>books</name>",
        "\t\t<fullname>Livros</fullname>",
        "\t\t<path>" .. xmlEscape(paths.books) .. "/</path>",
        "\t\t<extension>.epub .EPUB .txt .TXT .rsvp .RSVP</extension>",
        "\t\t<command>bash " .. xmlEscape(paths.app) .. "/abrir.sh %ROM%</command>",
        "\t\t<platform>books</platform>",
        "\t\t<theme>books</theme>",
        "\t</system>",
        "",
    }, "\n")
end

local function countPlain(s, needle)
    local n, pos = 0, 1
    while true do
        local a, b = s:find(needle, pos, true)
        if not a then return n end
        n, pos = n + 1, b + 1
    end
end

-- Insere `entry` no início da linha do único </systemList>.
function M.insert(xml, entry)
    if countPlain(xml, "</systemList>") ~= 1 then return nil, "es_systems.cfg sem um único </systemList>" end
    local close = xml:find("</systemList>", 1, true)
    local lineStart = close
    while lineStart > 1 and xml:sub(lineStart - 1, lineStart - 1):match("[ \t]") do lineStart = lineStart - 1 end
    if lineStart > 1 and xml:sub(lineStart - 1, lineStart - 1) ~= "\n" then
        return nil, "es_systems.cfg com </systemList> fora do início da linha"
    end
    local result = xml:sub(1, lineStart - 1) .. entry .. xml:sub(lineStart)
    if not M.has(result) or not result:find(entry, 1, true) or countPlain(result, "</systemList>") ~= 1 then
        return nil, "resultado inválido"
    end
    return result
end

-- Remove o bloco <system> do books (linha inteira, com recuo e quebra de linha).
function M.remove(xml)
    local pos = 1
    while true do
        local s, e = xml:find("<system>.-</system>", pos)
        if not s then return xml, false end
        if xml:sub(s, e):find("<name>%s*books%s*</name>") then
            local a = s
            while a > 1 and xml:sub(a - 1, a - 1):match("[ \t]") do a = a - 1 end
            local z = e
            if xml:sub(z + 1, z + 1) == "\n" then z = z + 1 end
            return xml:sub(1, a - 1) .. xml:sub(z + 1), true
        end
        pos = e + 1
    end
end

function M.activeTheme(settingsXml)
    return settingsXml and settingsXml:match('<string%s+name="ThemeSet"%s+value="([^"]*)"') or nil
end

local function writeSystems(paths, run, xml)
    local tmp = paths.tmp .. "/leitor-rsvp-es_systems.cfg"
    if not fsutil.writeAtomic(tmp, xml) then return false end
    local ok = run("sudo cp " .. q(tmp) .. " " .. q(paths.esSystems))
    os.remove(tmp)
    return ok
end

local function validSystems(xml)
    return xml ~= nil and countPlain(xml, "</systemList>") == 1 and M.has(xml)
end

local function ensureSystem(paths, run, result)
    local xml = fsutil.readAll(paths.esSystems)
    if not xml then
        result.msgs[#result.msgs + 1] = "Não consegui ler " .. paths.esSystems .. "."
        return
    end
    if M.has(xml) then return end
    local backup = paths.esSystems .. ".antes-leitor-rsvp"
    run("sudo cp -n " .. q(paths.esSystems) .. " " .. q(backup))
    local newXml, err = M.insert(xml, M.entry(paths))
    if not newXml then
        result.msgs[#result.msgs + 1] = "Não consegui registrar Livros: " .. err .. "."
        return
    end
    writeSystems(paths, run, newXml)
    if not validSystems(fsutil.readAll(paths.esSystems)) then
        writeSystems(paths, run, xml)
        if fsutil.readAll(paths.esSystems) ~= xml then run("sudo cp " .. q(backup) .. " " .. q(paths.esSystems)) end
        result.msgs[#result.msgs + 1] = "Não consegui registrar Livros no EmulationStation; o original foi mantido."
        return
    end
    result.changed = true
    result.restart = true
end

local function ensureTheme(paths, run, result)
    local theme = M.activeTheme(fsutil.readAll(paths.esSettings))
    if not theme or theme == "" then return end
    for _, dir in ipairs(paths.themesDirs) do
        local target = dir .. "/" .. theme
        if fsutil.exists(target) then
            if not fsutil.exists(target .. "/books/theme.xml") then
                local sudo = target:find("^/etc/") and "sudo " or ""
                if run(sudo .. "cp -rn " .. q(paths.app .. "/tema-es") .. "/. " .. q(target) .. "/") then
                    result.changed = true
                    -- só pede reinício se o sistema Livros estiver de fato registrado
                    if M.has(fsutil.readAll(paths.esSystems) or "") then result.restart = true end
                end
            end
            return
        end
    end
end

local function ensureBooks(paths, result)
    local sample = paths.books .. "/" .. M.SAMPLE_BOOK
    if fsutil.exists(paths.books) then return end
    fsutil.mkdirp(paths.books)
    local data = fsutil.readAll(paths.app .. "/exemplo/" .. M.SAMPLE_BOOK)
    if data then fsutil.writeAtomic(sample, data) end
    result.changed = true
end

function M.ensure(paths, run)
    local result = { changed = false, msgs = {} }
    ensureSystem(paths, run, result)
    ensureTheme(paths, run, result)
    ensureBooks(paths, result)
    if result.restart then table.insert(result.msgs, 1, M.RESTART_MESSAGE) end
    return result
end

function M.uninstall(paths, run)
    local xml = fsutil.readAll(paths.esSystems)
    if not xml then return false end
    local newXml, removed = M.remove(xml)
    if not removed then return false end
    return writeSystems(paths, run, newXml) and not M.has(fsutil.readAll(paths.esSystems) or "")
end

return M
