-- Lista os livros da pasta de livros com o progresso salvo de cada um.
local fsutil = require("fsutil")
local loader = require("loader")
local normalize = require("normalize")

local M = {}

function M.scan(booksDir, store)
    local items = {}
    for _, rel in ipairs(fsutil.walk(booksDir, 4)) do
        local base = rel:match("([^/]+)$") or rel
        if base:sub(1, 1) ~= "." and loader.supported(rel) then
            local path = booksDir .. "/" .. rel
            local key = store:key(rel, fsutil.size(path))
            local p = store:loadProgress(key)
            local item = { path = path, rel = rel, key = key, ext = loader.extension(rel),
                title = normalize.baseName(rel) }
            if p then
                if type(p.title) == "string" and p.title ~= "" then item.title = p.title end
                if type(p.count) == "number" and p.count > 0 then item.progress = math.min(1, p.index / p.count) end
                item.lastRead = p.lastRead
            end
            items[#items + 1] = item
        end
    end
    table.sort(items, function(a, b)
        if (a.lastRead or 0) ~= (b.lastRead or 0) then return (a.lastRead or 0) > (b.lastRead or 0) end
        local ta, tb = normalize.lower(a.title), normalize.lower(b.title)
        if ta ~= tb then return ta < tb end
        return a.rel < b.rel
    end)
    return items
end

return M
