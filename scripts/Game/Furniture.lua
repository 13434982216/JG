-- 用餐家具：方桌长凳、收银台、茶水柜
local U = require("Game.Util")
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local Furniture = {}

--- 构建一张「方桌 + 两条长凳」的共享模型
---@return PropBuilderProp
local function BuildTableProp()
    local builder = PropBuilder.new()

    builder:Add("wood", ChamferBoxGeometry(1.4, 0.08, 1.4, 0.012):Translate(0, 0.74, 0))
    builder:Add("wood", ChamferBoxGeometry(1.24, 0.06, 0.06, 0.008):Translate(0, 0.68, 0.63))
    builder:Add("wood", ChamferBoxGeometry(1.24, 0.06, 0.06, 0.008):Translate(0, 0.68, -0.63))
    builder:Add("wood", ChamferBoxGeometry(0.06, 0.06, 1.24, 0.008):Translate(0.63, 0.68, 0))
    builder:Add("wood", ChamferBoxGeometry(0.06, 0.06, 1.24, 0.008):Translate(-0.63, 0.68, 0))

    for _, x in ipairs({ -0.55, 0.55 }) do
        for _, z in ipairs({ -0.55, 0.55 }) do
            builder:Add("woodDark", ChamferBoxGeometry(0.09, 0.7, 0.09, 0.008):Translate(x, 0.35, z))
        end
    end

    -- 长凳
    for _, z in ipairs({ -0.92, 0.92 }) do
        builder:Add("wood", ChamferBoxGeometry(1.4, 0.07, 0.34, 0.012):Translate(0, 0.46, z))
        for _, x in ipairs({ -0.52, 0.52 }) do
            builder:Add("woodDark", ChamferBoxGeometry(0.08, 0.43, 0.26, 0.008):Translate(x, 0.215, z))
        end
    end

    -- 桌面小物：调料罐、筷筒、小碟
    builder:Add("porcelain", CylinderGeometry(0.06, 0.06, 0.13, 12):Translate(0.45, 0.845, 0.35))
    builder:Add("bamboo", CylinderGeometry(0.05, 0.05, 0.15, 12):Translate(-0.35, 0.855, 0.3))
    builder:Add("porcelain", CylinderGeometry(0.12, 0.12, 0.02, 16):Translate(0.05, 0.79, -0.28))

    return builder:Build()
end

---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
function Furniture.Build(root, mats, atlas)
    local tableProp = BuildTableProp()
    local tableMaterials = {
        wood = mats.woodWarm,
        woodDark = mats.woodDark,
        porcelain = mats.porcelain,
        bamboo = mats.woodPale,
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
    U.Box(root, "CounterBody", Vector3(6.2, 1.0, 0.9), mats.woodDark, Vector3(-8.6, 0.5, 6.9))
    U.Box(root, "CounterTop", Vector3(6.4, 0.07, 1.0), mats.woodWarm, Vector3(-8.6, 1.035, 6.9))
    U.Box(root, "CounterFront", Vector3(6.0, 0.62, 0.04), mats.woodWarm, Vector3(-8.6, 0.62, 6.44))

    -- 收银机
    U.Box(root, "CashBase", Vector3(0.52, 0.14, 0.36), mats.clothDark, Vector3(-10.3, 1.14, 6.9))
    local screenNode = U.Box(root, "CashScreen", Vector3(0.44, 0.3, 0.05), mats.clothDark,
        Vector3(-10.3, 1.35, 6.78), Quaternion(-16, Vector3.RIGHT))
    local screenFace = screenNode:CreateChild("ScreenFace")
    local screenModel = screenFace:CreateComponent("StaticModel")
    screenModel.model = ChamferBoxGeometry(0.36, 0.22, 0.01, 0.003):Translate(0, 0, -0.032):ToModel()
    screenModel.material = mats.fireGlow
    screenModel.castShadows = false

    -- 玻璃展示柜
    U.Box(root, "DisplayCase", Vector3(1.7, 0.56, 0.72), mats.glass, Vector3(-6.3, 1.35, 6.9), nil, false)
    U.Box(root, "DisplayBase", Vector3(1.7, 0.1, 0.72), mats.steel, Vector3(-6.3, 1.1, 6.9))
    U.Box(root, "FoodTray1", Vector3(0.55, 0.12, 0.4), mats.foodYellow, Vector3(-6.75, 1.22, 6.9))
    U.Box(root, "FoodTray2", Vector3(0.55, 0.12, 0.4), mats.foodRed, Vector3(-6.0, 1.22, 6.9))

    -- 餐盘叠放
    for i = 0, 3 do
        U.Box(root, "PlateStack" .. i, Vector3(0.4, 0.02, 0.4), mats.porcelain, Vector3(-8.0, 1.08 + i * 0.025, 6.9))
    end

    -- 靠北墙的茶水柜
    U.Box(root, "TeaCabinet", Vector3(2.6, 0.9, 0.55), mats.woodDark, Vector3(0.5, 0.45, -7.6))
    U.Box(root, "TeaCabinetTop", Vector3(2.7, 0.06, 0.6), mats.woodWarm, Vector3(0.5, 0.93, -7.6))
    U.Box(root, "Kettle", Vector3(0.24, 0.24, 0.24), mats.steel, Vector3(0.0, 1.08, -7.6))
    U.Box(root, "Cup1", Vector3(0.08, 0.09, 0.08), mats.porcelain, Vector3(-0.7, 1.0, -7.58))
    U.Box(root, "Cup2", Vector3(0.08, 0.09, 0.08), mats.porcelain, Vector3(-0.45, 1.0, -7.58))
    U.Box(root, "Cup3", Vector3(0.08, 0.09, 0.08), mats.porcelain, Vector3(-0.2, 1.0, -7.58))

    -- 收银台上方悬挂的今日推荐菜单牌（贴花在 Decor 里放）
    U.Box(root, "MenuFrame", Vector3(1.9, 1.05, 0.06), mats.woodDark, Vector3(-8.6, 2.62, 6.9))
    U.Box(root, "MenuHangerL", Vector3(0.02, 1.3, 0.02), mats.steelDark, Vector3(-9.3, 3.6, 6.9))
    U.Box(root, "MenuHangerR", Vector3(0.02, 1.3, 0.02), mats.steelDark, Vector3(-7.9, 3.6, 6.9))
end

return Furniture
