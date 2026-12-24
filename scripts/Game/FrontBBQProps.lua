-- 前台炭火烧烤：3D 道具与贴图材质（烤串 / 订单盒 / 装盘位 / 自取窗 / 顾客模型 / 高亮与提示）
-- 所有食物与顾客都使用带贴图的 PBR 材质；静态结构走 PropBuilder 合批。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")

local FrontBBQProps = {}

-- ===== 与 HouseScene / Player 对齐的坐标常量 =====
local FLOOR_Y = 0.57
local TIER_TOP = 1.19
local BAR_TOP = 1.575
local GRILL_Y = 1.40
local TIER_Z = -7.50
local BAR_Z = -6.92

FrontBBQProps.FLOOR_Y = FLOOR_Y
FrontBBQProps.TIER_TOP = TIER_TOP
FrontBBQProps.BAR_TOP = BAR_TOP
FrontBBQProps.GRILL_Y = GRILL_Y
FrontBBQProps.SLOT_X = { -1.05, -0.75, -0.45, -0.15, 0.15, 0.45, 0.75, 1.05 }
FrontBBQProps.SLOT_Z = TIER_Z
FrontBBQProps.RAW_X = { -2.68, -2.25, -1.82 }
FrontBBQProps.RAW_Z = TIER_Z
FrontBBQProps.RAW_TOP = TIER_TOP + 0.21
FrontBBQProps.PASS_X = { 1.82, 2.14, 2.46 }
FrontBBQProps.PASS_Z = -7.48
FrontBBQProps.PASS_Y = TIER_TOP + 0.028
FrontBBQProps.BAY_X = { 2.98, 3.50, 4.02 }
FrontBBQProps.BAY_Z = -6.93
FrontBBQProps.BAY_TOP = 1.649
FrontBBQProps.BAY_STAND_Z = -5.50
FrontBBQProps.START_X = 0.0
FrontBBQProps.START_Z = -8.25
FrontBBQProps.WAIT_SPOTS = {
    { x = -1.00, z = -4.85 },
    { x = -0.12, z = -4.72 },
    { x = 0.72, z = -4.85 },
}
-- 顾客进出店路线：人行道 → 外摆区栏杆缺口 → 入口中央台阶 → 自动门 → 店内
-- y 为该点地面高度（人行道 0.05 / 三级台阶 0.14、0.30、0.46 / 室内 0.57）
---@class CustomerWaypoint
---@field x number
---@field z number
---@field y number

---@type CustomerWaypoint[]
local ENTRY_ROUTE = {
    { x = 0.62, z = 9.60, y = 0.05 },  -- 店外人行道
    { x = 0.62, z = 8.35, y = 0.05 },  -- 外摆区栏杆缺口
    { x = 0.66, z = 6.62, y = 0.05 },  -- 绕开中央花箱，到台阶前
    { x = 0.66, z = 6.10, y = 0.14 },  -- 第一级台阶
    { x = 0.66, z = 5.20, y = 0.30 },  -- 第二级台阶
    { x = 0.66, z = 4.45, y = 0.46 },  -- 第三级台阶
    { x = 0.55, z = 3.74, y = 0.57 },  -- 自动门门洞
    { x = 0.35, z = 2.85, y = 0.57 },  -- 进店
}
FrontBBQProps.CUSTOMER_ENTRY = ENTRY_ROUTE[1]
FrontBBQProps.CUSTOMER_DOOR = ENTRY_ROUTE[7]

--- 生成进店折线路径：店外 → 门口 →（可选过道点）→ 店内目标点
---@param tx number
---@param tz number
---@param via? CustomerWaypoint[] 进店后先经过的过道路点
---@return CustomerWaypoint[]
function FrontBBQProps.BuildEntryPath(tx, tz, via)
    local path = {} ---@type CustomerWaypoint[]
    for i = 1, #ENTRY_ROUTE do
        local p = ENTRY_ROUTE[i]
        path[#path + 1] = { x = p.x, z = p.z, y = p.y }
    end
    if via ~= nil then
        for i = 1, #via do
            local p = via[i]
            path[#path + 1] = { x = p.x, z = p.z, y = p.y or FLOOR_Y }
        end
    end
    path[#path + 1] = { x = tx, z = tz, y = FLOOR_Y }
    return path
end

-- ===== 顾客座位：先坐吧台前 5 张吧凳，坐满再坐靠窗圆桌的椅子 =====
local SEAT_STOOL_TOP = FLOOR_Y + 0.7675   -- 吧凳座面高
local SEAT_CHAIR_TOP = FLOOR_Y + 0.4875   -- 圆桌椅面高
local STOOL_SEAT_Z = -5.82
local TABLE_ROW_Z = { -3.60, -0.20 }
local TABLE_COL_X = { -3.55, 3.55 }
local TABLE_CHAIR_DIST = 1.12

---@class CustomerSeat
---@field x number
---@field z number
---@field yaw number
---@field seatTop number
---@field kind string 'stool'|'chair'
---@field isTable boolean

---@type CustomerSeat[]
local SEATS = {}
for _, x in ipairs({ -2.50, -1.50, -0.50, 0.50, 1.50 }) do
    SEATS[#SEATS + 1] = {
        x = x, z = STOOL_SEAT_Z, yaw = math.pi * 0.5,
        seatTop = SEAT_STOOL_TOP, kind = "stool", isTable = false,
    }
end
for _, tz in ipairs(TABLE_ROW_Z) do
    for _, tx in ipairs(TABLE_COL_X) do
        local d = TABLE_CHAIR_DIST
        -- 取靠中央过道一侧 + 南北两侧的椅子（靠窗外侧椅路线会穿过桌子）
        local chairs = {
            { x = tx - (tx > 0 and d or -d), z = tz, dx = (tx > 0) and -1 or 1, dz = 0 },
            { x = tx, z = tz - d, dx = 0, dz = 1 },
            { x = tx, z = tz + d, dx = 0, dz = -1 },
        }
        for _, c in ipairs(chairs) do
            SEATS[#SEATS + 1] = {
                x = c.x, z = c.z, yaw = math.atan2(-c.dz, c.dx),
                seatTop = SEAT_CHAIR_TOP, kind = "chair", isTable = true,
            }
        end
    end
end
FrontBBQProps.SEATS = SEATS

--- 生成座位 → 取餐口路线：绕开吧凳 / 圆桌，从中央过道走到取餐口前
---@param fx number
---@param fz number
---@param tx number
---@param tz number
---@param isTable boolean
---@return CustomerWaypoint[]
function FrontBBQProps.BuildSeatToBayPath(fx, fz, tx, tz, isTable)
    local path = {} ---@type CustomerWaypoint[]
    path[#path + 1] = { x = fx, z = fz, y = FLOOR_Y }
    if isTable then
        path[#path + 1] = { x = 0.60, z = fz, y = FLOOR_Y }
    else
        path[#path + 1] = { x = fx, z = -4.60, y = FLOOR_Y }
    end
    path[#path + 1] = { x = 0.60, z = -4.60, y = FLOOR_Y }
    path[#path + 1] = { x = tx, z = -4.60, y = FLOOR_Y }
    path[#path + 1] = { x = tx, z = tz, y = FLOOR_Y }
    return path
end

--- 生成离店折线路径：当前位置 → 门口 → 台阶 → 店外
---@param fx number
---@param fz number
---@param fy number
---@return CustomerWaypoint[]
function FrontBBQProps.BuildExitPath(fx, fz, fy)
    local path = {} ---@type CustomerWaypoint[]
    path[1] = { x = fx, z = fz, y = fy }
    -- 店内先走到中央过道，再沿门口路线出去，避开靠窗圆桌
    if fz < -4.3 then
        path[#path + 1] = { x = 0.60, z = -4.30, y = FLOOR_Y }
    end
    -- 只补充当前位置更靠店外的路点，避免已在门口/店外的顾客折回店里
    for i = #ENTRY_ROUTE, 1, -1 do
        local p = ENTRY_ROUTE[i]
        if p.z > fz + 0.05 then
            path[#path + 1] = { x = p.x, z = p.z, y = p.y }
        end
    end
    if #path == 1 then
        -- 已经在路线尽头（店外），继续往外走一步即可
        local last = ENTRY_ROUTE[1]
        path[#path + 1] = { x = last.x, z = last.z + 1.2, y = last.y }
    end
    return path
end

local CUSTOMER_IDS = {
    "51c12deaac074882bdca9f4afcd0bd8d",
    "30c94588db7a4e5785ea51070113566e",
}
local CUSTOMER_HEIGHTS = { 1.76, 1.62 }

-- 一个炉位可同时烤一摞同种串（最多显示 4 支），一单的串一起上炉一起翻/起
local SLOT_BATCH_VISUAL = 4
local SLOT_BATCH_SPACING = 0.055
-- 餐盘最多显示 6 支烤好的串（对应一单最多 6 支）
local TRAY_SKEWER_SLOTS = 6
local TRAY_SKEWER_SPACING = 0.045
-- 顾客模型池：同时在店里的顾客（等餐/取餐/吃饭/离店）最多 12 个
local CUSTOMER_POOL_SIZE = 12
-- 顾客端回桌上吃饭用的餐盘（一单一个，最多 8 单）
local DINER_TRAY_COUNT = 8
FrontBBQProps.CUSTOMER_POOL_SIZE = CUSTOMER_POOL_SIZE
FrontBBQProps.DINER_TRAY_COUNT = DINER_TRAY_COUNT

-- PropBuilder / StaticModel 通用小工具
---@param b PropBuilder
---@param mat string
---@param x number
---@param y number
---@param z number
---@param w number
---@param h number
---@param d number
---@param castShadows? boolean
local function Box(b, mat, x, y, z, w, h, d, castShadows)
    b:Add(mat, BoxGeometry(w, h, d):Translate(x, y, z), { color = Color.WHITE, castShadows = castShadows ~= false })
end

---@param b PropBuilder
---@param mat string
---@param x number
---@param y number
---@param z number
---@param w number
---@param h number
---@param d number
---@param ch number
---@param color? Color
local function CBox(b, mat, x, y, z, w, h, d, ch, color)
    b:Add(mat, ChamferBoxGeometry(w, h, d, ch or 0.008):Translate(x, y, z), { color = color or Color.WHITE, castShadows = true })
end

---@param b PropBuilder
---@param mat string
---@param rt number
---@param rb number
---@param h number
---@param seg integer
---@param x number
---@param y number
---@param z number
---@param color? Color
local function Cyl(b, mat, rt, rb, h, seg, x, y, z, color)
    b:Add(mat, CylinderGeometry(rt, rb, h, seg):Translate(x, y, z), { color = color or Color.WHITE, castShadows = true })
end

local function QX(deg) return Quaternion(deg, Vector3.RIGHT) end
local function QY(deg) return Quaternion(deg, Vector3.UP) end
local function QZ(deg) return Quaternion(deg, Vector3(0, 0, 1)) end

---@param path string
---@param rough number
---@param emissive? Color
---@return Material
local function TexturedMat(path, rough, emissive)
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    m:SetTexture(TU_DIFFUSE, cache:GetResource("Texture2D", path))
    m:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.24, 0.24, 0.24, 1.0)))
    m:SetShaderParameter("Metallic", Variant(0.0))
    m:SetShaderParameter("Roughness", Variant(rough or 0.7))
    if emissive ~= nil then
        m:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    return m
end

--- 绑定顾客漫反射贴图，并按贴图是否自带 sRGB 标志设置 shader 手动解码开关
---@param m Material
---@param path string
---@return boolean
local function ApplyCustomerTexture(m, path)
    local tex = cache:GetResource("Texture2D", path)
    if tex == nil then return false end
    if not m:SetSurfaceTexture("albedo_map", tex) then return false end
    -- 部分平台/压缩贴图路径下贴图可能没带上 sRGB 标志，此时在 shader 内手动解码
    m:SetShaderParameter("srgb_decode", Variant(tex:GetSRGB() and 0.0 or 1.0))
    return true
end

--- 带顶点走路动画的顾客材质（静态模型无骨骼，由 CustomerWalk.shader 做摆腿摆臂）
---@param path string
---@param rough number
---@return Material|nil
local function CustomerWalkMat(path, rough)
    local m = Material:new()
    if not m:SetSurfaceShader("Shaders/BLGL/CustomerWalk.shader") then
        return nil
    end
    if not ApplyCustomerTexture(m, path) then
        return nil
    end
    m:SetShaderParameter("roughness_value", Variant(rough or 0.82))
    m:SetShaderParameter("walk_phase", Variant(0.0))
    m:SetShaderParameter("walk_amount", Variant(0.0))
    return m
end

--- 标牌用双面贴图材质（Plane 正反都能看见，避免背面被剔除后只剩另一面）
---@param path string
---@param rough number
---@param emissive? Color
---@return Material
local function SignMat(path, rough, emissive)
    local m = TexturedMat(path, rough, emissive)
    m.cullMode = CULL_NONE
    return m
end

---@param name string
---@param color Color
---@param rough number
---@param metallic? number
---@param emissive? Color
---@param transparent? boolean
---@return Material
local function SolidMat(name, color, rough, metallic, emissive, transparent)
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", transparent
        and "Techniques/PBR/PBRNoTextureAlpha.xml" or "Techniques/PBR/PBRNoTexture.xml"))
    m:SetShaderParameter("MatDiffColor", Variant(color))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.35, 0.35, 0.4, 1.0)))
    m:SetShaderParameter("Metallic", Variant(metallic or 0.0))
    m:SetShaderParameter("Roughness", Variant(rough))
    if emissive ~= nil then
        m:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    return m
end

-- ===== 烤串几何（局部：签子沿 Z 轴，签柄在 -Z，肉在中间）=====
local SKEWER_TEX = {
    lamb = "image/front_bbq/bbq_meat_lamb.png",
    wing = "image/front_bbq/bbq_meat_wing.png",
    bun = "image/front_bbq/bbq_bun.png",
}
local KINDS = { "lamb", "wing", "bun" }

---@param pb PropBuilder
---@param kind string
---@param matStick string
---@param matMeat string
---@param color? Color
local function AddSkewerParts(pb, kind, matStick, matMeat, color)
    local c = color or Color.WHITE
    -- 竹签 + 签尖 + 签柄小环
    pb:Add(matStick, CylinderGeometry(0.0042, 0.0042, 0.50, 8)
        :ApplyQuaternion(QX(90)):Translate(0, 0, -0.035), { color = c, castShadows = true })
    pb:Add(matStick, ConeGeometry(0.0065, 0.04, 8)
        :ApplyQuaternion(QX(90)):Translate(0, 0, 0.235), { color = c, castShadows = false })
    pb:Add(matStick, TorusGeometry(0.012, 0.0035, 6, 12)
        :Translate(0, 0, -0.292), { color = c, castShadows = false })
    if kind == "lamb" then
        local zs = { -0.108, -0.036, 0.036, 0.108 }
        for i, z in ipairs(zs) do
            local sx = (i % 2 == 0) and 0.003 or -0.002
            pb:Add(matMeat, SphereGeometry(1, 12, 8)
                :Scale(0.031, 0.021, 0.033):Translate(sx, 0, z),
                { color = c, castShadows = true })
        end
        -- 两小块肥肉，烤起来更油亮
        pb:Add(matMeat, SphereGeometry(1, 10, 6):Scale(0.018, 0.014, 0.020):Translate(-0.004, 0.004, -0.072),
            { color = c, castShadows = false })
    elseif kind == "wing" then
        pb:Add(matMeat, SphereGeometry(1, 14, 10):Scale(0.036, 0.023, 0.058):Translate(-0.004, 0, -0.056),
            { color = c, castShadows = true })
        pb:Add(matMeat, SphereGeometry(1, 14, 10):Scale(0.032, 0.022, 0.052):Translate(0.004, 0.002, 0.072),
            { color = c, castShadows = true })
        pb:Add(matMeat, SphereGeometry(1, 10, 8):Scale(0.020, 0.016, 0.038):Translate(0.010, 0.002, 0.150),
            { color = c, castShadows = false })
    else
        local zs = { -0.076, 0.0, 0.076 }
        for i, z in ipairs(zs) do
            pb:Add(matMeat, ChamferBoxGeometry(0.062, 0.022, 0.054, 0.008):Translate(0, 0, z),
                { color = c, castShadows = true })
        end
    end
end

-- ===== 每类烤串的共享模型（供炉位 / 托盘 / 手中重复使用）=====
---@type table<string, PropBuilderProp>
local skewerProps_ = {}

---@param root Node
local function BuildSkewerProps(root)
    for _, kind in ipairs(KINDS) do
        local pb = PropBuilder.new()
        AddSkewerParts(pb, kind, "stick", "meat")
        skewerProps_[kind] = pb:Build()
    end
end

--- 给节点挂一根指定种类的烤串（stick + 传入的肉材质）
---@param node Node
---@param kind string
---@param stickMat Material
---@param meatMat Material
---@return Node
local function AttachSkewer(node, kind, stickMat, meatMat)
    local prop = skewerProps_[kind]
    if prop ~= nil then
        PropBuilder.Attach(node, prop, { stick = stickMat, meat = meatMat })
    end
    return node
end

-- ===== 对外状态 =====
---@class FrontBBQPropsState
---@field root Node
---@field mats table<string, Material>
---@field slotNodes table<integer, table<string, Node>>
---@field slotSkewers table<integer, table<string, Node[]>>
---@field slotMeatMats table<integer, table<string, Material>>
---@field trayNodes table<integer, { node: Node, skewers: table<integer, table<string, Node>> }>
---@field dinerTrays table<integer, { node: Node, skewers: table<integer, table<string, Node>> }>
---@field flagNodes table<integer, Node>
---@field flagMats table<string, table<integer, Material>>
---@field flagMatsFlip table<string, table<integer, Material>>
---@field bellNodes table<integer, Node>
---@field bayGlowNodes table<integer, Node>
---@field bayGlowMats table<integer, Material>
---@field customerNodes table<integer, Node>
---@field customerModels table<integer, Model>
---@field customerMats table<integer, Material>
---@field customerSlotMats table<integer, Material|nil>
---@field customerSlotGender table<integer, integer>
---@field customerTexPaths table<integer, string>
---@field selectorNode Node
---@field openRing Node
---@field selectorMat Material
---@field openRingMat Material
---@field passTrayMat Material
---@field trayPaperMat Material
---@field trayWoodMat Material
---@field bellRest table<integer, Vector3>
---@field staticNode Node
local state_ = nil ---@type FrontBBQPropsState|nil

---@return FrontBBQPropsState|nil
local function S()
    return state_
end

---@param scene Scene
---@param root Node
function FrontBBQProps.Build(scene, root)
    state_ = {
        root = root,
        mats = {},
        slotNodes = {},
        slotSkewers = {},
        slotMeatMats = {},
        trayNodes = {},
        dinerTrays = {},
        flagNodes = {},
        flagMats = {},
        flagMatsFlip = {},
        bellNodes = {},
        bayGlowNodes = {},
        bayGlowMats = {},
        customerNodes = {},
        customerModels = {},
        customerMats = {},
        customerSlotMats = {},
        customerSlotGender = {},
        customerTexPaths = {},
        bellRest = {},
    }
    local st = state_
    local mats = st.mats
    BuildSkewerProps(root)

    -- ===== 基础材质 =====
    mats["wood"] = TextureBaker.CreateMaterial("wood_dark", { color = Color(0.62, 0.38, 0.20, 1.0), vertexColor = true })
    mats["woodLight"] = TextureBaker.CreateMaterial("wood_pallet", { color = Color(0.74, 0.50, 0.28, 1.0), vertexColor = true })
    mats["steel"] = TextureBaker.CreateMaterial("steel_bare", { color = Color(0.72, 0.74, 0.76, 1.0), vertexColor = true })
    mats["steelDark"] = TextureBaker.CreateMaterial("steel_dark", { color = Color(0.42, 0.43, 0.45, 1.0), vertexColor = true })
    mats["brass"] = TextureBaker.CreateMaterial("brass", { color = Color(0.95, 0.72, 0.34, 1.0), vertexColor = true })
    mats["dark"] = SolidMat("dark", Color(0.035, 0.032, 0.03, 1.0), 0.72, 0.25)
    mats["stick"] = SolidMat("stick", Color(0.78, 0.64, 0.42, 1.0), 0.72, 0.0)
    mats["laneA"] = SolidMat("laneA", Color(0.86, 0.34, 0.25, 1.0), 0.42, 0.05, Color(0.22, 0.055, 0.035, 1.0))
    mats["laneB"] = SolidMat("laneB", Color(0.92, 0.67, 0.24, 1.0), 0.42, 0.05, Color(0.24, 0.145, 0.035, 1.0))
    mats["laneC"] = SolidMat("laneC", Color(0.29, 0.66, 0.60, 1.0), 0.42, 0.05, Color(0.04, 0.16, 0.14, 1.0))
    mats["bulb"] = SolidMat("bulb", Color(1.0, 0.72, 0.36, 1.0), 0.3, 0.0, Color(3.6, 1.8, 0.55, 1.0))
    mats["printerLed"] = SolidMat("printerLed", Color(0.3, 0.95, 0.6, 1.0), 0.4, 0.0, Color(0.5, 2.2, 1.0, 1.0))
    mats["paper"] = SolidMat("paper", Color(0.92, 0.86, 0.72, 1.0), 0.86, 0.0)

    -- 生串 / 熟串的贴图材质
    mats["rawLamb"] = TexturedMat(SKEWER_TEX.lamb, 0.62, Color(0.06, 0.02, 0.01, 1.0))
    mats["rawWing"] = TexturedMat(SKEWER_TEX.wing, 0.58, Color(0.06, 0.03, 0.01, 1.0))
    mats["rawBun"] = TexturedMat(SKEWER_TEX.bun, 0.78, Color(0.05, 0.04, 0.02, 1.0))
    mats["rawLamb"]:SetShaderParameter("MatDiffColor", Variant(Color(0.92, 0.80, 0.76, 1.0)))
    mats["rawWing"]:SetShaderParameter("MatDiffColor", Variant(Color(0.90, 0.78, 0.70, 1.0)))
    mats["rawBun"]:SetShaderParameter("MatDiffColor", Variant(Color(0.88, 0.82, 0.72, 1.0)))

    -- 标牌 / 标签 / 托盘纸（带贴图 + 轻微自发光保证在暗处能看清）
    -- PlaneGeometry 的 UV V 方向与图片相反：
    --   玩家侧（朝 -Z，不旋转）用上下翻转图 _flipv；
    --   顾客侧（绕 Y 转 180°）用旋转 180° 图 _rot180。
    mats["signAFlip"] = SignMat("image/front_bbq/bbq_sign_A_flipv.png", 0.55, Color(0.10, 0.07, 0.05, 1.0))
    mats["signBFlip"] = SignMat("image/front_bbq/bbq_sign_B_flipv.png", 0.55, Color(0.10, 0.075, 0.05, 1.0))
    mats["signCFlip"] = SignMat("image/front_bbq/bbq_sign_C_flipv.png", 0.55, Color(0.07, 0.10, 0.09, 1.0))
    mats["signARot"] = SignMat("image/front_bbq/bbq_sign_A_rot180.png", 0.55, Color(0.10, 0.07, 0.05, 1.0))
    mats["signBRot"] = SignMat("image/front_bbq/bbq_sign_B_rot180.png", 0.55, Color(0.10, 0.075, 0.05, 1.0))
    mats["signCRot"] = SignMat("image/front_bbq/bbq_sign_C_rot180.png", 0.55, Color(0.07, 0.10, 0.09, 1.0))
    mats["headerFlip"] = SignMat("image/front_bbq/bbq_header_flipv.png", 0.55, Color(0.10, 0.08, 0.055, 1.0))
    mats["headerRot"] = SignMat("image/front_bbq/bbq_header_rot180.png", 0.55, Color(0.10, 0.08, 0.055, 1.0))
    mats["boxLabelAFlip"] = SignMat("image/front_bbq/bbq_box_A_flipv.png", 0.6, Color(0.08, 0.055, 0.04, 1.0))
    mats["boxLabelBFlip"] = SignMat("image/front_bbq/bbq_box_B_flipv.png", 0.6, Color(0.08, 0.06, 0.04, 1.0))
    mats["boxLabelCFlip"] = SignMat("image/front_bbq/bbq_box_C_flipv.png", 0.6, Color(0.055, 0.08, 0.07, 1.0))
    st.trayPaperMat = TexturedMat("image/front_bbq/bbq_tray_paper.png", 0.82, Color(0.06, 0.05, 0.04, 1.0))
    st.trayWoodMat = mats["woodLight"]

    -- 每号每车道的取餐号码牌
    for li, L in ipairs({ "A", "B", "C" }) do
        st.flagMats[L] = {}
        st.flagMatsFlip[L] = {}
        for n = 1, 8 do
            st.flagMatsFlip[L][n] = SignMat(string.format("image/front_bbq/flags/flag_%s_%02d_flipv.png", L, n), 0.62,
                Color(0.07, 0.06, 0.05, 1.0))
            st.flagMats[L][n] = SignMat(string.format("image/front_bbq/flags/flag_%s_%02d_rot180.png", L, n), 0.62,
                Color(0.07, 0.06, 0.05, 1.0))
        end
    end

    -- 顾客模型与材质（三视图贴图）
    for gi = 1, 2 do
        local id = CUSTOMER_IDS[gi]
        local mdl = cache:GetResource("Model", "model/" .. id .. "/Meshes/" .. id .. ".mdl")
        st.customerModels[gi] = mdl --[[@as Model]]
        local texPath = "model/" .. id .. "/Textures/" .. id .. "_00_D.jpg"
        st.customerTexPaths[gi] = texPath
        st.customerMats[gi] = TexturedMat(texPath, 0.82, Color(0.06, 0.05, 0.045, 1.0))
    end

    -- ===== 静态结构合并 =====
    local sb = PropBuilder.new()

    -- ---- 三个生串订单盒（矮台阶左端）----
    local rawKinds = {
        { "lamb", "lamb", "bun" },
        { "wing", "lamb", "lamb" },
        { "bun", "bun", "lamb" },
    }
    for i = 1, 3 do
        local x = FrontBBQProps.RAW_X[i]
        local z = FrontBBQProps.RAW_Z
        CBox(sb, "wood", x, TIER_TOP + 0.10, z, 0.38, 0.20, 0.46, 0.012)
        Box(sb, "dark", x, TIER_TOP + 0.201, z, 0.33, 0.012, 0.41)
        local laneMat = ({ "laneA", "laneB", "laneC" })[i]
        Box(sb, laneMat, x, TIER_TOP + 0.205, z - 0.232, 0.40, 0.016, 0.024)
        Box(sb, laneMat, x, TIER_TOP + 0.205, z + 0.232, 0.40, 0.016, 0.024)
        Box(sb, laneMat, x - 0.194, TIER_TOP + 0.205, z, 0.024, 0.016, 0.48)
        Box(sb, laneMat, x + 0.194, TIER_TOP + 0.205, z, 0.024, 0.016, 0.48)
        -- 盒里斜插 3 根生串（带贴图）
        for k = 1, 3 do
            local kind = rawKinds[i][k]
            local ox = (k - 2) * 0.085
            local oz = ((k % 2 == 0) and 0.05 or -0.05)
            sb:Push(Vector3(x + ox, TIER_TOP + 0.255, z + oz),
                QY((k - 2) * 16) * QX(-66 + (k - 2) * 5) * QZ((k - 2) * 8))
            AddSkewerParts(sb, kind, "stick", ({ lamb = "rawLamb", wing = "rawWing", bun = "rawBun" })[kind])
            sb:Pop()
        end
    end

    -- ---- 装盘台（矮台阶右侧）----
    CBox(sb, "steel", 2.14, TIER_TOP + 0.012, FrontBBQProps.PASS_Z, 1.06, 0.024, 0.54, 0.006)
    for i = 1, 3 do
        local laneMat = ({ "laneA", "laneB", "laneC" })[i]
        Box(sb, laneMat, FrontBBQProps.PASS_X[i], TIER_TOP + 0.014, FrontBBQProps.PASS_Z - 0.276, 0.24, 0.018, 0.014)
    end

    -- ---- 吧台右端自取窗 ----
    local BX = FrontBBQProps.BAY_X
    local BZ = FrontBBQProps.BAY_Z
    local BTop = FrontBBQProps.BAY_TOP
    -- 木底座 + 台面钢板
    CBox(sb, "wood", 3.50, BAR_TOP + 0.035, BZ, 1.66, 0.07, 0.78, 0.016)
    CBox(sb, "steel", 3.50, BAR_TOP + 0.071, BZ, 1.62, 0.008, 0.74, 0.004)
    -- 三个取餐格深色垫
    for i = 1, 3 do
        Box(sb, "dark", BX[i], BTop - 0.002, BZ, 0.45, 0.004, 0.56)
    end
    -- 不锈钢分隔条
    for _, dx in ipairs({ 2.725, 3.24, 3.76, 4.275 }) do
        CBox(sb, "steel", dx, BTop + 0.006, BZ, 0.024, 0.028, 0.60, 0.003)
    end
    -- 靠顾客一侧的挡板 + 顶部横梁 + 招牌底板
    CBox(sb, "wood", 3.50, 1.88, BZ + 0.335, 1.66, 0.47, 0.05, 0.012)
    CBox(sb, "steel", 3.50, 2.115, BZ + 0.335, 1.70, 0.030, 0.08, 0.006)
    CBox(sb, "wood", 3.50, 2.24, BZ + 0.335, 1.10, 0.20, 0.04, 0.010)
    -- 保温灯：吊臂 + 伞形灯罩 + 发光灯泡
    for i = 1, 3 do
        local lx = BX[i]
        local lz = BZ - 0.02
        sb:Add("steelDark", CylinderGeometry(0.011, 0.011, 0.36, 10)
            :ApplyQuaternion(QX(90)):Translate(lx, 1.875, BZ + 0.14), { castShadows = true })
        Cyl(sb, "steelDark", 0.020, 0.020, 0.055, 10, lx, 1.875, lz)
        sb:Add("steelDark", ConeGeometry(0.105, 0.075, 18)
            :Translate(lx, 1.833, lz), { castShadows = true })
        sb:Add("bulb", SphereGeometry(0.036, 12, 8)
            :Translate(lx, 1.803, lz), { castShadows = false })
    end
    -- 左边：出票机
    CBox(sb, "steelDark", -4.12, BAR_TOP + 0.11, BAR_Z, 0.32, 0.22, 0.28, 0.016)
    Box(sb, "dark", -4.12, BAR_TOP + 0.135, BAR_Z - 0.142, 0.16, 0.014, 0.012)
    Box(sb, "printerLed", -4.22, BAR_TOP + 0.205, BAR_Z - 0.13, 0.035, 0.016, 0.014)
    Box(sb, "paper", -4.12, BAR_TOP + 0.10, BAR_Z - 0.148, 0.11, 0.13, 0.006)
    Box(sb, "paper", -4.06, BAR_TOP + 0.20, BAR_Z - 0.07, 0.12, 0.008, 0.18)

    local staticNode = root:CreateChild("FrontBBQStatic")
    PropBuilder.Attach(staticNode, sb:Build(), mats)
    st.staticNode = staticNode

    -- ===== 贴图标牌：用单面 Plane 做正反两面，避免薄盒背面左右镜像 =====
    ---@param parent Node
    ---@param name string
    ---@param mat Material
    ---@param w number
    ---@param h number
    ---@param lx number
    ---@param ly number
    ---@param lz number
    ---@param facePlusZ boolean true = 朝 +Z（顾客侧），false = 朝 -Z（玩家侧）
    local function AddSignPlane(parent, name, mat, w, h, lx, ly, lz, facePlusZ)
        local node = parent:CreateChild(name)
        node.position = Vector3(lx, ly, lz)
        -- 双面材质：玩家侧 Plane 不旋转（朝 -Z，用预先水平翻转的贴图正读）；
        -- 顾客侧绕 Y 转 180° 朝 +Z（用原图）。
        if facePlusZ then node.rotation = QY(180) end
        local sm = node:CreateComponent("StaticModel")
        sm:SetModel(PlaneGeometry(w, h):ToModel())
        sm:SetMaterial(mat)
        sm.castShadows = false
        return node
    end

    ---@param name string
    ---@param mat Material
    ---@param w number
    ---@param h number
    ---@param x number
    ---@param y number
    ---@param z number
    ---@param gap number 两面各离中心多远
    ---@param parent? Node
    local function AddDoubleSign(name, matFront, matBack, w, h, x, y, z, gap, parent)
        local holder = (parent or root):CreateChild(name)
        holder.position = Vector3(x, y, z)
        AddSignPlane(holder, "Front", matFront, w, h, 0, 0, -gap, false) -- 朝 -Z：吧内的玩家看（翻转图）
        AddSignPlane(holder, "Back", matBack, w, h, 0, 0, gap, true)    -- 朝 +Z：顾客看（原图）
        return holder
    end

    local boardZ = BZ + 0.335
    for i, L in ipairs({ "A", "B", "C" }) do
        AddDoubleSign("BaySign" .. L, mats["sign" .. L .. "Flip"], mats["sign" .. L .. "Rot"], 0.36, 0.225, BX[i], 1.985, boardZ, 0.033)
    end
    AddDoubleSign("PickupHeader", mats["headerFlip"], mats["headerRot"], 0.96, 0.18, 3.50, 2.24, boardZ, 0.025)
    -- 生串盒标签（只朝玩家，用翻转图）
    for i, L in ipairs({ "A", "B", "C" }) do
        local holder = root:CreateChild("RawBoxLabel" .. L)
        holder.position = Vector3(FrontBBQProps.RAW_X[i], TIER_TOP + 0.105, FrontBBQProps.RAW_Z - 0.240)
        AddSignPlane(holder, "Front", mats["boxLabel" .. L .. "Flip"], 0.30, 0.17, 0, 0, 0, false)
    end

    -- ===== 动态：8 个炉位 × 3 种串，每个炉位可放一摞同种串（最多 4 支）=====
    local stickMat = mats["stick"]
    for si = 1, #FrontBBQProps.SLOT_X do
        st.slotNodes[si] = {}
        st.slotSkewers[si] = {}
        st.slotMeatMats[si] = {}
        for _, kind in ipairs(KINDS) do
            local mat = TexturedMat(SKEWER_TEX[kind], 0.52, Color(0.06, 0.022, 0.008, 1.0))
            mat:SetShaderParameter("MatDiffColor", Variant(Color(0.88, 0.78, 0.72, 1.0)))
            st.slotMeatMats[si][kind] = mat
            local container = root:CreateChild(string.format("Slot%d_%s", si, kind))
            container.position = Vector3(FrontBBQProps.SLOT_X[si], GRILL_Y, TIER_Z)
            local skewers = {} ---@type Node[]
            for j = 1, SLOT_BATCH_VISUAL do
                local sn = container:CreateChild(string.format("Skewer%d", j))
                sn.position = Vector3((j - (SLOT_BATCH_VISUAL + 1) * 0.5) * SLOT_BATCH_SPACING, 0, 0)
                AttachSkewer(sn, kind, stickMat, mat)
                sn:SetDeepEnabled(false)
                skewers[j] = sn
            end
            st.slotNodes[si][kind] = container
            st.slotSkewers[si][kind] = skewers
        end
    end

    -- ===== 动态：餐盘（装盘位/端在手里/取餐口共用 + 顾客端回桌上的餐盘）=====
    ---@param name string
    ---@param lane integer|nil 传入 1..3 时带对应车道色条，nil 为桌上餐盘（不带色条）
    ---@return Node, table<integer, table<string, Node>>
    local function BuildTrayNode(name, lane)
        local node = root:CreateChild(name)
        local pb = PropBuilder.new()
        -- 托盘：木边 + 内凹 + 444 托盘纸
        CBox(pb, "woodLight", 0, 0.011, 0, 0.30, 0.022, 0.42, 0.008)
        CBox(pb, "woodLight", -0.140, 0.026, 0, 0.022, 0.030, 0.42, 0.006)
        CBox(pb, "woodLight", 0.140, 0.026, 0, 0.022, 0.030, 0.42, 0.006)
        CBox(pb, "woodLight", 0, 0.026, -0.202, 0.30, 0.030, 0.022, 0.006)
        CBox(pb, "woodLight", 0, 0.026, 0.202, 0.30, 0.030, 0.022, 0.006)
        pb:Add("paper", BoxGeometry(0.258, 0.004, 0.378):Translate(0, 0.0245, 0), { color = Color.WHITE, castShadows = false })
        local matsUsed = { woodLight = st.trayWoodMat, paper = st.trayPaperMat }
        if lane ~= nil then
            local laneMat = ({ "laneA", "laneB", "laneC" })[lane]
            pb:Add(laneMat, BoxGeometry(0.09, 0.018, 0.012):Translate(0, 0.040, -0.212), { color = Color.WHITE, castShadows = false })
            matsUsed.laneA = mats["laneA"]; matsUsed.laneB = mats["laneB"]; matsUsed.laneC = mats["laneC"]
            matsUsed[laneMat] = mats[laneMat]
        end
        PropBuilder.Attach(node, pb:Build(), matsUsed)
        node:SetDeepEnabled(false)
        local skewers = {}
        for pos = 1, TRAY_SKEWER_SLOTS do
            skewers[pos] = {}
            for _, kind in ipairs(KINDS) do
                local sn = node:CreateChild(string.format("TraySkewer%d_%s", pos, kind))
                local xoff = (pos - (TRAY_SKEWER_SLOTS + 1) * 0.5) * TRAY_SKEWER_SPACING
                sn.position = Vector3(xoff, 0.052 + (pos % 2) * 0.004, -0.02 + ((pos % 3) - 1) * 0.012)
                local cmat = TexturedMat(SKEWER_TEX[kind], 0.46, Color(0.10, 0.04, 0.015, 1.0))
                cmat:SetShaderParameter("MatDiffColor", Variant(Color(0.96, 0.88, 0.76, 1.0)))
                AttachSkewer(sn, kind, stickMat, cmat)
                sn:SetDeepEnabled(false)
                skewers[pos][kind] = sn
            end
        end
        return node, skewers
    end

    for lane = 1, 3 do
        local node, skewers = BuildTrayNode("PassTray" .. lane, lane)
        st.trayNodes[lane] = { node = node, skewers = skewers }
    end
    for i = 1, DINER_TRAY_COUNT do
        local node, skewers = BuildTrayNode("DinerTray" .. i, nil)
        st.dinerTrays[i] = { node = node, skewers = skewers }
    end

    -- ===== 动态：取餐口号码牌（双面 Plane，换单时同时换两面贴图）=====
    for i = 1, 3 do
        local holder = root:CreateChild("BayFlag" .. i)
        holder.position = Vector3(BX[i] - 0.145, 1.775, BZ + 0.292)
        holder.rotation = QX(-8)
        local front = AddSignPlane(holder, "Front", st.flagMatsFlip["A"][1], 0.175, 0.115, 0, 0, -0.004, false)
        AddSignPlane(holder, "Back", st.flagMats["A"][1], 0.175, 0.115, 0, 0, 0.004, true)
        local _ = front
        holder:SetDeepEnabled(false)
        st.flagNodes[i] = holder
    end

    -- ===== 动态：三个按铃 =====
    for i = 1, 3 do
        local node = root:CreateChild("BayBell" .. i)
        local pos = Vector3(BX[i] + 0.165, BTop + 0.004, BZ - 0.235)
        node.position = pos
        st.bellRest[i] = pos
        local pb = PropBuilder.new()
        Cyl(pb, "steelDark", 0.040, 0.046, 0.014, 16, 0, 0.007, 0)
        pb:Add("brass", SphereGeometry(0.041, 16, 10):Scale(1.0, 0.78, 1.0):Translate(0, 0.042, 0), {})
        Cyl(pb, "brass", 0.048, 0.052, 0.010, 16, 0, 0.014, 0)
        Cyl(pb, "brass", 0.010, 0.014, 0.022, 10, 0, 0.090, 0)
        PropBuilder.Attach(node, pb:Build(), { steelDark = mats["steelDark"], brass = mats["brass"] })
        st.bellNodes[i] = node
    end

    -- ===== 动态：取餐格发光边框 =====
    for i = 1, 3 do
        local gm = SolidMat(nil, Color(0.5, 0.5, 0.5, 1.0), 0.45, 0.0, Color(0.2, 0.2, 0.2, 1.0))
        st.bayGlowMats[i] = gm
        local pb = PropBuilder.new()
        local w, d, t, h = 0.46, 0.565, 0.014, 0.010
        pb:Add("glow", BoxGeometry(w, h, t):Translate(0, 0, -d * 0.5), { castShadows = false })
        pb:Add("glow", BoxGeometry(w, h, t):Translate(0, 0, d * 0.5), { castShadows = false })
        pb:Add("glow", BoxGeometry(t, h, d):Translate(-w * 0.5, 0, 0), { castShadows = false })
        pb:Add("glow", BoxGeometry(t, h, d):Translate(w * 0.5, 0, 0), { castShadows = false })
        local node = root:CreateChild("BayGlow" .. i)
        node.position = Vector3(BX[i], BTop + 0.006, BZ)
        PropBuilder.Attach(node, pb:Build(), { glow = gm })
        st.bayGlowNodes[i] = node
    end

    -- ===== 动态：选中框 / 开局光圈 =====
    local selMat = SolidMat(nil, Color(0.95, 0.72, 0.30, 1.0), 0.45, 0.0, Color(1.15, 0.62, 0.14, 1.0))
    st.selectorMat = selMat
    do
        local pb = PropBuilder.new()
        local t, h = 0.022, 0.016
        pb:Add("sel", BoxGeometry(1.0, h, t):Translate(0, 0, -0.5), { castShadows = false })
        pb:Add("sel", BoxGeometry(1.0, h, t):Translate(0, 0, 0.5), { castShadows = false })
        pb:Add("sel", BoxGeometry(t, h, 1.0):Translate(-0.5, 0, 0), { castShadows = false })
        pb:Add("sel", BoxGeometry(t, h, 1.0):Translate(0.5, 0, 0), { castShadows = false })
        local node = root:CreateChild("FrontBBQSelector")
        PropBuilder.Attach(node, pb:Build(), { sel = selMat })
        node:SetDeepEnabled(false)
        st.selectorNode = node
    end
    local ringMat = SolidMat(nil, Color(1.0, 0.78, 0.36, 1.0), 0.45, 0.0, Color(2.0, 1.1, 0.3, 1.0))
    st.openRingMat = ringMat
    do
        local pb = PropBuilder.new()
        pb:Add("ring", TorusGeometry(0.42, 0.020, 8, 40):ApplyQuaternion(QX(90)), { castShadows = false })
        pb:Add("ring", TorusGeometry(0.30, 0.009, 6, 36):ApplyQuaternion(QX(90)), { castShadows = false })
        local node = root:CreateChild("FrontBBQOpenRing")
        node.position = Vector3(FrontBBQProps.START_X, FLOOR_Y + 0.022, FrontBBQProps.START_Z)
        PropBuilder.Attach(node, pb:Build(), { ring = ringMat })
        st.openRingNode = node
    end

    -- ===== 动态：顾客模型池（12 个，覆盖等餐/取餐/吃饭/离店）=====
    for i = 1, CUSTOMER_POOL_SIZE do
        local node = root:CreateChild("Customer" .. i)
        local sm = node:CreateComponent("StaticModel")
        -- 每个槽位一份独立材质，便于分别驱动走路相位
        local walkMat = CustomerWalkMat(st.customerTexPaths[1], 0.82)
        st.customerSlotMats[i] = walkMat
        st.customerSlotGender[i] = 1
        sm:SetModel(st.customerModels[1])
        sm:SetMaterial(walkMat or st.customerMats[1])
        sm.castShadows = true
        node:SetDeepEnabled(false)
        st.customerNodes[i] = node
    end

    print("[FrontBBQProps] 3D 道具与贴图材质已就绪：生串盒 / 8 炉位串模型（每炉位最多 4 支） / 装盘位 / A-B-C 自取窗 / 按铃 / 3D 顾客")
end

-- ===== 对外操作接口 =====

---@param slotIndex integer
---@param kind string|nil
---@param count? integer 这一炉位放的串数（1..4，默认 1）
function FrontBBQProps.ShowSlotSkewer(slotIndex, kind, count)
    local st = S()
    if st == nil then return end
    local set = st.slotNodes[slotIndex]
    if set == nil then return end
    local skewerSet = st.slotSkewers[slotIndex]
    local n = math.max(1, math.min(SLOT_BATCH_VISUAL, count or 1))
    for k, node in pairs(set) do
        local children = skewerSet and skewerSet[k] or nil
        if k == kind then
            node.position = Vector3(FrontBBQProps.SLOT_X[slotIndex], GRILL_Y, FrontBBQProps.SLOT_Z)
            node.rotation = Quaternion.IDENTITY
            node.scale = Vector3(1.0, 1.0, 1.0)
            if children ~= nil then
                for j = 1, SLOT_BATCH_VISUAL do
                    local sn = children[j]
                    if sn ~= nil then
                        if j <= n then
                            sn.position = Vector3((j - (n + 1) * 0.5) * SLOT_BATCH_SPACING, 0, 0)
                            sn:SetDeepEnabled(true)
                        else
                            sn:SetDeepEnabled(false)
                        end
                    end
                end
            end
        elseif children ~= nil then
            for j = 1, SLOT_BATCH_VISUAL do
                local sn = children[j]
                if sn ~= nil then sn:SetDeepEnabled(false) end
            end
        end
    end
end

---@param slotIndex integer
---@param kind string|nil
---@return Node|nil
function FrontBBQProps.GetSlotNode(slotIndex, kind)
    local st = S()
    if st == nil or kind == nil then return nil end
    local set = st.slotNodes[slotIndex]
    return set and set[kind] or nil
end

---@param slotIndex integer
---@param kind string
---@param tint Color
---@param roughness number
---@param emissive Color
function FrontBBQProps.SetSlotTint(slotIndex, kind, tint, roughness, emissive)
    local st = S()
    if st == nil then return end
    local mat = st.slotMeatMats[slotIndex] and st.slotMeatMats[slotIndex][kind]
    if mat == nil then return end
    mat:SetShaderParameter("MatDiffColor", Variant(tint))
    mat:SetShaderParameter("Roughness", Variant(roughness))
    mat:SetShaderParameter("MatEmissiveColor", Variant(emissive))
end

---@param lane integer
---@param kinds string[] 已起串的串种类顺序（最多 6 个）
function FrontBBQProps.SetTraySkewers(lane, kinds)
    local st = S()
    if st == nil then return end
    local tray = st.trayNodes[lane]
    if tray == nil then return end
    for pos = 1, TRAY_SKEWER_SLOTS do
        local want = kinds[pos]
        for kind, node in pairs(tray.skewers[pos]) do
            node:SetDeepEnabled(kind == want)
        end
    end
end

---@param lane integer
---@param visible boolean
function FrontBBQProps.SetTrayVisible(lane, visible)
    local st = S()
    if st == nil then return end
    local tray = st.trayNodes[lane]
    if tray ~= nil then
        tray.node:SetDeepEnabled(visible)
    end
end

---@param lane integer
---@return Node|nil
function FrontBBQProps.GetTrayNode(lane)
    local st = S()
    return st and st.trayNodes[lane] and st.trayNodes[lane].node or nil
end

--- 把顾客端回桌上的餐盘放到桌面/吧台，并显示这一单烤好的串
---@param trayIndex integer 1..8（直接用订单号）
---@param x number
---@param y number
---@param z number
---@param kinds string[]
function FrontBBQProps.PlaceDinerTray(trayIndex, x, y, z, kinds)
    local st = S()
    if st == nil then return end
    local tray = st.dinerTrays[trayIndex]
    if tray == nil then return end
    local node = tray.node
    node.position = Vector3(x, y, z)
    node.rotation = Quaternion.IDENTITY
    node.scale = Vector3(1.0, 1.0, 1.0)
    node:SetDeepEnabled(true)
    for pos = 1, TRAY_SKEWER_SLOTS do
        local want = kinds[pos]
        for kind, sn in pairs(tray.skewers[pos]) do
            sn:SetDeepEnabled(kind == want)
        end
    end
end

---@param trayIndex integer
function FrontBBQProps.HideDinerTray(trayIndex)
    local st = S()
    if st == nil then return end
    local tray = st.dinerTrays[trayIndex]
    if tray ~= nil then
        tray.node:SetDeepEnabled(false)
    end
end

---@param bayIndex integer
---@param lane integer|nil 1=A 2=B 3=C；nil 隐藏
---@param orderNum integer|nil
function FrontBBQProps.SetBayFlag(bayIndex, lane, orderNum)
    local st = S()
    if st == nil then return end
    local node = st.flagNodes[bayIndex]
    if node == nil then return end
    if lane == nil or orderNum == nil or orderNum < 1 or orderNum > 8 then
        node:SetDeepEnabled(false)
        return
    end
    local L = ({ "A", "B", "C" })[lane]
    if st.flagMats[L] ~= nil then
        local flip = node:GetChild("Front")
        local back = node:GetChild("Back")
        local smF = flip and flip:GetComponent("StaticModel") or nil
        local smB = back and back:GetComponent("StaticModel") or nil
        if smF ~= nil then smF:SetMaterial(st.flagMatsFlip[L][orderNum]) end
        if smB ~= nil then smB:SetMaterial(st.flagMats[L][orderNum]) end
    end
    node:SetDeepEnabled(true)
end

---@param bayIndex integer
---@param r number
---@param g number
---@param b number
---@param power number
function FrontBBQProps.SetBayGlow(bayIndex, r, g, b, power)
    local st = S()
    if st == nil then return end
    local mat = st.bayGlowMats[bayIndex]
    if mat == nil then return end
    mat:SetShaderParameter("MatDiffColor", Variant(Color(0.25 + 0.75 * r, 0.25 + 0.75 * g, 0.25 + 0.75 * b, 1.0)))
    local k = power * 0.55
    mat:SetShaderParameter("MatEmissiveColor", Variant(Color(r * k, g * k, b * k, 1.0)))
end

---@param x number
---@param y number
---@param z number
---@param w number 宽（X）
---@param d number 深（Z）
---@param visible boolean
function FrontBBQProps.SetSelector(x, y, z, w, d, visible)
    local st = S()
    if st == nil then return end
    local node = st.selectorNode
    if node == nil then return end
    if not visible then
        node:SetDeepEnabled(false)
        return
    end
    node:SetDeepEnabled(true)
    node.position = Vector3(x, y, z)
    node.scale = Vector3(w, 1.0, d)
end

---@param visible boolean
function FrontBBQProps.SetOpenRingVisible(visible)
    local st = S()
    if st == nil then return end
    if st.openRingNode ~= nil then
        st.openRingNode:SetDeepEnabled(visible)
    end
end

---@return Node|nil
function FrontBBQProps.GetOpenRingNode()
    local st = S()
    return st and st.openRingNode or nil
end

--- 取顾客节点并设置外观与位置
---@param poolIndex integer 1..4
---@param gender integer 1=男 2=女
---@param x number
---@param z number
---@param yaw number 模型前向（+X）转到目标方向后的弧度，按 FaceDir 计算
---@param visible boolean
---@param bob number 走路上下起伏
---@param lean number 走路左右微晃（弧度）
---@param walkPhase? number 走路循环相位（弧度）
---@param walkAmount? number 走路动画权重 0..1
---@param floorY? number 顾客脚下地面高度（默认店内地面 FLOOR_Y）
---@param sitAmount? number 坐下程度 0..1（1 = 坐在座位）
---@param seatTop? number 座位座面高度（坐下时身体高度基准）
function FrontBBQProps.SetCustomer(poolIndex, gender, x, z, yaw, visible, bob, lean, walkPhase, walkAmount, floorY, sitAmount, seatTop)
    local st = S()
    if st == nil then return end
    local node = st.customerNodes[poolIndex]
    if node == nil then return end
    if not visible then
        node:SetDeepEnabled(false)
        return
    end
    node:SetDeepEnabled(true)
    local g = (gender == 2) and 2 or 1
    local sit = math.max(0.0, math.min(1.0, sitAmount or 0.0))
    local sm = node:GetComponent("StaticModel")
    if sm ~= nil then
        local walkMat = st.customerSlotMats[poolIndex]
        if walkMat ~= nil then
            if st.customerSlotGender[poolIndex] ~= g then
                st.customerSlotGender[poolIndex] = g
                ApplyCustomerTexture(walkMat, st.customerTexPaths[g])
            end
            if sm.model ~= st.customerModels[g] then
                sm:SetModel(st.customerModels[g])
            end
            if sm:GetMaterial(0) ~= walkMat then
                sm:SetMaterial(walkMat)
            end
            walkMat:SetShaderParameter("walk_phase", Variant(walkPhase or 0.0))
            walkMat:SetShaderParameter("walk_amount", Variant(walkAmount or 0.0))
            walkMat:SetShaderParameter("sit_amount", Variant(sit))
        elseif sm.model ~= st.customerModels[g] then
            sm:SetModel(st.customerModels[g])
            sm:SetMaterial(st.customerMats[g])
        end
    end
    local h = CUSTOMER_HEIGHTS[g]
    local standY = (floorY or FLOOR_Y) + h * 0.5
    -- 坐下时把髋部放到座面略上方：node.y = 座面高 + 髋部余量 + 模型髋部偏移
    local seatedY = (seatTop or FLOOR_Y) + 0.04 + 0.02 * h
    local y = standY + (seatedY - standY) * sit + (bob or 0.0)
    node.position = Vector3(x, y, z)
    node.scale = Vector3(h, h, h)
    node.rotation = QY(math.deg(yaw)) * QZ(math.deg(lean or 0.0))
end

--- 模型默认正面朝 +X（脚尖朝 +X）；把朝向 (dx, dz) 转为 Y 轴旋转角（弧度）。
---@param dx number
---@param dz number
---@return number
function FrontBBQProps.FaceDir(dx, dz)
    local len = math.sqrt(dx * dx + dz * dz)
    if len < 1e-5 then
        return 0.0
    end
    return math.atan2(-dz / len, dx / len)
end

---@return integer
function FrontBBQProps.CustomerHeight(gender)
    return (gender == 2) and CUSTOMER_HEIGHTS[2] or CUSTOMER_HEIGHTS[1]
end

--- 每帧的通用呼吸动画：开局光圈、选中框闪动、铃铛归位
---@param time number
function FrontBBQProps.UpdateAmbient(time)
    local st = S()
    if st == nil then return end
    if st.openRingNode ~= nil and st.openRingNode:IsEnabled() then
        local s = 1.0 + 0.035 * math.sin(time * 3.2)
        st.openRingNode.scale = Vector3(s, 1.0, s)
        if st.openRingMat ~= nil then
            local k = 0.78 + 0.22 * math.sin(time * 3.2)
            st.openRingMat:SetShaderParameter("MatEmissiveColor", Variant(Color(2.0 * k, 1.1 * k, 0.3 * k, 1.0)))
        end
    end
end

--- 铃铛被按下时的小弹跳
---@param bayIndex integer
---@param t number 0..1
function FrontBBQProps.SetBellBounce(bayIndex, t)
    local st = S()
    if st == nil then return end
    local node = st.bellNodes[bayIndex]
    if node == nil then return end
    local rest = st.bellRest[bayIndex]
    local up = math.sin(math.pi * math.min(1.0, math.max(0.0, t))) * 0.018
    node.position = Vector3(rest.x, rest.y + up, rest.z)
end

return FrontBBQProps
