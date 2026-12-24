-- 临时截图脚本：酒水台 + 倒酒火候条
local FrontBBQ = require("Game.FrontBBQ")
local Player = require("Game.Player")
local Props = require("Game.FrontBBQProps")

local function step(n, px, pz)
    for _ = 1, n do FrontBBQ.Update(1 / 60, px, pz) end
end

V.atFrame(55, function()
    Player.Teleport(0.0, -8.25, math.pi, -0.35)
    step(2, 0.0, -8.25)
    print("[shot] start press=" .. tostring(FrontBBQ.Press()))
    step(60, 0.0, -8.25)
    local x, z = Props.DRINK_X[1], -8.70
    Player.Teleport(x, z, 0.0, -0.40)
    step(2, x, z)
    local s = FrontBBQ.GetState()
    print("[shot] target=" .. tostring(s.target and s.target.kind) .. "/" .. tostring(s.target and s.target.action)
        .. " mode=" .. tostring(s.mode) .. " active1=" .. tostring(s.active[1] ~= nil))
    print("[shot] pour start=" .. tostring(FrontBBQ.Press()))
    step(15, x, z)
    s = FrontBBQ.GetState()
    print("[shot] after step station=" .. tostring(s.stations[1].state) .. " t=" .. string.format("%.2f", s.stations[1].t)
        .. " active1=" .. tostring(s.active[1] ~= nil))
    Player.Teleport(x, z, 0.0, -0.40)
end)
