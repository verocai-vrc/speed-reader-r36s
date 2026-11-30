-- Caminhos do app no ArkOS. `env` permite trocar HOME e os arquivos do sistema nos testes.
local M = {}

function M.detect(appDir, env)
    env = env or {}
    local function get(name) return env[name] or os.getenv(name) end
    appDir = appDir:gsub("/+$", "")
    local root = env.ROOT or os.getenv("LEITOR_ROOT") or appDir:match("^(.*)/ports/[^/]+$") or "/roms"
    local home = get("HOME") or "/home/ark"
    return {
        root = root,
        app = appDir,
        books = root .. "/books",
        data = appDir .. "/dados",
        dicts = appDir .. "/dicionarios",
        esSystems = env.ES_SYSTEMS or "/etc/emulationstation/es_systems.cfg",
        esSettings = home .. "/.emulationstation/es_settings.cfg",
        themesDirs = { root .. "/themes", env.ETC_THEMES or "/etc/emulationstation/themes" },
        tmp = env.TMP or "/tmp",
    }
end

return M
