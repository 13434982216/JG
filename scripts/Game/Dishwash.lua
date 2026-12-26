-- 后厨 L 型洗碗区玩法（双槽下沉洗碗池 + 高压预冲洗花洒 + 东墙不锈钢沥水架 + 商用消毒柜）
-- 完整前店后厨闭环：
--   门口「餐盘回收台」一键收脏盘（第一人称手持）→ 掀「烟·火·味」暖帘进后厨放脏盘
--   → 左槽入水浸泡 → 看准绿区用海绵刷油去污 ×3（实时泡泡 + 油渍逐层消退）
--   → 右槽高压花洒冲水沥干（闪亮星芒）→ 竖插上东墙沥水架 → 满架收进消毒碗柜！
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")
local BarKitchen = require("Game.BarKitchen")
local FrontBBQProps = require("Game.FrontBBQProps")
local CookingHUD = require("Game.CookingHUD")
local Player = require("Game.Player")
local AnimeUI = require("Game.AnimeUI")
local ShopEconomy = require("Game.ShopEconomy")
local PlateStock = require("Game.PlateStock")
require "urhox-libs.UI.VirtualControls"

local Dishwash = {}

-- ===== 与 BarKitchen / FrontBBQProps 对齐的几何常量 =====
local FLOOR_Y = BarKitchen.FLOOR_Y
local CT = BarKitchen.CT
local SINK_BTM = BarKitchen.SINK_BOTTOM_Y
local LEFT_SX = BarKitchen.LEFT_SINK_X
local RIGHT_SX = BarKitchen.RIGHT_SINK_X
local SINK_Z = BarKitchen.SINK_Z
local DIRTY_X = BarKitchen.DIRTY_X
local DIRTY_Z = BarKitchen.DIRTY_Z
local RACK_X = BarKitchen.RACK_X
local RACK_Z0 = BarKitchen.RACK_Z0
local RACK_STEP = BarKitchen.RACK_STEP
local RACK_SLOTS = BarKitchen.RACK_SLOTS
local STER_X = BarKitchen.STERILIZER_X
local STER_Z = BarKitchen.STERILIZER_Z

local RET_X = FrontBBQProps.TRAY_RETURN_X
local RET_Z = FrontBBQProps.TRAY_RETURN_Z
local RET_TOP = FrontBBQProps.TRAY_RETURN_TOP
local RET_STAND_X = FrontBBQProps.TRAY_RETURN_STAND_X
local RET_STAND_Z = FrontBBQProps.TRAY_RETURN_STAND_Z

-- 洗碗台前操作站位、相机聚焦点与路标
local SINK_STAND = Vector3(10.72, FLOOR_Y + 0.016, -8.62)
local SINK_FOCUS = Vector3(10.95, 1.44, -9.60)
local SINK_WAY = Vector3(10.95, 2.02, -9.55)
local RET_STAND = Vector3(RET_STAND_X, FLOOR_Y + 0.016, RET_STAND_Z)
local RET_WAY = Vector3(RET_X, RET_TOP + 0.65, RET_Z)
local DOOR_STAND = Vector3(5.70, FLOOR_Y + 0.016, -8.30)
local DOOR_WAY = Vector3(5.42, 1.98, -8.30)

-- ===== 玩法数值 =====
local MAX_STACK = 8
local INITIAL_DIRTY = PlateStock.INITIAL_DIRTY -- 开局后厨预摆 2 只待洗油盘，与 4 只可用净盘严格凑成全店 6 只有限餐盘
local SCRUB_NEED = 3              -- 每只盘子刷 3 下去油
local ZONE_HALF = 0.20            -- 节奏条绿区半宽（温和解压）
local GAUGE_SPEED = 0.78          -- 指针往返频率（次/秒）
local SOAK_TIME = 0.48
local SCRUB_ANIM_TIME = 0.38
local RINSE_TIME = 0.92
local STORE_TIME = 0.55

local C = AnimeUI.C

-- ===== 类型定义 =====
---@class PlateUnit
---@field node Node
---@field stains Node[]

---@class SoapBubble
---@field node Node
---@field bx number
---@field by number
---@field bz number
---@field phase number
---@field radius number
---@field active boolean

---@class SparkleStar
---@field node Node
---@field angle number
---@field radius number
---@field height number

-- ===== 模块状态 =====
---@type Node|nil
local root_
---@type Node|nil
local handRoot_
---@type VirtualButton|nil
local button_
---@type table<string, Material>
local mats_ = {}

-- 盘子数量状态
local returnCount_ = 0            -- 门口餐盘回收台上的脏盘数量
local carryCount_ = 0             -- 玩家第一人称手里正端着的脏盘数量
local dirtyCount_ = INITIAL_DIRTY -- 后厨水槽左侧脏盘暂存区数量
local cleanCount_ = 0             -- 东墙不锈钢沥水架上的干净盘数量（与 PlateStock.GetRackCount() 实时同步）
local totalWashed_ = 0            -- 累计洗净盘数
local totalCoins_ = 0             -- 累计洗碗收益
---@type (fun(): integer)|nil
local getTableDirtyCountFn_       -- 外部查询餐桌/吧台当前待收脏盘数
local plateStockBound_ = false

-- 当前洗碗步骤状态机：
-- 'idle' | 'soaking' | 'scrubbing' | 'scrubAnim' | 'readyRinse' | 'rinsing' | 'storing'
local step_ = "idle"
local scrubDone_ = 0
local perfectScrub_ = 0
local gaugeT_ = 0.0
local animT_ = 0.0
local clock_ = 0.0
local sparkleT_ = -1.0
local lastRackSlot_ = 1
local popRackSlot_ = 0
local popRackT_ = 0.0
local lastPx_, lastPz_ = 0.0, 0.0

-- 相机软聚焦管理（仅按下洗碗操作后聚焦，走开或手动拖动视角自动解除）
local focusOwned_ = false
local focusApplied_ = false
local focusHoldT_ = 0.0
local focusAnchorX_, focusAnchorZ_ = 0.0, 0.0

-- 当前帧 HUD / 动作状态
local action_ = nil ---@type string|nil
local actionLabel_ = nil ---@type string|nil
local actionEnabled_ = false
local wantsHud_ = false
local wasHoldingHud_ = false

-- ===== 动态 3D 节点 =====
---@type PlateUnit[]
local returnPlates_ = {}
---@type PlateUnit[]
local handPlates_ = {}
---@type PlateUnit[]
local dirtyPlates_ = {}
---@type PlateUnit[]
local cleanPlates_ = {}
---@type PlateUnit|nil
local activePlate_
---@type Node|nil
local spongeNode_
---@type Node|nil
local leftWater_
---@type Node|nil
local rightWater_
---@type Node|nil
local leftStream_
---@type Node[]
local rightStreams_ = {}
---@type SoapBubble[]
local bubbles_ = {}
---@type SparkleStar[]
local sparkles_ = {}
---@type Node|nil
local sparkleCenter_
---@type Node|nil
local sinkRing_
---@type Node|nil
local returnRing_
---@type Node|nil
local waypointNode_

-- ===== 音效 =====
---@type Sound|nil
local scrubSound_
---@type Sound|nil
local rinseSound_
---@type Sound|nil
local sparkleSound_
---@type SoundSource|nil
local scrubSrc_
---@type SoundSource|nil
local rinseSrc_
---@type SoundSource|nil
local sparkleSrc_

-- ===== 工具函数 =====
---@param v number
---@param lo number
---@param hi number
---@return number
local function Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

---@param a Vector3
---@param b Vector3
---@param t number
---@return Vector3
local function LerpVec(a, b, t)
    return Vector3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
end

---@param x1 number
---@param z1 number
---@param x2 number
---@param z2 number
---@return number
local function Dist(x1, z1, x2, z2)
    local dx, dz = x1 - x2, z1 - z2
    return math.sqrt(dx * dx + dz * dz)
end

---@param px number
---@param pz number
---@return boolean
local function InKitchen(px, pz)
    return px > 6.2 and px < 12.3 and pz > -10.1 and pz < -4.1
end

---@param px number
---@param pz number
---@return boolean
local function InSinkZone(px, pz)
    return px >= 9.65 and px <= 11.45 and pz >= -9.38 and pz <= -7.60
end

---@param px number
---@param pz number
---@return boolean
local function InSterilizerZone(px, pz)
    return px >= 10.15 and px <= 11.35 and pz > -7.60 and pz <= -5.80
end

---@param px number
---@param pz number
---@return boolean
local function InReturnZone(px, pz)
    return Dist(px, pz, RET_X, RET_STAND_Z) <= 1.65
end

---@return number
local function GaugePointer()
    local m = (gaugeT_ * GAUGE_SPEED) % 2.0
    if m <= 1.0 then
        return m
    end
    return 2.0 - m
end

-- ===== 材质与 3D 道具搭建 =====
local function CreateMaterials()
    ---@param name string
    ---@param color Color
    ---@param rough number
    ---@param metal? number
    ---@param emissive? Color
    ---@param transparent? boolean
    local function Solid(name, color, rough, metal, emissive, transparent)
        local m = Material:new()
        m:SetTechnique(0, cache:GetResource("Technique", transparent
            and "Techniques/PBR/PBRNoTextureAlpha.xml" or "Techniques/PBR/PBRNoTexture.xml"))
        m:SetShaderParameter("MatDiffColor", Variant(color))
        m:SetShaderParameter("MatSpecColor", Variant(Color(0.45, 0.48, 0.52, 1.0)))
        m:SetShaderParameter("Metallic", Variant(metal or 0.0))
        m:SetShaderParameter("Roughness", Variant(rough))
        if emissive ~= nil then
            m:SetShaderParameter("MatEmissiveColor", Variant(emissive))
        end
        mats_[name] = m
    end

    -- 锃亮不锈钢餐盘（比旧盘略更透亮高光，洗净后光泽明显）
    mats_["plateSteel"] = TextureBaker.CreateMaterial("steel_bare", {
        color = Color(0.84, 0.87, 0.90, 1.0),
        roughnessScale = 0.55,
        vertexColor = true,
    })
    Solid("plateRim", Color(0.70, 0.74, 0.78, 1.0), 0.24, 0.78)
    -- 油渍与烧烤酱残渣（棕红酱斑 + 暗黄油晕 + 焦炭孜然碎）
    Solid("stainSauce", Color(0.44, 0.14, 0.06, 0.88), 0.32, 0.0, nil, true)
    Solid("stainGrease", Color(0.56, 0.38, 0.10, 0.76), 0.22, 0.0, nil, true)
    Solid("stainChar", Color(0.14, 0.08, 0.05, 0.90), 0.78, 0.0, nil, true)
    -- 双层海绵百洁布（亮黄海绵 + 翠绿百洁面）
    Solid("spongeYellow", Color(0.98, 0.84, 0.18, 1.0), 0.88)
    Solid("spongeGreen", Color(0.16, 0.62, 0.30, 1.0), 0.92)
    -- 水面、流水与肥皂泡
    Solid("waterPool", Color(0.38, 0.78, 0.92, 0.52), 0.08, 0.05, Color(0.04, 0.14, 0.20, 1.0), true)
    Solid("waterStream", Color(0.68, 0.92, 1.0, 0.66), 0.06, 0.0, Color(0.14, 0.32, 0.42, 1.0), true)
    Solid("bubble", Color(0.96, 0.99, 1.0, 0.74), 0.10, 0.0, Color(0.22, 0.34, 0.42, 1.0), true)
    -- 洗净星芒与水蓝色光圈
    Solid("sparkle", Color(1.0, 0.96, 0.70, 1.0), 0.20, 0.0, Color(2.4, 2.0, 0.9, 1.0))
    Solid("ringCyan", Color(0.30, 0.88, 0.96, 0.82), 0.30, 0.0, Color(0.35, 1.45, 1.75, 1.0), true)
    Solid("arrowCyan", Color(0.45, 0.94, 1.0, 0.94), 0.25, 0.0, Color(0.35, 1.35, 1.70, 1.0), true)
end

---@type PropBuilderProp|nil
local plateBodyProp_
---@type Model|nil
local stainDiskModel_
---@type Model|nil
local stainSpotModel_

local function PrepareSharedGeometries()
    -- 烧烤长方不锈钢餐盘（0.34 × 0.024 × 0.24 m）：凹底 + 四周卷边 + 防烫端耳
    local pb = PropBuilder.new()
    pb:Add("plateSteel", ChamferBoxGeometry(0.31, 0.008, 0.21, 0.003):Translate(0, 0.005, 0),
        { color = Color.WHITE, castShadows = true })
    pb:Add("plateRim", ChamferBoxGeometry(0.34, 0.022, 0.018, 0.005):Translate(0, 0.012, -0.111),
        { color = Color.WHITE, castShadows = true })
    pb:Add("plateRim", ChamferBoxGeometry(0.34, 0.022, 0.018, 0.005):Translate(0, 0.012, 0.111),
        { color = Color.WHITE, castShadows = true })
    pb:Add("plateRim", ChamferBoxGeometry(0.018, 0.022, 0.24, 0.005):Translate(-0.161, 0.012, 0),
        { color = Color.WHITE, castShadows = true })
    pb:Add("plateRim", ChamferBoxGeometry(0.018, 0.022, 0.24, 0.005):Translate(0.161, 0.012, 0),
        { color = Color.WHITE, castShadows = true })
    -- 盘底两道压筋，更有真实商用烧烤托盘质感
    for _, gz in ipairs({ -0.045, 0.045 }) do
        pb:Add("plateRim", BoxGeometry(0.24, 0.003, 0.008):Translate(0, 0.0095, gz),
            { color = Color.WHITE, castShadows = false })
    end
    plateBodyProp_ = pb:Build()

    stainDiskModel_ = CylinderGeometry(1.0, 1.0, 0.003, 14):ToModel()
    stainSpotModel_ = CylinderGeometry(1.0, 1.0, 0.0035, 10):ToModel()
end

---@param parent Node
---@param name string
---@return PlateUnit
local function CreatePlateUnit(parent, name)
    local node = parent:CreateChild(name)
    if plateBodyProp_ ~= nil then
        PropBuilder.Attach(node, plateBodyProp_, mats_)
    end

    -- 4 块不同形态的烧烤油渍/酱汁残渣（全扁平贴盘底，随刷洗逐层消退）
    local defs = {
        { x = -0.055, z =  0.022, sx = 0.068, sz = 0.050, mat = "stainSauce",  model = stainDiskModel_ },
        { x =  0.052, z = -0.024, sx = 0.062, sz = 0.044, mat = "stainGrease", model = stainDiskModel_ },
        { x = -0.012, z = -0.040, sx = 0.046, sz = 0.032, mat = "stainSauce",  model = stainDiskModel_ },
        { x =  0.028, z =  0.038, sx = 0.032, sz = 0.026, mat = "stainChar",   model = stainSpotModel_ },
    }
    local stains = {} ---@type Node[]
    for i, d in ipairs(defs) do
        local sn = node:CreateChild("Stain" .. i)
        sn.position = Vector3(d.x, 0.0108 + i * 0.0005, d.z)
        sn.scale = Vector3(d.sx, 1.0, d.sz)
        local sm = sn:CreateComponent("StaticModel")
        if d.model ~= nil then
            sm.model = d.model
        end
        sm.material = mats_[d.mat]
        sm.castShadows = false
        stains[i] = sn
    end

    return { node = node, stains = stains }
end

--- 按油污等级（0=锃亮干净, 1=轻微残留, 2=半净, 3=满油污）显隐与缩放油斑
---@param unit PlateUnit
---@param level integer
local function SetPlateDirt(unit, level)
    ---@type number[][]
    local baseScales = {
        { 0.068, 0.050 }, { 0.062, 0.044 }, { 0.046, 0.032 }, { 0.032, 0.026 },
    }
    for i, sn in ipairs(unit.stains) do
        local show = false
        local factor = 1.0
        if level >= 3 then
            show = true; factor = 1.0
        elseif level == 2 then
            show = (i <= 3); factor = 0.72
        elseif level == 1 then
            show = (i <= 2); factor = 0.44
        end
        sn:SetEnabled(show)
        local bs = baseScales[i]
        if show and bs ~= nil then
            sn.scale = Vector3(bs[1] * factor, 1.0, bs[2] * factor)
        end
    end
end

--- 刷新四处餐盘堆叠（门口回收台 / 手持 / 后厨脏盘区 / 东墙沥水架）
local function RefreshAllStacks()
    -- 1. 门口餐盘回收台（最多 8 只，分左右两摞）
    for i = 1, MAX_STACK do
        local u = returnPlates_[i]
        if u ~= nil then
            if i <= returnCount_ then
                local idx = i - 1
                local col = math.floor(idx / 4)
                local lv = idx % 4
                local rx = RET_X + ((col == 0) and -0.20 or 0.20)
                local ry = RET_TOP + 0.004 + lv * 0.026
                u.node.position = Vector3(rx, ry, RET_Z)
                u.node.rotation = Quaternion(((i % 3) - 1) * 4.5, Vector3.UP)
                u.node:SetDeepEnabled(true)
                SetPlateDirt(u, 3)
            else
                u.node:SetDeepEnabled(false)
            end
        end
    end

    -- 2. 第一人称手持脏盘（挂在相机节点右下前方）
    for i = 1, MAX_STACK do
        local u = handPlates_[i]
        if u ~= nil then
            if i <= carryCount_ then
                u.node.position = Vector3(0.0, (i - 1) * 0.024, 0.0)
                u.node.rotation = Quaternion(((i % 2 == 0) and 3.0 or -2.5), Vector3.UP)
                u.node:SetDeepEnabled(true)
                SetPlateDirt(u, 3)
            else
                u.node:SetDeepEnabled(false)
            end
        end
    end
    if handRoot_ ~= nil then
        handRoot_:SetDeepEnabled(carryCount_ > 0)
    end

    -- 3. 后厨水槽左侧脏盘暂存区
    for i = 1, MAX_STACK do
        local u = dirtyPlates_[i]
        if u ~= nil then
            if i <= dirtyCount_ then
                local idx = i - 1
                local lv = idx
                u.node.position = Vector3(DIRTY_X, CT + 0.014 + lv * 0.026, DIRTY_Z)
                u.node.rotation = Quaternion(((i % 3) - 1) * 5.0, Vector3.UP)
                u.node:SetDeepEnabled(true)
                SetPlateDirt(u, 3)
            else
                u.node:SetDeepEnabled(false)
            end
        end
    end

    -- 4. 东墙不锈钢沥水架（8 个卡槽，干净餐盘竖立微斜排开）
    for i = 1, RACK_SLOTS do
        local u = cleanPlates_[i]
        if u ~= nil then
            if i <= cleanCount_ then
                local rz = RACK_Z0 + (i - 1) * RACK_STEP
                u.node.position = Vector3(RACK_X, CT + 0.145, rz)
                -- 竖插进卡槽：盘面略微后仰 76°，锃亮面朝向洗碗区过道，一眼望去成排发光！
                u.node.rotation = Quaternion(76.0, Vector3.RIGHT)
                if i ~= popRackSlot_ then
                    u.node.scale = Vector3.ONE
                end
                u.node:SetDeepEnabled(true)
                SetPlateDirt(u, 0)
            else
                u.node:SetDeepEnabled(false)
            end
        end
    end
end

--- 搭建动态水流、海绵、泡泡、星芒与指引光圈
---@param root Node
local function BuildSinkDynamics(root)
    -- 1. 左右槽水面（初始收低隐藏，有水时升起）
    local wGeo = BoxGeometry(0.56, 0.014, 0.40):ToModel()
    leftWater_ = root:CreateChild("LeftSinkWater")
    leftWater_.position = Vector3(LEFT_SX, SINK_BTM + 0.095, SINK_Z)
    local lwSm = leftWater_:CreateComponent("StaticModel")
    lwSm.model = wGeo
    lwSm.material = mats_["waterPool"]
    lwSm.castShadows = false
    leftWater_:SetDeepEnabled(false)

    rightWater_ = root:CreateChild("RightSinkWater")
    rightWater_.position = Vector3(RIGHT_SX, SINK_BTM + 0.045, SINK_Z)
    local rwSm = rightWater_:CreateComponent("StaticModel")
    rwSm.model = wGeo
    rwSm.material = mats_["waterPool"]
    rwSm.castShadows = false
    rightWater_:SetDeepEnabled(false)

    -- 2. 左槽垂直水柱（从左鹅颈龙头嘴 CT+0.25 落至槽底 SINK_BTM+0.08）
    local leftStreamH = (CT + 0.25) - (SINK_BTM + 0.08)
    leftStream_ = root:CreateChild("LeftWaterStream")
    leftStream_.position = Vector3(LEFT_SX, SINK_BTM + 0.08 + leftStreamH * 0.5, SINK_Z)
    local lsSm = leftStream_:CreateComponent("StaticModel")
    lsSm.model = CylinderGeometry(0.010, 0.014, leftStreamH, 12):ToModel()
    lsSm.material = mats_["waterStream"]
    lsSm.castShadows = false
    leftStream_:SetDeepEnabled(false)

    -- 3. 右槽高压预冲洗花洒 5 束细水柱（从 CT+0.31 放射状冲向盘面 SINK_BTM+0.08）
    local rightStreamH = (CT + 0.31) - (SINK_BTM + 0.08)
    local jetModel = CylinderGeometry(0.005, 0.009, rightStreamH, 8):ToModel()
    local jetOffsets = {
        { 0.0, 0.0, 0.0, 0.0 },
        { -0.022, 0.0, 0.0, 6.0 },
        {  0.022, 0.0, 0.0, -6.0 },
        { 0.0, -0.020, -6.0, 0.0 },
        { 0.0,  0.020,  6.0, 0.0 },
    }
    rightStreams_ = {}
    for i, jo in ipairs(jetOffsets) do
        local jn = root:CreateChild("RightSprayJet" .. i)
        jn.position = Vector3(RIGHT_SX + jo[1], SINK_BTM + 0.08 + rightStreamH * 0.5, SINK_Z + jo[2])
        jn.rotation = Quaternion(jo[3], Vector3.RIGHT) * Quaternion(jo[4], Vector3.FORWARD)
        local jsm = jn:CreateComponent("StaticModel")
        jsm.model = jetModel
        jsm.material = mats_["waterStream"]
        jsm.castShadows = false
        jn:SetDeepEnabled(false)
        rightStreams_[i] = jn
    end

    -- 4. 双层海绵刷（亮黄海绵 + 翠绿百洁面），平时停在左槽后方洁具台旁
    spongeNode_ = root:CreateChild("DishSponge")
    local sb = PropBuilder.new()
    sb:Add("spongeYellow", ChamferBoxGeometry(0.11, 0.026, 0.072, 0.006):Translate(0, 0.021, 0),
        { color = Color.WHITE, castShadows = true })
    sb:Add("spongeGreen", ChamferBoxGeometry(0.112, 0.010, 0.074, 0.003):Translate(0, 0.005, 0),
        { color = Color.WHITE, castShadows = true })
    PropBuilder.Attach(spongeNode_, sb:Build(), mats_)
    spongeNode_.position = Vector3(10.14, CT + 0.014, -9.84)
    spongeNode_.rotation = Quaternion(18.0, Vector3.UP)

    -- 5. 18 颗肥皂泡泡球（围绕左槽盘面分布）
    local bubModel = SphereGeometry(1.0, 12, 10):ToModel()
    bubbles_ = {}
    local rng = 20261225
    local function Rand()
        rng = rng * 48271 % 2147483647
        return rng / 2147483647
    end
    for i = 1, 18 do
        local bn = root:CreateChild("SoapBubble" .. i)
        local bsm = bn:CreateComponent("StaticModel")
        bsm.model = bubModel
        bsm.material = mats_["bubble"]
        bsm.castShadows = false
        bn:SetDeepEnabled(false)
        local ang = (i / 18.0) * math.pi * 2.0 + Rand() * 0.4
        local rad = 0.03 + Rand() * 0.14
        bubbles_[i] = {
            node = bn,
            bx = LEFT_SX + math.cos(ang) * rad,
            by = SINK_BTM + 0.11 + Rand() * 0.03,
            bz = SINK_Z + math.sin(ang) * rad * 0.78,
            phase = Rand() * 6.28,
            radius = 0.014 + Rand() * 0.018,
            active = false,
        }
    end

    -- 6. 洗净 Bling 星芒（4 颗立体十字星）
    sparkleCenter_ = root:CreateChild("WashSparkleCenter")
    local starPb = PropBuilder.new()
    starPb:Add("sparkle", BoxGeometry(0.065, 0.012, 0.012), { color = Color.WHITE, castShadows = false })
    starPb:Add("sparkle", BoxGeometry(0.012, 0.065, 0.012), { color = Color.WHITE, castShadows = false })
    starPb:Add("sparkle", BoxGeometry(0.012, 0.012, 0.065), { color = Color.WHITE, castShadows = false })
    local starProp = starPb:Build()
    sparkles_ = {}
    for i = 1, 4 do
        local sn = sparkleCenter_:CreateChild("Sparkle" .. i)
        PropBuilder.Attach(sn, starProp, mats_)
        sparkles_[i] = {
            node = sn,
            angle = (i - 1) * math.pi * 0.5,
            radius = 0.14 + (i % 2) * 0.05,
            height = (i % 2 == 0) and 0.07 or -0.04,
        }
    end
    sparkleCenter_:SetDeepEnabled(false)

    -- 7. 地面清爽水蓝光圈（洗碗台前 + 门口回收台前）与 3D 悬浮箭头
    local ringPb = PropBuilder.new()
    local qx = Quaternion(90.0, Vector3.RIGHT)
    ringPb:Add("ringCyan", TorusGeometry(0.40, 0.018, 8, 36):ApplyQuaternion(qx),
        { color = Color.WHITE, castShadows = false })
    ringPb:Add("ringCyan", TorusGeometry(0.28, 0.009, 6, 32):ApplyQuaternion(qx),
        { color = Color.WHITE, castShadows = false })
    local ringProp = ringPb:Build()

    sinkRing_ = root:CreateChild("DishwashSinkRing")
    sinkRing_.position = SINK_STAND
    PropBuilder.Attach(sinkRing_, ringProp, mats_)
    sinkRing_:SetDeepEnabled(false)

    returnRing_ = root:CreateChild("DishwashReturnRing")
    returnRing_.position = RET_STAND
    PropBuilder.Attach(returnRing_, ringProp, mats_)
    returnRing_:SetDeepEnabled(false)

    local arrowPb = PropBuilder.new()
    arrowPb:Add("arrowCyan", ConeGeometry(0.11, 0.18, 16)
        :ApplyQuaternion(Quaternion(180.0, Vector3.RIGHT)):Translate(0, 0.09, 0),
        { color = Color.WHITE, castShadows = false })
    arrowPb:Add("arrowCyan", CylinderGeometry(0.036, 0.036, 0.16, 12):Translate(0, 0.25, 0),
        { color = Color.WHITE, castShadows = false })
    waypointNode_ = root:CreateChild("DishwashWaypoint")
    PropBuilder.Attach(waypointNode_, arrowPb:Build(), mats_)
    waypointNode_:SetDeepEnabled(false)
end

-- ===== 音效辅助 =====
---@param root Node
local function BuildAudio(root)
    scrubSound_ = cache:GetResource("Sound", "audio/sfx/dish_scrub.mp3")
    rinseSound_ = cache:GetResource("Sound", "audio/sfx/dish_rinse.mp3")
    sparkleSound_ = cache:GetResource("Sound", "audio/sfx/dish_sparkle.mp3")

    local n1 = root:CreateChild("DishScrubAudio")
    scrubSrc_ = n1:CreateComponent("SoundSource")
    if scrubSrc_ ~= nil then scrubSrc_.soundType = SOUND_EFFECT end

    local n2 = root:CreateChild("DishRinseAudio")
    rinseSrc_ = n2:CreateComponent("SoundSource")
    if rinseSrc_ ~= nil then rinseSrc_.soundType = SOUND_EFFECT end

    local n3 = root:CreateChild("DishSparkleAudio")
    sparkleSrc_ = n3:CreateComponent("SoundSource")
    if sparkleSrc_ ~= nil then sparkleSrc_.soundType = SOUND_EFFECT end
end

---@param rate? number
---@param gain? number
local function PlayScrub(rate, gain)
    if scrubSound_ ~= nil and scrubSrc_ ~= nil then
        scrubSrc_:Play(scrubSound_, scrubSound_:GetFrequency() * (rate or 1.0), gain or 0.85)
    end
end

---@param rate? number
---@param gain? number
local function PlayRinse(rate, gain)
    if rinseSound_ ~= nil and rinseSrc_ ~= nil then
        rinseSrc_:Play(rinseSound_, rinseSound_:GetFrequency() * (rate or 1.0), gain or 0.85)
    end
end

---@param rate? number
---@param gain? number
local function PlaySparkle(rate, gain)
    if sparkleSound_ ~= nil and sparkleSrc_ ~= nil then
        sparkleSrc_:Play(sparkleSound_, sparkleSound_:GetFrequency() * (rate or 1.0), gain or 0.90)
    end
end

---@param count integer 显示泡泡颗数（0..18）
local function SetBubbleCount(count)
    for i, b in ipairs(bubbles_) do
        b.active = (i <= count)
        b.node:SetDeepEnabled(b.active)
    end
end

---@param show boolean
local function SetRightJets(show)
    for _, jn in ipairs(rightStreams_) do
        jn:SetDeepEnabled(show)
    end
end

-- ===== 动作评估与执行 =====
---@param px number
---@param pz number
---@param riceBusy boolean
---@return string|nil act
---@return string|nil label
---@return boolean enabled
local function Evaluate(px, pz, riceBusy)
    if riceBusy then
        return nil, nil, false
    end
    -- 动画播放期间暂不重复触发
    if step_ == "soaking" or step_ == "scrubAnim" or step_ == "rinsing" or step_ == "storing" then
        return nil, nil, false
    end

    -- 1. 正在洗碗交互中（必须在水槽前）
    if step_ == "scrubbing" then
        if InSinkZone(px, pz) then
            return "scrub", string.format("刷洗 %d/%d", scrubDone_ + 1, SCRUB_NEED), true
        end
        return nil, nil, false
    elseif step_ == "readyRinse" then
        if InSinkZone(px, pz) then
            return "rinse", "冲水沥干", true
        end
        return nil, nil, false
    end

    -- 2. 空闲态：后厨洗碗台前
    if InSinkZone(px, pz) then
        if carryCount_ > 0 then
            local canDrop = math.min(carryCount_, MAX_STACK - dirtyCount_)
            if canDrop > 0 then
                return "dropDirty", string.format("放脏盘 ×%d", canDrop), true
            end
            return "sinkFull", "脏盘台已满", false
        end
        if dirtyCount_ > 0 then
            if cleanCount_ >= RACK_SLOTS then
                return "storeClean", string.format("收进消毒柜 ×%d", cleanCount_), true
            end
            return "startWash", "开始洗盘", true
        end
        if cleanCount_ > 0 then
            return "storeClean", string.format("收进消毒柜 ×%d", cleanCount_), true
        end
        if returnCount_ > 0 then
            return "goReturn", "去门口收盘", false
        end
        local tableDirty = (getTableDirtyCountFn_ ~= nil) and getTableDirtyCountFn_() or 0
        if tableDirty > 0 then
            return "goTable", string.format("去餐桌收盘(%d)", tableDirty), false
        end
        return nil, nil, false
    end

    -- 3. 空闲态：站在商用消毒碗柜前也能一键收纳干净盘
    if InSterilizerZone(px, pz) and cleanCount_ > 0 and carryCount_ == 0 then
        return "storeClean", string.format("收进消毒柜 ×%d", cleanCount_), true
    end

    -- 4. 空闲态：门口餐盘回收台前收脏盘
    if InReturnZone(px, pz) and returnCount_ > 0 then
        local space = MAX_STACK - carryCount_
        if space > 0 then
            local take = math.min(returnCount_, space)
            return "pickupReturn", string.format("收脏盘 ×%d", take), true
        end
        return "handFull", "端满了", false
    end

    return nil, nil, false
end

local function TriggerSoftFocus(holdSec)
    Player.SetFocus(SINK_FOCUS, true)
    focusOwned_ = true
    focusApplied_ = true
    focusHoldT_ = holdSec or 1.4
    focusAnchorX_, focusAnchorZ_ = lastPx_, lastPz_
end

local function StartSoak()
    if dirtyCount_ <= 0 or activePlate_ == nil then
        return
    end
    dirtyCount_ = dirtyCount_ - 1
    RefreshAllStacks()
    step_ = "soaking"
    animT_ = 0.0
    scrubDone_ = 0
    perfectScrub_ = 0
    gaugeT_ = 0.0
    activePlate_.node:SetDeepEnabled(true)
    activePlate_.node.position = Vector3(DIRTY_X, CT + 0.02 + dirtyCount_ * 0.026, DIRTY_Z)
    activePlate_.node.rotation = Quaternion.IDENTITY
    activePlate_.node.scale = Vector3.ONE
    SetPlateDirt(activePlate_, 3)
    if leftWater_ ~= nil then leftWater_:SetDeepEnabled(true) end
    if leftStream_ ~= nil then leftStream_:SetDeepEnabled(true) end
    SetBubbleCount(4)
    PlayRinse(1.18, 0.72)
    TriggerSoftFocus(1.2)
    print(string.format("[Dishwash] 开始洗盘：剩余待洗 %d 只", dirtyCount_))
end

local function DoScrub()
    local ptr = GaugePointer()
    local hit = math.abs(ptr - 0.5) <= ZONE_HALF
    scrubDone_ = scrubDone_ + 1
    if hit then
        perfectScrub_ = perfectScrub_ + 1
        CookingHUD.FlashGauge(1.0)
        CookingHUD.Toast(string.format("用力搓！油污全掉 (%d/%d)", scrubDone_, SCRUB_NEED), 0.95)
    else
        CookingHUD.Toast(string.format("继续刷洗 (%d/%d)", scrubDone_, SCRUB_NEED), 0.85)
    end
    step_ = "scrubAnim"
    animT_ = 0.0
    PlayScrub(hit and 1.12 or 0.94, 0.88)
    SetBubbleCount(math.min(18, 5 + scrubDone_ * 4))
    TriggerSoftFocus(1.2)
end

local function StartRinse()
    step_ = "rinsing"
    animT_ = 0.0
    if rightWater_ ~= nil then rightWater_:SetDeepEnabled(true) end
    SetRightJets(true)
    PlayRinse(1.0, 0.92)
    TriggerSoftFocus(1.4)
end

local function StartStoreClean()
    if cleanCount_ <= 0 then
        return
    end
    step_ = "storing"
    animT_ = 0.0
    PlaySparkle(1.08, 0.85)
    print(string.format("[Dishwash] 将 %d 只干净餐盘收进消毒碗柜", cleanCount_))
end

---@param riceBusy boolean
local function Press(riceBusy)
    local act, _, enabled = Evaluate(lastPx_, lastPz_, riceBusy)
    if act == nil or not enabled then
        return false
    end

    if act == "pickupReturn" then
        local take = math.min(returnCount_, MAX_STACK - carryCount_)
        returnCount_ = returnCount_ - take
        carryCount_ = carryCount_ + take
        RefreshAllStacks()
        PlaySparkle(0.92, 0.55)
        CookingHUD.Toast(string.format("抱起 %d 只脏餐盘，掀暖帘进后厨洗碗！", take), 1.8)
        print(string.format("[Dishwash] 门口回收台收起 %d 只脏盘（手持 %d / 回收台余 %d）",
            take, carryCount_, returnCount_))
        return true
    elseif act == "dropDirty" then
        local drop = math.min(carryCount_, MAX_STACK - dirtyCount_)
        carryCount_ = carryCount_ - drop
        dirtyCount_ = dirtyCount_ + drop
        RefreshAllStacks()
        PlayScrub(0.85, 0.55)
        CookingHUD.Toast(string.format("放好 %d 只脏餐盘，按 E 开始洗盘", drop), 1.5)
        TriggerSoftFocus(0.9)
        print(string.format("[Dishwash] 脏盘放上水槽暂存台 +%d（当前待洗 %d）", drop, dirtyCount_))
        return true
    elseif act == "startWash" then
        StartSoak()
        return true
    elseif act == "scrub" then
        DoScrub()
        return true
    elseif act == "rinse" then
        StartRinse()
        return true
    elseif act == "storeClean" then
        StartStoreClean()
        return true
    end
    return false
end

-- ===== 每帧 3D 动画推进 =====
---@param dt number
local function UpdateAnimations(dt)
    clock_ = clock_ + dt

    -- 第一人称端盘轻微行走晃动
    if handRoot_ ~= nil and carryCount_ > 0 then
        local bob = 0.008 * math.sin(clock_ * 4.5)
        local tilt = 1.6 * math.sin(clock_ * 3.0)
        handRoot_.position = Vector3(0.20, -0.35 + bob, 0.56)
        handRoot_.rotation = Quaternion(-12.0, Vector3.RIGHT) * Quaternion(tilt, Vector3.FORWARD)
    end

    -- 左槽水面微澜
    if leftWater_ ~= nil and leftWater_:IsEnabled() then
        leftWater_.position = Vector3(LEFT_SX, SINK_BTM + 0.095 + 0.003 * math.sin(clock_ * 5.0), SINK_Z)
    end
    if rightWater_ ~= nil and rightWater_:IsEnabled() then
        rightWater_.position = Vector3(RIGHT_SX, SINK_BTM + 0.045 + 0.004 * math.sin(clock_ * 8.0), SINK_Z)
    end
    if leftStream_ ~= nil and leftStream_:IsEnabled() then
        local pulse = 0.88 + 0.16 * math.sin(clock_ * 26.0)
        leftStream_.scale = Vector3(pulse, 1.0, pulse)
    end
    for i, jn in ipairs(rightStreams_) do
        if jn:IsEnabled() then
            local p = 0.82 + 0.24 * math.sin(clock_ * 34.0 + i * 1.4)
            jn.scale = Vector3(p, 1.0, p)
        end
    end

    -- 肥皂泡轻柔漂浮
    for _, b in ipairs(bubbles_) do
        if b.active then
            local lift = 0.012 * math.sin(clock_ * 3.4 + b.phase)
            local wobble = 0.008 * math.cos(clock_ * 2.6 + b.phase)
            b.node.position = Vector3(b.bx + wobble, b.by + lift, b.bz - wobble * 0.6)
            local sc = b.radius * (0.90 + 0.14 * math.sin(clock_ * 4.5 + b.phase))
            b.node.scale = Vector3(sc, sc, sc)
        end
    end

    -- 1. 入槽浸泡动画
    if step_ == "soaking" and activePlate_ ~= nil then
        animT_ = animT_ + dt
        local p = Clamp(animT_ / SOAK_TIME, 0.0, 1.0)
        local startPos = Vector3(DIRTY_X, CT + 0.03 + dirtyCount_ * 0.026, DIRTY_Z)
        local endPos = Vector3(LEFT_SX, SINK_BTM + 0.075, SINK_Z)
        local pos = LerpVec(startPos, endPos, p)
        pos.y = pos.y + 0.16 * math.sin(math.pi * p)
        activePlate_.node.position = pos
        activePlate_.node.rotation = Quaternion(18.0 * math.sin(math.pi * p), Vector3.FORWARD)
        if spongeNode_ ~= nil then
            spongeNode_.position = LerpVec(Vector3(10.14, CT + 0.014, -9.84),
                Vector3(LEFT_SX + 0.10, SINK_BTM + 0.105, SINK_Z), p)
        end
        if p >= 1.0 then
            if leftStream_ ~= nil then leftStream_:SetDeepEnabled(false) end
            activePlate_.node.position = endPos
            activePlate_.node.rotation = Quaternion.IDENTITY
            step_ = "scrubbing"
            gaugeT_ = 0.0
            CookingHUD.Toast("看准绿区按 E 刷洗油污！", 1.3)
        end

    -- 2. 刷洗画圈动画
    elseif step_ == "scrubAnim" and activePlate_ ~= nil then
        animT_ = animT_ + dt
        local p = Clamp(animT_ / SCRUB_ANIM_TIME, 0.0, 1.0)
        if spongeNode_ ~= nil then
            local ang = p * math.pi * 4.0
            local rx = math.cos(ang) * 0.095
            local rz = math.sin(ang) * 0.065
            spongeNode_.position = Vector3(LEFT_SX + rx, SINK_BTM + 0.095 + 0.008 * math.sin(ang * 2.0), SINK_Z + rz)
            spongeNode_.rotation = Quaternion(math.deg(ang) * 0.25, Vector3.UP)
        end
        -- 盘子随刷洗微微晃动，增强打击反馈
        activePlate_.node.position = Vector3(
            LEFT_SX + 0.006 * math.sin(p * math.pi * 6.0),
            SINK_BTM + 0.075,
            SINK_Z + 0.004 * math.cos(p * math.pi * 6.0))
        if p >= 0.55 then
            SetPlateDirt(activePlate_, math.max(0, SCRUB_NEED - scrubDone_))
        end
        if p >= 1.0 then
            activePlate_.node.position = Vector3(LEFT_SX, SINK_BTM + 0.075, SINK_Z)
            if scrubDone_ >= SCRUB_NEED then
                step_ = "readyRinse"
                if spongeNode_ ~= nil then
                    spongeNode_.position = Vector3(10.14, CT + 0.014, -9.84)
                    spongeNode_.rotation = Quaternion(18.0, Vector3.UP)
                end
                CookingHUD.Toast("油污全刷掉了！按 E 高压冲水沥干", 1.4)
            else
                step_ = "scrubbing"
            end
        end

    -- 3. 右槽高压花洒冲水 + 飞插上东墙沥水架
    elseif step_ == "rinsing" and activePlate_ ~= nil then
        animT_ = animT_ + dt
        local p = Clamp(animT_ / RINSE_TIME, 0.0, 1.0)
        local leftPos = Vector3(LEFT_SX, SINK_BTM + 0.075, SINK_Z)
        local rightPos = Vector3(RIGHT_SX, SINK_BTM + 0.085, SINK_Z)
        local nextSlot = math.min(RACK_SLOTS, cleanCount_ + 1)
        local rackPos = Vector3(RACK_X, CT + 0.145, RACK_Z0 + (nextSlot - 1) * RACK_STEP)

        if p < 0.25 then
            -- 从左槽滑跨中隔梁进入右槽高压花洒下
            local k = p / 0.25
            local pos = LerpVec(leftPos, rightPos, k)
            pos.y = pos.y + 0.17 * math.sin(math.pi * k)
            activePlate_.node.position = pos
        elseif p < 0.65 then
            -- 高压花洒下左右翻晃冲洗，泡泡迅速冲散
            local k = (p - 0.25) / 0.40
            activePlate_.node.position = Vector3(
                RIGHT_SX + 0.025 * math.sin(k * math.pi * 4.0),
                SINK_BTM + 0.085,
                SINK_Z)
            activePlate_.node.rotation = Quaternion(14.0 * math.sin(k * math.pi * 3.0), Vector3.FORWARD)
            SetPlateDirt(activePlate_, 0)
            SetBubbleCount(math.max(0, math.floor(18 * (1.0 - k * 1.35))))
        else
            -- 冲净停水，翻转竖插进东墙沥水架
            SetRightJets(false)
            SetBubbleCount(0)
            local k = (p - 0.65) / 0.35
            local pos = LerpVec(rightPos, rackPos, k)
            pos.y = pos.y + 0.18 * math.sin(math.pi * k)
            activePlate_.node.position = pos
            activePlate_.node.rotation = Quaternion(76.0 * k, Vector3.RIGHT)
        end

        if p >= 1.0 then
            SetRightJets(false)
            SetBubbleCount(0)
            if leftWater_ ~= nil then leftWater_:SetDeepEnabled(false) end
            if rightWater_ ~= nil then rightWater_:SetDeepEnabled(false) end
            activePlate_.node:SetDeepEnabled(false)

            PlateStock.OnPlateWashed()
            cleanCount_ = PlateStock.GetRackCount()
            totalWashed_ = totalWashed_ + 1
            local bonus = (perfectScrub_ >= 3) and 4 or ((perfectScrub_ >= 2) and 2 or 0)
            local reward = 4 + bonus
            totalCoins_ = totalCoins_ + reward
            ShopEconomy.AddCoins(reward)
            ShopEconomy.AddDishesWashed(1)
            lastRackSlot_ = math.max(1, math.min(RACK_SLOTS, cleanCount_))
            popRackSlot_ = cleanCount_
            popRackT_ = 0.0
            sparkleT_ = 0.0
            RefreshAllStacks()
            PlaySparkle(1.0, 0.92)
            local grade = (perfectScrub_ >= 3) and "锃亮如新" or ((perfectScrub_ >= 2) and "干干净净" or "洗好了")
            CookingHUD.Toast(string.format("%s！+¥%d（可用净盘 %d/%d）",
                grade, reward, PlateStock.GetCleanCount(), PlateStock.GetTotal()), 1.8)
            print(string.format("[Dishwash] 洗净第 %d 只餐盘（完美 %d/%d，+¥%d，可用净盘 %d/%d，沥水架 %d/%d）",
                totalWashed_, perfectScrub_, SCRUB_NEED, reward,
                PlateStock.GetCleanCount(), PlateStock.GetTotal(), cleanCount_, RACK_SLOTS))
            step_ = "idle"
        end

    -- 4. 干净盘集体收进商用消毒碗柜
    elseif step_ == "storing" then
        animT_ = animT_ + dt
        local p = Clamp(animT_ / STORE_TIME, 0.0, 1.0)
        local targetPos = Vector3(STER_X - 0.10, FLOOR_Y + 0.96, STER_Z)
        for i = 1, cleanCount_ do
            local u = cleanPlates_[i]
            if u ~= nil then
                local startPos = Vector3(RACK_X, CT + 0.145, RACK_Z0 + (i - 1) * RACK_STEP)
                local k = Clamp((p - (i - 1) * 0.04) / 0.65, 0.0, 1.0)
                local pos = LerpVec(startPos, targetPos, k)
                pos.y = pos.y + 0.12 * math.sin(math.pi * k)
                u.node.position = pos
                local sc = 1.0 - 0.35 * k
                u.node.scale = Vector3(sc, sc, sc)
            end
        end
        if p >= 1.0 then
            local stored = PlateStock.StoreRackToCabinet()
            local tidyBonus = stored * 2
            totalCoins_ = totalCoins_ + tidyBonus
            if tidyBonus > 0 then
                ShopEconomy.AddCoins(tidyBonus)
            end
            cleanCount_ = PlateStock.GetRackCount()
            RefreshAllStacks()
            CookingHUD.Toast(string.format("已收纳 %d 只净盘进消毒柜！整理奖 +¥%d（可用净盘 %d/%d）",
                stored, tidyBonus, PlateStock.GetCleanCount(), PlateStock.GetTotal()), 1.9)
            print(string.format("[Dishwash] 收纳 %d 只净盘进消毒柜（整理奖励 +¥%d，可用净盘 %d/%d）",
                stored, tidyBonus, PlateStock.GetCleanCount(), PlateStock.GetTotal()))
            step_ = "idle"
        end
    end

    -- 刚放上沥水架的弹性缩放动画
    if popRackSlot_ > 0 and popRackSlot_ <= RACK_SLOTS then
        local u = cleanPlates_[popRackSlot_]
        popRackT_ = popRackT_ + dt
        local k = Clamp(popRackT_ / 0.24, 0.0, 1.0)
        local sc = 0.72 + 0.28 * (1.0 + 0.25 * math.sin(math.pi * k))
        if u ~= nil then
            u.node.scale = Vector3(sc, sc, sc)
        end
        if k >= 1.0 then
            if u ~= nil then
                u.node.scale = Vector3.ONE
            end
            popRackSlot_ = 0
        end
    end

    -- 洗净星芒动画
    if sparkleT_ >= 0.0 and sparkleCenter_ ~= nil then
        sparkleT_ = sparkleT_ + dt
        local dur = 0.78
        if sparkleT_ >= dur then
            sparkleT_ = -1.0
            sparkleCenter_:SetDeepEnabled(false)
        else
            local p = sparkleT_ / dur
            local sz = RACK_Z0 + (lastRackSlot_ - 1) * RACK_STEP
            sparkleCenter_.position = Vector3(RACK_X - 0.04, CT + 0.20, sz)
            sparkleCenter_:SetDeepEnabled(true)
            local scale = math.sin(math.pi * p) * 1.15
            for _, sp in ipairs(sparkles_) do
                local a = sp.angle + p * 2.8
                sp.node.position = Vector3(
                    math.cos(a) * sp.radius * (0.6 + 0.4 * p),
                    sp.height + 0.06 * p,
                    math.sin(a) * sp.radius * (0.6 + 0.4 * p))
                sp.node.rotation = Quaternion(p * 180.0, Vector3.UP)
                sp.node.scale = Vector3(scale, scale, scale)
            end
        end
    end
end

-- ===== 屏幕指引箭头投影（与 FriedRice 同一套相机数学） =====
---@param tx number
---@param ty number
---@param tz number
---@param px number
---@param pz number
---@return number u, number v, number angle, boolean anchored
local function ProjectGuideArrow(tx, ty, tz, px, pz)
    local eye = Player.GetCameraPosition()
    local yaw = Player.GetYaw()
    local pitch = Player.GetPitch()
    local cp = math.cos(pitch)
    local fx, fy, fz = -math.sin(yaw) * cp, math.sin(pitch), -math.cos(yaw) * cp
    local rx, ry, rz = -math.cos(yaw), 0.0, math.sin(yaw)
    local ux, uy, uz = math.sin(pitch) * math.sin(yaw), cp, math.cos(yaw) * math.sin(pitch)
    local dx, dy, dz = tx - eye.x, ty - eye.y, tz - eye.z
    local zc = dx * fx + dy * fy + dz * fz
    local xc = dx * rx + dy * ry + dz * rz
    local yc = dx * ux + dy * uy + dz * uz
    local w = graphics:GetWidth()
    local h = graphics:GetHeight()
    local aspect = (h > 0) and (w / h) or (16.0 / 9.0)
    local tanV = math.tan(math.rad(45.0 * 0.5))
    local tanH = tanV * aspect
    if zc > 0.12 then
        local ndcX = xc / (zc * tanH)
        local ndcY = yc / (zc * tanV)
        if math.abs(ndcX) <= 0.88 and math.abs(ndcY) <= 0.84 then
            return 0.5 + ndcX * 0.5, 0.5 - ndcY * 0.5, math.pi, true
        end
    end
    local hdx, hdz = tx - px, tz - pz
    local hfx, hfz = -math.sin(yaw), -math.cos(yaw)
    local hrx, hrz = -math.cos(yaw), math.sin(yaw)
    local angle = math.atan2(hdx * hrx + hdz * hrz, hdx * hfx + hdz * hfz)
    local dirX = math.sin(angle)
    local dirY = -math.cos(angle)
    local marginX, marginY = 0.09, 0.14
    local txEdge, tyEdge = math.huge, math.huge
    if dirX > 1e-4 then txEdge = (1.0 - marginX - 0.5) / dirX
    elseif dirX < -1e-4 then txEdge = (marginX - 0.5) / dirX end
    if dirY > 1e-4 then tyEdge = (1.0 - marginY - 0.5) / dirY
    elseif dirY < -1e-4 then tyEdge = (marginY - 0.5) / dirY end
    local tEdge = math.min(txEdge, tyEdge)
    if tEdge == math.huge then tEdge = 0.35 end
    return 0.5 + dirX * tEdge, 0.5 + dirY * tEdge, angle, false
end

-- ===== 动漫画风清爽水蓝色动作按钮 =====
---@param btn VirtualButton
local function StyleWashButton(btn)
    btn.render = function(self, ctx)
        if not self:isVisible() or not self._shouldShow then
            return
        end
        local x, y = self:getCenter()
        local r = self.radius * self.currentScale
        local alpha = math.floor(255 * Clamp(self.currentOpacity, 0.0, 1.0))
        local pressed = self.isModernPressed
        local enabled = not self.softDisabled
        local c1 = enabled and { 120, 236, 248 } or { 206, 198, 222 }
        local c2 = enabled and { 36, 174, 212 } or { 150, 140, 174 }
        local ring = { C.ink[1], C.ink[2], C.ink[3] }
        local sink = pressed and 3 or 0
        -- 漫画硬投影
        nvgBeginPath(ctx)
        nvgCircle(ctx, x + 5, y + 6, r)
        nvgFillColor(ctx, nvgRGBA(ring[1], ring[2], ring[3], math.floor(alpha * 0.42)))
        nvgFill(ctx)
        -- 深靛粗描边
        nvgBeginPath(ctx)
        nvgCircle(ctx, x, y + sink, r + 6)
        nvgFillColor(ctx, nvgRGBA(ring[1], ring[2], ring[3], alpha))
        nvgFill(ctx)
        -- 水蓝糖果渐变
        local grad = nvgLinearGradient(ctx, x, y - r + sink, x, y + r + sink,
            nvgRGBA(c1[1], c1[2], c1[3], alpha), nvgRGBA(c2[1], c2[2], c2[3], alpha))
        nvgBeginPath(ctx)
        nvgCircle(ctx, x, y + sink, r)
        nvgFillPaint(ctx, grad)
        nvgFill(ctx)
        -- 顶部水珠高光弧
        nvgBeginPath(ctx)
        nvgArc(ctx, x, y + sink, r * 0.78, -math.pi * 0.88, -math.pi * 0.25, NVG_CW)
        nvgStrokeColor(ctx, nvgRGBA(255, 255, 255, enabled and 185 or 70))
        nvgStrokeWidth(ctx, r * 0.10)
        nvgStroke(ctx)
        nvgBeginPath(ctx)
        nvgCircle(ctx, x - r * 0.42, y + sink - r * 0.48, r * 0.075)
        nvgFillColor(ctx, nvgRGBA(255, 255, 255, enabled and 215 or 80))
        nvgFill(ctx)
        -- 粗描边白字
        nvgFontFace(ctx, "vcfont")
        local label = self.label or "洗盘"
        local baseSize = r * 0.44
        nvgFontSize(ctx, baseSize)
        local _, bounds = nvgTextBounds(ctx, 0, 0, label, nil)
        local textW = bounds and (bounds[3] - bounds[1]) or 0
        if textW > r * 1.55 then
            nvgFontSize(ctx, baseSize * (r * 1.55 / textW))
        end
        nvgTextAlign(ctx, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
        local sw = math.max(2.5, r * 0.055)
        nvgFillColor(ctx, nvgRGBA(ring[1], ring[2], ring[3], alpha))
        for i = 1, 8 do
            local a = (i - 1) * math.pi / 4
            nvgText(ctx, x + math.cos(a) * sw, y + sink - 1 + math.sin(a) * sw, label, nil)
        end
        nvgFillColor(ctx, nvgRGBA(255, 255, 255, alpha))
        nvgText(ctx, x, y + sink - 1, label, nil)
    end
end

-- ===== 相机软聚焦更新 =====
---@param dt number
local function UpdateFocus(dt)
    if focusApplied_ and not Player.HasFocus() then
        focusOwned_ = false
        focusApplied_ = false
        focusHoldT_ = 0.0
    end
    if focusHoldT_ > 0.0 then
        focusHoldT_ = math.max(0.0, focusHoldT_ - dt)
    end
    local moved = Dist(lastPx_, lastPz_, focusAnchorX_, focusAnchorZ_) > 0.35
    local activelyWashing = (step_ == "soaking" or step_ == "scrubbing"
        or step_ == "scrubAnim" or step_ == "readyRinse" or step_ == "rinsing")
    if (moved or not InSinkZone(lastPx_, lastPz_)) and focusOwned_ then
        Player.SetFocus(nil)
        focusOwned_ = false
        focusApplied_ = false
        focusHoldT_ = 0.0
    elseif focusOwned_ and activelyWashing and InSinkZone(lastPx_, lastPz_) then
        Player.SetFocus(SINK_FOCUS, true)
        focusApplied_ = true
    elseif focusOwned_ and focusHoldT_ <= 0.0 then
        Player.SetFocus(nil)
        focusOwned_ = false
        focusApplied_ = false
    end
end

-- ===== 光圈、路标与 HUD 更新 =====
---@param dt number
---@param px number
---@param pz number
---@param opts { bbqActive: boolean, bbqHudShown: boolean, riceBusy: boolean }
local function UpdateVisualGuides(dt, px, pz, opts)
    local inKit = InKitchen(px, pz)
    local showSinkRing = (not opts.riceBusy) and (carryCount_ > 0 or dirtyCount_ > 0
        or step_ ~= "idle" or cleanCount_ >= RACK_SLOTS)
    local showRetRing = (not opts.riceBusy) and returnCount_ > 0 and carryCount_ < MAX_STACK and step_ == "idle"

    if sinkRing_ ~= nil then
        sinkRing_:SetDeepEnabled(showSinkRing)
        if showSinkRing then
            local sc = 1.0 + 0.06 * math.sin(clock_ * 4.5)
            sinkRing_:SetScale(sc)
            sinkRing_.position = Vector3(SINK_STAND.x, SINK_STAND.y + 0.004 * math.sin(clock_ * 4.5), SINK_STAND.z)
        end
    end
    if returnRing_ ~= nil then
        returnRing_:SetDeepEnabled(showRetRing)
        if showRetRing then
            local sc = 1.0 + 0.06 * math.sin(clock_ * 4.0 + 1.2)
            returnRing_:SetScale(sc)
            returnRing_.position = Vector3(RET_STAND.x, RET_STAND.y + 0.004 * math.sin(clock_ * 4.0), RET_STAND.z)
        end
    end

    -- 3D 悬浮箭头仅在玩家正在抱脏盘去后厨、或已在洗碗区/回收台时显示，不喧宾夺主
    local wayPos = nil ---@type Vector3|nil
    local arrowLabel = ""
    local wantScreenArrow = false
    if carryCount_ > 0 then
        if inKit then
            wayPos = SINK_WAY
            arrowLabel = "后厨洗碗池"
            wantScreenArrow = not InSinkZone(px, pz)
        else
            wayPos = DOOR_WAY
            arrowLabel = "进后厨放脏盘"
            wantScreenArrow = true
        end
    elseif wantsHud_ and step_ == "idle" and dirtyCount_ == 0 and returnCount_ > 0 and cleanCount_ == 0 then
        wayPos = RET_WAY
        arrowLabel = "门口回收台"
        wantScreenArrow = not InReturnZone(px, pz)
    elseif wantsHud_ and (dirtyCount_ > 0 or step_ ~= "idle") and not InSinkZone(px, pz) then
        wayPos = SINK_WAY
        arrowLabel = "后厨洗碗池"
        wantScreenArrow = true
    end

    if waypointNode_ ~= nil then
        if wayPos ~= nil then
            waypointNode_:SetDeepEnabled(true)
            waypointNode_.position = Vector3(wayPos.x, wayPos.y + 0.07 * math.sin(clock_ * 3.5), wayPos.z)
            waypointNode_:SetScale(1.20 * (1.0 + 0.08 * math.sin(clock_ * 5.0)))
        else
            waypointNode_:SetDeepEnabled(false)
        end
    end

    -- 仅在 FrontBBQ 未接管屏幕 HUD 时，才用 CookingHUD 完整展示洗碗面板
    if wantsHud_ and not opts.bbqHudShown then
        CookingHUD.SetGroupVisible(true)
        CookingHUD.SetVisible(true)
        CookingHUD.SetStats(cleanCount_, RACK_SLOTS, ShopEconomy.GetCoins(), "洗盘")

        local stepText = "待洗 " .. tostring(dirtyCount_) .. " 只"
        local hint = "站到双槽洗碗池前按 E / 点右下按钮"
        if carryCount_ > 0 then
            stepText = string.format("端着 %d 只脏餐盘", carryCount_)
            hint = InSinkZone(px, pz) and "按 E 放到水槽旁脏盘台" or "掀开「烟·火·味」暖帘进后厨水槽"
        elseif step_ == "soaking" then
            stepText = "浸泡槽注水浸泡…"
            hint = ""
        elseif step_ == "scrubbing" or step_ == "scrubAnim" then
            stepText = string.format("海绵刷油去污 %d/%d", scrubDone_, SCRUB_NEED)
            hint = "指针落进绿区时按 E / 点按钮，刷得更亮！"
        elseif step_ == "readyRinse" then
            stepText = "油污已清 · 准备高压冲水"
            hint = "按 E / 点按钮启动高压喷淋花洒"
        elseif step_ == "rinsing" then
            stepText = "高压花洒冲洗 · 上沥水架…"
            hint = ""
        elseif step_ == "storing" then
            stepText = "收纳进商用消毒碗柜…"
            hint = ""
        elseif InReturnZone(px, pz) and returnCount_ > 0 then
            stepText = string.format("回收台有 %d 只脏餐盘", returnCount_)
            hint = "按 E / 点按钮整摞抱去后厨洗碗"
        elseif cleanCount_ >= RACK_SLOTS then
            stepText = string.format("沥水架已满 %d/%d", cleanCount_, RACK_SLOTS)
            hint = "按 E 把干净盘收进旁边商用消毒碗柜"
        elseif dirtyCount_ == 0 and cleanCount_ > 0 then
            stepText = string.format("已洗净 %d 只 · 沥水架就绪", cleanCount_)
            hint = "按 E 收进消毒碗柜，拿整理奖励！"
        elseif dirtyCount_ == 0 and returnCount_ > 0 then
            stepText = string.format("门口回收台还有 %d 只脏盘", returnCount_)
            hint = "去大门旁餐盘回收台抱进后厨洗"
        elseif dirtyCount_ == 0 then
            local tableDirty = (getTableDirtyCountFn_ ~= nil) and getTableDirtyCountFn_() or 0
            if tableDirty > 0 then
                stepText = string.format("餐桌有 %d 只空脏盘待收", tableDirty)
                hint = "去 1F 餐桌/吧台按 E 收走脏盘，抱回水槽清洗"
            elseif PlateStock.GetCleanCount() >= PlateStock.GetTotal() then
                stepText = string.format("全店 %d 只餐盘已全部洗净", PlateStock.GetTotal())
                hint = "净盘充足！去前台烤串或后厨炒菜出餐吧"
            else
                stepText = string.format("当前可用净盘 %d/%d", PlateStock.GetCleanCount(), PlateStock.GetTotal())
                hint = "其余餐盘顾客正在使用，吃完后去桌前收回来洗"
            end
        end
        CookingHUD.SetState("后厨洗碗区", stepText, hint)

        if step_ == "scrubbing" and InSinkZone(px, pz) then
            CookingHUD.SetGauge(true, GaugePointer(), ZONE_HALF,
                string.format("锃亮刷洗 %d/%d · 绿区内按 E", perfectScrub_, SCRUB_NEED))
        else
            CookingHUD.SetGauge(false, 0.0, ZONE_HALF, "")
        end

        -- 右侧步骤指引卡片
        local curStep = 1
        if carryCount_ > 0 then
            curStep = 1
        elseif step_ == "soaking" or step_ == "scrubbing" or step_ == "scrubAnim" then
            curStep = 2
        elseif step_ == "readyRinse" or step_ == "rinsing" then
            curStep = 3
        elseif cleanCount_ >= RACK_SLOTS or step_ == "storing" then
            curStep = 4
        elseif dirtyCount_ > 0 then
            curStep = 2
        end
        local lines = {
            { text = string.format("收放脏盘（门口 %d · 手持 %d · 台面 %d）", returnCount_, carryCount_, dirtyCount_),
              state = (curStep > 1) and "done" or "current" },
            { text = string.format("浸泡槽 · 海绵刷油 %d/%d", scrubDone_, SCRUB_NEED),
              state = (curStep > 2) and "done" or ((curStep == 2) and "current" or "todo") },
            { text = "高压花洒冲净 → 上东墙沥水架",
              state = (curStep > 3) and "done" or ((curStep == 3) and "current" or "todo") },
            { text = string.format("东墙沥水架 %d/%d → 收进消毒柜", cleanCount_, RACK_SLOTS),
              state = (curStep == 4) and "current" or "todo" },
        }
        CookingHUD.SetGuide("L型洗碗区", lines,
            actionEnabled_ and "按 E / 空格 或点右下水蓝按钮" or "跟着水蓝色光圈 / 箭头走")

        if wantScreenArrow and wayPos ~= nil then
            local d = Dist(px, pz, wayPos.x, wayPos.z)
            if d >= 0.35 then
                local u, v, ang, anchored = ProjectGuideArrow(wayPos.x, wayPos.y, wayPos.z, px, pz)
                CookingHUD.SetArrow(true, u, v, ang, anchored, arrowLabel, d)
            else
                CookingHUD.SetArrow(false, 0.5, 0.5, 0.0, false, "", 0.0)
            end
        else
            CookingHUD.SetArrow(false, 0.5, 0.5, 0.0, false, "", 0.0)
        end
        CookingHUD.Update(dt)
    elseif wasHoldingHud_ and not opts.bbqHudShown then
        -- 刚离开洗碗区时清掉残留节奏条，把 CookingHUD 干净交回 FriedRice
        CookingHUD.SetGauge(false, 0.0, ZONE_HALF, "")
    end
    wasHoldingHud_ = wantsHud_ and not opts.bbqHudShown
end

-- ===== 对外接口 =====

--- 绑定查询桌面待收脏盘数量的回调（由 HouseScene 注入 KitchenDelivery.GetDirtyTrayCount）
---@param fn (fun(): integer)|nil
function Dishwash.SetTableDirtyCountProvider(fn)
    getTableDirtyCountFn_ = fn
end

--- 将 1 只已弄脏的餐盘直接送回后厨脏盘暂存区（供订单异常取消/打烊重置防丢盘守恒兜底）
---@return boolean
function Dishwash.AddDirtyPlateToSink()
    if dirtyCount_ < MAX_STACK then
        dirtyCount_ = dirtyCount_ + 1
        RefreshAllStacks()
        print(string.format("[Dishwash] 回收 1 只脏餐盘至后厨暂存区（待洗 %d/%d）", dirtyCount_, MAX_STACK))
        return true
    elseif returnCount_ < MAX_STACK then
        returnCount_ = returnCount_ + 1
        RefreshAllStacks()
        print(string.format("[Dishwash] 水槽暂存区已满，1 只脏餐盘转放门口回收台（%d/%d）", returnCount_, MAX_STACK))
        return true
    end
    return false
end

--- 返回全店脏盘分布汇总（供缺盘提示精确告诉玩家去哪收/洗盘子）
---@return { tableDirty: integer, returnDirty: integer, carryDirty: integer, sinkDirty: integer, washing: integer }
function Dishwash.GetDirtySummary()
    local tableDirty = (getTableDirtyCountFn_ ~= nil) and getTableDirtyCountFn_() or 0
    local washing = (step_ == "soaking" or step_ == "scrubbing" or step_ == "scrubAnim"
        or step_ == "readyRinse" or step_ == "rinsing") and 1 or 0
    return {
        tableDirty = tableDirty,
        returnDirty = returnCount_,
        carryDirty = carryCount_,
        sinkDirty = dirtyCount_,
        washing = washing,
    }
end

--- 顾客在门口「餐盘回收台」放下一只吃完的脏餐盘（由 FrontBBQ 回调调用）
function Dishwash.AddReturnedTray()
    if returnCount_ < MAX_STACK then
        returnCount_ = returnCount_ + 1
        RefreshAllStacks()
        print(string.format("[Dishwash] 顾客归还餐盘至门口回收台（当前 %d/%d）", returnCount_, MAX_STACK))
    end
end

--- 门口回收台当前有多少只脏盘（供标签显示或外部查询）
---@return integer
function Dishwash.GetReturnedCount()
    return returnCount_
end

--- 玩家双手是否还能继续多收一只桌面脏盘（最多同时叠端 4 只）
---@return boolean
function Dishwash.CanCarryMore()
    return carryCount_ < MAX_STACK
end

--- 玩家亲手从顾客餐桌/吧台收起 1 只吃完的脏餐盘，直接叠到第一人称手里的脏盘摞上端去后厨洗碗
---@return boolean
function Dishwash.AddCarriedPlate()
    if carryCount_ >= MAX_STACK then
        return false
    end
    carryCount_ = carryCount_ + 1
    RefreshAllStacks()
    PlayScrub(1.35, 0.45)
    print(string.format("[Dishwash] 玩家从餐桌收起脏餐盘（手持 %d/%d，端进后厨水槽清洗）", carryCount_, MAX_STACK))
    return true
end

--- 玩家是否正端着一摞脏盘
---@return boolean
function Dishwash.IsCarrying()
    return carryCount_ > 0
end

--- 当玩家手端脏盘却在吧台/岛台需要立刻腾手端热菜或烤串盘时，将手里脏盘安全暂放到门口回收台或水槽脏盘台（100% 盘数守恒，绝不丢盘不卡死！）
---@param preferSink? boolean 后厨岛台端菜时优先放水槽脏盘台，前台吧台端烤串时优先放门口回收台
---@return integer moved 实际暂放的脏盘数
---@return string destName 暂放去向名称
function Dishwash.StashCarriedToSinkOrReturn(preferSink)
    if carryCount_ <= 0 then
        return 0, ""
    end
    local totalMoved = 0
    local toSink = 0
    local toReturn = 0
    if preferSink then
        local spaceSink = math.max(0, MAX_STACK - dirtyCount_)
        toSink = math.min(carryCount_, spaceSink)
        dirtyCount_ = dirtyCount_ + toSink
        carryCount_ = carryCount_ - toSink
        local spaceRet = math.max(0, MAX_STACK - returnCount_)
        toReturn = math.min(carryCount_, spaceRet)
        returnCount_ = returnCount_ + toReturn
        carryCount_ = carryCount_ - toReturn
    else
        local spaceRet = math.max(0, MAX_STACK - returnCount_)
        toReturn = math.min(carryCount_, spaceRet)
        returnCount_ = returnCount_ + toReturn
        carryCount_ = carryCount_ - toReturn
        local spaceSink = math.max(0, MAX_STACK - dirtyCount_)
        toSink = math.min(carryCount_, spaceSink)
        dirtyCount_ = dirtyCount_ + toSink
        carryCount_ = carryCount_ - toSink
    end
    -- 极端情况两处暂存架都满 4/4 时兜底并入水槽脏盘计数，确保全店 6 只盘绝不丢失
    if carryCount_ > 0 then
        dirtyCount_ = dirtyCount_ + carryCount_
        toSink = toSink + carryCount_
        carryCount_ = 0
    end
    totalMoved = toSink + toReturn
    RefreshAllStacks()
    local dest = (toSink > 0 and toReturn == 0) and "后厨水槽旁"
        or ((toReturn > 0 and toSink == 0) and "门口回收台" or "回收台与水槽")
    print(string.format("[Dishwash] 玩家腾手端餐：自动将 %d 只手持脏盘暂放至%s（水槽=%d 回收台=%d）",
        totalMoved, dest, dirtyCount_, returnCount_))
    return totalMoved, dest
end

--- 洗碗玩法当前是否需要占用后厨 CookingHUD（供 HouseScene 协调 FriedRice 避让）
---@return boolean
function Dishwash.WantsCookingHUD()
    return wantsHud_
end

--- 员工洗碗工专用 1：从门口餐盘回收台抱走 1 只脏餐盘（严格守恒）
---@return boolean ok
function Dishwash.TakeOneReturnPlateForStaff()
    if returnCount_ <= 0 then
        return false
    end
    returnCount_ = returnCount_ - 1
    RefreshAllStacks()
    return true
end

--- 员工洗碗工专用 2：在后厨水槽自动洗净 1 只脏盘并直接上架沥水架（顺便收进消毒柜恢复全店净盘，100% 守恒！）
---@param bonusTip? integer 员工等级额外洗盘奖励
---@return boolean ok
---@return integer cleanCount
function Dishwash.WashOnePlateByStaff(bonusTip)
    if dirtyCount_ <= 0 then
        return false, PlateStock.GetCleanCount()
    end
    dirtyCount_ = dirtyCount_ - 1
    PlateStock.OnPlateWashed()
    -- 员工洗完直接擦干入消毒柜，保证前台烤串与后厨炒菜即时可用净盘！
    PlateStock.StoreRackToCabinet()
    cleanCount_ = PlateStock.GetRackCount()
    totalWashed_ = totalWashed_ + 1
    local tip = math.max(0, math.floor(bonusTip or 0))
    if tip > 0 then
        ShopEconomy.AddCoins(tip, false)
        totalCoins_ = totalCoins_ + tip
    end
    RefreshAllStacks()
    PlayRinse(1.08, 0.45)
    print(string.format("[Dishwash] 员工洗净并入柜 1 只餐盘（可用净盘 %d/%d，水槽余待洗 %d）",
        PlateStock.GetCleanCount(), PlateStock.GetTotal(), dirtyCount_))
    return true, PlateStock.GetCleanCount()
end

--- 员工洗碗工专用 3：若沥水架上有玩家刚洗好未入柜的干净盘，顺手整理收进消毒柜
---@return integer stored
function Dishwash.StoreRackByStaff()
    if cleanCount_ <= 0 then
        return 0
    end
    local stored = PlateStock.StoreRackToCabinet()
    cleanCount_ = PlateStock.GetRackCount()
    RefreshAllStacks()
    return stored
end

--- 供按键或自动化验证调用（与右下角水蓝按钮等价）
---@return boolean
function Dishwash.Press()
    return Press(false)
end

---@return table
function Dishwash.GetState()
    return {
        step = step_,
        returnCount = returnCount_,
        carryCount = carryCount_,
        dirtyCount = dirtyCount_,
        cleanCount = cleanCount_,
        scrubDone = scrubDone_,
        perfectScrub = perfectScrub_,
        totalWashed = totalWashed_,
        totalCoins = totalCoins_,
        action = action_,
        label = actionLabel_,
        wantsHud = wantsHud_,
    }
end

---@param dt number
---@param px number
---@param pz number
---@param opts? { bbqActive: boolean, bbqHudShown: boolean, riceBusy: boolean, paused?: boolean }
function Dishwash.Update(dt, px, pz, opts)
    lastPx_, lastPz_ = px, pz
    if root_ == nil then
        return
    end
    opts = opts or { bbqActive = false, bbqHudShown = false, riceBusy = false }
    if opts.paused then
        wantsHud_ = false
        if button_ ~= nil then
            button_:setEnabled(false)
            button_:setVisible(false)
        end
        if waypointNode_ ~= nil then
            waypointNode_:SetDeepEnabled(false)
        end
        return
    end

    UpdateAnimations(dt)

    -- 节奏条指针：仅在刷洗阶段且站在洗碗池前才推进
    if step_ == "scrubbing" and InSinkZone(px, pz) then
        gaugeT_ = gaugeT_ + dt
    end

    local act, label, enabled = Evaluate(px, pz, opts.riceBusy)
    action_ = act
    actionLabel_ = label
    actionEnabled_ = enabled

    -- 何时占用后厨 CookingHUD：不在前台营业 HUD 接管态、不在炒饭态，且处于洗碗交互/端盘/洗碗区/回收台
    wantsHud_ = (not opts.bbqHudShown) and (not opts.riceBusy) and (
        step_ ~= "idle"
        or carryCount_ > 0
        or InSinkZone(px, pz)
        or (InSterilizerZone(px, pz) and cleanCount_ > 0)
        or (InReturnZone(px, pz) and returnCount_ > 0)
    )

    -- 右下角水蓝按钮：只要洗碗有有效提示且不在吧内营业按钮区即显示（零冲突）
    if button_ ~= nil then
        if act ~= nil then
            button_.label = label or "洗盘"
            button_.softDisabled = not enabled
            button_:setEnabled(true)
            button_:setVisible(true)
        else
            button_:setEnabled(false)
            button_:setVisible(false)
        end
    end

    UpdateFocus(dt)
    UpdateVisualGuides(dt, px, pz, opts)
end

---@param scene Scene
function Dishwash.Build(scene)
    CreateMaterials()
    PrepareSharedGeometries()
    Player.OnFocusCleared(function()
        focusOwned_ = false
        focusApplied_ = false
        focusHoldT_ = 0.0
    end)

    root_ = scene:CreateChild("DishwashDynamics")

    -- 四组可复用 3D 餐盘节点池
    returnPlates_ = {}
    dirtyPlates_ = {}
    cleanPlates_ = {}
    handPlates_ = {}

    for i = 1, MAX_STACK do
        returnPlates_[i] = CreatePlateUnit(root_, "ReturnPlate" .. i)
        dirtyPlates_[i] = CreatePlateUnit(root_, "DirtyPlate" .. i)
    end
    for i = 1, RACK_SLOTS do
        cleanPlates_[i] = CreatePlateUnit(root_, "CleanPlate" .. i)
    end
    activePlate_ = CreatePlateUnit(root_, "ActiveWashPlate")
    activePlate_.node:SetDeepEnabled(false)

    -- 第一人称手持脏盘挂到相机节点下
    local cam = Player.GetCameraNode()
    if cam ~= nil then
        handRoot_ = cam:CreateChild("DishwashHandStack")
        handRoot_.position = Vector3(0.20, -0.35, 0.56)
        handRoot_.rotation = Quaternion(-12.0, Vector3.RIGHT)
        for i = 1, MAX_STACK do
            handPlates_[i] = CreatePlateUnit(handRoot_, "HandDirtyPlate" .. i)
        end
        handRoot_:SetDeepEnabled(false)
    end

    BuildSinkDynamics(root_)
    BuildAudio(root_)

    button_ = VirtualControls.CreateButton({
        position = Vector2(-235, -240),
        alignment = { HA_RIGHT, VA_BOTTOM },
        radius = 104,
        label = "洗盘",
        keyBinding = { key = KEY_E, label = "E" },
        keyBindings = { "SPACE" },
        alwaysShow = true,
        visible = false,
        enabled = false,
        color = { 96, 222, 240 },
        pressedColor = { 170, 245, 255 },
        opacity = 0.94,
        activeOpacity = 1.0,
        on_press = function()
            Press(false)
        end,
    })
    StyleWashButton(button_)

    returnCount_ = 0
    carryCount_ = 0
    dirtyCount_ = INITIAL_DIRTY
    cleanCount_ = PlateStock.GetRackCount()
    totalWashed_ = 0
    totalCoins_ = 0
    step_ = "idle"
    if not plateStockBound_ then
        plateStockBound_ = true
        PlateStock.OnChange(function(_, _, onRack)
            if step_ ~= "storing" and cleanCount_ ~= onRack then
                cleanCount_ = onRack
                RefreshAllStacks()
            end
        end)
    end
    RefreshAllStacks()

    print(string.format("[Dishwash] 后厨 L 型洗碗区交互已就绪：预摆 %d 只油盘 · 可用净盘 %d/%d · 双槽浸泡/刷洗/高压喷淋 · 8 槽沥水架 · 消毒柜收纳 · 有限餐盘全店闭环",
        dirtyCount_, PlateStock.GetCleanCount(), PlateStock.GetTotal()))
end

return Dishwash
