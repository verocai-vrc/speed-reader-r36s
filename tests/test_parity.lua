-- Compara o porte em Lua com o gabarito gerado do C++ do RSVP Nano (parity/expected.tsv).
local pacing = require("pacing")
local tokenizer = require("tokenizer")

local function readAll(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local function load()
    local rows = {}
    for line in readAll("parity/expected.tsv"):gmatch("[^\n]+") do
        local fields = {}
        for field in (line .. "\t"):gmatch("([^\t]*)\t") do fields[#fields + 1] = field end
        rows[#rows + 1] = fields
    end
    return rows
end

local function report(bad, total, what)
    if #bad > 0 then
        error(string.format("%d/%d divergências em %s; primeiras:\n%s", #bad, total, what,
            table.concat(bad, "\n", 1, math.min(#bad, 12))))
    end
end

return {
    ["tokens idênticos ao RsvpTokenizer"] = function()
        local words = tokenizer.split(readAll("parity/corpus.txt"))
        local bad, total = {}, 0
        for _, r in ipairs(load()) do
            if r[1] == "T" then
                total = total + 1
                local i = tonumber(r[2]) + 1
                if words[i] ~= r[3] then bad[#bad + 1] = ("#%d esperado %q obtido %q"):format(i, r[3], tostring(words[i])) end
            end
        end
        T.ok(total > 300, "gabarito sem tokens")
        T.eq(#words, total, "quantidade de tokens")
        report(bad, total, "tokens")
    end,
    ["durações, fins de frase e WPM idênticos ao ReadingLoop"] = function()
        local rows = load()
        local words = {}
        for _, r in ipairs(rows) do if r[1] == "T" then words[tonumber(r[2]) + 1] = r[3] end end
        local bad, total = {}, 0
        for _, r in ipairs(rows) do
            if r[1] == "D" then
                total = total + 1
                local wpm, l, c, p = r[2]:match("(%d+),(%d+),(%d+),(%d+)")
                local s = { wpm = tonumber(wpm), longWordDelayMs = tonumber(l), complexWordDelayMs = tonumber(c),
                    punctuationDelayMs = tonumber(p) }
                local i = tonumber(r[3]) + 1
                local got = pacing.wordDurationMs(words[i], words[i + 1], s)
                if got ~= tonumber(r[4]) then
                    bad[#bad + 1] = ("D %s %q esperado %s obtido %s"):format(r[2], words[i], r[4], tostring(got))
                end
            elseif r[1] == "S" then
                total = total + 1
                local i = tonumber(r[2]) + 1
                local got = pacing.endsSentence(words[i], words[i + 1]) and "1" or "0"
                if got ~= r[3] then bad[#bad + 1] = ("S %q esperado %s obtido %s"):format(words[i], r[3], got) end
            elseif r[1] == "W" then
                total = total + 1
                local got = pacing.adjustWpm(tonumber(r[2]), tonumber(r[3]))
                if got ~= tonumber(r[4]) then
                    bad[#bad + 1] = ("W %s %s esperado %s obtido %s"):format(r[2], r[3], r[4], tostring(got))
                end
            end
        end
        T.ok(total > 2000, "gabarito curto demais")
        report(bad, total, "linhas D/S/W")
    end,
}
