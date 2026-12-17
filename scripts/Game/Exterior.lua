-- 店外场景：汉白玉围栏 / 石拱桥 / 宫灯 / 水池 / 门口街具 / 外墙设备 / 屋顶设备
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

-- ===== 台基与水池（故宫式台面 + 前池）=====
---@param root Node
---@param mats GameMaterials
local function BuildGround(root, mats)
    local ground = U.Pivot(root, "GroundGroup", Vector3(0, 0, 0))

    -- 远景暗色地面（兜底，不再出现城市楼群）
    U.Box(ground, "FarGround", Vector3(150, 0.3, 150), mats.terraceStone, Vector3(0, -0.95, 0), nil, false)

    -- 广场外侧的台地（东 / 西 / 北 / 远岸），顶面与广场齐平
    local bankH = 0.9
    local bankY = PLAZA_TOP - bankH * 0.5
    U.Box(ground, "TerraceWest", Vector3(37, bankH, 76), mats.terraceStone, Vector3(-41.5, bankY, 2), nil, false)
    U.Box(ground, "TerraceEast", Vector3(37, bankH, 76), mats.terraceStone, Vector3(41.5, bankY, 2), nil, false)
    U.Box(ground, "TerraceNorth", Vector3(46, bankH, 44), mats.terraceStone, Vector3(0, bankY, -39), nil, false)
    U.Box(ground, "TerraceSouth", Vector3(46, bankH, 26), mats.terraceStone, Vector3(0, bankY, 42.5), nil, false)

    -- 前池：广场正门前的水面
    local poolZ0 = 17.0
    local poolZ1 = 29.6
    local poolMid = (poolZ0 + poolZ1) * 0.5
    local poolLen = poolZ1 - poolZ0
    U.Box(ground, "PoolBed", Vector3(46, 0.2, poolLen), mats.terraceStone, Vector3(0, -0.95, poolMid), nil, false)
    U.Box(ground, "PoolWater", Vector3(46, 0.06, poolLen), mats.waterDark, Vector3(0, -0.62, poolMid), nil, false)
    -- 水池四周的汉白玉压边（南侧远岸 + 东西两侧）
    U.Box(ground, "PoolCurbS", Vector3(46.0, 0.16, 0.34), mats.marbleShade, Vector3(0, PLAZA_TOP - 0.02, poolZ1 + 0.15))
    U.Box(ground, "PoolCurbW", Vector3(0.34, 0.16, poolLen), mats.marbleShade, Vector3(-22.85, PLAZA_TOP - 0.02, poolMid))
    U.Box(ground, "PoolCurbE", Vector3(0.34, 0.16, poolLen), mats.marbleShade, Vector3(22.85, PLAZA_TOP - 0.02, poolMid))
    -- 广场临水面的石壁（让台基有厚度）
    U.Box(ground, "PoolWallFront", Vector3(46, 0.6, 0.18), mats.marbleShade, Vector3(0, -0.24, 17.06), nil, false)
    U.Box(ground, "PoolWallW", Vector3(0.18, 0.9, poolLen), mats.marbleShade, Vector3(-22.9, -0.5, poolMid), nil, false)
    U.Box(ground, "PoolWallE", Vector3(0.18, 0.9, poolLen), mats.marbleShade, Vector3(22.9, -0.5, poolMid), nil, false)
    U.Box(ground, "PoolWallFar", Vector3(46, 0.9, 0.18), mats.marbleShade, Vector3(0, -0.5, poolZ1 + 0.02), nil, false)

    -- 广场正门引导铺装：深色步道 + 两侧浅色边石（保留，衔接石桥）
    local walk = U.Pivot(root, "EntryWalkGroup", Vector3(0, 0, 0))
    U.Box(walk, "EntryWalk", Vector3(3.4, 0.04, 8.65), mats.pavingDark, Vector3(0, PLAZA_TOP, 12.75), nil, false)
    for _, side in ipairs({ -1, 1 }) do
        U.Box(walk, "EntryWalkEdge" .. (side < 0 and "L" or "R"), Vector3(0.16, 0.05, 8.65), mats.marbleWhite,
            Vector3(side * 1.80, PLAZA_TOP + 0.005, 12.75), nil, false)
    end
    for i, z in ipairs({ 10.6, 13.0, 15.4 }) do
        U.Box(walk, "EntryWalkBand" .. i, Vector3(3.4, 0.046, 0.16), mats.marbleShade,
            Vector3(0, PLAZA_TOP + 0.004, z), nil, false)
    end
    U.Box(walk, "DoorMat", Vector3(2.9, 0.05, 1.15), mats.pavingDark, Vector3(0, PLAZA_TOP + 0.005, 8.95), nil, false)
    U.Box(walk, "DoorMatTrim", Vector3(3.0, 0.048, 0.12), mats.amberStrip, Vector3(0, PLAZA_TOP + 0.002, 8.40), nil, false)
    for i, z in ipairs({ 10.2, 12.2, 14.2, 16.2 }) do
        for _, side in ipairs({ -1, 1 }) do
            U.Box(walk, "WalkLight" .. i .. (side < 0 and "L" or "R"), Vector3(0.14, 0.03, 0.14),
                mats.lampWarm, Vector3(side * 1.98, PLAZA_TOP + 0.025, z), nil, false)
        end
    end
end

-- ===== 汉白玉围栏 =====
--- 一根望柱（柱础 + 柱身 + 柱头 + 莲瓣顶珠）
---@param parent Node
---@param name string
---@param x number
---@param y number
---@param z number
---@param mats GameMaterials
---@param scale number
local function BuildRailPost(parent, name, x, y, z, mats, scale)
    local s = scale or 1.0
    local node = parent:CreateChild(name)
    node.position = Vector3(x, y, z)
    -- 柱础（方座）
    U.Box(node, "Base", Vector3(0.34 * s, 0.12 * s, 0.34 * s), mats.marbleShade, Vector3(0, 0.06 * s, 0))
    -- 柱身
    U.Box(node, "Shaft", Vector3(0.24 * s, 0.82 * s, 0.24 * s), mats.marbleWhite, Vector3(0, 0.53 * s, 0))
    -- 柱头压沿
    U.Box(node, "Cap", Vector3(0.30 * s, 0.08 * s, 0.30 * s), mats.marbleShade, Vector3(0, 0.98 * s, 0))
    -- 莲瓣座 + 望柱顶珠
    AddModel(node, "Lotus", CylinderGeometry(0.13 * s, 0.16 * s, 0.08 * s, 12):Translate(0, 1.06 * s, 0), mats.marbleWhite)
    AddModel(node, "Finial", SphereGeometry(0.115 * s, 12, 10):Translate(0, 1.19 * s, 0), mats.marbleWhite)
end

--- 一段栏板（下枋 + 栏板 + 上枋 + 两面浅浮雕暗框）
---@param parent Node
---@param name string
---@param x1 number
---@param z1 number
---@param x2 number
---@param z2 number
---@param y number
---@param mats GameMaterials
---@param height number
local function BuildRailPanel(parent, name, x1, z1, x2, z2, y, mats, height)
    local h = height or 1.0
    local dx, dz = x2 - x1, z2 - z1
    local len = math.sqrt(dx * dx + dz * dz)
    if len < 0.05 then
        return
    end
    local node = parent:CreateChild(name)
    node.position = Vector3((x1 + x2) * 0.5, y, (z1 + z2) * 0.5)
    -- 绕 Y 轴让局部 +X 对齐 (dx, dz)
    node.rotation = Quaternion(-math.deg(math.atan2(dz, dx)), Vector3.UP)

    -- 下枋（贴地）
    U.Box(node, "Bottom", Vector3(len, 0.14, 0.26), mats.marbleShade, Vector3(0, 0.07, 0))
    -- 栏板主体
    U.Box(node, "Panel", Vector3(len - 0.10, h * 0.52, 0.13), mats.marbleWhite, Vector3(0, 0.14 + h * 0.26, 0))
    -- 两面浅浮雕暗框
    for _, side in ipairs({ -1, 1 }) do
        U.Box(node, "Relief" .. (side < 0 and "A" or "B"), Vector3(len - 0.42, h * 0.30, 0.03), mats.marbleShade,
            Vector3(0, 0.14 + h * 0.26, side * 0.075), nil, false)
        U.Box(node, "ReliefCore" .. (side < 0 and "A" or "B"), Vector3(len - 0.66, h * 0.16, 0.028), mats.marbleWhite,
            Vector3(0, 0.14 + h * 0.26, side * 0.082), nil, false)
    end
    -- 上枋（拍面较宽）
    U.Box(node, "Top", Vector3(len, 0.14, 0.30), mats.marbleWhite,
        Vector3(0, 0.14 + h * 0.52 + 0.07, 0))
    -- 上枋下的束腰细条
    U.Box(node, "Band", Vector3(len - 0.06, 0.04, 0.20), mats.marbleShade,
        Vector3(0, 0.14 + h * 0.52 + 0.02, 0), nil, false)
end

--- 沿直线铺一整段围栏（两端自动立柱，中间按间距分段）
---@param parent Node
---@param name string
---@param x1 number
---@param z1 number
---@param x2 number
---@param z2 number
---@param mats GameMaterials
---@param height? number
---@param spacing? number
---@param endScale? number
local function BuildBalustrade(parent, name, x1, z1, x2, z2, mats, height, spacing, endScale)
    local group = parent:CreateChild(name)
    local h = height or 0.96
    local gap = spacing or 2.15
    local dx, dz = x2 - x1, z2 - z1
    local len = math.sqrt(dx * dx + dz * dz)
    local segs = math.max(1, math.floor(len / gap + 0.5))
    local stepX, stepZ = dx / segs, dz / segs
    for i = 0, segs do
        local px = x1 + stepX * i
        local pz = z1 + stepZ * i
        local sc = 1.0
        if (i == 0 or i == segs) and endScale ~= nil then
            sc = endScale
        end
        BuildRailPost(group, name .. "_Post" .. i, px, PLAZA_TOP, pz, mats, sc)
    end
    for i = 0, segs - 1 do
        local ax, az = x1 + stepX * i, z1 + stepZ * i
        local bx, bz = x1 + stepX * (i + 1), z1 + stepZ * (i + 1)
        -- 两端收进柱身一点
        local ux, uz = stepX / math.max(1e-4, math.sqrt(stepX * stepX + stepZ * stepZ)) * 0.16,
            stepZ / math.max(1e-4, math.sqrt(stepX * stepX + stepZ * stepZ)) * 0.16
        BuildRailPanel(group, name .. "_Panel" .. i, ax + ux, az + uz, bx - ux, bz - uz, PLAZA_TOP, mats, h)
    end
    return group
end

---@param root Node
---@param mats GameMaterials
local function BuildCourtyardRail(root, mats)
    local group = U.Pivot(root, "CourtyardRail", Vector3(0, 0, 0))
    local HALF_X = 22.95
    local HALF_Z = 17.08
    local GATE_HALF = 2.95

    -- 北侧整段
    BuildBalustrade(group, "RailN", -HALF_X, -HALF_Z, HALF_X, -HALF_Z, mats, 0.96, 2.15)
    -- 东侧、西侧整段
    BuildBalustrade(group, "RailE", HALF_X, -HALF_Z, HALF_X, HALF_Z, mats, 0.96, 2.15)
    BuildBalustrade(group, "RailW", -HALF_X, -HALF_Z, -HALF_X, HALF_Z, mats, 0.96, 2.15)
    -- 南侧留出石桥入口
    BuildBalustrade(group, "RailSL", -HALF_X, HALF_Z, -GATE_HALF, HALF_Z, mats, 0.96, 2.15)
    BuildBalustrade(group, "RailSR", GATE_HALF, HALF_Z, HALF_X, HALF_Z, mats, 0.96, 2.15)

    -- 桥头两侧的加粗望柱（抱鼓石位）
    for _, side in ipairs({ -1, 1 }) do
        local node = group:CreateChild("BridgeHeadPost" .. (side < 0 and "L" or "R"))
        node.position = Vector3(side * GATE_HALF, PLAZA_TOP, HALF_Z)
        local s = 1.32
        U.Box(node, "Base", Vector3(0.46 * s, 0.16 * s, 0.46 * s), mats.marbleShade, Vector3(0, 0.08 * s, 0))
        U.Box(node, "Shaft", Vector3(0.30 * s, 1.00 * s, 0.30 * s), mats.marbleWhite, Vector3(0, 0.66 * s, 0))
        U.Box(node, "Cap", Vector3(0.38 * s, 0.09 * s, 0.38 * s), mats.marbleShade, Vector3(0, 1.20 * s, 0))
        AddModel(node, "Lotus", CylinderGeometry(0.16 * s, 0.20 * s, 0.09 * s, 12):Translate(0, 1.30 * s, 0), mats.marbleWhite)
        AddModel(node, "Finial", SphereGeometry(0.14 * s, 12, 10):Translate(0, 1.46 * s, 0), mats.marbleWhite)
        -- 抱鼓石（贴在望柱外侧的圆鼓）
        AddModel(node, "Drum", CylinderGeometry(0.30 * s, 0.30 * s, 0.13 * s, 18)
            :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(side * 0.28 * s, 0.42 * s, 0),
            mats.marbleShade)
    end
end

-- ===== 石拱桥 =====
---@param root Node
---@param mats GameMaterials
local function BuildStoneBridge(root, mats)
    local group = U.Pivot(root, "StoneBridge", Vector3(0, 0, 0))
    local Z0 = 17.22      -- 近端（广场侧）
    local Z1 = 27.45      -- 远端（对岸）
    local LEN = Z1 - Z0
    local MID_Z = (Z0 + Z1) * 0.5
    local HALF_W = 2.35   -- 桥面半宽
    local RISE = 1.12
    local SLAB_T = 0.26
    local WATER_Y = -0.62
    local SEGS = 16

    --- 桥面拱线高度（t 0..1）
    ---@param t number
    ---@return number
    local function DeckY(t)
        return PLAZA_TOP + RISE * math.sin(math.pi * t)
    end

    --- 拱券外缘高度（位于桥面下方，按椭圆拱）
    ---@param z number
    ---@return number
    local function ArchOuterY(z)
        local dx = (z - MID_Z) / (LEN * 0.5)
        if math.abs(dx) >= 1.0 then
            return WATER_Y - 0.25
        end
        local ry = 1.58
        return WATER_Y + ry * math.sqrt(1.0 - dx * dx)
    end

    -- 桥面板：逐段沿拱线铺
    for i = 0, SEGS - 1 do
        local t0 = i / SEGS
        local t1 = (i + 1) / SEGS
        local z0 = Z0 + LEN * t0
        local z1 = Z0 + LEN * t1
        local y0 = DeckY(t0)
        local y1 = DeckY(t1)
        local dz = z1 - z0
        local dy = y1 - y0
        local segLen = math.sqrt(dz * dz + dy * dy)
        local node = group:CreateChild("Deck" .. i)
        node.position = Vector3(0, (y0 + y1) * 0.5 - SLAB_T * 0.5, (z0 + z1) * 0.5)
        node.rotation = Quaternion(-math.deg(math.atan2(dy, dz)), Vector3.RIGHT)
        U.Box(node, "Slab", Vector3(HALF_W * 2.0, SLAB_T, segLen + 0.03), mats.marbleWhite, Vector3(0, 0, 0))
        -- 桥面横向石阶线（每段中心压一条细暗缝，形成踏跺感）
        if i > 0 and i < SEGS - 1 then
            U.Box(node, "Seam", Vector3(HALF_W * 2.0 - 0.34, 0.03, 0.06), mats.marbleShade,
                Vector3(0, SLAB_T * 0.5 + 0.012, 0), nil, false)
        end
    end

    -- 桥面板两侧压沿（沿拱线延续）
    for _, side in ipairs({ -1, 1 }) do
        for i = 0, SEGS - 1 do
            local t0 = i / SEGS
            local t1 = (i + 1) / SEGS
            local z0, z1 = Z0 + LEN * t0, Z0 + LEN * t1
            local y0, y1 = DeckY(t0), DeckY(t1)
            local dz, dy = z1 - z0, y1 - y0
            local segLen = math.sqrt(dz * dz + dy * dy)
            local node = group:CreateChild("DeckCurb" .. (side < 0 and "L" or "R") .. i)
            node.position = Vector3(side * (HALF_W - 0.12), (y0 + y1) * 0.5 + 0.04, (z0 + z1) * 0.5)
            node.rotation = Quaternion(-math.deg(math.atan2(dy, dz)), Vector3.RIGHT)
            U.Box(node, "Curb", Vector3(0.22, 0.14, segLen + 0.03), mats.marbleShade, Vector3(0, 0, 0))
        end
    end

    -- 拱券石（两侧 + 外圈）：沿椭圆拱线分段，桥外侧形成拱形轮廓
    local ARCH_SEGS = 14
    local rx = LEN * 0.5
    local ryInner = 1.40
    local ryOuter = 1.62
    for i = 0, ARCH_SEGS - 1 do
        local a0 = math.pi * i / ARCH_SEGS
        local a1 = math.pi * (i + 1) / ARCH_SEGS
        local am = (a0 + a1) * 0.5
        -- 内缘中心点
        local zc = MID_Z + rx * math.cos(am)
        local yc = WATER_Y + (ryInner + ryOuter) * 0.5 * math.sin(am)
        -- 切向角
        local dz = -rx * math.sin(am)
        local dy = (ryInner + ryOuter) * 0.5 * math.cos(am)
        local segLen = math.sqrt((rx * math.cos(a1) - rx * math.cos(a0)) ^ 2
            + ((ryInner + ryOuter) * 0.5 * (math.sin(a1) - math.sin(a0))) ^ 2) + 0.08
        local node = group:CreateChild("Arch" .. i)
        node.position = Vector3(0, yc, zc)
        node.rotation = Quaternion(-math.deg(math.atan2(dy, dz)), Vector3.RIGHT)
        U.Box(node, "Voussoir", Vector3(HALF_W * 2.0 + 0.16, 0.34, segLen), mats.marbleShade, Vector3(0, 0, 0))
    end

    -- 桥身侧墙（拱券外缘以上到桥面下方的实心侧壁，按分段高度贴合）
    for _, side in ipairs({ -1, 1 }) do
        for i = 0, SEGS - 1 do
            local t = (i + 0.5) / SEGS
            local z = Z0 + LEN * t
            local deckBottom = DeckY(t) - SLAB_T
            local archTop = ArchOuterY(z)
            local h = deckBottom - archTop
            if h > 0.08 then
                local node = group:CreateChild("Spandrel" .. (side < 0 and "L" or "R") .. i)
                local segLen = LEN / SEGS + 0.02
                node.position = Vector3(side * (HALF_W - 0.16), archTop + h * 0.5, z)
                U.Box(node, "Wall", Vector3(0.30, h, segLen), mats.marbleShade, Vector3(0, 0, 0))
            end
        end
    end

    -- 桥墩（两端入水处的加宽石座）
    for _, z in ipairs({ Z0 + 0.25, Z1 - 0.25 }) do
        U.Box(group, z < MID_Z and "AbutNear" or "AbutFar", Vector3(HALF_W * 2.0 + 0.6, 0.5, 0.9),
            mats.marbleShade, Vector3(0, WATER_Y - 0.05, z))
    end

    -- 桥栏：沿两侧弧线立柱 + 栏板
    local POSTS = 8
    for _, side in ipairs({ -1, 1 }) do
        local x = side * (HALF_W - 0.16)
        ---@type { z: number, y: number }[]
        local pts = {}
        for i = 0, POSTS do
            local t = i / POSTS
            local z = Z0 + LEN * t
            local y = DeckY(t)
            pts[i + 1] = { z = z, y = y }
            -- 望柱（桥栏柱比广场栏杆略细）
            local node = group:CreateChild("BridgePost" .. (side < 0 and "L" or "R") .. i)
            node.position = Vector3(x, y - 0.02, z)
            local s = (i == 0 or i == POSTS) and 1.08 or 0.82
            U.Box(node, "Base", Vector3(0.32 * s, 0.10 * s, 0.32 * s), mats.marbleShade, Vector3(0, 0.05 * s, 0))
            U.Box(node, "Shaft", Vector3(0.21 * s, 0.78 * s, 0.21 * s), mats.marbleWhite, Vector3(0, 0.49 * s, 0))
            U.Box(node, "Cap", Vector3(0.27 * s, 0.07 * s, 0.27 * s), mats.marbleShade, Vector3(0, 0.91 * s, 0))
            AddModel(node, "Finial", SphereGeometry(0.105 * s, 10, 8):Translate(0, 1.02 * s, 0), mats.marbleWhite)
        end
        -- 栏板：连接相邻两柱，跟随桥面坡度
        for i = 1, POSTS do
            local a = pts[i]
            local b = pts[i + 1]
            local dz = b.z - a.z
            local dy = b.y - a.y
            local segLen = math.sqrt(dz * dz + dy * dy) - 0.26
            local node = group:CreateChild("BridgePanel" .. (side < 0 and "L" or "R") .. i)
            node.position = Vector3(x, (a.y + b.y) * 0.5, (a.z + b.z) * 0.5)
            node.rotation = Quaternion(-math.deg(math.atan2(dy, dz)), Vector3.RIGHT)
            U.Box(node, "Bottom", Vector3(0.20, 0.11, segLen), mats.marbleShade, Vector3(0, 0.15, 0))
            U.Box(node, "Panel", Vector3(0.11, 0.44, segLen - 0.06), mats.marbleWhite, Vector3(0, 0.43, 0))
            U.Box(node, "Relief", Vector3(0.13, 0.22, segLen - 0.42), mats.marbleShade, Vector3(0, 0.43, 0), nil, false)
            U.Box(node, "Top", Vector3(0.24, 0.12, segLen + 0.02), mats.marbleWhite, Vector3(0, 0.71, 0))
        end
    end

    -- 对岸石台（桥头落脚平台 + 两级台阶）
    local landingZ = Z1 + 0.9
    U.Box(group, "Landing", Vector3(HALF_W * 2.0 + 1.4, 0.5, 1.9), mats.terraceStone,
        Vector3(0, PLAZA_TOP - 0.25, landingZ))
    U.Box(group, "LandingEdge", Vector3(HALF_W * 2.0 + 1.7, 0.16, 0.30), mats.marbleShade,
        Vector3(0, PLAZA_TOP - 0.02, landingZ + 0.85))
    -- 对岸短栏（左右各一段，中间留进出）
    BuildBalustrade(group, "RailLandingL", -HALF_W - 0.5, landingZ + 0.75, -HALF_W + 0.1, landingZ + 0.75, mats, 0.9, 2.0, 1.1)
    BuildBalustrade(group, "RailLandingR", HALF_W - 0.1, landingZ + 0.75, HALF_W + 0.5, landingZ + 0.75, mats, 0.9, 2.0, 1.1)
end

-- ===== 宫灯 =====
--- 石座宫灯：石基 + 红漆灯杆 + 金色灯帽 + 暖光灯笼（带点光）
---@param parent Node
---@param name string
---@param pos Vector3
---@param mats GameMaterials
---@param bright number
---@param range number
local function BuildPalaceLantern(parent, name, pos, mats, bright, range)
    local node = parent:CreateChild(name)
    node.position = pos
    -- 石基座
    U.Box(node, "StoneBase", Vector3(0.56, 0.22, 0.56), mats.marbleShade, Vector3(0, 0.11, 0))
    U.Box(node, "StonePlinth", Vector3(0.42, 0.26, 0.42), mats.marbleWhite, Vector3(0, 0.35, 0))
    -- 红漆灯杆
    AddModel(node, "Pole", CylinderGeometry(0.055, 0.07, 1.55, 10):Translate(0, 1.25, 0), mats.palaceRedDark)
    -- 柱头金环
    AddModel(node, "GoldRing", CylinderGeometry(0.11, 0.11, 0.07, 12):Translate(0, 2.02, 0), mats.glazedGold)
    -- 灯笼：六角暖光罩 + 上下金沿 + 金色攒尖顶 + 顶珠
    AddModel(node, "LanternGlow", CylinderGeometry(0.24, 0.21, 0.52, 6):Translate(0, 2.33, 0), mats.lampWarm, false)
    AddModel(node, "LanternTopRim", CylinderGeometry(0.28, 0.26, 0.07, 6):Translate(0, 2.62, 0), mats.glazedGoldDark)
    AddModel(node, "LanternBottomRim", CylinderGeometry(0.24, 0.25, 0.07, 6):Translate(0, 2.05, 0), mats.glazedGoldDark)
    AddModel(node, "LanternRoof", ConeGeometry(0.36, 0.26, 6):Translate(0, 2.78, 0), mats.glazedGold)
    AddModel(node, "Finial", SphereGeometry(0.055, 8, 6):Translate(0, 2.94, 0), mats.glazedGold)
    -- 暖光点光
    local lampNode = node:CreateChild("Light")
    lampNode.position = Vector3(0, 2.33, 0)
    local light = lampNode:CreateComponent("Light")
    light.lightType = LIGHT_POINT
    light.color = Color(1.0, 0.74, 0.42)
    light.brightness = bright
    light.range = range
    light.castShadows = false
end

---@param root Node
---@param mats GameMaterials
local function BuildLanterns(root, mats)
    local group = U.Pivot(root, "PalaceLanterns", Vector3(0, 0, 0))
    -- 桥头（广场侧）一对
    BuildPalaceLantern(group, "LanternNearL", Vector3(-3.75, PLAZA_TOP, 16.25), mats, 5.5, 10.0)
    BuildPalaceLantern(group, "LanternNearR", Vector3(3.75, PLAZA_TOP, 16.25), mats, 5.5, 10.0)
    -- 桥尾（对岸）一对
    BuildPalaceLantern(group, "LanternFarL", Vector3(-3.75, PLAZA_TOP, 28.95), mats, 4.8, 9.0)
    BuildPalaceLantern(group, "LanternFarR", Vector3(3.75, PLAZA_TOP, 28.95), mats, 4.8, 9.0)
end

-- ===== 街具：长椅 / 菜单立牌 / 垃圾桶 / 自行车（快餐店门口自家道具） =====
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
        b:Add("metal", ChamferBoxGeometry(0.06, 0.44, 0.06, 0.008):Translate(x, 0.64, 0.22))
    end
    b:Add("metal", ChamferBoxGeometry(1.5, 0.05, 0.05, 0.008):Translate(0, 0.20, 0.0))
    return b:Build()
end

---@param parent Node
---@param name string
---@param pos Vector3
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildMenuBoard(parent, name, pos, mats, atlas)
    local node = parent:CreateChild(name)
    node.position = pos
    local b = PropBuilder.new()
    b:Add("frame", ChamferBoxGeometry(0.66, 0.84, 0.05, 0.012):Translate(0, 0.47, 0.15))
    b:Push(Vector3(0, 0.47, -0.06), Quaternion(-16.0, Vector3.RIGHT))
    b:Add("frame", ChamferBoxGeometry(0.66, 0.84, 0.035, 0.01))
    b:Pop()
    b:Add("frame", ChamferBoxGeometry(0.72, 0.05, 0.12, 0.01):Translate(0, 0.90, 0.02))
    for _, x in ipairs({ -0.34, 0.34 }) do
        b:Add("frame", ChamferBoxGeometry(0.05, 0.05, 0.52, 0.008):Translate(x, 0.025, 0.0))
    end
    PropBuilder.Attach(node, b:Build(), { frame = mats.blackMetal })
    Decals.Place(node, atlas, "ext_board", 0.70, Vector3(0, 0.47, 0.178), Vector3(0, 0, 1))
end

---@return PropBuilderProp
local function BuildBinProp()
    local b = PropBuilder.new()
    b:Add("metalDark", ChamferBoxGeometry(0.42, 0.68, 0.42, 0.02):Translate(0, 0.34, 0))
    b:Add("band", ChamferBoxGeometry(0.44, 0.09, 0.44, 0.015):Translate(0, 0.69, 0))
    b:Add("metalDark", ChamferBoxGeometry(0.36, 0.05, 0.36, 0.01):Translate(0, 0.76, 0))
    return b:Build()
end

---@return PropBuilderProp
local function BuildBikeProp()
    local b = PropBuilder.new()
    for _, z in ipairs({ -0.52, 0.52 }) do
        b:Add("tire", TorusGeometry(0.31, 0.03, 8, 20):ApplyQuaternion(Quaternion(90, Vector3.UP))
            :Translate(0, 0.34, z))
        AddTube(b, "frame", Vector3(0, 0.34, z - 0.27), Vector3(0, 0.34, z + 0.27), 0.012, 6)
        AddTube(b, "frame", Vector3(0, 0.07, z), Vector3(0, 0.61, z), 0.012, 6)
    end
    AddTube(b, "frame", Vector3(0, 0.34, -0.52), Vector3(0, 0.36, 0.05), 0.022, 8)
    AddTube(b, "frame", Vector3(0, 0.36, 0.05), Vector3(0, 0.80, 0.30), 0.022, 8)
    AddTube(b, "frame", Vector3(0, 0.36, 0.05), Vector3(0, 0.74, -0.22), 0.022, 8)
    AddTube(b, "frame", Vector3(0, 0.80, 0.30), Vector3(0, 0.34, 0.52), 0.022, 8)
    AddTube(b, "frame", Vector3(0, 0.74, -0.22), Vector3(0, 0.34, 0.52), 0.022, 8)
    AddTube(b, "frame", Vector3(0, 0.74, -0.22), Vector3(0, 0.34, -0.52), 0.022, 8)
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

    local benchProp = BuildBenchProp()
    local benchMats = { wood = mats.woodDark, metal = mats.darkSteel }
    for i, x in ipairs({ -8.9, 8.9 }) do
        local node = group:CreateChild("Bench" .. i)
        node.position = Vector3(x, PLAZA_TOP, 11.6)
        PropBuilder.Attach(node, benchProp, benchMats)
    end

    BuildMenuBoard(group, "MenuBoardL", Vector3(-6.3, PLAZA_TOP, 12.4), mats, extAtlas)
    BuildMenuBoard(group, "MenuBoardR", Vector3(6.3, PLAZA_TOP, 12.4), mats, extAtlas)

    local binProp = BuildBinProp()
    local binMats = { metalDark = mats.darkSteel, band = mats.accentYellow }
    for i, x in ipairs({ -10.1, 10.1 }) do
        local node = group:CreateChild("Bin" .. i)
        node.position = Vector3(x, PLAZA_TOP, 11.85)
        PropBuilder.Attach(node, binProp, binMats)
    end

    local bikeProp = BuildBikeProp()
    local bikeNode = group:CreateChild("Bike")
    bikeNode.position = Vector3(13.15, 0.0, 6.35)
    bikeNode.rotation = Quaternion(14.0, Vector3.UP)
    PropBuilder.Attach(bikeNode, bikeProp, { frame = mats.accentRed, tire = mats.blackMetal, seat = mats.blackMetal })
end

-- ===== 建筑外墙与门面小件 =====
---@param parent Node
---@param name string
---@param pos Vector3
---@param mats GameMaterials
local function BuildWallAC(parent, name, pos, mats)
    local node = parent:CreateChild(name)
    node.position = pos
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
    U.Box(node, "Drain", Vector3(0.05, 1.3, 0.05), mats.darkSteel, Vector3(0.1, -1.0, 0.36), nil, false)
end

---@param root Node
---@param mats GameMaterials
---@param extAtlas DecalAtlas
local function BuildWallDressing(root, mats, extAtlas)
    local group = U.Pivot(root, "WallDressing", Vector3(0, 0, 0))

    for i, x in ipairs({ -6.0, 6.0 }) do
        local node = group:CreateChild("FasciaLamp" .. i)
        node.position = Vector3(x, 3.72, 8.36)
        U.Box(node, "Arm", Vector3(0.12, 0.10, 0.22), mats.blackMetal, Vector3(0, 0.08, 0.05))
        U.Box(node, "Shade", Vector3(0.34, 0.10, 0.28), mats.blackMetal, Vector3(0, 0.0, 0.20))
        U.Box(node, "Lens", Vector3(0.26, 0.035, 0.20), mats.lampWarm, Vector3(0, -0.065, 0.20), nil, false)
    end

    for _, side in ipairs({ -1, 1 }) do
        U.Box(group, side < 0 and "BaseGlowL" or "BaseGlowR", Vector3(9.0, 0.045, 0.05), mats.amberStrip,
            Vector3(side * 7.0, 0.24, 8.28), nil, false)
    end

    Decals.Place(group, extAtlas, "ext_logo", 1.05, Vector3(12.27, 3.0, 3.4), Vector3(1, 0, 0))
    BuildWallAC(group, "WallAC", Vector3(12.24, 2.55, 0.1), mats)
    BuildWallAC(group, "WallAC2", Vector3(12.24, 2.55, -6.4), mats)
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
    U.Box(group, "Crate1", Vector3(0.62, 0.44, 0.46), mats.cardboard, Vector3(13.05, 0.22, -4.35))
    U.Box(group, "Crate2", Vector3(0.56, 0.40, 0.42), mats.cardboard, Vector3(13.05, 0.64, -4.33))
    U.Box(group, "Crate3", Vector3(0.50, 0.38, 0.40), mats.plasticCrate, Vector3(13.10, 0.19, -4.86))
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

    for i, x in ipairs({ -5.0, 5.0 }) do
        local ac = group:CreateChild("BackAC" .. i)
        ac.position = Vector3(x, 2.0, -8.24)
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

    for i, p in ipairs({ Vector3(-2.6, ROOF_TOP, -4.6), Vector3(2.8, ROOF_TOP, -5.4), Vector3(9.4, ROOF_TOP, -1.2) }) do
        local base = Track(AddModel(roof, "RoofVentBase" .. i,
            ChamferBoxGeometry(0.6, 0.16, 0.6, 0.01):Translate(p.x, p.y + 0.08, p.z), mats.darkSteel))
        base.castShadows = true
        Track(AddModel(roof, "RoofVentPipe" .. i,
            CylinderGeometry(0.17, 0.17, 0.55, 14):Translate(p.x, p.y + 0.42, p.z), mats.steel))
        Track(AddModel(roof, "RoofVentCap" .. i,
            ConeGeometry(0.32, 0.24, 16):Translate(p.x, p.y + 0.82, p.z), mats.steelDark))
    end

    Track(U.Box(roof, "RoofHatchBase", Vector3(1.15, 0.24, 1.15), mats.wallGrey, Vector3(9.2, ROOF_TOP + 0.12, -6.0)))
    Track(U.Box(roof, "RoofHatchLid", Vector3(1.28, 0.08, 1.28), mats.darkSteel, Vector3(9.2, ROOF_TOP + 0.28, -6.0)))

    Track(U.Box(roof, "RoofDuctA", Vector3(0.5, 0.42, 4.4), mats.steel, Vector3(-6.0, ROOF_TOP + 0.36, 0.5)))
    Track(U.Box(roof, "RoofDuctB", Vector3(11.5, 0.42, 0.5), mats.steel, Vector3(0.25, ROOF_TOP + 0.36, 2.7)))
    Track(U.Box(roof, "RoofDuctC", Vector3(0.42, 0.56, 0.42), mats.steelDark, Vector3(-6.0, ROOF_TOP + 0.30, -1.2)))
    for i, x in ipairs({ -3.4, -0.6, 2.4, 4.9 }) do
        Track(U.Box(roof, "RoofDuctJoint" .. i, Vector3(0.16, 0.48, 0.56), mats.steelDark,
            Vector3(x, ROOF_TOP + 0.36, 2.7)))
    end

    Track(U.Box(roof, "ParapetGlowS", Vector3(24.9, 0.045, 0.07), mats.amberStrip, Vector3(0, 4.98, 8.55), nil, false))
    Track(U.Box(roof, "ParapetGlowW", Vector3(0.07, 0.045, 16.9), mats.amberStrip, Vector3(-12.55, 4.98, 0), nil, false))
    Track(U.Box(roof, "ParapetGlowE", Vector3(0.07, 0.045, 16.9), mats.amberStrip, Vector3(12.55, 4.98, 0), nil, false))
end

--- 搭建店外场景
---@param root Node
---@param mats GameMaterials
function Exterior.Build(root, mats)
    local extAtlas = Decals.CreateExterior()

    local group = U.Pivot(root, "ExteriorGroup", Vector3(0, 0, 0))
    BuildGround(group, mats)
    BuildCourtyardRail(group, mats)
    BuildStoneBridge(group, mats)
    BuildLanterns(group, mats)
    BuildStreetFurniture(group, mats, extAtlas)
    BuildWallDressing(group, mats, extAtlas)
    BuildRoofDressing(group, mats)

    -- 围栏 / 桥栏都只是观景装饰，不需要碰撞体
    for _, name in ipairs({ "CourtyardRail", "StoneBridge", "PalaceLanterns" }) do
        local child = group:GetChild(name, false)
        if child ~= nil then
            TagTree(child, "NoCollision")
        end
    end

    print("[清馨] 店外场景已搭建")
end

return Exterior
