-- 店门口可种植的写实树木：垂柳 / 樱花树
-- 用 PropBuilder 程序化拼装（树干 + 树皮 PBR、枝叶镂空卡片 + 微风摆动），同一树种共享模型做实例化
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local Collision = require("Game.Collision")

local Trees = {}

---@class TreeRecord
---@field id integer
---@field kind string "willow" | "sakura"
---@field x number
---@field z number
---@field node Node
---@field blockKey string
---@field baseScale number 成树时的随机基础缩放
---@field targetScale number 当前形态的目标缩放
---@field stage integer 生长阶段：1 树苗 / 2 小树 / 3 成树
---@field stageSeconds number 当前阶段累计时间
---@field grow number 生长动画进度 0..1
---@field growFrom number 生长动画起始缩放比例
---@field growing boolean
---@field moving boolean 是否正被拿起挪动
---@field components StaticModel[]|nil 当前形态挂载的模型组件
---@field effect CascadeParticleSystemInstance|nil
---@field savedX number
---@field savedZ number

---@class TreeKindDef
---@field name string
---@field trunkRadius number
---@field prop PropBuilderProp|nil
---@field saplingProp PropBuilderProp|nil
---@field materials table<string, Material>|nil
---@field effect CascadeParticleSystem|nil
---@field effectMaterial string|nil

---@type table<string, TreeKindDef>
local KINDS = {
    willow = { name = "垂柳", trunkRadius = 0.62, prop = nil, saplingProp = nil, materials = nil, effect = nil, effectMaterial = nil },
    sakura = { name = "樱花树", trunkRadius = 0.56, prop = nil, saplingProp = nil, materials = nil, effect = nil, effectMaterial = nil },
}

-- 树木生长阶段：种下的是树苗，随游戏时间逐级长成小树、成树
local STAGE_SAPLING = 1
local STAGE_YOUNG = 2
local STAGE_MATURE = 3
local STAGE_MAX = STAGE_MATURE
local STAGE_SECONDS = 60.0 -- 每成长一级所需时间（约一个游戏日）

---@type table<integer, string>
local STAGE_NAMES = {
    [STAGE_SAPLING] = "树苗",
    [STAGE_YOUNG] = "小树",
    [STAGE_MATURE] = "成树",
}

---@type Node|nil
local root_
---@type Node|nil
local ghostRoot_
---@type Node|nil
local markerNode_
---@type Material|nil
local markerMat_
---@type Node|nil
local ghostNode_
---@type string|nil
local ghostKind_
---@type table<string, Node>
local ghostNodes_ = {}

---@type TreeRecord[]
local placed_ = {}
local nextId_ = 0
local built_ = false

-- 可种植区域（店门口广场）：巨型树冠需要更开阔的草坪，且前排树冠不能穿进门脸
---@type { minX: number, maxX: number, minZ: number, maxZ: number }[]
local PLACE_RECTS = {
    { minX = -19.5, maxX = 19.5, minZ = 13.4, maxZ = 16.8 },
    { minX = -19.5, maxX = -13.6, minZ = 9.6, maxZ = 13.4 },
    { minX = 13.6, maxX = 19.5, minZ = 9.6, maxZ = 13.4 },
}

-- 已占用的固定障碍（花盆、雨棚立柱），种树需绕开
---@type { x: number, z: number, r: number }[]
local OBSTACLES = {
    { x = -4.8, z = 9.7, r = 1.05 },
    { x = 4.8, z = 9.7, r = 1.05 },
    { x = -3.6, z = 9.6, r = 0.85 },
    { x = 3.6, z = 9.6, r = 0.85 },
}

-- 两棵树最小间距（巨型树冠可适度交错，但不重叠成一团）
local MIN_TREE_DIST = 5.8
--- 正门顾客出入通道中心留空（含外延树冠避让）
local DOOR_PATH_HALF_WIDTH = 5.6

--- 三次贝塞尔取点
---@param p0 Vector3
---@param p1 Vector3
---@param p2 Vector3
---@param p3 Vector3
---@param t number
---@return Vector3
local function Bezier(p0, p1, p2, p3, t)
    local u = 1.0 - t
    local uu = u * u
    local tt = t * t
    return Vector3(
        uu * u * p0.x + 3.0 * uu * t * p1.x + 3.0 * u * tt * p2.x + tt * t * p3.x,
        uu * u * p0.y + 3.0 * uu * t * p1.y + 3.0 * u * tt * p2.y + tt * t * p3.y,
        uu * u * p0.z + 3.0 * uu * t * p1.z + 3.0 * u * tt * p2.z + tt * t * p3.z)
end

--- 沿 from→to 添加一段圆台（锥形圆柱）
---@param b PropBuilder
---@param mat string
---@param from Vector3
---@param to Vector3
---@param rFrom number
---@param rTo number
---@param sides integer
local function AddTapered(b, mat, from, to, rFrom, rTo, sides)
    local dir = to - from
    local len = dir:Length()
    if len < 1e-4 then
        return
    end
    local mid = (from + to) * 0.5
    local rot = Quaternion(Vector3.UP, dir / len)
    local geo = CylinderGeometry(rTo, rFrom, len, sides):ApplyQuaternion(rot):Translate(mid.x, mid.y, mid.z)
    b:Add(mat, geo)
end

--- 沿曲线控制点列表添加弯曲枝干（分段圆台 + 关节球遮缝）
---@param b PropBuilder
---@param mat string
---@param pts Vector3[]
---@param rStart number
---@param rEnd number
---@param sides integer
---@param shadows? boolean
local function AddLimb(b, mat, pts, rStart, rEnd, sides, shadows)
    local n = #pts - 1
    for i = 1, n do
        local t0 = (i - 1) / n
        local t1 = i / n
        local r0 = rStart + (rEnd - rStart) * t0
        local r1 = rStart + (rEnd - rStart) * t1
        local p0 = pts[i]
        local p1 = pts[i + 1]
        if p0 ~= nil and p1 ~= nil then
            AddTapered(b, mat, p0, p1, r0, r1, sides)
        end
    end
    for i = 2, #pts - 1 do
        local t = (i - 1) / n
        local r = rStart + (rEnd - rStart) * t
        local p = pts[i]
        if p ~= nil then
            local ball = SphereGeometry(r * 1.04, sides, math.max(4, sides - 3)):Translate(p.x, p.y, p.z)
            b:Add(mat, ball, { castShadows = shadows ~= false })
        end
    end
end

--- 采样贝塞尔曲线为点列表
---@param p0 Vector3
---@param p1 Vector3
---@param p2 Vector3
---@param p3 Vector3
---@param segments integer
---@return Vector3[]
local function SampleBezier(p0, p1, p2, p3, segments)
    ---@type Vector3[]
    local pts = {}
    for i = 0, segments do
        pts[#pts + 1] = Bezier(p0, p1, p2, p3, i / segments)
    end
    return pts
end

--- 把竖直卡片（PlaneGeometry 在 XY 平面）裁剪 UV 后摆到世界位置
---@param b PropBuilder
---@param mat string
---@param width number
---@param height number
---@param x number
---@param y number 卡片中心高度
---@param z number
---@param rot Quaternion|nil
---@param uScale number
---@param uOffset number
---@param vFlip? boolean
---@param shadows? boolean
local function AddCard(b, mat, width, height, x, y, z, rot, uScale, uOffset, vFlip, shadows)
    local geo = PlaneGeometry(width, height)
    if uScale ~= 1.0 or uOffset ~= 0.0 then
        geo = geo:TransformUV(Vector2(uScale, 1.0), Vector2(uOffset, 0.0))
    end
    if vFlip then
        geo = geo:TransformUV(Vector2(1.0, -1.0), Vector2(0.0, 1.0))
    end
    if rot ~= nil then
        geo = geo:ApplyQuaternion(rot)
    end
    geo = geo:Translate(x, y, z)
    b:Add(mat, geo, { castShadows = shadows ~= false })
end

--- 带顶点色（明暗层次）的枝叶 / 花团卡片
---@param b PropBuilder
---@param mat string
---@param width number
---@param height number
---@param x number
---@param y number
---@param z number
---@param rot Quaternion|nil
---@param color Color
---@param shadows? boolean
local function AddCardColored(b, mat, width, height, x, y, z, rot, color, shadows)
    local geo = PlaneGeometry(width, height)
    if rot ~= nil then
        geo = geo:ApplyQuaternion(rot)
    end
    geo = geo:Translate(x, y, z)
    b:Add(mat, geo, { color = color, castShadows = shadows ~= false })
end

--- 朝向树冠外侧的叶团卡片：让树冠从各个角度看都是完整圆润的一团
---@param b PropBuilder
---@param mat string
---@param cx number 树冠中心
---@param cy number
---@param cz number
---@param px number 卡片位置
---@param py number
---@param pz number
---@param size number
---@param rollDeg number 绕卡片法线的滚转
---@param color Color
local function AddOutwardCard(b, mat, cx, cy, cz, px, py, pz, size, rollDeg, color)
    local dir = Vector3(px - cx, py - cy, pz - cz)
    if dir:LengthSquared() < 1e-6 then
        dir = Vector3(0, 1, 0)
    end
    dir = dir:Normalized()
    -- PlaneGeometry 正面朝 -Z；把 -Z 对准外法线，再绕法线随机滚转
    local orient = Quaternion(Vector3.FORWARD, -dir)
    local rot = orient * Quaternion(rollDeg, Vector3.FORWARD)
    AddCardColored(b, mat, size, size, px, py, pz, rot, color, true)
end

--- 球壳树冠：外层亮、内层深，每处朝外放 1~2 张卡片，整体饱满圆润
---@param b PropBuilder
---@param matOuter string
---@param matDeep string
---@param cx number
---@param cy number
---@param cz number
---@param rx number
---@param ry number
---@param rz number
---@param outerCount integer
---@param innerCount integer
---@param seed integer
---@param vMin number 竖向采样下限（1=顶，0=侧，负=下垂到赤道以下）
local function AddCanopyShell(b, matOuter, matDeep, cx, cy, cz, rx, ry, rz, outerCount, innerCount, seed, vMin)
    local rng = seed
    local function Rand(minV, maxV)
        rng = (rng * 1103515245 + 12345) % 2147483648
        local t = rng / 2147483648
        return minV + (maxV - minV) * t
    end

    -- 外层：受光面，顶部偏黄绿亮、下缘偏深
    for i = 1, outerCount do
        local v = Rand(vMin, 1.0)
        local s = math.sqrt(math.max(0.0, 1.0 - v * v))
        local theta = Rand(0.0, math.pi * 2.0)
        local shell = Rand(0.86, 1.0)
        -- 树冠轮廓的天然起伏：按方位角加低频凸起，避免变成规整的球
        local lobe = 1.0 + 0.07 * math.sin(theta * 3.0 + v * 2.0 + 1.1) + 0.045 * math.sin(theta * 5.0 - 0.6)
        local k = shell * lobe
        local px = cx + s * math.cos(theta) * rx * k
        local py = cy + v * ry * k
        local pz = cz + s * math.sin(theta) * rz * k
        local up = (v - vMin) / (1.0 - vMin)
        local size = Rand(1.85, 2.35) * (0.86 + 0.2 * up)
        local bright = 0.74 + 0.26 * up
        local color = Color(bright, bright, bright * 0.96)
        local roll = Rand(-28.0, 28.0)
        local mat = (i % 6 == 0 or up < 0.18) and matDeep or matOuter
        AddOutwardCard(b, mat, cx, cy, cz, px, py, pz, size, roll, color)
        if i % 2 == 0 then
            AddOutwardCard(b, mat, cx, cy, cz, px, py, pz, size * 0.94, roll + 62.0, color)
        end
    end

    -- 内层：填住破洞与树冠深处，颜色更暗更冷
    for i = 1, innerCount do
        local v = Rand(vMin, 1.0)
        local s = math.sqrt(math.max(0.0, 1.0 - v * v))
        local theta = Rand(0.0, math.pi * 2.0)
        local shell = Rand(0.5, 0.78)
        local px = cx + s * math.cos(theta) * rx * shell
        local py = cy + v * ry * shell
        local pz = cz + s * math.sin(theta) * rz * shell
        local size = Rand(2.0, 2.6)
        local bright = 0.56 + Rand(0.0, 0.14)
        local color = Color(bright, bright, bright)
        AddOutwardCard(b, matDeep, cx, cy, cz, px, py, pz, size, Rand(-40.0, 40.0), color)
    end
end

--- 构建垂柳（宫崎骏式大树）：粗壮板根树干 + 大拱形主枝 + 球壳层叠叶团 + 垂落柳帘
---@return PropBuilderProp
local function BuildWillowProp()
    local b = PropBuilder.new()

    -- 板根：5 条短粗根从树干基部抓地，与主干自然融合
    for i = 0, 4 do
        local a = (i / 5) * math.pi * 2.0 + 0.45
        local ca, sa = math.cos(a), math.sin(a)
        local pts = SampleBezier(
            Vector3(ca * 0.38, 0.72, sa * 0.38),
            Vector3(ca * 0.62, 0.36, sa * 0.62),
            Vector3(ca * 0.84, 0.14, sa * 0.84),
            Vector3(ca * 1.02, -0.02, sa * 1.02), 3)
        AddLimb(b, "bark", pts, 0.30, 0.09, 8)
    end
    b:Add("bark", ConeGeometry(0.74, 0.95, 14, 2, false):Translate(0, 0.47, 0))

    -- 主干：粗壮微弯，4.5m 高处张开主枝
    local trunk = SampleBezier(
        Vector3(0, 0.0, 0), Vector3(0.34, 1.6, 0.15),
        Vector3(-0.14, 3.1, -0.08), Vector3(0.08, 4.5, 0.04), 6)
    AddLimb(b, "bark", trunk, 0.66, 0.36, 14)

    -- 主枝：向四周拱起，撑起圆顶树冠
    local limbCount = 7
    for i = 0, limbCount - 1 do
        local a = (i / limbCount) * math.pi * 2.0 + 0.25
        local ca, sa = math.cos(a), math.sin(a)
        local reach = 2.9 + (i % 3) * 0.35
        local topY = 6.6 + (i % 2) * 0.45
        local p0 = Vector3(0.1, 4.2, 0.05)
        local p1 = Vector3(ca * 0.95, 5.45, sa * 0.95)
        local p2 = Vector3(ca * 2.15, 6.7, sa * 2.15)
        local p3 = Vector3(ca * reach, topY, sa * reach)
        AddLimb(b, "bark", SampleBezier(p0, p1, p2, p3, 5), 0.28, 0.085, 9)

        -- 每根主枝再分 2 根侧枝
        for k = 1, 2 do
            local t = 0.5 + k * 0.16
            local base = Bezier(p0, p1, p2, p3, t)
            local a2 = a + (k == 1 and 0.52 or -0.52)
            local endPt = Vector3(base.x + math.cos(a2) * 1.35, base.y + 0.65, base.z + math.sin(a2) * 1.35)
            local ctrl = Vector3(base.x + math.cos(a2) * 0.58, base.y + 0.72, base.z + math.sin(a2) * 0.58)
            AddLimb(b, "bark", { base, ctrl, endPt }, 0.1, 0.035, 6)
        end
    end

    -- 树冠：圆顶球壳叶团（中心略偏上，底部收到 3.4m 附近，露出树干）
    local cx, cy, cz = 0.0, 6.9, 0.0
    local rx, ry, rz = 3.85, 2.75, 3.85
    AddCanopyShell(b, "leaf", "leafDeep", cx, cy, cz, rx, ry, rz, 150, 58, 20261218, -0.26)

    -- 垂落柳帘：外缘疏疏垂下，打破球形轮廓，像宫崎骏画里的老柳
    local rng = 20261219
    local function Rand(minV, maxV)
        rng = (rng * 1103515245 + 12345) % 2147483648
        local t = rng / 2147483648
        return minV + (maxV - minV) * t
    end
    local curtainCount = 12
    for i = 1, curtainCount do
        local a = (i / curtainCount) * math.pi * 2.0 + Rand(-0.22, 0.22)
        local r = Rand(2.5, 3.5)
        local topY = 6.4 - (r / 3.85) * 0.5 + Rand(-0.2, 0.2)
        local bottomY = Rand(2.4, 3.6)
        local h = topY - bottomY
        local w = Rand(1.2, 1.9)
        local rot = Quaternion(math.deg(a + math.pi * 0.5) + Rand(-14, 14), Vector3.UP)
            * Quaternion(math.deg(Rand(-10, 10)), Vector3.RIGHT)
        local bright = 0.86 + Rand(-0.07, 0.07)
        AddCardColored(b, "curtain", w, h, math.cos(a) * r, bottomY + h * 0.5, math.sin(a) * r,
            rot, Color(bright, bright, bright), true)
    end

    -- 树底草地（柔边草皮贴图）
    local grass = PlaneGeometry(8.0, 8.0):ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.04, 0)
    b:Add("grass", grass, { castShadows = false })

    return b:Build()
end

--- 构建樱花树（宫崎骏式大树）：粗壮虬曲树干 + 放射大枝 + 球壳层叠花团 + 树下花毯
---@return PropBuilderProp
local function BuildSakuraProp()
    local b = PropBuilder.new()

    -- 板根：5 条短粗根，与主干自然融合
    for i = 0, 4 do
        local a = (i / 5) * math.pi * 2.0 + 0.2
        local ca, sa = math.cos(a), math.sin(a)
        local pts = SampleBezier(
            Vector3(ca * 0.34, 0.66, sa * 0.34),
            Vector3(ca * 0.56, 0.34, sa * 0.56),
            Vector3(ca * 0.76, 0.13, sa * 0.76),
            Vector3(ca * 0.92, -0.02, sa * 0.92), 3)
        AddLimb(b, "bark", pts, 0.27, 0.08, 8)
    end
    b:Add("bark", ConeGeometry(0.68, 0.86, 14, 2, false):Translate(0, 0.43, 0))

    -- 主干：短粗虬曲
    local trunk = SampleBezier(
        Vector3(0, 0.0, 0), Vector3(-0.3, 1.1, 0.16),
        Vector3(0.2, 2.35, -0.11), Vector3(0.04, 3.45, 0.02), 6)
    AddLimb(b, "bark", trunk, 0.58, 0.32, 14)

    -- 主枝：伞形放射，撑起大花冠
    local limbCount = 6
    for i = 0, limbCount - 1 do
        local a = (i / limbCount) * math.pi * 2.0 + 0.55
        local ca, sa = math.cos(a), math.sin(a)
        local reach = 2.7 + (i % 2) * 0.4
        local p0 = Vector3(0.03, 3.2, 0.02)
        local p1 = Vector3(ca * 0.9, 4.4, sa * 0.9)
        local p2 = Vector3(ca * 1.9, 5.4, sa * 1.9)
        local p3 = Vector3(ca * reach, 6.05 + (i % 2) * 0.3, sa * reach)
        AddLimb(b, "bark", SampleBezier(p0, p1, p2, p3, 5), 0.24, 0.075, 9)

        for k = 1, 2 do
            local t = 0.5 + k * 0.16
            local base = Bezier(p0, p1, p2, p3, t)
            local a2 = a + (k == 1 and 0.58 or -0.58)
            local endPt = Vector3(base.x + math.cos(a2) * 1.2, base.y + 0.6, base.z + math.sin(a2) * 1.2)
            local ctrl = Vector3(base.x + math.cos(a2) * 0.52, base.y + 0.68, base.z + math.sin(a2) * 0.52)
            AddLimb(b, "bark", { base, ctrl, endPt }, 0.09, 0.03, 6)
        end
    end

    -- 花冠：圆顶球壳花团（比垂柳略矮胖）
    local cx, cy, cz = 0.0, 6.15, 0.0
    local rx, ry, rz = 3.65, 2.55, 3.65
    AddCanopyShell(b, "bloom", "bloomDeep", cx, cy, cz, rx, ry, rz, 146, 56, 5201316, -0.26)

    -- 树下樱花瓣草地
    local carpet = PlaneGeometry(8.2, 8.2):ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.04, 0)
    b:Add("petals", carpet, { castShadows = false })

    return b:Build()
end

--- 构建垂柳树苗：细嫩主干 + 顶端几片嫩叶
---@return PropBuilderProp
local function BuildWillowSaplingProp()
    local b = PropBuilder.new()

    -- 细主干，微微弯曲
    local trunk = SampleBezier(
        Vector3(0, 0.0, 0), Vector3(0.03, 0.35, 0.02),
        Vector3(-0.04, 0.75, -0.02), Vector3(0.04, 1.12, 0.02), 4)
    AddLimb(b, "bark", trunk, 0.055, 0.018, 7)
    b:Add("bark", ConeGeometry(0.07, 0.14, 8, 1, false):Translate(0, 0.07, 0))

    -- 顶部几片嫩叶（柔和下垂的小叶片）
    local rng = 20261217
    local function Rand(minV, maxV)
        rng = (rng * 1103515245 + 12345) % 2147483648
        local t = rng / 2147483648
        return minV + (maxV - minV) * t
    end
    local leafCount = 7
    for i = 1, leafCount do
        local a = (i / leafCount) * math.pi * 2.0 + Rand(-0.25, 0.25)
        local r = Rand(0.10, 0.22)
        local y = Rand(0.86, 1.12)
        local w = Rand(0.42, 0.58)
        local h = Rand(0.62, 0.86)
        local yaw = math.deg(a + math.pi * 0.5) + Rand(-20, 20)
        local tilt = Rand(-16, 26)
        local rot = Quaternion(math.deg(tilt), Vector3.RIGHT) * Quaternion(math.deg(yaw), Vector3.UP)
        local mat = (i % 3 == 0) and "leafDeep" or "leaf"
        AddCard(b, mat, w, h, math.cos(a) * r, y, math.sin(a) * r, rot, 0.55, Rand(0.0, 0.4), (i % 2 == 0))
    end

    return b:Build()
end

--- 构建樱花树苗：细嫩主干 + 顶端几朵小花团
---@return PropBuilderProp
local function BuildSakuraSaplingProp()
    local b = PropBuilder.new()

    local trunk = SampleBezier(
        Vector3(0, 0.0, 0), Vector3(-0.04, 0.34, 0.03),
        Vector3(0.05, 0.72, -0.02), Vector3(0.0, 1.05, 0.01), 4)
    AddLimb(b, "bark", trunk, 0.052, 0.018, 7)
    b:Add("bark", ConeGeometry(0.065, 0.13, 8, 1, false):Translate(0, 0.065, 0))

    local rng = 5201315
    local function Rand(minV, maxV)
        rng = (rng * 1103515245 + 12345) % 2147483648
        local t = rng / 2147483648
        return minV + (maxV - minV) * t
    end
    local flowerCount = 7
    for i = 1, flowerCount do
        local a = (i / flowerCount) * math.pi * 2.0 + Rand(-0.2, 0.2)
        local r = Rand(0.06, 0.18)
        local y = Rand(0.88, 1.1)
        local size = Rand(0.36, 0.52)
        local yaw = math.deg(a) + Rand(-30, 30)
        local tilt = Rand(-30, 30)
        local rot = Quaternion(math.deg(tilt), Vector3.RIGHT) * Quaternion(math.deg(yaw), Vector3.UP)
        local mat = (i % 3 == 0) and "bloomDeep" or "bloom"
        AddCard(b, mat, size, size, math.cos(a) * r, y, math.sin(a) * r, rot, 1.0, 0.0, false)
    end

    return b:Build()
end

--- 加载树木材质
---@return table<string, Material>|nil
local function LoadMaterials()
    local bark = cache:GetResource("Material", "Materials/TreeBark.material")
    local leaf = cache:GetResource("Material", "Materials/TreeWillow.material")
    local leafDeep = cache:GetResource("Material", "Materials/TreeWillowDeep.material")
    local curtain = cache:GetResource("Material", "Materials/TreeWillowCurtain.material")
    local bloom = cache:GetResource("Material", "Materials/TreeSakura.material")
    local bloomDeep = cache:GetResource("Material", "Materials/TreeSakuraDeep.material")
    local petals = cache:GetResource("Material", "Materials/TreeSakuraPetals.material")
    local grass = cache:GetResource("Material", "Materials/TreeGrass.material")
    if bark == nil or leaf == nil or leafDeep == nil or curtain == nil
        or bloom == nil or bloomDeep == nil or petals == nil or grass == nil then
        print("[清馨] 树木材质加载失败")
        return nil
    end
    return {
        bark = bark,
        leaf = leaf,
        leafDeep = leafDeep,
        curtain = curtain,
        bloom = bloom,
        bloomDeep = bloomDeep,
        petals = petals,
        grass = grass,
    }
end

--- 初始化：搭好树木根节点、缓存两种树的模型与特效
---@param scene Scene
function Trees.Init(scene)
    if built_ then
        return
    end
    built_ = true
    root_ = scene:CreateChild("PlantedTreesRoot")
    ghostRoot_ = scene:CreateChild("TreeGhostRoot")

    local mats = LoadMaterials()
    if mats ~= nil then
        KINDS.willow.prop = BuildWillowProp()
        KINDS.willow.saplingProp = BuildWillowSaplingProp()
        KINDS.willow.materials = {
            bark = mats.bark,
            leaf = mats.leaf,
            leafDeep = mats.leafDeep,
            curtain = mats.curtain,
            grass = mats.grass,
        }

        KINDS.sakura.prop = BuildSakuraProp()
        KINDS.sakura.saplingProp = BuildSakuraSaplingProp()
        KINDS.sakura.materials = {
            bark = mats.bark,
            bloom = mats.bloom,
            bloomDeep = mats.bloomDeep,
            petals = mats.petals,
        }
    end

    KINDS.willow.effect = cache:GetResource("CascadeParticleSystem", "Effects/WillowLeaf/WillowLeaf.effect")
    KINDS.sakura.effect = cache:GetResource("CascadeParticleSystem", "Effects/SakuraPetal/SakuraPetal.effect")

    -- 放置指示圈：地面圆环，绿色=可种、红色=不可种
    markerNode_ = ghostRoot_:CreateChild("TreeMarker")
    markerMat_ = Material:new()
    markerMat_:SetTechnique(0, cache:GetResource("Technique", "Techniques/NoTextureAlpha.xml"))
    markerMat_:SetShaderParameter("MatDiffColor", Variant(Color(0.35, 1.0, 0.45, 0.78)))
    markerMat_:SetShaderParameter("MatSpecColor", Variant(Color(0.2, 0.2, 0.2, 1.0)))
    markerMat_:SetShaderParameter("MatEmissiveColor", Variant(Color(0.18, 0.55, 0.24)))
    markerMat_.cullMode = CULL_NONE
    local markerModel = markerNode_:CreateComponent("StaticModel")
    markerModel.model = RingGeometry(1.75, 1.92, 44):ApplyQuaternion(Quaternion(-90, Vector3.RIGHT)):ToModel()
    markerModel.material = markerMat_
    markerModel.castShadows = false
    markerNode_:SetEnabled(false)

    print("[清馨] 可种植树木系统已初始化")
end

--- 取某一生长阶段的模型资产：树苗用树苗模型，小树和成树共写成树模型
---@param kind string
---@param stage integer
---@return PropBuilderProp|nil
---@return table<string, Material>|nil
local function StageProp(kind, stage)
    local def = KINDS[kind]
    if def == nil then
        return nil, nil
    end
    if stage <= STAGE_SAPLING and def.saplingProp ~= nil then
        return def.saplingProp, def.materials
    end
    return def.prop, def.materials
end

--- 把节点切换成某个生长阶段对应的模型
---@param node Node
---@param rec TreeRecord
---@param stage integer
local function ApplyStageModel(node, rec, stage)
    local prop, materials = StageProp(rec.kind, stage)
    if prop == nil or materials == nil then
        return
    end
    if rec.components ~= nil then
        for _, component in ipairs(rec.components) do
            node:RemoveComponent(component)
        end
    end
    rec.components = PropBuilder.Attach(node, prop, materials)
end

--- 树在当前形态下的基础缩放：树苗模型自身小，小树用成树模型缩到约 0.45 倍，成树按随机基础缩放
---@param rec TreeRecord
---@param stage integer
---@return number
local function StageScale(rec, stage)
    if stage >= STAGE_MATURE then
        return rec.baseScale
    end
    if stage == STAGE_YOUNG then
        return 0.45 * rec.baseScale
    end
    return 1.0
end

--- 创建一个树节点（共享模型实例化）
---@param kind string
---@param x number
---@param z number
---@param stage integer
---@param yawDeg number
---@return Node|nil
---@return StaticModel[]|nil
local function MakeTreeNode(kind, x, z, stage, yawDeg)
    local prop, materials = StageProp(kind, stage)
    if prop == nil or materials == nil then
        return nil, nil
    end
    local treeRoot = root_
    if treeRoot == nil then
        return nil, nil
    end
    local node = treeRoot:CreateChild(kind == "willow" and "WillowTree" or "SakuraTree")
    node.position = Vector3(x, 0, z)
    node.rotation = Quaternion(yawDeg, Vector3.UP)
    node:AddTag("NoStaticMerge")
    local components = PropBuilder.Attach(node, prop, materials)
    return node, components
end

--- 成树后挂上飘落特效（前向声明，供 Spawn 调用）
---@type fun(rec: TreeRecord)
local AttachEffect

--- 生成一棵已种下的树（直接长成一棵茂盛大树的成树形态）
---@param kind string
---@param x number
---@param z number
---@param growIn? boolean 是否播放破土生长动画
---@return TreeRecord|nil
function Trees.Spawn(kind, x, z, growIn)
    local def = KINDS[kind]
    if def == nil or def.prop == nil then
        print("[清馨] 未知树种：" .. tostring(kind))
        return nil
    end
    local scale = 0.94 + math.random() * 0.16
    local yaw = math.random() * 360.0
    local stage = STAGE_MATURE
    local node, components = MakeTreeNode(kind, x, z, stage, yaw)
    if node == nil then
        return nil
    end
    nextId_ = nextId_ + 1
    ---@type TreeRecord
    local rec = {
        id = nextId_,
        kind = kind,
        x = x,
        z = z,
        node = node,
        blockKey = "tree_" .. tostring(nextId_),
        baseScale = scale,
        targetScale = 1.0,
        stage = stage,
        stageSeconds = 0.0,
        grow = growIn and 0.0 or 1.0,
        growFrom = growIn and 0.35 or 1.0,
        growing = growIn == true,
        moving = false,
        components = components,
        effect = nil,
        savedX = x,
        savedZ = z,
    }
    rec.targetScale = StageScale(rec, stage)
    if growIn then
        node.scale = Vector3(scale * 0.35, scale * 0.35, scale * 0.35)
    else
        node.scale = Vector3(rec.targetScale, rec.targetScale, rec.targetScale)
    end
    placed_[#placed_ + 1] = rec
    Trees.UpdateBlock(rec)

    -- 成树直接挂上飘落特效（柳叶 / 樱花瓣）
    AttachEffect(rec)
    print(string.format("[清馨] 种下%s #%d（%.1f, %.1f）", def.name, rec.id, x, z))
    return rec
end

--- 当前形态的显示名（树苗 / 小树 / 成树）
---@param rec TreeRecord
---@return string
function Trees.GetStageName(rec)
    if rec == nil then
        return ""
    end
    return STAGE_NAMES[rec.stage] or ""
end

--- 当前形态
---@param rec TreeRecord
---@return integer
function Trees.GetStage(rec)
    return rec ~= nil and rec.stage or 0
end

--- 成树后挂上飘落特效
---@param rec TreeRecord
AttachEffect = function(rec)
    if rec.effect ~= nil then
        return
    end
    local def = KINDS[rec.kind]
    if def == nil or def.effect == nil then
        return
    end
    local inst = CascadeParticle.SpawnEmitterAttached(def.effect, rec.node, Vector3.ZERO, Quaternion(), Vector3.ONE,
        true, CASCADE_POOL_NONE, true)
    rec.effect = inst
end

--- 切换生长阶段：树苗 -> 小树 -> 成树
---@param rec TreeRecord
---@param stage integer
local function SetStage(rec, stage)
    if rec == nil or stage == rec.stage then
        return
    end
    rec.stage = stage
    ApplyStageModel(rec.node, rec, stage)
    rec.targetScale = StageScale(rec, stage)
    rec.grow = 0.0
    rec.growFrom = 0.3
    rec.growing = true
    Trees.UpdateBlock(rec)
    if stage >= STAGE_MATURE then
        AttachEffect(rec)
    end
    print(string.format("[清馨] %s #%d 长成了%s", KINDS[rec.kind].name, rec.id, STAGE_NAMES[stage] or ""))
end

--- 同步一棵树的树干碰撞块
---@param rec TreeRecord
function Trees.UpdateBlock(rec)
    if rec.moving then
        Collision.RemoveBlock(rec.blockKey)
        return
    end
    local def = KINDS[rec.kind]
    local r = (def ~= nil and def.trunkRadius or 0.32) * rec.baseScale
    if rec.stage < STAGE_MATURE then
        r = 0.12
    end
    Collision.UpsertBlock(rec.blockKey, rec.x - r, rec.x + r, rec.z - r, rec.z + r)
end

--- 当前已种植的数量（含正被拿起挪动的那棵）
---@param kind string
---@return integer
function Trees.CountPlanted(kind)
    local n = 0
    for _, rec in ipairs(placed_) do
        if rec.kind == kind then
            n = n + 1
        end
    end
    return n
end

---@return TreeRecord[]
function Trees.GetPlaced()
    return placed_
end

--- 可种植区域（供外部找默认落点 / 采样用）
---@return { minX: number, maxX: number, minZ: number, maxZ: number }[]
function Trees.GetPlacementRects()
    return PLACE_RECTS
end

--- 最近一棵已种树（点击拾取用）
---@param x number
---@param z number
---@param maxDist number
---@return TreeRecord|nil
function Trees.FindAt(x, z, maxDist)
    ---@type TreeRecord|nil
    local best = nil
    local bestD = maxDist * maxDist
    for _, rec in ipairs(placed_) do
        local dx = rec.x - x
        local dz = rec.z - z
        local d = dx * dx + dz * dz
        if d <= bestD then
            bestD = d
            best = rec
        end
    end
    return best
end

--- 点是否在可种植区域内
---@param x number
---@param z number
---@return boolean
local function InPlaceRect(x, z)
    for _, r in ipairs(PLACE_RECTS) do
        if x >= r.minX and x <= r.maxX and z >= r.minZ and z <= r.maxZ then
            return true
        end
    end
    return false
end

--- 把任意地面点贴到最近的可种植区域内
---@param x number
---@param z number
---@return number clampedX
---@return number clampedZ
---@return boolean inside 原本是否就在允许区域内
function Trees.ClampToPlacement(x, z)
    if InPlaceRect(x, z) then
        return x, z, true
    end
    local bx, bz = x, z
    local found = false
    local bestD = math.huge
    for _, r in ipairs(PLACE_RECTS) do
        local cx = math.max(r.minX, math.min(r.maxX, x))
        local cz = math.max(r.minZ, math.min(r.maxZ, z))
        local dx = cx - x
        local dz = cz - z
        local d = dx * dx + dz * dz
        if d < bestD then
            bestD = d
            bx, bz = cx, cz
            found = true
        end
    end
    if not found then
        return x, z, false
    end
    return bx, bz, false
end

--- 校验种植位置是否合法
---@param x number
---@param z number
---@param ignoreId? integer 正在挪动的那棵树自身 id
---@return boolean ok
---@return string reason
function Trees.CheckSpot(x, z, ignoreId)
    if not InPlaceRect(x, z) then
        return false, "只能种在店门口广场上"
    end
    if math.abs(x) < DOOR_PATH_HALF_WIDTH then
        return false, "挡住进店通道了"
    end
    for _, ob in ipairs(OBSTACLES) do
        local dx = ob.x - x
        local dz = ob.z - z
        if dx * dx + dz * dz < ob.r * ob.r then
            return false, "离花盆/立柱太近了"
        end
    end
    for _, rec in ipairs(placed_) do
        if rec.id ~= ignoreId then
            local dx = rec.x - x
            local dz = rec.z - z
            if dx * dx + dz * dz < MIN_TREE_DIST * MIN_TREE_DIST then
                return false, "离另一棵树太近了"
            end
        end
    end
    return true, ""
end

--- 开始挪动一棵已种的树：隐藏原节点、移除碰撞
---@param rec TreeRecord
function Trees.BeginMove(rec)
    rec.moving = true
    rec.savedX = rec.x
    rec.savedZ = rec.z
    rec.node:SetDeepEnabled(false)
    Collision.RemoveBlock(rec.blockKey)
end

--- 取消挪动：放回原位
---@param rec TreeRecord
function Trees.CancelMove(rec)
    rec.moving = false
    rec.x = rec.savedX
    rec.z = rec.savedZ
    rec.node.position = Vector3(rec.x, 0, rec.z)
    rec.node:SetDeepEnabled(true)
    Trees.UpdateBlock(rec)
end

--- 完成挪动：落到新位置
---@param rec TreeRecord
---@param x number
---@param z number
function Trees.FinishMove(rec, x, z)
    rec.moving = false
    rec.x = x
    rec.z = z
    rec.node.position = Vector3(x, 0, z)
    rec.node:SetDeepEnabled(true)
    Trees.UpdateBlock(rec)
    print(string.format("[清馨] %s #%d 已挪到（%.1f, %.1f）", KINDS[rec.kind].name, rec.id, x, z))
end

--- 取或创建某树种的预览鬼影节点（按树种缓存，多种几棵不重复建）
---@param kind string
---@return Node|nil
local function EnsureGhostNode(kind)
    local cached = ghostNodes_[kind]
    if cached ~= nil then
        return cached
    end
    local def = KINDS[kind]
    local prop = def ~= nil and def.prop or nil
    local materials = def ~= nil and def.materials or nil
    local gRoot = ghostRoot_
    if prop == nil or materials == nil or gRoot == nil then
        return nil
    end
    local created = gRoot:CreateChild("TreeGhost_" .. kind)
    PropBuilder.Attach(created, prop, materials)
    ghostNodes_[kind] = created
    return created
end

--- 刷新种植鬼影（预览）：种下的是树苗，预览也用树苗模型
---@param kind string|nil
---@param x number
---@param z number
---@param visible boolean
---@param valid boolean
function Trees.SetGhost(kind, x, z, visible, valid)
    if kind == nil or not visible then
        for _, node in pairs(ghostNodes_) do
            node:SetDeepEnabled(false)
        end
        if ghostNode_ ~= nil then
            ghostNode_:SetDeepEnabled(false)
        end
        if markerNode_ ~= nil then
            markerNode_:SetDeepEnabled(false)
        end
        return
    end
    for otherKind, node in pairs(ghostNodes_) do
        if otherKind ~= kind then
            node:SetDeepEnabled(false)
        end
    end
    local node = EnsureGhostNode(kind)
    if node ~= nil then
        node:SetDeepEnabled(true)
        node.position = Vector3(x, 0, z)
        node.scale = Vector3(0.94, 0.94, 0.94)
        ghostNode_ = node
        ghostKind_ = kind
    end
    if markerNode_ ~= nil and markerMat_ ~= nil then
        markerNode_:SetDeepEnabled(true)
        markerNode_.position = Vector3(x, 0.04, z)
        if valid then
            markerMat_:SetShaderParameter("MatDiffColor", Variant(Color(0.35, 1.0, 0.45, 0.78)))
            markerMat_:SetShaderParameter("MatEmissiveColor", Variant(Color(0.18, 0.55, 0.24)))
        else
            markerMat_:SetShaderParameter("MatDiffColor", Variant(Color(1.0, 0.3, 0.25, 0.78)))
            markerMat_:SetShaderParameter("MatEmissiveColor", Variant(Color(0.55, 0.12, 0.1)))
        end
    end
end

--- 隐藏鬼影
function Trees.HideGhost()
    Trees.SetGhost(nil, 0, 0, false, false)
end

--- 每帧推进生长动画与成长阶段
---@param dt number
function Trees.Update(dt)
    for _, rec in ipairs(placed_) do
        -- 树苗 -> 小树 -> 成树：每过一个游戏日左右长一级（被拿起挪动时暂停计时）
        if rec.stage < STAGE_MAX and not rec.moving then
            rec.stageSeconds = rec.stageSeconds + dt
            if rec.stageSeconds >= STAGE_SECONDS then
                rec.stageSeconds = rec.stageSeconds - STAGE_SECONDS
                SetStage(rec, rec.stage + 1)
            end
        end
        if rec.growing then
            rec.grow = math.min(1.0, rec.grow + dt / 0.55)
            local t = rec.grow
            -- easeOutBack
            local c1 = 1.70158
            local c3 = c1 + 1.0
            local u = t - 1.0
            local e = 1.0 + c3 * u * u * u + c1 * u * u
            local s = rec.targetScale * (rec.growFrom + (1.0 - rec.growFrom) * e)
            rec.node.scale = Vector3(s, s, s)
            if rec.grow >= 1.0 then
                rec.growing = false
                s = rec.targetScale
                rec.node.scale = Vector3(s, s, s)
            end
        end
    end
end

--- 移除一棵已种的树（收走退回树苗）
---@param rec TreeRecord
function Trees.Remove(rec)
    if rec == nil then
        return
    end
    Collision.RemoveBlock(rec.blockKey)
    for i, other in ipairs(placed_) do
        if other == rec then
            table.remove(placed_, i)
            break
        end
    end
    if rec.effect ~= nil then
        rec.effect:SetEnabled(false)
        rec.effect = nil
    end
    if rec.node ~= nil then
        rec.node:SetDeepEnabled(false)
        local parent = rec.node.parent
        if parent ~= nil then
            parent:RemoveChild(rec.node)
        end
        rec.node = nil
    end
    rec.components = nil
end

--- 树种显示名
---@param kind string
---@return string
function Trees.GetName(kind)
    local def = KINDS[kind]
    return def ~= nil and def.name or kind
end

return Trees
