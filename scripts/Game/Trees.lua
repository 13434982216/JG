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
---@field baseScale number
---@field grow number 生长动画进度 0..1
---@field growing boolean
---@field moving boolean 是否正被拿起挪动
---@field effect CascadeParticleSystemInstance|nil
---@field savedX number
---@field savedZ number

---@class TreeKindDef
---@field name string
---@field trunkRadius number
---@field prop PropBuilderProp|nil
---@field materials table<string, Material>|nil
---@field effect CascadeParticleSystem|nil
---@field effectMaterial string|nil

---@type table<string, TreeKindDef>
local KINDS = {
    willow = { name = "垂柳", trunkRadius = 0.34, prop = nil, materials = nil, effect = nil, effectMaterial = nil },
    sakura = { name = "樱花树", trunkRadius = 0.32, prop = nil, materials = nil, effect = nil, effectMaterial = nil },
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

---@type TreeRecord[]
local placed_ = {}
local nextId_ = 0
local built_ = false

-- 可种植区域（店门口广场）：三条矩形带 = 雨棚前 + 左右两翼
---@type { minX: number, maxX: number, minZ: number, maxZ: number }[]
local PLACE_RECTS = {
    { minX = -10.6, maxX = 10.6, minZ = 10.5, maxZ = 13.4 },
    { minX = -10.6, maxX = -4.4, minZ = 9.0, maxZ = 10.5 },
    { minX = 4.4, maxX = 10.6, minZ = 9.0, maxZ = 10.5 },
}

-- 已占用的固定障碍（花盆、雨棚立柱），种树需绕开
---@type { x: number, z: number, r: number }[]
local OBSTACLES = {
    { x = -4.8, z = 9.7, r = 1.05 },
    { x = 4.8, z = 9.7, r = 1.05 },
    { x = -3.6, z = 9.6, r = 0.85 },
    { x = 3.6, z = 9.6, r = 0.85 },
}

-- 两棵树最小间距（树冠可适度交错，但不重叠成一团）
local MIN_TREE_DIST = 2.5
--- 正门顾客出入通道中心留空
local DOOR_PATH_HALF_WIDTH = 1.9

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

--- 构建垂柳：粗壮微斜树干 + 弧形垂枝 + 成片垂落柳丝
---@return PropBuilderProp
local function BuildWillowProp()
    local b = PropBuilder.new()

    -- 根部外扩 + 主干（微弯，略向一侧倾）
    b:Add("bark", ConeGeometry(0.26, 0.5, 12, 2, false):Translate(0, 0.25, 0))
    local trunk = SampleBezier(
        Vector3(0, 0.0, 0), Vector3(0.28, 1.2, 0.12),
        Vector3(-0.12, 2.5, -0.08), Vector3(0.12, 3.45, 0.04), 5)
    AddLimb(b, "bark", trunk, 0.27, 0.14, 10)

    -- 主枝：从树顶向四周拱起再下垂
    local branchCount = 7
    for i = 0, branchCount - 1 do
        local a = (i / branchCount) * math.pi * 2.0 + 0.35
        local ca, sa = math.cos(a), math.sin(a)
        local reach = 1.55 + (i % 3) * 0.2
        local topY = 4.45 + (i % 2) * 0.25
        local p0 = Vector3(0.12, 3.35, 0.04)
        local p1 = Vector3(ca * 0.5, 3.95 + (i % 2) * 0.12, sa * 0.5)
        local p2 = Vector3(ca * reach, topY, sa * reach)
        local p3 = Vector3(ca * (reach + 0.25), topY - 1.35, sa * (reach + 0.25))
        local pts = SampleBezier(p0, p1, p2, p3, 5)
        AddLimb(b, "bark", pts, 0.105, 0.028, 7)

        -- 每根主枝再分出 2 根侧枝
        for k = 1, 2 do
            local t = 0.45 + k * 0.17
            local base = Bezier(p0, p1, p2, p3, t)
            local a2 = a + (k == 1 and 0.55 or -0.55)
            local c2, s2 = math.cos(a2), math.sin(a2)
            local endPt = Vector3(base.x + c2 * 0.85, base.y + 0.38, base.z + s2 * 0.85)
            local ctrl = Vector3(base.x + c2 * 0.35, base.y + 0.5, base.z + s2 * 0.35)
            AddLimb(b, "bark", { base, ctrl, endPt }, 0.04, 0.016, 6)
        end
    end

    -- 垂落柳丝：围绕树冠挂成帘的柳条（双面镂空卡片），留出枝干和层次
    local rng = 20261216
    local function Rand(minV, maxV)
        rng = (rng * 1103515245 + 12345) % 2147483648
        local t = rng / 2147483648
        return minV + (maxV - minV) * t
    end

    -- 外圈长柳帘：沿树冠外缘垂下，宽度窄一些，彼此有间隙
    local outerCount = 16
    for i = 1, outerCount do
        local a = (i / outerCount) * math.pi * 2.0 + Rand(-0.14, 0.14)
        local r = Rand(1.35, 2.35)
        local topY = 5.0 - (r / 2.35) * 0.6 + Rand(-0.12, 0.12)
        local bottomY = Rand(0.55, 1.45)
        local h = topY - bottomY
        local w = Rand(0.85, 1.3)
        local yaw = a + math.pi * 0.5 + Rand(-0.35, 0.35)
        local rot = Quaternion(math.deg(yaw), Vector3.UP)
        local x = math.cos(a) * r
        local z = math.sin(a) * r
        local y = bottomY + h * 0.5
        local uScale = (i % 2 == 0) and 0.55 or 0.8
        local uOffset = (i % 2 == 0) and ((i % 4 == 0) and 0.0 or 0.45) or Rand(0.0, 0.15)
        local mat = (i % 4 == 0) and "leafDeep" or "leaf"
        AddCard(b, mat, w, h, x, y, z, rot, uScale, uOffset, (i % 5 == 0))
    end
    -- 内圈柳帘：填补枝干之间，长度略短，色调偏深
    local innerCount = 8
    for i = 1, innerCount do
        local a = (i / innerCount) * math.pi * 2.0 + 0.3
        local r = Rand(0.65, 1.25)
        local topY = Rand(4.55, 5.0)
        local bottomY = Rand(1.1, 1.9)
        local h = topY - bottomY
        local w = Rand(0.8, 1.15)
        local yaw = a + math.pi * 0.5 + Rand(-0.4, 0.4)
        local rot = Quaternion(math.deg(yaw), Vector3.UP)
        local x = math.cos(a) * r
        local z = math.sin(a) * r
        local y = bottomY + h * 0.5
        AddCard(b, "leafDeep", w, h, x, y, z, rot, 0.7, Rand(0.0, 0.2), (i % 2 == 0))
    end
    -- 冠顶压叶：斜铺在枝头，封住顶部空隙、形成伞状轮廓
    for i = 1, 10 do
        local a = (i / 10) * math.pi * 2.0
        local ring = (i % 2 == 0) and 0.55 or 1.05
        local x = math.cos(a) * ring
        local z = math.sin(a) * ring
        local rot = Quaternion(math.deg(a + math.pi * 0.5), Vector3.UP)
            * Quaternion(math.deg(Rand(58, 78)), Vector3.RIGHT)
        AddCard(b, (i % 3 == 0) and "leafDeep" or "leaf", 1.55, 2.2, x, 4.45, z, rot, 0.9, 0.0, (i % 2 == 0))
    end
    -- 中心一簇高顶叶
    for i = 1, 4 do
        local a = (i / 4) * math.pi * 2.0 + 0.4
        local rot = Quaternion(math.deg(a + math.pi * 0.5), Vector3.UP)
            * Quaternion(math.deg(Rand(70, 82)), Vector3.RIGHT)
        AddCard(b, "leaf", 1.45, 2.2, math.cos(a) * 0.25, 4.75, math.sin(a) * 0.25, rot, 0.8, 0.0, (i % 2 == 0))
    end
    -- 外圈伞顶：竖向微斜的宽叶帘，从冠顶罩到枝头，遮住裸露的细枝
    for i = 1, 8 do
        local a = (i / 8) * math.pi * 2.0 + 0.2
        local r = 0.85
        local rot = Quaternion(math.deg(a + math.pi * 0.5), Vector3.UP)
            * Quaternion(math.deg(Rand(12, 22)), Vector3.RIGHT)
        AddCard(b, (i % 2 == 0) and "leaf" or "leafDeep", 1.5, 2.4,
            math.cos(a) * r, 4.15, math.sin(a) * r, rot, 0.85, 0.0, (i % 2 == 1))
    end

    return b:Build()
end

--- 构建樱花树：短粗虬曲树干 + 放射主枝 + 层叠花团 + 地面落瓣
---@return PropBuilderProp
local function BuildSakuraProp()
    local b = PropBuilder.new()

    -- 根部外扩与主干
    b:Add("bark", ConeGeometry(0.25, 0.42, 12, 2, false):Translate(0, 0.21, 0))
    local trunk = SampleBezier(
        Vector3(0, 0.0, 0), Vector3(-0.22, 0.85, 0.1),
        Vector3(0.16, 1.75, -0.08), Vector3(0.02, 2.45, 0.02), 5)
    AddLimb(b, "bark", trunk, 0.25, 0.15, 10)

    -- 主枝：伞形放射，先上扬再平展
    local branchCount = 5
    for i = 0, branchCount - 1 do
        local a = (i / branchCount) * math.pi * 2.0 + 0.55
        local ca, sa = math.cos(a), math.sin(a)
        local reach = 1.55 + (i % 2) * 0.28
        local p0 = Vector3(0.02, 2.35, 0.02)
        local p1 = Vector3(ca * 0.55, 3.25, sa * 0.55)
        local p2 = Vector3(ca * 1.15, 3.95, sa * 1.15)
        local p3 = Vector3(ca * reach, 4.35 + (i % 2) * 0.22, sa * reach)
        local pts = SampleBezier(p0, p1, p2, p3, 5)
        AddLimb(b, "bark", pts, 0.105, 0.035, 7)

        for k = 1, 2 do
            local t = 0.5 + k * 0.16
            local base = Bezier(p0, p1, p2, p3, t)
            local a2 = a + (k == 1 and 0.6 or -0.6)
            local c2, s2 = math.cos(a2), math.sin(a2)
            local endPt = Vector3(base.x + c2 * 0.8, base.y + 0.42, base.z + s2 * 0.8)
            local ctrl = Vector3(base.x + c2 * 0.32, base.y + 0.55, base.z + s2 * 0.32)
            AddLimb(b, "bark", { base, ctrl, endPt }, 0.042, 0.016, 6)
        end
    end

    local rng = 5201314
    local function Rand(minV, maxV)
        rng = (rng * 1103515245 + 12345) % 2147483648
        local t = rng / 2147483648
        return minV + (maxV - minV) * t
    end

    -- 花冠：中心 (0, 4.15, 0) 的扁椭球，外层亮粉 + 内层深粉，枝叶朝向随机并轻微俯仰
    local cx, cy, cz = 0.0, 4.2, 0.0
    local rx, ry, rz = 2.15, 1.35, 2.15
    local function BlossomCard(mat, px, py, pz, size, yaw, tilt)
        local rot = Quaternion(math.deg(tilt), Vector3.RIGHT) * Quaternion(math.deg(yaw), Vector3.UP)
        AddCard(b, mat, size, size, px, py, pz, rot, 1.0, 0.0, false)
    end
    for i = 1, 64 do
        -- 椭球表面均匀取样（偏外层 0.72..1.02 倍半径）
        local u = Rand(-1, 1)
        local theta = Rand(0, math.pi * 2)
        local s = math.sqrt(math.max(0, 1 - u * u))
        local k = Rand(0.72, 1.02)
        local px = cx + s * math.cos(theta) * rx * k
        local py = cy + u * ry * k
        local pz = cz + s * math.sin(theta) * rz * k
        local size = Rand(1.05, 1.65)
        local yaw = math.deg(theta) + Rand(-35, 35)
        local tilt = Rand(-28, 28)
        local mat = (i % 4 == 0) and "bloomDeep" or "bloom"
        BlossomCard(mat, px, py, pz, size, yaw, tilt)
        -- 半数再加一张交叉片，花团有体积感
        if i % 2 == 0 then
            BlossomCard(mat, px, py, pz, size * 0.92, yaw + 90, -tilt * 0.8)
        end
    end

    -- 地面落瓣（平铺圆片，贴图自带边缘淡出）
    local petals = PlaneGeometry(4.8, 4.8):ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.035, 0)
    b:Add("petals", petals, { castShadows = false })

    return b:Build()
end

--- 加载树木材质
---@return table<string, Material>|nil
local function LoadMaterials()
    local bark = cache:GetResource("Material", "Materials/TreeBark.material")
    local leaf = cache:GetResource("Material", "Materials/TreeWillow.material")
    local leafDeep = cache:GetResource("Material", "Materials/TreeWillowDeep.material")
    local bloom = cache:GetResource("Material", "Materials/TreeSakura.material")
    local bloomDeep = cache:GetResource("Material", "Materials/TreeSakuraDeep.material")
    local petals = cache:GetResource("Material", "Materials/TreeSakuraPetals.material")
    if bark == nil or leaf == nil or leafDeep == nil or bloom == nil or bloomDeep == nil or petals == nil then
        print("[清馨] 树木材质加载失败")
        return nil
    end
    return {
        bark = bark,
        leaf = leaf,
        leafDeep = leafDeep,
        bloom = bloom,
        bloomDeep = bloomDeep,
        petals = petals,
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
        KINDS.willow.materials = { bark = mats.bark, leaf = mats.leaf, leafDeep = mats.leafDeep }

        KINDS.sakura.prop = BuildSakuraProp()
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
    markerModel.model = RingGeometry(1.15, 1.28, 40):ApplyQuaternion(Quaternion(-90, Vector3.RIGHT)):ToModel()
    markerModel.material = markerMat_
    markerModel.castShadows = false
    markerNode_:SetEnabled(false)

    print("[清馨] 可种植树木系统已初始化")
end

--- 创建一个树节点（共享模型实例化）
---@param kind string
---@param x number
---@param z number
---@param scale number
---@param yawDeg number
---@return Node|nil
local function MakeTreeNode(kind, x, z, scale, yawDeg)
    local def = KINDS[kind]
    if def == nil or def.prop == nil or def.materials == nil then
        return nil
    end
    local treeRoot = root_
    if treeRoot == nil then
        return nil
    end
    local node = treeRoot:CreateChild(kind == "willow" and "WillowTree" or "SakuraTree")
    node.position = Vector3(x, 0, z)
    node.rotation = Quaternion(yawDeg, Vector3.UP)
    node.scale = Vector3(scale, scale, scale)
    node:AddTag("NoStaticMerge")
    PropBuilder.Attach(node, def.prop, def.materials)
    return node
end

--- 生成一棵已种下的树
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
    local node = MakeTreeNode(kind, x, z, scale, yaw)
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
        grow = growIn and 0.0 or 1.0,
        growing = growIn == true,
        moving = false,
        effect = nil,
        savedX = x,
        savedZ = z,
    }
    if growIn then
        node.scale = Vector3(scale * 0.12, scale * 0.12, scale * 0.12)
    end
    placed_[#placed_ + 1] = rec
    Trees.UpdateBlock(rec)

    -- 飘落特效：挂在树节点下（只对樱花/柳叶）
    if def.effect ~= nil then
        local inst = CascadeParticle.SpawnEmitterAttached(def.effect, node, Vector3.ZERO, Quaternion(), Vector3.ONE,
            true, CASCADE_POOL_NONE, true)
        rec.effect = inst
    end
    print(string.format("[清馨] 种下%s #%d（%.1f, %.1f）", def.name, rec.id, x, z))
    return rec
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

--- 刷新种植鬼影（预览）
---@param kind string|nil
---@param x number
---@param z number
---@param visible boolean
---@param valid boolean
function Trees.SetGhost(kind, x, z, visible, valid)
    if kind == nil or not visible then
        if ghostNode_ ~= nil then
            ghostNode_:SetDeepEnabled(false)
        end
        if markerNode_ ~= nil then
            markerNode_:SetDeepEnabled(false)
        end
        return
    end
    if ghostKind_ ~= kind then
        -- 换树种：重建鬼影节点
        if ghostNode_ ~= nil then
            local parent = ghostNode_.parent
            if parent ~= nil then
                parent:RemoveChild(ghostNode_)
            end
            ghostNode_ = nil
        end
        local def = KINDS[kind]
        local gRoot = ghostRoot_
        if def ~= nil and def.prop ~= nil and def.materials ~= nil and gRoot ~= nil then
            local created = gRoot:CreateChild("TreeGhost")
            PropBuilder.Attach(created, def.prop, def.materials)
            created:SetDeepEnabled(true)
            ghostNode_ = created
            ghostKind_ = kind
        end
    end
    if ghostNode_ ~= nil then
        ghostNode_:SetDeepEnabled(true)
        local s = 0.94
        ghostNode_.position = Vector3(x, 0, z)
        ghostNode_.scale = Vector3(s, s, s)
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

--- 每帧推进生长动画
---@param dt number
function Trees.Update(dt)
    for _, rec in ipairs(placed_) do
        if rec.growing then
            rec.grow = math.min(1.0, rec.grow + dt / 0.55)
            local t = rec.grow
            -- easeOutBack
            local c1 = 1.70158
            local c3 = c1 + 1.0
            local u = t - 1.0
            local e = 1.0 + c3 * u * u * u + c1 * u * u
            local s = rec.baseScale * (0.12 + 0.88 * e)
            rec.node.scale = Vector3(s, s, s)
            if rec.grow >= 1.0 then
                rec.growing = false
                rec.node.scale = Vector3(rec.baseScale, rec.baseScale, rec.baseScale)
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
        rec.effect = nil
    end
    if rec.node ~= nil then
        rec.node:SetDeepEnabled(false)
        local parent = rec.node.parent
        if parent ~= nil then
            parent:RemoveChild(rec.node)
        end
    end
end

--- 树种显示名
---@param kind string
---@return string
function Trees.GetName(kind)
    local def = KINDS[kind]
    return def ~= nil and def.name or kind
end

return Trees
