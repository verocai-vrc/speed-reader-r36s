function love.conf(t)
    t.identity = "leitor-rsvp"
    t.version = "11.4"
    t.console = false
    t.window.title = "Leitor RSVP"
    t.window.width = 640
    t.window.height = 480
    t.window.vsync = 1
    t.window.resizable = false
    t.modules.audio = false
    t.modules.sound = false
    t.modules.physics = false
    t.modules.video = false
    t.modules.touch = false
end
