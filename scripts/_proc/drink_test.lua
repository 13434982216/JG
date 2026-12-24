-- 临时验证：酒水系统（4 种酒）+ 顾客端餐盘回座 / 端空盘回收
local FrontBBQ = require("Game.FrontBBQ")
local Player = require("Game.Player")
local Props = require("Game.FrontBBQProps")

local function check(cond, msg)
    V.assert(cond == true, msg)
end

local function near(a, b, tol, msg)
    V.assertNear(a, b, tol or 0.02, msg)
end

local function tp(x, z)
    Player.Teleport(x, z, math.pi, -0.35)
end

local function step(n, px, pz)
    for _ = 1, n do
        FrontBBQ.Update(1 / 60, px, pz)
    end
end

V.atFrame(5, function()
    -- ===== 开局 =====
    tp(0.0, -8.25)
    step(2, 0.0, -8.25)
    local s = FrontBBQ.GetState()
    check(s.mode == "idle", "初始应为 idle")
    check(s.target ~= nil and s.target.kind == "start", "开局光圈应选中 start")
    check(FrontBBQ.Press() == true, "按开烤应成功")
    s = FrontBBQ.GetState()
    check(s.mode == "playing", "开烤后进入 playing")

    -- 0.8s 后出第 1 单：羊肉串×4 + 扎啤×1
    step(60, 0.0, -8.25)
    s = FrontBBQ.GetState()
    local a1 = s.active[1]
    check(a1 ~= nil and a1.id == 1, "第 1 单应在 A 车道")
    check(a1.drinkTotal == 1 and a1.needDrinks.beer == 1, "第 1 单应含扎啤×1")
    check(a1.total == 4, "第 1 单应有 4 支串")
    check(a1.complete == false, "未做酒未烤串时不应齐单")

    -- ===== 扎啤位：接酒 → 提前停手无效 → 绿区完美出酒 =====
    local dx, dz = Props.DRINK_X[1], -8.70
    tp(dx, dz)
    step(2, dx, dz)
    s = FrontBBQ.GetState()
    check(s.target ~= nil and s.target.kind == "drink" and s.target.index == 1, "北半侧应选中扎啤位")
    check(s.target.action == "pourStart" and s.target.enabled == true, "扎啤位应可接酒")
    check(FrontBBQ.Press() == true, "开始倒扎啤应成功")
    s = FrontBBQ.GetState()
    check(s.stations[1].state == "pouring" and s.stations[1].ticketId == 1, "扎啤位进入 pouring")

    step(30, dx, dz) -- 0.5s < 0.60×2.6=1.56s
    s = FrontBBQ.GetState()
    check(s.target.action == "pourStop", "倒酒中按钮应为停手")
    check(FrontBBQ.Press() == false, "未到绿区停手应无效")
    s = FrontBBQ.GetState()
    check(s.stations[1].state == "pouring", "提前停手后应继续倒酒")
    check(s.active[1].drinkDone == 0, "提前停手不应出酒")

    step(65, dx, dz) -- 累计 95 帧 ≈1.58s，落在 [1.56, 2.34]
    s = FrontBBQ.GetState()
    check(s.stations[1].t >= 2.6 * 0.60 and s.stations[1].t <= 2.6 * 0.90, "倒酒进度应在绿区")
    check(FrontBBQ.Press() == true, "绿区停手应成功")
    s = FrontBBQ.GetState()
    check(s.stations[1].state == "idle", "出酒后酒水台应空闲")
    check(s.active[1].drinkDone == 1 and s.active[1].perfectDrinks == 1, "第 1 单扎啤应完美出酒")
    check(s.active[1].trayLoc == "pass", "酒应上装盘位")
    check(s.active[1].complete == false, "只有酒没有串时不应齐单")

    -- ===== 第 2 单（约 4.8s 出票）扎啤：超时洒酒 =====
    step(180, dx, dz)
    s = FrontBBQ.GetState()
    local a2 = s.active[2]
    check(a2 ~= nil and a2.id == 2 and a2.needDrinks.beer == 1, "第 2 单应已出票且要扎啤")
    check(s.target.action == "pourStart", "第 2 单扎啤应可接")
    check(FrontBBQ.Press() == true, "开始第 2 杯扎啤")
    step(240, dx, dz) -- 4s > 2.6+1.0
    s = FrontBBQ.GetState()
    check(s.stations[1].state == "spilled", "超过宽限应洒酒")
    check(s.spilled == 1, "洒酒计数应为 1")
    check(s.active[2].drinkDone == 0, "洒酒不应计入订单")
    step(60, dx, dz) -- 1s 清理
    s = FrontBBQ.GetState()
    check(s.stations[1].state == "idle", "洒酒清理后应回到 idle")

    -- ===== 第 3 单（约 8.8s 出票）白酒：另一酒水位 + 不同时长 =====
    local bx2 = Props.DRINK_X[2]
    tp(bx2, -8.70)
    step(2, bx2, -8.70)
    s = FrontBBQ.GetState()
    check(s.active[3] ~= nil and s.active[3].id == 3 and s.active[3].needDrinks.baijiu == 1, "第 3 单要白酒")
    check(s.target ~= nil and s.target.kind == "drink" and s.target.index == 2, "应选中白酒位")
    check(s.target.action == "pourStart", "白酒位应可接酒")
    check(FrontBBQ.Press() == true, "开始倒白酒")
    step(100, bx2, -8.70) -- 1.67s，落在白酒绿区 [1.364, 2.024]
    s = FrontBBQ.GetState()
    check(s.stations[2].state == "pouring" and s.stations[2].t >= 2.2 * 0.62 and s.stations[2].t <= 2.2 * 0.92,
        "白酒进度应在绿区")
    check(FrontBBQ.Press() == true, "白酒绿区停手应成功")
    s = FrontBBQ.GetState()
    check(s.active[3].drinkDone == 1 and s.active[3].perfectDrinks == 1, "第 3 单白酒应完美出酒")

    -- ===== 第 1 单烤串：取串 → 上炉 → 翻面 → 起串 → 齐单 =====
    local rx, rz = Props.RAW_X[1], -8.30
    tp(rx, rz)
    step(2, rx, rz)
    s = FrontBBQ.GetState()
    check(s.target.kind == "box" and s.target.action == "take", "南半侧应选中 A 生串盒")
    check(FrontBBQ.Press() == true, "取串应成功")
    s = FrontBBQ.GetState()
    check(s.handCount == 4, "应手持 4 支")

    local gx, gz = Props.SLOT_X[1], -8.30
    tp(gx, gz)
    step(2, gx, gz)
    s = FrontBBQ.GetState()
    check(s.target.kind == "slot" and s.target.action == "place", "应选中空炉位")
    check(FrontBBQ.Press() == true, "上炉应成功")
    step(115, gx, gz) -- 1.9s，羊肉翻面绿区 1.65~2.55s
    s = FrontBBQ.GetState()
    check(s.target.action == "flip", "炉位按钮应为翻面")
    check(FrontBBQ.Press() == true, "翻面应成功")
    step(160, gx, gz) -- 2.67s，第二面金区 2.16~3.42s
    s = FrontBBQ.GetState()
    check(s.target.action == "pull", "炉位按钮应为起串")
    check(FrontBBQ.Press() == true, "起串应成功")
    s = FrontBBQ.GetState()
    check(s.active[1].complete == true, "串+酒都完成后应齐单")
    check(s.active[1].trayLoc == "pass", "餐盘应在装盘位")

    -- ===== 端盘 → A 口 → 按铃 → 顾客自取并端盘回座 =====
    local px1, pz1 = Props.PASS_X[1], -8.30
    tp(px1, pz1)
    step(2, px1, pz1)
    s = FrontBBQ.GetState()
    check(s.target.kind == "pass" and s.target.action == "carryTray", "应可端盘")
    check(FrontBBQ.Press() == true, "端盘应成功")
    local bayx, bayz = Props.BAY_X[1], -8.30
    tp(bayx, bayz)
    step(2, bayx, bayz)
    s = FrontBBQ.GetState()
    check(s.target.kind == "bay" and s.target.action == "placeBay", "应可放入 A 口")
    check(FrontBBQ.Press() == true, "放入 A 口应成功")
    s = FrontBBQ.GetState()
    check(s.bayTray[1] == 1, "A 口应有 01 号餐盘")
    step(1, bayx, bayz) -- 刷新目标
    s = FrontBBQ.GetState()
    check(s.target.action == "ringBell", "应可按铃，实际 " .. tostring(s.target.action))
    check(FrontBBQ.Press() == true, "按铃应成功")

    step(480, bayx, bayz) -- 最多 8s
    s = FrontBBQ.GetState()
    check(s.served == 1, "01 号应已取餐 served=" .. tostring(s.served))
    check(#s.diners == 1 and s.diners[1].state == "toSeat", "顾客应端盘回座")
    local d = s.diners[1]
    check(d.trayX ~= nil, "走路途中餐盘应可见")
    check(d.trayDrinks ~= nil and d.trayDrinks[1] == "beer", "餐盘上应带扎啤")
    local dist = math.sqrt((d.trayX - d.x) ^ 2 + (d.trayZ - d.z) ^ 2)
    near(dist, 0.30, 0.06, "餐盘应端在身前")
    near(d.trayY, d.y + 0.92, 0.08, "餐盘应在双手高度")

    step(480, bayx, bayz) -- 到座坐下
    s = FrontBBQ.GetState()
    d = s.diners[1]
    check(d ~= nil and d.state == "eating", "顾客应到座开始吃 state=" .. tostring(d and d.state))
    check(d.trayY ~= nil, "坐下后餐盘应放桌上/吧台")

    step(960, bayx, bayz) -- 16s：吃完起身
    s = FrontBBQ.GetState()
    d = s.diners[1]
    check(d ~= nil and (d.state == "standup" or d.state == "toReturn"),
        "吃完应起身准备端盘 state=" .. tostring(d and d.state))
    step(120, bayx, bayz) -- 2s 后应在端盘去回收台
    s = FrontBBQ.GetState()
    d = s.diners[1]
    check(d ~= nil and d.state == "toReturn", "顾客应端空盘走向回收台 state=" .. tostring(d and d.state))
    check(d.trayX ~= nil, "回收途中空盘应可见")
    near(d.trayY, d.y + 0.92, 0.08, "空盘应在双手高度")

    step(900, bayx, bayz) -- 到回收台叠盘后离店
    s = FrontBBQ.GetState()
    check(#s.diners == 0, "顾客放好餐盘后应离店")
    check(s.coins == 44, "第 1 单收入应为 44（底价 32 + 小费 10 + 快速 2），实际 " .. tostring(s.coins))
    print(string.format("[drinktest] 通过：coins=%d perfectDrinks=%d spilled=%d served=%d",
        s.coins, s.perfectDrinks, s.spilled, s.served))
end)
