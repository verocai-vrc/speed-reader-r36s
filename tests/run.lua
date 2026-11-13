-- Executor de testes mínimo. Uso: luajit tests/run.lua [tests/test_x.lua ...]
-- Cada arquivo de teste retorna uma tabela { ["nome do teste"] = function() ... end }.
package.path = "app/?.lua;app/lib/?.lua;tests/?.lua;" .. package.path

local T = {}
local function fmt(v)
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end

function T.eq(a, b, msg)
    if a ~= b then
        error((msg and (msg .. ": ") or "") .. "esperado " .. fmt(b) .. ", obtido " .. fmt(a), 2)
    end
end

function T.ok(v, msg)
    if not v then error(msg or "condição falsa", 2) end
end

function T.fails(fn, msg)
    local good = pcall(fn)
    if good then error(msg or "esperava erro, não houve", 2) end
end

_G.T = T

local files = {}
for i = 1, #arg do files[#files + 1] = arg[i] end
if #files == 0 then
    local p = io.popen("ls tests/test_*.lua 2>/dev/null")
    for line in p:lines() do files[#files + 1] = line end
    p:close()
end

local passed, failed = 0, 0
for _, file in ipairs(files) do
    local chunk, err = loadfile(file)
    if not chunk then
        print("ERRO ao carregar " .. file .. ": " .. tostring(err))
        failed = failed + 1
    else
        local okLoad, suite = pcall(chunk)
        if not okLoad then
            print("ERRO em " .. file .. ": " .. tostring(suite))
            failed = failed + 1
        else
            local names = {}
            for name in pairs(suite) do names[#names + 1] = name end
            table.sort(names)
            for _, name in ipairs(names) do
                local good, e = xpcall(suite[name], debug.traceback)
                if good then
                    passed = passed + 1
                else
                    failed = failed + 1
                    print("FALHA " .. file .. " :: " .. name .. "\n  " .. tostring(e):gsub("\n", "\n  "))
                end
            end
        end
    end
end

print(string.format("%d ok, %d falhas", passed, failed))
os.exit(failed == 0 and 0 or 1)
