-- Marcas invisíveis no texto dos blocos (caracteres de uso privado): itálico (U+E000 abre, U+E001 fecha) e
-- chamada de nota (U+E002 número U+E003). O bookbuilder as tira antes de dividir em palavras, para a divisão
-- ficar idêntica à do texto sem marcas, e as transforma em dados do livro.
local M = {}

M.EM_OPEN = "\238\128\128"
M.EM_CLOSE = "\238\128\129"
local NOTE_OPEN, NOTE_CLOSE = "\238\128\130", "\238\128\131"

function M.note(k) return NOTE_OPEN .. k .. NOTE_CLOSE end

function M.has(s) return s:find("\238\128[\128-\131]") ~= nil end

function M.strip(s)
    if not M.has(s) then return s end
    return (s:gsub("\238\128\130%d*\238\128\131", ""):gsub("\238\128[\128\129]", ""))
end

-- Tira as marcas de um texto já normalizado (espaço simples, sem espaço nas pontas) sem deixar espaço duplo nem
-- espaço nas pontas. Devolve o texto limpo e a lista { pos, kind = "em+" | "em-" | "note", id }, em que pos é
-- o byte do texto limpo que vinha logo depois da marca.
function M.extract(s)
    local out, n, list, outLen = {}, 0, {}, 0
    local i, len = 1, #s
    local lastSpace = true -- no começo, um espaço logo depois de uma marca é descartado
    local function skipSpace(j)
        if lastSpace and s:byte(j) == 32 then return j + 1 end
        return j
    end
    while i <= len do
        local a, b = s:find("\238\128[\128-\131]", i)
        if not a then
            n = n + 1
            out[n] = s:sub(i)
            break
        end
        if a > i then
            n = n + 1
            out[n] = s:sub(i, a - 1)
            outLen = outLen + (a - i)
            lastSpace = s:byte(a - 1) == 32
        end
        local pos = outLen + 1
        local c = s:byte(b)
        if c == 128 or c == 129 then
            list[#list + 1] = { pos = pos, kind = c == 128 and "em+" or "em-" }
            i = skipSpace(b + 1)
        elseif c == 130 then
            local digits, close = s:match("^(%d*)\238\128\131()", b + 1)
            list[#list + 1] = { pos = pos, kind = "note", id = tonumber(digits) }
            i = skipSpace(close or (b + 1))
        else -- fechamento solto
            i = skipSpace(b + 1)
        end
    end
    local clean = table.concat(out, "", 1, n)
    if clean:sub(-1) == " " then clean = clean:sub(1, -2) end
    return clean, list
end

return M
