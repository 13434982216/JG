-- 开放式厨房（现代快餐）：玻璃隔断、两端可升降挡板门、点餐收银台、灶台、炸炉、厨师
local U = require("Game.Util")
local Decals = require("Game.Decals")
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local Kitchen = {}

local GLASS_X = 6.8

---@class StaffShutter
---@field panel Node
---@field base Vector3
---@field center Vector3
---@field current number

---@type StaffShutter[]
local shutters_ = {}

local SHUTTER_OPEN_Y = 2.02

--- 现代厨师模型（白 T + 黑围裙 + 黑帽）
---@return PropBuilderProp
local function BuildChefProp()
    local builder = PropBuilder.new()

    builder:Add("cloth", ChamferBoxGeometry(0.15, 0.72, 0.17, 0.01):Translate(-0.12, 0.36, 0))
    builder:Add("cloth", ChamferBoxGeometry(0.15, 0.72, 0.17, 0.01):Translate(0.12, 0.36, 0))
    builder:Add("white", ChamferBoxGeometry(0.48, 0.62, 0.28, 0.02):Translate(0, 1.05, 0))
    builder:Add("cloth", ChamferBoxGeometry(0.34, 0.52, 0.03, 0.01):Translate(0, 0.97, 0.155))
    builder:Add("skin", SphereGeometry(0.145, 16, 12):Translate(0, 1.52, 0))
    builder:Add("cloth", CylinderGeometry(0.15, 0.15, 0.1, 16):Translate(0, 1.65, 0))
    builder:Add("cloth", CylinderGeometry(0.115, 0.115, 0.06, 16):Translate(0, 1.72, 0))

    builder:Push(Vector3(-0.31, 1.28, 0.06), Quaternion(25, Vector3.RIGHT))
    builder:Add("white", ChamferBoxGeometry(0.12, 0.5, 0.12, 0.01):Translate(0, -0.25, 0))
    builder:Pop()

    builder:Push(Vector3(0.31, 1.28, 0.06), Quaternion(55, Vector3.RIGHT))
    builder:Add("white", ChamferBoxGeometry(0.12, 0.5, 0.12, 0.01):Translate(0, -0.25, 0))
    builder:Pop()

    return builder:Build()
end

--- 厨房两端的可升降挡板门
---@param root Node
---@param mats GameMaterials
---@param centerZ number 门洞中心
local function BuildShutter(root, mats, centerZ)
    local z0 = centerZ - 1.0
    local z1 = centerZ + 1.0

    U.Box(root, "DoorPostA" .. tostring(centerZ), Vector3(0.16, 3.1, 0.16), mats.blackMetal,
        Vector3(GLASS_X, 1.55, z0))
    U.Box(root, "DoorPostB" .. tostring(centerZ), Vector3(0.16, 3.1, 0.16), mats.blackMetal,
        Vector3(GLASS_X, 1.55, z1))
    U.Box(root, "DoorLintel" .. tostring(centerZ), Vector3(0.16, 0.18, 2.0), mats.blackMetal,
        Vector3(GLASS_X, 3.02, centerZ))
    U.Box(root, "DoorHeaderBox" .. tostring(centerZ), Vector3(0.38, 0.3, 2.0), mats.blackMetal,
        Vector3(GLASS_X, 2.3, centerZ))

    local panel = root:CreateChild("StaffShutter" .. tostring(centerZ))
    panel:AddTag("NoStaticMerge")
    panel.position = Vector3(GLASS_X, 0, centerZ)

    U.Box(panel, "ShutterBody", Vector3(0.06, 2.2, 1.86), mats.stainless, Vector3(0, 1.1, 0))
    for i = 0, 3 do
        U.Box(panel, "ShutterRib" .. i, Vector3(0.075, 0.06, 1.86), mats.darkSteel,
            Vector3(0, 0.35 + i * 0.5, 0))
    end

    shutters_[#shutters_ + 1] = {
        panel = panel,
        base = Vector3(GLASS_X, 0, centerZ),
        center = Vector3(GLASS_X, 0, centerZ),
        current = 0.0,
    }
end

--- 玻璃隔断、点餐窗口、两端挡板门
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildGlassWall(root, mats, atlas)
    -- 玻璃下的操作台（两端门洞处断开）
    U.Box(root, "KitchenBase", Vector3(0.9, 1.05, 12.0), mats.wallWhite, Vector3(7.25, 0.525, 0.0))
    U.Box(root, "KitchenBaseKick", Vector3(0.92, 0.14, 12.0), mats.blackMetal, Vector3(7.25, 0.07, 0.0))
    U.Box(root, "KitchenBaseTop", Vector3(1.0, 0.06, 12.1), mats.stainless, Vector3(7.25, 1.08, 0.0))

    -- 立柱（点餐/取餐区留出 4m 宽开口）
    for z = -6, 6, 2 do
        if z ~= 2 then
            U.Box(root, "KitchenPost" .. tostring(z), Vector3(0.12, 1.95, 0.12), mats.blackMetal,
                Vector3(GLASS_X + 0.02, 2.08, z))
        end
    end

    -- 顶部横梁
    U.Box(root, "KitchenTopRail", Vector3(0.16, 0.1, 16.2), mats.blackMetal,
        Vector3(GLASS_X + 0.02, 3.06, 0.0))

    -- 玻璃面板：z = 1、3 两格做点餐/取餐窗口，只保留上部玻璃
    for z = -5, 5, 2 do
        if z == 1 or z == 3 then
            U.Box(root, "KitchenGlass" .. tostring(z), Vector3(0.03, 0.6, 1.9), mats.glass,
                Vector3(GLASS_X + 0.02, 2.72, z), nil, false)
        else
            U.Box(root, "KitchenGlass" .. tostring(z), Vector3(0.03, 1.86, 1.9), mats.glass,
                Vector3(GLASS_X + 0.02, 2.08, z), nil, false)
        end
    end

    -- 点餐/取餐台：与厨房连成一体，向餐厅侧伸出
    U.Box(root, "ServiceCounter", Vector3(0.7, 1.05, 4.0), mats.wallWhite, Vector3(6.45, 0.525, 2.0))
    U.Box(root, "ServiceKick", Vector3(0.72, 0.14, 4.0), mats.blackMetal, Vector3(6.45, 0.07, 2.0))
    U.Box(root, "ServiceTop", Vector3(0.8, 0.06, 4.1), mats.woodLight, Vector3(6.45, 1.08, 2.0))
    U.Box(root, "ServiceStripe", Vector3(0.04, 0.06, 3.9), mats.accentYellow, Vector3(6.1, 0.48, 2.0))

    -- 取餐托盘位
    U.Box(root, "ServiceTray", Vector3(0.5, 0.03, 0.38), mats.porcelain, Vector3(6.42, 1.125, 0.7))

    -- 顾客侧刷卡机
    U.Box(root, "CardReader", Vector3(0.16, 0.12, 0.12), mats.blackMetal, Vector3(6.32, 1.17, 3.4))
    U.Box(root, "CardFace", Vector3(0.01, 0.08, 0.08), mats.whiteGlow, Vector3(6.235, 1.19, 3.4), nil, false)

    -- 员工侧收银机（面向餐厅）
    U.Box(root, "RegisterBase", Vector3(0.42, 0.12, 0.34), mats.blackMetal, Vector3(7.25, 1.17, 0.7))
    U.Box(root, "RegisterStand", Vector3(0.1, 0.28, 0.1), mats.blackMetal, Vector3(7.25, 1.36, 0.7))
    U.Box(root, "RegisterScreen", Vector3(0.06, 0.36, 0.5), mats.blackMetal, Vector3(7.25, 1.53, 0.7))
    U.Box(root, "RegisterFace", Vector3(0.01, 0.28, 0.42), mats.whiteGlow, Vector3(7.215, 1.53, 0.7), nil, false)

    -- 点餐台上方菜单灯箱
    U.Box(root, "ServiceMenuFrame", Vector3(0.1, 1.25, 2.2), mats.blackMetal, Vector3(6.72, 3.35, 2.0))
    Decals.Place(root, atlas, "menu", 1.08, Vector3(6.66, 3.35, 2.0), Vector3(-1, 0, 0))
    U.Box(root, "ServiceMenuHangerL", Vector3(0.02, 0.6, 0.02), mats.steelDark, Vector3(6.72, 3.9, 1.1))
    U.Box(root, "ServiceMenuHangerR", Vector3(0.02, 0.6, 0.02), mats.steelDark, Vector3(6.72, 3.9, 2.9))

    -- 取餐窗口标识
    Decals.Place(root, atlas, "service", 0.26, Vector3(6.75, 2.62, 2.0), Vector3(-1, 0, 0))

    -- 点餐窗口的票据夹
    U.Box(root, "TicketRail", Vector3(0.04, 0.04, 3.8), mats.darkSteel, Vector3(GLASS_X + 0.05, 2.36, 2.0))
    for i = 0, 3 do
        U.Box(root, "Ticket" .. i, Vector3(0.01, 0.24, 0.16), mats.whitePaint,
            Vector3(GLASS_X + 0.06, 2.2, 0.5 + i * 0.95))
    end

    -- 两端挡板门
    BuildShutter(root, mats, -7.0)
    BuildShutter(root, mats, 7.0)
end

--- 厨房设备
---@param root Node
---@param mats GameMaterials
local function BuildEquipment(root, mats)
    -- 后墙操作台
    U.Box(root, "BackCounter", Vector3(0.8, 0.9, 14.0), mats.stainless, Vector3(11.5, 0.45, 0))
    U.Box(root, "BackCounterTop", Vector3(0.9, 0.06, 14.1), mats.stainless, Vector3(11.5, 0.93, 0))

    -- 后墙不锈钢置物架
    local shelfYs = { 1.7, 2.25, 2.8 }
    for i, y in ipairs(shelfYs) do
        U.Box(root, "Shelf" .. i, Vector3(0.38, 0.05, 12.4), mats.stainless, Vector3(11.82, y, 0))
    end
    for i = 0, 11 do
        local z = -5.5 + i * 1.0
        local material = (i % 3 == 0) and mats.porcelain or mats.steelDark
        U.Box(root, "Jar" .. i, Vector3(0.18, 0.26, 0.18), material, Vector3(11.78, 2.38, z))
    end

    -- 冰箱
    U.Box(root, "Fridge", Vector3(0.85, 2.0, 1.4), mats.stainless, Vector3(11.5, 1.0, -6.7))
    U.Box(root, "FridgeDoor", Vector3(0.06, 1.84, 1.24), mats.steelDark, Vector3(11.06, 1.02, -6.7))
    U.Box(root, "FridgeHandle", Vector3(0.05, 0.7, 0.05), mats.blackMetal, Vector3(11.01, 1.05, -6.25))

    -- 抽油烟罩
    U.Box(root, "RangeHood", Vector3(1.3, 0.8, 11.0), mats.stainless, Vector3(7.35, 3.62, -1.0))
    U.Box(root, "RangeHoodRim", Vector3(1.5, 0.08, 11.4), mats.darkSteel, Vector3(7.35, 3.2, -1.0))

    -- 两口炒锅
    for _, z in ipairs({ -3.0, 3.0 }) do
        U.Box(root, "Burner" .. tostring(z), Vector3(0.4, 0.1, 0.4), mats.darkSteel, Vector3(7.25, 1.16, z))
        local wokNode = root:CreateChild("Wok" .. tostring(z))
        wokNode.position = Vector3(7.25, 1.28, z)
        local wokModel = wokNode:CreateComponent("StaticModel")
        wokModel.model = CylinderGeometry(0.36, 0.2, 0.18, 20):ToModel()
        wokModel.material = mats.darkSteel
        wokModel.castShadows = true
        U.Box(root, "WokHandle" .. tostring(z), Vector3(0.5, 0.04, 0.04), mats.clothDark,
            Vector3(7.68, 1.34, z))
        U.Box(root, "FireGlow" .. tostring(z), Vector3(0.5, 0.03, 0.5), mats.fireGlow,
            Vector3(7.25, 1.12, z), nil, false)
    end

    -- 炸炉
    U.Box(root, "Fryer", Vector3(0.7, 0.24, 0.66), mats.darkSteel, Vector3(7.25, 1.2, 5.5))
    for i = 0, 1 do
        local z = 5.28 + i * 0.44
        U.Box(root, "FryerBasket" .. i, Vector3(0.24, 0.26, 0.24), mats.stainless, Vector3(7.25, 1.42, z))
        U.Box(root, "FryerHandle" .. i, Vector3(0.05, 0.05, 0.42), mats.darkSteel, Vector3(7.4, 1.53, z))
    end

    -- 后柜台上的汤锅
    for _, z in ipairs({ -2.0, 2.0 }) do
        local pot = root:CreateChild("StockPot" .. tostring(z))
        pot.position = Vector3(11.5, 1.11, z)
        local potModel = pot:CreateComponent("StaticModel")
        potModel.model = CylinderGeometry(0.22, 0.22, 0.3, 16):ToModel()
        potModel.material = mats.stainless
        potModel.castShadows = true
    end

    -- 备餐岛台
    U.Box(root, "PrepTable", Vector3(0.9, 0.9, 2.6), mats.stainless, Vector3(10.35, 0.45, 5.5))
    U.Box(root, "CuttingBoard", Vector3(0.62, 0.05, 0.95), mats.woodLight, Vector3(10.35, 0.93, 5.5))
    U.Box(root, "VegGreen", Vector3(0.3, 0.12, 0.3), mats.foodGreen, Vector3(10.35, 1.02, 5.25))
    U.Box(root, "VegRed", Vector3(0.28, 0.12, 0.28), mats.foodRed, Vector3(10.35, 1.02, 5.75))

    -- 水槽
    U.Box(root, "Sink", Vector3(0.55, 0.08, 0.9), mats.clothDark, Vector3(11.5, 0.96, -2.0))
    U.Box(root, "Faucet", Vector3(0.06, 0.42, 0.06), mats.stainless, Vector3(11.5, 1.18, -2.45))

    -- 厨师
    local chefProp = BuildChefProp()
    local chefMaterials = {
        white = mats.whitePaint,
        cloth = mats.clothDark,
        skin = mats.skin,
    }
    for _, z in ipairs({ -3.0, 3.0 }) do
        local node = root:CreateChild("Chef" .. tostring(z))
        node.position = Vector3(8.35, 0, z)
        node.rotation = Quaternion(90, Vector3.UP)
        PropBuilder.Attach(node, chefProp, chefMaterials)
    end
end

--- 玩家靠近时升起挡板
---@param position Vector3
---@param dt number
function Kitchen.UpdateDoors(position, dt)
    for _, shutter in ipairs(shutters_) do
        local dx = position.x - shutter.center.x
        local dz = position.z - shutter.center.z
        local target = 0.0
        if dx * dx + dz * dz < 8.0 then
            target = SHUTTER_OPEN_Y
        end
        shutter.current = shutter.current + (target - shutter.current) * math.min(1.0, dt * 5.0)
        shutter.panel.position = Vector3(shutter.base.x, shutter.current, shutter.base.z)
    end
end

---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
function Kitchen.Build(root, mats, atlas)
    shutters_ = {}
    BuildGlassWall(root, mats, atlas)
    BuildEquipment(root, mats)
end

return Kitchen
