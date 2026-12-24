-- 临时截图脚本：顾客双手端餐盘（串 + 酒）回座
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
    -- 扎啤
    local dx, dz = Props.DRINK_X[1], -8.70
    Player.Teleport(dx, dz, 0.0, -0.40)
    step(2, dx, dz)
    FrontBBQ.Press()
    step(95, dx, dz)
    FrontBBQ.Press()
    -- 烤串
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
    -- 端盘 → A 口 → 按铃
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
    -- 等顾客取餐并生成 diner
    for _ = 1, 700 do
        step(1, bayx, bayz)
        local s = FrontBBQ.GetState()
        if s.served >= 1 and #s.diners > 0 then break end
    end
end

V.atFrame(55, function()
    completeOrder1()
    local s = FrontBBQ.GetState()
    print("[shot] after pickup diners=" .. #s.diners .. " state=" .. tostring(s.diners[1] and s.diners[1].state))
    local bx, bz = Props.BAY_X[1], -8.30
    step(110, bx, bz) -- 端盘走到中央过道
    s = FrontBBQ.GetState()
    local d = s.diners[1]
    print(string.format("[shot] diner state=%s x=%.2f z=%.2f tray=(%.2f,%.2f,%.2f)",
        tostring(d.state), d.x, d.z, d.trayX or -1, d.trayY or -1, d.trayZ or -1))
    local camX, camZ = d.x - 1.5, d.z + 2.9
    local tx, tz = d.x, d.z
    local yaw = math.atan2(-(tx - camX), -(tz - camZ))
    Player.Teleport(camX, camZ, yaw, -0.17)
end)

V.atFrame(56, function()
    local img = Image()
    if graphics:TakeScreenShot(img) then
        img:SavePNG("/workspace/screenshots/customer_carry_tray_v1.png")
        print("[shot] saved customer_carry_tray_v1")
    end
end)
