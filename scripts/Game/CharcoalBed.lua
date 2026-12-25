-- 3D 真实燃烧木炭床（商用水排炭烤炉 + 后工作台点炭桶）
-- 3 种高精度 3D 木炭模型（果木裂块 / 备长炭 / 六角中空机制炭）混搭两层交错堆叠，
-- 配合 CharcoalEmber.shader 做 GPU Instancing 逐块独立炽红裂纹、顶部白灰与热风呼吸脉动，
-- 再叠加 18 颗从炭缝缓缓飘升的细小火星。
local CharcoalBed = {}

-- 3 种高精度 3D 烧烤木炭模型 ID
local CHARCOAL_IDS = {
    "0ac60bd8e49340038f8970587aad49bf", -- 1. 天然树皮开裂果木炭段
    "81a32d57c6184220a3ec2a63a7a60fb2", -- 2. 多棱备长炭裂块
    "421de55a31664413a68ae41921b45e25", -- 3. 六角中空烧烤机制炭条
}

-- 与 HouseScene 对齐的炭槽与点炭桶精确几何坐标
local GRILL_X = 0.0
local GRILL_Z = -7.50          -- TIER_Z
local BED_BOTTOM_Y = 1.260     -- 炭槽底板顶面（FLOOR_Y 0.57 + 0.62 + 0.07）
local BED_TOP_Y = 1.346        -- 炭堆最高顶面（稳稳低于烤网底面 1.364，绝不穿烤网）
local SLOT_HALF_X = 1.37       -- 炭槽有效半长（炉内净半长 1.44）
local SLOT_HALF_Z = 0.108      -- 炭槽有效半宽（炉内净半宽 0.14）

local BUCKET_X = 2.05
local BUCKET_Z = -9.46         -- BACKCOUNTER_Z
local BUCKET_TOP_Y = 1.86      -- 点炭桶桶口（FLOOR_Y 0.57 + 0.95 + 0.34）

---@class CharcoalArchetype
---@field model Model
---@field mat Material
---@field bucketMat Material
---@field baseRot Quaternion
---@field flatSize Vector3
---@field center Vector3

---@class EmberSpark
---@field node Node
---@field bx number
---@field bz number
---@field phase number
---@field speed number
---@field rise number
---@field driftX number
---@field driftZ number
---@field baseSize number

---@type Node|nil
local root_
---@type EmberSpark[]
local sparks_ = {}
local sparkTime_ = 0.0

--- 确定性伪随机（固定种子，场景排布稳定可复现，不干扰全局 math.random）
local rng_ = 20261225
---@return number
local function Rand()
    rng_ = rng_ * 48271 % 2147483647
    return rng_ / 2147483647
end

---@param albedoPath string
---@param normalPath string|nil
---@param bottomY number
---@param topY number
---@param intensity number
---@param ashAmount number
---@return Material
local function CreateEmberMaterial(albedoPath, normalPath, bottomY, topY, intensity, ashAmount)
    local m = Material:new()
    if not m:SetSurfaceShader("Shaders/BLGL/CharcoalEmber.shader") then
        -- 兜底材质
        m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
        m:SetTexture(TU_DIFFUSE, cache:GetResource("Texture2D", albedoPath))
        m:SetShaderParameter("MatDiffColor", Variant(Color(0.35, 0.32, 0.30, 1.0)))
        m:SetShaderParameter("MatEmissiveColor", Variant(Color(1.4, 0.28, 0.04, 1.0)))
        m:SetShaderParameter("Roughness", Variant(0.82))
        return m
    end
    local diffTex = cache:GetResource("Texture2D", albedoPath)
    if diffTex ~= nil then
        m:SetSurfaceTexture("albedo_map", diffTex)
        m:SetShaderParameter("srgb_decode", Variant(diffTex:GetSRGB() and 0.0 or 1.0))
    end
    local normTex = (normalPath ~= nil) and cache:GetResource("Texture2D", normalPath) or nil
    if normTex ~= nil then
        m:SetSurfaceTexture("normal_map", normTex)
        m:SetShaderParameter("use_normal_map", Variant(1.0))
    else
        m:SetShaderParameter("use_normal_map", Variant(0.0))
    end
    m:SetShaderParameter("bed_bottom_y", Variant(bottomY))
    m:SetShaderParameter("bed_top_y", Variant(topY))
    m:SetShaderParameter("ember_intensity", Variant(intensity))
    m:SetShaderParameter("ash_amount", Variant(ashAmount))
    return m
end

--- 加载 3 种 3D 木炭原型，并根据各自真实包围盒自动算出水平放平旋转
---@return CharcoalArchetype[]
local function LoadArchetypes()
    ---@type CharcoalArchetype[]
    local list = {}
    for i, id in ipairs(CHARCOAL_IDS) do
        local mdlPath = "model/" .. id .. "/Meshes/" .. id .. ".mdl"
        local mdl = cache:GetResource("Model", mdlPath) --[[@as Model|nil]]
        if mdl ~= nil then
            local bb = mdl.boundingBox
            local sx = math.max(0.01, bb.max.x - bb.min.x)
            local sy = math.max(0.01, bb.max.y - bb.min.y)
            local sz = math.max(0.01, bb.max.z - bb.min.z)
            local cx = (bb.min.x + bb.max.x) * 0.5
            local cy = (bb.min.y + bb.max.y) * 0.5
            local cz = (bb.min.z + bb.max.z) * 0.5

            -- 最长轴若是 Y，自动绕 Z 转 90° 横躺下来，确保铺在炭槽里绝不竖戳烤网
            local baseRot = Quaternion.IDENTITY
            local flatSize = Vector3(sx, sy, sz)
            if sy > sx and sy > sz then
                baseRot = Quaternion(90.0, Vector3.FORWARD)
                flatSize = Vector3(sy, sx, sz)
            end

            local diffPath = "model/" .. id .. "/Textures/" .. id .. "_00_D.jpg"
            local normPath = "model/" .. id .. "/Textures/" .. id .. "_00_N.png"
            local mat = CreateEmberMaterial(diffPath, normPath, BED_BOTTOM_Y, BED_TOP_Y, 2.55, 0.42)
            local bucketMat = CreateEmberMaterial(diffPath, normPath, BUCKET_TOP_Y - 0.16, BUCKET_TOP_Y + 0.05, 1.55, 0.35)
            list[#list + 1] = {
                model = mdl,
                mat = mat,
                bucketMat = bucketMat,
                baseRot = baseRot,
                flatSize = flatSize,
                center = Vector3(cx, cy, cz),
            }
            print(string.format("[CharcoalBed] 加载 3D 木炭 #%d (%s): raw=(%.2f, %.2f, %.2f) flat=(%.2f, %.2f, %.2f)",
                i, id, sx, sy, sz, flatSize.x, flatSize.y, flatSize.z))
        end
    end
    return list
end

--- 在指定位置放置一块真实比例的 3D 木炭（共享模型与材质，自动 GPU Instancing）
---@param parent Node
---@param arch CharcoalArchetype
---@param x number
---@param y number
---@param z number
---@param targetLen number 目标水平长度（米）
---@param maxThick number 最大允许厚度（米），防穿烤网
---@param yawDeg number
---@param pitchDeg number
---@param rollDeg number
---@param useBucketMat boolean
local function PlacePiece(parent, arch, x, y, z, targetLen, maxThick, yawDeg, pitchDeg, rollDeg, useBucketMat)
    local flat = arch.flatSize
    local horizMax = math.max(flat.x, flat.z)
    local sc = targetLen / math.max(0.05, horizMax)
    -- 限制竖向厚度，避免个别大块木炭顶穿烤网
    local thickY = flat.y * sc
    if thickY > maxThick then
        sc = maxThick / math.max(0.05, flat.y)
    end
    -- 微调长宽微差让每块炭更像天然手工劈裂的果木炭
    local scX = sc * (0.90 + Rand() * 0.24)
    local scY = sc * (0.86 + Rand() * 0.22)
    local scZ = sc * (0.90 + Rand() * 0.24)

    local node = parent:CreateChild("Coal")
    node.position = Vector3(x, y, z)
    node.rotation = Quaternion(yawDeg, Vector3.UP)
        * Quaternion(pitchDeg, Vector3.RIGHT)
        * Quaternion(rollDeg, Vector3.FORWARD)
        * arch.baseRot
    node.scale = Vector3(scX, scY, scZ)

    local sm = node:CreateComponent("StaticModel")
    sm.model = arch.model
    sm.material = useBucketMat and arch.bucketMat or arch.mat
    sm.castShadows = false
end

--- 搭建炭槽底层的炽红余烬底床 + 两层交错 3D 木炭块 + 点炭桶内木炭 + 飘升细火星
---@param scene Scene
function CharcoalBed.Build(scene)
    rng_ = 20261225
    sparks_ = {}
    sparkTime_ = 0.0

    root_ = scene:CreateChild("GrillCharcoal3D")

    -- 1. 炭槽深层余烬热灰底床（透过 3D 木炭缝隙透出深层橘红炭火，避免露光铁皮底）
    local underMat = CreateEmberMaterial("image/tex_grill_bed.jpg", nil,
        BED_BOTTOM_Y - 0.02, BED_TOP_Y, 1.95, 0.25)
    local underNode = root_:CreateChild("EmberUnderbed")
    underNode.position = Vector3(GRILL_X, BED_BOTTOM_Y + 0.004, GRILL_Z)
    local underSm = underNode:CreateComponent("StaticModel")
    underSm.model = PlaneGeometry(2.90, 0.265):ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):ToModel()
    underSm.material = underMat
    underSm.castShadows = false

    local archetypes = LoadArchetypes()
    local archCount = #archetypes
    if archCount == 0 then
        print("[CharcoalBed] 警告：未找到 3D 木炭模型，保留底床")
        return
    end

    local totalPieces = 0

    -- 2. 底层铺底炭（前后两排 × 26 列 = 52 块，密实铺满整个 2.76m 炭槽）
    local colsBottom = 26
    local spanX = SLOT_HALF_X * 2.0
    for row = 0, 1 do
        local baseZ = GRILL_Z + ((row == 0) and -0.058 or 0.058)
        for col = 0, colsBottom - 1 do
            local t = (col + 0.5) / colsBottom
            local px = GRILL_X - SLOT_HALF_X + t * spanX + (Rand() - 0.5) * 0.032
            local pz = baseZ + (Rand() - 0.5) * 0.036
            local py = BED_BOTTOM_Y + 0.022 + Rand() * 0.014
            local arch = archetypes[(col + row * 2 + math.floor(Rand() * archCount)) % archCount + 1]
            if arch ~= nil then
                local len = 0.105 + Rand() * 0.042
                local yaw = Rand() * 360.0
                local pitch = (Rand() - 0.5) * 14.0
                local roll = Rand() * 360.0
                PlacePiece(root_, arch, px, py, pz, len, 0.048, yaw, pitch, roll, false)
                totalPieces = totalPieces + 1
            end
        end
    end

    -- 3. 上层立体搭桥炭（38 块，错落斜搭在底层缝隙上，留出通气红缝，最高点不穿烤网）
    local colsTop = 38
    for i = 0, colsTop - 1 do
        local t = (i + 0.5) / colsTop
        local px = GRILL_X - SLOT_HALF_X + 0.03 + t * (spanX - 0.06) + (Rand() - 0.5) * 0.045
        local pz = GRILL_Z + (Rand() - 0.5) * (SLOT_HALF_Z * 1.65)
        local py = BED_BOTTOM_Y + 0.048 + Rand() * 0.015
        local arch = archetypes[(i * 2 + math.floor(Rand() * archCount)) % archCount + 1]
        if arch ~= nil then
            local len = 0.095 + Rand() * 0.048
            -- 上层炭以略微斜横角度交错搭放，立体轮廓极像真实炭烤炉
            local yaw = ((i % 2 == 0) and 25.0 or 125.0) + (Rand() - 0.5) * 65.0
            local pitch = (Rand() - 0.5) * 18.0
            local roll = Rand() * 360.0
            PlacePiece(root_, arch, px, py, pz, len, 0.046, yaw, pitch, roll, false)
            totalPieces = totalPieces + 1
        end
    end

    -- 4. 后部工作台点炭桶里也装满 7 块闷烧中的 3D 木炭（探出桶口，细节拉满）
    for i = 1, 7 do
        local a = (i / 7.0) * math.pi * 2.0 + Rand() * 0.5
        local r = (i == 1) and 0.0 or (0.042 + Rand() * 0.048)
        local px = BUCKET_X + math.cos(a) * r
        local pz = BUCKET_Z + math.sin(a) * r
        local py = BUCKET_TOP_Y - 0.025 + Rand() * 0.030
        local arch = archetypes[(i % archCount) + 1]
        if arch ~= nil then
            PlacePiece(root_, arch, px, py, pz, 0.11 + Rand() * 0.035, 0.052,
                Rand() * 360.0, 28.0 + Rand() * 35.0, Rand() * 360.0, true)
            totalPieces = totalPieces + 1
        end
    end

    -- 5. 从炭缝缓缓飘升的 18 颗细小火星（柔和点缀烟火气）
    local sparkMat = Material:new()
    sparkMat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    sparkMat:SetShaderParameter("MatDiffColor", Variant(Color(1.0, 0.55, 0.12, 1.0)))
    sparkMat:SetShaderParameter("MatEmissiveColor", Variant(Color(5.5, 2.0, 0.35, 1.0)))
    sparkMat:SetShaderParameter("Roughness", Variant(0.4))
    local sparkModel = SphereGeometry(1.0, 6, 5):ToModel()

    for i = 1, 18 do
        local sn = root_:CreateChild("EmberSpark" .. i)
        local ssm = sn:CreateComponent("StaticModel")
        ssm.model = sparkModel
        ssm.material = sparkMat
        ssm.castShadows = false
        sparks_[i] = {
            node = sn,
            bx = GRILL_X + (Rand() - 0.5) * 2.55,
            bz = GRILL_Z + (Rand() - 0.5) * 0.21,
            phase = Rand(),
            speed = 0.22 + Rand() * 0.20,
            rise = 0.20 + Rand() * 0.18,
            driftX = (Rand() - 0.5) * 0.07,
            driftZ = (Rand() - 0.5) * 0.05,
            baseSize = 0.0032 + Rand() * 0.0026,
        }
    end

    print(string.format("[CharcoalBed] 3D 燃烧木炭床已搭建：%d 块高精度 3D 木炭（3 种造型 GPU 实例化 + 动态炽红裂纹呼吸 Shader + 18 颗火星）",
        totalPieces))
end

--- 每帧推进从炭槽飘升的细微火星
---@param dt number
function CharcoalBed.Update(dt)
    if #sparks_ == 0 then
        return
    end
    sparkTime_ = sparkTime_ + dt
    for _, s in ipairs(sparks_) do
        local p = (sparkTime_ * s.speed + s.phase) % 1.0
        local sway = math.sin(sparkTime_ * 3.8 + s.phase * 12.0)
        local x = s.bx + s.driftX * p + 0.018 * sway
        local y = BED_TOP_Y - 0.01 + p * s.rise
        local z = s.bz + s.driftZ * p + 0.012 * math.cos(sparkTime_ * 3.1 + s.phase * 9.0)
        -- 刚离炭缝迅速亮起，上升到高处自然变细熄灭
        local life = math.sin(math.pi * p)
        local sc = s.baseSize * (0.2 + 0.9 * life)
        s.node.position = Vector3(x, y, z)
        s.node.scale = Vector3(sc, sc * 1.4, sc)
    end
end

return CharcoalBed
