-- Ligar o console direto no leitor: um gancho no script que o serviço do EmulationStation roda no boot, no ramo
-- normal (depois do teste do botão A do menu de recuperação, antes do laço do ES). O gancho abre o leitor uma vez
-- por boot, só se a configuração e o abrir.sh existirem; quando o leitor fecha, o script segue para o ES.
local fsutil = require("fsutil")

local M = {}
M.SCRIPT = "/usr/bin/emulationstation/emulationstation.sh"
M.CONF = "/home/ark/.config/leitor-rsvp-boot"
M.BEGIN = "# leitor-rsvp: início"
M.END = "# leitor-rsvp: fim"
M.ANCHOR = '^%s*esdir="%$%(dirname %$0%)"'
M.BACKUP = ".antes-leitor-rsvp"
M.MESSAGES = {
    es = "Ao ligar, abre o EmulationStation",
    livro = "Ao ligar, o leitor abre no último livro",
    biblioteca = "Ao ligar, o leitor abre na biblioteca",
}

local BLOCK = {
    M.BEGIN,
    "if [ -f /home/ark/.config/leitor-rsvp-boot ] && [ ! -e /dev/shm/leitor-rsvp-boot ]; then",
    "  touch /dev/shm/leitor-rsvp-boot",
    "  leitor_abrir=\"$(sed -n 's/^abrir=//p' /home/ark/.config/leitor-rsvp-boot)\"",
    "  [ -f \"$leitor_abrir\" ] && bash \"$leitor_abrir\" --boot",
    "fi",
    M.END,
}

local function escape(s) return (s:gsub("%p", "%%%0")) end
local BEGIN_LINE = "^%s*" .. escape(M.BEGIN) .. "%s*$"
local END_LINE = "^%s*" .. escape(M.END) .. "%s*$"

-- O bloco, com `indent` no começo de cada linha.
function M.block(indent)
    local out = {}
    for k, line in ipairs(BLOCK) do out[k] = indent .. line .. "\n" end
    return table.concat(out)
end

local function lines(text)
    local list = {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do list[#list + 1] = line end
    list[#list] = nil -- o que sobra depois do último \n (vazio se o texto termina em \n)
    if text:sub(-1) ~= "\n" then list[#list + 1] = text:match("([^\n]*)$") end
    return list, text:sub(-1) == "\n"
end

local function join(list, finalNewline)
    local s = table.concat(list, "\n")
    if finalNewline and #list > 0 then s = s .. "\n" end
    return s
end

-- O texto sem o gancho (igual ao original). Sem o par de marcas completo, devolve o texto como está.
function M.strip(text)
    local list, nl = lines(text)
    local from, to
    for k, line in ipairs(list) do
        if not from and line:match(BEGIN_LINE) then from = k
        elseif from and line:match(END_LINE) then to = k break end
    end
    if not (from and to) then return text end
    for _ = from, to do table.remove(list, from) end
    return join(list, nl)
end

-- O texto com o gancho antes do `esdir=` do ramo `else`, ou nil e o motivo se não houver esse ponto.
function M.render(text)
    local list, nl = lines(M.strip(text))
    for k, line in ipairs(list) do
        if line:match(M.ANCHOR) then
            local prev = k - 1
            while prev >= 1 and list[prev]:match("^%s*$") do prev = prev - 1 end
            if prev < 1 or not list[prev]:match("^%s*else%s*$") then return nil, "fora do else" end
            local indent = line:match("^(%s*)")
            for j = #BLOCK, 1, -1 do table.insert(list, k, indent .. BLOCK[j]) end
            return join(list, nl)
        end
    end
    return nil, "sem âncora"
end

-- "ligado" (gancho e configuração), "desligado" (dá para ligar) ou "sem-ponto" (script ausente ou diferente).
function M.status(opts)
    opts = opts or {}
    local text = fsutil.readAll(opts.script or M.SCRIPT)
    if not text then return "sem-ponto" end
    if M.strip(text) ~= text and fsutil.exists(opts.conf or M.CONF) then return "ligado" end
    return M.render(text) and "desligado" or "sem-ponto"
end

local function writable(dir)
    local p = dir .. "/.leitor-rsvp-teste"
    local f = io.open(p, "w")
    if not f then return false end
    f:close()
    os.remove(p)
    return true
end

-- Grava `content` em `target` de uma vez (temporário ao lado e mv), com o modo de `ref`; com sudo -n se a pasta não
-- for gravável.
local function install(opts, target, content, ref)
    local dir = target:match("^(.*)/[^/]*$") or "."
    local tmp = (opts.tmp or "/tmp") .. "/leitor-rsvp-gancho.tmp"
    if not fsutil.writeAtomic(tmp, content) then return false end
    local sudo = (opts.writable or writable)(dir) and "" or "sudo -n "
    local q = fsutil.shellQuote
    local new = target .. ".leitor-rsvp-novo"
    local cmd = sudo .. "cp " .. q(tmp) .. " " .. q(new)
    if ref and fsutil.exists(ref) then cmd = cmd .. " && " .. sudo .. "chmod --reference=" .. q(ref) .. " " .. q(new) end
    cmd = cmd .. " && " .. sudo .. "mv -f " .. q(new) .. " " .. q(target)
    local ok = opts.run(cmd)
    os.remove(tmp)
    if not ok then opts.run(sudo .. "rm -f " .. q(new)) end
    return ok and true or false
end

-- Liga ("livro", "biblioteca") ou desliga ("es"). opts = { script, conf, abrir, run, tmp }. Devolve ok e a mensagem.
function M.apply(mode, opts)
    local script, conf = opts.script or M.SCRIPT, opts.conf or M.CONF
    local text = fsutil.readAll(script)
    if not text then return false, "Não achei o script do EmulationStation. Nada foi alterado." end
    if mode == "es" then
        local plain = M.strip(text)
        if plain ~= text and not install(opts, script, plain, script) then
            return false, "Não consegui alterar o script do EmulationStation."
        end
        os.remove(conf)
        return true, M.MESSAGES.es
    end
    if not M.MESSAGES[mode] then return false, "Opção desconhecida: " .. tostring(mode) end
    local hooked = M.render(text)
    if not hooked then
        return false, "O script do EmulationStation mudou (atualização do ArkOS?) e não achei onde pôr o gancho. "
            .. "Nada foi alterado."
    end
    if hooked ~= text then
        local backup = script .. M.BACKUP
        if not fsutil.exists(backup) and not install(opts, backup, M.strip(text), script) then
            return false, "Não consegui guardar a cópia do script do EmulationStation. Nada foi alterado."
        end
        if not install(opts, script, hooked, script) then
            return false, "Não consegui alterar o script do EmulationStation."
        end
    end
    if not fsutil.writeAtomic(conf, "mode=" .. mode .. "\nabrir=" .. opts.abrir .. "\n") then
        return false, "Não consegui gravar " .. conf .. "."
    end
    return true, M.MESSAGES[mode]
end

M.GONE = "O ArkOS mudou o script do EmulationStation e o leitor não consegue mais abrir ao ligar. "
    .. "\"Ao ligar o console\" voltou para EmulationStation."

-- Ao abrir o leitor: o gancho escolhido ainda está lá? Uma atualização do ArkOS pode ter trocado o script. Devolve o
-- modo que vale agora e a mensagem para a pessoa (nil se não há o que dizer).
function M.recheck(mode, opts)
    if mode == "es" then return mode, nil end
    local status = M.status(opts)
    if status == "desligado" then
        if M.apply(mode, opts) then return mode, "O leitor voltou a abrir ao ligar." end
        return mode, nil
    elseif status == "sem-ponto" then
        os.remove(opts.conf or M.CONF)
        return "es", M.GONE
    end
    return mode, nil
end

return M
