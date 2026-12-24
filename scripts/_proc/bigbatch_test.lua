-- 临时验证：大份量整单批量烤（4 支 / 6 支一起上炉、翻面、起串）
local FrontBBQ = require("Game.FrontBBQ")
local Player = require("Game.Player")
local Props = require("Game.FrontBBQProps")

local function Dump(tag)
    local st = FrontBBQ.GetState()
    local parts = {}
    for l = 1, 3 do
        local t = st.active[l]
        if t ~= nil then
            parts[#parts + 1] = string.format("lane%d(id%d done=%d/%d complete=%s)", l, t.id, t.done, t.total, tostring(t.complete))
        end
    end
    local slots = {}
    for i = 1, #st.slots do
        local s = st.slots[i]
        if s.state ~= "empty" then
            slots[#slots + 1] = string.format("s%d(tid%s x%d st%d %s)", i, tostring(s.ticketId), s.count or 0, s.stage, s.state)
        end
    end
    print(string.format("[bigtest] %s hand=%d active=[%s] slots=[%s]", tag, st.handCount,
        table.concat(parts, "; "), table.concat(slots, " ")))
end

V.atFrame(3, function()
    Player.Teleport(0.0, -8.25, math.pi, -0.30)
end)
V.atFrame(8, function()
    print("[bigtest] start=" .. tostring(FrontBBQ.Press()))
end)

-- 01 号：羊肉串×4
V.atFrame(60, function()
    Player.Teleport(Props.RAW_X[1], -8.30, math.pi, -0.30)
end)
V.atFrame(64, function()
    print("[bigtest] take1=" .. tostring(FrontBBQ.Press()))
    Dump("after take1")
end)
V.atFrame(67, function()
    Player.Teleport(Props.SLOT_X[1], -8.30, math.pi, -0.30)
end)
V.atFrame(71, function()
    print("[bigtest] place1=" .. tostring(FrontBBQ.Press()))
    Dump("after place1")
end)
V.atFrame(175, function()
    print("[bigtest] flip1=" .. tostring(FrontBBQ.Press()))
    Dump("after flip1")
end)
V.atFrame(315, function()
    print("[bigtest] pull1=" .. tostring(FrontBBQ.Press()))
    Dump("after pull1")
end)

-- 02 号：羊肉串×4 + 馒头片×2
V.atFrame(330, function()
    Player.Teleport(Props.RAW_X[2], -8.30, math.pi, -0.30)
end)
V.atFrame(334, function()
    print("[bigtest] take2=" .. tostring(FrontBBQ.Press()))
    Dump("after take2")
end)
V.atFrame(337, function()
    Player.Teleport(Props.SLOT_X[1], -8.30, math.pi, -0.30)
end)
V.atFrame(341, function()
    print("[bigtest] place2=" .. tostring(FrontBBQ.Press()))
    Dump("after place2")
end)
V.atFrame(449, function()
    print("[bigtest] flip2=" .. tostring(FrontBBQ.Press()))
    Dump("after flip2")
end)
V.atFrame(584, function()
    print("[bigtest] pull2=" .. tostring(FrontBBQ.Press()))
    Dump("after pull2")
end)
