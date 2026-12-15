-- 开放式厨房（现代快餐）：玻璃隔断、两端可升降挡板门、点餐收银台、前台快餐槽、后墙灶台与炸炉
local U = require("Game.Util")
local Decals = require("Game.Decals")
local BraisedPork = require("Game.BraisedPork")
local BeefBalls = require("Game.BeefBalls")
local TomatoEgg = require("Game.TomatoEgg")
local Tray = require("Game.Tray")
local Dishes = require("Game.Dishes")

local Kitchen = {}

-- 各灶眼的火环节点（默认熄灭，牛肉丸炒锅使用时才点着）
---@type table<string, Node>
local gasFlames_ = {}

local GLASS_X = 6.0
local BASE_X = GLASS_X + 0.45
local SERVICE_X = GLASS_X - 0.35
local BACK_X = 11.5

-- 后墙菜板（勾起的猪脚落点）
local BOARD_Z = 3.9
-- 炖锅中心（勾猪脚时判断玩家是否靠近）
local STEW_Z = 2.6
local HOOK_NEAR_DIST = 2.4
-- 站到前台餐槽多近可以售卖/取餐
local COUNTER_NEAR_DIST = 2.4
-- 菜板上表面与猪脚整体缩放（贴板高度由 BraisedPork 按实际网格算）
local BOARD_TOP_Y = 1.010
local BOARD_TRAY_Y = 1.010
-- 继续剁下一只时，上一只的餐盘暂存在后墙台面（炒锅与炖锅之间）；盘心贴台面上表面
local TRAY_STAGE_Y = 0.962
local TRAY_STAGE_Z = 1.60
local TROTTER_SCALE = 1.1
local BOARD_OFFSETS = { 0.0, -0.09, 0.09, -0.18, 0.18 }
---@type integer
local boardPlaced_ = 0

-- 锅里冒的油泡（每帧缩放起伏）
---@type { node: Node, x: number, z: number, y: number, t: number, speed: number }[]
local stewBubbles_ = {}

-- 收银台面上一排餐盘槽（横向：z 方向更长），槽口与台面齐平，槽体下沉
local SLOT_COUNT = 8
local SLOT_HOLE_W = 0.55 -- 沿 x（进深）
local SLOT_HOLE_D = 0.55 -- 沿 z（左右横向），方形槽口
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

-- 道具用的贴图 PBR 材质（按贴图 + 粗糙度缓存，避免重复创建）
---@type table<string, Material>
local texturedMats_ = {}

---@param texturePath string
---@param roughness number
---@return Material
local function TexturedMaterial(texturePath, roughness)
    local key = texturePath .. "|" .. string.format("%.2f", roughness)
    local cached = texturedMats_[key]
    if cached ~= nil then
        return cached
    end
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    m:SetTexture(TU_DIFFUSE, cache:GetResource("Texture2D", texturePath))
    m:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.3, 0.3, 0.3, 1.0)))
    m:SetShaderParameter("Metallic", Variant(0.0))
    m:SetShaderParameter("Roughness", Variant(roughness))
    texturedMats_[key] = m
    return m
end

-- 备菜篮：水龙头左侧台面上的一排木条篮
local BASKET_CX = 11.45
local BASKET_CY = 0.962
local BASKET_R = 0.228
local BASKET_H = 0.15

---@param root Node
---@param mats GameMaterials
---@param name string
---@param cz number
local function BuildProduceBasket(root, mats, name, cz)
    local woodMat = TexturedMaterial("image/tex_basket_wood.png", 0.62)
    local bottom = root:CreateChild(name .. "Bottom")
    bottom.position = Vector3(BASKET_CX, BASKET_CY + 0.012, cz)
    local bm = bottom:CreateComponent("StaticModel")
    bm.model = CylinderGeometry(BASKET_R - 0.012, BASKET_R - 0.03, 0.024, 20):ToModel()
    bm.material = woodMat
    bm.castShadows = true

    for i = 0, 17 do
        local a = i * math.pi * 2.0 / 18.0
        local slat = root:CreateChild(name .. "Slat" .. i)
        slat.position = Vector3(BASKET_CX + math.sin(a) * BASKET_R,
            BASKET_CY + BASKET_H * 0.5 + 0.006, cz + math.cos(a) * BASKET_R)
        slat.rotation = Quaternion(math.deg(a), Vector3.UP)
        local sm = slat:CreateComponent("StaticModel")
        sm.model = ChamferBoxGeometry(0.058, BASKET_H, 0.012, 0.004):ToModel()
        sm.material = woodMat
        sm.castShadows = true
    end

    local rim = root:CreateChild(name .. "Rim")
    rim.position = Vector3(BASKET_CX, BASKET_CY + BASKET_H + 0.006, cz)
    rim.rotation = Quaternion(90, Vector3.RIGHT)
    local rm = rim:CreateComponent("StaticModel")
    rm.model = TorusGeometry(BASKET_R, 0.011, 8, 30):ToModel()
    rm.material = woodMat
    rm.castShadows = true
end

-- 长弯椒尺寸：15cm 长、约 4.4cm 粗、向后弯出 70°
local PEPPER_LEN = 0.15
local PEPPER_RAD = 0.022
local PEPPER_SWEEP = math.rad(70)
local PEPPER_ARC = PEPPER_LEN / PEPPER_SWEEP
local PEPPER_MID_X = PEPPER_ARC * (1.0 - math.cos(PEPPER_SWEEP * 0.5))
local PEPPER_MID_Z = PEPPER_ARC * math.sin(PEPPER_SWEEP * 0.5)

--- 真实长弯椒造型：细长、明显弯曲、带纵向棱、尖端收细的 3D 椒身
---@param root Node
---@return Model
local function BuildPepperModel(root)
    local prototype = root:CreateChild("PepperPrototype")
    local geometry = prototype:CreateComponent("CustomGeometry")
    geometry:BeginGeometry(0, TRIANGLE_LIST)

    local rings = 22
    local segs = 14

    ---@param v0 number
    ---@param v1 number
    ---@param k number
    ---@return number
    local function Mix(v0, v1, k)
        local t = k * k * (3.0 - 2.0 * k)
        return v0 + (v1 - v0) * t
    end

    --- 沿长度的粗细轮廓（0 蒂头 .. 1 尖端）
    ---@param t number
    ---@return number
    local function Profile(t)
        if t < 0.15 then
            return Mix(0.55, 0.86, t / 0.15)
        elseif t < 0.32 then
            return Mix(0.86, 1.00, (t - 0.15) / 0.17)
        elseif t < 0.60 then
            return Mix(1.00, 0.74, (t - 0.32) / 0.28)
        elseif t < 0.86 then
            return Mix(0.74, 0.34, (t - 0.60) / 0.26)
        end
        return Mix(0.34, 0.03, (t - 0.86) / 0.14)
    end

    ---@param t number
    ---@return Vector3
    local function Center(t)
        local phi = PEPPER_SWEEP * t
        return Vector3(PEPPER_ARC * (1.0 - math.cos(phi)) - PEPPER_MID_X, 0.0,
            PEPPER_ARC * math.sin(phi) - PEPPER_MID_Z)
    end

    ---@param t number
    ---@return Vector3
    local function Tangent(t)
        local phi = PEPPER_SWEEP * t
        return Vector3(math.sin(phi), 0.0, math.cos(phi))
    end

    ---@param t number
    ---@param a number
    ---@return Vector3
    local function Surface(t, a)
        local phi = PEPPER_SWEEP * t
        local rr = PEPPER_RAD * Profile(t) * (1.0 + 0.09 * math.cos(3.0 * a + 0.5))
        local side = Vector3(math.cos(phi), 0.0, -math.sin(phi))
        local c = Center(t)
        return Vector3(c.x + side.x * math.cos(a) * rr, math.sin(a) * rr,
            c.z + side.z * math.cos(a) * rr)
    end

    ---@param t number
    ---@param a number
    ---@return Vector3
    local function SurfaceNormal(t, a)
        local phi = PEPPER_SWEEP * t
        local side = Vector3(math.cos(phi), 0.0, -math.sin(phi))
        return Vector3(side.x * math.cos(a), math.sin(a), side.z * math.cos(a))
    end

    ---@param t number
    ---@param a number
    ---@param u number
    local function Vertex(t, a, u)
        geometry:DefineVertex(Surface(t, a))
        geometry:DefineNormal(SurfaceNormal(t, a))
        geometry:DefineTexCoord(Vector2(u, t))
    end

    for j = 0, rings - 1 do
        local t0 = j / rings
        local t1 = (j + 1) / rings
        for i = 0, segs - 1 do
            local a0 = i / segs * math.pi * 2.0
            local a1 = (i + 1) / segs * math.pi * 2.0
            local u0 = i / segs
            local u1 = (i + 1) / segs
            Vertex(t0, a0, u0); Vertex(t0, a1, u1); Vertex(t1, a0, u0)
            Vertex(t1, a0, u0); Vertex(t0, a1, u1); Vertex(t1, a1, u1)
        end
    end

    -- 蒂头端盖（朝 -切线）
    local rootCenter = Center(0.0)
    local rootNormal = -Tangent(0.0)
    for i = 0, segs - 1 do
        local a0 = i / segs * math.pi * 2.0
        local a1 = (i + 1) / segs * math.pi * 2.0
        geometry:DefineVertex(rootCenter)
        geometry:DefineNormal(rootNormal)
        geometry:DefineTexCoord(Vector2(0.5, 0.5))
        geometry:DefineVertex(Surface(0.0, a1))
        geometry:DefineNormal(rootNormal)
        geometry:DefineTexCoord(Vector2(0.5, 0.5))
        geometry:DefineVertex(Surface(0.0, a0))
        geometry:DefineNormal(rootNormal)
        geometry:DefineTexCoord(Vector2(0.5, 0.5))
    end

    -- 尖端端盖
    local tipCenter = Center(1.0)
    local tipNormal = Tangent(1.0)
    for i = 0, segs - 1 do
        local a0 = i / segs * math.pi * 2.0
        local a1 = (i + 1) / segs * math.pi * 2.0
        geometry:DefineVertex(tipCenter)
        geometry:DefineNormal(tipNormal)
        geometry:DefineTexCoord(Vector2(0.5, 0.5))
        geometry:DefineVertex(Surface(1.0, a0))
        geometry:DefineNormal(tipNormal)
        geometry:DefineTexCoord(Vector2(0.5, 0.5))
        geometry:DefineVertex(Surface(1.0, a1))
        geometry:DefineNormal(tipNormal)
        geometry:DefineTexCoord(Vector2(0.5, 0.5))
    end

    geometry:Commit()
    local model = Model:new()
    geometry:FillModel(model)
    prototype:Remove()
    return model
end

--- 水龙头左侧台面：西红柿、青椒、洋葱各一篮（真实表皮贴图的 3D 蔬菜）
---@param root Node
---@param mats GameMaterials
local function BuildProduceBaskets(root, mats)
    local basketZ = { 5.30, 5.92, 6.54 }
    BuildProduceBasket(root, mats, "TomatoBasket", basketZ[1])
    BuildProduceBasket(root, mats, "PepperBasket", basketZ[2])
    BuildProduceBasket(root, mats, "OnionBasket", basketZ[3])

    local tomatoMat = TexturedMaterial("image/tex_tomato_skin.png", 0.35)
    local pepperMat = TexturedMaterial("image/tex_pepper_skin.png", 0.30)
    local onionMat = TexturedMaterial("image/tex_onion_skin.png", 0.38)

    ---@param name string
    ---@param model Model
    ---@param mat Material
    ---@param x number
    ---@param y number
    ---@param z number
    ---@param sx number
    ---@param sy number
    ---@param sz number
    ---@param yaw number
    ---@param tilt number
    local function Place(name, model, mat, x, y, z, sx, sy, sz, yaw, tilt)
        local n = root:CreateChild(name)
        n.position = Vector3(x, y, z)
        n.scale = Vector3(sx, sy, sz)
        n.rotation = Quaternion(yaw, Vector3.UP) * Quaternion(tilt, Vector3.RIGHT)
        local sm = n:CreateComponent("StaticModel")
        sm.model = model
        sm.material = mat
        sm.castShadows = true
    end

    -- 西红柿：番茄皮贴图的球体 + 绿蒂
    local tomatoModel = SphereGeometry(1, 18, 14):ToModel()
    local calyxModel = ConeGeometry(0.020, 0.012, 8):ToModel()
    local tomatoOffsets = {
        { -0.095, -0.045 }, { -0.020, -0.105 }, { 0.075, -0.070 },
        { 0.115, 0.035 }, { 0.040, 0.105 }, { -0.055, 0.095 },
        { -0.125, 0.030 }, { 0.000, -0.020 },
    }
    for i, o in ipairs(tomatoOffsets) do
        local y = BASKET_CY + 0.090 + (i % 3) * 0.012
        local r = 0.042 + (i % 2) * 0.004
        Place("Tomato" .. i, tomatoModel, tomatoMat,
            BASKET_CX + o[1], y, basketZ[1] + o[2], r, r * 0.90, r, i * 37.0, 0)
        Place("TomatoCalyx" .. i, calyxModel, mats.leaf,
            BASKET_CX + o[1], y + r * 0.84, basketZ[1] + o[2], 1, 1, 1, i * 43.0, 0)
    end
    Place("TomatoTop", tomatoModel, tomatoMat,
        BASKET_CX + 0.005, BASKET_CY + 0.150, basketZ[1] - 0.005,
        0.044, 0.040, 0.044, 20, 0)

    -- 青椒：长条弯椒模型 + 短蒂
    local pepperModel = BuildPepperModel(root)
    local pepperStemModel = CylinderGeometry(0.007, 0.009, 0.020, 8):ToModel()
    local pepperSpots = {
        { -0.095, -0.065, 15 }, { -0.010, -0.105, -38 }, { 0.090, -0.065, 58 },
        { 0.118, 0.035, -52 }, { 0.032, 0.100, 12 }, { -0.082, 0.082, -70 },
        { -0.122, 0.010, 42 }, { 0.008, 0.000, 96 },
    }
    local startX = -PEPPER_MID_X
    local startZ = -PEPPER_MID_Z
    for i, o in ipairs(pepperSpots) do
        local y = BASKET_CY + 0.050 + (i % 3) * 0.012
        local yaw = o[3]
        local rot = Quaternion(yaw, Vector3.UP)
        Place("Pepper" .. i, pepperModel, pepperMat,
            BASKET_CX + o[1], y, basketZ[2] + o[2], 1, 1, 1, yaw, 0)
        local stemOffset = rot * Vector3(startX - 0.006, 0.0, startZ - 0.004)
        Place("PepperStem" .. i, pepperStemModel, mats.leaf,
            BASKET_CX + o[1] + stemOffset.x, y, basketZ[2] + o[2] + stemOffset.z,
            1, 1, 1, yaw, 90)
    end
    -- 顶层再压两只，堆出满篮的感觉
    Place("PepperTopA", pepperModel, pepperMat,
        BASKET_CX - 0.030, BASKET_CY + 0.098, basketZ[2] + 0.040, 1, 1, 1, 130, 0)
    Place("PepperTopB", pepperModel, pepperMat,
        BASKET_CX + 0.040, BASKET_CY + 0.104, basketZ[2] - 0.030, 1, 1, 1, -55, 0)

    -- 洋葱：紫皮贴图的球体 + 干枯尖
    local onionModel = SphereGeometry(1, 18, 14):ToModel()
    local onionTipModel = ConeGeometry(0.014, 0.034, 8):ToModel()
    local onionOffsets = {
        { -0.095, -0.055 }, { -0.015, -0.100 }, { 0.080, -0.070 },
        { 0.110, 0.035 }, { 0.035, 0.100 }, { -0.060, 0.090 }, { -0.115, 0.020 },
    }
    for i, o in ipairs(onionOffsets) do
        local y = BASKET_CY + 0.093 + (i % 3) * 0.013
        local r = 0.048 + (i % 2) * 0.004
        Place("Onion" .. i, onionModel, onionMat,
            BASKET_CX + o[1], y, basketZ[3] + o[2], r, r * 0.90, r, i * 47.0, 0)
        Place("OnionTip" .. i, onionTipModel, mats.woodLight,
            BASKET_CX + o[1], y + r * 0.92, basketZ[3] + o[2], 1, 1, 1, 0, 0)
    end
    Place("OnionTop", onionModel, onionMat,
        BASKET_CX + 0.010, BASKET_CY + 0.152, basketZ[3] - 0.010,
        0.050, 0.045, 0.050, 30, 0)
end

--- 灶台上方后墙的两层木架：油盐酱醋瓶瓶罐罐
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildSpiceWall(root, mats, atlas)
    local wallX = 11.86
    local shelfYs = { 1.60, 2.12 }
    for i, y in ipairs(shelfYs) do
        U.Box(root, "SpiceShelf" .. i, Vector3(0.22, 0.038, 3.0), mats.woodDark,
            Vector3(wallX, y, 0))
        for j, bz in ipairs({ -1.32, -0.44, 0.44, 1.32 }) do
            U.Box(root, "SpiceShelfBracket" .. i .. "_" .. j, Vector3(0.035, 0.12, 0.035),
                mats.blackMetal, Vector3(wallX - 0.075, y - 0.08, bz))
        end
    end

    --- 瓶子：圆柱瓶身 + 细颈 + 瓶盖
    ---@param name string
    ---@param shelfY number
    ---@param z number
    ---@param bodyMat Material
    ---@param capMat Material
    ---@param r number
    ---@param h number
    ---@param label? string
    local function Bottle(name, shelfY, z, bodyMat, capMat, r, h, label)
        local baseY = shelfY + 0.019
        local body = root:CreateChild(name)
        body.position = Vector3(wallX, baseY + h * 0.5, z)
        local bm = body:CreateComponent("StaticModel")
        bm.model = CylinderGeometry(r, r * 1.05, h, 16):ToModel()
        bm.material = bodyMat
        bm.castShadows = true

        local neckH = h * 0.28
        local neck = root:CreateChild(name .. "Neck")
        neck.position = Vector3(wallX, baseY + h + neckH * 0.5 - 0.008, z)
        local nm = neck:CreateComponent("StaticModel")
        nm.model = CylinderGeometry(r * 0.42, r * 0.55, neckH, 14):ToModel()
        nm.material = bodyMat
        nm.castShadows = true

        local cap = root:CreateChild(name .. "Cap")
        cap.position = Vector3(wallX, baseY + h + neckH - 0.002, z)
        local cm = cap:CreateComponent("StaticModel")
        cm.model = CylinderGeometry(r * 0.46, r * 0.46, 0.024, 14):ToModel()
        cm.material = capMat
        cm.castShadows = true

        if label ~= nil then
            Decals.Place(root, atlas, label, r * 0.95,
                Vector3(wallX - r * 1.05 - 0.002, baseY + h * 0.48, z), Vector3(-1, 0, 0))
        end
    end

    --- 罐子：圆筒罐身 + 盖子
    ---@param name string
    ---@param shelfY number
    ---@param z number
    ---@param bodyMat Material
    ---@param lidMat Material
    ---@param r number
    ---@param h number
    ---@param label? string
    local function Jar(name, shelfY, z, bodyMat, lidMat, r, h, label)
        local baseY = shelfY + 0.019
        local body = root:CreateChild(name)
        body.position = Vector3(wallX, baseY + h * 0.5, z)
        local bm = body:CreateComponent("StaticModel")
        bm.model = CylinderGeometry(r, r * 0.94, h, 18):ToModel()
        bm.material = bodyMat
        bm.castShadows = true

        local lid = root:CreateChild(name .. "Lid")
        lid.position = Vector3(wallX, baseY + h + 0.010, z)
        local lm = lid:CreateComponent("StaticModel")
        lm.model = CylinderGeometry(r + 0.004, r + 0.004, 0.020, 18):ToModel()
        lm.material = lidMat
        lm.castShadows = true

        if label ~= nil then
            Decals.Place(root, atlas, label, r * 0.88,
                Vector3(wallX - r - 0.002, baseY + h * 0.45, z), Vector3(-1, 0, 0))
        end
    end

    local darkGlass = TexturedMaterial("image/tex_dark_glass.png", 0.16)
    local amberGlass = TexturedMaterial("image/tex_amber_glass.png", 0.14)

    local lowerY = shelfYs[1]
    Bottle("SpiceSoy", lowerY, -1.38, darkGlass, mats.accentRed, 0.036, 0.20, "label_soy_sauce")
    Bottle("SpiceVinegar", lowerY, -1.02, mats.porcelain, mats.woodLight, 0.033, 0.18, "label_vinegar")
    Bottle("SpiceOil", lowerY, -0.66, amberGlass, mats.steel, 0.040, 0.22, "label_oil")
    Jar("SpiceChiliOil", lowerY, -0.26, mats.glass, mats.accentRed, 0.052, 0.13, "label_chili_oil")
    Bottle("SpiceWine", lowerY, 0.10, darkGlass, mats.woodLight, 0.032, 0.18, "label_wine")
    Jar("SpiceSalt", lowerY, 0.48, mats.porcelain, mats.steel, 0.055, 0.11, "label_salt")
    Bottle("SpiceSesameOil", lowerY, 0.86, amberGlass, mats.blackMetal, 0.034, 0.16, "label_oil")
    Jar("SpiceSugar", lowerY, 1.20, mats.glass, mats.woodLight, 0.050, 0.12, "label_sugar")
    Bottle("SpicePepper", lowerY, 1.44, darkGlass, mats.blackMetal, 0.030, 0.13, "label_pepper")

    local upperY = shelfYs[2]
    Jar("SpiceStarAnise", upperY, -1.32, mats.porcelain, mats.steel, 0.045, 0.10, "label_star_anise")
    Jar("SpiceCinnamon", upperY, -0.96, mats.glass, mats.woodLight, 0.045, 0.11, "label_cinnamon")
    Jar("SpiceChiliFlake", upperY, -0.60, mats.porcelain, mats.accentRed, 0.050, 0.12, "label_chili_flake")
    Bottle("SpiceSoyLight", upperY, -0.20, darkGlass, mats.steel, 0.030, 0.15, "label_soy_sauce")
    Jar("SpicePepperCorn", upperY, 0.16, mats.glass, mats.blackMetal, 0.045, 0.10, "label_pepper")
    Jar("SpiceSugarCube", upperY, 0.52, mats.porcelain, mats.steel, 0.050, 0.11, "label_sugar")
    Bottle("SpiceRiceWine", upperY, 0.90, mats.porcelain, mats.woodLight, 0.033, 0.17, "label_wine")
    Jar("SpiceSeasoning", upperY, 1.28, mats.glass, mats.accentRed, 0.048, 0.12, "label_seasoning")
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

    -- 燃气灶头：台面嵌板 + 炉头 + 铜盖 + 锅架 + 蓝色火环 + 前脸控制条与旋钮
    local STOVE_TOP = 0.963
    ---@param z number
    ---@param big boolean 炖锅用大灶头
    local function BuildGasBurner(z, big)
        local tag = string.format("%.2f", z)
        local plateSize = big and 0.92 or 0.56
        U.Box(root, "GasPlate" .. tag, Vector3(plateSize, 0.016, plateSize), mats.darkSteel,
            Vector3(BACK_X, STOVE_TOP - 0.008, z))

        local burnerR = big and 0.15 or 0.10
        local burner = root:CreateChild("GasBurnerHead" .. tag)
        burner.position = Vector3(BACK_X, STOVE_TOP + 0.014, z)
        local burnerModel = burner:CreateComponent("StaticModel")
        burnerModel.model = CylinderGeometry(burnerR, burnerR * 0.85, 0.028, 28):ToModel()
        burnerModel.material = mats.blackMetal
        burnerModel.castShadows = true

        local cap = root:CreateChild("GasBurnerCap" .. tag)
        cap.position = Vector3(BACK_X, STOVE_TOP + 0.032, z)
        local capModel = cap:CreateComponent("StaticModel")
        capModel.model = CylinderGeometry(burnerR * 0.55, burnerR * 0.55, 0.012, 24):ToModel()
        capModel.material = mats.steelDark
        capModel.castShadows = true

        -- 蓝色火环：比锅底略大，沿锅底露一圈
        local flameR = big and 0.415 or 0.215
        local flame = root:CreateChild("GasFlame" .. tag)
        flame.position = Vector3(BACK_X, STOVE_TOP + 0.026, z)
        local flameModel = flame:CreateComponent("StaticModel")
        flameModel.model = CylinderGeometry(flameR, flameR, big and 0.02 or 0.014, 40, 1, true):ToModel()
        flameModel.material = mats.gasFlame
        flameModel.castShadows = false
        -- 默认熄火，只有正在使用的灶眼才点着
        flame:SetDeepEnabled(false)
        gasFlames_[tag] = flame

        -- 锅架：四根辐射臂
        local armLen = big and 0.9 or 0.5
        for i = 0, 3 do
            local arm = root:CreateChild("GasGrate" .. tag .. "_" .. tostring(i))
            arm.position = Vector3(BACK_X, STOVE_TOP + 0.034, z)
            arm.rotation = Quaternion(90.0 * i, Vector3.UP)
            local armModel = arm:CreateComponent("StaticModel")
            armModel.model = ChamferBoxGeometry(armLen, 0.018, 0.05, 0.005):ToModel()
            armModel.material = mats.darkSteel
            armModel.castShadows = true
        end

        -- 前脸控制条 + 两个旋钮
        U.Box(root, "GasControl" .. tag,
            Vector3(0.02, big and 0.16 or 0.12, big and 0.62 or 0.42), mats.darkSteel,
            Vector3(BACK_X - 0.415, 0.86, z))
        local knobOffsets = big and { -0.15, 0.15 } or { -0.10, 0.10 }
        for k, dz in ipairs(knobOffsets) do
            local knob = root:CreateChild("GasKnob" .. tag .. "_" .. tostring(k))
            knob.position = Vector3(BACK_X - 0.445, 0.86, z + dz)
            knob.rotation = Quaternion(90.0, Vector3.FORWARD)
            local knobModel = knob:CreateComponent("StaticModel")
            knobModel.model = CylinderGeometry(0.038, 0.042, 0.03, 18):ToModel()
            knobModel.material = mats.blackMetal
            knobModel.castShadows = true
            -- 旋钮正面的指向标，便于看出开关
            U.Box(root, "GasKnobMark" .. tag .. "_" .. tostring(k),
                Vector3(0.008, 0.03, 0.012), mats.stainless,
                Vector3(BACK_X - 0.462, 0.86, z + dz))
        end
    end

    -- 后墙台面上的两口炒锅：两口分别由牛肉丸、番茄炒蛋模块自建（颠锅时整体起伏）
    for _, z in ipairs({ -0.7, 0.7 }) do
        BuildGasBurner(z, false)
    end

    -- 菜板放到后墙台面上（卤猪脚和番茄炒蛋共用这块最左侧的菜板）
    U.Box(root, "CuttingBoard", Vector3(0.62, 0.05, 0.95), mats.woodLight, Vector3(BACK_X, 0.985, BOARD_Z))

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

    -- 灶台边的放料夹子（插在不锈钢筒里）；靠前摆，给暂存的餐盘留出台面
    local tongsX, tongsZ = 11.3, 1.15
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
    local stewCz = STEW_Z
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

    -- 炖锅下面的大燃气灶头
    BuildGasBurner(stewCz, true)

    -- 猪脚汤贴图
    local bw, bh = 256, 256
    local broth = Image.new()
    broth:SetSize(bw, bh, 4)
    local bcx, bcy = bw / 2, bh / 2

    for y = 0, bh - 1 do
        for x = 0, bw - 1 do
            local r, g, b = 0.3, 0.17, 0.1
            -- 大块油膜：低频起伏，避免规则小圆点
            local oil = math.sin(x * 0.055 + y * 0.041) * 0.62 + math.sin(y * 0.093 - x * 0.027) * 0.48
            if oil > 0.72 then
                local k = math.min(1.0, (oil - 0.72) * 2.2)
                r, g, b = r + 0.26 * k, g + 0.16 * k, b + 0.05 * k
            elseif oil < -0.62 then
                local k = math.min(1.0, (-oil - 0.62) * 2.0)
                r, g, b = r - 0.10 * k, g - 0.055 * k, b - 0.03 * k
            end
            local grain = math.sin(x * 1.7 + y * 2.3) * 0.5 + 0.5
            r = r + grain * 0.035
            g = g + grain * 0.025
            b = b + grain * 0.015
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

    -- 猪脚块：外皮、肉、骨头（汤面只保留油花和卤汁底色，实体猪脚用真模型）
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

    -- 卤汁沸腾：汤面持续翻滚冒油泡
    stewBubbles_ = {}
    for i = 1, 20 do
        local ang = i * 2.39996
        local rad = 0.05 + (i % 7) * 0.045
        local bx = stewCx + math.cos(ang) * rad
        local bz = stewCz + math.sin(ang) * rad
        local bubble = root:CreateChild("BrothBubble" .. tostring(i))
        bubble:AddTag("NoStaticMerge")
        bubble:AddTag("NoCollision")
        bubble.position = Vector3(bx, 1.378, bz)
        local comp = bubble:CreateComponent("StaticModel")
        local geo = CircleGeometry(0.014 + (i % 4) * 0.006, 10)
        geo:ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
        comp.model = geo:ToModel()
        comp.material = mats.brothBubble
        comp.castShadows = false
        stewBubbles_[#stewBubbles_ + 1] = {
            node = bubble,
            x = bx,
            z = bz,
            y = 1.378,
            t = (i * 0.137) % 1.0,
            speed = 0.55 + (i % 5) * 0.12,
        }
    end

    -- 锅里堆着的整只卤猪脚：横放的都让侧面朝外、蹄口朝前，骨头断面朝两侧
    -- 每只都是独立节点（NoStaticMerge），后续可以用铁钩勾起、搬到菜板上剁。
    BraisedPork.Spawn(root, "StewTrotterA",
        Vector3(stewCx - 0.08, 1.395, stewCz - 0.24),
        Quaternion(90, Vector3.RIGHT), TROTTER_SCALE)
    BraisedPork.Spawn(root, "StewTrotterB",
        Vector3(stewCx + 0.06, 1.415, stewCz + 0.18),
        Quaternion(-90, Vector3.RIGHT), TROTTER_SCALE)
    BraisedPork.Spawn(root, "StewTrotterC",
        Vector3(stewCx - 0.16, 1.405, stewCz - 0.10),
        Quaternion(90, Vector3.RIGHT), TROTTER_SCALE)
    -- 斜靠着的一只：蹄口朝上，整只轮廓露在汤面之上
    BraisedPork.Spawn(root, "StewTrotterD",
        Vector3(stewCx - 0.10, 1.340, stewCz + 0.08),
        Quaternion(-18, Vector3.UP) * Quaternion(35, Vector3.RIGHT), TROTTER_SCALE)
    BraisedPork.Spawn(root, "StewTrotterE",
        Vector3(stewCx + 0.14, 1.388, stewCz + 0.02),
        Quaternion(-90, Vector3.RIGHT), TROTTER_SCALE)

    -- 汤面上点缀两根干辣椒
    local chiliSpots = {
        { x = stewCx + 0.14, z = stewCz - 0.14, yaw = 20.0 },
        { x = stewCx - 0.04, z = stewCz + 0.25, yaw = -35.0 },
    }
    for i, c in ipairs(chiliSpots) do
        local chili = root:CreateChild("StewChili" .. i)
        chili:AddTag("NoStaticMerge")
        chili.position = Vector3(c.x, 1.383, c.z)
        chili.rotation = Quaternion(c.yaw, Vector3.UP) * Quaternion(90, Vector3.RIGHT)
        local cm = chili:CreateComponent("StaticModel")
        cm.model = ConeGeometry(0.014, 0.075, 10):ToModel()
        cm.material = mats.foodRed
        cm.castShadows = true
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

    -- 水龙头左侧台面：三篮备菜；灶台上方后墙：调料架与瓶罐
    BuildProduceBaskets(root, mats)
    BuildSpiceWall(root, mats, atlas)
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

    -- 底层猫窝：一只钢丝网盆，盆里放软垫（蓝猫的床，猫由 Cat 模块驱动）
    local catX, catZ = 9.0, 7.60
    local wireMat = mats.blackMetal

    --- 盆身的水平钢丝圈
    ---@param y number
    ---@param radius number
    ---@param wire number
    local function AddBasketRing(y, radius, wire)
        local node = root:CreateChild("CatBasketRing")
        node.position = Vector3(catX, y, catZ)
        node.rotation = Quaternion(90, Vector3.RIGHT)
        local model = node:CreateComponent("StaticModel")
        model.model = TorusGeometry(radius, wire, 6, 28):ToModel()
        model.material = wireMat
        model.castShadows = true
    end

    -- 盆身下窄上宽，盆沿比盆底粗一点
    local bottomR, topR = 0.26, 0.342
    local bottomY, topY = 0.014, 0.204
    AddBasketRing(bottomY, bottomR, 0.005)
    AddBasketRing(0.062, 0.282, 0.0045)
    AddBasketRing(0.108, 0.298, 0.0045)
    AddBasketRing(0.154, 0.318, 0.0045)
    AddBasketRing(topY, topR, 0.007)

    -- 竖向钢丝：绕一圈把盆底和盆沿连起来
    local strutHeight = topY - bottomY
    local strutSlant = topR - bottomR
    local strutLen = math.sqrt(strutHeight * strutHeight + strutSlant * strutSlant)
    local strutTilt = math.deg(math.atan(strutSlant / strutHeight))
    local midR = (bottomR + topR) * 0.5
    for i = 0, 15 do
        local a = i * math.pi * 2.0 / 16.0
        local sx = math.sin(a)
        local sz = math.cos(a)
        local node = root:CreateChild("CatBasketWire")
        node.position = Vector3(catX + sx * midR, (bottomY + topY) * 0.5, catZ + sz * midR)
        node.rotation = Quaternion(strutTilt, Vector3(sz, 0, -sx))
        local model = node:CreateComponent("StaticModel")
        model.model = CylinderGeometry(0.0042, 0.0042, strutLen, 6):ToModel()
        model.material = wireMat
        model.castShadows = true
    end

    -- 盆里的软垫，垫面高度对齐 Cat.BED_TOP
    local cushion = root:CreateChild("CatCushion")
    cushion.position = Vector3(catX, 0.06, catZ)
    local cushionModel = cushion:CreateComponent("StaticModel")
    cushionModel.model = CylinderGeometry(0.27, 0.27, 0.08, 28):ToModel()
    cushionModel.material = mats.fabricCream
    cushionModel.castShadows = true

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

--- 用铁钩从锅里勾一只卤猪脚放到菜板上（按钮触发）
function Kitchen.HookTrotter()
    if not Kitchen.CanHookTrotter() then
        return
    end
    -- 上一只已经剁好的切块先装盘、把盘子挪到台面暂存位，空出菜板放新猪脚。
    -- 盘子不端起，玩家点「离开」时才端走。
    if BraisedPork.ChoppedPieceCount() > 0 then
        Kitchen.PlateTrotter()
        Tray.MoveOnBoard(Vector3(BACK_X, TRAY_STAGE_Y, TRAY_STAGE_Z))
    end
    local index = boardPlaced_ + 1
    local offset = BOARD_OFFSETS[math.min(index, #BOARD_OFFSETS)] or 0.0
    -- 猪脚以切口端为轴心，pivot 放在菜板中心偏 -Z 半个身位，整只正好居中
    local target = Vector3(BACK_X + offset, BraisedPork.RestY(BOARD_TOP_Y, TROTTER_SCALE), BOARD_Z - 0.160)
    if BraisedPork.HookNext(target, Quaternion(90, Vector3.RIGHT)) then
        boardPlaced_ = boardPlaced_ + 1
    end
end

--- 把菜板上已经剁好的切块装进餐盘（点「离开」时调用）
---@return boolean
function Kitchen.PlateTrotter()
    if BraisedPork.ChoppedPieceCount() == 0 then
        return false
    end
    local trayNode = Tray.BeginOnBoard(Vector3(BACK_X, BOARD_TRAY_Y, BOARD_Z))
    if trayNode == nil then
        return false
    end
    BraisedPork.PlatePieces(trayNode)
    return true
end

--- 玩家是否已经走到炖锅旁，可以勾取猪脚
---@param pos Vector3
---@return boolean
function Kitchen.IsNearTrotter(pos)
    local dx = pos.x - BACK_X
    local dz = pos.z - STEW_Z
    return dx * dx + dz * dz <= HOOK_NEAR_DIST * HOOK_NEAR_DIST
end

--- 玩家是否站在前台餐槽旁（可以售卖/取餐）
---@param pos Vector3
---@return boolean
function Kitchen.IsNearCounter(pos)
    local dx = pos.x - BASE_X
    for _, hole in ipairs(SLOT_HOLES) do
        local dz = pos.z - hole.cz
        if dx * dx + dz * dz <= COUNTER_NEAR_DIST * COUNTER_NEAR_DIST then
            return true
        end
    end
    return false
end

--- 是否可以再勾一只猪脚（菜板空闲、没有待端的餐盘）
---@return boolean
function Kitchen.CanHookTrotter()
    -- 案板上已有装好切块的餐盘也允许继续勾：餐盘会继续复用
    return not Tray.IsBusy() and BraisedPork.CanHook()
end

--- 离开剁切台时清理案板（没剁的放回锅里）
function Kitchen.ResetBoardTrotters()
    BraisedPork.ResetBoardTrotters()
end

--- 菜板上还没装盘的切块数量
---@return integer
function Kitchen.ChoppedPieceCount()
    return BraisedPork.ChoppedPieceCount()
end

--- 取消还没落刀的剁切
function Kitchen.CancelChop()
    BraisedPork.CancelChop()
end

--- 用菜刀把菜板上的整只卤猪脚剁成几段
function Kitchen.ChopTrotter()
    if Tray.IsBusy() then
        return
    end
    BraisedPork.ChopNext(BOARD_TOP_Y)
end

--- 当前剁切进度（已剁节数 / 总节数 / 是否有可剁的整只猪脚）
---@return integer filled
---@return integer total
---@return boolean active
function Kitchen.GetChopProgress()
    return BraisedPork.GetChopProgress()
end

--- 手打牛肉丸是否正在进行
---@return boolean
function Kitchen.IsBeefBallsActive()
    return BeefBalls.IsActive()
end

--- 番茄炒鸡蛋是否正在进行
---@return boolean
function Kitchen.IsTomatoEggActive()
    return TomatoEgg.IsActive()
end

--- 是否有一只卤猪脚正被勾向菜板
---@return boolean
function Kitchen.IsHookingTrotter()
    return BraisedPork.IsMoving()
end

--- 玩家是否站在后排灶台 / 共用菜板这一带（统一「炒菜」入口）
---@param pos Vector3
---@return boolean
function Kitchen.IsNearCooking(pos)
    if pos.x < 8.2 then
        return false
    end
    return pos.z >= -1.8 and pos.z <= 5.2
end

--- 玩家是否站在手打牛肉丸操作台旁
---@param pos Vector3
---@return boolean
function Kitchen.IsNearBeefBalls(pos)
    return BeefBalls.IsNear(pos)
end

--- 是否可以开始一板手打牛肉丸
---@return boolean
function Kitchen.CanStartBeefBalls()
    return BeefBalls.CanStart() and not TomatoEgg.IsActive()
end

--- 开始捶打
function Kitchen.StartBeefBalls()
    if not Kitchen.CanStartBeefBalls() then
        return
    end
    BeefBalls.Start()
end

--- 捶打一次
function Kitchen.BeatBeef()
    BeefBalls.Beat()
end

--- 挤出一颗生丸
function Kitchen.SqueezeBeefBall()
    BeefBalls.Squeeze()
end

--- 勺子把丸子挖进温水
function Kitchen.ScoopBeefBalls()
    BeefBalls.Scoop()
end

--- 在旁边的炒锅里颠一次锅
function Kitchen.TossBeefBalls()
    BeefBalls.Toss()
end

--- 手打牛肉丸当前阶段与进度
---@return string phase
---@return integer filled
---@return integer total
function Kitchen.GetBeefProgress()
    return BeefBalls.GetProgress()
end

--- 勺子下温水动画是否正在进行
---@return boolean
function Kitchen.IsBeefScooping()
    return BeefBalls.IsScooping()
end

--- 丸子是否正在飞进炒锅
---@return boolean
function Kitchen.IsBeefWokLoading()
    return BeefBalls.IsWokLoading()
end

--- 进锅/颠锅动画是否正在进行
---@return boolean
function Kitchen.IsBeefTossBusy()
    return BeefBalls.IsTossBusy()
end

--- 离开操作台：清掉没做完的半成品
function Kitchen.CancelBeefBalls()
    BeefBalls.Cancel()
end

--- 玩家是否站在番茄炒鸡蛋操作台旁
---@param pos Vector3
---@return boolean
function Kitchen.IsNearTomatoEgg(pos)
    return TomatoEgg.IsNear(pos)
end

--- 玩家离牛肉丸操作台的距离平方（两个台子都在后墙时用来择近显示开始按钮）
---@param pos Vector3
---@return number
function Kitchen.BeefBallsSqrDistance(pos)
    return BeefBalls.SqrDistance(pos)
end

--- 玩家离番茄炒鸡蛋操作台的距离平方
---@param pos Vector3
---@return number
function Kitchen.TomatoEggSqrDistance(pos)
    return TomatoEgg.SqrDistance(pos)
end

--- 是否可以开始做番茄炒鸡蛋
---@return boolean
function Kitchen.CanStartTomatoEgg()
    return TomatoEgg.CanStart() and not BeefBalls.IsActive()
end

--- 开始做番茄炒鸡蛋
---@return boolean
function Kitchen.StartTomatoEgg()
    if not Kitchen.CanStartTomatoEgg() then
        return false
    end
    return TomatoEgg.Start()
end

--- 切一刀番茄
---@return boolean
function Kitchen.CutTomato()
    return TomatoEgg.Cut()
end

--- 在炒锅里颠一次锅
---@return boolean
function Kitchen.TossTomatoEgg()
    return TomatoEgg.Toss()
end

--- 番茄炒鸡蛋当前阶段与进度
---@return string phase
---@return integer filled
---@return integer total
function Kitchen.GetTomatoEggProgress()
    return TomatoEgg.GetProgress()
end

--- 切番茄动画是否正在进行
---@return boolean
function Kitchen.IsTomatoEggCutting()
    return TomatoEgg.IsCutting()
end

--- 食材是否正在飞进炒锅
---@return boolean
function Kitchen.IsTomatoEggLoading()
    return TomatoEgg.IsWokLoading()
end

--- 进锅/颠锅动画是否正在进行
---@return boolean
function Kitchen.IsTomatoEggTossBusy()
    return TomatoEgg.IsTossBusy()
end

--- 离开操作台：清掉没做完的半成品
function Kitchen.CancelTomatoEgg()
    TomatoEgg.Cancel()
end

--- 每帧推进厨房可动道具的动画
---@param dt number
function Kitchen.UpdateProps(dt)
    BraisedPork.Update(dt)
    BeefBalls.Update(dt)
    TomatoEgg.Update(dt)
    -- 只有正在使用的炒锅才点着下面的灶眼，其余灶眼保持熄火
    local beefFlame = gasFlames_["-0.70"]
    if beefFlame ~= nil then
        local on = BeefBalls.IsWokCooking()
        if beefFlame.enabled ~= on then
            beefFlame:SetDeepEnabled(on)
        end
    end
    local tomatoFlame = gasFlames_["0.70"]
    if tomatoFlame ~= nil then
        local on = TomatoEgg.IsWokCooking()
        if tomatoFlame.enabled ~= on then
            tomatoFlame:SetDeepEnabled(on)
        end
    end
    -- 油泡：从小到大再破掉，循环翻滚
    for _, b in ipairs(stewBubbles_) do
        b.t = b.t + dt * b.speed
        local p = b.t % 1.0
        local s = 0.4 + math.sin(p * math.pi) * 1.0
        b.node.scale = Vector3(s, 1.0, s)
        b.node.position = Vector3(b.x, b.y + p * 0.010, b.z)
    end
end

---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
function Kitchen.Build(root, mats, atlas)
    flaps_ = {}
    boardPlaced_ = 0
    BuildGlassWall(root, mats, atlas)
    BuildKitchenWallpaper(root, mats, atlas)
    BuildEquipment(root, mats, atlas)
    BuildPantryCorner(root, mats, atlas)
    BuildDishStation(root, mats)
    BeefBalls.Build(root, mats)
    TomatoEgg.Build(root, mats)

    -- 快餐盘复用前台这排槽位（只有 x/z，落槽高度在 Tray 里按盘沿算）
    local slots = {}
    for i, hole in ipairs(SLOT_HOLES) do
        slots[i] = { x = BASE_X, z = hole.cz }
    end
    Tray.Init(root, mats, slots)
    Dishes.Build(root, mats, slots)
end

return Kitchen
