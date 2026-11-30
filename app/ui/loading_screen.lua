-- Prepara o livro numa corrotina (até 25 ms por quadro): usa o cache se existir e grava o cache ao final.
local draw = require("draw")
local loader = require("loader")

local M = {}
M.__index = M
M.BUDGET_MS = 25

function M.new(item)
    return setmetatable({ item = item, fraction = 0 }, M)
end

function M:busy() return true end

function M:enter()
    local store, item = self.ctx.store, self.item
    self.started = love.timer.getTime()
    self.co = coroutine.create(function()
        local cached = store:loadBook(item.key)
        if cached then
            cached:ensureVirtualPages()
            return cached, nil, true
        end
        -- cache do formato antigo: as palavras dele acham o ponto de leitura no livro reprocessado
        item.oldWords = store:loadOldWords(item.key)
        coroutine.yield()
        local book, err = loader.open(item.path, function(f)
            self.fraction = f
            coroutine.yield()
        end)
        if book then
            self.fraction = 1
            coroutine.yield()
            store:saveBook(item.key, book)
            book:ensureVirtualPages()
        end
        return book, err, false
    end)
end

function M:update()
    if not self.co then return end
    local deadline = love.timer.getTime() + M.BUDGET_MS / 1000
    repeat
        local ok, book, err, cached = coroutine.resume(self.co)
        if not ok then
            self.co = nil
            self:finish(nil, "Não consegui ler este livro.\n(" .. tostring(book) .. ")")
            return
        end
        if coroutine.status(self.co) == "dead" then
            self.co = nil
            self.ctx.log(string.format("livro %s: %.2f s%s", self.item.rel, love.timer.getTime() - self.started,
                cached and " (cache)" or ""))
            self:finish(book, err)
            return
        end
    until love.timer.getTime() >= deadline
end

function M:finish(book, err)
    if book then
        self.app:replace(require("reader_screen").new(self.item, book))
    else
        self.app:replace(require("message_screen").new(err or "Não consegui abrir este arquivo.",
            { title = self.item.title }))
    end
end

-- B desiste de preparar o livro (o cache só é gravado quando a preparação termina).
function M:button(name)
    if name == "b" then
        self.co = nil
        self.app:pop()
    end
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    local w = draw.W - 2 * 60
    draw.text(draw.ui(24), self.item.title, 60, 170, w, "center", t.foreground)
    local pct = math.floor(self.fraction * 100 + 0.5)
    draw.text(draw.ui(20), "Preparando livro… " .. pct .. "%", 60, 222, w, "center", t.subtle)
    draw.progressBar(60, 266, w, 8, self.fraction, t)
    draw.hints({ { "B", "cancelar" } }, t)
end

return M
