-- Pilha de telas. Cada tela: enter(), update(now), draw(), button(name, rep, now), release(name, now), leave(),
-- e opcionalmente cover() (outra tela entrou por cima), resume() (voltou a ser a do topo), wake(info) (o sistema
-- dormiu e acordou: info.slept em segundos) e persist() (gravar tudo antes de suspender ou desligar).
local App = {}
App.__index = App

function App.new(ctx)
    return setmetatable({ ctx = ctx, stack = {} }, App)
end

function App:top() return self.stack[#self.stack] end

function App:push(screen)
    local top = self:top()
    if top and top.cover then top:cover() end
    screen.app, screen.ctx = self, self.ctx
    self.stack[#self.stack + 1] = screen
    if screen.enter then screen:enter() end
end

function App:pop()
    local s = table.remove(self.stack)
    if s and s.leave then s:leave() end
    local top = self:top()
    if not top then return self:quit() end
    if top.resume then top:resume() end
end

function App:replace(screen)
    local s = table.remove(self.stack)
    if s and s.leave then s:leave() end
    screen.app, screen.ctx = self, self.ctx
    self.stack[#self.stack + 1] = screen
    if screen.enter then screen:enter() end
end

function App:button(name, rep, now)
    if name == "quit" then return self:quit() end
    local top = self:top()
    if top and top.button then top:button(name, rep, now) end
end

function App:release(name, now)
    local top = self:top()
    if top and top.release then top:release(name, now) end
end

function App:update(now)
    local top = self:top()
    if top and top.update then top:update(now) end
end

function App:draw()
    local top = self:top()
    if top and top.draw then top:draw() end
end

-- Avisos com prazo que as telas guardam em toast, level ou summary ({ untilT = ms }).
local TIMED = { "toast", "level", "summary" }

-- A tela do topo muda sozinha agora (lendo, animando, aviso na tela)? Sem isso, o laço principal só redesenha depois
-- de um botão, de uma troca de tela ou uma vez por segundo.
function App:busy(now)
    local top = self:top()
    if not top then return false end
    for _, k in ipairs(TIMED) do
        local v = top[k]
        if type(v) == "table" and v.untilT and now < v.untilT then return true end
    end
    return top.busy ~= nil and top:busy(now) == true
end

-- O sistema acordou: avisa todas as telas, do topo para a base.
function App:wake(info)
    for i = #self.stack, 1, -1 do
        local s = self.stack[i]
        if s.wake then s:wake(info) end
    end
end

-- Grava tudo sem fechar as telas (antes de suspender ou desligar): cada tela, a configuração e as estatísticas.
function App:saveAll()
    for i = #self.stack, 1, -1 do
        local s = self.stack[i]
        if s.persist then pcall(s.persist, s) end
    end
    local ctx = self.ctx
    if ctx.store and ctx.cfg then pcall(ctx.store.saveConfig, ctx.store, ctx.cfg) end
    if ctx.stats then pcall(ctx.stats.save, ctx.stats) end
end

-- Fecha todas as telas gravando o que houver: cada uma recebe leave(), do topo para a base.
function App:shutdown()
    if self.closed then return end
    self.closed = true
    for i = #self.stack, 1, -1 do
        local s = self.stack[i]
        if s.leave then pcall(s.leave, s) end
    end
    self.stack = {}
end

function App:quit()
    self:shutdown()
    love.event.quit()
end

return App
