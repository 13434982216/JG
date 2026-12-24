-- 临时截图脚本：顾客吃完端空盘去餐盘回收台
local FrontBBQ = require("Game.FrontBBQ")
local Player = require("Game.Player")
local Props = require("Game.FrontBBQProps")

local function step(n, px, pz)
    for _ = 1, n do FrontBBQ.Update(1 / 60, px, pz) end
end

local function completeOrder1()
    Player.Teleport(0.0, -8.25, math.pi, -0.35)
    step(2, 0.0, -8.25)
    FrontBBQ.Press()
    step(60, 0.0, -8.25)
    local dx, dz = Props.DRINK_X[1], -8.70
    Player.Teleport(dx, dz, 0.0, -0.40)
    step(2, dx, dz)
    FrontBBQ.Press()
    step(95, dx, dz)
    FrontBBQ.Press()
    local rx, rz = Props.RAW_X[1], -8.30
    Player.Teleport(rx, rz, math.pi, -0.40)
    step(2, rx, rz)
    FrontBBQ.Press()
    local gx, gz = Props.SLOT_X[1], -8.30
    Player.Teleport(gx, gz, math.pi, -0.45)
    step(2, gx, gz)
    FrontBBQ.Press()
    step(115, gx, gz)
    FrontBBQ.Press()
    step(160, gx, gz)
    FrontBBQ.Press()
    local px1, pz1 = Props.PASS_X[1], -8.30
    Player.Teleport(px1, pz1, math.pi, -0.40)
    step(2, px1, pz1)
    FrontBBQ.Press()
    local bayx, bayz = Props.BAY_X[1], -8.30
    Player.Teleport(bayx, bayz, math.pi, -0.40)
    step(2, bayx, bayz)
    FrontBBQ.Press()
    step(1, bayx, bayz)
    FrontBBQ.Press()
    for _ = 1, 700 do
        step(1, bayx, bayz)
        local s = FrontBBQ.GetState()
        if s.served >= 1 and #s.diners > 0 then break end
    end
end

V.atFrame(55, function()
    completeOrder1()
    local bx, bz = Props.BAY_X[1], -8.30
    for _ = 1, 1200 do
        step(1, bx, bz)
        local s = FrontBBQ.GetState()
        if s.diners[1] ~= nil and s.diners[1].state == "eating" then break end
    end
    for _ = 1, 1100 do
        step(1, bx, bz)
        local s = FrontBBQ.GetState()
        local d = s.diners[1]
        if d == nil or d.state == "toReturn" then break end
    end
    for _ = 1, 900 do
        step(1, bx, bz)
        local s = FrontBBQ.GetState()
        local d = s.diners[1]
        if d == nil or d.z > 0.85 then break end
    end
    local s = FrontBBQ.GetState()
    local d = s.diners[1]
    print(string.format("[shot] return diner=%s state=%s x=%.2f z=%.2f",
        tostring(d ~= nil), tostring(d and d.state), d and d.x or -1, d and d.z or -1))
    Player.Teleport(-0.15, 0.10, math.atan2(-1.70, -2.00), -0.12)
end)

V.atFrame(56, function()
    local img = Image()
    if graphics:TakeScreenShot(img) then
        img:SavePNG("/workspace/screenshots/customer_return_tray_v1.png")
        print("[shot] saved customer_return_tray_v1")
    end
end)
