-- Paletas. "grafite" e "sepia" são próprias, para leitura longa; "escuro" (night.toml), "claro"
-- (light.toml) e as demais vêm dos temas do RSVP Nano (rsvpnano/themes/*.toml).
local M = {}

local function hex(h)
    return { tonumber(h:sub(2, 3), 16) / 255, tonumber(h:sub(4, 5), 16) / 255, tonumber(h:sub(6, 7), 16) / 255, 1 }
end

local function palette(t)
    local p = {}
    for k, v in pairs(t) do p[k] = hex(v) end
    return p
end

M.palettes, M.labels = {}, {}
M.labels["grafite"] = "Grafite"
M.palettes["grafite"] = palette({ background = "#121513", foreground = "#E4DFD3", muted = "#8D9089", subtle = "#6E726C", accent = "#F07A4C", onAccent = "#121513", surfaceMuted = "#1A1E1B", surfaceActive = "#242925", outline = "#2E332F", guide = "#3A3F3B", guideFocus = "#B8613F", phantom = "#4C514D", progressTrack = "#262B27" })
M.labels["sepia"] = "Sépia"
M.palettes["sepia"] = palette({ background = "#F2E9D6", foreground = "#3A2F23", muted = "#7A6A55", subtle = "#8C7B63", accent = "#B4532A", onAccent = "#FFF8EC", surfaceMuted = "#E9DEC7", surfaceActive = "#DFD1B4", outline = "#C9B796", guide = "#CDBC9B", guideFocus = "#B4532A", phantom = "#B3A385", progressTrack = "#DDD0B4" })
M.labels["escuro"] = "Noite âmbar"
M.palettes["escuro"] = palette({ background = "#000000", foreground = "#FF9C00", muted = "#5F3A00", subtle = "#8A5300", accent = "#FF5000", onAccent = "#000000", surfaceMuted = "#1A0F00", surfaceActive = "#332000", outline = "#6B4200", guide = "#7A4A00", guideFocus = "#FF5000", phantom = "#4F3000", progressTrack = "#4F3000" })
M.labels["claro"] = "Claro"
M.palettes["claro"] = palette({ background = "#FFFFFF", foreground = "#000000", muted = "#6B6B6B", subtle = "#5A5A5A", accent = "#FF0000", onAccent = "#FFFFFF", surfaceMuted = "#EEEEEE", surfaceActive = "#DDDDDD", outline = "#9A9A9A", guide = "#777777", guideFocus = "#FF0000", phantom = "#8A8A8A", progressTrack = "#D0D0D0" })
M.labels["catppuccin-mocha"] = "Catppuccin Mocha"
M.palettes["catppuccin-mocha"] = palette({ background = "#1E1E2E", foreground = "#CDD6F4", muted = "#A6ADC8", subtle = "#7F849C", accent = "#F38BA8", onAccent = "#11111B", surfaceMuted = "#313244", surfaceActive = "#45475A", outline = "#585B70", guide = "#6C7086", guideFocus = "#F38BA8", phantom = "#6C7086", progressTrack = "#313244" })
M.labels["catppuccin-macchiato"] = "Catppuccin Macchiato"
M.palettes["catppuccin-macchiato"] = palette({ background = "#24273A", foreground = "#CAD3F5", muted = "#A5ADCB", subtle = "#8087A2", accent = "#ED8796", onAccent = "#181926", surfaceMuted = "#363A4F", surfaceActive = "#494D64", outline = "#5B6078", guide = "#6E738D", guideFocus = "#ED8796", phantom = "#6E738D", progressTrack = "#363A4F" })
M.labels["catppuccin-frappe"] = "Catppuccin Frappe"
M.palettes["catppuccin-frappe"] = palette({ background = "#303446", foreground = "#C6D0F5", muted = "#A5ADCE", subtle = "#838BA7", accent = "#E78284", onAccent = "#232634", surfaceMuted = "#414559", surfaceActive = "#51576D", outline = "#626880", guide = "#737994", guideFocus = "#E78284", phantom = "#737994", progressTrack = "#414559" })
M.labels["catppuccin-latte"] = "Catppuccin Latte"
M.palettes["catppuccin-latte"] = palette({ background = "#EFF1F5", foreground = "#4C4F69", muted = "#6C6F85", subtle = "#8C8FA1", accent = "#D20F39", onAccent = "#EFF1F5", surfaceMuted = "#CCD0DA", surfaceActive = "#BCC0CC", outline = "#9CA0B0", guide = "#7C7F93", guideFocus = "#D20F39", phantom = "#9CA0B0", progressTrack = "#CCD0DA" })
M.labels["dracula"] = "Dracula"
M.palettes["dracula"] = palette({ background = "#282A36", foreground = "#F8F8F2", muted = "#BFBFBF", subtle = "#6272A4", accent = "#FF79C6", onAccent = "#282A36", surfaceMuted = "#44475A", surfaceActive = "#6272A4", outline = "#6272A4", guide = "#8BE9FD", guideFocus = "#FF79C6", phantom = "#6272A4", progressTrack = "#44475A" })
M.labels["gruvbox-dark"] = "Gruvbox Dark"
M.palettes["gruvbox-dark"] = palette({ background = "#282828", foreground = "#EBDBB2", muted = "#A89984", subtle = "#928374", accent = "#FB4934", onAccent = "#282828", surfaceMuted = "#3C3836", surfaceActive = "#504945", outline = "#665C54", guide = "#928374", guideFocus = "#FB4934", phantom = "#7C6F64", progressTrack = "#3C3836" })
M.labels["nord"] = "Nord"
M.palettes["nord"] = palette({ background = "#2E3440", foreground = "#ECEFF4", muted = "#D8DEE9", subtle = "#81A1C1", accent = "#BF616A", onAccent = "#2E3440", surfaceMuted = "#434C5E", surfaceActive = "#4C566A", outline = "#81A1C1", guide = "#5E81AC", guideFocus = "#BF616A", phantom = "#81A1C1", progressTrack = "#434C5E" })
M.labels["solarized-dark"] = "Solarized Dark"
M.palettes["solarized-dark"] = palette({ background = "#002B36", foreground = "#FDF6E3", muted = "#93A1A1", subtle = "#839496", accent = "#DC322F", onAccent = "#002B36", surfaceMuted = "#0B3F4A", surfaceActive = "#134B56", outline = "#586E75", guide = "#657B83", guideFocus = "#DC322F", phantom = "#586E75", progressTrack = "#073642" })
M.labels["tokyo-night"] = "Tokyo Night"
M.palettes["tokyo-night"] = palette({ background = "#1A1B26", foreground = "#C0CAF5", muted = "#9AA5CE", subtle = "#565F89", accent = "#F7768E", onAccent = "#1A1B26", surfaceMuted = "#292E42", surfaceActive = "#3B4261", outline = "#565F89", guide = "#737AA2", guideFocus = "#F7768E", phantom = "#565F89", progressTrack = "#292E42" })
M.labels["dislexia"] = "Dislexia (creme)"
M.palettes["dislexia"] = palette({ background = "#FFF8DC", foreground = "#1D1B16", muted = "#6F6A57", subtle = "#857D62", accent = "#006F9F", onAccent = "#FFFFFF", surfaceMuted = "#EADFAE", surfaceActive = "#D9CC98", outline = "#9F946D", guide = "#897F5D", guideFocus = "#006F9F", phantom = "#9A906B", progressTrack = "#D9CC98" })
M.order = { "grafite", "sepia", "escuro", "claro", "catppuccin-mocha", "catppuccin-macchiato", "catppuccin-frappe", "catppuccin-latte", "dracula", "gruvbox-dark", "nord", "solarized-dark", "tokyo-night", "dislexia" }

function M.get(name) return M.palettes[name] or M.palettes.grafite end

-- Nome do tema em uso à hora `hour`: o noturno entre nightStart e nightEnd (a noite atravessa a meia-noite).
function M.active(cfg, hour)
    local night = cfg.nightTheme
    if not night or night == "" or not M.palettes[night] then return cfg.theme end
    local a, b = cfg.nightStart or 21, cfg.nightEnd or 7
    local inside
    if a > b then inside = hour >= a or hour < b else inside = hour >= a and hour < b end
    return inside and night or cfg.theme
end

return M
