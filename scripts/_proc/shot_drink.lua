-- 临时截图脚本：酒水台 + 倒酒火候条（用 TakeScreenShot 手动落盘）
local FrontBBQ = require("Game.FrontBBQ")
local Player = require("Game.Player")
local Props = require("Game.FrontBBQProps")

local function step(n, px, pz)
    for _ = 1, n do FrontBBQ.Update(1 / 60, px, pz) end
end

V.atFrame(55, function()
    Player.Teleport(0.0, -8.25, math.pi, -0.35)
    step(2, 0.0, -8.25)
    FrontBBQ.Press()
    step(60, 0.0, -8.25)
    local x, z = Props.DRINK_X[1], -8.70
    Player.Teleport(x, z, 0.0, -0.52)
    step(2, x, z)
    FrontBBQ.Press()
    step(20, x, z)
    Player.Teleport(x, z, 0.0, -0.52)
    FrontBBQ.Update(1 / 60, x, z)
end)

V.atFrame(56, function()
    local img = Image()
    if graphics:TakeScreenShot(img) then
        img:SavePNG("/workspace/screenshots/drink_station_v3.png")
        print("[shot] saved drink_station_v3")
    else
        print("[shot] TakeScreenShot failed")
    end
end)
