-- Arquivos e pastas sem dependências externas (LuaJIT puro + shell do ArkOS).
local M = {}

local okFfi, ffi = pcall(require, "ffi")
local C
if okFfi then
    pcall(ffi.cdef, [[
        typedef struct lrsvp_FILE lrsvp_FILE;
        lrsvp_FILE *fopen(const char *path, const char *mode);
        size_t fwrite(const void *ptr, size_t size, size_t n, lrsvp_FILE *f);
        int fflush(lrsvp_FILE *f);
        int fclose(lrsvp_FILE *f);
        int fileno(lrsvp_FILE *f);
        int fsync(int fd);
    ]])
    C = ffi.C
end

function M.shellQuote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

function M.exists(path)
    local f = io.open(path, "rb")
    if f then f:close() return true end
    return os.rename(path, path) and true or false
end

function M.size(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local size = f:seek("end")
    f:close()
    return size
end

function M.readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
end

function M.mkdirp(dir)
    if M.exists(dir) then return true end
    local ok = os.execute("mkdir -p " .. M.shellQuote(dir) .. " 2>/dev/null")
    return (ok == true or ok == 0) and M.exists(dir)
end

-- Nomes (sem caminho) de um diretório, incluindo ocultos, sem "." e "..".
function M.list(dir)
    local names = {}
    local p = io.popen("ls -1A " .. M.shellQuote(dir) .. " 2>/dev/null")
    if not p then return names end
    for line in p:lines() do names[#names + 1] = line end
    p:close()
    return names
end

-- Caminhos relativos de arquivos sob `dir`, até `maxDepth` níveis (separados por \0, seguros para qualquer nome).
function M.walk(dir, maxDepth)
    local files = {}
    local cmd = ("cd %s 2>/dev/null && find -L . -maxdepth %d -type f -print0 2>/dev/null")
        :format(M.shellQuote(dir), maxDepth or 4)
    local p = io.popen(cmd)
    if not p then return files end
    local data = p:read("*a") or ""
    p:close()
    for rel in data:gmatch("([^%z]+)") do files[#files + 1] = rel:gsub("^%./", "") end
    return files
end

local function writeAndSync(path, content)
    if C then
        local f = C.fopen(path, "wb")
        if f == nil then return false end
        local n = C.fwrite(content, 1, #content, f)
        local ok = tonumber(n) == #content and C.fflush(f) == 0
        if ok then C.fsync(C.fileno(f)) end
        C.fclose(f)
        return ok
    end
    local f = io.open(path, "wb")
    if not f then return false end
    local ok = f:write(content) and f:flush()
    f:close()
    return ok and true or false
end

-- Acrescenta `content` ao fim de `path` e força para o disco: a linha sobrevive a um corte de energia logo depois.
function M.appendSync(path, content)
    if C then
        local f = C.fopen(path, "ab")
        if f == nil then return false end
        local n = C.fwrite(content, 1, #content, f)
        local ok = tonumber(n) == #content and C.fflush(f) == 0
        if ok then C.fsync(C.fileno(f)) end
        C.fclose(f)
        return ok
    end
    local f = io.open(path, "ab")
    if not f then return false end
    local ok = f:write(content) and f:flush()
    f:close()
    return ok and true or false
end

-- Grava em <path>.tmp, força para o disco e renomeia por cima: um desligamento no meio
-- deixa o arquivo antigo intacto (o .tmp órfão é ignorado na leitura).
function M.writeAtomic(path, content)
    local tmp = path .. ".tmp"
    if not writeAndSync(tmp, content) then
        os.remove(tmp)
        return false
    end
    local ok = os.rename(tmp, path)
    if not ok then
        os.remove(path)
        ok = os.rename(tmp, path)
    end
    if not ok then os.remove(tmp) end
    return ok and true or false
end

return M
