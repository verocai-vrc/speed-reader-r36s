-- Corrige o ponto de leitura salvo quando o livro é reprocessado com menos palavras (notas, legendas e números
-- de página saem do texto): procura as palavras que estavam na tela no livro novo.
local M = {}
M.WINDOW = 8

-- "humana”.1" e "humana”." comparam iguais; "1945" continua "1945".
local function norm(w) return (w:gsub("([^%d])%d+$", "%1")) end

function M.index(oldWords, oldIndex, oldCount, book)
    local n = book:count()
    local guess = oldIndex
    if oldCount and oldCount > 0 then guess = math.floor(oldIndex * n / oldCount + 0.5) end
    guess = math.max(1, math.min(guess, math.max(n, 1)))
    if oldWords and oldWords[oldIndex] then
        local window = {}
        for i = oldIndex, math.min(#oldWords, oldIndex + M.WINDOW - 1) do window[#window + 1] = norm(oldWords[i]) end
        local words, first = book.words, window[1]
        local best, bestDist
        for i = 1, n - #window + 1 do
            local w = words[i]
            if w == first or (w:find("%d$") and norm(w) == first) then
                local match = true
                for k = 2, #window do
                    if norm(words[i + k - 1]) ~= window[k] then match = false break end
                end
                if match and (not bestDist or math.abs(i - guess) < bestDist) then best, bestDist = i, math.abs(i - guess) end
            end
        end
        if best then return best end
    end
    return book:sentenceStart(guess)
end

return M
