-- 店外街景（雨夜砖木酒馆）：湿石板街面、路灯、行道树、街边护栏、
-- 门口菜单立牌 / 木长椅 / 自行车，以及立面与屋面的装饰
-- 只为观感服务：不改变可走范围与种树区域，所有静态几何都走 Room / Restaurant 的合批管线
local U = require("Game.Util")
local Decals = require("Game.Decals")
local Room = require("Game.Room")
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local Exterior = {}

-- 店前街面高度（Room.BuildExterior 的 Street 上表面）
local PLAZA_TOP = -0.04
-- 瓦顶屋脊附近：屋面装饰的基准高度
local ROOF_TOP = 10.35

-- ===== 小工具 =====

--- 在 PropBuilder 里沿两点放一根圆管
---@param b PropBuilder
---@param mat string
---@param from Vector3
---@param to Vector3
---@param radius number
---@param sides? integer
local function AddTube(b, mat, from, to, radius, sides)
    local dir = to - from
    local len = dir:Length()
    if len < 1e-4 then
        return
    end
    local mid = (from + to) * 0.5
    local rot = Quaternion(Vector3.UP, dir / len)
    local geo = CylinderGeometry(radius, radius, len, sides or 8):ApplyQuaternion(rot):Translate(mid.x, mid.y, mid.z)
    b:Add(mat, geo)
end

--- 给整棵节点树打标签
---@param node Node
---@param tag string
local function TagTree(node, tag)
    node:AddTag(tag)
    for i = 0, node.numChildren - 1 do
        TagTree(node:GetChild(i), tag)
    end
end

--- 简单网格节点（圆柱 / 球体等）
---@param parent Node
---@param name string
---@param geo ProceduralGeometry
---@param material Material
---@param castShadows? boolean
---@return Node
local function AddModel(parent, name, geo, material, castShadows)
    local node = parent:CreateChild(name)
    local model = node:CreateComponent("StaticModel")
    model.model = geo:ToModel()
    model.material = material
    model.castShadows = castShadows ~= false
    return node
end

-- ===== 街面铺装 =====
---@param root Node
---@param mats GameMaterials
local function BuildGround(root, mats)
    local ground = U.Pivot(root, "GroundGroup", Vector3(0, 0, 0))

    -- 深色湿石板街面（覆盖店铺与店前街道）
    U.Box(ground, "FarGround", Vector3(50, 0.3, 52), mats.terraceStone, Vector3(0, -0.95, 6), nil, false)
    -- 斑马线：门前路面几条浅色石板
    for i = 0, 6 do
        U.Box(ground, "Crosswalk" .. i, Vector3(1.7, 0.02, 0.62), mats.marbleShade,
            Vector3(-10.0 + i * 2.3, PLAZA_TOP + 0.012, 13.6), nil, false)
    end
    -- 正门引导步道 + 两侧浅色边石
    local walk = U.Pivot(ground, "EntryWalkGroup", Vector3(0, 0, 0))
    U.Box(walk, "EntryWalk", Vector3(3.4, 0.04, 8.65), mats.pavingDark, Vector3(0, PLAZA_TOP, 12.75), nil, false)
    for _, side in ipairs({ -1, 1 }) do
        U.Box(walk, "EntryWalkEdge" .. (side < 0 and "L" or "R"), Vector3(0.16, 0.05, 8.65), mats.marbleShade,
            Vector3(side * 1.80, PLAZA_TOP + 0.005, 12.75), nil, false)
    end
    for i, z in ipairs({ 10.6, 13.0, 15.4 }) do
        U.Box(walk, "EntryWalkBand" .. i, Vector3(3.4, 0.046, 0.16), mats.marbleShade,
            Vector3(0, PLAZA_TOP + 0.004, z), nil, false)
    end
    U.Box(walk, "DoorMat", Vector3(2.9, 0.05, 1.15), mats.pavingDark,
        Vector3(0, PLAZA_TOP + 0.005, 8.95), nil, false)
    -- 路边浅水洼（湿地面反光感）
    for i, p in ipairs({ Vector3(-14.0, 0, 11.5), Vector3(13.5, 0, 12.8), Vector3(-7.5, 0, 18.2) }) do
        U.Box(ground, "Puddle" .. i, Vector3(3.2, 0.012, 1.5), mats.waterDark,
            Vector3(p.x, PLAZA_TOP + 0.008, p.z), nil, false)
    end
end

-- ===== 街边铁护栏（参考图人行道护栏）=====
---@param root Node
---@param mats GameMaterials
local function BuildStreetRail(root, mats)
    local group = U.Pivot(root, "StreetRail", Vector3(0, 0, 0))
    TagTree(group, "NoCollision")
    -- 街面南侧横向护栏，中间留出入口
    for _, seg in ipairs({ { -22.0, -3.4 }, { 3.4, 22.0 } }) do
        local x1, x2 = seg[1], seg[2]
        local z = 16.9
        U.Box(group, "RailTop" .. tostring(x1), Vector3(x2 - x1, 0.06, 0.07), mats.darkSteel,
            Vector3((x1 + x2) / 2, PLAZA_TOP + 1.0, z), nil, false)
        U.Box(group, "RailMid" .. tostring(x1), Vector3(x2 - x1, 0.045, 0.05), mats.darkSteel,
            Vector3((x1 + x2) / 2, PLAZA_TOP + 0.55, z), nil, false)
        local n = math.floor((x2 - x1) / 2.0)
        for i = 0, n do
            U.Box(group, "RailPost" .. tostring(x1) .. "_" .. i, Vector3(0.08, 1.05, 0.08), mats.darkSteel,
                Vector3(x1 + i * 2.0, PLAZA_TOP + 0.52, z), nil, false)
        end
    end
end

-- ===== 路灯：暖黄灯头 + 深灰灯杆 =====
---@param root Node
---@param mats GameMaterials
local function BuildStreetLamps(root, mats)
    local group = U.Pivot(root, "StreetLamps", Vector3(0, 0, 0))
    TagTree(group, "NoCollision")

    ---@param name string
    ---@param x number
    ---@param z number
    ---@param yaw number
    local function Lamp(name, x, z, yaw)
        local node = U.Pivot(group, name, Vector3(x, PLAZA_TOP, z))
        node.rotation = Quaternion(yaw, Vector3.UP)
        U.Box(node, "Pole", Vector3(0.12, 4.0, 0.12), mats.darkSteel, Vector3(0, 2.0, 0), nil, false)
        U.Box(node, "Arm", Vector3(1.05, 0.10, 0.10), mats.darkSteel, Vector3(0.52, 3.95, 0), nil, false)
        U.Box(node, "Head", Vector3(0.62, 0.16, 0.42), mats.darkSteel, Vector3(1.02, 3.85, 0), nil, false)
        U.Box(node, "Lens", Vector3(0.52, 0.035, 0.34), mats.lampWarm, Vector3(1.02, 3.76, 0), nil, false)
        local lightNode = node:CreateChild("Light")
        lightNode.position = Vector3(1.02, 3.70, 0)
        local light = lightNode:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = Color(1.0, 0.76, 0.44)
        light.brightness = 8.0
        light.range = 12.0
        light.castShadows = false
    end
    Lamp("LampWest", -13.6, 12.4, 0.0)
    Lamp("LampEast", 14.0, 11.6, 180.0)
    Lamp("LampFar", -17.0, 19.0, 0.0)
end

-- ===== 行道树：深色树干 + 蓬松树冠 =====
---@param root Node
---@param mats GameMaterials
local function BuildStreetTrees(root, mats)
    local group = U.Pivot(root, "StreetTrees", Vector3(0, 0, 0))
    TagTree(group, "NoCollision")
    for i, p in ipairs({ Vector3(-15.4, 0, 10.2), Vector3(15.6, 0, 14.5), Vector3(-19.0, 0, 17.0) }) do
        local node = U.Pivot(group, "StreetTree" .. i, Vector3(p.x, PLAZA_TOP, p.z))
        AddModel(node, "Trunk", CylinderGeometry(0.16, 0.22, 2.5, 10):Translate(0, 1.25, 0), mats.timberDark)
        for k, c in ipairs({ Vector3(0, 3.1, 0), Vector3(-0.7, 2.8, 0.3), Vector3(0.7, 2.9, -0.2),
            Vector3(0.1, 3.6, -0.5), Vector3(-0.3, 3.4, 0.6) }) do
            AddModel(node, "Crown" .. k, SphereGeometry(0.95, 12, 10):Translate(c.x, c.y, c.z), mats.leaf, false)
        end
    end
end

-- ===== 门口街具：菜单立牌 / 木长椅 / 灌木花箱 / 自行车 =====
---@return PropBuilderProp
local function BuildBenchProp()
    local b = PropBuilder.new()
    for i = 0, 3 do
        b:Add("wood", ChamferBoxGeometry(1.8, 0.055, 0.105, 0.01):Translate(0, 0.44, -0.17 + i * 0.115))
    end
    for i = 0, 1 do
        b:Add("wood", ChamferBoxGeometry(1.8, 0.10, 0.055, 0.01):Translate(0, 0.68 + i * 0.14, 0.24 + i * 0.02))
    end
    for _, x in ipairs({ -0.72, 0.72 }) do
        b:Add("metal", ChamferBoxGeometry(0.06, 0.42, 0.42, 0.008):Translate(x, 0.21, 0.0))
    end
    return b:Build()
end

---@return PropBuilderProp
local function BuildBinProp()
    local b = PropBuilder.new()
    b:Add("metal", ChamferBoxGeometry(0.42, 0.72, 0.42, 0.02):Translate(0, 0.36, 0))
    b:Add("rim", ChamferBoxGeometry(0.46, 0.06, 0.46, 0.01):Translate(0, 0.75, 0))
    return b:Build()
end

---@return PropBuilderProp
local function BuildBikeProp()
    local b = PropBuilder.new()
    for _, z in ipairs({ -0.55, 0.55 }) do
        b:Add("tire", ChamferBoxGeometry(0.06, 0.66, 0.66, 0.28):Translate(0, 0.34, z))
    end
    AddTube(b, "frame", Vector3(0, 0.38, -0.55), Vector3(0, 0.95, 0.0), 0.032)
    AddTube(b, "frame", Vector3(0, 0.95, 0.0), Vector3(0, 0.38, 0.55), 0.032)
    AddTube(b, "frame", Vector3(0, 0.38, -0.55), Vector3(0, 0.38, 0.55), 0.032)
    AddTube(b, "frame", Vector3(0, 0.95, 0.0), Vector3(0, 1.15, -0.12), 0.03)
    b:Add("seat", ChamferBoxGeometry(0.26, 0.06, 0.36, 0.02):Translate(0, 1.17, -0.16))
    return b:Build()
end

---@param root Node
---@param mats GameMaterials
---@param extAtlas DecalAtlas
local function BuildStreetFurniture(root, mats, extAtlas)
    local group = U.Pivot(root, "StreetFurniture", Vector3(0, 0, 0))

    -- 门口两块木质菜单立牌（对齐参考图）
    for i, x in ipairs({ -5.4, 5.4 }) do
        local board = U.Pivot(group, "MenuBoard" .. i, Vector3(x, PLAZA_TOP, 11.4))
        board.rotation = Quaternion(-12 + i * 24, Vector3.UP)
        U.Box(board, "Frame", Vector3(0.86, 1.15, 0.07), mats.timberDark, Vector3(0, 0.62, 0), nil, false)
        U.Box(board, "Leg", Vector3(0.06, 0.62, 0.06), mats.timberDark, Vector3(0, 0.31, -0.10), nil, false)
        Decals.Place(board, extAtlas, "ext_board", 1.02, Vector3(0, 0.64, 0.045), Vector3(0, 0, 1))
    end

    -- 木长椅与垃圾桶
    local benchProp = BuildBenchProp()
    for i, p in ipairs({ Vector3(-10.8, 0, 11.6), Vector3(10.8, 0, 11.6) }) do
        local node = U.Pivot(group, "Bench" .. i, Vector3(p.x, PLAZA_TOP, p.z))
        PropBuilder.Attach(node, benchProp, { wood = mats.barTop, metal = mats.darkSteel })
    end
    local binProp = BuildBinProp()
    for i, p in ipairs({ Vector3(-12.4, 0, 10.4), Vector3(12.4, 0, 10.4) }) do
        local node = U.Pivot(group, "Bin" .. i, Vector3(p.x, PLAZA_TOP, p.z))
        PropBuilder.Attach(node, binProp, { metal = mats.timberDark, rim = mats.brass })
    end

    -- 靠墙的自行车
    local bikeNode = U.Pivot(group, "Bicycle", Vector3(-9.4, PLAZA_TOP, 10.0))
    bikeNode.rotation = Quaternion(20, Vector3.UP)
    PropBuilder.Attach(bikeNode, BuildBikeProp(),
        { frame = mats.brass, tire = mats.blackMetal, seat = mats.timberDark })

    -- 门口两侧绿植花箱
    for i, x in ipairs({ -4.2, 4.2 }) do
        U.Box(group, "Planter" .. i, Vector3(1.5, 0.45, 0.55), mats.timberDark,
            Vector3(x, PLAZA_TOP + 0.22, 10.3))
        for k = -1, 1 do
            AddModel(group, "Shrub" .. i .. "_" .. k,
                SphereGeometry(0.32, 10, 8):Translate(x + k * 0.45, PLAZA_TOP + 0.62, 10.3), mats.leaf, false)
        end
    end
end

-- ===== 立面装饰：外墙彩绘 LOGO、员工通道小门、落水管 =====
---@param root Node
---@param mats GameMaterials
---@param extAtlas DecalAtlas
local function BuildWallDressing(root, mats, extAtlas)
    local group = U.Pivot(root, "WallDressing", Vector3(0, 0, 0))

    -- 东墙（厨房外墙）：砖面 LOGO 木匾
    Decals.Place(group, extAtlas, "ext_logo", 1.05, Vector3(12.27, 3.0, 3.4), Vector3(1, 0, 0))
    U.Box(group, "ConduitV", Vector3(0.07, 4.1, 0.07), mats.darkSteel, Vector3(12.31, 2.1, 4.95), nil, false)
    U.Box(group, "ConduitH", Vector3(0.07, 0.07, 2.6), mats.darkSteel, Vector3(12.31, 4.1, 3.7), nil, false)
    U.Box(group, "MeterBox", Vector3(0.18, 0.52, 0.40), mats.timberDark, Vector3(12.33, 1.55, 4.95))

    -- 员工通道小门 + 门牌 + 壁灯
    U.Box(group, "StaffDoor", Vector3(0.08, 2.05, 0.95), mats.timberDark, Vector3(12.28, 1.05, -2.7))
    U.Box(group, "StaffDoorFrame", Vector3(0.10, 2.16, 0.07), mats.brass, Vector3(12.27, 1.09, -3.21))
    U.Box(group, "StaffDoorFrame2", Vector3(0.10, 2.16, 0.07), mats.brass, Vector3(12.27, 1.09, -2.19))
    U.Box(group, "StaffDoorLamp", Vector3(0.05, 0.03, 0.26), mats.lampWarm,
        Vector3(12.44, 2.39, -2.7), nil, false)
    local staffLight = group:CreateChild("StaffDoorLight")
    staffLight.position = Vector3(12.7, 2.35, -2.7)
    local sl = staffLight:CreateComponent("Light")
    sl.lightType = LIGHT_POINT
    sl.color = Color(1.0, 0.80, 0.52)
    sl.brightness = 2.2
    sl.range = 7.5
    sl.castShadows = false
    Decals.Place(group, extAtlas, "ext_staff", 0.26, Vector3(12.33, 1.78, -2.7), Vector3(1, 0, 0))

    -- 侧面壁灯
    for i, p in ipairs({ Vector3(-12.5, 3.35, 6.6), Vector3(12.5, 3.35, 6.6) }) do
        local lamp = U.Pivot(group, "WallSconce" .. i, p)
        U.Box(lamp, "Shade", Vector3(0.26, 0.10, 0.22), mats.timberDark, Vector3(0, 0, 0), nil, false)
        U.Box(lamp, "Lens", Vector3(0.18, 0.035, 0.16), mats.lampWarm,
            Vector3(0, -0.06, 0), nil, false)
        local lightNode = lamp:CreateChild("Light")
        local l = lightNode:CreateComponent("Light")
        l.lightType = LIGHT_POINT
        l.color = Color(1.0, 0.80, 0.50)
        l.brightness = 3.0
        l.range = 8.0
        l.castShadows = false
    end
end

-- ===== 屋面装饰：烟囱 / 通风帽（随瓦顶显隐登记）=====
---@param root Node
---@param mats GameMaterials
local function BuildRoofDressing(root, mats)
    local roof = U.Pivot(root, "RoofDressing", Vector3(0, 0, 0))
    roof:AddTag("NoStaticMerge")

    ---@param node Node
    local function Track(node)
        node:AddTag("NoStaticMerge")
        Room.AddRoofCover(node)
        return node
    end

    -- 两组砖砌烟囱
    for i, p in ipairs({ Vector3(-6.0, ROOF_TOP - 0.4, -2.0), Vector3(6.5, ROOF_TOP - 0.4, 2.0) }) do
        Track(U.Box(roof, "Chimney" .. i, Vector3(0.85, 1.5, 0.75), mats.brickWarm,
            Vector3(p.x, p.y, p.z)))
        Track(U.Box(roof, "ChimneyCap" .. i, Vector3(1.0, 0.14, 0.9), mats.timberDark,
            Vector3(p.x, p.y + 0.8, p.z)))
    end
    -- 通风帽
    for i, p in ipairs({ Vector3(-2.6, ROOF_TOP, -5.0), Vector3(9.4, ROOF_TOP, -1.2) }) do
        Track(AddModel(roof, "RoofVentPipe" .. i,
            CylinderGeometry(0.17, 0.17, 0.55, 14):Translate(p.x, p.y + 0.30, p.z), mats.darkSteel, false))
        Track(AddModel(roof, "RoofVentCap" .. i,
            ConeGeometry(0.32, 0.24, 16):Translate(p.x, p.y + 0.66, p.z), mats.brass, false))
    end
end

--- 搭建店外场景
---@param root Node
---@param mats GameMaterials
---@param extAtlas? DecalAtlas 由 Restaurant.Build 统一创建并复用
function Exterior.Build(root, mats, extAtlas)
    extAtlas = extAtlas or Decals.CreateExterior()

    local group = U.Pivot(root, "ExteriorGroup", Vector3(0, 0, 0))
    BuildGround(group, mats)
    BuildStreetRail(group, mats)
    BuildStreetLamps(group, mats)
    BuildStreetTrees(group, mats)
    BuildStreetFurniture(group, mats, extAtlas)
    BuildWallDressing(group, mats, extAtlas)
    BuildRoofDressing(group, mats)

    print("[清馨] 店外雨夜街景已搭建")
end

return Exterior
