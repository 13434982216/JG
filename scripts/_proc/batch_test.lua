-- 临时验证：整单批量取串/上炉/翻面/起串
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
    for i = 1, 6 do
        local s = st.slots[i]
        if s.state ~= "empty" then
            slots[#slots + 1] = string.format("s%d(tid%s st%d %s)", i, tostring(s.ticketId), s.stage, s.state)
        end
    end
    print(string.format("[batchtest] %s hand=%d active=[%s] slots=[%s]", tag, st.handCount,
        table.concat(parts, "; "), table.concat(slots, " ")))
end

V.atFrame(3, function()
    Player.Teleport(0.0, -8.25, math.pi, -0.30)
end)

V.atFrame(8, function()
    print("[batchtest] start=" .. tostring(FrontBBQ.Press()))
end)

V.atFrame(330, function()
    Dump("before take")
    Player.Teleport(Props.RAW_X[2], -8.30, math.pi, -0.30)
end)

V.atFrame(334, function()
    print("[batchtest] take press=" .. tostring(FrontBBQ.Press()))
    Dump("after take")
end)

V.atFrame(337, function()
    Player.Teleport(Props.SLOT_X[1], -8.30, math.pi, -0.30)
end)

V.atFrame(341, function()
    print("[batchtest] place press=" .. tostring(FrontBBQ.Press()))
    Dump("after place")
end)

V.atFrame(445, function()
    print("[batchtest] flip press=" .. tostring(FrontBBQ.Press()))
    Dump("after flip")
end)

V.atFrame(595, function()
    print("[batchtest] pull press=" .. tostring(FrontBBQ.Press()))
    Dump("after pull")
end)
