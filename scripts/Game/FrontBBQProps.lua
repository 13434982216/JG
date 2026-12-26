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
FrontBBQProps.CLEAN_STACK_X = 2.86
FrontBBQProps.CLEAN_STACK_Z = -7.48
FrontBBQProps.BAY_X = { 2.98, 3.50, 4.02 }
FrontBBQProps.BAY_Z = -6.93
FrontBBQProps.BAY_TOP = 1.649
FrontBBQProps.BAY_STAND_Z = -5.50
FrontBBQProps.START_X = 0.0
FrontBBQProps.START_Z = -8.25
-- 酒水台：前台吧台左端（出票位旁、烤炉同侧），面向顾客与玩家
FrontBBQProps.DRINK_X = { -4.24, -3.86, -3.48, -3.10 }  -- 扎啤 / 白酒 / 红酒 / 威士忌
FrontBBQProps.DRINK_Z = -7.08
FrontBBQProps.DRINK_TOP = BAR_TOP       -- 前台吧台台面顶面高度
FrontBBQProps.DRINK_KINDS = { "beer", "baijiu", "wine", "whiskey" }
-- 餐盘回收台：门口右侧靠墙，顾客吃完把餐盘端到这里
FrontBBQProps.TRAY_RETURN_X = 1.75
FrontBBQProps.TRAY_RETURN_Z = 2.52
FrontBBQProps.TRAY_RETURN_TOP = FLOOR_Y + 0.86
FrontBBQProps.TRAY_RETURN_STAND_X = 1.50
FrontBBQProps.TRAY_RETURN_STAND_Z = 2.02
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
        -- 朝向严格由椅心指向桌心 (tx - cx, tz - cz)：右桌过道椅在桌左 (-d) 面朝 +X，左桌过道椅在桌右 (+d) 面朝 -X
        local chairs = {
            { x = tx - (tx > 0 and d or -d), z = tz, dx = (tx > 0) and 1 or -1, dz = 0 },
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
    "51c12deaac074882bdca9f4afcd0bd8d", -- 1. 蓝夹克小哥
    "30c94588db7a4e5785ea51070113566e", -- 2. 白开衫女生
    "0ba6b260bf9543dab8708309ff90d87e", -- 3. 加班上班族小哥
    "ef3e71d4766b4300b99b5f010d893c19", -- 4. 街头潮男卫衣哥
    "e2a951956997421190d22cfc3e00e828", -- 5. 酷飒皮衣女生
    "9d8d882a572147628d28071761a45d5b", -- 6. 元气贝雷帽学生妹
    "a592f365667543b4b1b4991069bd8bc8", -- 7. 热情烧烤大叔
}
local CUSTOMER_HEIGHTS = { 1.76, 1.62, 1.77, 1.79, 1.67, 1.58, 1.74 }
-- A-pose 生成的新顾客（3..7）自然下垂收臂弧度，避免双臂僵硬外张；老顾客（1..2）原姿已贴身传 0
local CUSTOMER_ARM_DROPS = { 0.0, 0.0, 0.30, 0.28, 0.32, 0.30, 0.28 }
FrontBBQProps.CUSTOMER_VARIANT_COUNT = #CUSTOMER_IDS

-- 漫画描边参数（深靛墨线，呼应 AnimeUI 粗描边配色，隔着吧台看也有清晰手绘漫画轮廓）
local CUSTOMER_OUTLINE_THICKNESS = 0.0044
local CUSTOMER_OUTLINE_COLOR = Color(0.10, 0.07, 0.17, 0.90)
local CUSTOMER_OUTLINE_ZBIAS = 0.028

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

--- 带顶点走路动画 + 漫画卡渲描边的顾客材质（静态模型无骨骼，由 CustomerWalk.shader 做摆腿摆臂与 Toon 渲染）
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
    m:SetShaderParameter("roughness_value", Variant(rough or 0.85))
    m:SetShaderParameter("walk_phase", Variant(0.0))
    m:SetShaderParameter("walk_amount", Variant(0.0))
    m:SetShaderParameter("sit_amount", Variant(0.0))
    m:SetShaderParameter("toon_softness", Variant(0.055))
    m:SetShaderParameter("color_boost", Variant(1.16))
    m:SetShaderParameter("ambient_lift", Variant(0.045))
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

-- ===== 烤串贴图（局部：签子沿 Z 轴，签柄在 -Z，签尖在 +Z）=====
-- 生串 / 熟串两张写实照片贴图，由 BBQSkewer.shader 按 cook 参数混合，平面镂空显示
local SKEWER_RAW_TEX = {
    lamb     = "image/front_bbq/edited_bbq_skewer_lamb_raw_20261224104959.png",
    wing     = "image/front_bbq/edited_bbq_skewer_wing_raw_20261224105024.png",
    bun      = "image/front_bbq/edited_bbq_skewer_bun_raw_20261224105048.png",
    gluten   = "image/front_bbq/edited_bbq_skewer_gluten_raw_20261225020150.png",
    sausage  = "image/front_bbq/edited_bbq_skewer_sausage_raw_20261225020214.png",
    eggplant = "image/front_bbq/edited_bbq_skewer_eggplant_raw_20261225020238.png",
    squid    = "image/front_bbq/edited_bbq_skewer_squid_raw_20261225020305.png",
    shrimp   = "image/front_bbq/edited_bbq_skewer_shrimp_raw_20261225020335.png",
    chive    = "image/front_bbq/edited_bbq_skewer_chive_raw_20261225020403.png",
}
local SKEWER_COOKED_TEX = {
    lamb     = "image/front_bbq/bbq_skewer_lamb_cooked_20261224104911.png",
    wing     = "image/front_bbq/bbq_skewer_wing_cooked_20261224104911.png",
    bun      = "image/front_bbq/bbq_skewer_bun_cooked_20261224104912.png",
    gluten   = "image/front_bbq/bbq_skewer_gluten_cooked_v2_20261225020049.png",
    sausage  = "image/front_bbq/bbq_skewer_sausage_cooked_v2_20261225020048.png",
    eggplant = "image/front_bbq/bbq_skewer_eggplant_cooked_20261225015956.png",
    squid    = "image/front_bbq/bbq_skewer_squid_cooked_20261225015954.png",
    shrimp   = "image/front_bbq/bbq_skewer_shrimp_cooked_v2_20261225020051.png",
    chive    = "image/front_bbq/bbq_skewer_chive_cooked_20261225015956.png",
}
local KINDS = { "lamb", "wing", "bun", "gluten", "sausage", "eggplant", "squid", "shrimp", "chive" }
local SKEWER_RAW_ROUGH = {
    lamb = 0.62, wing = 0.58, bun = 0.78,
    gluten = 0.66, sausage = 0.52, eggplant = 0.58,
    squid = 0.45, shrimp = 0.42, chive = 0.64,
}
local SKEWER_PLANE_W = 0.326
local SKEWER_PLANE_H = 0.58

--- 烤串贴图材质：生/熟两张贴图 + 镂空，支持烤制进度与烤焦染色
---@param rawPath string
---@param cookedPath string
---@param rough number
---@param emissive? Color
---@param cook? number 0 生 ~ 1 熟
---@return Material
local function SkewerMat(rawPath, cookedPath, rough, emissive, cook)
    local m = Material:new()
    if not m:SetSurfaceShader("Shaders/BLGL/BBQSkewer.shader") then
        -- 兜底：shader 加载失败时退回普通贴图材质
        return TexturedMat(cookedPath, rough, emissive)
    end
    local rawTex = cache:GetResource("Texture2D", rawPath)
    local cookedTex = cache:GetResource("Texture2D", cookedPath)
    m:SetSurfaceTexture("raw_map", rawTex or cookedTex)
    m:SetSurfaceTexture("cooked_map", cookedTex or rawTex)
    m:SetShaderParameter("cook", Variant(cook or 0.0))
    m:SetShaderParameter("tint", Variant(Color(1, 1, 1, 1)))
    local e = emissive or Color(0, 0, 0, 1)
    m:SetShaderParameter("emission", Variant(Vector3(e.r, e.g, e.b)))
    m:SetShaderParameter("roughness_value", Variant(rough or 0.55))
    m:SetShaderParameter("alpha_threshold", Variant(0.35))
    return m
end

-- ===== 每类烤串的共享平面模型（供炉位 / 托盘 / 生串盒重复使用）=====
---@type table<string, Model>
local skewerModels_ = {}

---@param root Node
local function BuildSkewerProps(root)
    local _ = root
    for _, kind in ipairs(KINDS) do
        -- PlaneGeometry 默认朝 -Z：绕 X 转 +90° 平躺朝上，图片顶端（签尖）朝 +Z
        skewerModels_[kind] = PlaneGeometry(SKEWER_PLANE_W, SKEWER_PLANE_H)
            :ApplyQuaternion(QX(90)):ToModel()
    end
end

--- 给节点挂一根指定种类的烤串（贴图材质）
---@param node Node
---@param kind string
---@param mat Material
---@return Node
local function AttachSkewer(node, kind, mat)
    local mdl = skewerModels_[kind]
    if mdl ~= nil then
        local sm = node:CreateComponent("StaticModel")
        sm:SetModel(mdl)
        sm:SetMaterial(mat)
        sm.castShadows = true
    end
    return node
end

-- ===== 酒水（4 种酒）：杯装酒共享模型 + 酒水台瓶子/酒头 =====
local DRINK_KINDS = FrontBBQProps.DRINK_KINDS
local DRINK_GLASS_MATS = { "glassCup", "beerLiquid", "baijiuLiquid", "wineLiquid", "whiskeyLiquid", "foam", "ice" }

---@type table<string, { prop: table, mats: table<string, Material> }>
local drinkProps_ = {}

--- 往任意 PropBuilder 里加一只指定酒的酒杯（原点在杯底中心）
---@param b PropBuilder
---@param kind string
---@param x number
---@param y number
---@param z number
local function AddDrinkGlassParts(b, kind, x, y, z)
    b:Push(Vector3(x, y, z))
    if kind == "beer" then
        -- 扎啤杯：厚底玻璃杯 + 琥珀酒液 + 白色泡沫 + 杯把
        b:Add("glassCup", CylinderGeometry(0.036, 0.031, 0.135, 16):Translate(0, 0.0675, 0))
        b:Add("glassCup", CylinderGeometry(0.040, 0.038, 0.014, 16):Translate(0, 0.007, 0))
        b:Add("beerLiquid", CylinderGeometry(0.031, 0.029, 0.100, 16):Translate(0, 0.056, 0))
        b:Add("foam", SphereGeometry(1.0, 14, 8):Scale(0.034, 0.014, 0.034):Translate(0, 0.110, 0))
        b:Add("glassCup", TorusGeometry(0.022, 0.005, 6, 14):ApplyQuaternion(QX(90)):Translate(0.042, 0.070, 0))
    elseif kind == "baijiu" then
        -- 白酒小杯：薄玻璃 + 清亮酒液
        b:Add("glassCup", CylinderGeometry(0.026, 0.021, 0.072, 16):Translate(0, 0.036, 0))
        b:Add("baijiuLiquid", CylinderGeometry(0.021, 0.019, 0.044, 14):Translate(0, 0.025, 0))
    elseif kind == "wine" then
        -- 红酒杯：杯座 + 杯梗 + 杯肚 + 红酒
        b:Add("glassCup", CylinderGeometry(0.030, 0.032, 0.006, 16):Translate(0, 0.003, 0))
        b:Add("glassCup", CylinderGeometry(0.0045, 0.0045, 0.060, 8):Translate(0, 0.036, 0))
        b:Add("glassCup", CylinderGeometry(0.036, 0.014, 0.072, 16):Translate(0, 0.102, 0))
        b:Add("wineLiquid", CylinderGeometry(0.030, 0.019, 0.040, 16):Translate(0, 0.086, 0))
    elseif kind == "whiskey" then
        -- 威士忌古典杯：矮直杯 + 琥珀酒液 + 冰块
        b:Add("glassCup", CylinderGeometry(0.036, 0.032, 0.086, 16):Translate(0, 0.043, 0))
        b:Add("glassCup", CylinderGeometry(0.038, 0.036, 0.012, 16):Translate(0, 0.006, 0))
        b:Add("whiskeyLiquid", CylinderGeometry(0.031, 0.030, 0.042, 16):Translate(0, 0.031, 0))
        b:Add("ice", ChamferBoxGeometry(0.020, 0.020, 0.020, 0.003)
            :ApplyQuaternion(QY(18)):Translate(0.006, 0.052, 0.004))
    end
    b:Pop()
end

--- 往静态 PropBuilder 里加酒水台的酒瓶（原点在瓶底中心）
---@param b PropBuilder
---@param kind string
---@param x number
---@param y number
---@param z number
local function AddDrinkBottleParts(b, kind, x, y, z)
    b:Push(Vector3(x, y, z))
    if kind == "baijiu" then
        -- 白瓷白酒瓶 + 红标红盖
        b:Add("bottleWhite", CylinderGeometry(0.046, 0.046, 0.16, 16):Translate(0, 0.08, 0))
        b:Add("bottleWhite", CylinderGeometry(0.020, 0.046, 0.055, 16):Translate(0, 0.1875, 0))
        b:Add("bottleWhite", CylinderGeometry(0.017, 0.017, 0.075, 12):Translate(0, 0.2525, 0))
        b:Add("capRed", CylinderGeometry(0.019, 0.019, 0.022, 12):Translate(0, 0.301, 0))
        b:Add("labelRed", CylinderGeometry(0.0475, 0.0475, 0.060, 16):Translate(0, 0.085, 0))
    elseif kind == "wine" then
        -- 深红玻璃红酒瓶 + 米色酒标 + 红锡帽
        b:Add("bottleWineRed", CylinderGeometry(0.039, 0.039, 0.17, 16):Translate(0, 0.085, 0))
        b:Add("bottleWineRed", CylinderGeometry(0.016, 0.039, 0.055, 16):Translate(0, 0.1975, 0))
        b:Add("bottleWineRed", CylinderGeometry(0.015, 0.015, 0.075, 12):Translate(0, 0.2625, 0))
        b:Add("capRed", CylinderGeometry(0.017, 0.017, 0.036, 12):Translate(0, 0.318, 0))
        b:Add("labelCream", CylinderGeometry(0.0405, 0.0405, 0.078, 16):Translate(0, 0.095, 0))
    elseif kind == "whiskey" then
        -- 琥珀棕威士忌瓶 + 米色酒标 + 黑盖
        b:Add("bottleWhiskey", CylinderGeometry(0.047, 0.047, 0.15, 16):Translate(0, 0.075, 0))
        b:Add("bottleWhiskey", CylinderGeometry(0.020, 0.047, 0.055, 16):Translate(0, 0.1775, 0))
        b:Add("bottleWhiskey", CylinderGeometry(0.019, 0.019, 0.060, 12):Translate(0, 0.235, 0))
        b:Add("dark", CylinderGeometry(0.022, 0.022, 0.026, 12):Translate(0, 0.278, 0))
        b:Add("labelCream", CylinderGeometry(0.0485, 0.0485, 0.070, 16):Translate(0, 0.082, 0))
    end
    b:Pop()
end

--- 生啤酒头：底座 + 黄铜立柱 + 横臂出酒嘴 + 酒把
---@param b PropBuilder
---@param x number
---@param y number
---@param z number
local function AddBeerTapParts(b, x, y, z)
    b:Push(Vector3(x, y, z))
    b:Add("steelDark", CylinderGeometry(0.050, 0.056, 0.020, 16):Translate(0, 0.010, 0))
    b:Add("brass", CylinderGeometry(0.022, 0.026, 0.27, 14):Translate(0, 0.155, 0))
    b:Add("brass", CylinderGeometry(0.018, 0.018, 0.13, 12):ApplyQuaternion(QX(90)):Translate(0, 0.285, 0.06))
    b:Add("brass", CylinderGeometry(0.013, 0.011, 0.055, 12):Translate(0, 0.255, 0.122))
    b:Add("brass", CylinderGeometry(0.016, 0.016, 0.030, 12):Translate(0, 0.292, -0.028))
    b:Add("dark", ChamferBoxGeometry(0.036, 0.115, 0.032, 0.008):Translate(0, 0.355, -0.028))
    b:Pop()
end

--- 建 4 种酒杯的共享模型（托盘 / 顾客桌上重复实例化）
---@param mats table<string, Material>
local function BuildDrinkProps(mats)
    drinkProps_ = {}
    local used = {}
    for _, name in ipairs(DRINK_GLASS_MATS) do used[name] = mats[name] end
    for _, kind in ipairs(DRINK_KINDS) do
        local b = PropBuilder.new()
        AddDrinkGlassParts(b, kind, 0, 0, 0)
        drinkProps_[kind] = { prop = b:Build(), mats = used }
    end
end

---@param node Node
---@param kind string
local function AttachDrinkProp(node, kind)
    local dp = drinkProps_[kind]
    if dp == nil then return end
    PropBuilder.Attach(node, dp.prop, dp.mats)
end

-- ===== 对外状态 =====
---@class FrontBBQPropsState
---@field root Node
---@field mats table<string, Material>
---@field cookedTrayMats table<string, Material>
---@field slotContainers table<integer, Node>
---@field slotSkewers table<integer, Node[]>
---@field slotMeatMats table<integer, table<string, Material>>
---@field trayNodes table<integer, { node: Node, skewers: Node[], drinks: table<integer, table<string, Node>> }>
---@field dinerTrays table<integer, { node: Node, skewers: Node[], drinks: table<integer, table<string, Node>> }>
---@field flagNodes table<integer, Node>
---@field flagMats table<string, table<integer, Material>>
---@field flagMatsFlip table<string, table<integer, Material>>
---@field bellNodes table<integer, Node>
---@field bayGlowNodes table<integer, Node>
---@field bayGlowMats table<integer, Material>
---@field drinkGlowNodes table<integer, Node>
---@field drinkGlowMats table<integer, Material>
---@field customerNodes table<integer, Node>
---@field customerModels table<integer, Model>
---@field customerMats table<integer, Material>
---@field customerSlotMats table<integer, Material|nil>
---@field customerSlotGender table<integer, integer>
---@field customerTexPaths table<integer, string>
---@field customerNormScale table<integer, number>
---@field customerFootOffset table<integer, number>
---@field selectorNode Node
---@field openRingNode Node
---@field selectorMat Material
---@field openRingMat Material
---@field passTrayMat Material
---@field trayPaperMat Material
---@field trayWoodMat Material
---@field bellRest table<integer, Vector3>
---@field staticNode Node
---@field rawStockNodes table<string, Node[]>
---@field rawEmptyPads table<string, Node>
---@field drinkStockVisuals table<string, { bottles: Node[], glass?: Node, liquidNode?: Node, foamNode?: Node, liquidBaseY?: number, liquidMaxH?: number }>
---@field seatedSharedMats table<string, Material>
---@field cleanStackNodes Node[]
local state_ = nil ---@type FrontBBQPropsState|nil

---@return FrontBBQPropsState|nil
local function S()
    return state_
end

---@param scene Scene
---@param root Node
---@param opts? table 酒架酒瓶复用选项：decalMaterial（酒标图集材质）/ addBottle(builder,x,baseY,z,kind)
function FrontBBQProps.Build(scene, root, opts)
    local _ = scene
    state_ = {
        root = root,
        mats = {},
        cookedTrayMats = {},
        slotContainers = {},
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
        drinkGlowNodes = {},
        drinkGlowMats = {},
        customerNodes = {},
        customerModels = {},
        customerMats = {},
        customerSlotMats = {},
        customerSlotGender = {},
        customerTexPaths = {},
        bellRest = {},
        rawStockNodes = {},
        rawEmptyPads = {},
        drinkStockVisuals = {},
        seatedSharedMats = {},
        cleanStackNodes = {},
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
    -- 酒水材质：透明玻璃杯 + 四色酒液 + 酒瓶/酒标
    mats["glassCup"] = SolidMat("glassCup", Color(0.72, 0.86, 0.92, 0.35), 0.08, 0.15, nil, true)
    mats["beerLiquid"] = SolidMat("beerLiquid", Color(0.86, 0.50, 0.10, 1.0), 0.22, 0.0, Color(0.14, 0.06, 0.01, 1.0))
    mats["baijiuLiquid"] = SolidMat("baijiuLiquid", Color(0.90, 0.96, 0.98, 0.72), 0.05, 0.0, nil, true)
    mats["wineLiquid"] = SolidMat("wineLiquid", Color(0.42, 0.03, 0.06, 1.0), 0.18, 0.0, Color(0.05, 0.004, 0.008, 1.0))
    mats["whiskeyLiquid"] = SolidMat("whiskeyLiquid", Color(0.62, 0.28, 0.05, 1.0), 0.16, 0.0, Color(0.09, 0.035, 0.005, 1.0))
    mats["foam"] = SolidMat("foam", Color(0.96, 0.94, 0.88, 1.0), 0.65, 0.0)
    mats["ice"] = SolidMat("ice", Color(0.86, 0.94, 0.98, 0.62), 0.10, 0.0, nil, true)
    mats["bottleWhite"] = SolidMat("bottleWhite", Color(0.88, 0.86, 0.80, 1.0), 0.28, 0.0)
    mats["bottleWineRed"] = SolidMat("bottleWineRed", Color(0.07, 0.018, 0.028, 1.0), 0.08, 0.05)
    mats["bottleWhiskey"] = SolidMat("bottleWhiskey", Color(0.22, 0.09, 0.03, 1.0), 0.08, 0.05)
    mats["labelRed"] = SolidMat("labelRed", Color(0.55, 0.08, 0.08, 1.0), 0.55, 0.0)
    mats["labelCream"] = SolidMat("labelCream", Color(0.88, 0.80, 0.62, 1.0), 0.60, 0.0)
    mats["capRed"] = SolidMat("capRed", Color(0.62, 0.08, 0.06, 1.0), 0.35, 0.0)
    -- 酒架同款酒瓶材质（与 HouseScene 酒柜一致；瓶型与酒标贴花直接复用酒架的构建器）
    mats["bottleDark"] = SolidMat("bottleDark", Color(0.014, 0.022, 0.018, 1.0), 0.06, 0.0)
    mats["foilWine"] = SolidMat("foilWine", Color(0.20, 0.03, 0.04, 1.0), 0.40, 0.0)
    mats["bottleBrown"] = SolidMat("bottleBrown", Color(0.14, 0.055, 0.016, 1.0), 0.07, 0.0)
    mats["grillBody"] = SolidMat("grillBody", Color(0.075, 0.065, 0.065, 1.0), 0.38, 0.62)
    mats["bottleClear"] = SolidMat("bottleClear", Color(0.72, 0.80, 0.76, 0.30), 0.06, 0.0, nil, true)
    mats["foilGold"] = SolidMat("foilGold", Color(0.72, 0.55, 0.22, 1.0), 0.30, 0.0)
    if opts ~= nil and opts.decalMaterial ~= nil then
        mats["decal"] = opts.decalMaterial
    end
    BuildDrinkProps(mats)

    -- 生串贴图材质（生串盒用，cook=0 显示生串贴图，使用中性柔和补光保持羊肉鲜红、大虾青透、韭菜翠绿、馒头雪白不发灰）与餐盘共享熟串材质（cook=1）
    for _, kind in ipairs(KINDS) do
        local rough = SKEWER_RAW_ROUGH[kind] or 0.60
        mats["raw_" .. kind] = SkewerMat(SKEWER_RAW_TEX[kind], SKEWER_COOKED_TEX[kind], rough,
            Color(0.11, 0.10, 0.09, 1.0), 0.0)
        st.cookedTrayMats[kind] = SkewerMat(SKEWER_RAW_TEX[kind], SKEWER_COOKED_TEX[kind], 0.46,
            Color(0.10, 0.04, 0.015, 1.0), 1.0)
    end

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
    -- 酒水台标牌（平贴台面朝上，自发光稍强保证暗处可读）与餐盘回收牌（朝 -Z：同样 flipv）
    for _, kind in ipairs(DRINK_KINDS) do
        mats["drinkSign_" .. kind] = SignMat("image/front_bbq/drink_sign_" .. kind .. "_flipv.png", 0.55,
            Color(0.42, 0.34, 0.22, 1.0))
    end
    mats["trayReturnSign"] = SignMat("image/front_bbq/tray_return_sign_flipv.png", 0.55,
        Color(0.07, 0.09, 0.08, 1.0))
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

    -- 顾客模型与材质（三视图贴图，动态支持全部 7 位外观，并按真实包围盒自动对齐身高与脚底）
    st.customerNormScale = {}
    st.customerFootOffset = {}
    for gi = 1, #CUSTOMER_IDS do
        local id = CUSTOMER_IDS[gi]
        local mdl = cache:GetResource("Model", "model/" .. id .. "/Meshes/" .. id .. ".mdl")
        st.customerModels[gi] = mdl --[[@as Model]]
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
        st.customerNormScale[gi] = 1.0 / rawH
        st.customerFootOffset[gi] = -minY / rawH
        local texPath = "model/" .. id .. "/Textures/" .. id .. "_00_D.jpg"
        st.customerTexPaths[gi] = texPath
        st.customerMats[gi] = TexturedMat(texPath, 0.85, Color(0.06, 0.05, 0.045, 1.0))
    end

    -- ===== 静态结构合并 =====
    local sb = PropBuilder.new()

    -- ---- 三个生串订单盒（矮台阶左端，内部 9 种烧烤生串改为下方动态库存节点实时增减）----
    local rawKinds = {
        { "lamb", "sausage", "gluten" },
        { "wing", "eggplant", "shrimp" },
        { "squid", "chive", "bun" },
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
        -- 盒内两根精致木分隔条（清晰隔开左/中/右 3 个独立分格，又不遮挡饱满生串侧面）
        Box(sb, "woodLight", x - 0.056, TIER_TOP + 0.214, z, 0.008, 0.028, 0.40)
        Box(sb, "woodLight", x + 0.056, TIER_TOP + 0.214, z, 0.008, 0.028, 0.40)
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
    -- 左边：出票机（矮台阶左端，紧邻生串盒；原前台左端让位给酒水台）
    local PR_X, PR_Z, PR_BASE = -4.02, TIER_Z - 0.04, TIER_TOP
    CBox(sb, "steelDark", PR_X, PR_BASE + 0.11, PR_Z, 0.32, 0.22, 0.28, 0.016)
    Box(sb, "dark", PR_X, PR_BASE + 0.135, PR_Z - 0.142, 0.16, 0.014, 0.012)
    Box(sb, "printerLed", PR_X - 0.10, PR_BASE + 0.205, PR_Z - 0.13, 0.035, 0.016, 0.014)
    Box(sb, "paper", PR_X, PR_BASE + 0.10, PR_Z - 0.148, 0.11, 0.13, 0.006)
    Box(sb, "paper", PR_X + 0.06, PR_BASE + 0.20, PR_Z - 0.07, 0.12, 0.008, 0.18)

    -- ---- 前台吧台左端：酒水台（4 个出酒位，面向顾客、与烤炉同侧；瓶身与酒液随实时库存动态增减）----
    local DX = FrontBBQProps.DRINK_X
    local DZ = FrontBBQProps.DRINK_Z
    local DTop = FrontBBQProps.DRINK_TOP
    for i, kind in ipairs(DRINK_KINDS) do
        local x = DX[i]
        -- 不锈钢滴水盘 + 车道色细条（玩家在北侧：靠玩家一侧留给平贴标牌）
        CBox(sb, "steel", x, DTop + 0.008, DZ, 0.32, 0.016, 0.14, 0.004)
        local accent = ({ beer = "laneB", baijiu = "laneC", wine = "laneA", whiskey = "brass" })[kind]
        Box(sb, accent, x, DTop + 0.017, DZ - 0.068, 0.28, 0.004, 0.012)
        if kind == "beer" then
            AddBeerTapParts(sb, x - 0.088, DTop + 0.016, DZ - 0.005)
            -- 透明玻璃精酿储酒罐外壳（金属底座 + 顶盖 + 玻璃筒 + 4 道液位刻度环；内部酒液和奶盖随库存实时升降）
            local tx = x + 0.002
            local tz = DZ + 0.004
            local ty = DTop + 0.016
            Cyl(sb, "brass", 0.056, 0.060, 0.018, 16, tx, ty + 0.009, tz)
            Cyl(sb, "glassCup", 0.050, 0.050, 0.245, 18, tx, ty + 0.018 + 0.1225, tz)
            -- 4 道极细黄铜刻度环（25% / 50% / 75% / 100%），让每倒 1 杯 / 买 1 包的液位变化一眼可见
            for q = 1, 3 do
                local ry = ty + 0.020 + 0.215 * (q * 0.25)
                sb:Add("brass", TorusGeometry(0.0515, 0.0022, 6, 18):Translate(tx, ry, tz), { castShadows = false })
            end
            Cyl(sb, "brass", 0.054, 0.054, 0.016, 16, tx, ty + 0.018 + 0.245 + 0.008, tz)
            sb:Add("brass", SphereGeometry(0.016, 10, 8):Translate(tx, ty + 0.018 + 0.245 + 0.022, tz), { castShadows = true })
        end
    end

    -- ---- 餐盘回收台（门口右侧靠墙）----
    local rx, rz, rtop = FrontBBQProps.TRAY_RETURN_X, FrontBBQProps.TRAY_RETURN_Z, FrontBBQProps.TRAY_RETURN_TOP
    CBox(sb, "steel", rx, rtop - 0.02, rz, 0.96, 0.04, 0.50, 0.008)
    local legH = rtop - 0.04 - FLOOR_Y
    for _, dx in ipairs({ -0.44, 0.44 }) do
        for _, dz in ipairs({ -0.20, 0.20 }) do
            Cyl(sb, "steelDark", 0.022, 0.022, legH, 10, rx + dx, FLOOR_Y + legH * 0.5, rz + dz)
        end
    end
    CBox(sb, "steelDark", rx, FLOOR_Y + 0.22, rz, 0.88, 0.025, 0.44, 0.006)
    -- 背板：挂「餐盘回收」标牌
    CBox(sb, "wood", rx, rtop + 0.26, rz + 0.235, 0.96, 0.52, 0.04, 0.008)

    local staticNode = root:CreateChild("FrontBBQStatic")
    PropBuilder.Attach(staticNode, sb:Build(), mats)
    st.staticNode = staticNode

    -- ===== 动态食材库存实体 1：三个生串盒内 9 种生串（还原经典烧烤摊「竖插立放」饱满串束！严格等比零压扁、前低后高分格簇插、绝不穿前方高吧台！）=====
    local rawStockRoot = root:CreateChild("RawSkewerStockVisuals")
    local emptyPadModel = BoxGeometry(0.096, 0.006, 0.37):ToModel()
    local emptyPadMat = SolidMat("rawEmptyWarn", Color(0.58, 0.10, 0.10, 1.0), 0.55, 0.0, Color(0.32, 0.03, 0.03, 1.0))
    -- 100% 原始宽高比等比缩放，竖插立在各自独立木分格内，饱满肥美且绝不越格遮挡空槽
    local rawUniformScale = {
        lamb = 0.78, sausage = 0.76, gluten = 0.76,
        wing = 0.74, eggplant = 0.74, shrimp = 0.66,
        squid = 0.76, chive = 0.76, bun = 0.72,
    }
    for i = 1, 3 do
        local bx = FrontBBQProps.RAW_X[i]
        local bz = FrontBBQProps.RAW_Z
        for k = 1, 3 do
            local kind = rawKinds[i][k]
            local colX = bx + (k - 2) * 0.112
            -- 独立分格缺货警示底板（仅当该食材库存 == 0 时显示，一眼看出哪一格已经见底）
            local pad = rawStockRoot:CreateChild("RawEmptyPad_" .. kind)
            pad.position = Vector3(colX, TIER_TOP + 0.209, bz)
            local psm = pad:CreateComponent("StaticModel")
            psm:SetModel(emptyPadModel)
            psm:SetMaterial(emptyPadMat)
            psm.castShadows = false
            pad:SetDeepEnabled(false)
            st.rawEmptyPads[kind] = pad

            local list = {} ---@type Node[]
            local mdl = skewerModels_[kind] ---@type Model
            local mat = mats["raw_" .. kind]
            local sc = rawUniformScale[kind] or 0.75
            -- 每格最多 12 根分 3 排（前/中/后）× 4 根竖插立放：全部落在玩家侧露天区（z <= -7.48），远离高吧台木板（-7.40）零穿模！
            for idx = 1, 12 do
                local row = math.floor((idx - 1) / 4) -- 0=前排, 1=中排, 2=后排
                local slot = (idx - 1) % 4            -- 0..3（该排横向 4 根小扇形立插）
                local side = (slot % 2 == 0) and -1 or 1
                local span = (slot - 1.5) / 1.5       -- -1 .. +1
                local ox = span * 0.015 + (row - 1) * 0.003
                local oz = -0.145 + row * 0.044 + (slot % 2) * 0.010
                local oy = TIER_TOP + 0.252 + row * 0.022 + (slot % 2) * 0.008
                local sn = rawStockRoot:CreateChild(string.format("RawStock_%s_%d", kind, idx))
                sn.position = Vector3(colX + ox, oy, bz + oz)
                -- 绕 X 轴负向高挺竖插（78°~70°），正面直迎吧台后玩家视线，微带自然扇形散落角
                sn.rotation = QY(span * 10.0 + (row - 1) * 4.0)
                    * QX(-78.0 + row * 4.0 + side * 1.5)
                    * QZ(span * 3.5)
                sn.scale = Vector3(sc, sc, sc)
                local sm = sn:CreateComponent("StaticModel")
                if mdl ~= nil then
                    sm:SetModel(mdl)
                end
                if mat ~= nil then
                    sm:SetMaterial(mat)
                end
                sm.castShadows = true
                list[idx] = sn
            end
            st.rawStockNodes[kind] = list
        end
    end

    -- ===== 动态食材库存实体 2：酒水台 4 种酒水（扎啤实时液位罐 + 3 款瓶装酒每台 8 瓶 1:1 双排瓶阵）=====
    local drinkStockRoot = root:CreateChild("DrinkStockVisuals")
    local beerLiqModel = CylinderGeometry(0.044, 0.044, 1.0, 16):Translate(0, 0.5, 0):ToModel()
    local beerFoamModel = CylinderGeometry(0.0445, 0.0445, 0.022, 16):Translate(0, 0.011, 0):ToModel()
    -- 8 瓶严格落在每座酒水台宽度(±0.14m)与吧台深度内，前排 4 瓶 + 后排 4 瓶错落排开、绝不碰相邻工位
    local bottleOffsets = {
        { dx = -0.108, dz = -0.015, yaw =   4.0 }, -- 前排 1（主力）
        { dx = -0.036, dz = -0.015, yaw =  -6.0 }, -- 前排 2
        { dx =  0.036, dz = -0.015, yaw =   8.0 }, -- 前排 3
        { dx = -0.125, dz =  0.068, yaw = -12.0 }, -- 后排 1
        { dx = -0.048, dz =  0.072, yaw =  10.0 }, -- 后排 2
        { dx =  0.028, dz =  0.070, yaw =  -8.0 }, -- 后排 3
        { dx =  0.104, dz =  0.066, yaw =  14.0 }, -- 后排 4
        { dx =  0.092, dz =  0.145, yaw =  -5.0 }, -- 顶排补货位
    }
    for i, kind in ipairs(DRINK_KINDS) do
        local x = DX[i]
        local entry = { bottles = {} }
        if kind == "beer" then
            local tx = x + 0.002
            local tz = DZ + 0.004
            local baseY = DTop + 0.016 + 0.020
            local maxH = 0.215
            local liqNode = drinkStockRoot:CreateChild("BeerTankLiquid")
            liqNode.position = Vector3(tx, baseY, tz)
            liqNode.scale = Vector3(1.0, maxH * 0.5, 1.0)
            local lsm = liqNode:CreateComponent("StaticModel")
            lsm:SetModel(beerLiqModel)
            lsm:SetMaterial(mats["beerLiquid"])
            lsm.castShadows = false

            local foamNode = drinkStockRoot:CreateChild("BeerTankFoam")
            foamNode.position = Vector3(tx, baseY + maxH * 0.5, tz)
            local fsm = foamNode:CreateComponent("StaticModel")
            fsm:SetModel(beerFoamModel)
            fsm:SetMaterial(mats["foam"])
            fsm.castShadows = false

            local glassNode = drinkStockRoot:CreateChild("BeerCounterGlass")
            glassNode.position = Vector3(x + 0.098, DTop + 0.016, DZ + 0.004)
            AttachDrinkProp(glassNode, "beer")

            entry.liquidNode = liqNode
            entry.foamNode = foamNode
            entry.liquidBaseY = baseY
            entry.liquidMaxH = maxH
            entry.glass = glassNode
        else
            local shelfKind = ({ wine = "red", baijiu = "baijiu", whiskey = "whiskey" })[kind]
            local bBuild = PropBuilder.new()
            if opts ~= nil and opts.addBottle ~= nil then
                opts.addBottle(bBuild, 0, 0, 0, shelfKind, 0.0)
            else
                AddDrinkBottleParts(bBuild, kind, 0, 0, 0)
            end
            local bottleProp = bBuild:Build()
            for bi, off in ipairs(bottleOffsets) do
                local bn = drinkStockRoot:CreateChild(string.format("DrinkBottle_%s_%d", kind, bi))
                bn.position = Vector3(x + off.dx, DTop + 0.016, DZ + off.dz)
                bn.rotation = QY(off.yaw)
                PropBuilder.Attach(bn, bottleProp, mats)
                entry.bottles[bi] = bn
            end
            local glassNode = drinkStockRoot:CreateChild("DrinkCounterGlass_" .. kind)
            glassNode.position = Vector3(x + 0.092, DTop + 0.016, DZ - 0.008)
            AttachDrinkProp(glassNode, kind)
            entry.glass = glassNode
        end
        st.drinkStockVisuals[kind] = entry
    end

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
    -- 酒水台标牌：平贴在前台台面靠玩家一侧（文字朝上、顶端朝顾客侧 +Z）
    for i, kind in ipairs(DRINK_KINDS) do
        local node = root:CreateChild("DrinkSign_" .. kind)
        node.position = Vector3(FrontBBQProps.DRINK_X[i], FrontBBQProps.DRINK_TOP + 0.004,
            FrontBBQProps.DRINK_Z - 0.215)
        node.rotation = QX(90)
        local sm = node:CreateComponent("StaticModel")
        sm:SetModel(PlaneGeometry(0.32, 0.105):ToModel())
        sm:SetMaterial(mats["drinkSign_" .. kind])
        sm.castShadows = false
    end
    -- 餐盘回收台标牌（顾客从南侧看：朝 -Z，用 flipv 图）
    do
        local holder = root:CreateChild("TrayReturnSign")
        holder.position = Vector3(FrontBBQProps.TRAY_RETURN_X, FrontBBQProps.TRAY_RETURN_TOP + 0.28,
            FrontBBQProps.TRAY_RETURN_Z + 0.212)
        AddSignPlane(holder, "Front", mats["trayReturnSign"], 0.52, 0.26, 0, 0, 0, false)
    end

    -- ===== 动态：8 个炉位（每格 1 组 4 支复用节点，上炉时按食材切换材质，支持全部 9 种烤串）=====
    for si = 1, #FrontBBQProps.SLOT_X do
        st.slotMeatMats[si] = {}
        for _, kind in ipairs(KINDS) do
            st.slotMeatMats[si][kind] = SkewerMat(SKEWER_RAW_TEX[kind], SKEWER_COOKED_TEX[kind], 0.62,
                Color(0.05, 0.02, 0.01, 1.0), 0.0)
        end
        local container = root:CreateChild(string.format("Slot%d", si))
        container.position = Vector3(FrontBBQProps.SLOT_X[si], GRILL_Y, TIER_Z)
        local skewers = {} ---@type Node[]
        local defaultMat = st.slotMeatMats[si]["lamb"]
        for j = 1, SLOT_BATCH_VISUAL do
            local sn = container:CreateChild(string.format("Skewer%d", j))
            sn.position = Vector3((j - (SLOT_BATCH_VISUAL + 1) * 0.5) * SLOT_BATCH_SPACING, 0, 0)
            AttachSkewer(sn, "lamb", defaultMat)
            sn:SetDeepEnabled(false)
            skewers[j] = sn
        end
        st.slotContainers[si] = container
        st.slotSkewers[si] = skewers
    end

    -- ===== 动态：餐盘（装盘位/端在手里/取餐口共用 + 顾客端回桌上/回收台的餐盘）=====
    -- 托盘左侧 6 个烤串位，右侧 2 个酒水位（一单最多 2 杯酒）
    local TRAY_DRINK_SLOTS = 2
    local TRAY_DRINK_OFFSETS = {
        { x = 0.094, z = -0.095 },
        { x = 0.094, z = 0.072 },
    }
    ---@param name string
    ---@param lane integer|nil 传入 1..3 时带对应车道色条，nil 为桌上餐盘（不带色条）
    ---@return Node, Node[], table<integer, table<string, Node>>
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
        local skewers = {} ---@type Node[]
        local defaultCookedMat = st.cookedTrayMats["lamb"]
        for pos = 1, TRAY_SKEWER_SLOTS do
            local sn = node:CreateChild(string.format("TraySkewer%d", pos))
            -- 串位整体左移并收紧间距，给右侧两杯酒留位置
            local xoff = (pos - (TRAY_SKEWER_SLOTS + 1) * 0.5) * 0.036 - 0.050
            sn.position = Vector3(xoff, 0.052 + (pos % 2) * 0.004, -0.02 + ((pos % 3) - 1) * 0.012)
            AttachSkewer(sn, "lamb", defaultCookedMat)
            sn:SetDeepEnabled(false)
            skewers[pos] = sn
        end
        local drinks = {}
        for slot = 1, TRAY_DRINK_SLOTS do
            drinks[slot] = {}
            for _, kind in ipairs(DRINK_KINDS) do
                local dn = node:CreateChild(string.format("TrayDrink%d_%s", slot, kind))
                dn.position = Vector3(TRAY_DRINK_OFFSETS[slot].x, 0.028, TRAY_DRINK_OFFSETS[slot].z)
                AttachDrinkProp(dn, kind)
                dn:SetDeepEnabled(false)
                drinks[slot][kind] = dn
            end
        end
        return node, skewers, drinks
    end

    for lane = 1, 3 do
        local node, skewers, drinks = BuildTrayNode("PassTray" .. lane, lane)
        st.trayNodes[lane] = { node = node, skewers = skewers, drinks = drinks }
    end
    for i = 1, DINER_TRAY_COUNT do
        local node, skewers, drinks = BuildTrayNode("DinerTray" .. i, nil)
        st.dinerTrays[i] = { node = node, skewers = skewers, drinks = drinks }
    end

    -- ===== 动态：前台干净备用餐盘摞（与 PlateStock 1:1 联动，用完实时见底！）=====
    do
        local padNode = root:CreateChild("CleanStackPad")
        padNode.position = Vector3(FrontBBQProps.CLEAN_STACK_X, TIER_TOP + 0.004, FrontBBQProps.CLEAN_STACK_Z)
        local padPb = PropBuilder.new()
        CBox(padPb, "steelDark", 0, 0.003, 0, 0.34, 0.006, 0.44, 0.003)
        PropBuilder.Attach(padNode, padPb:Build(), { steelDark = mats["steelDark"] })

        local stackPb = PropBuilder.new()
        CBox(stackPb, "woodLight", 0, 0.011, 0, 0.30, 0.022, 0.42, 0.008)
        CBox(stackPb, "woodLight", -0.140, 0.024, 0, 0.022, 0.026, 0.42, 0.006)
        CBox(stackPb, "woodLight", 0.140, 0.024, 0, 0.022, 0.026, 0.42, 0.006)
        CBox(stackPb, "woodLight", 0, 0.024, -0.202, 0.30, 0.026, 0.022, 0.006)
        CBox(stackPb, "woodLight", 0, 0.024, 0.202, 0.30, 0.026, 0.022, 0.006)
        stackPb:Add("paper", BoxGeometry(0.258, 0.004, 0.378):Translate(0, 0.024, 0),
            { color = Color.WHITE, castShadows = false })
        local stackProp = stackPb:Build()
        local stackMats = { woodLight = st.trayWoodMat, paper = st.trayPaperMat }
        for si = 1, 8 do
            local sn = root:CreateChild("CleanStackPlate" .. si)
            sn.position = Vector3(
                FrontBBQProps.CLEAN_STACK_X,
                TIER_TOP + 0.008 + (si - 1) * 0.028,
                FrontBBQProps.CLEAN_STACK_Z)
            sn.rotation = QY(((si % 3) - 1) * 2.5)
            PropBuilder.Attach(sn, stackProp, stackMats)
            sn:SetDeepEnabled(false)
            st.cleanStackNodes[si] = sn
        end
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

    -- ===== 动态：酒水台状态灯条（待接酒/倒酒中/洒了）=====
    for i = 1, #DRINK_KINDS do
        local gm = SolidMat(nil, Color(0.5, 0.5, 0.5, 1.0), 0.45, 0.0, Color(0.2, 0.2, 0.2, 1.0))
        st.drinkGlowMats[i] = gm
        local pb = PropBuilder.new()
        pb:Add("glow", BoxGeometry(0.28, 0.016, 0.012), { castShadows = false })
        local node = root:CreateChild("DrinkGlow" .. i)
        node.position = Vector3(FrontBBQProps.DRINK_X[i], FrontBBQProps.DRINK_TOP + 0.020,
            FrontBBQProps.DRINK_Z - 0.068)
        PropBuilder.Attach(node, pb:Build(), { glow = gm })
        st.drinkGlowNodes[i] = node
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

    -- ===== 动态：顾客模型池（12 个，覆盖等餐/取餐/吃饭/离店；启用漫画风法线外拓描边）=====
    for i = 1, CUSTOMER_POOL_SIZE do
        local node = root:CreateChild("Customer" .. i)
        local sm = node:CreateComponent("StaticModel")
        -- 每个槽位一份独立材质，便于分别驱动走路相位
        local walkMat = CustomerWalkMat(st.customerTexPaths[1], 0.85)
        st.customerSlotMats[i] = walkMat
        st.customerSlotGender[i] = 1
        sm:SetModel(st.customerModels[1])
        sm:SetMaterial(walkMat or st.customerMats[1])
        sm.castShadows = true
        -- 漫画深靛墨色描边（由 CustomerWalk.shader 的 render_mode outline 驱动）
        sm:SetOutlineEnabled(true)
        sm:SetOutlineThickness(CUSTOMER_OUTLINE_THICKNESS)
        sm:SetOutlineColor(CUSTOMER_OUTLINE_COLOR)
        sm:SetOutlineZBias(CUSTOMER_OUTLINE_ZBIAS)
        node:SetDeepEnabled(false)
        st.customerNodes[i] = node
    end

    print("[FrontBBQProps] 3D 道具与贴图材质已就绪：9 种烧烤食材 / 生串盒 / 8 炉位串模型 / 装盘位 / A-B-C 自取窗 / 按铃 / "
        .. "4 种酒水台（扎啤·白酒·红酒·威士忌） / 餐盘回收台 / 3D 顾客")
end

-- ===== 对外操作接口 =====

---@param slotIndex integer
---@param kind string|nil
---@param count? integer 这一炉位放的串数（1..4，默认 1）
function FrontBBQProps.ShowSlotSkewer(slotIndex, kind, count)
    local st = S()
    if st == nil then return end
    local container = st.slotContainers[slotIndex]
    local children = st.slotSkewers[slotIndex]
    if container == nil or children == nil then return end
    local mat = (kind ~= nil) and st.slotMeatMats[slotIndex] and st.slotMeatMats[slotIndex][kind] or nil
    local mdl = (kind ~= nil) and skewerModels_[kind] or nil
    if kind == nil or mat == nil or mdl == nil then
        for j = 1, SLOT_BATCH_VISUAL do
            local sn = children[j]
            if sn ~= nil then sn:SetDeepEnabled(false) end
        end
        return
    end
    local n = math.max(1, math.min(SLOT_BATCH_VISUAL, count or 1))
    container.position = Vector3(FrontBBQProps.SLOT_X[slotIndex], GRILL_Y, FrontBBQProps.SLOT_Z)
    container.rotation = Quaternion.IDENTITY
    container.scale = Vector3(1.0, 1.0, 1.0)
    for j = 1, SLOT_BATCH_VISUAL do
        local sn = children[j]
        if sn ~= nil then
            if j <= n then
                sn.position = Vector3((j - (n + 1) * 0.5) * SLOT_BATCH_SPACING, 0, 0)
                local sm = sn:GetComponent("StaticModel") --[[@as StaticModel]]
                if sm ~= nil then
                    if sm.model ~= mdl then sm:SetModel(mdl) end
                    if sm:GetMaterial(0) ~= mat then sm:SetMaterial(mat) end
                end
                sn:SetDeepEnabled(true)
            else
                sn:SetDeepEnabled(false)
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
    return st.slotContainers[slotIndex]
end

---@param slotIndex integer
---@param kind string
---@param tint Color
---@param roughness number
---@param emissive Color
---@param cook? number 0 生 ~ 1 熟
function FrontBBQProps.SetSlotTint(slotIndex, kind, tint, roughness, emissive, cook)
    local st = S()
    if st == nil then return end
    local mat = st.slotMeatMats[slotIndex] and st.slotMeatMats[slotIndex][kind]
    if mat == nil then return end
    mat:SetShaderParameter("tint", Variant(Color(tint.r, tint.g, tint.b, 1.0)))
    mat:SetShaderParameter("roughness_value", Variant(roughness))
    mat:SetShaderParameter("emission", Variant(Vector3(emissive.r, emissive.g, emissive.b)))
    if cook ~= nil then
        mat:SetShaderParameter("cook", Variant(cook))
    end
end

local TRAY_DRINK_SLOT_COUNT = 2

---@param st FrontBBQPropsState
---@param skewers Node[]
---@param kinds string[]|nil
local function ApplyTraySkewers(st, skewers, kinds)
    for pos = 1, TRAY_SKEWER_SLOTS do
        local sn = skewers[pos]
        if sn ~= nil then
            local want = kinds and kinds[pos] or nil
            local mdl = want and skewerModels_[want] or nil
            local mat = want and st.cookedTrayMats[want] or nil
            if mdl ~= nil and mat ~= nil then
                local sm = sn:GetComponent("StaticModel") --[[@as StaticModel]]
                if sm ~= nil then
                    if sm.model ~= mdl then sm:SetModel(mdl) end
                    if sm:GetMaterial(0) ~= mat then sm:SetMaterial(mat) end
                end
                sn:SetDeepEnabled(true)
            else
                sn:SetDeepEnabled(false)
            end
        end
    end
end

---@param tray { skewers: Node[], drinks: table<integer, table<string, Node>> }
---@param kinds string[]|nil
---@param drinks string[]|nil
local function ApplyTrayItems(tray, kinds, drinks)
    local st = S()
    if st == nil then return end
    ApplyTraySkewers(st, tray.skewers, kinds)
    for slot = 1, TRAY_DRINK_SLOT_COUNT do
        local want = drinks and drinks[slot] or nil
        for kind, node in pairs(tray.drinks[slot]) do
            node:SetDeepEnabled(kind == want)
        end
    end
end

---@param lane integer
---@param kinds string[] 已起串的串种类顺序（最多 6 个）
function FrontBBQProps.SetTraySkewers(lane, kinds)
    local st = S()
    if st == nil then return end
    local tray = st.trayNodes[lane]
    if tray == nil then return end
    ApplyTraySkewers(st, tray.skewers, kinds)
end

---@param lane integer
---@param drinks string[] 已倒好的酒顺序（最多 2 杯）
function FrontBBQProps.SetTrayDrinks(lane, drinks)
    local st = S()
    if st == nil then return end
    local tray = st.trayNodes[lane]
    if tray == nil then return end
    for slot = 1, TRAY_DRINK_SLOT_COUNT do
        local want = drinks[slot]
        for kind, node in pairs(tray.drinks[slot]) do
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

--- 把顾客的餐盘放到指定位置（走路端在手里 / 吃饭放桌上），并显示串与酒
---@param trayIndex integer 1..8（直接用订单号）
---@param x number
---@param y number
---@param z number
---@param kinds string[]
---@param drinks? string[]
---@param yaw? number 餐盘绕 Y 轴旋转角（弧度，端在手里时跟随顾客朝向）
function FrontBBQProps.PlaceDinerTray(trayIndex, x, y, z, kinds, drinks, yaw)
    local st = S()
    if st == nil then return end
    local tray = st.dinerTrays[trayIndex]
    if tray == nil then return end
    local node = tray.node
    node.position = Vector3(x, y, z)
    node.rotation = Quaternion(math.deg(yaw or 0.0), Vector3.UP)
    node.scale = Vector3(1.0, 1.0, 1.0)
    node:SetDeepEnabled(true)
    ApplyTrayItems(tray, kinds, drinks)
end

--- 顾客吃完把空餐盘放到回收台上（按订单号叠成两摞）
---@param trayIndex integer 1..8
function FrontBBQProps.PlaceReturnedTray(trayIndex)
    local st = S()
    if st == nil then return end
    local tray = st.dinerTrays[trayIndex]
    if tray == nil then return end
    local idx = math.max(1, trayIndex) - 1
    local col = math.floor(idx / 4)
    local level = idx % 4
    local x = FrontBBQProps.TRAY_RETURN_X + ((col == 0) and -0.20 or 0.20)
    local y = FrontBBQProps.TRAY_RETURN_TOP + 0.018 + level * 0.052
    local node = tray.node
    node.position = Vector3(x, y, FrontBBQProps.TRAY_RETURN_Z)
    node.rotation = Quaternion.IDENTITY
    node.scale = Vector3(1.0, 1.0, 1.0)
    node:SetDeepEnabled(true)
    ApplyTrayItems(tray, {}, {})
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

---@param trayIndex integer
---@return Vector3|nil
function FrontBBQProps.GetDinerTrayPos(trayIndex)
    local st = S()
    if st == nil then return nil end
    local tray = st.dinerTrays[trayIndex]
    if tray == nil or not tray.node:IsEnabled() then return nil end
    return tray.node.position
end

---@param stationIndex integer 1..4
---@param r number
---@param g number
---@param b number
---@param power number
function FrontBBQProps.SetDrinkGlow(stationIndex, r, g, b, power)
    local st = S()
    if st == nil then return end
    local mat = st.drinkGlowMats[stationIndex]
    if mat == nil then return end
    mat:SetShaderParameter("MatDiffColor", Variant(Color(0.25 + 0.75 * r, 0.25 + 0.75 * g, 0.25 + 0.75 * b, 1.0)))
    local k = power * 0.55
    mat:SetShaderParameter("MatEmissiveColor", Variant(Color(r * k, g * k, b * k, 1.0)))
end

---@param bayIndex integer
---@param lane integer|nil 1=A 2=B 3=C；nil 隐藏
---@param orderNum integer|nil
function FrontBBQProps.SetBayFlag(bayIndex, lane, orderNum)
    local st = S()
    if st == nil then return end
    local node = st.flagNodes[bayIndex]
    if node == nil then return end
    if lane == nil or orderNum == nil or orderNum < 1 then
        node:SetDeepEnabled(false)
        return
    end
    local flagNum = ((math.floor(orderNum) - 1) % 8) + 1
    local L = ({ "A", "B", "C" })[lane]
    if st.flagMats[L] ~= nil then
        local flip = node:GetChild("Front")
        local back = node:GetChild("Back")
        local smF = flip and flip:GetComponent("StaticModel") or nil
        local smB = back and back:GetComponent("StaticModel") or nil
        if smF ~= nil then smF:SetMaterial(st.flagMatsFlip[L][flagNum]) end
        if smB ~= nil then smB:SetMaterial(st.flagMats[L][flagNum]) end
    end
    node:SetDeepEnabled(true)
end

--- 同步前台矮台阶右侧的 3D 干净备用餐盘摞（1:1 对应全店可用干净盘数）
---@param count integer
function FrontBBQProps.SyncCleanPlateStack(count)
    local st = S()
    if st == nil or st.cleanStackNodes == nil then return end
    local n = math.max(0, math.floor(count or 0))
    for i = 1, #st.cleanStackNodes do
        local sn = st.cleanStackNodes[i]
        if sn ~= nil then
            sn:SetDeepEnabled(i <= n)
        end
    end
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
    local count = #CUSTOMER_IDS
    local g = ((math.max(1, math.floor(gender or 1)) - 1) % count) + 1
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
            walkMat:SetShaderParameter("arm_drop", Variant(CUSTOMER_ARM_DROPS[g] or 0.0))
            -- 动态营业顾客就座时也错落混搭：部分端坐、部分手肘搭桌、部分双手趴桌，更显鲜活
            local dynLean = ({ 0.0, 1.0, 0.58, 1.0, 0.0, 0.85 })[((poolIndex - 1) % 6) + 1] or 0.0
            walkMat:SetShaderParameter("lean_table", Variant(dynLean))
        elseif sm.model ~= st.customerModels[g] then
            sm:SetModel(st.customerModels[g])
            sm:SetMaterial(st.customerMats[g])
        end
    end
    local h = CUSTOMER_HEIGHTS[g] or 1.70
    local normScale = (st.customerNormScale and st.customerNormScale[g]) or 1.0
    local footOff = (st.customerFootOffset and st.customerFootOffset[g]) or 0.5
    local standY = (floorY or FLOOR_Y) + h * footOff
    -- 坐下时把髋部放到座面略上方：node.y = 座面高 + 髋部余量 + 模型髋部偏移
    local seatedY = (seatTop or FLOOR_Y) + 0.04 + 0.02 * h
    local y = standY + (seatedY - standY) * sit + (bob or 0.0)
    local sc = h * normScale
    node.position = Vector3(x, y, z)
    node.scale = Vector3(sc, sc, sc)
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

---@param gender integer
---@return number
function FrontBBQProps.CustomerHeight(gender)
    local count = #CUSTOMER_IDS
    local g = ((math.max(1, math.floor(gender or 1)) - 1) % count) + 1
    return CUSTOMER_HEIGHTS[g] or 1.70
end

--- 在任意位置生成一位完整就座的 3D 顾客（共享 7×3 坐姿材质 + 漫画描边，支持端坐/微倾/双手趴桌多种姿态）
---@param parent Node
---@param name string
---@param variant integer 1..7 外观编号
---@param x number
---@param z number
---@param yaw number 朝向弧度（0 = +X，π/2 = -Z，π = -X，-π/2 = +Z）
---@param seatTop number 椅面/凳面顶高度（米）
---@param leanTable? number 伏案趴桌程度 0.0（端坐）.. 1.0（双手趴桌），默认 0.0
---@return Node|nil node
---@return number baseY
function FrontBBQProps.AttachSeatedCustomer(parent, name, variant, x, z, yaw, seatTop, leanTable)
    local st = S()
    if st == nil or parent == nil then
        return nil, seatTop
    end
    local count = #CUSTOMER_IDS
    local g = ((math.max(1, math.floor(variant or 1)) - 1) % count) + 1
    local mdl = st.customerModels[g]
    if mdl == nil then
        return nil, seatTop
    end

    -- 量化为 -30（后靠）/ 0（端坐）/ 90（前倾热聊）三档共享材质，海量满座零额外贴图开销且绝无手臂扭曲
    local leanVal = math.max(-0.35, math.min(1.0, leanTable or 0.0))
    local poseBucket = (leanVal >= 0.45) and 90 or ((leanVal <= -0.15) and -30 or 0)
    local realLean = poseBucket * 0.01
    local matKey = string.format("%d_%d", g, poseBucket)

    local mat = st.seatedSharedMats[matKey]
    if mat == nil then
        mat = CustomerWalkMat(st.customerTexPaths[g], 0.85)
        if mat ~= nil then
            mat:SetShaderParameter("walk_phase", Variant(0.0))
            mat:SetShaderParameter("walk_amount", Variant(0.0))
            mat:SetShaderParameter("sit_amount", Variant(1.0))
            mat:SetShaderParameter("arm_drop", Variant(CUSTOMER_ARM_DROPS[g] or 0.0))
            mat:SetShaderParameter("lean_table", Variant(realLean))
            st.seatedSharedMats[matKey] = mat
        else
            mat = st.customerMats[g]
        end
    end

    local node = parent:CreateChild(name)
    local sm = node:CreateComponent("StaticModel")
    sm:SetModel(mdl)
    sm:SetMaterial(mat)
    sm.castShadows = true
    sm:SetOutlineEnabled(true)
    sm:SetOutlineThickness(CUSTOMER_OUTLINE_THICKNESS)
    sm:SetOutlineColor(CUSTOMER_OUTLINE_COLOR)
    sm:SetOutlineZBias(CUSTOMER_OUTLINE_ZBIAS)

    local h = CUSTOMER_HEIGHTS[g] or 1.70
    local normScale = (st.customerNormScale and st.customerNormScale[g]) or 1.0
    local seatedY = (seatTop or FLOOR_Y) + 0.04 + 0.02 * h
    local sc = h * normScale
    node.position = Vector3(x, seatedY, z)
    node.scale = Vector3(sc, sc, sc)
    node.rotation = QY(math.deg(yaw))
    return node, seatedY
end

---@class DynamicCustomerHandle
---@field node Node
---@field mat Material|nil
---@field variant integer
---@field height number
---@field normScale number
---@field footOff number
---@field leanTable number

--- 创建一位可自由行走、转身、坐下、起身的独立 3D 动态顾客（供后厨堂食顾客等外部模块复用完整步态与卡通描边）
---@param parent Node
---@param name string
---@param variant integer 1..7 外观编号
---@param leanTable? number 坐下时的身体前倾程度（0.0 端坐 .. 0.9 前倾）
---@return DynamicCustomerHandle|nil
function FrontBBQProps.CreateDynamicCustomer(parent, name, variant, leanTable)
    local st = S()
    if st == nil or parent == nil then
        return nil
    end
    local count = #CUSTOMER_IDS
    local g = ((math.max(1, math.floor(variant or 1)) - 1) % count) + 1
    local mdl = st.customerModels[g]
    if mdl == nil then
        return nil
    end
    local mat = CustomerWalkMat(st.customerTexPaths[g], 0.85)
    if mat ~= nil then
        mat:SetShaderParameter("arm_drop", Variant(CUSTOMER_ARM_DROPS[g] or 0.0))
        mat:SetShaderParameter("lean_table", Variant(leanTable or 0.35))
    end
    local node = parent:CreateChild(name)
    local sm = node:CreateComponent("StaticModel")
    sm:SetModel(mdl)
    sm:SetMaterial(mat or st.customerMats[g])
    sm.castShadows = true
    sm:SetOutlineEnabled(true)
    sm:SetOutlineThickness(CUSTOMER_OUTLINE_THICKNESS)
    sm:SetOutlineColor(CUSTOMER_OUTLINE_COLOR)
    sm:SetOutlineZBias(CUSTOMER_OUTLINE_ZBIAS)
    node:SetDeepEnabled(true)
    return {
        node = node,
        mat = mat,
        variant = g,
        height = CUSTOMER_HEIGHTS[g] or 1.70,
        normScale = (st.customerNormScale and st.customerNormScale[g]) or 1.0,
        footOff = (st.customerFootOffset and st.customerFootOffset[g]) or 0.5,
        leanTable = leanTable or 0.35,
    }
end

--- 每帧更新独立动态顾客的位置、朝向、步态与坐姿
---@param h DynamicCustomerHandle|nil
---@param x number
---@param z number
---@param yaw number
---@param visible boolean
---@param bob number
---@param lean number
---@param walkPhase number
---@param walkAmount number
---@param floorY number
---@param sitAmount number
---@param seatTop number
function FrontBBQProps.UpdateDynamicCustomer(h, x, z, yaw, visible, bob, lean, walkPhase, walkAmount, floorY, sitAmount, seatTop)
    if h == nil or h.node == nil then return end
    if not visible then
        h.node:SetDeepEnabled(false)
        return
    end
    h.node:SetDeepEnabled(true)
    local sit = math.max(0.0, math.min(1.0, sitAmount or 0.0))
    if h.mat ~= nil then
        h.mat:SetShaderParameter("walk_phase", Variant(walkPhase or 0.0))
        h.mat:SetShaderParameter("walk_amount", Variant(walkAmount or 0.0))
        h.mat:SetShaderParameter("sit_amount", Variant(sit))
        h.mat:SetShaderParameter("arm_drop", Variant(CUSTOMER_ARM_DROPS[h.variant] or 0.0))
        h.mat:SetShaderParameter("lean_table", Variant(h.leanTable or 0.35))
    end
    local standY = (floorY or FLOOR_Y) + h.height * h.footOff
    local seatedY = (seatTop or FLOOR_Y) + 0.04 + 0.02 * h.height
    local y = standY + (seatedY - standY) * sit + (bob or 0.0)
    local sc = h.height * h.normScale
    h.node.position = Vector3(x, y, z)
    h.node.scale = Vector3(sc, sc, sc)
    h.node.rotation = QY(math.deg(yaw)) * QZ(math.deg(lean or 0.0))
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

--- 按实时库存同步前台 3D 食材实体（真正 1:1 实体显示，采购多少就多多少、用了多少就少多少）：
---   · 3 个生串盒内 9 种生串：0→空槽见底，1..24 串严格 1:1 逐根增减（24+ 串满盒 3 层堆叠）；
---   · 4 座酒水台：扎啤玻璃罐琥珀液位与白沫按 20 杯满罐高灵敏升降；白酒/红酒/威士忌 0..8 瓶严格 1:1 逐瓶增减。
---@param getStockFn fun(key: string): integer
---@param getMaxFn fun(key: string): integer
function FrontBBQProps.SyncStockVisuals(getStockFn, getMaxFn)
    local _ = getMaxFn
    local st = S()
    if st == nil or getStockFn == nil then
        return
    end
    -- 1. 9 种烤串生串盒：1..12 串严格分格逐根显隐，0 串彻底空槽并亮起暗红缺货垫板
    for kind, nodes in pairs(st.rawStockNodes) do
        local cur = math.max(0, math.floor(getStockFn(kind) or 0))
        local vis = math.min(#nodes, cur)
        for idx = 1, #nodes do
            nodes[idx]:SetDeepEnabled(idx <= vis)
        end
        local pad = st.rawEmptyPads and st.rawEmptyPads[kind] or nil
        if pad ~= nil then
            pad:SetDeepEnabled(cur <= 0)
        end
    end

    -- 2. 4 座酒水台：扎啤 20 杯满罐高灵敏液位 + 3 款瓶装酒 1..8 瓶严格 1:1 逐瓶显隐
    for kind, vis in pairs(st.drinkStockVisuals) do
        local cur = math.max(0, math.floor(getStockFn(kind) or 0))
        if kind == "beer" then
            local hasStock = cur > 0
            if vis.liquidNode ~= nil and vis.liquidBaseY ~= nil and vis.liquidMaxH ~= nil then
                if hasStock then
                    local ratio = math.max(0.05, math.min(1.0, cur / 20.0))
                    local h = vis.liquidMaxH * ratio
                    vis.liquidNode:SetDeepEnabled(true)
                    vis.liquidNode.scale = Vector3(1.0, h, 1.0)
                    if vis.foamNode ~= nil then
                        vis.foamNode:SetDeepEnabled(true)
                        local p = vis.foamNode.position
                        vis.foamNode.position = Vector3(p.x, vis.liquidBaseY + h, p.z)
                    end
                else
                    vis.liquidNode:SetDeepEnabled(false)
                    if vis.foamNode ~= nil then
                        vis.foamNode:SetDeepEnabled(false)
                    end
                end
            end
            if vis.glass ~= nil then
                vis.glass:SetDeepEnabled(hasStock)
            end
        else
            local bottleVis = math.min(#vis.bottles, cur)
            for bi = 1, #vis.bottles do
                vis.bottles[bi]:SetDeepEnabled(bi <= bottleVis)
            end
            if vis.glass ~= nil then
                vis.glass:SetDeepEnabled(cur > 0)
            end
        end
    end
end

return FrontBBQProps
