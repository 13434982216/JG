-- Game/StaffModels.lua
-- 基于项目现有高精度二次元 3D 角色模型（5000+ 面 Tripo PBR 模型 + 漫画赛璐璐卡渲描边）的
-- 专属制服换装、贴身职业配饰与双节手臂 FK 动作驱动系统：
--   · 传菜员「小满」(#6 改制服)：酒红贝雷帽金徽 + 雪白衬衫 + 深酒红复古挂脖围裙 + 深藏青长裤 + 金名牌
--   · 洗碗工「阿强」(#4 改制服)：湖蓝白边工作帽 + 海盐白工装衫 + 深湖蓝防水围裙 + 亮明黄橡胶洗碗长手套
--   · 调酒师「小柚」(#5 改制服)：暗紫红挑染高马尾 + 雪白衬衫 + 3D 酒红蝴蝶领结 + 深紫黑金扣修身马甲 + 炭黑西裤
--   · 通过 StaffAnim.shader 精确驱动双节手臂 FK（屈肘 90° 双手稳托胡桃木热菜烤串托盘 / 桌前鞠躬递菜 /
--     左手托油盘右手海绵泡沫刷洗 / 双手高举不锈钢雪克杯花式摇酒），道具位置由与 Shader 逐行一致的 FK 数学解实时锁定掌心！
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local StaffModels = {}

local OUTLINE_THICKNESS = 0.0044
local OUTLINE_COLOR = Color(0.10, 0.07, 0.17, 0.90)
local OUTLINE_ZBIAS = 0.028
local HIP_Y = -0.02

---@class StaffModelSpec
---@field modelId string
---@field roleNum number
---@field height number
---@field shY number
---@field shZ number
---@field elbY number
---@field handY number
---@field armDrop number

---@type table<string, StaffModelSpec>
local SPECS = {
    runner = {
        modelId = "9d8d882a572147628d28071761a45d5b", -- #6 贝雷帽女生
        roleNum = 1.0,
        height  = 1.60,
        shY     = 0.225,
        shZ     = 0.088,
        elbY    = 0.075,
        handY   = -0.062,
        armDrop = 0.36,
    },
    busser = {
        modelId = "ef3e71d4766b4300b99b5f010d893c19", -- #4 阳光运动少年
        roleNum = 2.0,
        height  = 1.76,
        shY     = 0.270,
        shZ     = 0.105,
        elbY    = 0.105,
        handY   = -0.062,
        armDrop = 0.38,
    },
    bartender = {
        modelId = "e2a951956997421190d22cfc3e00e828", -- #5 酷飒高马尾女生
        roleNum = 3.0,
        height  = 1.68,
        shY     = 0.255,
        shZ     = 0.082,
        elbY    = 0.100,
        handY   = -0.052,
        armDrop = 0.34,
    },
}

---@class StaffRig
---@field id "runner"|"busser"|"bartender"
---@field spec StaffModelSpec
---@field root Node
---@field modelPivot Node
---@field bodyNode Node
---@field upperAccPivot Node
---@field mat Material|nil
---@field normScale number
---@field footOff number
---@field height number
---@field trayAnchor Node
---@field trayFood Node
---@field trayDirty Node
---@field trayDrink Node
---@field washPlateAnchor Node
---@field washPlateNode Node
---@field washFoamNode Node
---@field washSpongeAnchor Node
---@field washSpongeNode Node
---@field shakerAnchor Node
---@field shakerNode Node
---@field poseBlend { carry: number, bow: number, wash: number, shake: number }

---@type table<string, Material>
local propMats_ = {}

---@param name string
---@param color Color
---@param rough number
---@param metal? number
---@param emissive? Color
---@param transparent? boolean
---@return Material
local function PropMat(name, color, rough, metal, emissive, transparent)
    if propMats_[name] ~= nil then
        return propMats_[name]
    end
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", transparent
        and "Techniques/PBR/PBRNoTextureAlpha.xml" or "Techniques/PBR/PBRNoTexture.xml"))
    m:SetShaderParameter("MatDiffColor", Variant(color))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.28, 0.28, 0.28, 16.0)))
    m:SetShaderParameter("Roughness", Variant(rough))
    m:SetShaderParameter("Metallic", Variant(metal or 0.0))
    if emissive ~= nil then
        m:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    propMats_[name] = m
    return m
end

local function EnsurePropMaterials()
    PropMat("goldBtn",    Color(0.98, 0.80, 0.28, 1.0), 0.20, 0.88, Color(0.08, 0.05, 0.01, 1.0))
    PropMat("tieWine",    Color(0.76, 0.10, 0.20, 1.0), 0.42, 0.00, Color(0.05, 0.01, 0.01, 1.0))
    PropMat("badgeWhite", Color(0.97, 0.95, 0.90, 1.0), 0.45, 0.00, Color(0.04, 0.04, 0.03, 1.0))
    PropMat("propWood",   Color(0.50, 0.30, 0.16, 1.0), 0.42, 0.05)
    PropMat("propPad",    Color(0.22, 0.16, 0.13, 1.0), 0.72, 0.00)
    PropMat("propPorc",   Color(0.98, 0.97, 0.93, 1.0), 0.18, 0.04)
    PropMat("propMeat",   Color(0.76, 0.24, 0.11, 1.0), 0.36, 0.00)
    PropMat("propStick",  Color(0.84, 0.70, 0.44, 1.0), 0.65, 0.00)
    PropMat("propGold",   Color(0.94, 0.62, 0.18, 1.0), 0.34, 0.00)
    PropMat("propGreen",  Color(0.22, 0.68, 0.26, 1.0), 0.48, 0.00)
    PropMat("propDirty",  Color(0.52, 0.25, 0.10, 0.90), 0.38, 0.00, nil, true)
    PropMat("propSponge", Color(0.99, 0.85, 0.18, 1.0), 0.75, 0.00)
    PropMat("propFoam",   Color(0.94, 0.98, 1.00, 0.84), 0.22, 0.00, Color(0.10, 0.12, 0.15, 1.0), true)
    PropMat("propSteel",  Color(0.88, 0.92, 0.96, 1.0), 0.14, 0.90, Color(0.05, 0.05, 0.06, 1.0))
    PropMat("propGlass",  Color(0.90, 0.96, 1.00, 0.48), 0.08, 0.05, nil, true)
    PropMat("propBeer",   Color(0.96, 0.68, 0.15, 0.92), 0.14, 0.02, nil, true)
    PropMat("propWine",   Color(0.54, 0.06, 0.14, 0.94), 0.12, 0.02, nil, true)
end

---@param deg number
---@return Quaternion
local function QX(deg) return Quaternion(deg, Vector3.RIGHT) end
---@param deg number
---@return Quaternion
local function QY(deg) return Quaternion(deg, Vector3.UP) end
---@param deg number
---@return Quaternion
local function QZ(deg) return Quaternion(deg, Vector3.FORWARD) end

---@param a number
---@param b number
---@param t number
---@return number
local function Lerp(a, b, t)
    return a + (b - a) * t
end

---@param node Node
---@param pb PropBuilder
local function AttachOutlinedProp(node, pb)
    PropBuilder.Attach(node, pb:Build(), propMats_)
    local function setOL(n)
        local sm = n:GetComponent("StaticModel") --[[@as StaticModel|nil]]
        if sm ~= nil then
            sm:SetOutlineEnabled(true)
            sm:SetOutlineThickness(0.0045)
            sm:SetOutlineColor(OUTLINE_COLOR)
        end
    end
    setOL(node)
    local cs = node:GetChildren()
    if cs ~= nil then
        for i = 1, #cs do
            setOL(cs[i])
        end
    end
end

--- 创建专属 StaffAnim.shader 材质实例（保留原模型高清贴图 + 制服换装 + 双节手臂动画 + 漫画描边）
---@param spec StaffModelSpec
---@return Material|nil
local function CreateStaffMaterial(spec)
    local texPath = "model/" .. spec.modelId .. "/Textures/" .. spec.modelId .. "_00_D.jpg"
    local tex = cache:GetResource("Texture2D", texPath)
    local m = Material:new()
    if not m:SetSurfaceShader("Shaders/BLGL/StaffAnim.shader") then
        print("[StaffModels] 警告：StaffAnim.shader 加载失败，回退基础贴图材质")
        m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
        if tex ~= nil then
            m:SetTexture(TU_DIFFUSE, tex)
        end
        m:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
        m:SetShaderParameter("Roughness", Variant(0.82))
        return m
    end
    if tex ~= nil then
        m:SetSurfaceTexture("albedo_map", tex)
        m:SetShaderParameter("srgb_decode", Variant(tex:GetSRGB() and 0.0 or 1.0))
    else
        m:SetShaderParameter("srgb_decode", Variant(0.0))
    end
    m:SetShaderParameter("roughness_value", Variant(0.82))
    m:SetShaderParameter("staff_role", Variant(spec.roleNum))
    m:SetShaderParameter("arm_geom", Variant(Vector4(spec.shY, spec.shZ, spec.elbY, spec.armDrop)))
    m:SetShaderParameter("walk_phase", Variant(0.0))
    m:SetShaderParameter("walk_amount", Variant(0.0))
    m:SetShaderParameter("torso_bow", Variant(0.0))
    m:SetShaderParameter("left_arm_pose", Variant(Vector4(0, 0, 0, 0)))
    m:SetShaderParameter("right_arm_pose", Variant(Vector4(0, 0, 0, 0)))
    return m
end

--- 与 StaffAnim.shader 逐行完全一致的 FK 手掌坐标解算（输入模型局部坐标，返回变形后的模型局部 (x, y, z)）
---@param spec StaffModelSpec
---@param sideSign number +1=左(+Z), -1=右(-Z)
---@param shPitch number
---@param elbPitch number
---@param shAdd number
---@param foreIn number
---@param torsoBow number
---@return number x, number y, number z
local function EvalHandLocal(spec, sideSign, shPitch, elbPitch, shAdd, foreIn, torsoBow)
    local shY = spec.shY
    local shZ = spec.shZ
    local elbY = spec.elbY
    local px, py, pz = 0.0, spec.handY, sideSign * shZ

    -- Step 3a: 绕肘关节向前 (+X) 屈肘
    do
        local c, s = math.cos(elbPitch), math.sin(elbPitch)
        local dx, dy = px, py - elbY
        px = dx * c - dy * s
        py = dx * s + dy * c + elbY
        if math.abs(foreIn) > 1e-4 then
            local cf, sf = math.cos(foreIn), math.sin(foreIn)
            local dz = math.abs(pz) - shZ
            local newAbsZ = dz * cf - px * sf + shZ
            px = px * cf + dz * sf
            pz = sideSign * newAbsZ
        end
    end
    -- Step 3b: 绕肩关节 YZ 平面内收
    if math.abs(shAdd) > 1e-4 then
        local c, s = math.cos(shAdd), math.sin(shAdd)
        local dz = math.abs(pz) - shZ
        local dy = py - shY
        pz = sideSign * (dz * c + dy * s + shZ)
        py = -dz * s + dy * c + shY
    end
    -- Step 3c: 绕肩关节 XY 平面前抬
    if math.abs(shPitch) > 1e-4 then
        local c, s = math.cos(shPitch), math.sin(shPitch)
        local dx, dy = px, py - shY
        px = dx * c - dy * s
        py = dx * s + dy * c + shY
    end
    -- Step 4: 腰部前倾鞠躬
    if math.abs(torsoBow) > 1e-4 then
        local c, s = math.cos(torsoBow), math.sin(torsoBow)
        local dx, dy = px, py - HIP_Y
        px = dx * c + dy * s
        py = -dx * s + dy * c + HIP_Y
    end
    return px, py, pz
end

--- 在躯干贴身挂点添加精致 3D 店员标识小配饰（以模型局部坐标系建立，原点在腰部 HIP_Y）
---@param upperAccPivot Node
---@param id "runner"|"busser"|"bartender"
local function BuildUniformAccents(upperAccPivot, id)
    local b = PropBuilder.new()
    if id == "runner" then
        -- 传菜员「小满」：贝雷帽前侧金色小店徽 + 胸口金色名牌 + 背后精致深红围裙蝴蝶结
        b:Add("goldBtn", SphereGeometry(0.011, 10, 8):Scale(0.45, 1.0, 1.0):Translate(0.056, 0.445 - HIP_Y, -0.028))
        b:Add("goldBtn", ChamferBoxGeometry(0.006, 0.016, 0.036, 0.002):Translate(0.064, 0.165 - HIP_Y, -0.034))
        b:Add("badgeWhite", ChamferBoxGeometry(0.005, 0.011, 0.028, 0.001):Translate(0.066, 0.165 - HIP_Y, -0.034))
        for _, sz in ipairs({ -1, 1 }) do
            b:Add("tieWine", SphereGeometry(0.024, 10, 8):Scale(0.42, 0.72, 1.35)
                :ApplyQuaternion(QX(sz * 18)):Translate(-0.064, 0.020 - HIP_Y, sz * 0.026))
        end
    elseif id == "busser" then
        -- 洗碗工「阿强」：防水围裙胸口双金铆钉 + 精致工牌
        b:Add("goldBtn", SphereGeometry(0.007, 8, 6):Translate(0.072, 0.215 - HIP_Y,  0.055))
        b:Add("goldBtn", SphereGeometry(0.007, 8, 6):Translate(0.072, 0.215 - HIP_Y, -0.055))
        b:Add("goldBtn", ChamferBoxGeometry(0.006, 0.015, 0.034, 0.002):Translate(0.076, 0.175 - HIP_Y, -0.036))
    else
        -- 调酒师「小柚」：锁骨正下立体酒红丝绒蝴蝶领结（贴合白衬衣领口正中）+ 马甲门襟 4 颗亮金扣！
        for _, sz in ipairs({ -1, 1 }) do
            b:Add("tieWine", ConeGeometry(0.014, 0.026, 6):ApplyQuaternion(QX(sz * 90))
                :Translate(0.064, 0.242 - HIP_Y, sz * 0.014))
        end
        b:Add("tieWine", SphereGeometry(0.0085, 8, 6):Translate(0.067, 0.242 - HIP_Y, 0.0))
        for _, sy in ipairs({ 0.165, 0.115 }) do
            for _, sz in ipairs({ -0.026, 0.026 }) do
                b:Add("goldBtn", SphereGeometry(0.0062, 8, 6):Translate(0.076, sy - HIP_Y, sz))
            end
        end
    end
    AttachOutlinedProp(upperAccPivot, b)
end

--- 构建 3 套真实尺度丰盛 3D 手持托盘（正面朝 +X，宽度沿 Z 轴 ±0.19m 严丝合缝架在两只手掌上！）
---@param anchor Node
---@return Node foodNode, Node dirtyNode, Node drinkNode
local function BuildHandTrays(anchor)
    -- 1. 传菜胡桃木双把大托盘（Z 宽 0.38m，X 深 0.28m，底面在 y = 0 紧贴双掌心！）
    local foodNode = anchor:CreateChild("CarryFoodTray")
    local fb = PropBuilder.new()
    fb:Add("propWood", ChamferBoxGeometry(0.28, 0.016, 0.38, 0.005):Translate(0, 0.008, 0))
    fb:Add("propPad",  ChamferBoxGeometry(0.23, 0.004, 0.33, 0.002):Translate(0, 0.018, 0))
    for _, sz in ipairs({ -0.194, 0.194 }) do
        fb:Add("goldBtn", ChamferBoxGeometry(0.088, 0.014, 0.014, 0.003):Translate(0, 0.019, sz))
    end
    -- 招牌金黄炒饭瓷碗
    fb:Add("propPorc",  CylinderGeometry(0.092, 0.068, 0.036, 18):Translate(-0.016, 0.036, 0.068))
    fb:Add("propGold",  SphereGeometry(0.072, 12, 8):Scale(1.0, 0.48, 1.0):Translate(-0.016, 0.054, 0.068))
    fb:Add("propMeat",  SphereGeometry(0.020, 8, 6):Translate(0.005, 0.072, 0.085))
    fb:Add("propGreen", SphereGeometry(0.015, 8, 6):Translate(-0.012, 0.074, 0.054))
    -- 托盘前侧两串油亮立体炭烤羊肉串
    for _, sx in ipairs({ 0.058, 0.092 }) do
        fb:Add("propStick", CylinderGeometry(0.0035, 0.0035, 0.21, 6)
            :ApplyQuaternion(QX(90)):Translate(sx, 0.032, 0.02))
        for _, mz in ipairs({ -0.04, 0.01, 0.06 }) do
            fb:Add("propMeat", ChamferBoxGeometry(0.024, 0.020, 0.036, 0.006):Translate(sx, 0.034, mz))
        end
    end
    -- 右侧冰镇扎啤杯
    fb:Add("propGlass", CylinderGeometry(0.030, 0.026, 0.096, 12):Translate(-0.010, 0.066, -0.105))
    fb:Add("propBeer",  CylinderGeometry(0.025, 0.022, 0.072, 12):Translate(-0.010, 0.056, -0.105))
    AttachOutlinedProp(foodNode, fb)
    foodNode:SetDeepEnabled(false)

    -- 2. 油污脏餐盘摞
    local dirtyNode = anchor:CreateChild("CarryDirtyTray")
    local db = PropBuilder.new()
    db:Add("propWood", ChamferBoxGeometry(0.26, 0.016, 0.36, 0.004):Translate(0, 0.008, 0))
    for i = 0, 1 do
        local py = 0.024 + i * 0.026
        db:Add("propPorc",  CylinderGeometry(0.104, 0.076, 0.018, 18):Translate(0, py, 0.022))
        db:Add("propDirty", CylinderGeometry(0.056, 0.048, 0.005, 12):Translate(0.01, py + 0.010, 0.014))
    end
    db:Add("propGlass", CylinderGeometry(0.028, 0.024, 0.084, 12):Translate(-0.02, 0.056, -0.102))
    AttachOutlinedProp(dirtyNode, db)
    dirtyNode:SetDeepEnabled(false)

    -- 3. 调酒师精致圆形木托酒盘 + 精酿扎啤 + 宝石红酒杯
    local drinkNode = anchor:CreateChild("CarryDrinkTray")
    local kb = PropBuilder.new()
    kb:Add("propWood",  CylinderGeometry(0.160, 0.154, 0.016, 20):Translate(0, 0.008, 0))
    kb:Add("propGlass", CylinderGeometry(0.034, 0.028, 0.122, 14):Translate(0, 0.076, 0.042))
    kb:Add("propBeer",  CylinderGeometry(0.029, 0.024, 0.090, 14):Translate(0, 0.064, 0.042))
    kb:Add("propGlass", CylinderGeometry(0.030, 0.017, 0.068, 14):Translate(0.01, 0.108, -0.050))
    kb:Add("propWine",  CylinderGeometry(0.026, 0.015, 0.042, 14):Translate(0.01, 0.100, -0.050))
    kb:Add("propGlass", CylinderGeometry(0.005, 0.005, 0.064, 8):Translate(0.01, 0.048, -0.050))
    AttachOutlinedProp(drinkNode, kb)
    drinkNode:SetDeepEnabled(false)

    return foodNode, dirtyNode, drinkNode
end

--- 创建一位与原顾客同级 5000+ 面高精度二次元画质 + 专属换装 + 真实双节手臂动画的员工角色
---@param parent Node
---@param id "runner"|"busser"|"bartender"
---@return StaffRig
function StaffModels.Create(parent, id)
    EnsurePropMaterials()
    local spec = SPECS[id] or SPECS.runner
    local root = parent:CreateChild("StaffRig_" .. id)

    -- 旋转子枢轴：将原始模型正面 +X 映射为标准 +Z 前向，左臂 +Z 映射为 -X，右臂 -Z 映射为 +X
    local modelPivot = root:CreateChild("ModelPivot")
    modelPivot.rotation = QY(-90.0)

    local mdlPath = "model/" .. spec.modelId .. "/Meshes/" .. spec.modelId .. ".mdl"
    local mdl = cache:GetResource("Model", mdlPath) --[[@as Model|nil]]
    local rawH = 1.0
    local minY = -0.5
    if mdl ~= nil then
        local bb = mdl.boundingBox
        local h = bb.max.y - bb.min.y
        if h > 0.05 then
            rawH = h
            minY = bb.min.y
        end
    end
    local normScale = 1.0 / rawH
    local footOff = -minY / rawH
    local sc = spec.height * normScale

    local mat = CreateStaffMaterial(spec)
    local bodyNode = modelPivot:CreateChild("BodyMesh")
    bodyNode.position = Vector3(0, spec.height * footOff, 0)
    bodyNode.scale = Vector3(sc, sc, sc)
    local sm = bodyNode:CreateComponent("StaticModel")
    if mdl ~= nil then
        sm:SetModel(mdl)
    end
    if mat ~= nil then
        sm:SetMaterial(mat)
    end
    sm.castShadows = true
    sm:SetOutlineEnabled(true)
    sm:SetOutlineThickness(OUTLINE_THICKNESS)
    sm:SetOutlineColor(OUTLINE_COLOR)
    sm:SetOutlineZBias(OUTLINE_ZBIAS)

    -- 贴身职业小配饰枢轴（挂在腰部 HIP_Y 处，随 torso_bow 同步精确前倾！）
    local upperAccPivot = bodyNode:CreateChild("UpperAccPivot")
    upperAccPivot.position = Vector3(0, HIP_Y, 0)
    BuildUniformAccents(upperAccPivot, id)

    -- 真实尺度手持干活道具挂点（全部挂在 modelPivot 空间，实时跟随 EvalHandLocal 算出的真实双手掌心！）
    local trayAnchor = modelPivot:CreateChild("TrayAnchor")
    local trayFood, trayDirty, trayDrink = BuildHandTrays(trayAnchor)

    local washPlateAnchor = modelPivot:CreateChild("WashPlateAnchor")
    local washPlateNode = washPlateAnchor:CreateChild("WashPlateProp")
    do
        local wp = PropBuilder.new()
        wp:Add("propPorc",  CylinderGeometry(0.118, 0.088, 0.018, 18))
        wp:Add("propDirty", CylinderGeometry(0.056, 0.046, 0.004, 12):Translate(0, 0.011, 0))
        AttachOutlinedProp(washPlateNode, wp)
        washPlateNode:SetDeepEnabled(false)
    end
    local washFoamNode = washPlateNode:CreateChild("WashFoamProp")
    do
        local fm = PropBuilder.new()
        fm:Add("propFoam", SphereGeometry(0.022, 8, 6):Translate(-0.04, 0.024, 0.02))
        fm:Add("propFoam", SphereGeometry(0.016, 8, 6):Translate( 0.03, 0.027, -0.02))
        fm:Add("propFoam", SphereGeometry(0.013, 8, 6):Translate( 0.00, 0.030, 0.04))
        PropBuilder.Attach(washFoamNode, fm:Build(), propMats_)
        washFoamNode:SetDeepEnabled(false)
    end

    local washSpongeAnchor = modelPivot:CreateChild("WashSpongeAnchor")
    local washSpongeNode = washSpongeAnchor:CreateChild("WashSpongeProp")
    do
        local ws = PropBuilder.new()
        ws:Add("propSponge", ChamferBoxGeometry(0.092, 0.026, 0.070, 0.008))
        ws:Add("propGreen",  ChamferBoxGeometry(0.094, 0.012, 0.072, 0.004):Translate(0, -0.016, 0))
        AttachOutlinedProp(washSpongeNode, ws)
        washSpongeNode:SetDeepEnabled(false)
    end

    local shakerAnchor = modelPivot:CreateChild("ShakerAnchor")
    local shakerNode = shakerAnchor:CreateChild("ShakerProp")
    do
        local sk = PropBuilder.new()
        sk:Add("propSteel", CylinderGeometry(0.042, 0.031, 0.158, 16):Translate(0, 0.0, 0))
        sk:Add("propSteel", CylinderGeometry(0.027, 0.042, 0.048, 16):Translate(0, 0.102, 0))
        sk:Add("propSteel", CylinderGeometry(0.021, 0.025, 0.028, 14):Translate(0, 0.138, 0))
        AttachOutlinedProp(shakerNode, sk)
        shakerNode:SetDeepEnabled(false)
    end

    return {
        id = id,
        spec = spec,
        root = root,
        modelPivot = modelPivot,
        bodyNode = bodyNode,
        upperAccPivot = upperAccPivot,
        mat = mat,
        normScale = normScale,
        footOff = footOff,
        height = spec.height,
        trayAnchor = trayAnchor,
        trayFood = trayFood,
        trayDirty = trayDirty,
        trayDrink = trayDrink,
        washPlateAnchor = washPlateAnchor,
        washPlateNode = washPlateNode,
        washFoamNode = washFoamNode,
        washSpongeAnchor = washSpongeAnchor,
        washSpongeNode = washSpongeNode,
        shakerAnchor = shakerAnchor,
        shakerNode = shakerNode,
        poseBlend = { carry = 0.0, bow = 0.0, wash = 0.0, shake = 0.0 },
    }
end

--- 每帧驱动高精度 3D 员工的步态、双节手臂 FK 传菜/递菜/刷盘/摇酒动作与掌心精准道具挂点
---@param rig StaffRig
---@param opts { visible: boolean, x: number, y: number, z: number, yawDeg: number, walkPhase: number, walkAmt: number, mode: "idle"|"walk"|"carry"|"place"|"wash"|"shake", carryKind: "none"|"food"|"dirty"|"drink", clock: number, dt: number }
function StaffModels.UpdatePose(rig, opts)
    if rig == nil or rig.root == nil then
        return
    end
    if not opts.visible then
        rig.root:SetDeepEnabled(false)
        return
    end
    rig.root:SetEnabled(true)
    rig.modelPivot:SetEnabled(true)
    rig.bodyNode:SetEnabled(true)
    rig.upperAccPivot:SetDeepEnabled(true)
    rig.trayAnchor:SetEnabled(true)
    rig.washPlateAnchor:SetEnabled(true)
    rig.washSpongeAnchor:SetEnabled(true)
    rig.shakerAnchor:SetEnabled(true)

    local spec = rig.spec
    local dt = math.min(0.05, opts.dt or 0.016)
    local t = opts.clock or 0.0
    local wAmt = math.max(0.0, math.min(1.0, opts.walkAmt or 0.0))
    local wp = opts.walkPhase or 0.0
    local mode = opts.mode or "idle"

    -- 平滑姿势权重过渡
    local k = math.min(1.0, dt * 10.0)
    local wantCarry = (mode == "carry" or mode == "place" or opts.carryKind ~= "none") and 1.0 or 0.0
    local wantBow = (mode == "place") and 1.0 or 0.0
    local wantWash = (mode == "wash") and 1.0 or 0.0
    local wantShake = (mode == "shake") and 1.0 or 0.0
    rig.poseBlend.carry = Lerp(rig.poseBlend.carry, wantCarry, k)
    rig.poseBlend.bow = Lerp(rig.poseBlend.bow, wantBow, k)
    rig.poseBlend.wash = Lerp(rig.poseBlend.wash, wantWash, k)
    rig.poseBlend.shake = Lerp(rig.poseBlend.shake, wantShake, k)

    local bCarry = rig.poseBlend.carry
    local bBow = rig.poseBlend.bow
    local bWash = rig.poseBlend.wash
    local bShake = rig.poseBlend.shake

    -- 1. 根节点坐标 + 朝向（+Z 朝前）
    rig.root.position = Vector3(opts.x, opts.y, opts.z)
    rig.root.rotation = QY(opts.yawDeg)

    -- 2. 步态轻盈起伏 + 呼吸感微动
    local walkBob = math.abs(math.sin(wp)) * 0.018 * wAmt
    local idleBreath = math.sin(t * 2.2 + spec.roleNum * 1.9) * 0.004 * (1.0 - wAmt)
    local sc = spec.height * rig.normScale
    local baseY = spec.height * rig.footOff + walkBob + idleBreath
    rig.bodyNode.position = Vector3(0, baseY, 0)
    rig.bodyNode.scale = Vector3(sc, sc, sc)

    -- 3. 计算腰部前倾弧度（递菜鞠躬 14° / 洗盘微前倾 12° / 走路轻倾 3°）
    local torsoBow = 0.05 * wAmt + 0.24 * bBow + 0.20 * bWash
    -- 同步贴身 3D 小配饰（领结/金扣/工牌/蝴蝶结）绕腰部 HIP_Y 前倾（+X 前向对应绕 +Z 负角）
    rig.upperAccPivot.rotation = QZ(-math.deg(torsoBow))

    -- 4. 合成左右双节手臂 FK 姿态：(shPitch, elbowPitch, shAdduct, foreInward)
    -- 4a) 走路自然反向摆臂
    local sw = math.sin(wp) * wAmt
    local lShP = -sw * 0.34
    local rShP =  sw * 0.34
    local lElb = math.max(0.0, -sw) * 0.25 + 0.06
    local rElb = math.max(0.0,  sw) * 0.25 + 0.06
    local lAdd, rAdd = 0.0, 0.0
    local lIn, rIn = 0.0, 0.0

    -- 4b) 双手屈肘 90° 稳托托盘（传菜走动 + 桌前鞠躬前送！）
    local carryBounce = math.sin(wp * 2.0) * 0.025 * wAmt
    local cShP = 0.24 + 0.28 * bBow + carryBounce
    local cElb = 1.24 - 0.24 * bBow -- 合计 0.24+1.24 = 1.48 rad ≈ 85°，双小臂稳平前举！
    local cAdd = 0.04
    local cIn  = 0.14               -- 前臂微内扣，两手掌正正落到托盘左右底边！

    lShP = Lerp(lShP, cShP, bCarry); rShP = Lerp(rShP, cShP, bCarry)
    lElb = Lerp(lElb, cElb, bCarry); rElb = Lerp(rElb, cElb, bCarry)
    lAdd = Lerp(lAdd, cAdd, bCarry); rAdd = Lerp(rAdd, cAdd, bCarry)
    lIn  = Lerp(lIn,  cIn,  bCarry); rIn  = Lerp(rIn,  cIn,  bCarry)

    -- 4c) 水槽洗盘：左手稳托油盘，右手戴黄手套握海绵高速画圈搓洗！
    local scrubA = math.sin(t * 11.5)
    local scrubB = math.cos(t * 11.5)
    lShP = Lerp(lShP, 0.42, bWash); lElb = Lerp(lElb, 1.15, bWash); lAdd = Lerp(lAdd, 0.22, bWash); lIn = Lerp(lIn, 0.34, bWash)
    rShP = Lerp(rShP, 0.46 + scrubA * 0.12, bWash)
    rElb = Lerp(rElb, 1.18 + scrubA * 0.14, bWash)
    rAdd = Lerp(rAdd, 0.26 + scrubB * 0.12, bWash)
    rIn  = Lerp(rIn,  0.42 + scrubB * 0.14, bWash)

    -- 4d) 吧台花式摇酒：双手举到胸肩前向中线抱拢，酷飒上下高频摇雪克杯！
    local shOsc = math.sin(t * 14.0)
    lShP = Lerp(lShP, 0.54 + shOsc * 0.20, bShake)
    lElb = Lerp(lElb, 1.38 + shOsc * 0.12, bShake)
    lAdd = Lerp(lAdd, 0.36, bShake)
    lIn  = Lerp(lIn,  0.46, bShake)

    rShP = Lerp(rShP, 0.78 + shOsc * 0.22, bShake)
    rElb = Lerp(rElb, 1.28 + shOsc * 0.10, bShake)
    rAdd = Lerp(rAdd, 0.34, bShake)
    rIn  = Lerp(rIn,  0.44, bShake)

    -- 5. 上传所有 FK 关节角到 StaffAnim.shader
    if rig.mat ~= nil then
        rig.mat:SetShaderParameter("walk_phase", Variant(wp))
        rig.mat:SetShaderParameter("walk_amount", Variant(wAmt))
        rig.mat:SetShaderParameter("torso_bow", Variant(torsoBow))
        rig.mat:SetShaderParameter("left_arm_pose", Variant(Vector4(lShP, lElb, lAdd, lIn)))
        rig.mat:SetShaderParameter("right_arm_pose", Variant(Vector4(rShP, rElb, rAdd, rIn)))
    end

    -- 6. 用同源 FK 数学解算出当前帧左右手掌真实坐标，让 3D 托盘/海绵/雪克杯严丝合缝贴合掌心！
    local lx, ly, lz = EvalHandLocal(spec,  1.0, lShP, lElb, lAdd, lIn, torsoBow)
    local rx, ry, rz = EvalHandLocal(spec, -1.0, rShP, rElb, rAdd, rIn, torsoBow)
    local lwx, lwy, lwz = lx * sc, baseY + ly * sc, lz * sc
    local rwx, rwy, rwz = rx * sc, baseY + ry * sc, rz * sc

    -- (a) 传菜托盘：中心精准贴紧两只手掌正上方 +0.008m 处，且自动保持水平不洒汤！
    local midX = (lwx + rwx) * 0.5 + 0.022
    local midY = (lwy + rwy) * 0.5 + 0.008
    local midZ = (lwz + rwz) * 0.5
    rig.trayAnchor.position = Vector3(midX, midY, midZ)
    rig.trayAnchor.rotation = QZ(math.sin(wp) * 1.4 * wAmt)

    -- (b) 洗碗瓷盘（贴在左手掌心微斜朝向胸前）+ 菜瓜布海绵（贴在右手掌心随画圈擦拭！）
    rig.washPlateAnchor.position = Vector3(lwx + 0.03, lwy + 0.025, lwz - 0.04)
    rig.washPlateAnchor.rotation = QZ(34.0) * QX(12.0)
    if bWash > 0.35 then
        rig.washFoamNode.rotation = QY(t * 165.0)
    end
    rig.washSpongeAnchor.position = Vector3(rwx + 0.01, rwy + 0.018, rwz + 0.03)
    rig.washSpongeAnchor.rotation = QZ(34.0)

    -- (c) 不锈钢雪克杯（精准夹在双手抱握中心并随节拍斜向甩动！）
    rig.shakerAnchor.position = Vector3((lwx + rwx) * 0.5 + 0.025, (lwy + rwy) * 0.5 + 0.02, (lwz + rwz) * 0.5)
    rig.shakerAnchor.rotation = QX(24.0 + shOsc * 10.0) * QZ(-24.0 - shOsc * 14.0)

    -- 7. 按当前任务精准显隐道具
    local ck = opts.carryKind or "none"
    rig.trayFood:SetDeepEnabled(ck == "food")
    rig.trayDirty:SetDeepEnabled(ck == "dirty")
    rig.trayDrink:SetDeepEnabled(ck == "drink")
    rig.washPlateNode:SetDeepEnabled(bWash > 0.35)
    rig.washFoamNode:SetDeepEnabled(bWash > 0.35)
    rig.washSpongeNode:SetDeepEnabled(bWash > 0.35)
    rig.shakerNode:SetDeepEnabled(bShake > 0.35)
end

return StaffModels
