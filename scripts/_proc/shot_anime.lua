-- 临时截图：动漫画风 HUD
local FrontBBQ = require("Game.FrontBBQ")
local Player = require("Game.Player")
local Props = require("Game.FrontBBQProps")

local function step(n, px, pz)
    for _ = 1, n do Player.Update(1 / 60); FrontBBQ.Update(1 / 60, px, pz) end
end

V.atFrame(55, function()
    Player.Teleport(0.0, -8.25, math.pi, -0.35)
    step(2, 0.0, -8.25)
    FrontBBQ.Press()
    step(300, 0.0, -8.25)
    local x, z = Props.DRINK_X[1], -8.30
    Player.Teleport(x, z, math.pi, -0.35)
    step(2, x, z)
    FrontBBQ.Press()
    step(20, x, z)
    Player.Teleport(x, z, math.pi, -0.30)
    FrontBBQ.Update(1 / 60, x, z)
end)

V.atFrame(56, function()
    local img = Image()
    if graphics:TakeScreenShot(img) then
        img:SavePNG("/workspace/screenshots/anime_ui_v1.png")
        print("[shot] saved anime_ui_v1")
    end
end)
