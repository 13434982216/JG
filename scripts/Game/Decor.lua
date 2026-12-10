-- 装饰与灯光（现代快餐）：黑色吊灯、混凝土花盆绿植、分类垃圾桶
local U = require("Game.Util")
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local Decor = {}

--- 现代吊灯
---@return PropBuilderProp
local function BuildPendantProp()
    local builder = PropBuilder.new()
    builder:Add("shade", CylinderGeometry(0.26, 0.42, 0.3, 18):Translate(0, 0, 0))
    builder:Add("shade", CylinderGeometry(0.43, 0.43, 0.02, 18):Translate(0, -0.16, 0))
    builder:Add("glow", SphereGeometry(0.1, 12, 10):Translate(0, -0.15, 0))
    builder:Add("cord", CylinderGeometry(0.007, 0.007, 1.1, 6):Translate(0, 0.69, 0))
    return builder:Build()
end

--- 绿植
---@return PropBuilderProp
local function BuildPlantProp()
    local builder = PropBuilder.new()
    builder:Add("pot", CylinderGeometry(0.28, 0.24, 0.5, 16):Translate(0, 0.25, 0))
    builder:Add("pot", CylinderGeometry(0.3, 0.3, 0.05, 16):Translate(0, 0.5, 0))
    builder:Add("leaf", SphereGeometry(0.36, 12, 10):Translate(0, 0.9, 0))
    builder:Add("leaf", SphereGeometry(0.26, 12, 10):Translate(0.26, 1.06, 0.08))
    builder:Add("leaf", SphereGeometry(0.24, 12, 10):Translate(-0.24, 1.02, -0.08))
    builder:Add("leaf", SphereGeometry(0.2, 10, 8):Translate(0.06, 1.24, -0.12))
    return builder:Build()
end

--- 吊灯 + 点光源
---@param root Node
---@param prop PropBuilderProp
---@param materials table<string, Material>
---@param position Vector3
---@param withLight boolean
local function AddPendant(root, prop, materials, position, withLight)
    local node = root:CreateChild("PendantLamp")
    node.position = position
    PropBuilder.Attach(node, prop, materials)

    if withLight then
        local light = node:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = Color(1.0, 0.84, 0.62)
        light.brightness = 6.0
        light.range = 12.0
        light.castShadows = false
    end
end

---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
function Decor.Build(root, mats, atlas)
    local pendantProp = BuildPendantProp()
    local pendantMaterials = {
        shade = mats.blackMetal,
        glow = mats.warmGlow,
        cord = mats.blackMetal,
    }

    local pendantSpots = {
        { Vector3(-8.6, 2.95, 5.6), true },
        { Vector3(-9.0, 3.0, -1.5), true },
        { Vector3(-5.0, 3.0, -1.5), false },
        { Vector3(1.5, 3.0, -1.5), true },
        { Vector3(5.5, 3.0, -1.5), true },
        { Vector3(1.5, 3.0, 3.0), true },
    }
    for _, spot in ipairs(pendantSpots) do
        AddPendant(root, pendantProp, pendantMaterials, spot[1], spot[2])
    end

    -- 厨房补光
    for _, pos in ipairs({ Vector3(10.2, 3.2, -3.0), Vector3(10.2, 3.2, 3.0) }) do
        local node = root:CreateChild("KitchenLight")
        node.position = pos
        local light = node:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = Color(1.0, 0.97, 0.92)
        light.brightness = 5.0
        light.range = 8.0
        light.castShadows = false
    end

    -- 灶火暖光
    for _, z in ipairs({ -3.0, 3.0 }) do
        local node = root:CreateChild("WokLight")
        node.position = Vector3(8.5, 1.55, z)
        local light = node:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = Color(1.0, 0.5, 0.16)
        light.brightness = 2.0
        light.range = 3.5
        light.castShadows = false
    end

    -- 绿植
    local plantProp = BuildPlantProp()
    local plantMaterials = { pot = mats.potConcrete, leaf = mats.leaf }
    local plantSpots = {
        Vector3(-11.2, 0, -7.1),
        Vector3(-11.2, 0, 6.2),
        Vector3(7.1, 0, -7.2),
        Vector3(7.1, 0, 6.8),
        Vector3(-13.4, -0.1, 8.8),
        Vector3(13.4, -0.1, 8.8),
        Vector3(-4.8, -0.1, 9.7),
        Vector3(4.8, -0.1, 9.7),
    }
    for _, pos in ipairs(plantSpots) do
        local node = root:CreateChild("Plant")
        node.position = pos
        PropBuilder.Attach(node, plantProp, plantMaterials)
    end

    -- 门面补光
    for _, pos in ipairs({ Vector3(-3.0, 3.25, 9.5), Vector3(3.0, 3.25, 9.5) }) do
        local node = root:CreateChild("FacadeLight")
        node.position = pos
        local light = node:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = Color(1.0, 0.92, 0.80)
        light.brightness = 6.0
        light.range = 10.0
        light.castShadows = false
    end

    -- 招牌射灯
    local signLightNode = root:CreateChild("SignLight")
    signLightNode.position = Vector3(0, 4.35, 9.75)
    local signLight = signLightNode:CreateComponent("Light")
    signLight.lightType = LIGHT_POINT
    signLight.color = Color(1.0, 0.95, 0.86)
    signLight.brightness = 12.0
    signLight.range = 5.0
    signLight.castShadows = false

    -- 分类垃圾桶
    U.Box(root, "BinLeft", Vector3(0.46, 0.85, 0.46), mats.blackMetal, Vector3(9.7, 0.425, 7.05))
    U.Box(root, "BinLeftLid", Vector3(0.48, 0.05, 0.48), mats.accentRed, Vector3(9.7, 0.87, 7.05))
    U.Box(root, "BinRight", Vector3(0.46, 0.85, 0.46), mats.blackMetal, Vector3(10.3, 0.425, 7.05))
    U.Box(root, "BinRightLid", Vector3(0.48, 0.05, 0.48), mats.accentYellow, Vector3(10.3, 0.87, 7.05))
end

return Decor
