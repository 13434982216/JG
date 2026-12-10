-- 开放式厨房（现代快餐）：玻璃隔断、两端可升降挡板门、点餐收银台、前台快餐槽、后墙灶台与炸炉
local U = require("Game.Util")
local Decals = require("Game.Decals")

local Kitchen = {}

local GLASS_X = 6.0
local BASE_X = GLASS_X + 0.45
local SERVICE_X = GLASS_X - 0.35
local BACK_X = 11.5

-- 收银台面上一排餐盘槽（横向：z 方向更长），槽口与台面齐平，槽体下沉
local SLOT_COUNT = 8
local SLOT_HOLE_W = 0.55 -- 沿 x（进深）
local SLOT_HOLE_D = 0.62 -- 沿 z（左右横向）
local SLOT_PITCH = 0.72
local SLOT_FIRST_CZ = -0.2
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

    -- 立柱（点餐/取餐区留出 8m 宽开口，z -2~6 之间不放立柱）
    for z = -6, 6, 2 do
        if z ~= 0 and z ~= 2 and z ~= 4 then
            U.Box(root, "KitchenPost" .. tostring(z), Vector3(0.12, 1.95, 0.12), mats.blackMetal,
                Vector3(GLASS_X + 0.02, 2.08, z))
        end
    end

    -- 顶部横梁
    U.Box(root, "KitchenTopRail", Vector3(0.16, 0.1, 16.2), mats.blackMetal,
        Vector3(GLASS_X + 0.02, 3.06, 0.0))

    -- 玻璃面板：z = -1、1、3、5 四格做点餐/取餐窗口，只保留上部玻璃
    for z = -5, 5, 2 do
        if z == -1 or z == 1 or z == 3 or z == 5 then
            U.Box(root, "KitchenGlass" .. tostring(z), Vector3(0.03, 0.6, 1.9), mats.glass,
                Vector3(GLASS_X + 0.02, 2.72, z), nil, false)
        else
            U.Box(root, "KitchenGlass" .. tostring(z), Vector3(0.03, 1.86, 1.9), mats.glass,
                Vector3(GLASS_X + 0.02, 2.08, z), nil, false)
        end
    end

    -- 点餐/取餐台：与厨房连成一体，向餐厅侧伸出（对应 z -2~6 的 8m 窗口）
    U.Box(root, "ServiceCounter", Vector3(0.7, 1.05, 8.0), mats.wallWhite, Vector3(SERVICE_X, 0.525, 2.0))
    U.Box(root, "ServiceKick", Vector3(0.72, 0.14, 8.0), mats.blackMetal, Vector3(SERVICE_X, 0.07, 2.0))
    -- 木台面只铺到厨房台面内沿（x=5.95）为止，避免与 KitchenBaseTop 共面重叠产生 Z-fighting
    U.Box(root, "ServiceTop", Vector3(0.7, 0.06, 8.1), mats.woodLight, Vector3(SERVICE_X - 0.05, 1.08, 2.0))
    U.Box(root, "ServiceStripe", Vector3(0.04, 0.06, 7.9), mats.accentYellow, Vector3(GLASS_X - 0.7, 0.48, 2.0))

    -- 取餐托盘位
    U.Box(root, "ServiceTray", Vector3(0.5, 0.03, 0.38), mats.porcelain, Vector3(GLASS_X - 0.38, 1.125, 0.7))

    -- 前台左侧快餐槽
    BuildFastFoodSlot(root, mats)

    -- 收银台右移（顾客侧看往 -z 方向），让出 z 方向的快餐槽位
    local REGISTER_CZ = -1.55

    -- 顾客侧刷卡机（屏幕面外移 2cm，避免与机身共面闪烁）
    U.Box(root, "CardReader", Vector3(0.16, 0.12, 0.12), mats.blackMetal, Vector3(GLASS_X - 0.48, 1.17, -1.15))
    U.Box(root, "CardFace", Vector3(0.01, 0.08, 0.08), mats.whiteGlow,
        Vector3(GLASS_X - 0.585, 1.19, -1.15), nil, false)

    -- 收银机屏幕（两面都发光：顾客侧和厨房侧都能看到屏幕）
    U.Box(root, "RegisterBase", Vector3(0.42, 0.12, 0.34), mats.blackMetal, Vector3(BASE_X, 1.17, REGISTER_CZ))
    U.Box(root, "RegisterStand", Vector3(0.1, 0.28, 0.1), mats.blackMetal, Vector3(BASE_X, 1.36, REGISTER_CZ))
    U.Box(root, "RegisterScreen", Vector3(0.06, 0.36, 0.5), mats.blackMetal, Vector3(BASE_X, 1.53, REGISTER_CZ))
    U.Box(root, "RegisterFace", Vector3(0.01, 0.27, 0.4), mats.whiteGlow,
        Vector3(BASE_X - 0.055, 1.53, REGISTER_CZ), nil, false)
    U.Box(root, "RegisterFaceBack", Vector3(0.01, 0.27, 0.4), mats.whiteGlow,
        Vector3(BASE_X + 0.055, 1.53, REGISTER_CZ), nil, false)
    -- 屏幕界面（前后两面）
    Decals.Place(root, atlas, "pos", 0.26, Vector3(BASE_X - 0.062, 1.53, REGISTER_CZ), Vector3(-1, 0, 0))
    Decals.Place(root, atlas, "pos", 0.26, Vector3(BASE_X + 0.062, 1.53, REGISTER_CZ), Vector3(1, 0, 0))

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

    -- 点餐窗口的票据夹（沿 8m 窗口铺开）
    U.Box(root, "TicketRail", Vector3(0.04, 0.04, 7.8), mats.darkSteel, Vector3(GLASS_X + 0.05, 2.36, 2.0))
    for i = 0, 4 do
        U.Box(root, "Ticket" .. i, Vector3(0.01, 0.24, 0.16), mats.whitePaint,
            Vector3(GLASS_X + 0.06, 2.2, -1.0 + i * 1.5))
    end

    -- 两端挡板门
    BuildSwingFlap(root, mats, -7.0)
    BuildSwingFlap(root, mats, 7.0)
end

--- 厨房后墙装饰：暖色壁纸面板 + 上下木压边 + 竖向分隔条
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildKitchenWallpaper(root, mats, atlas)
    local wallX = 11.98 -- 后墙内表面在 x = 12.0，贴花前移 2cm 避免闪烁
    local y0, y1 = 1.22, 3.92
    local panelH = y1 - y0
    local panelW = panelH * 2.0 -- wallpaper 贴图是 1024x512（2:1）
    local cy = (y0 + y1) / 2
    local panelCount = 3
    local totalW = panelW * panelCount

    for i = 1, panelCount do
        local cz = -totalW / 2 + panelW / 2 + (i - 1) * panelW
        Decals.Place(root, atlas, "wallpaper", panelH, Vector3(wallX, cy, cz), Vector3(-1, 0, 0))
    end

    -- 面板接缝处的竖向木条
    for i = 1, panelCount - 1 do
        local cz = -totalW / 2 + i * panelW
        U.Box(root, "WallpaperSeam" .. i, Vector3(0.05, panelH + 0.08, 0.07), mats.woodDark,
            Vector3(wallX - 0.02, cy, cz))
    end

    -- 上下木压边
    U.Box(root, "WallpaperTrimTop", Vector3(0.05, 0.07, totalW + 0.16), mats.woodDark,
        Vector3(wallX - 0.02, y1 + 0.035, 0))
    U.Box(root, "WallpaperTrimBottom", Vector3(0.05, 0.07, totalW + 0.16), mats.woodDark,
        Vector3(wallX - 0.02, y0 - 0.035, 0))
end

--- 厨房设备
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildEquipment(root, mats, atlas)
    -- 后墙操作台
    U.Box(root, "BackCounter", Vector3(0.8, 0.9, 14.0), mats.stainless, Vector3(11.5, 0.45, 0))
    U.Box(root, "BackCounterTop", Vector3(0.9, 0.06, 14.1), mats.stainless, Vector3(11.5, 0.93, 0))

    -- 操作台下的柜体：踢脚 + 分格拉丝柜门 + 拉手（灶台正下方做通风格栅门）
    local doorW, doorGap = 0.64, 0.014
    local totalDoorW = 13.6
    local doorCount = math.floor((totalDoorW + doorGap) / (doorW + doorGap))
    local firstDoorZ = -(doorCount * doorW + (doorCount - 1) * doorGap) / 2 + doorW / 2

    -- 底部踢脚线
    U.Box(root, "CounterKick", Vector3(0.05, 0.1, 14.0), mats.blackMetal, Vector3(11.08, 0.05, 0.0))

    for i = 0, doorCount - 1 do
        local cz = firstDoorZ + i * (doorW + doorGap)
        U.Box(root, "CounterDoor" .. i, Vector3(0.025, 0.68, doorW), mats.steelPanel,
            Vector3(11.085, 0.47, cz))
        -- 不锈钢横向拉手
        U.Box(root, "CounterHandle" .. i, Vector3(0.03, 0.022, 0.3), mats.stainless,
            Vector3(11.06, 0.71, cz))
        U.Box(root, "CounterHandleFootL" .. i, Vector3(0.02, 0.045, 0.03), mats.stainless,
            Vector3(11.075, 0.695, cz - 0.13))
        U.Box(root, "CounterHandleFootR" .. i, Vector3(0.02, 0.045, 0.03), mats.stainless,
            Vector3(11.075, 0.695, cz + 0.13))

        -- 灶台正下方：三条横向通风格栅
        if math.abs(cz) < 1.2 then
            for k = 0, 2 do
                U.Box(root, "CounterVent" .. i .. "_" .. k, Vector3(0.006, 0.018, doorW - 0.14),
                    mats.blackMetal, Vector3(11.071, 0.55 + k * 0.06, cz), nil, false)
            end
        end
    end

    -- 后墙不锈钢置物架（只保留冰箱一侧，避免挡住开盖的电饭煲和厨具挂板）
    local shelfYs = { 1.7, 2.25, 2.8 }
    for i, y in ipairs(shelfYs) do
        U.Box(root, "Shelf" .. i, Vector3(0.38, 0.05, 2.0), mats.stainless, Vector3(11.82, y, -5.2))
    end
    for i = 0, 2 do
        local z = -5.7 + i * 0.6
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

    -- 后墙台面上的两口炒锅（间距拉开一点）
    for _, z in ipairs({ -0.7, 0.7 }) do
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

    -- 菜板放到后墙台面上（原来的独立备餐岛台已移除）
    U.Box(root, "CuttingBoard", Vector3(0.62, 0.05, 0.95), mats.woodLight, Vector3(BACK_X, 0.985, 3.9))

    -- 菜板左侧的小水槽 + 水龙头
    local prepSinkZ = 4.75
    U.Box(root, "PrepSink", Vector3(0.56, 0.02, 0.5), mats.darkSteel, Vector3(BACK_X, 0.962, prepSinkZ))
    U.Box(root, "PrepSinkRimF", Vector3(0.6, 0.015, 0.04), mats.stainless, Vector3(BACK_X, 0.975, prepSinkZ - 0.27))
    U.Box(root, "PrepSinkRimB", Vector3(0.6, 0.015, 0.04), mats.stainless, Vector3(BACK_X, 0.975, prepSinkZ + 0.27))
    U.Box(root, "PrepSinkRimL", Vector3(0.04, 0.015, 0.54), mats.stainless, Vector3(BACK_X - 0.28, 0.975, prepSinkZ))
    U.Box(root, "PrepSinkRimR", Vector3(0.04, 0.015, 0.54), mats.stainless, Vector3(BACK_X + 0.28, 0.975, prepSinkZ))
    U.Box(root, "PrepFaucetRiser", Vector3(0.05, 0.44, 0.05), mats.stainless, Vector3(11.85, 1.18, prepSinkZ))
    U.Box(root, "PrepFaucetSpout", Vector3(0.32, 0.05, 0.05), mats.stainless, Vector3(11.7, 1.4, prepSinkZ))
    U.Box(root, "PrepFaucetNozzle", Vector3(0.05, 0.12, 0.05), mats.stainless, Vector3(11.55, 1.33, prepSinkZ))

    -- 灶台边的放料夹子（插在不锈钢筒里）
    local tongsX, tongsZ = 11.3, 1.45
    local tongsHolder = root:CreateChild("TongsHolder")
    tongsHolder.position = Vector3(tongsX, 1.06, tongsZ)
    local tongsHolderModel = tongsHolder:CreateComponent("StaticModel")
    tongsHolderModel.model = CylinderGeometry(0.1, 0.095, 0.2, 18):ToModel()
    tongsHolderModel.material = mats.stainless
    tongsHolderModel.castShadows = true
    U.Box(root, "TongsA", Vector3(0.02, 0.4, 0.02), mats.darkSteel,
        Vector3(tongsX - 0.02, 1.34, tongsZ + 0.035), Quaternion(10, Vector3.RIGHT))
    U.Box(root, "TongsB", Vector3(0.02, 0.4, 0.02), mats.darkSteel,
        Vector3(tongsX + 0.02, 1.34, tongsZ - 0.035), Quaternion(-10, Vector3.RIGHT))
    U.Box(root, "TongsJoint", Vector3(0.07, 0.04, 0.06), mats.blackMetal, Vector3(tongsX, 1.15, tongsZ))

    -- 灶台右侧的圆筒形大电饭煲（开盖，米饭堆成凸包，冒蒸汽）
    local riceCz = -3.6
    local riceCx = BACK_X
    local bodyR = 0.395

    local base = root:CreateChild("RiceCookerBase")
    base.position = Vector3(riceCx, 0.99, riceCz)
    local baseModel = base:CreateComponent("StaticModel")
    baseModel.model = CylinderGeometry(0.4, 0.4, 0.06, 36):ToModel()
    baseModel.material = mats.blackMetal
    baseModel.castShadows = true

    local body = root:CreateChild("RiceCookerBody")
    body.position = Vector3(riceCx, 1.27, riceCz)
    local bodyModel = body:CreateComponent("StaticModel")
    bodyModel.model = CylinderGeometry(bodyR, bodyR - 0.02, 0.5, 36):ToModel()
    bodyModel.material = mats.porcelain
    bodyModel.castShadows = true

    local trim = root:CreateChild("RiceCookerTrim")
    trim.position = Vector3(riceCx, 1.515, riceCz)
    local trimModel = trim:CreateComponent("StaticModel")
    trimModel.model = CylinderGeometry(bodyR + 0.015, bodyR + 0.015, 0.03, 36):ToModel()
    trimModel.material = mats.stainless
    trimModel.castShadows = true

    -- 内锅口
    local pot = root:CreateChild("RicePot")
    pot.position = Vector3(riceCx, 1.55, riceCz)
    local potModel = pot:CreateComponent("StaticModel")
    potModel.model = CylinderGeometry(0.39, 0.35, 0.09, 40):ToModel()
    potModel.material = mats.stainless
    potModel.castShadows = true

    -- 米饭底 + 贴图
    local riceBase = root:CreateChild("RiceBase")
    riceBase.position = Vector3(riceCx, 1.575, riceCz)
    local riceBaseModel = riceBase:CreateComponent("StaticModel")
    riceBaseModel.model = CylinderGeometry(0.37, 0.37, 0.05, 36):ToModel()
    riceBaseModel.material = mats.rice
    riceBaseModel.castShadows = true
    Decals.Place(root, atlas, "rice", 0.72, Vector3(riceCx, 1.602, riceCz), Vector3(0, 1, 0))

    -- 中间堆起来的米饭包
    local mound = root:CreateChild("RiceMound")
    mound.position = Vector3(riceCx, 1.61, riceCz)
    mound.scale = Vector3(1.0, 0.5, 1.0)
    local moundModel = mound:CreateComponent("StaticModel")
    moundModel.model = SphereGeometry(0.32, 28, 18):ToModel()
    moundModel.material = mats.rice
    moundModel.castShadows = true

    ---@type { x: number, z: number, r: number }[]
    local lumps = {
        { x = -0.17, z = -0.1, r = 0.12 },
        { x = 0.16, z = -0.12, r = 0.13 },
        { x = 0.1, z = 0.15, r = 0.11 },
        { x = -0.13, z = 0.14, r = 0.1 },
    }
    for i, l in ipairs(lumps) do
        local n = root:CreateChild("RiceLump" .. i)
        n.position = Vector3(riceCx + l.x, 1.6, riceCz + l.z)
        n.scale = Vector3(1.0, 0.5, 1.0)
        local m = n:CreateComponent("StaticModel")
        m.model = SphereGeometry(l.r, 14, 10):ToModel()
        m.material = mats.rice
        m.castShadows = true
    end

    -- 打开的后翻圆盖
    local lidPivot = root:CreateChild("RiceLidPivot")
    lidPivot.position = Vector3(riceCx + bodyR, 1.52, riceCz)
    lidPivot.rotation = Quaternion(-80, Vector3.FORWARD)

    local lid = lidPivot:CreateChild("RiceLid")
    lid.position = Vector3(-bodyR, 0.03, 0)
    local lidModel = lid:CreateComponent("StaticModel")
    lidModel.model = CylinderGeometry(bodyR + 0.02, bodyR + 0.02, 0.05, 36):ToModel()
    lidModel.material = mats.porcelain
    lidModel.castShadows = true

    local lidInner = lidPivot:CreateChild("RiceLidInner")
    lidInner.position = Vector3(-bodyR, 0.0, 0)
    local lidInnerModel = lidInner:CreateComponent("StaticModel")
    lidInnerModel.model = CylinderGeometry(bodyR - 0.01, bodyR - 0.01, 0.015, 36):ToModel()
    lidInnerModel.material = mats.stainless
    lidInnerModel.castShadows = true

    local knob = lidPivot:CreateChild("RiceLidKnob")
    knob.position = Vector3(-bodyR, 0.08, 0)
    local knobModel = knob:CreateComponent("StaticModel")
    knobModel.model = CylinderGeometry(0.07, 0.07, 0.05, 18):ToModel()
    knobModel.material = mats.blackMetal
    knobModel.castShadows = true

    local hinge = root:CreateChild("RiceHinge")
    hinge.position = Vector3(riceCx + bodyR, 1.52, riceCz)
    hinge.rotation = Quaternion(90, Vector3.RIGHT)
    local hingeModel = hinge:CreateComponent("StaticModel")
    hingeModel.model = CylinderGeometry(0.035, 0.035, 0.5, 12):ToModel()
    hingeModel.material = mats.steelDark
    hingeModel.castShadows = true

    -- 柔和蒸汽：运行时生成带 alpha 的软烟贴图，贴在几片竖直面上
    local sw, sh = 96, 192
    local steamImage = Image.new()
    steamImage:SetSize(sw, sh, 4)
    for y = 0, sh - 1 do
        local t = 1.0 - y / (sh - 1)
        for x = 0, sw - 1 do
            local u = x / (sw - 1)
            local cx = 0.5 + math.sin(t * 5.5 + 0.6) * 0.07
            local rad = 0.1 + 0.26 * t
            local dx = math.abs(u - cx) / rad
            local a = math.max(0.0, 1.0 - dx * dx)
            if t < 0.12 then
                a = a * (t / 0.12)
            end
            if t > 0.72 then
                a = a * ((1.0 - t) / 0.28)
            end
            a = a * (0.7 + 0.3 * math.sin(t * 10.0 + x * 0.15))
            a = math.max(0.0, math.min(1.0, a)) * 0.55
            steamImage:SetPixel(x, y, Color(1, 1, 1, a))
        end
    end
    local steamTex = Texture2D:new()
    steamTex:SetSRGB(true)
    steamTex:SetNumLevels(1)
    steamTex:SetData(steamImage, true)
    local steamMat = Material:new()
    steamMat:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlitAlpha.xml"))
    steamMat:SetTexture(TU_DIFFUSE, steamTex)

    ---@param sx number
    ---@param sy number
    ---@param sz number
    ---@param sh2 number
    ---@param sw2 number
    local function AddSteamPlane(sx, sy, sz, sh2, sw2)
        local n = root:CreateChild("RiceSteam")
        n.position = Vector3(sx, sy, sz)
        n.scale = Vector3(sh2, 1.0, sw2)
        n.rotation = Quaternion(90, Vector3.FORWARD)
        local m = n:CreateComponent("StaticModel")
        m.model = cache:GetResource("Model", "Models/Plane.mdl")
        m.material = steamMat
        m.castShadows = false
    end
    AddSteamPlane(riceCx - 0.05, 1.99, riceCz, 0.62, 0.34)
    AddSteamPlane(riceCx, 1.92, riceCz + 0.05, 0.5, 0.3)
    AddSteamPlane(riceCx + 0.02, 1.95, riceCz - 0.06, 0.55, 0.32)

    -- 正面控制面板
    U.Box(root, "RicePanel", Vector3(0.1, 0.24, 0.4), mats.blackMetal, Vector3(riceCx - 0.35, 1.27, riceCz))
    Decals.Place(root, atlas, "ricepanel", 0.18, Vector3(riceCx - 0.403, 1.27, riceCz), Vector3(-1, 0, 0))

    -- 菜板右侧的圆形炖锅（炖猪脚）
    local stewCz = 2.6
    local stewCx = BACK_X

    local stewPot = root:CreateChild("StewPot")
    stewPot.position = Vector3(stewCx, 1.16, stewCz)
    local stewPotModel = stewPot:CreateComponent("StaticModel")
    stewPotModel.model = CylinderGeometry(0.43, 0.4, 0.4, 44):ToModel()
    stewPotModel.material = mats.steel
    stewPotModel.castShadows = true

    local stewRim = root:CreateChild("StewPotRim")
    stewRim.position = Vector3(stewCx, 1.37, stewCz)
    local stewRimModel = stewRim:CreateComponent("StaticModel")
    stewRimModel.model = CylinderGeometry(0.44, 0.44, 0.04, 44, 1, true):ToModel()
    stewRimModel.material = mats.steelDark
    stewRimModel.castShadows = true

    U.Box(root, "StewHandleL", Vector3(0.07, 0.1, 0.05), mats.steelDark, Vector3(stewCx, 1.22, stewCz - 0.47))
    U.Box(root, "StewHandleR", Vector3(0.07, 0.1, 0.05), mats.steelDark, Vector3(stewCx, 1.22, stewCz + 0.47))

    -- 猪脚汤贴图
    local bw, bh = 256, 256
    local broth = Image.new()
    broth:SetSize(bw, bh, 4)
    local bcx, bcy = bw / 2, bh / 2

    ---@param px number
    ---@param py number
    ---@param rad number
    ---@param r number
    ---@param g number
    ---@param b number
    local function FillBrothCircle(px, py, rad, r, g, b)
        for yy = math.max(0, math.floor(py - rad)), math.min(bh - 1, math.ceil(py + rad)) do
            for xx = math.max(0, math.floor(px - rad)), math.min(bw - 1, math.ceil(px + rad)) do
                local ddx = xx - px
                local ddy = yy - py
                if ddx * ddx + ddy * ddy < rad * rad then
                    broth:SetPixel(xx, yy, Color(r, g, b, 1.0))
                end
            end
        end
    end

    for y = 0, bh - 1 do
        for x = 0, bw - 1 do
            local r, g, b = 0.3, 0.17, 0.1
            local oil = math.sin(x * 0.28 + y * 0.11) + math.sin(y * 0.19 - x * 0.07)
            if oil > 1.05 then
                r, g, b = 0.58, 0.34, 0.13
            end
            local grain = math.sin(x * 1.7 + y * 2.3) * 0.5 + 0.5
            r = r + grain * 0.05
            g = g + grain * 0.035
            b = b + grain * 0.02
            -- 靠锅边的暗边（圆形）
            local dx = (x - bcx) / (bw * 0.5)
            local dy = (y - bcy) / (bh * 0.5)
            local rr = math.sqrt(dx * dx + dy * dy)
            if rr > 0.86 then
                local k = math.max(0.55, 1.0 - (rr - 0.86) * 5.0)
                r, g, b = r * k, g * k, b * k
            end
            broth:SetPixel(x, y, Color(r, g, b, 1.0))
        end
    end

    -- 猪脚块：外皮、肉、骨头
    ---@type { x: number, y: number, r: number }[]
    local porkSpots = {
        { x = bcx - 40, y = bcy - 44, r = 30 },
        { x = bcx + 34, y = bcy - 8, r = 34 },
        { x = bcx - 22, y = bcy + 42, r = 30 },
        { x = bcx + 36, y = bcy + 70, r = 26 },
    }
    for _, p in ipairs(porkSpots) do
        FillBrothCircle(p.x, p.y, p.r, 0.68, 0.5, 0.33)
        FillBrothCircle(p.x, p.y, p.r * 0.78, 0.46, 0.27, 0.16)
        FillBrothCircle(p.x + p.r * 0.2, p.y - p.r * 0.15, p.r * 0.22, 0.93, 0.9, 0.84)
    end

    local brothTex = Texture2D:new()
    brothTex:SetSRGB(true)
    brothTex:SetNumLevels(1)
    brothTex:SetData(broth, true)
    local brothMat = Material:new()
    brothMat:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlit.xml"))
    brothMat:SetTexture(TU_DIFFUSE, brothTex)
    brothMat:SetCullMode(CULL_NONE)

    local stewSurface = root:CreateChild("StewSurface")
    stewSurface.position = Vector3(stewCx, 1.375, stewCz)
    stewSurface.rotation = Quaternion(-90, Vector3.RIGHT)
    local stewSurfaceModel = stewSurface:CreateComponent("StaticModel")
    stewSurfaceModel.model = CircleGeometry(0.4, 60):ToModel()
    stewSurfaceModel.material = brothMat
    stewSurfaceModel.castShadows = false

    -- 几块露出汤面的猪脚（带小骨头）
    for i, dz in ipairs({ -0.22, 0.0, 0.24 }) do
        local px = stewCx + ((i % 2 == 0) and 0.1 or -0.11)
        local pz = stewCz + dz
        local n = root:CreateChild("StewPork" .. i)
        n.position = Vector3(px, 1.385, pz)
        n.scale = Vector3(1.35, 0.42, 0.98)
        n.rotation = Quaternion(i * 37, Vector3.UP)
        local nm = n:CreateComponent("StaticModel")
        nm.model = SphereGeometry(0.1, 14, 10):ToModel()
        nm.material = mats.pork
        nm.castShadows = true

        local bone = root:CreateChild("StewBone" .. i)
        bone.position = Vector3(px + 0.038, 1.405, pz + 0.02)
        bone.scale = Vector3(1.0, 0.8, 1.0)
        local bm = bone:CreateComponent("StaticModel")
        bm.model = SphereGeometry(0.028, 10, 8):ToModel()
        bm.material = mats.porcelain
        bm.castShadows = true
    end

    -- 墙面挂杆 + 厨具模型（挂件离开墙面一段，避免被墙面/壁纸裁切）
    local railX = 11.94
    local utensilX = 11.91
    U.Box(root, "UtensilRail", Vector3(0.03, 0.03, 2.8), mats.steel, Vector3(railX, 1.95, 4.0))

    ---@param z number
    local function AddHangerRing(z)
        local ring = root:CreateChild("UtensilRing")
        ring.position = Vector3(utensilX, 1.925, z)
        ring.rotation = Quaternion(90, Vector3.UP)
        local rm = ring:CreateComponent("StaticModel")
        rm.model = TorusGeometry(0.022, 0.006, 8, 16):ToModel()
        rm.material = mats.steel
        rm.castShadows = true
    end

    --- 挂墙的圆形锅具：扁压球体做锅背，圆环做边沿
    ---@param name string
    ---@param cz number
    ---@param cy number
    ---@param radius number
    ---@param depth number
    ---@param bodyMat Material
    ---@param rimMat Material
    local function AddHangingDiscBody(name, cz, cy, radius, depth, bodyMat, rimMat)
        local potBody = root:CreateChild(name)
        potBody.position = Vector3(utensilX, cy, cz)
        potBody.scale = Vector3(depth / (2 * radius), 1.0, 1.0)
        local potBodyModel = potBody:CreateComponent("StaticModel")
        potBodyModel.model = SphereGeometry(radius, 24, 18):ToModel()
        potBodyModel.material = bodyMat
        potBodyModel.castShadows = true

        local rim = root:CreateChild(name .. "Rim")
        rim.position = Vector3(utensilX, cy, cz)
        rim.rotation = Quaternion(90, Vector3.FORWARD)
        local rimModel = rim:CreateComponent("StaticModel")
        rimModel.model = TorusGeometry(radius, 0.007, 10, 30):ToModel()
        rimModel.material = rimMat
        rimModel.castShadows = true
    end

    -- 炒锅：锅背 + 锅沿 + 木柄
    AddHangerRing(2.95)
    U.Box(root, "WallPanHandle", Vector3(0.03, 0.18, 0.03), mats.woodLight, Vector3(utensilX, 1.86, 2.95))
    AddHangingDiscBody("WallPan", 2.95, 1.72, 0.16, 0.10, mats.steelDark, mats.steelDark)

    -- 锅盖：拱形盖面 + 盖沿 + 提钮
    AddHangerRing(3.35)
    U.Box(root, "WallLidStem", Vector3(0.02, 0.18, 0.02), mats.steel, Vector3(utensilX, 1.84, 3.35))
    AddHangingDiscBody("WallLid", 3.35, 1.75, 0.12, 0.07, mats.steel, mats.steel)
    local lidKnob = root:CreateChild("WallLidKnob")
    lidKnob.position = Vector3(utensilX - 0.045, 1.75, 3.35)
    local lkm = lidKnob:CreateComponent("StaticModel")
    lkm.model = SphereGeometry(0.03, 12, 10):ToModel()
    lkm.material = mats.blackMetal
    lkm.castShadows = true

    -- 锅铲
    AddHangerRing(3.75)
    U.Box(root, "WallSpatulaHandle", Vector3(0.025, 0.24, 0.03), mats.woodLight, Vector3(utensilX, 1.81, 3.75))
    U.Box(root, "WallSpatulaBlade", Vector3(0.02, 0.18, 0.12), mats.steel, Vector3(utensilX, 1.6, 3.75))

    -- 汤勺：压扁的勺斗 + 勺口边沿
    AddHangerRing(4.15)
    U.Box(root, "WallLadleHandle", Vector3(0.02, 0.26, 0.02), mats.woodLight, Vector3(utensilX, 1.8, 4.15))
    local ladle = root:CreateChild("WallLadleBowl")
    ladle.position = Vector3(utensilX, 1.62, 4.15)
    ladle.scale = Vector3(0.7, 1.0, 1.0)
    local ladleModel = ladle:CreateComponent("StaticModel")
    ladleModel.model = SphereGeometry(0.075, 18, 14):ToModel()
    ladleModel.material = mats.steel
    ladleModel.castShadows = true
    local ladleRim = root:CreateChild("WallLadleRim")
    ladleRim.position = Vector3(utensilX, 1.62, 4.15)
    ladleRim.rotation = Quaternion(90, Vector3.FORWARD)
    local ladleRimModel = ladleRim:CreateComponent("StaticModel")
    ladleRimModel.model = TorusGeometry(0.075, 0.005, 8, 24):ToModel()
    ladleRimModel.material = mats.steel
    ladleRimModel.castShadows = true

    -- 打蛋器：木柄 + 中央杆 + 三圈钢丝
    AddHangerRing(4.55)
    U.Box(root, "WallWhiskHandle", Vector3(0.02, 0.2, 0.02), mats.woodLight, Vector3(utensilX, 1.85, 4.55))
    U.Box(root, "WallWhiskStem", Vector3(0.012, 0.16, 0.012), mats.steel, Vector3(utensilX, 1.69, 4.55))
    for i, wr in ipairs({ 0.062, 0.046, 0.028 }) do
        local loop = root:CreateChild("WallWhiskLoop" .. i)
        loop.position = Vector3(utensilX, 1.65, 4.55)
        loop.rotation = Quaternion(90, Vector3.FORWARD)
        local lm = loop:CreateComponent("StaticModel")
        lm.model = TorusGeometry(wr, 0.004, 6, 20):ToModel()
        lm.material = mats.steel
        lm.castShadows = true
    end

    -- 漏勺：勺盘 + 包边 + 漏水孔
    AddHangerRing(4.95)
    U.Box(root, "WallSkimmerHandle", Vector3(0.02, 0.26, 0.02), mats.woodLight, Vector3(utensilX, 1.8, 4.95))
    local skimmer = root:CreateChild("WallSkimmer")
    skimmer.position = Vector3(utensilX, 1.6, 4.95)
    skimmer.rotation = Quaternion(90, Vector3.FORWARD)
    local skimmerModel = skimmer:CreateComponent("StaticModel")
    skimmerModel.model = CylinderGeometry(0.1, 0.1, 0.016, 24):ToModel()
    skimmerModel.material = mats.steel
    skimmerModel.castShadows = true

    local skimmerRim = root:CreateChild("WallSkimmerRim")
    skimmerRim.position = Vector3(utensilX, 1.6, 4.95)
    skimmerRim.rotation = Quaternion(90, Vector3.FORWARD)
    local skimmerRimModel = skimmerRim:CreateComponent("StaticModel")
    skimmerRimModel.model = TorusGeometry(0.1, 0.006, 8, 26):ToModel()
    skimmerRimModel.material = mats.steel
    skimmerRimModel.castShadows = true

    for i = 0, 6 do
        local a = i * (math.pi * 2 / 7)
        local rr = (i == 0) and 0.0 or 0.05
        local hole = root:CreateChild("WallSkimmerHole" .. i)
        hole.position = Vector3(utensilX - 0.01, 1.6 + math.sin(a) * rr, 4.95 + math.cos(a) * rr)
        hole.rotation = Quaternion(90, Vector3.FORWARD)
        local hm = hole:CreateComponent("StaticModel")
        hm.model = CylinderGeometry(0.011, 0.011, 0.006, 12):ToModel()
        hm.material = mats.blackMetal
        hm.castShadows = false
    end

    -- 墙上的磁性刀架 + 三把厨师刀（刀身钢纹贴图、刀柄木纹贴图）
    U.Box(root, "KnifeStrip", Vector3(0.03, 0.05, 1.15), mats.blackMetal, Vector3(11.92, 1.75, 6.05))
    -- 中式菜刀：宽刀身、平直刀背、略带弧度的刀刃
    local bladeProfile = {
        Vector2(-0.045, 0.0),
        Vector2(0.045, 0.0),
        Vector2(0.045, -0.18),
        Vector2(0.03, -0.2),
        Vector2(-0.035, -0.2),
        Vector2(-0.045, -0.185),
    }
    local bladeModel = ExtrudeGeometry(bladeProfile, 0.008):ToModel()
    local handleModel = RoundedBoxGeometry(0.045, 0.11, 0.05, 4, 0.014):ToModel()
    for i, kz in ipairs({ 5.76, 6.05, 6.34 }) do
        local blade = root:CreateChild("KnifeBlade" .. i)
        blade.position = Vector3(11.90, 1.76, kz)
        blade.rotation = Quaternion(-90, Vector3.UP)
        local bm = blade:CreateComponent("StaticModel")
        bm.model = bladeModel
        bm.material = mats.steel
        bm.castShadows = true

        U.Box(root, "KnifeBolster" .. i, Vector3(0.04, 0.025, 0.05), mats.steelDark, Vector3(11.90, 1.775, kz))

        local handle = root:CreateChild("KnifeHandle" .. i)
        handle.position = Vector3(11.90, 1.83, kz)
        local hm = handle:CreateComponent("StaticModel")
        hm.model = handleModel
        hm.material = mats.woodLight
        hm.castShadows = true
    end
end

--- 厨房左端储物角：多层货架、米袋纸箱，底层留作猫窝
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildPantryCorner(root, mats, atlas)
    local cx, cz = 10.0, 7.68
    local W, D = 3.2, 0.56
    local shelfYs = { 0.85, 1.42, 1.99 }
    local postH = 2.28

    -- 立柱
    for _, dx in ipairs({ -1.56, 1.56 }) do
        for _, dz in ipairs({ -0.25, 0.25 }) do
            U.Box(root, "PantryPost", Vector3(0.05, postH, 0.05), mats.blackMetal,
                Vector3(cx + dx, postH / 2, cz + dz))
        end
    end

    -- 层板 + 背板
    for i, y in ipairs(shelfYs) do
        U.Box(root, "PantryBoard" .. i, Vector3(W, 0.06, D), mats.woodDark, Vector3(cx, y, cz))
    end
    U.Box(root, "PantryBack", Vector3(W, postH, 0.02), mats.woodDark, Vector3(cx, postH / 2, cz + 0.275))

    --- 方米袋：袋体 + 收口 + 束带 + 食材标签
    ---@param sx number
    ---@param sy number 袋体中心高度
    ---@param sz number
    ---@param labelName string
    local function AddRiceBag(sx, sy, sz, labelName)
        U.Box(root, "RiceBagBase", Vector3(0.44, 0.38, 0.32), mats.fabricCream, Vector3(sx, sy, sz))
        U.Box(root, "RiceBagTop", Vector3(0.36, 0.14, 0.26), mats.fabricCream, Vector3(sx, sy + 0.25, sz))
        U.Box(root, "RiceBagBand", Vector3(0.46, 0.04, 0.34), mats.accentRed, Vector3(sx, sy + 0.16, sz))
        Decals.Place(root, atlas, labelName, 0.2, Vector3(sx, sy - 0.015, sz - 0.161), Vector3(0, 0, -1))
    end

    --- 纸箱：箱体 + 顶部胶带 + 食材标签
    ---@param sx number
    ---@param sy number
    ---@param sz number
    ---@param sw number
    ---@param sh number
    ---@param sd number
    local function AddCarton(sx, sy, sz, sw, sh, sd)
        U.Box(root, "Carton", Vector3(sw, sh, sd), mats.cardboard, Vector3(sx, sy, sz))
        -- 顶部封箱胶带
        U.Box(root, "CartonTape", Vector3(sw * 0.24, 0.006, sd + 0.004), mats.whitePaint,
            Vector3(sx, sy + sh / 2 + 0.002, sz), nil, false)
        -- 顶盖接缝
        U.Box(root, "CartonSeam", Vector3(0.005, 0.004, sd), mats.blackMetal,
            Vector3(sx, sy + sh / 2 + 0.004, sz), nil, false)
        Decals.Place(root, atlas, "label_carton", math.min(sh * 0.6, 0.2),
            Vector3(sx, sy, sz - sd / 2 - 0.004), Vector3(0, 0, -1))
    end

    --- 玻璃储物罐：内容物 + 玻璃罐 + 木盖 + 标签
    ---@param sx number
    ---@param sy number 罐体中心高度
    ---@param sz number
    ---@param contentMat Material
    ---@param labelName string
    local function AddCanister(sx, sy, sz, contentMat, labelName)
        U.Box(root, "CanisterContent", Vector3(0.125, 0.17, 0.105), contentMat, Vector3(sx, sy - 0.01, sz))
        local jar = root:CreateChild("Canister")
        jar.position = Vector3(sx, sy, sz)
        local jarModel = jar:CreateComponent("StaticModel")
        jarModel.model = ChamferBoxGeometry(0.16, 0.24, 0.14, 0.02):ToModel()
        jarModel.material = mats.glass
        jarModel.castShadows = false
        U.Box(root, "CanisterLid", Vector3(0.17, 0.03, 0.15), mats.woodDark, Vector3(sx, sy + 0.135, sz))
        Decals.Place(root, atlas, labelName, 0.07, Vector3(sx, sy - 0.01, sz - 0.072), Vector3(0, 0, -1))
    end

    -- 第一层：大米 / 面粉 / 黄豆 / 糖 / 盐
    AddRiceBag(8.95, 1.07, 7.68, "label_rice")
    AddRiceBag(9.45, 1.07, 7.68, "label_rice")
    AddRiceBag(9.95, 1.07, 7.68, "label_flour")
    AddRiceBag(10.45, 1.07, 7.68, "label_soy")
    AddCanister(10.95, 0.98, 7.68, mats.rice, "label_sugar")
    AddCanister(11.25, 0.98, 7.68, mats.porcelain, "label_salt")

    -- 第二层：生鲜纸箱 + 周转箱 + 红豆罐
    AddCarton(9.1, 1.65, 7.68, 0.62, 0.4, 0.42)
    AddCarton(9.95, 1.63, 7.68, 0.5, 0.36, 0.38)
    U.Box(root, "PantryCrate", Vector3(0.6, 0.32, 0.4), mats.plasticCrate, Vector3(10.75, 1.61, 7.68))
    U.Box(root, "PantryCrateRim", Vector3(0.62, 0.035, 0.42), mats.plasticCrate, Vector3(10.75, 1.78, 7.68))
    AddCanister(11.35, 1.57, 7.68, mats.foodRed, "label_bean")

    -- 第三层：米袋 + 纸箱 + 备用罐
    AddRiceBag(9.15, 2.21, 7.68, "label_rice")
    AddCarton(10.0, 2.19, 7.68, 0.56, 0.34, 0.4)
    AddCanister(10.75, 2.13, 7.68, mats.rice, "label_sugar")
    AddCanister(11.1, 2.13, 7.68, mats.foodRed, "label_bean")

    -- 底层猫窝：软垫 + 蜷着的小猫（收在货架进深内，避免穿过玻璃墙）
    local catX, catZ = 10.0, 7.60

    local bed = root:CreateChild("CatBed")
    bed.position = Vector3(catX, 0.04, catZ)
    local bedModel = bed:CreateComponent("StaticModel")
    bedModel.model = CylinderGeometry(0.34, 0.30, 0.08, 24):ToModel()
    bedModel.material = mats.clothDark
    bedModel.castShadows = true

    local cushion = root:CreateChild("CatCushion")
    cushion.position = Vector3(catX, 0.075, catZ)
    local cushionModel = cushion:CreateComponent("StaticModel")
    cushionModel.model = CylinderGeometry(0.27, 0.27, 0.05, 24):ToModel()
    cushionModel.material = mats.fabricCream
    cushionModel.castShadows = true

    -- 胖蓝猫：圆滚滚的身体 + 大圆脸
    local catBody = root:CreateChild("CatBody")
    catBody.position = Vector3(catX, 0.29, catZ)
    catBody.scale = Vector3(1.28, 0.92, 1.06)
    local catBodyModel = catBody:CreateComponent("StaticModel")
    catBodyModel.model = SphereGeometry(0.24, 22, 16):ToModel()
    catBodyModel.material = mats.catFur
    catBodyModel.castShadows = true

    local catHead = root:CreateChild("CatHead")
    catHead.position = Vector3(catX - 0.30, 0.41, catZ)
    local catHeadModel = catHead:CreateComponent("StaticModel")
    catHeadModel.model = SphereGeometry(0.16, 22, 16):ToModel()
    catHeadModel.material = mats.catFur
    catHeadModel.castShadows = true

    -- 浅色下巴
    local catChin = root:CreateChild("CatChin")
    catChin.position = Vector3(catX - 0.41, 0.34, catZ)
    catChin.scale = Vector3(0.65, 0.55, 0.85)
    local catChinModel = catChin:CreateComponent("StaticModel")
    catChinModel.model = SphereGeometry(0.11, 16, 12):ToModel()
    catChinModel.material = mats.catFurLight
    catChinModel.castShadows = true

    -- 耳朵 + 浅色内耳
    for _, dz in ipairs({ -0.085, 0.085 }) do
        local ear = root:CreateChild("CatEar")
        ear.position = Vector3(catX - 0.30, 0.545, catZ + dz)
        ear.rotation = Quaternion(dz > 0 and 16.0 or -16.0, Vector3.RIGHT)
        local earModel = ear:CreateComponent("StaticModel")
        earModel.model = CylinderGeometry(0.008, 0.07, 0.11, 10):ToModel()
        earModel.material = mats.catFur
        earModel.castShadows = true

        local inner = root:CreateChild("CatEarInner")
        inner.position = Vector3(catX - 0.315, 0.54, catZ + dz)
        inner.rotation = ear.rotation
        inner.scale = Vector3(1, 0.7, 1)
        local innerModel = inner:CreateComponent("StaticModel")
        innerModel.model = CylinderGeometry(0.005, 0.045, 0.08, 10):ToModel()
        innerModel.material = mats.catNose
        innerModel.castShadows = false
    end

    -- 琥珀色眼睛 + 黑瞳
    for _, dz in ipairs({ -0.062, 0.062 }) do
        local eyeBall = root:CreateChild("CatEye")
        eyeBall.position = Vector3(catX - 0.445, 0.44, catZ + dz)
        local eyeBallModel = eyeBall:CreateComponent("StaticModel")
        eyeBallModel.model = SphereGeometry(0.028, 12, 10):ToModel()
        eyeBallModel.material = mats.catEye
        eyeBallModel.castShadows = false

        local pupil = root:CreateChild("CatPupil")
        pupil.position = Vector3(catX - 0.464, 0.44, catZ + dz)
        pupil.scale = Vector3(0.6, 1.0, 1.0)
        local pupilModel = pupil:CreateComponent("StaticModel")
        pupilModel.model = SphereGeometry(0.014, 10, 8):ToModel()
        pupilModel.material = mats.catDark
        pupilModel.castShadows = false
    end

    -- 鼻子
    local catNose = root:CreateChild("CatNose")
    catNose.position = Vector3(catX - 0.47, 0.385, catZ)
    catNose.scale = Vector3(0.8, 0.7, 1.0)
    local catNoseModel = catNose:CreateComponent("StaticModel")
    catNoseModel.model = SphereGeometry(0.02, 10, 8):ToModel()
    catNoseModel.material = mats.catNose
    catNoseModel.castShadows = false

    -- 粗短尾巴绕在身侧
    for i = 0, 4 do
        local t = i / 4
        local ang = t * math.pi
        local tail = root:CreateChild("CatTail" .. i)
        tail.position = Vector3(catX + 0.03 + math.cos(ang) * 0.24, 0.17, catZ + math.sin(ang) * 0.24)
        local tailModel = tail:CreateComponent("StaticModel")
        tailModel.model = SphereGeometry(0.06 - t * 0.009, 12, 10):ToModel()
        tailModel.material = mats.catFur
        tailModel.castShadows = true
    end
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
    BuildKitchenWallpaper(root, mats, atlas)
    BuildEquipment(root, mats, atlas)
    BuildPantryCorner(root, mats, atlas)
    BuildDishStation(root, mats)
end

return Kitchen
