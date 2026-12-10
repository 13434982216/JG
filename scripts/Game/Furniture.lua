-- 用餐家具（现代快餐）：方桌、餐椅、收银台、自助点餐机
local U = require("Game.Util")
local Decals = require("Game.Decals")
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local Furniture = {}

--- 现代方桌
---@return PropBuilderProp
local function BuildTableProp()
    local builder = PropBuilder.new()
    builder:Add("wood", ChamferBoxGeometry(1.3, 0.05, 1.3, 0.008):Translate(0, 0.745, 0))
    builder:Add("black", ChamferBoxGeometry(1.1, 0.05, 0.05, 0.005):Translate(0, 0.7, 0.56))
    builder:Add("black", ChamferBoxGeometry(1.1, 0.05, 0.05, 0.005):Translate(0, 0.7, -0.56))
    builder:Add("black", ChamferBoxGeometry(0.05, 0.05, 1.1, 0.005):Translate(0.56, 0.7, 0))
    builder:Add("black", ChamferBoxGeometry(0.05, 0.05, 1.1, 0.005):Translate(-0.56, 0.7, 0))

    for _, x in ipairs({ -0.53, 0.53 }) do
        for _, z in ipairs({ -0.53, 0.53 }) do
            builder:Add("black", ChamferBoxGeometry(0.06, 0.72, 0.06, 0.005):Translate(x, 0.36, z))
        end
    end

    -- 桌面调味托盘
    builder:Add("accent", ChamferBoxGeometry(0.32, 0.02, 0.24, 0.005):Translate(0, 0.78, 0))
    builder:Add("porcelain", CylinderGeometry(0.045, 0.045, 0.11, 12):Translate(-0.08, 0.85, 0))
    builder:Add("porcelain", CylinderGeometry(0.045, 0.045, 0.11, 12):Translate(0.08, 0.85, 0))

    return builder:Build()
end

--- 现代餐椅（椅背朝 -Z）
---@return PropBuilderProp
local function BuildChairProp()
    local builder = PropBuilder.new()
    builder:Add("wood", ChamferBoxGeometry(0.44, 0.05, 0.44, 0.008):Translate(0, 0.45, 0))
    builder:Add("wood", ChamferBoxGeometry(0.44, 0.42, 0.05, 0.008):Translate(0, 0.69, -0.2))
    for _, x in ipairs({ -0.18, 0.18 }) do
        for _, z in ipairs({ -0.18, 0.18 }) do
            builder:Add("black", ChamferBoxGeometry(0.035, 0.44, 0.035, 0.004):Translate(x, 0.22, z))
        end
        builder:Add("black", ChamferBoxGeometry(0.035, 0.48, 0.035, 0.004):Translate(x, 0.66, -0.2))
    end
    return builder:Build()
end

---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
function Furniture.Build(root, mats, atlas)
    local tableProp = BuildTableProp()
    local tableMaterials = {
        wood = mats.woodLight,
        black = mats.blackMetal,
        accent = mats.accentYellow,
        porcelain = mats.porcelain,
    }

    local chairProp = BuildChairProp()
    local chairMaterials = {
        wood = mats.woodLight,
        black = mats.blackMetal,
    }

    local columnsLeft = { -10.0, -6.9, -3.8 }
    local columnsRight = { 2.2, 5.3 }
    local rowsLeft = { -6.2, -2.9, 0.4, 3.7 }
    local rowsRight = { -6.2, -2.9, 0.4 }

    local index = 0
    local function addTable(x, z)
        index = index + 1
        local node = root:CreateChild("TableSet" .. tostring(index))
        node.position = Vector3(x, 0, z)
        PropBuilder.Attach(node, tableProp, tableMaterials)

        local chairs = {
            { 0, 0.98, 180 },
            { 0, -0.98, 0 },
            { 0.98, 0, -90 },
            { -0.98, 0, 90 },
        }
        for _, c in ipairs(chairs) do
            local chairNode = node:CreateChild("Chair")
            chairNode.position = Vector3(c[1], 0, c[2])
            chairNode.rotation = Quaternion(c[3], Vector3.UP)
            PropBuilder.Attach(chairNode, chairProp, chairMaterials)
        end
    end

    for _, x in ipairs(columnsLeft) do
        for _, z in ipairs(rowsLeft) do
            addTable(x, z)
        end
    end
    for _, x in ipairs(columnsRight) do
        for _, z in ipairs(rowsRight) do
            addTable(x, z)
        end
    end

    -- 收银 / 取餐台
    U.Box(root, "CounterBody", Vector3(6.4, 1.05, 0.9), mats.wallWhite, Vector3(-8.6, 0.525, 6.9))
    U.Box(root, "CounterKick", Vector3(6.42, 0.16, 0.92), mats.blackMetal, Vector3(-8.6, 0.08, 6.9))
    U.Box(root, "CounterTop", Vector3(6.5, 0.06, 1.0), mats.woodLight, Vector3(-8.6, 1.08, 6.9))
    U.Box(root, "CounterPanel", Vector3(6.2, 0.46, 0.03), mats.blackMetal, Vector3(-8.6, 0.72, 6.44))
    U.Box(root, "CounterStripe", Vector3(6.2, 0.06, 0.035), mats.accentYellow, Vector3(-8.6, 0.5, 6.438))

    -- 收银机
    U.Box(root, "CashBase", Vector3(0.5, 0.12, 0.34), mats.blackMetal, Vector3(-10.3, 1.17, 6.9))
    U.Box(root, "CashStand", Vector3(0.12, 0.3, 0.12), mats.blackMetal, Vector3(-10.3, 1.35, 6.82))
    local screenNode = U.Box(root, "CashScreen", Vector3(0.5, 0.34, 0.04), mats.blackMetal,
        Vector3(-10.3, 1.58, 6.8), Quaternion(-14, Vector3.RIGHT))
    local screenFace = screenNode:CreateChild("ScreenFace")
    local screenModel = screenFace:CreateComponent("StaticModel")
    screenModel.model = ChamferBoxGeometry(0.42, 0.26, 0.01, 0.003):Translate(0, 0, -0.026):ToModel()
    screenModel.material = mats.whiteGlow
    screenModel.castShadows = false

    -- 玻璃冷藏展示柜
    U.Box(root, "DisplayBase", Vector3(1.7, 0.12, 0.72), mats.stainless, Vector3(-6.3, 1.17, 6.9))
    U.Box(root, "DisplayCase", Vector3(1.7, 0.56, 0.72), mats.glass, Vector3(-6.3, 1.51, 6.9), nil, false)
    U.Box(root, "FoodTray1", Vector3(0.5, 0.1, 0.4), mats.foodYellow, Vector3(-6.7, 1.28, 6.9))
    U.Box(root, "FoodTray2", Vector3(0.5, 0.1, 0.4), mats.foodRed, Vector3(-6.0, 1.28, 6.9))

    -- 餐盘叠放
    for i = 0, 3 do
        U.Box(root, "PlateStack" .. i, Vector3(0.4, 0.02, 0.4), mats.porcelain, Vector3(-8.0, 1.13 + i * 0.025, 6.9))
    end

    -- 悬挂菜单灯箱
    U.Box(root, "MenuBoard", Vector3(2.5, 1.35, 0.1), mats.blackMetal, Vector3(-8.6, 3.05, 6.75))
    Decals.Place(root, atlas, "menu", 1.15, Vector3(-8.6, 3.05, 6.69), Vector3(0, 0, -1))
    U.Box(root, "MenuHangerL", Vector3(0.02, 1.1, 0.02), mats.steelDark, Vector3(-9.4, 3.75, 6.75))
    U.Box(root, "MenuHangerR", Vector3(0.02, 1.1, 0.02), mats.steelDark, Vector3(-7.8, 3.75, 6.75))

    -- 自助点餐机（屏幕朝向入口）
    local kiosk = U.Pivot(root, "Kiosk", Vector3(4.2, 0, 6.45))
    U.Box(kiosk, "KioskBase", Vector3(0.55, 1.0, 0.45), mats.blackMetal, Vector3(0, 0.5, 0))
    U.Box(kiosk, "KioskNeck", Vector3(0.16, 0.35, 0.16), mats.blackMetal, Vector3(0, 1.17, 0))
    U.Box(kiosk, "KioskScreen", Vector3(0.6, 0.86, 0.08), mats.blackMetal, Vector3(0, 1.62, 0))
    Decals.Place(kiosk, atlas, "kiosk", 0.68, Vector3(0, 1.62, 0.05), Vector3(0, 0, 1))

    -- 靠北墙的自助茶水台
    U.Box(root, "WaterCabinet", Vector3(2.6, 0.9, 0.5), mats.stainless, Vector3(0.5, 0.45, -7.6))
    U.Box(root, "WaterTop", Vector3(2.7, 0.06, 0.55), mats.woodLight, Vector3(0.5, 0.93, -7.6))
    U.Box(root, "WaterDispenser", Vector3(0.32, 0.55, 0.3), mats.wallWhite, Vector3(-0.3, 1.23, -7.6))
    U.Box(root, "Cup1", Vector3(0.07, 0.09, 0.07), mats.porcelain, Vector3(0.4, 1.0, -7.58))
    U.Box(root, "Cup2", Vector3(0.07, 0.09, 0.07), mats.porcelain, Vector3(0.62, 1.0, -7.58))
    U.Box(root, "Cup3", Vector3(0.07, 0.09, 0.07), mats.porcelain, Vector3(0.84, 1.0, -7.58))
end

return Furniture
