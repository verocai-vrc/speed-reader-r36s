-- Paletas do RSVP Nano: "escuro" = themes/night.toml, "claro" = themes/light.toml.
local M = {}

local function hex(h)
    return { tonumber(h:sub(2, 3), 16) / 255, tonumber(h:sub(4, 5), 16) / 255, tonumber(h:sub(6, 7), 16) / 255, 1 }
end

local function palette(t)
    local p = {}
    for k, v in pairs(t) do p[k] = hex(v) end
    return p
end

M.palettes = {
    escuro = palette({
        background = "#000000", foreground = "#FF9C00", muted = "#5F3A00", subtle = "#8A5300", accent = "#FF5000",
        onAccent = "#000000", surfaceMuted = "#1A0F00", surfaceActive = "#332000", outline = "#6B4200",
        guide = "#7A4A00", guideFocus = "#FF5000", phantom = "#4F3000", progressTrack = "#4F3000",
    }),
    claro = palette({
        background = "#FFFFFF", foreground = "#000000", muted = "#6B6B6B", subtle = "#5A5A5A", accent = "#FF0000",
        onAccent = "#FFFFFF", surfaceMuted = "#EEEEEE", surfaceActive = "#DDDDDD", outline = "#9A9A9A",
        guide = "#777777", guideFocus = "#FF0000", phantom = "#8A8A8A", progressTrack = "#D0D0D0",
    }),
}
M.order = { "escuro", "claro" }
M.labels = { escuro = "Escuro", claro = "Claro" }

function M.get(name) return M.palettes[name] or M.palettes.escuro end

return M
