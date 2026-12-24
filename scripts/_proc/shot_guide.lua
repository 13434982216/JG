-- 临时截图：下一步指引箭头（指向酒水台）
local FrontBBQ = require("Game.FrontBBQ")
local Player = require("Game.Player")

local function step(n, px, pz)
    for _ = 1, n do Player.Update(1 / 60); FrontBBQ.Update(1 / 60, px, pz) end
end

V.atFrame(55, function()
    Player.Teleport(0.0, -8.25, math.pi, -0.35)
    step(2, 0.0, -8.25)
    FrontBBQ.Press()
    step(70, 0.0, -8.25)
    local px, pz = -1.6, -8.30
    Player.Teleport(px, pz, 2.0, -0.22)
    step(20, px, pz)
end)

V.atFrame(56, function()
    local img = Image()
    if graphics:TakeScreenShot(img) then
        img:SavePNG("/workspace/screenshots/guide_next_arrow_v1.png")
        print("[shot] saved guide_next_arrow_v1")
    end
end)
