-- Tema noturno: entre o começo e o fim da noite, o app usa o tema noturno.
package.path = "app/ui/?.lua;" .. package.path
local theme = require("theme")

return {
    ["tema: noite das 21h às 7h usa o tema noturno"] = function()
        local cfg = { theme = "grafite", nightTheme = "escuro", nightStart = 21, nightEnd = 7 }
        T.eq(theme.active(cfg, 22), "escuro")
        T.eq(theme.active(cfg, 21), "escuro")
        T.eq(theme.active(cfg, 6), "escuro")
        T.eq(theme.active(cfg, 7), "grafite")
        T.eq(theme.active(cfg, 12), "grafite")
    end,
    ["tema: noturno desligado ou desconhecido usa o tema normal"] = function()
        T.eq(theme.active({ theme = "sepia", nightTheme = "", nightStart = 21, nightEnd = 7 }, 23), "sepia")
        T.eq(theme.active({ theme = "sepia", nightTheme = "nao-existe", nightStart = 21, nightEnd = 7 }, 23), "sepia")
    end,
}
