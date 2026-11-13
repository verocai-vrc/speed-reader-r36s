-- Porte do ritmo de leitura do RSVP Nano (src/reader/ReadingLoop.cpp, namespace anônimo,
-- e ReaderScreen::focusOffset). A paridade é verificada contra parity/expected.tsv.
local unicode = require("unicode")
local utf8util = require("utf8util")
local tokenizer = require("tokenizer")

local M = {}

local byte, sub, floor = string.byte, string.sub, math.floor
local nextCp = tokenizer.nextCp
local isLetter, isDigit, isWordCharacter = unicode.isLetter, unicode.isDigit, unicode.isWordCharacter

M.DEFAULTS = { wpm = 300, longWordDelayMs = 200, complexWordDelayMs = 200, punctuationDelayMs = 200 }
M.WPM_MIN, M.WPM_MAX = 10, 1000
M.DELAY_MIN, M.DELAY_MAX, M.DELAY_STEP = 0, 600, 50

local LOW_WPM_MAX, LOW_WPM_STEP, HIGH_WPM_STEP = 100, 10, 25
local LONG_AFTER, LONG_PCT = 6, 6
local VERY_LONG_AFTER, VERY_LONG_PCT = 10, 9
local ULTRA_LONG_AFTER, ULTRA_LONG_PCT = 14, 12
local LONG_MAX = 170
local COMPOUND_JOINER, LONG_COMPOUND, TECH_CONNECTOR = 14, 18, 8
local SYLLABLE_AFTER, SYLLABLE_PCT, SYLLABLE_MAX = 2, 10, 50
local ALL_CAPS, MIXED_TOKEN, NUMERIC_TOKEN, DENSE_CONNECTOR, COMPLEX_MAX = 14, 22, 10, 12, 85
local COMMA, DASH, CLAUSE, ELLIPSIS, SENTENCE, STRONG_SENTENCE = 45, 60, 80, 110, 135, 150

-- Lista de codepoints de uma palavra, decodificados como Utf8Text::next.
local function codepoints(word)
    local cps, n, i, len = {}, 0, 1, #word
    while i <= len do
        local cp
        cp, i = nextCp(word, i)
        n = n + 1
        cps[n] = cp
    end
    return cps, n
end

local function countWhere(cps, n, predicate)
    local count = 0
    for k = 1, n do
        if predicate(cps[k]) then count = count + 1 end
    end
    return count
end

local SEGMENT = { [45] = true, [47] = true, [95] = true }
local TECHNICAL = { [45] = true, [47] = true, [95] = true, [46] = true, [43] = true, [92] = true }
local IGNORED_TRAILING_CHAR = { [34] = true, [39] = true, [41] = true, [93] = true, [125] = true }
local IGNORED_TRAILING_CP = {
    [34] = true, [39] = true, [41] = true, [93] = true, [125] = true,
    [0x2019] = true, [0x201D] = true, [0x3009] = true, [0x300B] = true, [0x300D] = true, [0x300F] = true,
    [0x3011] = true, [0x3015] = true, [0x3017] = true, [0x3019] = true, [0x301B] = true, [0xFF09] = true,
    [0xFF3D] = true, [0xFF5D] = true,
}
local FULLWIDTH_RHYTHM = {
    [0x3001] = 44, [0xFF0C] = 44, [0x3002] = 46, [0xFF01] = 33, [0xFF1A] = 58, [0xFF1B] = 59, [0xFF1F] = 63,
}

local function approximateSyllableGroupCount(cps, n)
    local groups, letterCount = 0, 0
    local previousWasVowel = false
    local previousLetter, lastLetter = 0, 0
    for k = 1, n do
        local cp = cps[k]
        if not isLetter(cp) then
            previousWasVowel = false
        else
            letterCount = letterCount + 1
            local lowered = unicode.toLowercase(cp)
            previousLetter = lastLetter
            lastLetter = lowered
            local vowel = unicode.isVowel(lowered)
            if vowel and not previousWasVowel then groups = groups + 1 end
            previousWasVowel = vowel
        end
    end
    if groups > 1 and letterCount > 3 and lastLetter == 101 and previousLetter ~= 108 and previousLetter ~= 121 then
        groups = groups - 1
    end
    if groups == 0 and letterCount > 0 then groups = 1 end
    return groups
end

local function connectorCount(cps, n, set)
    if n < 2 then return 0 end
    local count = 0
    for k = 2, n - 1 do
        if set[cps[k]] and isWordCharacter(cps[k - 1]) and isWordCharacter(cps[k + 1]) then
            count = count + 1
        end
    end
    return count
end

local function lastMeaningfulCharIndex(word)
    for i = #word, 1, -1 do
        if not IGNORED_TRAILING_CHAR[byte(word, i)] then return i end
    end
    return 0
end

local function trailingRhythmCodepoint(word)
    local stop = #word
    while stop > 0 do
        local head = sub(word, 1, stop)
        local start = utf8util.lastStart(head)
        local cp = nextCp(head, start)
        stop = start - 1
        if not IGNORED_TRAILING_CP[cp] then
            return FULLWIDTH_RHYTHM[cp] or cp
        end
    end
    return 0
end

local function trailingRepeatedCharCount(word, target)
    local count = 0
    for i = lastMeaningfulCharIndex(word), 1, -1 do
        if byte(word, i) ~= target then break end
        count = count + 1
    end
    return count
end

local function endsWithEllipsis(word)
    return trailingRhythmCodepoint(word) == 0x2026 or trailingRepeatedCharCount(word, 46) >= 3
end

function M.startsWithLowercase(word)
    if not word then return false end
    local i, len = 1, #word
    while i <= len do
        local cp
        cp, i = nextCp(word, i)
        if unicode.isLowercaseLetter(cp) then return true end
        if isLetter(cp) then return false end
    end
    return false
end

local function isDottedInitialism(word)
    local stop = lastMeaningfulCharIndex(word)
    if stop <= 1 then return false end
    local letterCount, expectLetter = 0, true
    local text = sub(word, 1, stop)
    local i, len = 1, #text
    while i <= len do
        local cp
        cp, i = nextCp(text, i)
        if expectLetter then
            if not isLetter(cp) then return false end
            letterCount = letterCount + 1
            expectLetter = false
        elseif cp == 46 then
            expectLetter = true
        else
            return false
        end
    end
    return expectLetter and letterCount >= 2
end

local KNOWN_ABBREVIATIONS = {}
for _, a in ipairs({ "mr.", "mrs.", "ms.", "dr.", "prof.", "sr.", "jr.", "st.", "vs.", "etc.", "e.g.",
    "i.e.", "cf.", "no.", "fig.", "eq.", "inc.", "ltd.", "co.", "dept.", "mt.", "ft." }) do
    KNOWN_ABBREVIATIONS[a] = true
end

local function asciiLower(s)
    return (s:gsub("[A-Z]", function(c) return string.char(byte(c) + 32) end))
end

local function looksLikeAbbreviation(word, cps, n, nextWordStartsLowercase)
    if KNOWN_ABBREVIATIONS[asciiLower(word)] then return true end
    if byte(word, #word) ~= 46 then return false end
    if isDottedInitialism(word) then return true end
    local readable = countWhere(cps, n, isWordCharacter)
    if readable <= 2 then return true end
    if nextWordStartsLowercase and readable <= 4 then return true end
    return false
end

local function scaledDelayMs(percent, delayMs)
    return floor(percent * delayMs / 100)
end

local function lengthBonusPercent(cps, n)
    local readable = countWhere(cps, n, isWordCharacter)
    if readable == 0 then return 0 end
    local bonus = 0
    if readable > LONG_AFTER then bonus = bonus + (readable - LONG_AFTER) * LONG_PCT end
    if readable > VERY_LONG_AFTER then bonus = bonus + (readable - VERY_LONG_AFTER) * VERY_LONG_PCT end
    if readable > ULTRA_LONG_AFTER then bonus = bonus + (readable - ULTRA_LONG_AFTER) * ULTRA_LONG_PCT end
    local joiners = connectorCount(cps, n, SEGMENT)
    if joiners > 0 then
        bonus = bonus + joiners * COMPOUND_JOINER
        if readable >= VERY_LONG_AFTER then bonus = bonus + LONG_COMPOUND end
    end
    local technical = connectorCount(cps, n, TECHNICAL)
    if technical > joiners then bonus = bonus + (technical - joiners) * TECH_CONNECTOR end
    return math.min(LONG_MAX, bonus)
end

local function complexityBonusPercent(cps, n)
    local bonus = 0
    local groups = approximateSyllableGroupCount(cps, n)
    if groups > SYLLABLE_AFTER then
        bonus = bonus + math.min(SYLLABLE_MAX, (groups - SYLLABLE_AFTER) * SYLLABLE_PCT)
    end
    local letters = countWhere(cps, n, isLetter)
    local digits = countWhere(cps, n, isDigit)
    local upper = countWhere(cps, n, unicode.isUppercaseLetter)
    if letters > 0 and digits > 0 then
        bonus = bonus + MIXED_TOKEN
    elseif digits >= 3 then
        bonus = bonus + NUMERIC_TOKEN
    end
    if upper >= 2 and upper == letters then bonus = bonus + ALL_CAPS end
    local technical = connectorCount(cps, n, TECHNICAL)
    if technical >= 2 then bonus = bonus + (technical - 1) * DENSE_CONNECTOR end
    return math.min(COMPLEX_MAX, bonus)
end

local function punctuationPausePercent(word, cps, n, nextWordStartsLowercase)
    if endsWithEllipsis(word) then return ELLIPSIS end
    local cp = trailingRhythmCodepoint(word)
    if cp == 44 then return COMMA end
    if cp == 45 or cp == 0x2014 then return DASH end
    if cp == 59 or cp == 58 then return CLAUSE end
    if cp == 46 then
        if not looksLikeAbbreviation(word, cps, n, nextWordStartsLowercase) then return SENTENCE end
        return 0
    end
    if cp == 33 or cp == 63 then return STRONG_SENTENCE end
    return 0
end

-- ReadingLoop::currentWordDurationMs para `word`, com `nextWord` como contexto (nil no fim do livro).
function M.wordDurationMs(word, nextWord, s)
    local wpm = s.wpm
    if wpm <= 0 then return 0 end
    word = word or ""
    local cps, n = codepoints(word)
    if unicode.isCjkText(word) then
        local characters = math.max(1, countWhere(cps, n, isWordCharacter))
        local base = floor((60000 * characters + wpm - 1) / wpm)
        return base + scaledDelayMs(punctuationPausePercent(word, cps, n, false), s.punctuationDelayMs)
    end
    local base = floor(60000 / wpm)
    if base == 0 then return 0 end
    if word == "" then return base end
    local lower = M.startsWithLowercase(nextWord)
    return base
        + scaledDelayMs(lengthBonusPercent(cps, n), s.longWordDelayMs)
        + scaledDelayMs(complexityBonusPercent(cps, n), s.complexWordDelayMs)
        + scaledDelayMs(punctuationPausePercent(word, cps, n, lower), s.punctuationDelayMs)
end

-- ReadingLoop::wordEndsSentenceAt.
function M.endsSentence(word, nextWord)
    if not word or word == "" then return false end
    local cp = trailingRhythmCodepoint(word)
    if cp == 33 or cp == 63 then return true end
    if cp == 46 then
        local cps, n = codepoints(word)
        return not looksLikeAbbreviation(word, cps, n, M.startsWithLowercase(nextWord))
    end
    return false
end

-- ReadingLoop::adjustWpm, com o limite 10..1000 do BoundedValue.
function M.adjustWpm(wpm, delta)
    if delta == 0 then return wpm end
    local nextWpm = wpm
    if delta > 0 then
        nextWpm = nextWpm + (nextWpm < LOW_WPM_MAX and LOW_WPM_STEP or HIGH_WPM_STEP)
        if nextWpm > LOW_WPM_MAX and wpm < LOW_WPM_MAX then nextWpm = LOW_WPM_MAX end
    else
        nextWpm = nextWpm - (nextWpm <= LOW_WPM_MAX and LOW_WPM_STEP or HIGH_WPM_STEP)
        if nextWpm < LOW_WPM_MAX and wpm > LOW_WPM_MAX then nextWpm = LOW_WPM_MAX end
    end
    return math.max(M.WPM_MIN, math.min(M.WPM_MAX, nextWpm))
end

function M.clampDelay(v)
    v = math.max(M.DELAY_MIN, math.min(M.DELAY_MAX, v))
    return floor(v / M.DELAY_STEP + 0.5) * M.DELAY_STEP
end

local function focusOrdinal(length)
    if length <= 1 then return 0 end
    if length <= 5 then return 1 end
    if length <= 9 then return 2 end
    if length <= 13 then return 3 end
    return 4
end

-- ReaderScreen::focusOffset, devolvendo o índice 1-based do primeiro byte do codepoint de foco.
function M.focusOffset(word)
    if not word or word == "" then return nil end
    local offsets, characters = {}, 0
    local i, len = 1, #word
    while i <= len do
        local cp, nxt = nextCp(word, i)
        if isWordCharacter(cp) then
            characters = characters + 1
            if characters <= 5 then offsets[characters] = i end
        end
        i = nxt
    end
    if characters == 0 then return 1 end
    return offsets[math.min(focusOrdinal(characters), characters - 1) + 1]
end

return M
