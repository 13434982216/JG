-- 装饰与灯光：红灯笼、竹编吊灯、绿植、菜单价格牌
local U = require("Game.Util")
local Decals = require("Game.Decals")
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local Decor = {}

--- 红灯笼模型
---@return PropBuilderProp
local function BuildLanternProp()
    local builder = PropBuilder.new()
    builder:Add("red", SphereGeometry(0.27, 16, 12):Scale(1.0, 1.22, 1.0):Translate(0, 0, 0))
    builder:Add("brass", CylinderGeometry(0.075, 0.075, 0.06, 12):Translate(0, 0.34, 0))
    builder:Add("brass", CylinderGeometry(0.075, 0.075, 0.06, 12):Translate(0, -0.34, 0))
    builder:Add("red", CylinderGeometry(0.02, 0.02, 0.26, 8):Translate(0, -0.5, 0))
    builder:Add("brass", CylinderGeometry(0.045, 0.045, 0.05, 8):Translate(0, -0.37, 0))
    builder:Add("cord", CylinderGeometry(0.008, 0.008, 0.9, 6):Translate(0, 0.85, 0))
    return builder:Build()
end

--- 竹编吊灯模型
---@return PropBuilderProp
local function BuildPendantProp()
    local builder = PropBuilder.new()
    builder:Add("shade", CylinderGeometry(0.28, 0.55, 0.38, 18):Translate(0, 0, 0))
    builder:Add("shade", CylinderGeometry(0.56, 0.56, 0.03, 18):Translate(0, -0.19, 0))
    builder:Add("glow", SphereGeometry(0.12, 12, 10):Translate(0, -0.16, 0))
    builder:Add("cord", CylinderGeometry(0.008, 0.008, 1.25, 6):Translate(0, 0.82, 0))
    return builder:Build()
end

--- 绿植模型
---@return PropBuilderProp
local function BuildPlantProp()
    local builder = PropBuilder.new()
    builder:Add("pot", CylinderGeometry(0.23, 0.18, 0.42, 14):Translate(0, 0.21, 0))
    builder:Add("pot", CylinderGeometry(0.25, 0.25, 0.05, 14):Translate(0, 0.42, 0))
    builder:Add("leaf", SphereGeometry(0.34, 12, 10):Translate(0, 0.82, 0))
    builder:Add("leaf", SphereGeometry(0.26, 12, 10):Translate(0.24, 0.98, 0.08))
    builder:Add("leaf", SphereGeometry(0.24, 12, 10):Translate(-0.22, 0.94, -0.08))
    builder:Add("leaf", SphereGeometry(0.2, 10, 8):Translate(0.06, 1.18, -0.12))
    return builder:Build()
end

--- 挂一盏红灯笼
---@param root Node
---@param prop PropBuilderProp
---@param materials table<string, Material>
---@param position Vector3
---@param withLight boolean
local function AddLantern(root, prop, materials, position, withLight)
    local node = root:CreateChild("Lantern")
    node.position = position
    PropBuilder.Attach(node, prop, materials)

    if withLight then
        local light = node:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = Color(1.0, 0.52, 0.24)
        light.brightness = 9.0
        light.range = 7.0
        light.castShadows = false
    end
end

--- 挂一盏竹编吊灯
---@param root Node
---@param prop PropBuilderProp
---@param materials table<string, Material>
---@param position Vector3
---@param lightColor Color
---@param brightness number
---@param range number
local function AddPendant(root, prop, materials, position, lightColor, brightness, range)
    local node = root:CreateChild("PendantLamp")
    node.position = position
    PropBuilder.Attach(node, prop, materials)

    local light = node:CreateComponent("Light")
    light.lightType = LIGHT_POINT
    light.color = lightColor
    light.brightness = brightness
    light.range = range
    light.castShadows = false
end

---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
function Decor.Build(root, mats, atlas)
    local lanternProp = BuildLanternProp()
    local lanternMaterials = {
        red = mats.lanternRed,
        brass = mats.brass,
        cord = mats.clothDark,
    }

    -- 室内灯笼
    local lanternSpots = {
        { Vector3(-6.9, 3.12, -4.5), true },
        { Vector3(2.2, 3.12, -4.5), true },
        { Vector3(-3.8, 3.12, 2.2), false },
        { Vector3(5.3, 3.12, 2.2), true },
        { Vector3(-10.0, 3.12, 5.0), false },
    }
    for _, spot in ipairs(lanternSpots) do
        AddLantern(root, lanternProp, lanternMaterials, spot[1], spot[2])
    end

    -- 门檐下的灯笼
    for _, x in ipairs({ -9.0, -3.0, 3.0, 9.0 }) do
        AddLantern(root, lanternProp, lanternMaterials, Vector3(x, 3.15, 9.25), false)
    end

    -- 竹编吊灯 + 室内主照明
    local pendantProp = BuildPendantProp()
    local pendantMaterials = {
        shade = mats.paper,
        glow = mats.warmGlow,
        cord = mats.clothDark,
    }
    AddPendant(root, pendantProp, pendantMaterials, Vector3(-6.0, 3.0, 0.2), Color(1.0, 0.8, 0.55), 24.0, 13.0)
    AddPendant(root, pendantProp, pendantMaterials, Vector3(2.2, 3.0, -3.6), Color(1.0, 0.8, 0.55), 24.0, 13.0)
    AddPendant(root, pendantProp, pendantMaterials, Vector3(-6.0, 3.0, 4.2), Color(1.0, 0.8, 0.55), 18.0, 11.0)
    AddPendant(root, pendantProp, pendantMaterials, Vector3(5.2, 3.0, 3.0), Color(1.0, 0.8, 0.55), 18.0, 11.0)

    -- 厨房白光
    local kitchenLightSpots = { Vector3(10.2, 3.2, -3.0), Vector3(10.2, 3.2, 3.0) }
    for _, pos in ipairs(kitchenLightSpots) do
        local node = root:CreateChild("KitchenLight")
        node.position = pos
        local light = node:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = Color(1.0, 0.96, 0.88)
        light.brightness = 16.0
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
        light.brightness = 5.0
        light.range = 3.5
        light.castShadows = false
    end

    -- 绿植
    local plantProp = BuildPlantProp()
    local plantMaterials = { pot = mats.potCeramic, leaf = mats.leaf }
    local plantSpots = {
        Vector3(-11.1, 0, -7.0),
        Vector3(-11.1, 0, 6.0),
        Vector3(7.0, 0, -7.2),
        Vector3(7.0, 0, 6.6),
        Vector3(-13.2, -0.1, 8.6),
        Vector3(13.2, -0.1, 8.6),
    }
    for _, pos in ipairs(plantSpots) do
        local node = root:CreateChild("Plant")
        node.position = pos
        PropBuilder.Attach(node, plantProp, plantMaterials)
    end

    -- 菜单牌（挂在收银台上方）
    Decals.Place(root, atlas, "menu", 0.92, Vector3(-8.6, 2.62, 6.865), Vector3(0, 0, -1))

    -- 今日特价（北墙）
    U.Box(root, "PriceFrame", Vector3(1.18, 0.82, 0.05), mats.woodDark, Vector3(3.6, 2.35, -7.965))
    Decals.Place(root, atlas, "price", 0.66, Vector3(3.6, 2.35, -7.935), Vector3(0, 0, 1))

    -- 竖幅「食」（北墙正中）
    U.Box(root, "BannerRod", Vector3(0.78, 0.05, 0.05), mats.brass, Vector3(0, 3.76, -7.9))
    Decals.Place(root, atlas, "banner", 1.7, Vector3(0, 2.88, -7.95), Vector3(0, 0, 1))

    -- 营业中（门右侧墙垛）
    Decals.Place(root, atlas, "open", 0.26, Vector3(2.5, 2.48, 7.875), Vector3(0, 0, -1))
end

return Decor
