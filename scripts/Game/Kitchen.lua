-- 开放式厨房（现代快餐）：玻璃隔断、两端可升降挡板门、点餐收银台、前台快餐槽、后墙灶台与炸炉
local U = require("Game.Util")
local Decals = require("Game.Decals")

local Kitchen = {}

local GLASS_X = 6.0
local BASE_X = GLASS_X + 0.45
local SERVICE_X = GLASS_X - 0.35
local BACK_X = 11.5

-- 收银台面上一排餐盘槽（横向：z 方向更长），槽口与台面齐平，槽体下沉
local SLOT_COUNT = 4
local SLOT_HOLE_W = 0.55 -- 沿 x（进深）
local SLOT_HOLE_D = 0.62 -- 沿 z（左右横向）
local SLOT_PITCH = 0.72
local SLOT_FIRST_CZ = 1.3
local SLOT_BOTTOM_Y = 0.82 -- 槽底上表面高度（台面为 1.11，约下沉 29cm）
local SLOT_WALL_T = 0.02

---@class TrayHole
---@field cz number
---@field z0 number
---@field z1 number

---@type TrayHole[]
local SLOT_HOLES = {}
for i = 1, SLOT_COUNT do
    local cz = SLOT_FIRST_CZ + (i - 1) * SLOT_PITCH
    SLOT_HOLES[i] = { cz = cz, z0 = cz - SLOT_HOLE_D / 2, z1 = cz + SLOT_HOLE_D / 2 }
end

--- 生成一条长台面，并在每个餐盘槽位置留出矩形洞口
---@param root Node
---@param name string
---@param x0 number
---@param x1 number
---@param z0 number
---@param z1 number
---@param y number
---@param h number
---@param material Material
---@param holeX0 number
---@param holeX1 number
local function BuildSlabWithHoles(root, name, x0, x1, z0, z1, y, h, material, holeX0, holeX1)
    -- 前后两条通长
    U.Box(root, name .. "Front", Vector3(holeX0 - x0, h, z1 - z0), material,
        Vector3((x0 + holeX0) / 2, y, (z0 + z1) / 2))
    U.Box(root, name .. "Back", Vector3(x1 - holeX1, h, z1 - z0), material,
        Vector3((holeX1 + x1) / 2, y, (z0 + z1) / 2))
    -- 洞口之间及两端补齐
    local cursor = z0
    for i = 1, #SLOT_HOLES + 1 do
        local hole = SLOT_HOLES[i]
        local segEnd = z1
        if hole ~= nil then
            segEnd = hole.z0
        end
        if segEnd - cursor > 0.001 then
            U.Box(root, name .. "Gap" .. i, Vector3(holeX1 - holeX0, h, segEnd - cursor), material,
                Vector3((holeX0 + holeX1) / 2, y, (cursor + segEnd) / 2))
        end
        if hole ~= nil then
            cursor = hole.z1
        end
    end
end

---@class SwingFlap
---@field node Node
---@field center Vector3
---@field openYaw number
---@field current number
---@field side number
---@field active boolean

---@type SwingFlap[]
local flaps_ = {}

--- 厨房两端的酒吧式摆动小挡板（对开两扇，腰高）
---@param root Node
---@param mats GameMaterials
---@param centerZ number 门洞中心
local function BuildSwingFlap(root, mats, centerZ)
    local z0 = centerZ - 1.0
    local z1 = centerZ + 1.0

    -- 门框
    U.Box(root, "DoorPostA" .. tostring(centerZ), Vector3(0.16, 3.1, 0.16), mats.blackMetal,
        Vector3(GLASS_X, 1.55, z0))
    U.Box(root, "DoorPostB" .. tostring(centerZ), Vector3(0.16, 3.1, 0.16), mats.blackMetal,
        Vector3(GLASS_X, 1.55, z1))
    U.Box(root, "DoorLintel" .. tostring(centerZ), Vector3(0.16, 0.18, 2.0), mats.blackMetal,
        Vector3(GLASS_X, 3.02, centerZ))

    -- 左扇：铰链在 z0，向 +Z 伸出
    local leftHinge = root:CreateChild("FlapLeft" .. tostring(centerZ))
    leftHinge:AddTag("NoStaticMerge")
    leftHinge.position = Vector3(GLASS_X, 0, z0)
    U.Box(leftHinge, "LeafBody", Vector3(0.06, 0.72, 0.92), mats.woodLight, Vector3(0, 1.22, 0.48))
    U.Box(leftHinge, "LeafKick", Vector3(0.075, 0.1, 0.92), mats.blackMetal, Vector3(0, 0.9, 0.48))
    U.Box(leftHinge, "LeafTop", Vector3(0.075, 0.06, 0.92), mats.blackMetal, Vector3(0, 1.55, 0.48))
    U.Box(leftHinge, "LeafPlate", Vector3(0.02, 0.22, 0.34), mats.stainless, Vector3(0.04, 1.28, 0.82))
    flaps_[#flaps_ + 1] = {
        node = leftHinge,
        center = Vector3(GLASS_X, 0, centerZ),
        openYaw = -80.0,
        current = 0.0,
        side = 1.0,
        active = false,
    }

    -- 右扇：铰链在 z1，向 -Z 伸出
    local rightHinge = root:CreateChild("FlapRight" .. tostring(centerZ))
    rightHinge:AddTag("NoStaticMerge")
    rightHinge.position = Vector3(GLASS_X, 0, z1)
    U.Box(rightHinge, "LeafBody", Vector3(0.06, 0.72, 0.92), mats.woodLight, Vector3(0, 1.22, -0.48))
    U.Box(rightHinge, "LeafKick", Vector3(0.075, 0.1, 0.92), mats.blackMetal, Vector3(0, 0.9, -0.48))
    U.Box(rightHinge, "LeafTop", Vector3(0.075, 0.06, 0.92), mats.blackMetal, Vector3(0, 1.55, -0.48))
    U.Box(rightHinge, "LeafPlate", Vector3(0.02, 0.22, 0.34), mats.stainless, Vector3(0.04, 1.28, -0.82))
    flaps_[#flaps_ + 1] = {
        node = rightHinge,
        center = Vector3(GLASS_X, 0, centerZ),
        openYaw = 80.0,
        current = 0.0,
        side = 1.0,
        active = false,
    }
end

--- 收银台面上一排餐盘槽：在台面开洞下凹，槽口齐平，内部加深加大
---@param root Node
---@param mats GameMaterials
local function BuildFastFoodSlot(root, mats)
    local t = SLOT_WALL_T
    local holeMinX = BASE_X - SLOT_HOLE_W / 2
    local holeMaxX = BASE_X + SLOT_HOLE_W / 2
    local wallBottom = SLOT_BOTTOM_Y - 0.02
    local wallTop = 1.11
    local wallH = wallTop - wallBottom
    local wallY = (wallBottom + wallTop) / 2

    for i, hole in ipairs(SLOT_HOLES) do
        local cz, z0, z1 = hole.cz, hole.z0, hole.z1

        -- 槽底，比台面低约 29cm
        U.Box(root, "TraySlotBottom" .. i, Vector3(SLOT_HOLE_W - 2 * t, 0.02, SLOT_HOLE_D - 2 * t),
            mats.darkSteel, Vector3(BASE_X, SLOT_BOTTOM_Y - 0.01, cz))

        -- 槽内壁，顶部与台面齐平
        U.Box(root, "TraySlotWallW" .. i, Vector3(t, wallH, SLOT_HOLE_D), mats.darkSteel,
            Vector3(holeMinX + t / 2, wallY, cz))
        U.Box(root, "TraySlotWallE" .. i, Vector3(t, wallH, SLOT_HOLE_D), mats.darkSteel,
            Vector3(holeMaxX - t / 2, wallY, cz))
        U.Box(root, "TraySlotWallN" .. i, Vector3(SLOT_HOLE_W, wallH, t), mats.darkSteel,
            Vector3(BASE_X, wallY, z0 + t / 2))
        U.Box(root, "TraySlotWallS" .. i, Vector3(SLOT_HOLE_W, wallH, t), mats.darkSteel,
            Vector3(BASE_X, wallY, z1 - t / 2))

        -- 靠里侧槽壁上的黄色标识（朝顾客，不凸出台面）
        U.Box(root, "TraySlotStripe" .. i, Vector3(0.002, 0.05, SLOT_HOLE_D - 2 * t), mats.accentYellow,
            Vector3(holeMaxX - t - 0.001, 1.03, cz), nil, false)
    end
end

--- 玻璃隔断、点餐窗口、两端挡板门
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildGlassWall(root, mats, atlas)
    -- 玻璃下的操作台：柜体主体降低，上面一圈台面体按餐盘槽留洞，槽体才能做深
    U.Box(root, "KitchenBase", Vector3(0.9, 0.8, 12.0), mats.wallWhite, Vector3(BASE_X, 0.4, 0.0))
    U.Box(root, "KitchenBaseKick", Vector3(0.92, 0.14, 12.0), mats.blackMetal, Vector3(BASE_X, 0.07, 0.0))

    local holeX0 = BASE_X - SLOT_HOLE_W / 2
    local holeX1 = BASE_X + SLOT_HOLE_W / 2
    -- 台面下的柜体上沿：同样按洞口分块
    BuildSlabWithHoles(root, "KitchenUpper", 6.0, 6.9, -6.0, 6.0, 0.925, 0.25, mats.wallWhite, holeX0, holeX1)
    -- 不锈钢台面：按洞口分块，槽口与台面齐平
    BuildSlabWithHoles(root, "KitchenBaseTop", 5.95, 6.95, -6.05, 6.05, 1.08, 0.06, mats.stainless, holeX0, holeX1)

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
    U.Box(root, "ServiceCounter", Vector3(0.7, 1.05, 4.0), mats.wallWhite, Vector3(SERVICE_X, 0.525, 2.0))
    U.Box(root, "ServiceKick", Vector3(0.72, 0.14, 4.0), mats.blackMetal, Vector3(SERVICE_X, 0.07, 2.0))
    -- 木台面只铺到厨房台面内沿（x=5.95）为止，避免与 KitchenBaseTop 共面重叠产生 Z-fighting
    U.Box(root, "ServiceTop", Vector3(0.7, 0.06, 4.1), mats.woodLight, Vector3(SERVICE_X - 0.05, 1.08, 2.0))
    U.Box(root, "ServiceStripe", Vector3(0.04, 0.06, 3.9), mats.accentYellow, Vector3(GLASS_X - 0.7, 0.48, 2.0))

    -- 取餐托盘位
    U.Box(root, "ServiceTray", Vector3(0.5, 0.03, 0.38), mats.porcelain, Vector3(GLASS_X - 0.38, 1.125, 0.7))

    -- 前台左侧快餐槽
    BuildFastFoodSlot(root, mats)

    -- 顾客侧刷卡机（屏幕面外移 2cm，避免与机身共面闪烁）
    U.Box(root, "CardReader", Vector3(0.16, 0.12, 0.12), mats.blackMetal, Vector3(GLASS_X - 0.48, 1.17, 0.2))
    U.Box(root, "CardFace", Vector3(0.01, 0.08, 0.08), mats.whiteGlow,
        Vector3(GLASS_X - 0.585, 1.19, 0.2), nil, false)

    -- 收银机屏幕（面片外移 2cm，避免与机身深度共面闪烁）
    U.Box(root, "RegisterBase", Vector3(0.42, 0.12, 0.34), mats.blackMetal, Vector3(BASE_X, 1.17, 0.7))
    U.Box(root, "RegisterStand", Vector3(0.1, 0.28, 0.1), mats.blackMetal, Vector3(BASE_X, 1.36, 0.7))
    U.Box(root, "RegisterScreen", Vector3(0.06, 0.36, 0.5), mats.blackMetal, Vector3(BASE_X, 1.53, 0.7))
    U.Box(root, "RegisterFace", Vector3(0.01, 0.28, 0.42), mats.whiteGlow,
        Vector3(BASE_X - 0.055, 1.53, 0.7), nil, false)

    -- 点餐台上方菜单灯箱：画框 → 发光屏 → 贴图，三者各留 25mm 以上间距
    -- （WebGL/移动端深度缓冲精度在 6m 处只有几毫米，贴太近会持续抖动）
    U.Box(root, "ServiceMenuFrame", Vector3(0.10, 1.25, 2.2), mats.blackMetal, Vector3(GLASS_X - 0.08, 3.35, 2.0))
    U.Box(root, "ServiceMenuScreen", Vector3(0.04, 1.13, 2.08), mats.wallWhite,
        Vector3(GLASS_X - 0.155, 3.35, 2.0), nil, false)
    Decals.Place(root, atlas, "menu", 1.08, Vector3(GLASS_X - 0.205, 3.35, 2.0), Vector3(-1, 0, 0))
    U.Box(root, "ServiceMenuHangerL", Vector3(0.02, 0.6, 0.02), mats.steelDark, Vector3(GLASS_X - 0.08, 3.9, 1.1))
    U.Box(root, "ServiceMenuHangerR", Vector3(0.02, 0.6, 0.02), mats.steelDark, Vector3(GLASS_X - 0.08, 3.9, 2.9))

    -- 取餐窗口标识
    Decals.Place(root, atlas, "service", 0.26, Vector3(GLASS_X - 0.05, 2.62, 2.0), Vector3(-1, 0, 0))

    -- 点餐窗口的票据夹
    U.Box(root, "TicketRail", Vector3(0.04, 0.04, 3.8), mats.darkSteel, Vector3(GLASS_X + 0.05, 2.36, 2.0))
    for i = 0, 3 do
        U.Box(root, "Ticket" .. i, Vector3(0.01, 0.24, 0.16), mats.whitePaint,
            Vector3(GLASS_X + 0.06, 2.2, 0.5 + i * 0.95))
    end

    -- 两端挡板门
    BuildSwingFlap(root, mats, -7.0)
    BuildSwingFlap(root, mats, 7.0)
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

    -- 油烟机：只在并排的两口灶台上方
    U.Box(root, "RangeHoodRim", Vector3(1.3, 0.06, 2.3), mats.darkSteel, Vector3(11.35, 3.18, 0))
    U.Box(root, "RangeHoodCanopy", Vector3(1.2, 0.28, 2.12), mats.stainless, Vector3(11.35, 3.34, 0))
    U.Box(root, "RangeHoodBody", Vector3(0.9, 0.42, 1.7), mats.stainless, Vector3(11.35, 3.69, 0))
    U.Box(root, "RangeHoodDuct", Vector3(0.5, 0.24, 0.5), mats.steelDark, Vector3(11.35, 4.02, 0))
    U.Box(root, "RangeHoodLight", Vector3(0.9, 0.02, 1.5), mats.warmGlow, Vector3(11.33, 3.21, 0), nil, false)

    -- 后墙台面上并排的两口炒锅（灶台不再占用面向顾客的前台面）
    for _, z in ipairs({ -0.45, 0.45 }) do
        U.Box(root, "Burner" .. tostring(z), Vector3(0.4, 0.1, 0.4), mats.darkSteel, Vector3(BACK_X, 1.01, z))
        local wokNode = root:CreateChild("Wok" .. tostring(z))
        wokNode.position = Vector3(BACK_X, 1.13, z)
        local wokModel = wokNode:CreateComponent("StaticModel")
        wokModel.model = CylinderGeometry(0.36, 0.2, 0.18, 20):ToModel()
        wokModel.material = mats.darkSteel
        wokModel.castShadows = true
        U.Box(root, "WokHandle" .. tostring(z), Vector3(0.5, 0.04, 0.04), mats.clothDark,
            Vector3(BACK_X - 0.43, 1.19, z))
        U.Box(root, "FireGlow" .. tostring(z), Vector3(0.5, 0.03, 0.5), mats.fireGlow,
            Vector3(BACK_X, 0.97, z), nil, false)
    end

    -- 后墙台面上的炸炉
    U.Box(root, "Fryer", Vector3(0.7, 0.24, 0.66), mats.darkSteel, Vector3(BACK_X, 1.05, 5.5))
    for i = 0, 1 do
        local z = 5.28 + i * 0.44
        U.Box(root, "FryerBasket" .. i, Vector3(0.24, 0.26, 0.24), mats.stainless, Vector3(BACK_X, 1.27, z))
        U.Box(root, "FryerHandle" .. i, Vector3(0.05, 0.05, 0.42), mats.darkSteel, Vector3(BACK_X - 0.2, 1.38, z))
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

    -- 菜板移到后墙台面上（原来的独立备餐岛台已移除）
    local prepZ = 3.9
    U.Box(root, "CuttingBoard", Vector3(0.62, 0.05, 0.95), mats.woodLight, Vector3(BACK_X, 0.985, prepZ))
    U.Box(root, "VegGreen", Vector3(0.3, 0.12, 0.3), mats.foodGreen, Vector3(BACK_X, 1.06, prepZ - 0.25))
    U.Box(root, "VegRed", Vector3(0.28, 0.12, 0.28), mats.foodRed, Vector3(BACK_X, 1.06, prepZ + 0.25))

    -- 后墙上挂厨房工具：挂杆 + 锅铲/汤勺/打蛋器/夹子/漏勺 + 磁性刀架
    U.Box(root, "UtensilRail", Vector3(0.03, 0.03, 2.0), mats.stainless, Vector3(11.95, 1.52, 3.7))
    local toolX = 11.93
    local toolZ = { 3.0, 3.45, 3.9, 4.35, 4.7 }
    -- 挂钩
    for i, z in ipairs(toolZ) do
        U.Box(root, "UtensilHook" .. i, Vector3(0.02, 0.05, 0.02), mats.stainless, Vector3(11.94, 1.49, z))
    end
    -- 锅铲
    U.Box(root, "ToolSpatulaHandle", Vector3(0.025, 0.2, 0.025), mats.darkSteel, Vector3(toolX, 1.38, 3.0))
    U.Box(root, "ToolSpatulaBlade", Vector3(0.025, 0.16, 0.12), mats.darkSteel, Vector3(toolX, 1.16, 3.0))
    -- 汤勺
    U.Box(root, "ToolLadleHandle", Vector3(0.02, 0.26, 0.02), mats.stainless, Vector3(toolX, 1.35, 3.45))
    local ladle = root:CreateChild("ToolLadleBowl")
    ladle.position = Vector3(toolX, 1.17, 3.45)
    local ladleModel = ladle:CreateComponent("StaticModel")
    ladleModel.model = CylinderGeometry(0.09, 0.07, 0.07, 14):ToModel()
    ladleModel.material = mats.stainless
    ladleModel.castShadows = true
    -- 打蛋器
    U.Box(root, "ToolWhiskHandle", Vector3(0.02, 0.18, 0.02), mats.stainless, Vector3(toolX, 1.39, 3.9))
    U.Box(root, "ToolWhiskHead", Vector3(0.05, 0.12, 0.05), mats.steelDark, Vector3(toolX, 1.19, 3.9))
    -- 夹子
    U.Box(root, "ToolTongsA", Vector3(0.015, 0.3, 0.02), mats.steelDark, Vector3(toolX - 0.02, 1.32, 4.35))
    U.Box(root, "ToolTongsB", Vector3(0.015, 0.3, 0.02), mats.steelDark, Vector3(toolX + 0.02, 1.32, 4.35))
    -- 漏勺
    U.Box(root, "ToolSkimmerHandle", Vector3(0.02, 0.24, 0.02), mats.stainless, Vector3(toolX, 1.36, 4.7))
    U.Box(root, "ToolSkimmerHead", Vector3(0.12, 0.03, 0.12), mats.steelDark, Vector3(toolX, 1.2, 4.7))
    -- 磁性刀架
    U.Box(root, "KnifeStrip", Vector3(0.02, 0.03, 1.2), mats.blackMetal, Vector3(11.96, 1.5, 5.3))
    for i = 0, 2 do
        local kz = 5.0 + i * 0.3
        U.Box(root, "KnifeBlade" .. i, Vector3(0.01, 0.18, 0.05), mats.stainless, Vector3(11.95, 1.36, kz))
        U.Box(root, "KnifeHandle" .. i, Vector3(0.015, 0.1, 0.035), mats.blackMetal, Vector3(11.95, 1.23, kz))
    end

    -- 水槽
    U.Box(root, "Sink", Vector3(0.55, 0.08, 0.9), mats.clothDark, Vector3(11.5, 0.96, -2.0))
    U.Box(root, "Faucet", Vector3(0.06, 0.42, 0.06), mats.stainless, Vector3(11.5, 1.18, -2.45))
end

--- 厨房右侧（北端靠里墙）的双槽洗碗台，台面朝向厨房内
---@param root Node
---@param mats GameMaterials
local function BuildDishStation(root, mats)
    local cx, cz = 8.3, -7.35
    local w, d = 2.0, 0.8
    local topY = 0.96
    local front = 1.0 -- 正面朝 +Z（厨房内）

    -- 柜体、踢脚、台面、挡水板
    U.Box(root, "DishStationBody", Vector3(w, 0.9, d), mats.stainless, Vector3(cx, 0.45, cz))
    U.Box(root, "DishStationKick", Vector3(w + 0.04, 0.14, d + 0.04), mats.blackMetal, Vector3(cx, 0.07, cz))
    U.Box(root, "DishStationTop", Vector3(w + 0.06, 0.06, d + 0.06), mats.stainless, Vector3(cx, 0.93, cz))
    U.Box(root, "DishStationSplash", Vector3(w, 0.3, 0.04), mats.stainless,
        Vector3(cx, 1.11, cz - (d / 2 + 0.02) * front))
    U.Box(root, "DishStationSplashL", Vector3(0.04, 0.3, d), mats.stainless, Vector3(cx - w / 2 - 0.02, 1.11, cz))
    U.Box(root, "DishStationSplashR", Vector3(0.04, 0.3, d), mats.stainless, Vector3(cx + w / 2 + 0.02, 1.11, cz))

    -- 两个水槽 + 水龙头
    for i, bx in ipairs({ cx - 0.34, cx + 0.34 }) do
        U.Box(root, "DishBasin" .. i, Vector3(0.56, 0.02, 0.5), mats.darkSteel,
            Vector3(bx, topY + 0.002, cz + 0.02 * front))
        U.Box(root, "DishBasinRimF" .. i, Vector3(0.6, 0.015, 0.04), mats.stainless,
            Vector3(bx, topY + 0.015, cz + 0.29 * front))
        U.Box(root, "DishBasinRimB" .. i, Vector3(0.6, 0.015, 0.04), mats.stainless,
            Vector3(bx, topY + 0.015, cz - 0.25 * front))
        U.Box(root, "DishBasinRimL" .. i, Vector3(0.04, 0.015, 0.54), mats.stainless,
            Vector3(bx - 0.28, topY + 0.015, cz + 0.02 * front))
        U.Box(root, "DishBasinRimR" .. i, Vector3(0.04, 0.015, 0.54), mats.stainless,
            Vector3(bx + 0.28, topY + 0.015, cz + 0.02 * front))

        U.Box(root, "DishFaucet" .. i, Vector3(0.05, 0.5, 0.05), mats.stainless,
            Vector3(bx, topY + 0.25, cz - 0.24 * front))
        U.Box(root, "DishSpout" .. i, Vector3(0.05, 0.05, 0.28), mats.stainless,
            Vector3(bx, topY + 0.48, cz - 0.1 * front))
        U.Box(root, "DishNozzle" .. i, Vector3(0.05, 0.13, 0.05), mats.stainless,
            Vector3(bx, topY + 0.4, cz + 0.03 * front))
    end

    -- 右侧沥水架 + 叠盘
    U.Box(root, "DishRack", Vector3(0.36, 0.03, 0.42), mats.stainless,
        Vector3(cx + 0.78, topY + 0.02, cz + 0.02 * front))
    for i = 0, 3 do
        U.Box(root, "DishPlate" .. i, Vector3(0.3, 0.02, 0.34), mats.porcelain,
            Vector3(cx + 0.78, topY + 0.04 + i * 0.025, cz + 0.02 * front))
    end

    -- 左侧洗碗盆
    for i = 0, 1 do
        local bowl = root:CreateChild("DishBowl" .. i)
        bowl.position = Vector3(cx - 0.85, topY + 0.06 + i * 0.07, cz + 0.02 * front)
        local bowlModel = bowl:CreateComponent("StaticModel")
        bowlModel.model = CylinderGeometry(0.1, 0.07, 0.08, 16):ToModel()
        bowlModel.material = mats.porcelain
        bowlModel.castShadows = true
    end
end

--- 玩家靠近时推开小挡板
--- 感应圈做迟滞（0~2.83m 进入、超过 3.46m 才退出），开启方向在进入时锁一次；
--- 否则站在门口左右微动时方向每帧翻转，挡板会高频来回摆
---@param position Vector3
---@param dt number
function Kitchen.UpdateDoors(position, dt)
    for _, flap in ipairs(flaps_) do
        local dx = position.x - flap.center.x
        local dz = position.z - flap.center.z
        local distSq = dx * dx + dz * dz

        if flap.active then
            if distSq > 12.0 then
                flap.active = false
            end
        elseif distSq < 8.0 then
            flap.active = true
            if dx > 0.2 then
                flap.side = 1.0
            elseif dx < -0.2 then
                flap.side = -1.0
            end
        end

        local target = 0.0
        if flap.active then
            target = flap.openYaw * flap.side
        end

        flap.current = flap.current + (target - flap.current) * math.min(1.0, dt * 6.0)
        if math.abs(flap.current) < 0.05 then
            flap.current = 0.0
        end
        flap.node.rotation = Quaternion(flap.current, Vector3.UP)
    end
end

---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
function Kitchen.Build(root, mats, atlas)
    flaps_ = {}
    BuildGlassWall(root, mats, atlas)
    BuildEquipment(root, mats)
    BuildDishStation(root, mats)
end

return Kitchen
