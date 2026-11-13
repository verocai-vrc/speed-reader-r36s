return {
    ["soma básica"] = function() T.eq(1 + 1, 2) end,
    ["textos da tela não usam símbolos que a Atkinson não tem"] = function()
        -- Medido na fonte: faltam setas, triângulos, círculos e quadrados (os ícones são desenhados).
        local missing = { "←", "→", "↑", "↓", "▶", "►", "▸", "⏸", "✓", "●", "○", "■", "□", "▲", "▼", "◀" }
        local files = { "app/main.lua", "app/lib/registro.lua", "app/lib/loader.lua", "app/lib/formats/epub.lua" }
        local p = io.popen("ls app/ui/*.lua")
        for f in p:lines() do files[#files + 1] = f end
        p:close()
        for _, path in ipairs(files) do
            local n = 0
            for line in io.lines(path) do
                n = n + 1
                local code = line:gsub("%-%-.*$", "")
                for _, g in ipairs(missing) do
                    T.ok(not code:find(g, 1, true), path .. ":" .. n .. " usa " .. g)
                end
            end
        end
    end,
}
