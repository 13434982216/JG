local FrontBBQ = require("Game.FrontBBQ")
local Player = require("Game.Player")
local Props = require("Game.FrontBBQProps")

local function Dump(tag)
    local st = FrontBBQ.GetState()
    local ds = {}
    for _, d in ipairs(st.diners or {}) do
        ds[#ds + 1] = string.format("id%d %s eatT=%.1f (%.2f,%.2f)", d.id, d.state, d.eatT, d.x, d.z)
    end
    local act = {}
    for l = 1, 3 do
        local t = st.active[l]
        if t ~= nil then act[#act + 1] = string.format("lane%d id%d %s done=%d/%d", l, t.id, t.custState, t.done, t.total) end
    end
    print(string.format("[dinertest] %s served=%d active=[%s] diners=[%s]", tag, st.served, table.concat(act, "; "), table.concat(ds, "; ")))
end

V.atFrame(3, function() Player.Teleport(0.0, -8.25, math.pi, -0.30) end)
V.atFrame(8, function() print("[dinertest] start=" .. tostring(FrontBBQ.Press())) end)
V.atFrame(60, function() Player.Teleport(Props.RAW_X[1], -8.30, math.pi, -0.30) end)
V.atFrame(64, function() print("[dinertest] take=" .. tostring(FrontBBQ.Press())) end)
V.atFrame(67, function() Player.Teleport(Props.SLOT_X[1], -8.30, math.pi, -0.30) end)
V.atFrame(71, function() print("[dinertest] place=" .. tostring(FrontBBQ.Press())) end)
V.atFrame(175, function() print("[dinertest] flip=" .. tostring(FrontBBQ.Press())) end)
V.atFrame(315, function() print("[dinertest] pull=" .. tostring(FrontBBQ.Press())) end)
V.atFrame(322, function() Player.Teleport(Props.PASS_X[1], -8.30, math.pi, -0.30) end)
V.atFrame(326, function() print("[dinertest] carry=" .. tostring(FrontBBQ.Press())) end)
V.atFrame(330, function() Player.Teleport(Props.BAY_X[1], -8.30, math.pi, -0.30) end)
V.atFrame(334, function() print("[dinertest] placeBay=" .. tostring(FrontBBQ.Press())) end)
V.atFrame(338, function() print("[dinertest] ringBell=" .. tostring(FrontBBQ.Press())) Dump("after ring") end)
V.atFrame(900, function() Dump("f900") end)
V.atFrame(1400, function() Dump("f1400") end)
V.atFrame(2000, function() Dump("f2000") end)
V.atFrame(2500, function() Dump("f2500") end)
V.atFrame(2900, function() Dump("f2900") end)
