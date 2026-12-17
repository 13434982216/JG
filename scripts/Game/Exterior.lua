-- 店外场景：街道 / 人行道 / 路灯 / 绿篱 / 长椅 / 菜单立牌 / 外墙设备 / 屋顶设备 / 远景城市剪影
-- 只为观感服务：不改变可走范围与种树区域，所有静态几何都走 Room / Restaurant 的合批管线
local U = require("Game.Util")
local Decals = require("Game.Decals")
local Room = require("Game.Room")
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local Exterior = {}

-- 店前广场高度（Room.BuildExterior 的 Plaza 上表面）
local PLAZA_TOP = -0.04
local ROOF_TOP = 4.58

-- ===== 小工具 =====

--- 在 PropBuilder 里沿两点放一根圆管（车架、栏杆、管道通用）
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

--- 确定性伪随机（远景楼窗排列用，避免每次运行外观抖动）
---@param seed integer
---@return fun(min: number, max: number): number
local function MakeRand(seed)
    local state = seed % 2147483647
    if state <= 0 then
        state = state + 2147483646
    end
    return function(minV, maxV)
        state = (state * 16807) % 2147483647
        local t = state / 2147483647
        return minV + (maxV - minV) * t
    end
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

--- 简单网格节点（圆柱 / 球体等，非 ChamferBox 时用）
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

-- ===== 地面与街道 =====
---@param root Node
---@param mats GameMaterials
local function BuildGroundStreet(root, mats)
    local street = U.Pivot(root, "StreetGroup", Vector3(0, 0, 0))

    -- 城市底地：填掉广场四周的虚空，夜空里不再是一块浮着的板
    U.Box(street, "CityGround", Vector3(160, 0.4, 150), mats.asphalt, Vector3(0, -0.26, 0), nil, false)

    -- 前侧人行道（广场外沿到路缘）
    U.Box(street, "FrontSidewalk", Vector3(160, 0.14, 2.5), mats.sidewalkMat, Vector3(0, -0.05, 18.35), nil, false)
    -- 人行道路缘石
    U.Box(street, "FrontCurb", Vector3(160, 0.22, 0.24), mats.curbStone, Vector3(0, 0.07, 19.62), nil, false)
    -- 车行道（微湿沥青）
    U.Box(street, "Road", Vector3(160, 0.12, 8.8), mats.asphalt, Vector3(0, -0.06, 24.14), nil, false)
    -- 对面路缘与对面人行道
    U.Box(street, "FarCurb", Vector3(160, 0.22, 0.24), mats.curbStone, Vector3(0, 0.07, 28.66), nil, false)
    U.Box(street, "FarSidewalk", Vector3(160, 0.14, 3.4), mats.sidewalkMat, Vector3(0, -0.05, 30.48), nil, false)

    -- 广场左右两侧与背面的人行道围边
    for _, side in ipairs({ -1, 1 }) do
        U.Box(street, side < 0 and "WestSidewalk" or "EastSidewalk", Vector3(3.2, 0.14, 34.4),
            mats.sidewalkMat, Vector3(side * 24.75, -0.05, 0), nil, false)
        U.Box(street, side < 0 and "WestCurbOuter" or "EastCurbOuter", Vector3(0.24, 0.22, 34.6),
            mats.curbStone, Vector3(side * 26.4, 0.07, 0), nil, false)
        -- 背面人行道
        U.Box(street, side < 0 and "BackSidewalkW" or "BackSidewalkE", Vector3(26.4, 0.14, 3.0),
            mats.sidewalkMat, Vector3(side * 13.2, -0.05, -18.6), nil, false)
    end
    U.Box(street, "BackCurb", Vector3(53.0, 0.22, 0.24), mats.curbStone, Vector3(0, 0.07, -20.12), nil, false)

    -- 车道中线虚线
    local dashIndex = 0
    for x = -54, 54, 5.0 do
        dashIndex = dashIndex + 1
        U.Box(street, "LaneDash" .. dashIndex, Vector3(2.4, 0.012, 0.14), mats.roadPaint,
            Vector3(x, 0.008, 24.14), nil, false)
    end
    -- 门前斑马线（横过车行道）
    for i = 0, 8 do
        local z = 20.15 + i * 0.92
        U.Box(street, "ZebraStripe" .. i, Vector3(3.4, 0.012, 0.46), mats.roadPaint,
            Vector3(0, 0.009, z), nil, false)
    end

    -- 广场正门引导铺装：深色步道 + 两侧浅色边石
    local walk = U.Pivot(root, "EntryWalkGroup", Vector3(0, 0, 0))
    U.Box(walk, "EntryWalk", Vector3(3.4, 0.04, 8.65), mats.pavingDark, Vector3(0, PLAZA_TOP, 12.75), nil, false)
    for _, side in ipairs({ -1, 1 }) do
        U.Box(walk, "EntryWalkEdge" .. (side < 0 and "L" or "R"), Vector3(0.16, 0.05, 8.65), mats.pavement,
            Vector3(side * 1.80, PLAZA_TOP + 0.005, 12.75), nil, false)
    end
    -- 步道上的横向分隔条
    for i, z in ipairs({ 10.6, 13.0, 15.4 }) do
        U.Box(walk, "EntryWalkBand" .. i, Vector3(3.4, 0.046, 0.16), mats.pavement,
            Vector3(0, PLAZA_TOP + 0.004, z), nil, false)
    end
    -- 门口迎宾垫
    U.Box(walk, "DoorMat", Vector3(2.9, 0.05, 1.15), mats.pavingDark, Vector3(0, PLAZA_TOP + 0.005, 8.95), nil, false)
    U.Box(walk, "DoorMatTrim", Vector3(3.0, 0.048, 0.12), mats.amberStrip, Vector3(0, PLAZA_TOP + 0.002, 8.40), nil, false)

    -- 步道两侧嵌入式地灯
    for i, z in ipairs({ 10.2, 12.2, 14.2, 16.2 }) do
        for _, side in ipairs({ -1, 1 }) do
            U.Box(walk, "WalkLight" .. i .. (side < 0 and "L" or "R"), Vector3(0.14, 0.03, 0.14),
                mats.lampWarm, Vector3(side * 1.98, PLAZA_TOP + 0.025, z), nil, false)
        end
    end
end

-- ===== 路灯 =====
---@return PropBuilderProp
local function BuildLampProp()
    local b = PropBuilder.new()
    -- 灯座 + 立柱
    b:Add("metalDark", CylinderGeometry(0.16, 0.20, 0.34, 14):Translate(0, 0.17, 0))
    b:Add("metalDark", CylinderGeometry(0.075, 0.10, 0.55, 12):Translate(0, 0.62, 0))
    b:Add("metalDark", CylinderGeometry(0.05, 0.07, 3.95, 12):Translate(0, 2.85, 0))
    -- 灯颈 + 发光灯罩 + 顶盖
    b:Add("metalDark", CylinderGeometry(0.10, 0.06, 0.12, 12):Translate(0, 4.82, 0))
    b:Add("glow", CylinderGeometry(0.12, 0.105, 0.26, 14):Translate(0, 4.99, 0), { castShadows = false })
    b:Add("metalDark", CylinderGeometry(0.21, 0.14, 0.09, 14):Translate(0, 5.16, 0))
    b:Add("metalDark", CylinderGeometry(0.04, 0.04, 0.08, 10):Translate(0, 5.24, 0))
    return b:Build()
end

---@param root Node
---@param mats GameMaterials
local function BuildLamps(root, mats)
    local prop = BuildLampProp()
    local propMats = {
        metalDark = mats.darkSteel,
        glow = mats.lampWarm,
    }
    ---@type { x: number, z: number, light: boolean, bright: number, range: number }[]
    local spots = {
        -- 门前人行道两盏（对称，作为种树俯视视角的前景框）
        { x = -13.5, z = 19.0, light = true, bright = 6.5, range = 11.0 },
        { x = 13.5, z = 19.0, light = true, bright = 6.5, range = 11.0 },
        -- 街道远侧两盏（弱一点，只做纵深感）
        { x = -30.0, z = 19.0, light = false, bright = 0, range = 0 },
        { x = 30.0, z = 19.0, light = false, bright = 0, range = 0 },
        -- 广场东 / 西两角（店侧小街）
        { x = 25.4, z = 8.2, light = true, bright = 5.2, range = 8.5 },
        { x = -25.4, z = 8.2, light = true, bright = 5.2, range = 8.5 },
        -- 对面人行道两盏（弱光，做远景灯点）
        { x = -11.0, z = 29.6, light = false, bright = 0, range = 0 },
        { x = 11.0, z = 29.6, light = false, bright = 0, range = 0 },
    }
    for i, s in ipairs(spots) do
        local node = root:CreateChild("StreetLamp" .. i)
        node.position = Vector3(s.x, 0.02, s.z)
        PropBuilder.Attach(node, prop, propMats)
        if s.light then
            local light = node:CreateComponent("Light")
            light.lightType = LIGHT_POINT
            light.color = Color(1.0, 0.78, 0.50)
            light.brightness = s.bright
            light.range = s.range
            light.castShadows = false
        end
    end
end

-- ===== 绿篱 / 花箱 =====
--- 一段带顶部起伏的绿篱
---@param parent Node
---@param name string
---@param length number
---@param height number
---@param mats GameMaterials
---@param seed integer
local function BuildHedge(parent, name, length, height, mats, seed)
    local node = parent:CreateChild(name)
    U.Box(node, "HedgeBody", Vector3(1.15, height, length), mats.hedgeGreen,
        Vector3(0, height * 0.5 - 0.02, 0))
    U.Box(node, "HedgeBase", Vector3(1.25, 0.22, length + 0.1), mats.curbStone, Vector3(0, 0.1, 0))
    local rand = MakeRand(seed)
    local count = math.floor(length / 1.35)
    for i = 1, count do
        local z = -length * 0.5 + (i - 0.5) * (length / count)
        local r = rand(0.36, 0.52)
        local geo = SphereGeometry(r, 10, 8):Scale(1.0, 0.62, 1.0):Translate(0, height - 0.12, z)
        local bump = AddModel(node, "HedgeBump" .. i, geo, (i % 3 == 0) and mats.hedgeDeep or mats.hedgeGreen)
        bump.position = Vector3(rand(-0.12, 0.12), 0, 0)
    end
end

--- 矩形花箱（石块 + 灌木 + 零星花点）
---@param parent Node
---@param name string
---@param pos Vector3
---@param mats GameMaterials
---@param seed integer
local function BuildFlowerBox(parent, name, pos, mats, seed)
    local node = parent:CreateChild(name)
    node.position = pos
    U.Box(node, "Box", Vector3(1.1, 0.46, 0.56), mats.potConcrete, Vector3(0, 0.23, 0))
    U.Box(node, "Soil", Vector3(1.0, 0.06, 0.46), mats.lawnBase, Vector3(0, 0.47, 0))
    local rand = MakeRand(seed)
    for i = 1, 4 do
        local x = -0.38 + (i - 1) * 0.25
        local r = rand(0.16, 0.24)
        AddModel(node, "Bush" .. i, SphereGeometry(r, 10, 8):Scale(1.15, 0.85, 1.0):Translate(x, 0.52 + r * 0.5, rand(-0.06, 0.06)),
            mats.hedgeDeep)
    end
    for i = 1, 5 do
        local x = rand(-0.42, 0.42)
        local z = rand(-0.16, 0.16)
        local y = rand(0.68, 0.84)
        local mat = (i % 3 == 0) and mats.flowerPink or ((i % 3 == 1) and mats.flowerWhite or mats.flowerYellow)
        AddModel(node, "Flower" .. i, SphereGeometry(0.065, 8, 6):Translate(x, y, z), mat, false)
    end
end

---@param root Node
---@param mats GameMaterials
local function BuildGreenery(root, mats)
    local group = U.Pivot(root, "GreeneryGroup", Vector3(0, 0, 0))
    -- 广场东西两侧绿篱（后退到人行道外沿，不挡种树区）
    for i, z in ipairs({ -7.5, 7.5 }) do
        local w = group:CreateChild("HedgeW" .. i)
        w.position = Vector3(-24.6, 0.0, z)
        BuildHedge(w, "HedgeW" .. i .. "_", 13.2, 1.0, mats, 100 + i)
        local e = group:CreateChild("HedgeE" .. i)
        e.position = Vector3(24.6, 0.0, z)
        BuildHedge(e, "HedgeE" .. i .. "_", 13.2, 1.0, mats, 200 + i)
    end
    -- 建筑背面绿篱
    local back = group:CreateChild("HedgeBack")
    back.position = Vector3(0, 0.0, -19.2)
    BuildHedge(back, "HedgeBack_", 34.0, 1.1, mats, 301)
    -- 广场前角花箱（在种树区之外）
    BuildFlowerBox(group, "FlowerBoxL", Vector3(-21.8, 0.0, 14.2), mats, 401)
    BuildFlowerBox(group, "FlowerBoxR", Vector3(21.8, 0.0, 14.2), mats, 402)
end

-- ===== 街具：长椅 / 菜单立牌 / 护柱 / 垃圾桶 / 自行车 =====
---@return PropBuilderProp
local function BuildBenchProp()
    local b = PropBuilder.new()
    -- 座面木条（4 根）+ 靠背木条（2 根），靠背朝 +Z（面朝店门 -Z）
    for i = 0, 3 do
        b:Add("wood", ChamferBoxGeometry(1.8, 0.055, 0.105, 0.01):Translate(0, 0.44, -0.17 + i * 0.115))
    end
    for i = 0, 1 do
        b:Add("wood", ChamferBoxGeometry(1.8, 0.10, 0.055, 0.01):Translate(0, 0.68 + i * 0.14, 0.24 + i * 0.02))
    end
    -- 深色金属腿与靠背支架
    for _, x in ipairs({ -0.72, 0.72 }) do
        b:Add("metal", ChamferBoxGeometry(0.06, 0.42, 0.42, 0.008):Translate(x, 0.21, 0.0))
        b:Add("metal", ChamferBoxGeometry(0.06, 0.44, 0.06, 0.008):Translate(x, 0.64, 0.22))
    end
    b:Add("metal", ChamferBoxGeometry(1.5, 0.05, 0.05, 0.008):Translate(0, 0.20, 0.0))
    return b:Build()
end

--- 菜单立牌：木框 + 微斜背板，正面贴菜单海报
---@param parent Node
---@param name string
---@param pos Vector3
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildMenuBoard(parent, name, pos, mats, atlas)
    local node = parent:CreateChild(name)
    node.position = pos
    local b = PropBuilder.new()
    -- 正面立板（朝向 +Z，即面向来店的客人）
    b:Add("frame", ChamferBoxGeometry(0.66, 0.84, 0.05, 0.012):Translate(0, 0.47, 0.15))
    -- 背面支撑斜板
    b:Push(Vector3(0, 0.47, -0.06), Quaternion(-16.0, Vector3.RIGHT))
    b:Add("frame", ChamferBoxGeometry(0.66, 0.84, 0.035, 0.01))
    b:Pop()
    -- 顶部小横梁 + 底部支脚
    b:Add("frame", ChamferBoxGeometry(0.72, 0.05, 0.12, 0.01):Translate(0, 0.90, 0.02))
    for _, x in ipairs({ -0.34, 0.34 }) do
        b:Add("frame", ChamferBoxGeometry(0.05, 0.05, 0.52, 0.008):Translate(x, 0.025, 0.0))
    end
    local prop = b:Build()
    PropBuilder.Attach(node, prop, { frame = mats.blackMetal })
    -- 正面菜单海报（贴花）
    Decals.Place(node, atlas, "ext_board", 0.70, Vector3(0, 0.47, 0.178), Vector3(0, 0, 1))
end

---@return PropBuilderProp
local function BuildBollardProp()
    local b = PropBuilder.new()
    b:Add("metal", CylinderGeometry(0.085, 0.095, 0.72, 12):Translate(0, 0.36, 0))
    b:Add("band", CylinderGeometry(0.10, 0.10, 0.07, 12):Translate(0, 0.56, 0), { castShadows = false })
    b:Add("metal", CylinderGeometry(0.10, 0.11, 0.06, 12):Translate(0, 0.03, 0))
    return b:Build()
end

---@return PropBuilderProp
local function BuildBinProp()
    local b = PropBuilder.new()
    b:Add("metalDark", ChamferBoxGeometry(0.42, 0.68, 0.42, 0.02):Translate(0, 0.34, 0))
    b:Add("band", ChamferBoxGeometry(0.44, 0.09, 0.44, 0.015):Translate(0, 0.69, 0))
    b:Add("metalDark", ChamferBoxGeometry(0.36, 0.05, 0.36, 0.01):Translate(0, 0.76, 0))
    return b:Build()
end

--- 靠墙停放的自行车（简化轮廓：两轮 + 车架 + 座垫 + 车把）
---@return PropBuilderProp
local function BuildBikeProp()
    local b = PropBuilder.new()
    -- 车轮：圆环立在 YZ 平面（轮轴沿 X）
    for _, z in ipairs({ -0.52, 0.52 }) do
        -- 圆环默认在 XY 平面（轮轴沿 Z）；绕 Y 转 90° 后轮轴沿 X，轮子立起
        b:Add("tire", TorusGeometry(0.31, 0.03, 8, 20):ApplyQuaternion(Quaternion(90, Vector3.UP))
            :Translate(0, 0.34, z))
        -- 轮辐简化：细横杆
        AddTube(b, "frame", Vector3(0, 0.34, z - 0.27), Vector3(0, 0.34, z + 0.27), 0.012, 6)
        AddTube(b, "frame", Vector3(0, 0.07, z), Vector3(0, 0.61, z), 0.012, 6)
    end
    -- 车架
    AddTube(b, "frame", Vector3(0, 0.34, -0.52), Vector3(0, 0.36, 0.05), 0.022, 8)
    AddTube(b, "frame", Vector3(0, 0.36, 0.05), Vector3(0, 0.80, 0.30), 0.022, 8)
    AddTube(b, "frame", Vector3(0, 0.36, 0.05), Vector3(0, 0.74, -0.22), 0.022, 8)
    AddTube(b, "frame", Vector3(0, 0.80, 0.30), Vector3(0, 0.34, 0.52), 0.022, 8)
    AddTube(b, "frame", Vector3(0, 0.74, -0.22), Vector3(0, 0.34, 0.52), 0.022, 8)
    AddTube(b, "frame", Vector3(0, 0.74, -0.22), Vector3(0, 0.34, -0.52), 0.022, 8)
    -- 座垫 + 车把
    b:Add("seat", ChamferBoxGeometry(0.09, 0.05, 0.24, 0.015):Translate(0, 0.86, -0.24))
    AddTube(b, "frame", Vector3(0, 0.80, 0.30), Vector3(0, 0.98, 0.30), 0.02, 8)
    b:Push(Vector3(0, 0.98, 0.30), Quaternion(90, Vector3.FORWARD))
    b:Add("frame", CylinderGeometry(0.018, 0.018, 0.46, 8))
    b:Pop()
    return b:Build()
end

---@param root Node
---@param mats GameMaterials
---@param extAtlas DecalAtlas
local function BuildStreetFurniture(root, mats, extAtlas)
    local group = U.Pivot(root, "StreetFurniture", Vector3(0, 0, 0))

    -- 长椅：门面两侧各一把，靠背在外侧
    local benchProp = BuildBenchProp()
    local benchMats = { wood = mats.woodDark, metal = mats.darkSteel }
    for i, x in ipairs({ -8.9, 8.9 }) do
        local node = group:CreateChild("Bench" .. i)
        node.position = Vector3(x, PLAZA_TOP, 11.6)
        PropBuilder.Attach(node, benchProp, benchMats)
    end

    -- 菜单 A 字立牌：入口两侧
    BuildMenuBoard(group, "MenuBoardL", Vector3(-6.3, PLAZA_TOP, 12.4), mats, extAtlas)
    BuildMenuBoard(group, "MenuBoardR", Vector3(6.3, PLAZA_TOP, 12.4), mats, extAtlas)

    -- 垃圾桶：长椅旁
    local binProp = BuildBinProp()
    local binMats = { metalDark = mats.darkSteel, band = mats.accentYellow }
    for i, x in ipairs({ -10.1, 10.1 }) do
        local node = group:CreateChild("Bin" .. i)
        node.position = Vector3(x, PLAZA_TOP, 11.85)
        PropBuilder.Attach(node, binProp, binMats)
    end

    -- 广场前沿护柱（路边一排）
    local bollardProp = BuildBollardProp()
    local bollardMats = { metal = mats.darkSteel, band = mats.amberStrip }
    local bx = { -10.5, -7.0, -3.8, 3.8, 7.0, 10.5 }
    for i, x in ipairs(bx) do
        local node = group:CreateChild("Bollard" .. i)
        node.position = Vector3(x, 0.02, 17.45)
        PropBuilder.Attach(node, bollardProp, bollardMats)
    end

    -- 靠东墙停的自行车
    local bikeProp = BuildBikeProp()
    local bikeNode = group:CreateChild("Bike")
    bikeNode.position = Vector3(13.15, 0.0, 6.35)
    bikeNode.rotation = Quaternion(14.0, Vector3.UP)
    PropBuilder.Attach(bikeNode, bikeProp, { frame = mats.accentRed, tire = mats.blackMetal, seat = mats.blackMetal })
end

-- ===== 建筑外墙与门面小件 =====
--- 墙面空调外机（挂墙式：支架 + 箱体 + 风扇格栅）
---@param parent Node
---@param name string
---@param pos Vector3 墙面落点（箱体中心）
---@param mats GameMaterials
local function BuildWallAC(parent, name, pos, mats)
    local node = parent:CreateChild(name)
    node.position = pos
    -- 墙在 X=12.24，外机向 +X 突出 0.42，宽高面向 +X
    U.Box(node, "Body", Vector3(0.42, 0.62, 0.98), mats.wallGrey, Vector3(0.21, 0, 0))
    U.Box(node, "Grille", Vector3(0.03, 0.5, 0.82), mats.darkSteel, Vector3(0.43, 0, 0))
    local fanNode = AddModel(node, "Fan", CylinderGeometry(0.22, 0.22, 0.05, 18), mats.steelDark)
    fanNode.position = Vector3(0.44, 0, 0.15)
    fanNode.rotation = Quaternion(90, Vector3.FORWARD)
    for i = -2, 2 do
        U.Box(node, "Louver" .. i, Vector3(0.04, 0.035, 0.86), mats.steel, Vector3(0.45, i * 0.09, 0))
    end
    for _, z in ipairs({ -0.42, 0.42 }) do
        U.Box(node, "Bracket" .. (z < 0 and "A" or "B"), Vector3(0.5, 0.06, 0.06), mats.darkSteel,
            Vector3(0.2, -0.36, z))
    end
    -- 底部冷凝水管
    U.Box(node, "Drain", Vector3(0.05, 1.3, 0.05), mats.darkSteel, Vector3(0.1, -1.0, 0.36), nil, false)
end

---@param root Node
---@param mats GameMaterials
---@param extAtlas DecalAtlas
local function BuildWallDressing(root, mats, extAtlas)
    local group = U.Pivot(root, "WallDressing", Vector3(0, 0, 0))

    -- 南立面檐口下的两盏暖光壁灯（与首页 / 种树视角补光位置呼应）
    for i, x in ipairs({ -6.0, 6.0 }) do
        local node = group:CreateChild("FasciaLamp" .. i)
        node.position = Vector3(x, 3.72, 8.36)
        U.Box(node, "Arm", Vector3(0.12, 0.10, 0.22), mats.blackMetal, Vector3(0, 0.08, 0.05))
        U.Box(node, "Shade", Vector3(0.34, 0.10, 0.28), mats.blackMetal, Vector3(0, 0.0, 0.20))
        U.Box(node, "Lens", Vector3(0.26, 0.035, 0.20), mats.lampWarm, Vector3(0, -0.065, 0.20), nil, false)
    end

    -- 玻璃幕墙踢脚处的暖色灯带
    for _, side in ipairs({ -1, 1 }) do
        U.Box(group, side < 0 and "BaseGlowL" or "BaseGlowR", Vector3(9.0, 0.045, 0.05), mats.amberStrip,
            Vector3(side * 7.0, 0.24, 8.28), nil, false)
    end

    -- 东墙（厨房侧）彩绘 LOGO、员工通道牌、外机与管线
    Decals.Place(group, extAtlas, "ext_logo", 1.05, Vector3(12.27, 3.0, 3.4), Vector3(1, 0, 0))
    BuildWallAC(group, "WallAC", Vector3(12.24, 2.55, 0.1), mats)
    BuildWallAC(group, "WallAC2", Vector3(12.24, 2.55, -6.4), mats)
    -- 沿墙的线管与配电箱
    U.Box(group, "ConduitV1", Vector3(0.07, 4.1, 0.07), mats.darkSteel, Vector3(12.31, 2.1, 4.95), nil, false)
    U.Box(group, "ConduitH1", Vector3(0.07, 0.07, 2.6), mats.darkSteel, Vector3(12.31, 4.1, 3.7), nil, false)
    U.Box(group, "MeterBox", Vector3(0.18, 0.52, 0.40), mats.steel, Vector3(12.33, 1.55, 4.95))
    U.Box(group, "MeterPanel", Vector3(0.03, 0.34, 0.28), mats.accentYellow, Vector3(12.43, 1.55, 4.95), nil, false)
    -- 员工通道小门 + 门牌
    U.Box(group, "StaffDoor", Vector3(0.08, 2.05, 0.95), mats.steelDark, Vector3(12.28, 1.05, -2.7))
    U.Box(group, "StaffDoorFrame", Vector3(0.10, 2.16, 0.07), mats.blackMetal, Vector3(12.27, 1.09, -3.21))
    U.Box(group, "StaffDoorFrame2", Vector3(0.10, 2.16, 0.07), mats.blackMetal, Vector3(12.27, 1.09, -2.19))
    U.Box(group, "StaffDoorTop", Vector3(0.10, 0.07, 1.09), mats.blackMetal, Vector3(12.27, 2.15, -2.7))
    U.Box(group, "StaffDoorLampBox", Vector3(0.16, 0.10, 0.34), mats.blackMetal, Vector3(12.42, 2.45, -2.7))
    U.Box(group, "StaffDoorLamp", Vector3(0.05, 0.03, 0.26), mats.lampWarm, Vector3(12.44, 2.39, -2.7), nil, false)
    local staffLight = group:CreateChild("StaffDoorLight")
    staffLight.position = Vector3(12.7, 2.35, -2.7)
    local sl = staffLight:CreateComponent("Light")
    sl.lightType = LIGHT_POINT
    sl.color = Color(1.0, 0.80, 0.52)
    sl.brightness = 2.2
    sl.range = 7.5
    sl.castShadows = false
    Decals.Place(group, extAtlas, "ext_staff", 0.26, Vector3(12.33, 1.78, -2.7), Vector3(1, 0, 0))
    -- 门口纸箱堆
    U.Box(group, "Crate1", Vector3(0.62, 0.44, 0.46), mats.cardboard, Vector3(13.05, 0.22, -4.35))
    U.Box(group, "Crate2", Vector3(0.56, 0.40, 0.42), mats.cardboard, Vector3(13.05, 0.64, -4.33))
    U.Box(group, "Crate3", Vector3(0.50, 0.38, 0.40), mats.plasticCrate, Vector3(13.10, 0.19, -4.86))
    -- 东墙侧的小壁灯（靠近前角，照亮彩绘与自行车）
    local wallLamp = group:CreateChild("EastWallSconce")
    wallLamp.position = Vector3(12.38, 3.35, 6.6)
    U.Box(wallLamp, "Shade", Vector3(0.26, 0.10, 0.22), mats.blackMetal, Vector3(0.13, 0, 0))
    U.Box(wallLamp, "Lens", Vector3(0.18, 0.035, 0.16), mats.lampWarm, Vector3(0.14, -0.06, 0), nil, false)
    local el = wallLamp:CreateComponent("Light")
    el.lightType = LIGHT_POINT
    el.color = Color(1.0, 0.84, 0.58)
    el.brightness = 2.4
    el.range = 8.5
    el.castShadows = false

    -- 西墙（背向首页镜头的一侧）也补一盏，走店内视角出门时两侧都有细节
    U.Box(group, "WestWallSconceShade", Vector3(0.26, 0.10, 0.22), mats.blackMetal, Vector3(-12.38, 3.35, 6.6))
    U.Box(group, "WestWallSconceLens", Vector3(0.18, 0.035, 0.16), mats.lampWarm,
        Vector3(-12.40, 3.29, 6.6), nil, false)
    local wl = group:CreateChild("WestWallSconceLight")
    wl.position = Vector3(-12.6, 3.2, 6.6)
    local wll = wl:CreateComponent("Light")
    wll.lightType = LIGHT_POINT
    wll.color = Color(1.0, 0.84, 0.58)
    wll.brightness = 2.0
    wll.range = 8.0
    wll.castShadows = false

    -- 北墙（背面）简单补两台外机与管线，俯视绕到后面时不空
    for i, x in ipairs({ -5.0, 5.0 }) do
        local ac = group:CreateChild("BackAC" .. i)
        ac.position = Vector3(x, 2.0, -8.24)
        -- 局部 +X 是外机凸出方向：绕 Y 转 90° 后落到世界 -Z（背面朝外）
        ac.rotation = Quaternion(90, Vector3.UP)
        U.Box(ac, "Body", Vector3(0.42, 0.62, 0.98), mats.wallGrey, Vector3(0.21, 0, 0))
        U.Box(ac, "Grille", Vector3(0.03, 0.5, 0.82), mats.darkSteel, Vector3(0.43, 0, 0))
    end
end

-- ===== 屋顶设备（随一层屋顶显隐，加建二层后自动收起）=====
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

    -- 屋顶通风格栅：底座 + 立管 + 蘑菇帽
    for i, p in ipairs({ Vector3(-2.6, ROOF_TOP, -4.6), Vector3(2.8, ROOF_TOP, -5.4), Vector3(9.4, ROOF_TOP, -1.2) }) do
        local base = Track(AddModel(roof, "RoofVentBase" .. i,
            ChamferBoxGeometry(0.6, 0.16, 0.6, 0.01):Translate(p.x, p.y + 0.08, p.z), mats.darkSteel))
        base.castShadows = true
        Track(AddModel(roof, "RoofVentPipe" .. i,
            CylinderGeometry(0.17, 0.17, 0.55, 14):Translate(p.x, p.y + 0.42, p.z), mats.steel))
        Track(AddModel(roof, "RoofVentCap" .. i,
            ConeGeometry(0.32, 0.24, 16):Translate(p.x, p.y + 0.82, p.z), mats.steelDark))
    end

    -- 检修口：矮基座 + 盖板
    Track(U.Box(roof, "RoofHatchBase", Vector3(1.15, 0.24, 1.15), mats.wallGrey, Vector3(9.2, ROOF_TOP + 0.12, -6.0)))
    Track(U.Box(roof, "RoofHatchLid", Vector3(1.28, 0.08, 1.28), mats.darkSteel, Vector3(9.2, ROOF_TOP + 0.28, -6.0)))

    -- 空调机组之间的金属风管
    Track(U.Box(roof, "RoofDuctA", Vector3(0.5, 0.42, 4.4), mats.steel, Vector3(-6.0, ROOF_TOP + 0.36, 0.5)))
    Track(U.Box(roof, "RoofDuctB", Vector3(11.5, 0.42, 0.5), mats.steel, Vector3(0.25, ROOF_TOP + 0.36, 2.7)))
    Track(U.Box(roof, "RoofDuctC", Vector3(0.42, 0.56, 0.42), mats.steelDark, Vector3(-6.0, ROOF_TOP + 0.30, -1.2)))
    for i, x in ipairs({ -3.4, -0.6, 2.4, 4.9 }) do
        Track(U.Box(roof, "RoofDuctJoint" .. i, Vector3(0.16, 0.48, 0.56), mats.steelDark,
            Vector3(x, ROOF_TOP + 0.36, 2.7)))
    end

    -- 屋顶女儿墙顶沿的暖色灯带（面向广场的南沿 + 东西两侧）
    Track(U.Box(roof, "ParapetGlowS", Vector3(24.9, 0.045, 0.07), mats.amberStrip, Vector3(0, 4.98, 8.55), nil, false))
    Track(U.Box(roof, "ParapetGlowW", Vector3(0.07, 0.045, 16.9), mats.amberStrip, Vector3(-12.55, 4.98, 0), nil, false))
    Track(U.Box(roof, "ParapetGlowE", Vector3(0.07, 0.045, 16.9), mats.amberStrip, Vector3(12.55, 4.98, 0), nil, false))
end

-- ===== 远景城市剪影 =====
---@param root Node
---@param mats GameMaterials
local function BuildSkyline(root, mats)
    local group = U.Pivot(root, "SkylineGroup", Vector3(0, 0, 0))
    local rand = MakeRand(20261217)

    ---@param name string
    ---@param x number
    ---@param z number
    ---@param w number 宽（X）
    ---@param d number 深（Z）
    ---@param h number 高
    ---@param mat Material
    local function AddBuilding(name, x, z, w, d, h, mat)
        -- 楼体
        local body = U.Box(group, name, Vector3(w, h, d), mat, Vector3(x, h * 0.5 - 0.1, z), nil, false)
        body:AddTag("NoCollision")
        -- 正面（+Z）与东侧（+X，面向首页镜头）的窗格
        local floors = math.floor(h / 2.4)
        local colsZ = math.max(2, math.floor(w / 1.5))
        local colsX = math.max(2, math.floor(d / 1.5))
        local litCount = 0
        for f = 1, floors - 1 do
            local y = 1.3 + f * 2.4
            for c = 1, colsZ do
                local wx = x - w * 0.5 + (c - 0.5) * (w / colsZ)
                local r = rand(0, 1)
                if r > 0.84 then
                    litCount = litCount + 1
                    local winMat = (r > 0.96) and mats.cityWinCool or mats.cityWinWarm
                    local win = U.Box(group, name .. "_w" .. litCount, Vector3(0.52, 0.68, 0.05), winMat,
                        Vector3(wx, y, z + d * 0.5 + 0.02), nil, false)
                    win:AddTag("NoCollision")
                end
            end
            for c = 1, colsX do
                local wz = z - d * 0.5 + (c - 0.5) * (d / colsX)
                local r = rand(0, 1)
                if r > 0.88 then
                    litCount = litCount + 1
                    local winMat = (r > 0.97) and mats.cityWinCool or mats.cityWinWarm
                    local win = U.Box(group, name .. "_e" .. litCount, Vector3(0.05, 0.68, 0.52), winMat,
                        Vector3(x + w * 0.5 + 0.02, y, wz), nil, false)
                    win:AddTag("NoCollision")
                end
            end
        end
        -- 楼顶小设备间
        if h > 16 then
            local box = U.Box(group, name .. "_top", Vector3(w * 0.32, 1.6, d * 0.32), mat,
                Vector3(x + w * 0.12, h + 0.6, z - d * 0.1), nil, false)
            box:AddTag("NoCollision")
        end
    end

    -- 建筑背后一排（首页镜头里位于店铺上方天际线）
    ---@type { x: number, z: number, w: number, d: number, h: number, thick: boolean }[]
    local blocks = {
        -- 店铺正后方一排（中低层，作为屋顶天际线的陪衬）
        { x = -34, z = -58, w = 12, d = 10, h = 10, thick = false },
        { x = -22, z = -52, w = 10, d = 9, h = 8, thick = true },
        { x = -11, z = -60, w = 11, d = 10, h = 12, thick = false },
        { x = -1, z = -54, w = 9, d = 9, h = 9, thick = true },
        { x = 9, z = -62, w = 11, d = 10, h = 15, thick = false },
        { x = 19, z = -53, w = 10, d = 9, h = 11, thick = true },
        { x = 29, z = -60, w = 12, d = 10, h = 13, thick = false },
        { x = 40, z = -52, w = 10, d = 9, h = 9, thick = true },
        -- 更远一排，颜色更接近夜空
        { x = -46, z = -82, w = 15, d = 11, h = 16, thick = false },
        { x = -24, z = -86, w = 13, d = 11, h = 19, thick = true },
        { x = 0, z = -90, w = 14, d = 11, h = 22, thick = false },
        { x = 24, z = -84, w = 13, d = 11, h = 18, thick = true },
        { x = 48, z = -80, w = 14, d = 11, h = 15, thick = false },
        -- 东西两侧远处沿街楼（俯视 360° 环绕时也有城市轮廓）
        { x = 62, z = -22, w = 11, d = 16, h = 12, thick = false },
        { x = 64, z = 2, w = 11, d = 14, h = 9, thick = true },
        { x = -62, z = -22, w = 11, d = 16, h = 11, thick = true },
        { x = -64, z = 2, w = 11, d = 14, h = 13, thick = false },
    }
    for i, bl in ipairs(blocks) do
        AddBuilding("Skyline" .. i, bl.x, bl.z, bl.w, bl.d, bl.h, bl.thick and mats.cityBody2 or mats.cityBody)
    end
    TagTree(group, "NoCollision")
end

--- 搭建店外场景
---@param root Node
---@param mats GameMaterials
function Exterior.Build(root, mats)
    local extAtlas = Decals.CreateExterior()

    local group = U.Pivot(root, "ExteriorGroup", Vector3(0, 0, 0))
    BuildGroundStreet(group, mats)
    BuildLamps(group, mats)
    BuildGreenery(group, mats)
    BuildStreetFurniture(group, mats, extAtlas)
    BuildWallDressing(group, mats, extAtlas)
    BuildRoofDressing(group, mats)
    BuildSkyline(group, mats)

    print("[清馨] 店外场景已搭建")
end

return Exterior
