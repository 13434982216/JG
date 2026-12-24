-- 临时验证：自动打完一整晚 8 单（覆盖 4 种酒 / 同单两杯 / 双酒种）
local FrontBBQ = require("Game.FrontBBQ")
local Player = require("Game.Player")
local Props = require("Game.FrontBBQProps")

local DRINK_DUR = { beer = 2.6, baijiu = 2.2, wine = 3.0, whiskey = 2.8 }
local KINDS = {
    wing = { t1 = 4.0, f0 = 0.45, t2 = 4.8, p0 = 0.42 },
    lamb = { t1 = 3.0, f0 = 0.55, t2 = 3.6, p0 = 0.60 },
    bun = { t1 = 2.2, f0 = 0.60, t2 = 2.4, p0 = 0.65 },
}

local function check(cond, msg) V.assert(cond == true, msg) end
local function step(n, px, pz)
    for _ = 1, n do FrontBBQ.Update(1 / 60, px, pz) end
end
local function tp(x, z, yaw, pitch)
    Player.Teleport(x, z, yaw or math.pi, pitch or -0.4)
end

local function findSlot(s, tid, stage)
    for i, sl in ipairs(s.slots) do
        if sl.state == "cooking" and sl.ticketId == tid and sl.stage == stage then
            return i, sl
        end
    end
    return nil, nil
end

local function deliver(t)
    local px, pz = Props.PASS_X[t.lane], -8.30
    tp(px, pz); step(2, px, pz)
    local s = FrontBBQ.GetState()
    if s.target and s.target.action == "carryTray" then FrontBBQ.Press() end
    local bx, bz = Props.BAY_X[t.lane], -8.30
    tp(bx, bz); step(2, bx, bz)
    s = FrontBBQ.GetState()
    if s.target and s.target.action == "placeBay" then FrontBBQ.Press() end
    step(1, bx, bz)
    s = FrontBBQ.GetState()
    if s.target and s.target.action == "ringBell" then FrontBBQ.Press() end
end

local function doSkewers(t)
    local rx, rz = Props.RAW_X[t.lane], -8.30
    tp(rx, rz); step(2, rx, rz)
    local s = FrontBBQ.GetState()
    if s.target and s.target.action == "take" then FrontBBQ.Press() end
    s = FrontBBQ.GetState()
    if s.handCount > 0 then
        local emptyIdx = nil
        for i, sl in ipairs(s.slots) do
            if sl.state == "empty" then emptyIdx = i; break end
        end
        if emptyIdx ~= nil then
            local gx = Props.SLOT_X[emptyIdx]
            tp(gx, -8.30, math.pi, -0.45); step(2, gx, -8.30)
            s = FrontBBQ.GetState()
            if s.target and s.target.action == "place" then FrontBBQ.Press() end
        end
    end
    for _ = 1, 12 do
        s = FrontBBQ.GetState()
        local i1, sl1 = findSlot(s, t.id, 1)
        local i2, sl2 = findSlot(s, t.id, 2)
        if i1 ~= nil then
            local kd = KINDS[sl1.kind]
            local needT = kd.f0 * kd.t1 + 0.05
            local gx = Props.SLOT_X[i1]
            tp(gx, -8.30, math.pi, -0.45)
            while true do
                s = FrontBBQ.GetState()
                i1, sl1 = findSlot(s, t.id, 1)
                if i1 == nil or sl1.t >= needT then break end
                step(1, gx, -8.30)
            end
            if i1 ~= nil then
                step(2, gx, -8.30)
                FrontBBQ.Press()
            end
        elseif i2 ~= nil then
            local kd = KINDS[sl2.kind]
            local needT = kd.p0 * kd.t2 + 0.05
            local gx = Props.SLOT_X[i2]
            tp(gx, -8.30, math.pi, -0.45)
            while true do
                s = FrontBBQ.GetState()
                i2, sl2 = findSlot(s, t.id, 2)
                if i2 == nil or sl2.t >= needT then break end
                step(1, gx, -8.30)
            end
            if i2 ~= nil then
                step(2, gx, -8.30)
                FrontBBQ.Press()
            end
        else
            break
        end
    end
end

V.atFrame(5, function()
    tp(0.0, -8.25, math.pi, -0.35)
    step(2, 0.0, -8.25)
    check(FrontBBQ.Press() == true, "开烤")

    local guard = 0
    while guard < 400 do
        guard = guard + 1
        local s = FrontBBQ.GetState()
        if s.mode == "summary" then break end
        if s.mode == "ending" then
            step(60, 0.0, -8.25)
        else
            -- 1) 先把所有可接的酒倒完
            for i = 1, 4 do
                s = FrontBBQ.GetState()
                local st = s.stations[i]
                if st.state == "idle" then
                    local x = Props.DRINK_X[i]
                    tp(x, -8.70, 0.0, -0.4)
                    step(2, x, -8.70)
                    s = FrontBBQ.GetState()
                    if s.target and s.target.kind == "drink" and s.target.action == "pourStart" then
                        check(FrontBBQ.Press() == true, "开始倒酒 " .. st.kind)
                        local frames = math.floor(DRINK_DUR[st.kind] * 0.75 * 60)
                        step(frames, x, -8.70)
                        s = FrontBBQ.GetState()
                        check(s.target.action == "pourStop", "倒酒中应为停手 " .. st.kind)
                        check(FrontBBQ.Press() == true, "绿区停手 " .. st.kind)
                    end
                end
            end
            -- 2) 处理当前三张单：做串 → 齐单 → 端盘按铃
            s = FrontBBQ.GetState()
            for l = 1, 3 do
                local t = s.active[l]
                if t ~= nil then
                    if t.complete and t.trayLoc == "pass" then
                        deliver(t)
                    elseif t.done < t.total then
                        doSkewers(t)
                    end
                end
            end
            s = FrontBBQ.GetState()
            for l = 1, 3 do
                local t = s.active[l]
                if t ~= nil and t.complete and t.trayLoc == "pass" then
                    deliver(t)
                end
            end
        end
        step(60, 0.0, -8.25)
    end

    local s = FrontBBQ.GetState()
    print(string.format("[fulltest] loops=%d mode=%s served=%d coins=%d perfectDrinks=%d normalDrinks=%d spilled=%d rep=%d",
        guard, s.mode, s.served, s.coins, s.perfectDrinks, s.normalDrinks, s.spilled, s.reputation))
    check(s.served == 8, "应完成 8 单，实际 " .. tostring(s.served))
    check(s.mode == "summary", "8 单后应进入结账单，实际 " .. tostring(s.mode))
    check(s.perfectDrinks == 12, "12 杯酒应全部完美，实际 " .. tostring(s.perfectDrinks))
    check(s.spilled == 0, "不应洒酒，实际 " .. tostring(s.spilled))
    check(s.reputation == 3, "应保持 3 颗口碑，实际 " .. tostring(s.reputation))
    check(s.coins >= 435, "营业额应至少 435，实际 " .. tostring(s.coins))
    check(s.burnt == 0, "不应烤焦，实际 " .. tostring(s.burnt))
end)
