-- 临时验证：下一步指引箭头目标
local FrontBBQ = require("Game.FrontBBQ")
local Player = require("Game.Player")
local Props = require("Game.FrontBBQProps")

local function check(cond, msg) V.assert(cond == true, msg) end
local function step(n, px, pz)
    for _ = 1, n do Player.Update(1 / 60); FrontBBQ.Update(1 / 60, px, pz) end
end
local function guide()
    local s = FrontBBQ.GetState()
    return s.guide.kind, s.guide.index
end

V.atFrame(5, function()
    Player.Teleport(0.0, -8.25, math.pi, -0.35)
    step(2, 0.0, -8.25)
    check(FrontBBQ.Press() == true, "开烤")
    step(60, 0.0, -8.25)

    local gk, gi = guide()
    check(gk == "drink" and gi == 1, "新单下一步应去酒水台接扎啤，实际 " .. tostring(gk) .. ":" .. tostring(gi))

    -- 去接酒
    local dx = Props.DRINK_X[1]
    Player.Teleport(dx, -8.30, math.pi, -0.35)
    step(2, dx, -8.30)
    check(FrontBBQ.Press() == true, "接酒")
    step(95, dx, -8.30)
    gk, gi = guide()
    check(gk == "drink" and gi == 1, "倒酒中箭头应指向酒水台停手，实际 " .. tostring(gk) .. ":" .. tostring(gi))
    check(FrontBBQ.Press() == true, "停手")
    step(2, dx, -8.30)
    gk, gi = guide()
    check(gk == "box" and gi == 1, "酒好了下一步应去 A 生串盒，实际 " .. tostring(gk) .. ":" .. tostring(gi))

    -- 取串
    local rx = Props.RAW_X[1]
    Player.Teleport(rx, -8.30, math.pi, -0.35)
    step(2, rx, -8.30)
    check(FrontBBQ.Press() == true, "取串")
    step(2, rx, -8.30)
    gk, gi = guide()
    check(gk == "slot", "取串后箭头应指向空炉位上炉，实际 " .. tostring(gk) .. ":" .. tostring(gi))

    -- 上炉
    local gx = Props.SLOT_X[1]
    Player.Teleport(gx, -8.30, math.pi, -0.45)
    step(2, gx, -8.30)
    check(FrontBBQ.Press() == true, "上炉")
    step(5, gx, -8.30)
    gk, gi = guide()
    check(gk == "slot" and gi == 1, "上炉后箭头应指向炉位等待翻面，实际 " .. tostring(gk) .. ":" .. tostring(gi))

    -- 翻面
    step(110, gx, -8.30)
    gk, gi = guide()
    check(gk == "slot" and gi == 1, "到窗口箭头应指向炉位翻面")
    check(FrontBBQ.Press() == true, "翻面")
    step(160, gx, -8.30)
    gk, gi = guide()
    check(gk == "slot" and gi == 1, "第二面箭头应指向炉位起串")
    check(FrontBBQ.Press() == true, "起串")
    step(2, gx, -8.30)
    gk, gi = guide()
    check(gk == "pass" and gi == 1, "齐单后箭头应指向装盘位端盘，实际 " .. tostring(gk) .. ":" .. tostring(gi))

    -- 端盘 → 放入 A 口 → 按铃
    local px1 = Props.PASS_X[1]
    Player.Teleport(px1, -8.30, math.pi, -0.4)
    step(2, px1, -8.30)
    check(FrontBBQ.Press() == true, "端盘")
    step(2, px1, -8.30)
    gk, gi = guide()
    check(gk == "bay" and gi == 1, "端盘后箭头应指向 A 口，实际 " .. tostring(gk) .. ":" .. tostring(gi))
    local bx = Props.BAY_X[1]
    Player.Teleport(bx, -8.30, math.pi, -0.4)
    step(2, bx, -8.30)
    check(FrontBBQ.Press() == true, "放入 A 口")
    step(2, bx, -8.30)
    gk, gi = guide()
    check(gk == "bay" and gi == 1, "放入 A 口后箭头应指向 A 口按铃，实际 " .. tostring(gk) .. ":" .. tostring(gi))
    check(FrontBBQ.Press() == true, "按铃")
    step(2, bx, -8.30)
    gk, gi = guide()
    check(not (gk == "bay" and gi == 1), "按铃后箭头应切到下一单，实际 " .. tostring(gk) .. ":" .. tostring(gi))
    print("[guidetest] 通过：下一步箭头 " .. tostring(gk) .. ":" .. tostring(gi))
end)
