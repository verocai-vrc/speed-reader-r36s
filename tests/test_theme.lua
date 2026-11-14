package.path = "app/ui/?.lua;" .. package.path
local theme = require("theme")
local store = require("store")

local KEYS = { "background", "foreground", "muted", "subtle", "accent", "onAccent", "surfaceMuted", "surfaceActive",
    "outline", "guide", "guideFocus", "phantom", "progressTrack" }

return {
    ["todos os temas têm todas as cores e um nome"] = function()
        T.ok(#theme.order >= 14, "temas: " .. #theme.order)
        for _, id in ipairs(theme.order) do
            local p = theme.palettes[id]
            T.ok(p, "sem paleta " .. id)
            T.ok(theme.labels[id], "sem nome " .. id)
            for _, k in ipairs(KEYS) do
                T.ok(p[k] and #p[k] == 4, id .. " sem " .. k)
            end
        end
    end,
    ["temas do Nano e os antigos continuam"] = function()
        for _, id in ipairs({ "grafite", "sepia", "escuro", "claro", "catppuccin-mocha", "catppuccin-latte",
            "dracula", "gruvbox-dark", "nord", "solarized-dark", "tokyo-night", "dislexia" }) do
            T.ok(theme.palettes[id], id)
        end
        T.ok(theme.palettes[store.DEFAULT_CONFIG.theme])
        T.eq(theme.get("não existe"), theme.palettes.grafite)
    end,
}
