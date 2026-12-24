-- 临时验证脚本：开烤并让第一位顾客走起来，配合截图检查走路动画
local FrontBBQ = require("Game.FrontBBQ")
local Player = require("Game.Player")

V.atFrame(3, function()
    Player.Teleport(0.0, -8.25, math.pi, -0.30)
end)

V.atFrame(8, function()
    local ok = FrontBBQ.Press()
    local st = FrontBBQ.GetState()
    print(string.format("[walktest] start press=%s mode=%s", tostring(ok), tostring(st.mode)))
end)

V.atFrame(12, function()
    -- 站到顾客走道正前方，朝 -Z 看
    Player.Teleport(-1.2, -2.4, 0.0, -0.12)
end)

for _, f in ipairs({ 260, 280, 300, 320, 340, 360, 400 }) do
    V.atFrame(f, function()
        local st = FrontBBQ.GetState()
        local parts = {}
        for l = 1, 3 do
            local t = st.active[l]
            if t ~= nil then
                parts[#parts + 1] = string.format("lane%d id=%d cust=%s", l, t.id, t.custState)
            end
        end
        print(string.format("[walktest] frame=%d mode=%s active=%s", f, tostring(st.mode), table.concat(parts, "; ")))
    end)
end
