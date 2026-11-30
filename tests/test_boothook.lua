-- Gancho no script do EmulationStation para ligar o console direto no leitor.
local boothook = require("boothook")
local fsutil = require("fsutil")

local ORIGINAL = assert(fsutil.readAll("tests/fixtures/arkos/emulationstation.sh"))
local ABRIR = "/roms/ports/leitor-rsvp/abrir.sh"

local function realRun(cmd)
    local r = os.execute(cmd .. " >/dev/null 2>&1")
    return r == 0 or r == true
end

local function tmpDir()
    local p = os.tmpname()
    os.remove(p)
    assert(fsutil.mkdirp(p))
    return p
end

-- Pasta com o script original (modo 755) e os caminhos para apply/status.
local function setup(text)
    local dir = tmpDir()
    local script = dir .. "/emulationstation.sh"
    assert(fsutil.writeAtomic(script, text or ORIGINAL))
    assert(realRun("chmod 755 '" .. script .. "'"))
    return { script = script, conf = dir .. "/leitor-rsvp-boot", abrir = ABRIR, run = realRun, tmp = dir }
end

local function mode(path)
    local p = io.popen("stat -c %a '" .. path .. "'")
    local m = p:read("*l")
    p:close()
    return m
end

local function count(text, part)
    local n, from = 0, 1
    while true do
        local a, b = text:find(part, from, true)
        if not a then return n end
        n, from = n + 1, b + 1
    end
end

return {
    ["gancho: insere antes do laço do ES e tira igual ao original"] = function()
        local out = assert(boothook.render(ORIGINAL))
        local block = boothook.block("  ")
        T.ok(out:find('\nelse\n' .. block .. '  esdir="$(dirname $0)"\n', 1, true), out)
        T.eq(count(out, boothook.BEGIN), 1)
        T.eq(boothook.strip(out), ORIGINAL)
        T.eq(boothook.strip(ORIGINAL), ORIGINAL)
        -- o bloco é o do plano, linha por linha
        T.ok(block:find("  if [ -f /home/ark/.config/leitor-rsvp-boot ] && [ ! -e /dev/shm/leitor-rsvp-boot ]; then\n", 1,
            true))
        T.ok(block:find('    [ -f "$leitor_abrir" ] && bash "$leitor_abrir" --boot\n', 1, true))
    end,
    ["gancho: aplicar duas vezes não duplica"] = function()
        local o = setup()
        T.eq(boothook.status(o), "desligado")
        local ok, msg = boothook.apply("livro", o)
        T.ok(ok, msg); T.eq(msg, "Ao ligar, o leitor abre no último livro")
        T.eq(boothook.status(o), "ligado")
        T.ok(boothook.apply("livro", o))
        T.ok(boothook.apply("biblioteca", o))
        local text = fsutil.readAll(o.script)
        T.eq(count(text, boothook.BEGIN), 1); T.eq(count(text, boothook.END), 1)
        T.eq(fsutil.readAll(o.conf), "mode=biblioteca\nabrir=" .. ABRIR .. "\n")
        T.eq(mode(o.script), "755")
        T.ok(boothook.render(text) == text)
    end,
    ["gancho: sem a âncora não mexe"] = function()
        local changed = ORIGINAL:gsub('  esdir="%$%(dirname %$0%)"\n', '  esdir=/usr/bin/emulationstation\n')
        local o = setup(changed)
        T.eq(boothook.status(o), "sem-ponto")
        local ok, msg = boothook.apply("livro", o)
        T.eq(ok, false); T.ok(msg:find("Nada foi alterado", 1, true), msg)
        T.eq(fsutil.readAll(o.script), changed)
        T.eq(fsutil.exists(o.conf), false); T.eq(fsutil.exists(o.script .. ".antes-leitor-rsvp"), false)
        -- a âncora fora do "else" (o ramo do ES virou outra coisa): também não
        local moved = ORIGINAL:gsub('else\n  esdir', 'fi\nif true; then\n  esdir')
        T.eq(boothook.render(moved), nil)
        -- script que não existe
        local missing = setup(); missing.script = missing.script .. ".nao"
        T.eq(boothook.status(missing), "sem-ponto"); T.eq((boothook.apply("livro", missing)), false)
    end,
    ["gancho: bloco não roda se o abrir.sh sumiu"] = function()
        local dir = tmpDir()
        local conf, mark, log = dir .. "/boot", dir .. "/marca", dir .. "/rodou"
        -- o bloco real, com os caminhos fixos trocados pelos da pasta temporária, seguido do resto do script
        local block = boothook.block(""):gsub("/home/ark/%.config/leitor%-rsvp%-boot", conf)
            :gsub("/dev/shm/leitor%-rsvp%-boot", mark)
        local sh = dir .. "/es.sh"
        assert(fsutil.writeAtomic(sh, block .. "echo seguiu >> '" .. log .. "'\n"))
        local fake = dir .. "/abrir.sh"
        assert(fsutil.writeAtomic(fake, "echo \"leitor $*\" >> '" .. log .. "'\n"))
        local function boot() assert(realRun("bash -n '" .. sh .. "'")); realRun("bash '" .. sh .. "'") end
        -- sem configuração: só o ES
        boot(); T.eq(fsutil.readAll(log), "seguiu\n")
        -- com configuração: o leitor uma vez por boot, depois o ES
        assert(fsutil.writeAtomic(conf, "mode=livro\nabrir=" .. fake .. "\n"))
        boot(); T.eq(fsutil.readAll(log), "seguiu\nleitor --boot\nseguiu\n")
        boot(); T.eq(fsutil.readAll(log), "seguiu\nleitor --boot\nseguiu\nseguiu\n")
        -- novo boot, mas o leitor foi apagado do cartão: segue para o ES
        os.remove(mark); os.remove(fake); os.remove(log)
        boot(); T.eq(fsutil.readAll(log), "seguiu\n")
    end,
    ["gancho: desligar apaga a configuração e o bloco"] = function()
        local o = setup()
        T.ok(boothook.apply("livro", o))
        local ok, msg = boothook.apply("es", o)
        T.ok(ok, msg); T.eq(msg, "Ao ligar, abre o EmulationStation")
        T.eq(fsutil.readAll(o.script), ORIGINAL)
        T.eq(fsutil.exists(o.conf), false)
        T.eq(boothook.status(o), "desligado"); T.eq(mode(o.script), "755")
        -- configuração apagada por fora, bloco ainda lá: desligado (o app reaplica)
        T.ok(boothook.apply("biblioteca", o)); os.remove(o.conf)
        T.eq(boothook.status(o), "desligado")
    end,
    ["gancho: guarda o original uma vez"] = function()
        local o = setup()
        T.ok(boothook.apply("livro", o))
        local backup = o.script .. ".antes-leitor-rsvp"
        T.eq(fsutil.readAll(backup), ORIGINAL); T.eq(mode(backup), "755")
        -- uma atualização mudou o script; desligar e ligar de novo não troca a cópia
        T.ok(boothook.apply("es", o))
        assert(fsutil.writeAtomic(o.script, "# atualizado\n" .. ORIGINAL))
        T.ok(boothook.apply("livro", o))
        T.eq(fsutil.readAll(backup), ORIGINAL)
    end,
    ["gancho: sem permissão na pasta, usa sudo -n"] = function()
        local o = setup()
        local cmds = {}
        o.run = function(cmd) cmds[#cmds + 1] = cmd; return true end
        o.writable = function() return false end
        T.ok(boothook.apply("livro", o))
        local all = table.concat(cmds, "\n")
        T.ok(all:find("sudo -n cp ", 1, true), all)
        T.ok(all:find("sudo -n chmod --reference=", 1, true), all)
        T.ok(all:find("sudo -n mv -f ", 1, true), all)
        -- falhou: nada de configuração
        local o2 = setup()
        o2.run = function() return false end
        o2.writable = function() return false end
        T.eq((boothook.apply("livro", o2)), false); T.eq(fsutil.exists(o2.conf), false)
    end,
    ["gancho: ao abrir o leitor, confere e avisa"] = function()
        -- EmulationStation escolhido: nada a conferir
        local o = setup()
        T.eq(boothook.recheck("es", o), "es"); T.eq(fsutil.readAll(o.script), ORIGINAL)
        -- ligado e em ordem: nada a dizer
        T.eq((boothook.apply("livro", o)), true)
        local m, msg = boothook.recheck("livro", o)
        T.eq(m, "livro"); T.eq(msg, nil)
        -- uma atualização do ArkOS trocou o script, ainda com o ponto: reinstala e avisa
        assert(fsutil.writeAtomic(o.script, ORIGINAL))
        m, msg = boothook.recheck("livro", o)
        T.eq(m, "livro"); T.eq(msg, "O leitor voltou a abrir ao ligar."); T.eq(boothook.status(o), "ligado")
        -- trocou por um sem o ponto: não mexe no script, volta para o EmulationStation e diz por quê
        local changed = ORIGINAL:gsub('  esdir="%$%(dirname %$0%)"\n', '  esdir=/usr/bin/emulationstation\n')
        assert(fsutil.writeAtomic(o.script, changed))
        m, msg = boothook.recheck("biblioteca", o)
        T.eq(m, "es"); T.ok(msg and msg:find("voltou para EmulationStation", 1, true), msg)
        T.eq(fsutil.readAll(o.script), changed); T.eq(fsutil.exists(o.conf), false)
        -- sem permissão para reinstalar: fica como está, sem aviso (tenta de novo na próxima vez)
        local o2 = setup()
        o2.run = function() return false end
        o2.writable = function() return false end
        m, msg = boothook.recheck("livro", o2)
        T.eq(m, "livro"); T.eq(msg, nil)
    end,
}
