-- 建筑主体（两层砖木街角酒馆）：暗红砖墙、深木梁柱、黑木框落地窗、
-- 红色波纹雨棚、霓虹 444 招牌、二层木格窗与铁栏杆阳台、灰瓦坡顶
local U = require("Game.Util")
local Decals = require("Game.Decals")

local Room = {}

---@class AutoDoorPanel
---@field node Node
---@field closedX number
---@field dir number
---@field current number

---@type AutoDoorPanel[]
local autoDoors_ = {}

-- 第二位接近门口的活物（例如进店点餐的顾客）
---@type Vector3|nil
local extraTrigger_ = nil

-- 二层露台雅座（装修买下后显示）；瓦顶盖板在启用后需要让位
---@type Node|nil
local floor2Group_
---@type Node[]
local roofCoverNodes_ = {}
local secondFloorEnabled_ = false

--- 同步瓦顶与二层露台显隐
local function ApplyRoofState()
    for _, node in ipairs(roofCoverNodes_) do
        node:SetEnabled(not secondFloorEnabled_)
    end
    if floor2Group_ ~= nil then
        floor2Group_:SetDeepEnabled(secondFloorEnabled_)
    end
end

local HALF_X = 12.0
local HALF_Z = 8.0
local WALL_H = 4.2
local F2_BASE = 4.42
local F2_TOP = 7.8

--- 黑木框玻璃窗：木立框 + 上下横框 + 中挺 + 淡蓝玻璃
---@param parent Node
---@param name string
---@param width number
---@param height number
---@param position Vector3
---@param rotation Quaternion|nil
---@param mats GameMaterials
function Room.Window(parent, name, width, height, position, rotation, mats)
    local node = parent:CreateChild(name)
    node.position = position
    if rotation ~= nil then
        node.rotation = rotation
    end

    local glassNode = node:CreateChild("Glass")
    local glassModel = glassNode:CreateComponent("StaticModel")
    glassModel.model = ChamferBoxGeometry(width, height, 0.02, 0.003):ToModel()
    glassModel.material = mats.glass
    glassModel.castShadows = false

    local t = 0.09
    local d = 0.12
    U.Box(node, "FrameTop", Vector3(width, t, d), mats.timberDark, Vector3(0, height / 2 - t / 2, 0))
    U.Box(node, "FrameBottom", Vector3(width, t, d), mats.timberDark, Vector3(0, -height / 2 + t / 2, 0))
    U.Box(node, "FrameLeft", Vector3(t, height, d), mats.timberDark, Vector3(-width / 2 + t / 2, 0, 0))
    U.Box(node, "FrameRight", Vector3(t, height, d), mats.timberDark, Vector3(width / 2 - t / 2, 0, 0))
    U.Box(node, "FrameMullion", Vector3(0.07, height - 2 * t, 0.07), mats.timberDark, Vector3(0, 0, 0))
    U.Box(node, "FrameCross", Vector3(width - 2 * t, 0.06, 0.07), mats.timberDark, Vector3(0, 0.15, 0))
    return node
end

--- 一扇自动滑动黑木框玻璃门（门洞与感应逻辑沿用原坐标）
---@param root Node
---@param mats GameMaterials
---@param closedX number
---@param dir number
---@param z number
local function BuildSlidingPanel(root, mats, closedX, dir, z)
    local node = root:CreateChild("AutoDoor")
    node:AddTag("NoStaticMerge")
    node.position = Vector3(closedX, 0, z + 0.06)

    U.Box(node, "FrameTop", Vector3(1.95, 0.12, 0.1), mats.timberDark, Vector3(0, 2.5, 0))
    U.Box(node, "FrameBottom", Vector3(1.95, 0.12, 0.1), mats.timberDark, Vector3(0, 0.06, 0))
    U.Box(node, "FrameLeft", Vector3(0.1, 2.5, 0.1), mats.timberDark, Vector3(-0.94, 1.25, 0))
    U.Box(node, "FrameRight", Vector3(0.1, 2.5, 0.1), mats.timberDark, Vector3(0.94, 1.25, 0))
    U.Box(node, "Glass", Vector3(1.82, 2.30, 0.02), mats.glass, Vector3(0, 1.29, 0), nil, false)
    U.Box(node, "FrameCross", Vector3(1.82, 0.07, 0.07), mats.timberDark, Vector3(0, 1.75, 0))

    autoDoors_[#autoDoors_ + 1] = { node = node, closedX = closedX, dir = dir, current = 0.0 }
end

--- 红色波纹金属雨棚（沿 X 方向一排起伏瓦棱）
---@param root Node
---@param mats GameMaterials
---@param prefix string
---@param cx number
---@param cy number
---@param cz number
---@param width number
---@param depth number
local function BuildAwning(root, mats, prefix, cx, cy, cz, width, depth)
    local base = U.Box(root, prefix .. "AwningBase", Vector3(width, 0.06, depth), mats.signPanel,
        Vector3(cx, cy, cz), nil, false)
    base:AddTag("NoStaticMerge")
    -- 波纹棱：细分条带，交替明暗制造金属瓦楞感
    local ribs = 26
    local ribW = width / ribs
    for i = 0, ribs - 1 do
        local x = cx - width / 2 + ribW * (i + 0.5)
        U.Box(root, prefix .. "AwningRib" .. i, Vector3(ribW * 0.86, 0.035, depth * 0.98),
            (i % 2 == 0) and mats.signPanel or mats.brickWarm,
            Vector3(x, cy + 0.05, cz), nil, false)
    end
    U.Box(root, prefix .. "AwningLip", Vector3(width, 0.11, 0.12), mats.neonRed,
        Vector3(cx, cy - 0.02, cz + depth / 2), nil, false)
end

--- 南立面：暗红砖墙 + 黑木框落地玻璃 + 红色波纹雨棚 + 霓虹 444 招牌
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
---@param extAtlas DecalAtlas 店外专用图集（橱窗海报 / 营业中霓虹）
local function BuildSouthWall(root, mats, atlas, extAtlas)
    local z = HALF_Z

    -- 一层砖砌墙垛与腰线（中间 4 米留门洞）
    U.Box(root, "SouthPierL", Vector3(0.8, WALL_H, 0.42), mats.brickDark, Vector3(-11.6, WALL_H / 2, z))
    U.Box(root, "SouthPierR", Vector3(0.8, WALL_H, 0.42), mats.brickDark, Vector3(11.6, WALL_H / 2, z))
    U.Box(root, "SouthBase", Vector3(24.4, 0.42, 0.5), mats.brickWarm, Vector3(0, 0.21, z + 0.04))
    U.Box(root, "SouthStringCourse", Vector3(24.4, 0.20, 0.52), mats.timberDark,
        Vector3(0, F2_BASE - 0.10, z + 0.04))

    -- 黑木框落地玻璃门面：竖向木立框分隔
    ---@type number[]
    local mullions = { -11.2, -9.2, -7.2, -5.2, -3.2, -2.0, 2.0, 3.2, 5.2, 7.2, 9.2, 11.2 }
    for i, x in ipairs(mullions) do
        U.Box(root, "TimberMullion" .. i, Vector3(0.14, 3.55, 0.18), mats.timberDark,
            Vector3(x, 1.98, z + 0.02))
    end
    for i = 1, #mullions - 1 do
        local a = mullions[i] or 0
        local b = mullions[i + 1] or 0
        if not (a >= -2.0 and b <= 2.0) then
            local width = b - a - 0.16
            Room.Window(root, "StoreWindow" .. i, width, 3.45,
                Vector3((a + b) / 2, 1.98, z + 0.02), nil, mats)
        end
    end
    -- 门洞上方木过梁 + 亮子
    U.Box(root, "DoorHeader", Vector3(4.2, 0.22, 0.24), mats.timberDark, Vector3(0, 2.68, z + 0.02))
    Room.Window(root, "DoorTransom", 3.9, 1.05, Vector3(0, 3.30, z + 0.02), nil, mats)

    -- 自动感应滑动玻璃门（门洞 x=-2..2 / z=8 与顾客路线一致）
    BuildSlidingPanel(root, mats, -0.98, -1.0, z)
    BuildSlidingPanel(root, mats, 0.98, 1.0, z)
    U.Box(root, "DoorTrack", Vector3(4.2, 0.06, 0.14), mats.timberDark, Vector3(0, 2.56, z + 0.06))
    U.Box(root, "DoorFloorGuide", Vector3(4.0, 0.03, 0.08), mats.brass, Vector3(0, 0.02, z + 0.06))

    -- 红色波纹雨棚横贯门面，下沿嵌暖白筒灯
    BuildAwning(root, mats, "South", 0, 3.86, 9.02, 22.6, 2.0)
    for _, x in ipairs({ -9.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0 }) do
        U.Box(root, "AwningDownlight" .. tostring(math.floor(x * 10)), Vector3(0.36, 0.03, 0.36),
            mats.neonWarm, Vector3(x, 3.80, 9.15), nil, false)
    end
    -- 雨棚支撑铁柱
    U.Box(root, "AwningPostL", Vector3(0.1, 3.8, 0.1), mats.timberDark, Vector3(-11.0, 1.9, 9.9))
    U.Box(root, "AwningPostR", Vector3(0.1, 3.8, 0.1), mats.timberDark, Vector3(11.0, 1.9, 9.9))

    -- 霓虹 444 招牌：挂在二层砖墙腰线上，暖红底 + 金黄发光字 + 汉堡图标
    local signW = 12.0
    U.Box(root, "SignBox", Vector3(signW, 1.30, 0.22), mats.signPanel, Vector3(0, 5.16, z + 0.30))
    U.Box(root, "SignFrameTop", Vector3(signW + 0.2, 0.12, 0.28), mats.timberDark,
        Vector3(0, 5.87, z + 0.30))
    Decals.Place(root, atlas, "sign", 1.12, Vector3(0, 5.16, z + 1.12), Vector3(0, 0, 1))
    U.Box(root, "SignNeonRed", Vector3(signW + 0.35, 0.055, 0.06), mats.neonRed,
        Vector3(0, 4.47, z + 1.12), nil, false)
    U.Box(root, "SignNeonGold", Vector3(signW, 0.022, 0.05), mats.neonGold,
        Vector3(0, 5.83, z + 1.12), nil, false)
    for _, x in ipairs({ -3.6, 0.0, 3.6 }) do
        local lampNode = root:CreateChild("SignSpot" .. tostring(math.floor(x * 10)))
        lampNode.position = Vector3(x, 5.55, z + 0.9)
        local lamp = lampNode:CreateComponent("Light")
        lamp.lightType = LIGHT_POINT
        lamp.color = Color(1.0, 0.72, 0.42)
        lamp.brightness = 5.0
        lamp.range = 6.5
        lamp.castShadows = false
    end

    -- 橱窗上的暖橙食物海报 + 营业中霓虹
    for _, x in ipairs({ -9.9, -7.9, 7.9, 9.9 }) do
        Decals.Place(root, extAtlas, "poster", 1.20, Vector3(x, 2.05, z + 0.13), Vector3(0, 0, 1))
    end
    Decals.Place(root, extAtlas, "business", 0.44, Vector3(9.3, 2.95, z + 0.13), Vector3(0, 0, 1))
    Decals.Place(root, atlas, "open", 0.32, Vector3(-6.0, 2.15, z - 0.015), Vector3(0, 0, -1))
end

--- 西墙：暗红砖墙 + 两扇木框玻璃窗 + 深木腰线
---@param root Node
---@param mats GameMaterials
local function BuildWestWall(root, mats)
    local x = -HALF_X - 0.12
    U.Box(root, "WestWall", Vector3(0.28, WALL_H, 16.4), mats.brickDark, Vector3(x, WALL_H / 2, 0))
    U.Box(root, "WestBase", Vector3(0.32, 0.42, 16.4), mats.brickWarm, Vector3(x, 0.21, 0))
    U.Box(root, "WestStringCourse", Vector3(0.34, 0.20, 16.4), mats.timberDark,
        Vector3(x, F2_BASE - 0.10, 0))
    -- 窗洞用木框玻璃盖在砖墙前，形成内嵌感
    for i, z in ipairs({ -3.5, 3.5 }) do
        Room.Window(root, "WestWindow" .. i, 3.6, 2.3, Vector3(-HALF_X + 0.04, 2.0, z),
            Quaternion(90, Vector3.UP), mats)
    end
end

--- 北墙：暗红砖墙 + 木梁 + LOGO 木匾
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildNorthWall(root, mats, atlas)
    local z = -HALF_Z - 0.12
    U.Box(root, "NorthWall", Vector3(24.4, WALL_H, 0.28), mats.brickDark, Vector3(0, WALL_H / 2, z))
    U.Box(root, "NorthBase", Vector3(24.4, 0.42, 0.32), mats.brickWarm, Vector3(0, 0.21, z))
    U.Box(root, "NorthStringCourse", Vector3(24.4, 0.20, 0.34), mats.timberDark,
        Vector3(0, F2_BASE - 0.10, z))
    U.Box(root, "LogoPanel", Vector3(1.75, 1.75, 0.10), mats.timberDark, Vector3(0, 2.95, -HALF_Z + 0.05))
    Decals.Place(root, atlas, "logo", 1.25, Vector3(0, 2.95, -HALF_Z + 0.105), Vector3(0, 0, 1))
end

--- 二层砖木主体：暗红砖 + 深木梁柱 + 木格窗 + 外挑铁栏杆阳台
---@param root Node
---@param mats GameMaterials
local function BuildSecondFloorBody(root, mats)
    local group = U.Pivot(root, "UpperStorey", Vector3(0, 0, 0))
    group:AddTag("NoStaticMerge")
    local midY = (F2_BASE + F2_TOP) / 2
    local h = F2_TOP - F2_BASE

    ---@param name string
    ---@param size Vector3
    ---@param material Material
    ---@param position Vector3
    ---@param castShadows? boolean
    ---@return Node
    local function FB(name, size, material, position, castShadows)
        local node = U.Box(group, name, size, material, position, nil, castShadows)
        node:AddTag("NoStaticMerge")
        return node
    end

    -- 四面砖墙
    FB("F2SouthWall", Vector3(24.6, h, 0.30), mats.brickDark, Vector3(0, midY, HALF_Z))
    FB("F2NorthWall", Vector3(24.6, h, 0.30), mats.brickDark, Vector3(0, midY, -HALF_Z))
    FB("F2WestWall", Vector3(0.30, h, 16.5), mats.brickDark, Vector3(-HALF_X, midY, 0))
    FB("F2EastWall", Vector3(0.30, h, 16.5), mats.brickDark, Vector3(HALF_X, midY, 0))
    -- 砖砌腰线与檐口木带
    FB("F2SillBand", Vector3(24.8, 0.22, 0.36), mats.brickWarm, Vector3(0, F2_BASE + 0.12, HALF_Z))
    FB("F2Cornice", Vector3(25.0, 0.28, 0.44), mats.timberDark, Vector3(0, F2_TOP - 0.06, 0))
    -- 外露深木立柱（柱距 3.9 米）
    for i, x in ipairs({ -11.7, -7.8, -3.9, 0.0, 3.9, 7.8, 11.7 }) do
        FB("F2TimberPostS" .. i, Vector3(0.24, h, 0.36), mats.timberDark, Vector3(x, midY, HALF_Z + 0.06))
        FB("F2TimberPostN" .. i, Vector3(0.24, h, 0.36), mats.timberDark, Vector3(x, midY, -HALF_Z - 0.06))
    end
    for _, z in ipairs({ -7.8, -3.9, 0.0, 3.9, 7.8 }) do
        FB("F2TimberPostW" .. tostring(math.floor(z)), Vector3(0.36, h, 0.24), mats.timberDark,
            Vector3(-HALF_X - 0.06, midY, z))
        FB("F2TimberPostE" .. tostring(math.floor(z)), Vector3(0.36, h, 0.24), mats.timberDark,
            Vector3(HALF_X + 0.06, midY, z))
    end

    -- 二层木格窗（暖光窗带），南面 5 扇 / 侧面各 4 扇
    for i, x in ipairs({ -9.3, -4.65, 0.0, 4.65, 9.3 }) do
        local w = Room.Window(group, "F2SouthWin" .. i, 3.3, 1.95,
            Vector3(x, F2_BASE + 1.75, HALF_Z + 0.20), nil, mats)
        w:AddTag("NoStaticMerge")
        FB("F2SouthWinGlow" .. i, Vector3(3.05, 1.72, 0.02), mats.windowGlow,
            Vector3(x, F2_BASE + 1.75, HALF_Z + 0.12), false)
    end
    for i, z in ipairs({ -5.25, -1.75, 1.75, 5.25 }) do
        local w = Room.Window(group, "F2WestWin" .. i, 2.7, 1.95,
            Vector3(-HALF_X - 0.20, F2_BASE + 1.75, z), Quaternion(90, Vector3.UP), mats)
        w:AddTag("NoStaticMerge")
        local e = Room.Window(group, "F2EastWin" .. i, 2.7, 1.95,
            Vector3(HALF_X + 0.20, F2_BASE + 1.75, z), Quaternion(90, Vector3.UP), mats)
        e:AddTag("NoStaticMerge")
    end

    -- 外挑铁栏杆阳台（参考图招牌后的二层栏杆）
    FB("F2BalconySlab", Vector3(24.0, 0.14, 0.9), mats.timberDark, Vector3(0, F2_BASE + 0.02, HALF_Z + 0.52))
    for i = 0, 24 do
        local x = -11.7 + i * 0.975
        FB("F2Baluster" .. i, Vector3(0.045, 0.86, 0.045), mats.darkSteel,
            Vector3(x, F2_BASE + 0.52, HALF_Z + 0.92), false)
    end
    FB("F2BalconyRail", Vector3(24.0, 0.07, 0.09), mats.brass,
        Vector3(0, F2_BASE + 0.95, HALF_Z + 0.92), false)
end

--- 灰瓦坡顶：双坡屋面（用两排斜板阶梯近似瓦楞）+ 屋脊 + 檐沟
---@param root Node
---@param mats GameMaterials
local function BuildGableRoof(root, mats)
    local roof = U.Pivot(root, "GableRoof", Vector3(0, 0, 0))
    roof:AddTag("NoStaticMerge")

    ---@param name string
    ---@param size Vector3
    ---@param material Material
    ---@param position Vector3
    ---@param rotation? Quaternion
    ---@param castShadows? boolean
    ---@return Node
    local function RB(name, size, material, position, rotation, castShadows)
        local node = U.Box(roof, name, size, material, position, rotation, castShadows)
        node:AddTag("NoStaticMerge")
        roofCoverNodes_[#roofCoverNodes_ + 1] = node
        return node
    end

    -- 室内天花 / 二层地板
    U.Box(root, "Ceiling", Vector3(24.5, 0.12, 16.5), mats.timberDark, Vector3(0, F2_TOP, 0))
    U.Box(root, "UpperFloor", Vector3(24.5, 0.12, 16.5), mats.timberWarm, Vector3(0, F2_BASE, 0))

    -- 双坡：沿 Z 方向各铺 9 条斜瓦带，形成坡面
    local pitch = 21.0
    local halfSpan = 9.3
    local steps = 9
    for side = -1, 1 do
        for i = 1, steps do
            local t = (i - 0.5) / steps
            local z = side * (0.4 + t * halfSpan)
            local y = F2_TOP + 0.28 + (1.0 - t) * 2.15
            local slope = U.Box(roof, "RoofSlope" .. side .. "_" .. i,
                Vector3(25.4, 0.14, halfSpan / steps + 0.12), mats.roofTile,
                Vector3(0, y, z))
            slope.rotation = Quaternion(side * pitch, Vector3.RIGHT)
            slope:AddTag("NoStaticMerge")
            roofCoverNodes_[#roofCoverNodes_ + 1] = slope
            -- 瓦楞横脊
            RB("RoofTileRow" .. side .. "_" .. i, Vector3(25.4, 0.05, 0.08), mats.timberDark,
                Vector3(0, y + 0.09, z + side * halfSpan / (2 * steps)), nil, false)
        end
    end
    RB("RoofRidge", Vector3(25.6, 0.20, 0.42), mats.timberDark, Vector3(0, F2_TOP + 2.55, 0))
    -- 山墙三角（两侧砖砌）
    for _, x in ipairs({ -HALF_X - 0.06, HALF_X + 0.06 }) do
        for i = 1, 6 do
            local w = 16.8 * (1.0 - (i - 1) / 6)
            U.Box(roof, "GableBrick" .. tostring(math.floor(x)) .. "_" .. i,
                Vector3(0.30, 0.36, w), mats.brickDark,
                Vector3(x, F2_TOP + 0.18 + (i - 1) * 0.36, 0))
        end
    end
    -- 檐沟与檐口灯带
    for _, side in ipairs({ -1, 1 }) do
        RB("RoofGutter" .. side, Vector3(25.4, 0.10, 0.20), mats.brass,
            Vector3(0, F2_TOP + 0.32, side * 9.35), nil, false)
        RB("EaveGlow" .. side, Vector3(24.8, 0.04, 0.06), mats.amberStrip,
            Vector3(0, F2_TOP + 0.22, side * 9.20), nil, false)
    end
end

--- 二层露台雅座（装修「加建二层」买下后开启）：木桌椅 + 暖光灯串
---@param root Node
---@param mats GameMaterials
local function BuildSecondFloorTerrace(root, mats)
    local group = U.Pivot(root, "Floor2Group", Vector3(0, 0, 0))
    group:AddTag("NoStaticMerge")
    floor2Group_ = group

    ---@param name string
    ---@param size Vector3
    ---@param material Material
    ---@param position Vector3
    ---@return Node
    local function TB(name, size, material, position)
        local node = U.Box(group, name, size, material, position, nil, false)
        node:AddTag("NoStaticMerge")
        return node
    end

    -- 露台木地板与栏杆（盖住原瓦顶一部分，故瓦顶装饰在启用时让位）
    TB("TerraceDeck", Vector3(23.6, 0.12, 15.6), mats.barTop, Vector3(0, F2_TOP + 0.10, 0))
    for _, side in ipairs({ -1, 1 }) do
        for i = 0, 20 do
            local x = -11.5 + i * 1.15
            TB("TerraceBaluster" .. side .. "_" .. i, Vector3(0.05, 0.9, 0.05), mats.timberDark,
                Vector3(x, F2_TOP + 0.60, side * 7.9))
        end
        TB("TerraceRail" .. side, Vector3(23.6, 0.08, 0.10), mats.brass,
            Vector3(0, F2_TOP + 1.05, side * 7.9))
    end
    -- 两张圆桌与木凳
    for i, x in ipairs({ -6.0, 6.0 }) do
        TB("TerraceTableTop" .. i, Vector3(1.1, 0.07, 1.1), mats.barTop, Vector3(x, F2_TOP + 0.88, 0))
        TB("TerraceTableLeg" .. i, Vector3(0.12, 0.72, 0.12), mats.timberDark, Vector3(x, F2_TOP + 0.48, 0))
        for _, dz in ipairs({ -1.0, 1.0 }) do
            TB("TerraceStool" .. i .. "_" .. tostring(dz), Vector3(0.42, 0.5, 0.42), mats.timberWarm,
                Vector3(x, F2_TOP + 0.40, dz))
        end
    end
    -- 暖光灯串
    for i = 0, 11 do
        local x = -11.0 + i * 2.0
        TB("TerraceBulb" .. i, Vector3(0.10, 0.10, 0.10), mats.lampWarm,
            Vector3(x, F2_TOP + 1.55, 7.6))
    end
    group:SetDeepEnabled(false)
end

--- 店外街面：深色湿石板广场 + 砖砌勒脚（不再有故宫石桥 / 汉白玉栏杆）
---@param root Node
---@param mats GameMaterials
local function BuildExterior(root, mats)
    U.Box(root, "Street", Vector3(46, 0.5, 34), mats.plaza, Vector3(0, -0.29, 0))
    -- 门前砖砌台阶与勒脚
    U.Box(root, "DoorStep", Vector3(4.6, 0.16, 1.2), mats.brickWarm, Vector3(0, 0.02, 8.65))
    U.Box(root, "StreetBaseS", Vector3(25.0, 0.5, 0.12), mats.brickDark, Vector3(0, 0.25, 8.26))
    U.Box(root, "StreetBaseW", Vector3(0.12, 0.5, 17.0), mats.brickDark, Vector3(-12.24, 0.25, 0))
    U.Box(root, "StreetBaseN", Vector3(25.0, 0.5, 0.12), mats.brickDark, Vector3(0, 0.25, -8.26))
    U.Box(root, "StreetBaseE", Vector3(0.12, 0.5, 17.0), mats.brickDark, Vector3(12.24, 0.25, 0))
end

--- 搭建建筑主体
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
---@param extAtlas DecalAtlas
function Room.Build(root, mats, atlas, extAtlas)
    autoDoors_ = {}
    floor2Group_ = nil
    roofCoverNodes_ = {}
    secondFloorEnabled_ = false
    U.Box(root, "Floor", Vector3(24.6, 0.2, 16.6), mats.timberWarm, Vector3(0, -0.1, 0))

    BuildSouthWall(root, mats, atlas, extAtlas)
    BuildWestWall(root, mats)
    BuildNorthWall(root, mats, atlas)
    U.Box(root, "KitchenBackWall", Vector3(0.28, WALL_H, 16.48), mats.brickDark,
        Vector3(HALF_X + 0.12, WALL_H / 2, 0))
    BuildSecondFloorBody(root, mats)
    BuildGableRoof(root, mats)
    BuildSecondFloorTerrace(root, mats)
    BuildExterior(root, mats)
end

--- 注册随瓦顶一起显隐的附加装饰节点
---@param node Node
function Room.AddRoofCover(node)
    roofCoverNodes_[#roofCoverNodes_ + 1] = node
end

--- 是否显示二层露台雅座（装修买下「加建二层」后开启）
---@param enabled boolean
function Room.SetSecondFloor(enabled)
    secondFloorEnabled_ = enabled == true
    ApplyRoofState()
end

--- 设置第二位会触发自动门的角色位置（每帧由顾客更新）
---@param x number
---@param z number
function Room.SetExtraDoorTrigger(x, z)
    extraTrigger_ = Vector3(x, 0, z)
end

--- 玩家靠近大门时自动滑开（顾客靠近时也开）
---@param position Vector3
---@param dt number
function Room.UpdateDoors(position, dt)
    ---@param x number
    ---@param z number
    local function NearDoor(x, z)
        local dx = x
        local dz = z - HALF_Z
        return dx * dx + dz * dz < 20.25
    end

    local target = 0.0
    if NearDoor(position.x, position.z)
        or (extraTrigger_ ~= nil and NearDoor(extraTrigger_.x, extraTrigger_.z)) then
        target = 1.0
    end
    for _, door in ipairs(autoDoors_) do
        door.current = door.current + (target - door.current) * math.min(1.0, dt * 4.0)
        door.node.position = Vector3(door.closedX + door.dir * 1.95 * door.current, 0, HALF_Z + 0.06)
    end
end

return Room
