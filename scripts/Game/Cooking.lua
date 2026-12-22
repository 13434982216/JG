-- 后厨做菜玩法（重做版）：
--   1) 番茄炒蛋：案板切番茄 x3 → 打蛋入碗 → 炒锅下锅 → 看准绿区翻炒 x5 → 岛台装盘出餐
--   2) 砂锅粥：汤锅加米 → 加水 → 看准绿区搅拌 x4 → 岛台出餐
-- 体验要点：
--   · 走到操作台前相机自动聚焦到台面（Player.SetFocus），不用手动低头找角度；
--   · 地面发光圆环标出当前/下一步要站的站位；
--   · 右下角琥珀色大按钮（触摸 / E / 空格）随步骤切换文字；
--   · 切菜、打蛋、下锅、颠锅、揭盖、搅拌、装盘都有独立动态节点与动画，成品带热气。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")
local CookingHUD = require("Game.CookingHUD")
local Player = require("Game.Player")
require "urhox-libs.UI.VirtualControls"

local Cooking = {}

-- ===== 与 BarKitchen 对齐的几何常量 =====
local FLOOR_Y = 0.57
local CT = 1.47                     -- 操作台面高度
local BOARD_TOP = 1.5175            -- 案板上表面
local OBLATE = 0.88
local STOVE_Z = -9.64
local WOK_BASE = Vector3(8.34, 1.525, STOVE_Z)
local POT_BASE = Vector3(9.06, 1.525, STOVE_Z)
local BOWL_POS = Vector3(7.62, BOARD_TOP, -9.64)
local EGG_DISH_POS = Vector3(7.89, CT, -9.54)
local EGG_A_REST = Vector3(7.870, 1.530, -9.530)
local EGG_B_REST = Vector3(7.912, 1.530, -9.550)
local KNIFE_REST = Vector3(7.56, BOARD_TOP + 0.002, -9.42)
local KNIFE_REST_ROT = Quaternion(10.0, Vector3.UP)
local PASS_SPOTS = {
    Vector3(9.05, CT, -6.82),
    Vector3(9.90, CT, -6.57),
}

-- 案板上的三颗番茄
---@type { x: number, z: number, r: number }[]
local TOMATO_SPOTS = {
    { x = 7.29, z = -9.66, r = 0.055 },
    { x = 7.43, z = -9.72, r = 0.058 },
    { x = 7.29, z = -9.49, r = 0.055 },
}

-- 切片平躺旋转（切面朝上）
local FLAT_POS = Quaternion(90.0, Vector3.FORWARD)
local FLAT_NEG = Quaternion(-90.0, Vector3.FORWARD)

-- 操作台：站位判定 + 相机聚焦点 + 地面光圈站位 + 悬浮菱形路标位置
local STATIONS = {
    prep = {
        x = 7.50, z = -9.50, zoneHalf = 0.50,
        focus = Vector3(7.50, 1.56, -9.60),
        stand = Vector3(7.50, FLOOR_Y + 0.015, -8.95),
        way = Vector3(7.50, 2.72, -9.55),
    },
    wok = {
        x = 8.34, z = -9.55, zoneHalf = 0.44,
        focus = Vector3(8.34, 1.64, -9.64),
        stand = Vector3(8.34, FLOOR_Y + 0.015, -8.95),
        way = Vector3(8.34, 2.72, -9.55),
    },
    pot = {
        x = 9.06, z = -9.55, zoneHalf = 0.46,
        focus = Vector3(9.06, 1.80, -9.64),
        stand = Vector3(9.06, FLOOR_Y + 0.015, -8.95),
        way = Vector3(9.06, 2.72, -9.55),
    },
    pass = {
        x = 9.30, z = -6.60, radius = 1.60,
        focus = Vector3(9.30, 1.56, -6.75),
        stand = Vector3(9.30, FLOOR_Y + 0.015, -5.72),
        way = Vector3(9.30, 2.22, -6.25),
    },
}

-- 厨房入口（空闲且不在后厨时，引导箭头指向这里）
local KITCHEN_DOOR = {
    x = 6.15, z = -8.30,
    stand = Vector3(5.70, FLOOR_Y + 0.015, -8.30),
    way = Vector3(5.42, 2.62, -8.30),
    label = "厨房入口",
}

local STATION_LABELS = {
    prep = "案板",
    wok = "炒锅",
    pot = "汤锅",
    pass = "岛台",
}

-- 玩法数值
local TOMATO_NEED = 3
local TOSS_NEED = 5
local PORRIDGE_STIR_NEED = 4
local TARGET_SERVED = 5             -- 今晚目标出餐数
local ZONE_HALF = 0.17              -- 绿区半宽（节奏条 0..1）
local GAUGE_SPEED = 0.85            -- 指针往返频率（次/秒）
local CHOP_TIME = 0.42
local CHOP_IMPACT_T = 0.21
local CHOP_LIFT = 0.17
local EGG_TIME = 0.55
local EGG_CRACK_T = 0.42
local LOAD_TIME = 0.55
local TOSS_TIME = 0.45
local LID_TIME = 0.90
local WOK_STEAM_RISE = 0.45
local POT_STEAM_RISE = 0.42

-- ===== 状态 =====
---@type Scene|nil
local scene_
---@type Node|nil
local root_
---@type table<string, Material>|nil
local materials_
---@type VirtualButton|nil
local button_

---@type "idle"|"tomato"|"porridge"
local recipe_ = "idle"
local step_ = ""
local chopDone_ = 0
local stirDone_ = 0
local perfect_ = 0
local servedCount_ = 0
local coins_ = 0
local nextSpot_ = 1
local gaugeT_ = 0.0
local steamTime_ = 0.0
local markerTime_ = 0.0
local wasInKitchen_ = false
local tutorialShown_ = false
local lastPx_, lastPz_ = 0.0, 0.0
local action_ = nil ---@type string|nil
local actionLabel_ = nil ---@type string|nil
local actionStation_ = nil ---@type table|nil

-- 动画计时（-1 = 未进行）
local chopT_ = -1.0
local chopImpact_ = false
local chopTarget_ = Vector3(0, 0, 0)
local eggT_ = -1.0
local eggCracked_ = false
local loadT_ = -1.0
local tossT_ = -1.0
local lidT_ = -1.0
local lidPurpose_ = "rice"
local lidApplied_ = false
local wobbleT_ = -1.0

-- ===== 动态节点 =====
---@class BoardTomato
---@field node Node
---@field base Vector3
---@field radius number
---@field halves Node[]
---@field chopped boolean
---@type BoardTomato[]
local tomatoes_ = {}
---@type Node|nil
local eggA_
---@type Node|nil
local eggLiquidNode_
---@type Node|nil
local knifeNode_
---@type Node|nil
local wokNode_
---@type Node|nil
local flameNode_
---@type Node|nil
local oilNode_
---@type Node|nil
local potNode_
---@type Node|nil
local lidNode_
---@type Node|nil
local riceNode_
---@type Node|nil
local porridgeNode_
---@type Node[]
local markers_ = {}
---@type Node[]
local waypoints_ = {}

---@class CookPiece
---@field node Node
---@field sm StaticModel|nil
---@field fleshComp StaticModel|nil
---@field base Vector3
---@field angle number
---@field radius number
---@field phase number
---@field kind string
---@field startLocal Vector3
---@field endLocal Vector3
---@field delay number
---@field scale number
---@field baseRot Quaternion
---@type CookPiece[]
local pieces_ = {}

-- 复用的食材模型（整颗番茄、半颗番茄、鸡蛋、蛋块）
---@type Model|nil
local wholeTomatoModel_
---@type Model|nil
local calyxLeafModel_
---@type Model|nil
local stemModel_
---@type Model[]
local halfSkinModels_ = {}
---@type Model[]
local halfFleshModels_ = {}
---@type Model|nil
local eggModel_
---@type Model[]
local eggBlobModels_ = {}

---@class SteamPuff
---@field node Node
---@field base Vector3
---@field phase number
---@field dx number
---@field dz number
---@field speed number
---@field rise number
---@field active boolean
---@type SteamPuff[]
local wokSteam_ = {}
---@type SteamPuff[]
local potSteam_ = {}

---@class ServedDish
---@field node Node
---@field spot integer
---@field puffs SteamPuff[]
---@field pop number
---@type ServedDish[]
local served_ = {}

-- ===== 音效 =====
---@type Sound|nil
local chopSound_
---@type Sound|nil
local stirSound_
---@type SoundSource[]
local chopSources_ = {}
---@type SoundSource|nil
local stirSource_
local chopSourceIndex_ = 0

-- ===== 通用小工具 =====

---@param name string
---@param color Color
---@param roughness number
---@param metallic? number
---@param emissive? Color
---@param transparent? boolean
---@return Material
local function AddSolid(name, color, roughness, metallic, emissive, transparent)
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", transparent
        and "Techniques/PBR/PBRNoTextureAlpha.xml" or "Techniques/PBR/PBRNoTexture.xml"))
    m:SetShaderParameter("MatDiffColor", Variant(color))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.42, 0.42, 0.48, 1.0)))
    m:SetShaderParameter("Metallic", Variant(metallic or 0.0))
    m:SetShaderParameter("Roughness", Variant(roughness))
    if emissive ~= nil then
        m:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    materials_[name] = m
    return m
end

---@param name string
---@param texturePath string
---@param roughness number
---@return Material
local function AddDishMaterial(name, texturePath, roughness)
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    m:SetTexture(TU_DIFFUSE, cache:GetResource("Texture2D", texturePath))
    m:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.3, 0.3, 0.3, 1.0)))
    m:SetShaderParameter("Metallic", Variant(0.0))
    m:SetShaderParameter("Roughness", Variant(roughness))
    m.cullMode = CULL_NONE
    materials_[name] = m
    return m
end

---@param name string
---@param texture Texture2D|nil
---@param roughness number
---@param specColor? Color
---@param cullNone? boolean
---@param diffColor? Color
---@return Material
local function AddTexturedMaterial(name, texture, roughness, specColor, cullNone, diffColor)
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    if texture ~= nil then
        m:SetTexture(TU_DIFFUSE, texture)
    end
    m:SetShaderParameter("MatDiffColor", Variant(diffColor or Color(1, 1, 1, 1)))
    m:SetShaderParameter("MatSpecColor", Variant(specColor or Color(0.35, 0.35, 0.35, 1.0)))
    m:SetShaderParameter("Metallic", Variant(0.0))
    m:SetShaderParameter("Roughness", Variant(roughness))
    if cullNone then
        m.cullMode = CULL_NONE
    end
    materials_[name] = m
    return m
end

---@param v number
---@param lo number
---@param hi number
---@return number
local function Clamp(v, lo, hi)
    if v < lo then
        return lo
    end
    if v > hi then
        return hi
    end
    return v
end

---@param a number
---@param b number
---@param t number
---@return number
local function Lerp(a, b, t)
    return a + (b - a) * t
end

---@param parent Node
---@param name string
---@param builder fun(geo: CustomGeometry)
---@return Model
local function BuildCustomModel(parent, name, builder)
    local proto = parent:CreateChild("Build_" .. name)
    local geo = proto:CreateComponent("CustomGeometry")
    geo:BeginGeometry(0, TRIANGLE_LIST)
    builder(geo)
    geo:Commit()
    local model = Model:new()
    geo:FillModel(model)
    proto:Remove()
    return model
end

--- 椭球外壳：x ∈ [x0, x1] 的旋转面，shift 用于把切片几何居中
---@param x0 number
---@param x1 number
---@param shift number
---@return fun(geo: CustomGeometry)
local function ShellBuilder(x0, x1, shift)
    return function(geo)
        local rings = 10
        local segs = 28
        ---@param i integer
        ---@return number, number
        local function RingX(i)
            local t = i / rings
            local x = x0 + (x1 - x0) * t
            local rho = math.sqrt(math.max(0.001, 1.0 - x * x))
            return x, rho
        end
        ---@param x number
        ---@param rho number
        ---@param theta number
        ---@return Vector3, Vector3
        local function Vert(x, rho, theta)
            local z = rho * math.cos(theta)
            local y = OBLATE * rho * math.sin(theta)
            local nx = x
            local ny = y / (OBLATE * OBLATE)
            local nz = z
            local len = math.sqrt(nx * nx + ny * ny + nz * nz)
            if len < 1e-6 then
                len = 1.0
            end
            return Vector3(x + shift, y, z), Vector3(nx / len, ny / len, nz / len)
        end
        for ix = 0, rings - 1 do
            local xa, ra = RingX(ix)
            local xb, rb = RingX(ix + 1)
            local v0 = (xa + 1.0) * 0.5
            local v1 = (xb + 1.0) * 0.5
            for ia = 0, segs - 1 do
                local t0 = ia * math.pi * 2.0 / segs
                local t1 = (ia + 1) * math.pi * 2.0 / segs
                local p00, n00 = Vert(xa, ra, t0)
                local p01, n01 = Vert(xa, ra, t1)
                local p10, n10 = Vert(xb, rb, t0)
                local p11, n11 = Vert(xb, rb, t1)
                local u0 = ia / segs
                local u1 = (ia + 1) / segs
                geo:DefineVertex(p00); geo:DefineNormal(n00); geo:DefineTexCoord(Vector2(u0, v0))
                geo:DefineVertex(p10); geo:DefineNormal(n10); geo:DefineTexCoord(Vector2(u0, v1))
                geo:DefineVertex(p01); geo:DefineNormal(n01); geo:DefineTexCoord(Vector2(u1, v0))
                geo:DefineVertex(p01); geo:DefineNormal(n01); geo:DefineTexCoord(Vector2(u1, v0))
                geo:DefineVertex(p10); geo:DefineNormal(n10); geo:DefineTexCoord(Vector2(u0, v1))
                geo:DefineVertex(p11); geo:DefineNormal(n11); geo:DefineTexCoord(Vector2(u1, v1))
            end
        end
    end
end

---@class TomatoCapDef
---@field x number
---@field shift number
---@field normal number

--- 切面：在指定 x 处盖一个椭圆果肉圆片
---@param caps TomatoCapDef[]
---@return fun(geo: CustomGeometry)
local function CapsBuilder(caps)
    return function(geo)
        local segs = 28
        for _, cap in ipairs(caps) do
            local x = cap.x
            local rho = math.sqrt(math.max(0.001, 1.0 - x * x))
            local cx = x + cap.shift
            local n = Vector3(cap.normal, 0.0, 0.0)
            ---@param theta number
            ---@return Vector3, Vector2
            local function Point(theta)
                local z = rho * math.cos(theta)
                local y = OBLATE * rho * math.sin(theta)
                local u = 0.5 + math.cos(theta) * 0.5
                local v = 0.5 + math.sin(theta) * 0.5
                return Vector3(cx, y, z), Vector2(u, v)
            end
            for ia = 0, segs - 1 do
                local t0 = ia * math.pi * 2.0 / segs
                local t1 = (ia + 1) * math.pi * 2.0 / segs
                local p0, uv0 = Point(t0)
                local p1, uv1 = Point(t1)
                geo:DefineVertex(Vector3(cx, 0.0, 0.0))
                geo:DefineNormal(n)
                geo:DefineTexCoord(Vector2(0.5, 0.5))
                geo:DefineVertex(p0)
                geo:DefineNormal(n)
                geo:DefineTexCoord(uv0)
                geo:DefineVertex(p1)
                geo:DefineNormal(n)
                geo:DefineTexCoord(uv1)
            end
        end
    end
end

--- 整颗番茄：轻微五瓣起伏、顶部果蒂凹窝、底部略平
---@return Model
local function BuildWholeTomatoModel()
    local g = SphereGeometry(1, 32, 24)
    g:Deform(function(x, y, z)
        local theta = math.atan2(z, x)
        local rib = 1.0 + 0.032 * math.cos(theta * 5.0 + 0.4)
            + 0.010 * math.cos(theta * 2.0 - 0.9)
        local top = math.max(y, 0.0)
        local dimple = top > 0.55 and ((top - 0.55) / 0.45) or 0.0
        local bot = math.max(-y, 0.0)
        local flat = bot > 0.62 and ((bot - 0.62) / 0.38) or 0.0
        local shrink = 1.0 - 0.06 * dimple * dimple
        return x * rib * shrink,
            y * OBLATE - 0.085 * dimple * dimple + 0.020 * flat * flat,
            z * rib * shrink
    end)
    g:ComputeVertexNormals(true)
    return g:ToModel()
end

--- 五片星形绿蒂（单位坐标，挂在整颗番茄顶部）
---@param parent Node
---@return Model
local function BuildCalyxLeafModel(parent)
    return BuildCustomModel(parent, "CalyxLeaves", function(geo)
        local leaves = 5
        local segs = 6
        for li = 0, leaves - 1 do
            local ang = li * math.pi * 2.0 / leaves + 0.35
            local dirX, dirZ = math.cos(ang), math.sin(ang)
            local sideX, sideZ = -math.sin(ang), math.cos(ang)
            local len = 0.62 + (li % 2) * 0.06
            ---@param t number
            ---@param s number
            ---@return Vector3
            local function LeafPoint(t, s)
                local width = 0.14 * (math.sin(math.min(t, 1.0) * math.pi) ^ 0.65) + 0.015
                local y = 0.035 - 0.075 * t * t - 0.012 * (1.0 - s * s)
                return Vector3(dirX * len * t + sideX * width * s,
                    y,
                    dirZ * len * t + sideZ * width * s)
            end
            local n = Vector3(0.0, 1.0, 0.0)
            for is = 0, segs - 1 do
                local t0 = is / segs
                local t1 = (is + 1) / segs
                local a = LeafPoint(t0, -1.0)
                local b = LeafPoint(t0, 1.0)
                local c = LeafPoint(t1, -1.0)
                local d = LeafPoint(t1, 1.0)
                geo:DefineVertex(a); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(0.0, t0))
                geo:DefineVertex(b); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(1.0, t0))
                geo:DefineVertex(c); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(0.0, t1))
                geo:DefineVertex(b); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(1.0, t0))
                geo:DefineVertex(d); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(1.0, t1))
                geo:DefineVertex(c); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(0.0, t1))
            end
        end
    end)
end

--- 蛋形：上窄下宽、底部略平
---@return Model
local function BuildEggModel()
    local g = SphereGeometry(1, 24, 18)
    g:Deform(function(x, y, z)
        local top = math.max(y, 0.0)
        local taper = 1.0 - 0.14 * top
        local yy = y * 1.28
        if y < -0.82 then
            yy = -0.82 * 1.28 + (y + 0.82) * 0.55 * 1.28
        end
        return x * taper, yy, z * taper
    end)
    g:ComputeVertexNormals(true)
    return g:ToModel()
end

--- 生成式番茄切面贴图：果肉、三室籽腔、籽粒与外圈果皮
---@return Texture2D
local function BakeTomatoFleshTexture()
    local size = 256
    local image = Image.new()
    image:SetSize(size, size, 4)
    ---@type { x: number, y: number, rx: number, ry: number, rot: number }[]
    local seeds = {}
    for li = 0, 2 do
        local baseAng = li * math.pi * 2.0 / 3.0 + math.pi / 2.0
        for s = 0, 2 do
            local r = 0.40 + s * 0.15
            local ang = baseAng + (s - 1) * 0.17
            seeds[#seeds + 1] = {
                x = math.cos(ang) * r,
                y = math.sin(ang) * r,
                rx = 0.050,
                ry = 0.032,
                rot = ang + math.pi / 2.0,
            }
        end
    end
    for py = 0, size - 1 do
        for px = 0, size - 1 do
            local ny = (py / (size - 1)) * 2.0 - 1.0
            local nx = (px / (size - 1)) * 2.0 - 1.0
            local rr = math.sqrt(nx * nx + ny * ny)
            local ang = math.atan(ny, nx)
            local r, g, b = 0.86, 0.24, 0.11
            local grain = 0.5 + 0.5 * math.sin(ang * 18.0 + rr * 14.0)
            r = r + 0.04 * (grain - 0.5)
            g = g + 0.03 * (grain - 0.5)
            if rr < 0.25 then
                local k = 1.0 - rr / 0.25
                k = k * k * 0.72
                r = Lerp(r, 0.94, k)
                g = Lerp(g, 0.54, k)
                b = Lerp(b, 0.38, k)
            end
            local sector = ((ang + math.pi) % (math.pi * 2.0 / 3.0)) - math.pi / 3.0
            local sectorDist = math.abs(sector) / 0.52
            local radialT = (rr - 0.25) / (0.78 - 0.25)
            if radialT > 0.0 and radialT < 1.0 and sectorDist < 1.0 then
                local inside = (1.0 - sectorDist) * math.sin(Clamp(radialT, 0.0, 1.0) * math.pi)
                local k = Clamp(inside * 1.15, 0.0, 1.0) * 0.58
                r = Lerp(r, 0.66, k)
                g = Lerp(g, 0.11, k)
                b = Lerp(b, 0.05, k)
            end
            if rr > 0.90 then
                local k = Clamp((rr - 0.90) / 0.10, 0.0, 1.0)
                r = Lerp(r, 0.60, k)
                g = Lerp(g, 0.07, k)
                b = Lerp(b, 0.04, k)
            end
            image:SetPixel(px, py, Color(r, g, b, 1.0))
        end
    end
    for _, sd in ipairs(seeds) do
        local cs = math.cos(sd.rot)
        local sn = math.sin(sd.rot)
        for py = -12, 12 do
            for px = -16, 16 do
                local lx = px / 16.0
                local ly = py / 12.0
                if lx * lx + ly * ly <= 1.0 then
                    local wx = lx * sd.rx * cs - ly * sd.ry * sn + sd.x
                    local wy = lx * sd.rx * sn + ly * sd.ry * cs + sd.y
                    local ix = math.floor((wx * 0.5 + 0.5) * (size - 1) + 0.5)
                    local iy = math.floor((wy * 0.5 + 0.5) * (size - 1) + 0.5)
                    if ix >= 0 and ix < size and iy >= 0 and iy < size then
                        image:SetPixel(ix, iy, Color(0.96, 0.86, 0.58, 1.0))
                    end
                end
            end
        end
    end
    local tex = Texture2D:new()
    tex:SetSRGB(true)
    tex:SetNumLevels(1)
    tex:SetData(image, true)
    return tex
end

--- 蛋壳贴图：暖米色底 + 细斑点
---@return Texture2D
local function BakeEggShellTexture()
    local size = 128
    local image = Image.new()
    image:SetSize(size, size, 4)
    for py = 0, size - 1 do
        for px = 0, size - 1 do
            local u, v = px / (size - 1), py / (size - 1)
            local n = 0.5 + 0.25 * math.sin(u * 31.0 + v * 17.0)
                + 0.25 * math.sin(u * 11.0 - v * 43.0)
            local base = 0.90 + 0.04 * (n - 0.5)
            local r, g, b = base, base * 0.92, base * 0.82
            local h = math.sin(px * 12.9898 + py * 78.233) * 43758.5453
            h = h - math.floor(h)
            if h > 0.965 then
                r, g, b = r * 0.78, g * 0.74, b * 0.68
            elseif h < 0.03 then
                r, g, b = r * 1.05, g * 1.05, b * 1.04
            end
            image:SetPixel(px, py, Color(Clamp(r, 0.0, 1.0), Clamp(g, 0.0, 1.0), Clamp(b, 0.0, 1.0), 1.0))
        end
    end
    local tex = Texture2D:new()
    tex:SetSRGB(true)
    tex:SetNumLevels(1)
    tex:SetData(image, true)
    return tex
end

---@param image Image
---@param size integer
---@param cx number
---@param cy number
---@param ang number
---@param hl number
---@param hw number
---@param col Color
local function DrawGrain(image, size, cx, cy, ang, hl, hw, col)
    local ca, sa = math.cos(ang), math.sin(ang)
    local x0 = math.floor(cx - hl - 1)
    local x1 = math.ceil(cx + hl + 1)
    local y0 = math.floor(cy - hl - 1)
    local y1 = math.ceil(cy + hl + 1)
    for py = y0, y1 do
        for px = x0, x1 do
            if px >= 0 and px < size and py >= 0 and py < size then
                local dx, dy = px - cx, py - cy
                local u = dx * ca + dy * sa
                local v = -dx * sa + dy * ca
                if (u * u) / (hl * hl) + (v * v) / (hw * hw) <= 1.0 then
                    image:SetPixel(px, py, col)
                end
            end
        end
    end
end

---@param image Image
---@param size integer
---@param cx number
---@param cy number
---@param rad number
---@param thick number
---@param col Color
local function DrawRing(image, size, cx, cy, rad, thick, col)
    local x0 = math.floor(cx - rad - thick - 1)
    local x1 = math.ceil(cx + rad + thick + 1)
    local y0 = math.floor(cy - rad - thick - 1)
    local y1 = math.ceil(cy + rad + thick + 1)
    for py = y0, y1 do
        for px = x0, x1 do
            if px >= 0 and px < size and py >= 0 and py < size then
                local dx, dy = px - cx, py - cy
                local d = math.sqrt(dx * dx + dy * dy)
                if math.abs(d - rad) <= thick then
                    image:SetPixel(px, py, col)
                end
            end
        end
    end
end

--- 生米粒贴图：颗粒分明的白米
---@return Texture2D
local function BakeRiceTexture()
    local size = 128
    local image = Image.new()
    image:SetSize(size, size, 4)
    local bg = Color(0.74, 0.70, 0.60, 1.0)
    for py = 0, size - 1 do
        for px = 0, size - 1 do
            image:SetPixel(px, py, bg)
        end
    end
    local rng = 20261222
    ---@return number
    local function Rand()
        rng = rng * 48271 % 2147483647
        return rng / 2147483647
    end
    for _ = 1, 260 do
        local cx = Rand() * size
        local cy = Rand() * size
        local ang = Rand() * math.pi
        local hl = 4.5 + Rand() * 3.5
        local hw = 1.3 + Rand() * 0.9
        local t = 0.92 + Rand() * 0.08
        DrawGrain(image, size, cx, cy, ang, hl, hw, Color(0.96 * t, 0.94 * t, 0.87 * t, 1.0))
    end
    local tex = Texture2D:new()
    tex:SetSRGB(true)
    tex:SetNumLevels(1)
    tex:SetData(image, true)
    return tex
end

--- 砂锅粥贴图：米白粥底 + 米粒 + 葱花圈 + 小米粒
---@return Texture2D
local function BakePorridgeTexture()
    local size = 256
    local image = Image.new()
    image:SetSize(size, size, 4)
    for py = 0, size - 1 do
        for px = 0, size - 1 do
            local u, v = px / (size - 1), py / (size - 1)
            local n = 0.5 + 0.25 * math.sin(u * 15.0 + math.sin(v * 9.0) * 2.0)
                + 0.25 * math.cos(v * 13.0 - u * 5.0)
            local r = 0.90 + 0.05 * (n - 0.5)
            local g = 0.87 + 0.05 * (n - 0.5)
            local b = 0.77 + 0.05 * (n - 0.5)
            image:SetPixel(px, py, Color(r, g, b, 1.0))
        end
    end
    local rng = 20261223
    ---@return number
    local function Rand()
        rng = rng * 48271 % 2147483647
        return rng / 2147483647
    end
    for _ = 1, 420 do
        local cx = Rand() * size
        local cy = Rand() * size
        local ang = Rand() * math.pi
        local hl = 3.5 + Rand() * 2.5
        local hw = 1.2 + Rand() * 0.8
        local t = 0.94 + Rand() * 0.06
        DrawGrain(image, size, cx, cy, ang, hl, hw, Color(0.98 * t, 0.96 * t, 0.89 * t, 1.0))
    end
    for _ = 1, 28 do
        local cx = 10 + Rand() * (size - 20)
        local cy = 10 + Rand() * (size - 20)
        local rad = 3.0 + Rand() * 2.6
        local t = 0.85 + Rand() * 0.15
        DrawRing(image, size, cx, cy, rad, 1.25, Color(0.19 * t, 0.47 * t, 0.17 * t, 1.0))
    end
    for _ = 1, 40 do
        local cx = 6 + Rand() * (size - 12)
        local cy = 6 + Rand() * (size - 12)
        DrawGrain(image, size, cx, cy, 0.0, 2.0, 1.5, Color(0.95, 0.80, 0.30, 1.0))
    end
    local tex = Texture2D:new()
    tex:SetSRGB(true)
    tex:SetNumLevels(1)
    tex:SetData(image, true)
    return tex
end

---@param parent Node
---@param name string
---@param pos? Vector3
---@return Node
local function NewNode(parent, name, pos)
    local node = parent:CreateChild(name)
    if pos ~= nil then
        node.position = pos
    end
    return node
end

---@param node Node
---@param model Model
---@param material Material
---@param castShadows? boolean
---@return StaticModel
local function AddModel(node, model, material, castShadows)
    local sm = node:CreateComponent("StaticModel")
    sm.model = model
    sm.material = material
    sm.castShadows = castShadows ~= false
    return sm
end

---@param b PropBuilder
---@param mat string
---@param from Vector3
---@param to Vector3
---@param radius number
---@param sides integer
local function PropTube(b, mat, from, to, radius, sides)
    local dir = to - from
    local len = dir:Length()
    if len < 1e-4 then
        return
    end
    local mid = (from + to) * 0.5
    local rot = Quaternion(Vector3.UP, dir / len)
    b:Add(mat, CylinderGeometry(radius, radius, len, sides):ApplyQuaternion(rot)
        :Translate(mid.x, mid.y, mid.z))
end

---@param a Vector3
---@param b Vector3
---@param t number
---@return Vector3
local function LerpVec(a, b, t)
    return Vector3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
end

---@param px number
---@param pz number
---@param st table
---@return boolean
local function InStation(px, pz, st)
    if st.zoneHalf ~= nil then
        return math.abs(px - st.x) <= st.zoneHalf and pz >= -9.45 and pz <= -8.30
    end
    local dx, dz = px - st.x, pz - st.z
    return dx * dx + dz * dz <= st.radius * st.radius
end

-- ===== 材质 =====

local function CreateCookingMaterials()
    local fleshTex = BakeTomatoFleshTexture()
    local eggTex = BakeEggShellTexture()
    local riceTex = BakeRiceTexture()
    local porridgeTex = BakePorridgeTexture()

    -- 番茄：果皮贴图 + 切面果肉贴图（生/熟两种色调）
    AddTexturedMaterial("cookTomatoSkin",
        cache:GetResource("Texture2D", "image/tex_tomato_skin.png"),
        0.28, Color(0.55, 0.48, 0.42, 1.0), true)
    AddTexturedMaterial("cookTomatoFlesh", fleshTex, 0.36,
        Color(0.58, 0.44, 0.32, 1.0), true)
    AddTexturedMaterial("cookTomatoCooked", fleshTex, 0.28,
        Color(0.70, 0.55, 0.42, 1.0), true, Color(0.84, 0.72, 0.62, 1.0))
    -- 鸡蛋：蛋壳斑点贴图 + 生蛋液/蛋黄/蛋清/熟蛋
    AddTexturedMaterial("cookEggShell", eggTex, 0.55, Color(0.35, 0.33, 0.30, 1.0))
    AddTexturedMaterial("cookRiceTex", riceTex, 0.62)
    AddTexturedMaterial("cookPorridgeTex", porridgeTex, 0.42)
    AddSolid("cookEggRaw", Color(0.98, 0.76, 0.14, 1.0), 0.28)
    AddSolid("cookEggLiquid", Color(0.98, 0.74, 0.10, 1.0), 0.12)
    AddSolid("cookEggYolk", Color(0.99, 0.70, 0.10, 1.0), 0.26)
    AddSolid("cookEggCooked", Color(0.96, 0.62, 0.06, 1.0), 0.52)
    AddSolid("cookEggWhite", Color(0.98, 0.95, 0.86, 1.0), 0.35)
    AddSolid("cookRice", Color(0.93, 0.91, 0.84, 1.0), 0.62)
    AddSolid("cookPorridge", Color(0.95, 0.92, 0.82, 1.0), 0.42)
    AddSolid("cookOil", Color(0.62, 0.40, 0.10, 0.70), 0.08, 0.0, nil, true)
    AddSolid("cookFlame", Color(0.35, 0.62, 1.0, 1.0), 0.40, 0.0,
        Color(0.9, 1.9, 3.6, 1.0))
    AddSolid("cookSteam", Color(0.98, 0.96, 0.92, 0.11), 1.0, 0.0,
        Color(0.05, 0.05, 0.05, 1.0), true)
    AddSolid("cookMarker", Color(1.0, 0.72, 0.28, 1.0), 0.50, 0.0,
        Color(1.7, 0.95, 0.28, 1.0))
    AddSolid("cookGuideArrow", Color(1.0, 0.84, 0.36, 1.0), 0.42, 0.0,
        Color(2.4, 1.35, 0.38, 1.0))
    AddSolid("cookBowlRim", Color(0.16, 0.28, 0.45, 1.0), 0.32)
    local calyx = AddSolid("cookCalyx", Color(0.16, 0.35, 0.12, 1.0), 0.72)
    calyx.cullMode = CULL_NONE
    local porcelain = AddSolid("cookPorcelain", Color(0.90, 0.88, 0.82, 1.0), 0.32)
    porcelain.cullMode = CULL_NONE
    materials_["cookPotSteel"] = TextureBaker.CreateMaterial("steel_bare", {
        color = Color(0.66, 0.69, 0.72, 1.0), roughnessScale = 1.0,
        vertexColor = true, doubleSided = true,
    })
    AddDishMaterial("cookDishTomatoEgg", "image/dish_fill_tomato_egg.png", 0.42)
end

-- ===== 案板道具：带皮番茄、半颗番茄、蛋液碗、鸡蛋碟、青葱、菜刀 =====

local function BuildPrepBoard()
    -- 复用模型：整颗番茄 / 星形绿蒂 / 半颗番茄（皮 + 切面）/ 鸡蛋
    wholeTomatoModel_ = BuildWholeTomatoModel()
    calyxLeafModel_ = BuildCalyxLeafModel(root_)
    stemModel_ = ConeGeometry(0.070, 0.20, 8):ToModel()
    eggModel_ = BuildEggModel()
    halfSkinModels_ = {}
    halfFleshModels_ = {}
    halfSkinModels_[1] = BuildCustomModel(root_, "HalfSkinA", ShellBuilder(-1.0, 0.0, 0.5))
    halfFleshModels_[1] = BuildCustomModel(root_, "HalfFleshA",
        CapsBuilder({ { x = 0.0, shift = 0.5, normal = 1 } }))
    halfSkinModels_[2] = BuildCustomModel(root_, "HalfSkinB", ShellBuilder(0.0, 1.0, -0.5))
    halfFleshModels_[2] = BuildCustomModel(root_, "HalfFleshB",
        CapsBuilder({ { x = 0.0, shift = -0.5, normal = -1 } }))
    eggBlobModels_ = {
        SphereGeometry(0.042, 10, 8):Scale(1.05, 0.55, 0.95):ToModel(),
        SphereGeometry(0.036, 10, 8):Scale(1.20, 0.50, 0.90):ToModel(),
        SphereGeometry(0.046, 10, 8):Scale(0.95, 0.52, 1.10):ToModel(),
    }

    -- 三颗番茄：果皮贴图 + 星形绿蒂；切开后换成两半（切面朝上）
    for i, spot in ipairs(TOMATO_SPOTS) do
        local r = spot.r
        local center = Vector3(spot.x, BOARD_TOP + r * OBLATE, spot.z)
        local whole = NewNode(root_, "CookTomato" .. i, center)
        whole.scale = Vector3(r, r, r)
        AddModel(whole:CreateChild("Body"), wholeTomatoModel_, materials_["cookTomatoSkin"])
        local calyx = NewNode(whole, "Calyx", Vector3(0, 0.80, 0))
        calyx.rotation = Quaternion(35.0 * i + 10.0, Vector3.UP)
        AddModel(calyx, calyxLeafModel_, materials_["cookCalyx"])
        AddModel(NewNode(calyx, "Stem", Vector3(0, 0.10, 0)), stemModel_, materials_["cookCalyx"])

        ---@type Node[]
        local halves = {}
        for k = 1, 2 do
            local sign = k == 1 and -1.0 or 1.0
            local half = NewNode(root_, "CookTomatoHalf" .. i .. "_" .. k,
                Vector3(spot.x + sign * 0.040, BOARD_TOP + r * 0.5 + 0.001,
                    spot.z + (k == 1 and 0.018 or -0.018)))
            local yaw = (k == 1 and -14.0 or 16.0) + i * 7.0
            half.rotation = Quaternion(yaw, Vector3.UP) * (k == 1 and FLAT_POS or FLAT_NEG)
            half.scale = Vector3(r, r, r)
            AddModel(half:CreateChild("Skin"), halfSkinModels_[k], materials_["cookTomatoSkin"])
            AddModel(half:CreateChild("Flesh"), halfFleshModels_[k], materials_["cookTomatoFlesh"])
            half:SetDeepEnabled(false)
            halves[k] = half
        end
        tomatoes_[i] = { node = whole, base = center, radius = r, halves = halves, chopped = false }
    end

    -- 蛋液碗：敞口瓷碗 + 蓝边 + 蛋液/蛋黄/蛋清（默认隐藏内容）
    local bowlNode = NewNode(root_, "CookEggBowl", BOWL_POS)
    local bb = PropBuilder.new()
    bb:Add("cookPorcelain", CylinderGeometry(0.085, 0.060, 0.070, 22, 1, true):Translate(0, 0.035, 0))
    bb:Add("cookPorcelain", CylinderGeometry(0.060, 0.060, 0.012, 22):Translate(0, 0.006, 0))
    bb:Add("cookBowlRim", TorusGeometry(0.086, 0.007, 8, 26)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.070, 0))
    PropBuilder.Attach(bowlNode, bb:Build(), materials_)
    eggLiquidNode_ = NewNode(bowlNode, "CookEggLiquid", Vector3(0, 0.058, 0))
    local lb = PropBuilder.new()
    lb:Add("cookEggLiquid", CylinderGeometry(0.074, 0.070, 0.008, 22):Translate(0, 0.004, 0))
    lb:Add("cookEggYolk", SphereGeometry(0.024, 14, 10):Scale(1.0, 0.55, 1.0)
        :Translate(0.014, 0.012, 0.010))
    lb:Add("cookEggWhite", SphereGeometry(0.020, 10, 8):Scale(1.2, 0.35, 1.0)
        :Translate(-0.026, 0.010, -0.018))
    PropBuilder.Attach(eggLiquidNode_, lb:Build(), materials_)
    eggLiquidNode_:SetDeepEnabled(false)

    -- 小碟 + 两颗鸡蛋（蛋形 + 蛋壳斑点贴图）
    local dishNode = NewNode(root_, "CookEggDish", EGG_DISH_POS)
    local db = PropBuilder.new()
    db:Add("porcelainW", CylinderGeometry(0.058, 0.044, 0.024, 18):Translate(0, 0.012, 0))
    db:Add("porcelainW", TorusGeometry(0.056, 0.006, 8, 18)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.024, 0))
    PropBuilder.Attach(dishNode, db:Build(), materials_)
    local eggB = NewNode(root_, "CookEggB", EGG_B_REST)
    eggB.scale = Vector3(0.028, 0.028, 0.028)
    eggB.rotation = Quaternion(25.0, Vector3.UP)
    AddModel(eggB, eggModel_, materials_["cookEggShell"])
    eggA_ = NewNode(root_, "CookEggA", EGG_A_REST)
    eggA_.scale = Vector3(0.028, 0.028, 0.028)
    AddModel(eggA_, eggModel_, materials_["cookEggShell"])

    -- 一小把青葱（案板左侧台面上）
    local bunch = NewNode(root_, "CookScallionBunch", Vector3(7.06, CT + 0.009, -9.44))
    local sb = PropBuilder.new()
    for i = 0, 2 do
        sb:Push(Vector3((i - 1) * 0.016, 0, 0), Quaternion((i - 1) * 7.0, Vector3.UP))
        sb:Add("porcelainW", CylinderGeometry(0.008, 0.007, 0.07, 8)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0, -0.075))
        sb:Add("ktScallion", CylinderGeometry(0.007, 0.008, 0.19, 8)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.001, 0.035))
        sb:Pop()
    end
    PropBuilder.Attach(bunch, sb:Build(), materials_)

    -- 竖立菜刀（刀刃在 y=0，切配时抬起落下）
    knifeNode_ = NewNode(root_, "CookCleaver", KNIFE_REST)
    knifeNode_.rotation = KNIFE_REST_ROT
    local kb = PropBuilder.new()
    kb:Add("ktSteel", BoxGeometry(0.21, 0.105, 0.006):Translate(0, 0.0525, 0))
    kb:Add("ktDark", BoxGeometry(0.21, 0.012, 0.010):Translate(0, 0.100, 0))
    kb:Add("bkWoodFurn", ChamferBoxGeometry(0.12, 0.032, 0.028, 0.006):Translate(0.155, 0.082, 0))
    PropBuilder.Attach(knifeNode_, kb:Build(), materials_)
end

-- ===== 蒸汽 =====

---@param parent Node
---@param name string
---@param base Vector3
---@param count integer
---@param spread number
---@param rise number
---@return SteamPuff[]
local function BuildSteam(parent, name, base, count, spread, rise)
    ---@type SteamPuff[]
    local list = {}
    local model = SphereGeometry(1.0, 8, 6):Scale(1.0, 1.25, 1.0):ToModel()
    for i = 1, count do
        local node = NewNode(parent, name .. i)
        AddModel(node, model, materials_["cookSteam"], false)
        node:SetDeepEnabled(false)
        local a = (i - 1) * 2.399
        list[i] = {
            node = node,
            base = base,
            phase = (i - 1) / count,
            dx = math.cos(a) * spread,
            dz = math.sin(a) * spread,
            speed = 0.50 + (i % 3) * 0.10,
            rise = rise,
            active = false,
        }
    end
    return list
end

---@param list SteamPuff[]
---@param on boolean
local function SetSteam(list, on)
    for _, s in ipairs(list) do
        if s.active ~= on then
            s.active = on
            s.node:SetDeepEnabled(on)
        end
    end
end

-- ===== 炒锅（动态：颠锅、食材飞入、蓝色火苗、油面、蒸汽） =====

---@param r number
---@return number
local function WokSurfaceY(r)
    if r <= 0.085 then
        return 0.016 + 0.006 * (r / 0.085)
    elseif r <= 0.16 then
        return 0.022 + 0.022 * (r - 0.085) / 0.075
    end
    return 0.044 + 0.036 * math.min(1.0, (r - 0.16) / 0.062)
end

local function BuildWok()
    wokNode_ = NewNode(root_, "CookWok", WOK_BASE)
    local wb = PropBuilder.new()
    wb:Add("ktIron", LatheGeometry({
        Vector2(0.0, 0.0), Vector2(0.09, 0.006), Vector2(0.17, 0.028),
        Vector2(0.235, 0.068), Vector2(0.265, 0.108),
        Vector2(0.252, 0.112), Vector2(0.222, 0.080), Vector2(0.16, 0.044),
        Vector2(0.085, 0.022), Vector2(0.0, 0.016),
    }, 28))
    PropTube(wb, "ktIron", Vector3(0, 0.035, 0.24), Vector3(0, 0.095, 0.48), 0.016, 10)
    PropTube(wb, "bkWoodFurn", Vector3(0, 0.065, 0.34), Vector3(0, 0.105, 0.52), 0.023, 10)
    PropBuilder.Attach(wokNode_, wb:Build(), materials_)

    -- 锅底油面（下锅后出现）
    oilNode_ = NewNode(wokNode_, "CookWokOil", Vector3(0, 0.024, 0))
    AddModel(oilNode_, CylinderGeometry(0.155, 0.155, 0.004, 24):ToModel(),
        materials_["cookOil"], false)
    oilNode_:SetDeepEnabled(false)

    -- 锅底蓝色燃气火苗：一圈小火舌 + 底环
    flameNode_ = NewNode(wokNode_, "CookFlame", Vector3(0, 0.012, 0))
    local fb = PropBuilder.new()
    fb:Add("cookFlame", TorusGeometry(0.205, 0.010, 6, 28)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.006, 0),
        { castShadows = false })
    for i = 0, 11 do
        local a = i * math.pi / 6.0
        fb:Add("cookFlame", ConeGeometry(0.020, 0.055, 6)
            :Translate(math.cos(a) * 0.205, 0.036, math.sin(a) * 0.205),
            { castShadows = false })
    end
    PropBuilder.Attach(flameNode_, fb:Build(), materials_)
    flameNode_:SetDeepEnabled(false)

    -- 锅内食材：6 块带皮/切面的番茄 + 6 块蛋
    for i = 1, 12 do
        local kind = i <= 6 and "tomato" or "egg"
        local r = 0.045 + (i % 3) * 0.040
        local angle = i * 2.399
        local node = NewNode(wokNode_, "CookPiece" .. i)
        local base, pieceScale, fleshComp, sm
        if kind == "tomato" then
            local halfIdx = (i % 2) + 1
            pieceScale = 0.050
            base = Vector3(math.cos(angle) * r, WokSurfaceY(r) + 0.030, math.sin(angle) * r)
            node.position = base
            node.scale = Vector3(pieceScale, pieceScale, pieceScale)
            local baseRot = Quaternion(i * 37.0, Vector3.UP) * (halfIdx == 1 and FLAT_POS or FLAT_NEG)
            node.rotation = baseRot
            AddModel(node:CreateChild("Skin"), halfSkinModels_[halfIdx], materials_["cookTomatoSkin"])
            fleshComp = AddModel(node:CreateChild("Flesh"), halfFleshModels_[halfIdx],
                materials_["cookTomatoFlesh"])
            node:SetDeepEnabled(false)
            local startWorld = Vector3(7.36 + (i % 3) * 0.04, 1.56, -9.60 - (i % 2) * 0.05)
            local startLocal = Vector3(startWorld.x - WOK_BASE.x, startWorld.y - WOK_BASE.y,
                startWorld.z - WOK_BASE.z)
            pieces_[i] = {
                node = node, sm = nil, fleshComp = fleshComp, base = base, angle = angle,
                radius = r, phase = i * 0.7, kind = kind, startLocal = startLocal,
                endLocal = base, delay = (i - 1) * 0.03, scale = pieceScale, baseRot = baseRot,
            }
        else
            local blobModel = eggBlobModels_[(i - 7) % #eggBlobModels_ + 1]
            pieceScale = 0.85 + (i % 3) * 0.10
            base = Vector3(math.cos(angle) * r, WokSurfaceY(r) + 0.024, math.sin(angle) * r)
            node.position = base
            node.scale = Vector3(pieceScale, pieceScale, pieceScale)
            local baseRot = Quaternion(i * 53.0, Vector3.UP)
            node.rotation = baseRot
            sm = AddModel(node, blobModel, materials_["cookEggRaw"])
            node:SetDeepEnabled(false)
            local startWorld = Vector3(7.62 + (i % 2) * 0.02, 1.58, -9.64)
            local startLocal = Vector3(startWorld.x - WOK_BASE.x, startWorld.y - WOK_BASE.y,
                startWorld.z - WOK_BASE.z)
            pieces_[i] = {
                node = node, sm = sm, fleshComp = nil, base = base, angle = angle,
                radius = r, phase = i * 0.7, kind = kind, startLocal = startLocal,
                endLocal = base, delay = (i - 1) * 0.03, scale = pieceScale, baseRot = baseRot,
            }
        end
    end

    wokSteam_ = BuildSteam(root_, "CookWokSteam", Vector3(8.34, 1.64, STOVE_Z), 10, 0.085, WOK_STEAM_RISE)
end

-- ===== 汤锅（动态：厚壁开口锅、铰链锅盖、米层/粥面/木勺、蒸汽） =====

local function BuildPot()
    potNode_ = NewNode(root_, "CookPot", POT_BASE)
    local pb = PropBuilder.new()
    -- 厚壁开口锅：外壁上行 → 锅沿 → 内壁下行 → 锅底（双面材质）
    pb:Add("cookPotSteel", LatheGeometry({
        Vector2(0.0, 0.015), Vector2(0.168, 0.015), Vector2(0.180, 0.030),
        Vector2(0.195, 0.255), Vector2(0.200, 0.262), Vector2(0.190, 0.268),
        Vector2(0.184, 0.255), Vector2(0.170, 0.045), Vector2(0.100, 0.032),
        Vector2(0.0, 0.032),
    }, 28))
    for _, sx in ipairs({ -0.205, 0.205 }) do
        pb:Add("ktDark", ChamferBoxGeometry(0.050, 0.032, 0.10, 0.008)
            :Translate(sx, 0.205, 0))
    end
    PropBuilder.Attach(potNode_, pb:Build(), materials_)

    -- 锅盖：铰链在锅沿后侧，揭开时前沿抬起（不再整片悬空）
    lidNode_ = NewNode(potNode_, "CookPotLid", Vector3(0, 0.265, -0.19))
    local lb = PropBuilder.new()
    lb:Add("cookPotSteel", CylinderGeometry(0.198, 0.204, 0.022, 24):Translate(0, 0.011, 0.19))
    lb:Add("cookPotSteel", TorusGeometry(0.198, 0.008, 6, 24)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.022, 0.19))
    lb:Add("ktDark", SphereGeometry(0.032, 12, 8):Translate(0, 0.046, 0.19))
    PropBuilder.Attach(lidNode_, lb:Build(), materials_)

    -- 米层（加米后出现）：米粒贴图圆面 + 薄米层
    riceNode_ = NewNode(potNode_, "CookRiceLayer", Vector3(0, 0.176, 0))
    AddModel(riceNode_, CylinderGeometry(0.175, 0.175, 0.014, 24):Translate(0, -0.002, 0):ToModel(),
        materials_["cookRice"])
    local riceTop = NewNode(riceNode_, "RiceTop", Vector3(0, 0.008, 0))
    riceTop.rotation = Quaternion(90.0, Vector3.RIGHT)
    AddModel(riceTop, CircleGeometry(0.174, 28):ToModel(), materials_["cookRiceTex"], false)
    riceNode_:SetDeepEnabled(false)

    -- 粥面（米粒+葱花+小米贴图）+ 立体葱花 + 木勺（搅拌时整体转动）
    porridgeNode_ = NewNode(potNode_, "CookPorridge", Vector3.ZERO)
    local surf = NewNode(porridgeNode_, "PorridgeSurface", Vector3(0, 0.206, 0))
    surf.rotation = Quaternion(90.0, Vector3.RIGHT)
    AddModel(surf, CircleGeometry(0.175, 28):ToModel(), materials_["cookPorridgeTex"], false)
    local dotModel = BoxGeometry(0.020, 0.005, 0.012):ToModel()
    local dots = {
        Vector3(-0.06, 0.212, 0.03), Vector3(0.05, 0.212, -0.04),
        Vector3(0.02, 0.212, 0.07), Vector3(-0.03, 0.212, -0.07),
    }
    for i, d in ipairs(dots) do
        local dn = NewNode(porridgeNode_, "CookPorridgeScallion" .. i, d)
        AddModel(dn, dotModel, materials_["ktScallion"], false)
    end
    -- 木勺（勺头在粥里，柄斜伸出锅沿）
    local lb2 = PropBuilder.new()
    PropTube(lb2, "bkWoodFurn", Vector3(0.045, 0.215, 0.020), Vector3(0.235, 0.365, -0.095), 0.012, 10)
    lb2:Add("ktSteel", SphereGeometry(0.038, 12, 8):Scale(1.0, 0.45, 1.0)
        :Translate(0.045, 0.212, 0.020))
    PropBuilder.Attach(porridgeNode_, lb2:Build(), materials_)
    porridgeNode_:SetDeepEnabled(false)

    potSteam_ = BuildSteam(root_, "CookPotSteam", Vector3(9.06, 1.82, STOVE_Z), 8, 0.065, POT_STEAM_RISE)
end

-- ===== 地面站位光圈 =====

local function BuildMarkers()
    local mb = PropBuilder.new()
    mb:Add("cookMarker", TorusGeometry(0.36, 0.026, 8, 32)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)), { castShadows = false })
    mb:Add("cookMarker", TorusGeometry(0.27, 0.010, 6, 28)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)), { castShadows = false })
    local markerProp = mb:Build()
    for i = 1, 2 do
        local node = NewNode(root_, "CookMarker" .. i)
        PropBuilder.Attach(node, markerProp, materials_)
        node:SetDeepEnabled(false)
        markers_[i] = node
    end
end

-- ===== 悬浮箭头路标（悬在目标操作台 / 厨房入口上方，指向下方目标） =====

local function BuildWaypoints()
    local wb = PropBuilder.new()
    -- 竖直箭杆 + 倒置锥形箭头（Cone 默认尖端朝 +Y，绕 X 转 180° 后朝下）
    wb:Add("cookGuideArrow", CylinderGeometry(0.030, 0.030, 0.22, 12):Translate(0, 0.10, 0),
        { castShadows = false })
    wb:Add("cookGuideArrow", ConeGeometry(0.110, 0.21, 16)
        :ApplyQuaternion(Quaternion(180.0, Vector3.RIGHT))
        :Translate(0, -0.11, 0), { castShadows = false })
    local prop = wb:Build()
    for i = 1, 2 do
        local node = NewNode(root_, "CookWaypoint" .. i)
        PropBuilder.Attach(node, prop, materials_)
        node:SetDeepEnabled(false)
        waypoints_[i] = node
    end
end

-- ===== 成品：番茄炒蛋盘、砂锅粥碗 =====

---@param parent Node
local function BuildDishMound(parent)
    local node = parent:CreateChild("DishMound")
    local geo = node:CreateComponent("CustomGeometry")
    geo.castShadows = false
    geo.material = materials_["cookDishTomatoEgg"]
    geo:BeginGeometry(0, TRIANGLE_LIST)
    local radius = 0.122
    local rings = 4
    local segs = 24
    ---@param rr number
    ---@param a number
    ---@return Vector3
    local function Pos(rr, a)
        local r = radius * rr
        local h = 0.006 + 0.036 * (1.0 - rr * rr)
        return Vector3(r * math.cos(a), h, r * math.sin(a))
    end
    ---@param rr number
    ---@param a number
    local function Vertex(rr, a)
        local p = Pos(rr, a)
        geo:DefineVertex(p)
        geo:DefineNormal(Vector3(0, 1, 0))
        geo:DefineTexCoord(Vector2(0.5 + p.x / (radius * 2.0), 0.5 + p.z / (radius * 2.0)))
    end
    for s = 0, segs - 1 do
        local a0 = s / segs * math.pi * 2.0
        local a1 = (s + 1) / segs * math.pi * 2.0
        Vertex(0.0, a0)
        Vertex(1.0 / rings, a0)
        Vertex(1.0 / rings, a1)
        for k = 1, rings - 1 do
            local r0 = k / rings
            local r1 = (k + 1) / rings
            Vertex(r0, a0)
            Vertex(r1, a0)
            Vertex(r0, a1)
            Vertex(r0, a1)
            Vertex(r1, a0)
            Vertex(r1, a1)
        end
    end
    geo:Commit()
    node.position = Vector3(0, 0.020, 0)
end

---@param spot Vector3
---@return Node, SteamPuff[]
local function CreateTomatoEggPlate(spot)
    local node = NewNode(root_, "ServedTomatoEgg", spot)
    local pb = PropBuilder.new()
    pb:Add("porcelainW", CylinderGeometry(0.155, 0.110, 0.018, 28):Translate(0, 0.009, 0))
    pb:Add("porcelainW", TorusGeometry(0.153, 0.008, 8, 28)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.018, 0))
    PropBuilder.Attach(node, pb:Build(), materials_)
    BuildDishMound(node)
    -- 葱花点缀
    local dotModel = BoxGeometry(0.020, 0.006, 0.010):ToModel()
    for i, d in ipairs({ Vector3(-0.04, 0.058, 0.02), Vector3(0.03, 0.058, -0.03),
        Vector3(0.05, 0.055, 0.04) }) do
        local dn = NewNode(node, "PlateScallion" .. i, d)
        AddModel(dn, dotModel, materials_["ktScallion"], false)
    end
    local puffs = BuildSteam(node, "PlateSteam", Vector3(0, 0.07, 0), 4, 0.035, 0.28)
    SetSteam(puffs, true)
    return node, puffs
end

---@param spot Vector3
---@return Node, SteamPuff[]
local function CreatePorridgeBowl(spot)
    local node = NewNode(root_, "ServedPorridge", spot)
    local pb = PropBuilder.new()
    -- 厚壁白瓷碗（双面材质，内壁可见）
    pb:Add("cookPorcelain", LatheGeometry({
        Vector2(0.0, 0.006), Vector2(0.060, 0.006), Vector2(0.092, 0.042),
        Vector2(0.112, 0.084), Vector2(0.118, 0.092), Vector2(0.108, 0.094),
        Vector2(0.092, 0.050), Vector2(0.055, 0.020), Vector2(0.0, 0.020),
    }, 26))
    PropBuilder.Attach(node, pb:Build(), materials_)
    local surf = NewNode(node, "BowlPorridge", Vector3(0, 0.086, 0))
    surf.rotation = Quaternion(90.0, Vector3.RIGHT)
    AddModel(surf, CircleGeometry(0.098, 24):ToModel(), materials_["cookPorridgeTex"], false)
    local dotModel = BoxGeometry(0.018, 0.005, 0.010):ToModel()
    local dots = {
        Vector3(-0.04, 0.090, 0.02), Vector3(0.03, 0.090, -0.03),
        Vector3(0.05, 0.090, 0.03), Vector3(-0.02, 0.090, -0.05),
        Vector3(0.0, 0.090, 0.06),
    }
    for i, d in ipairs(dots) do
        local dn = NewNode(node, "PorridgeScallion" .. i, d)
        AddModel(dn, dotModel, materials_["ktScallion"], false)
    end
    -- 木勺斜插在碗里
    local sp = PropBuilder.new()
    PropTube(sp, "bkWoodFurn", Vector3(0.045, 0.085, 0.025), Vector3(0.165, 0.175, 0.105), 0.010, 8)
    PropBuilder.Attach(node, sp:Build(), materials_)
    local puffs = BuildSteam(node, "BowlSteam", Vector3(0, 0.09, 0), 4, 0.03, 0.26)
    SetSteam(puffs, true)
    return node, puffs
end

-- ===== 音效 =====

local function BuildAudio()
    chopSound_ = cache:GetResource("Sound", "audio/sfx/chop_trotter.mp3")
    stirSound_ = cache:GetResource("Sound", "audio/sfx/stir_fry_beef.mp3")
    for i = 1, 3 do
        local node = NewNode(root_, "CookChopAudio" .. i)
        local src = node:CreateComponent("SoundSource")
        if src ~= nil then
            src.soundType = SOUND_EFFECT
            chopSources_[i] = src
        end
    end
    local sn = NewNode(root_, "CookStirAudio")
    stirSource_ = sn:CreateComponent("SoundSource")
    if stirSource_ ~= nil then
        stirSource_.soundType = SOUND_EFFECT
    end
end

---@param rate number
---@param gain? number
local function PlayChop(rate, gain)
    if chopSound_ == nil or #chopSources_ == 0 then
        return
    end
    chopSourceIndex_ = chopSourceIndex_ % #chopSources_ + 1
    local src = chopSources_[chopSourceIndex_]
    if src ~= nil then
        src:Play(chopSound_, chopSound_:GetFrequency() * rate, gain or 0.85)
    end
end

---@param rate number
---@param gain? number
local function PlayStir(rate, gain)
    if stirSound_ == nil or stirSource_ == nil then
        return
    end
    stirSource_:Play(stirSound_, stirSound_:GetFrequency() * rate, gain or 0.9)
end

-- ===== 交互判定 =====

---@return boolean
local function Animating()
    return chopT_ >= 0 or eggT_ >= 0 or loadT_ >= 0 or tossT_ >= 0 or lidT_ >= 0 or wobbleT_ >= 0
end

---@param px number
---@param pz number
---@return string|nil action
---@return string|nil label
---@return table|nil station
local function Evaluate(px, pz)
    if Animating() then
        return nil, nil, nil
    end
    if recipe_ == "idle" then
        if InStation(px, pz, STATIONS.prep) then
            return "startTomato", "做番茄", STATIONS.prep
        end
        if InStation(px, pz, STATIONS.pot) then
            return "startPorridge", "熬粥", STATIONS.pot
        end
        return nil, nil, nil
    elseif recipe_ == "tomato" then
        if step_ == "chop" or step_ == "egg" then
            if InStation(px, pz, STATIONS.prep) then
                if step_ == "chop" then
                    return "chop", "切番茄", STATIONS.prep
                end
                return "egg", "打蛋", STATIONS.prep
            end
        elseif step_ == "toWok" then
            if InStation(px, pz, STATIONS.wok) then
                return "toWok", "下锅", STATIONS.wok
            end
        elseif step_ == "stir" then
            if InStation(px, pz, STATIONS.wok) then
                return "stir", "翻炒", STATIONS.wok
            end
        elseif step_ == "toPlate" then
            if InStation(px, pz, STATIONS.pass) then
                return "serveTomato", "出餐", STATIONS.pass
            end
        end
        return nil, nil, nil
    elseif recipe_ == "porridge" then
        if step_ == "rice" or step_ == "water" or step_ == "stirPorridge" then
            if InStation(px, pz, STATIONS.pot) then
                if step_ == "rice" then
                    return "rice", "加米", STATIONS.pot
                elseif step_ == "water" then
                    return "water", "加水", STATIONS.pot
                end
                return "stirPorridge", "搅拌", STATIONS.pot
            end
        elseif step_ == "toPlate" then
            if InStation(px, pz, STATIONS.pass) then
                return "servePorridge", "出餐", STATIONS.pass
            end
        end
        return nil, nil, nil
    end
    return nil, nil, nil
end

--- 当前步骤对应的操作台（用于相机聚焦、光圈和提示）
---@return table|nil
local function StepStation()
    if recipe_ == "tomato" then
        if step_ == "chop" or step_ == "egg" or step_ == "eggAnim" then
            return STATIONS.prep
        elseif step_ == "toWok" or step_ == "loading" or step_ == "stir" then
            return STATIONS.wok
        elseif step_ == "toPlate" then
            return STATIONS.pass
        end
    elseif recipe_ == "porridge" then
        if step_ == "rice" or step_ == "riceAnim" or step_ == "water"
            or step_ == "waterAnim" or step_ == "stirPorridge" then
            return STATIONS.pot
        elseif step_ == "toPlate" then
            return STATIONS.pass
        end
    end
    return nil
end

--- 玩家当前应聚焦的操作台（含动画中）
---@param px number
---@param pz number
---@return table|nil
local function FocusStation(px, pz)
    if recipe_ == "idle" then
        if InStation(px, pz, STATIONS.prep) then
            return STATIONS.prep
        end
        if InStation(px, pz, STATIONS.pot) then
            return STATIONS.pot
        end
        return nil
    end
    local st = StepStation()
    if st ~= nil and InStation(px, pz, st) then
        return st
    end
    return nil
end

---@return number
local function GaugePointer()
    local m = (gaugeT_ * GAUGE_SPEED) % 2.0
    if m <= 1.0 then
        return m
    end
    return 2.0 - m
end

---@param perfect integer
---@param need integer
---@return string rating, integer bonus
local function RatingOf(perfect, need)
    local ratio = perfect / need
    if ratio >= 0.8 then
        return "招牌", 10
    end
    if ratio >= 0.4 then
        return "不错", 4
    end
    return "普通", 0
end

-- ===== 状态重置 =====

local function ResetToIdle()
    recipe_ = "idle"
    step_ = ""
    chopDone_ = 0
    stirDone_ = 0
    perfect_ = 0
    gaugeT_ = 0.0
    chopT_ = -1.0
    eggT_ = -1.0
    loadT_ = -1.0
    tossT_ = -1.0
    lidT_ = -1.0
    wobbleT_ = -1.0

    for _, t in ipairs(tomatoes_) do
        t.node:SetDeepEnabled(true)
        t.chopped = false
        for _, half in ipairs(t.halves) do
            half:SetDeepEnabled(false)
        end
    end
    if eggA_ ~= nil then
        eggA_:SetDeepEnabled(true)
        eggA_.position = EGG_A_REST
        eggA_.rotation = Quaternion.IDENTITY
        eggA_.scale = Vector3(0.028, 0.028, 0.028)
    end
    if eggLiquidNode_ ~= nil then
        eggLiquidNode_:SetDeepEnabled(false)
    end
    if knifeNode_ ~= nil then
        knifeNode_.position = KNIFE_REST
        knifeNode_.rotation = KNIFE_REST_ROT
    end

    if wokNode_ ~= nil then
        wokNode_.position = WOK_BASE
        wokNode_.rotation = Quaternion.IDENTITY
    end
    for _, p in ipairs(pieces_) do
        p.node:SetDeepEnabled(false)
        p.node.position = p.base
        p.node.rotation = p.baseRot
        p.node.scale = Vector3(p.scale, p.scale, p.scale)
        if p.kind == "tomato" then
            if p.fleshComp ~= nil then
                p.fleshComp.material = materials_["cookTomatoFlesh"]
            end
        elseif p.sm ~= nil then
            p.sm.material = materials_["cookEggRaw"]
        end
    end
    if oilNode_ ~= nil then
        oilNode_:SetDeepEnabled(false)
    end
    if flameNode_ ~= nil then
        flameNode_:SetDeepEnabled(false)
    end
    SetSteam(wokSteam_, false)

    if lidNode_ ~= nil then
        lidNode_.position = Vector3(0, 0.265, -0.19)
        lidNode_.rotation = Quaternion.IDENTITY
    end
    if riceNode_ ~= nil then
        riceNode_:SetDeepEnabled(false)
    end
    if porridgeNode_ ~= nil then
        porridgeNode_:SetDeepEnabled(false)
        porridgeNode_.rotation = Quaternion.IDENTITY
        porridgeNode_.scale = Vector3.ONE
    end
    SetSteam(potSteam_, false)
end

-- ===== 各步骤操作 =====

local function StartChop()
    if chopDone_ >= TOMATO_NEED then
        return
    end
    local t = tomatoes_[chopDone_ + 1]
    chopTarget_ = t.base
    chopT_ = 0.0
    chopImpact_ = false
    PlayChop(0.95 + chopDone_ * 0.06)
end

local function StartEgg()
    step_ = "eggAnim"
    eggT_ = 0.0
    eggCracked_ = false
end

local function StartLoading()
    step_ = "loading"
    loadT_ = 0.0
    for _, t in ipairs(tomatoes_) do
        for _, half in ipairs(t.halves) do
            half:SetDeepEnabled(false)
        end
    end
    if eggLiquidNode_ ~= nil then
        eggLiquidNode_:SetDeepEnabled(false)
    end
    for _, p in ipairs(pieces_) do
        p.node:SetDeepEnabled(true)
        p.node.position = p.startLocal
        p.node.rotation = p.baseRot
        local sc0 = p.scale * 0.7
        p.node.scale = Vector3(sc0, sc0, sc0)
    end
    PlayStir(1.0)
end

local function DoStir()
    if step_ ~= "stir" then
        return
    end
    local perfect = math.abs(GaugePointer() - 0.5) <= ZONE_HALF
    stirDone_ = stirDone_ + 1
    if perfect then
        perfect_ = perfect_ + 1
        CookingHUD.Toast("完美翻炒！", 0.7)
        CookingHUD.FlashGauge(1.0)
    else
        CookingHUD.Toast("翻炒 +1", 0.5)
    end
    tossT_ = 0.0
    PlayStir(0.94 + math.random() * 0.14)
    if stirDone_ >= TOSS_NEED then
        step_ = "toPlate"
        for _, p in ipairs(pieces_) do
            if p.kind == "tomato" then
                if p.fleshComp ~= nil then
                    p.fleshComp.material = materials_["cookTomatoCooked"]
                end
            elseif p.sm ~= nil then
                p.sm.material = materials_["cookEggCooked"]
            end
        end
        CookingHUD.Toast("番茄炒蛋出锅！端到岛台装盘", 1.8)
    end
end

local function StartLid(purpose)
    lidPurpose_ = purpose
    lidT_ = 0.0
    lidApplied_ = false
    if purpose == "rice" then
        step_ = "riceAnim"
        PlayStir(0.78, 0.7)
    else
        step_ = "waterAnim"
        PlayStir(0.86, 0.7)
    end
end

local function DoPorridgeStir()
    if step_ ~= "stirPorridge" then
        return
    end
    local perfect = math.abs(GaugePointer() - 0.5) <= ZONE_HALF
    stirDone_ = stirDone_ + 1
    if perfect then
        perfect_ = perfect_ + 1
        CookingHUD.Toast("火候正好！", 0.7)
        CookingHUD.FlashGauge(1.0)
    else
        CookingHUD.Toast("搅拌 +1", 0.5)
    end
    wobbleT_ = 0.0
    PlayStir(0.82 + math.random() * 0.10, 0.65)
    if stirDone_ >= PORRIDGE_STIR_NEED then
        step_ = "toPlate"
        CookingHUD.Toast("砂锅粥熬好了！端到岛台出餐", 1.8)
    end
end

---@param kind "tomato"|"porridge"
local function ServeDish(kind)
    local spotIdx = nextSpot_
    nextSpot_ = nextSpot_ % #PASS_SPOTS + 1
    for i = #served_, 1, -1 do
        if served_[i].spot == spotIdx then
            served_[i].node:Remove()
            table.remove(served_, i)
        end
    end
    local spot = PASS_SPOTS[spotIdx]
    local node
    local puffs
    local reward
    local name
    local need
    if kind == "tomato" then
        node, puffs = CreateTomatoEggPlate(spot)
        reward = 18
        name = "番茄炒蛋"
        need = TOSS_NEED
    else
        node, puffs = CreatePorridgeBowl(spot)
        reward = 12
        name = "砂锅粥"
        need = PORRIDGE_STIR_NEED
    end
    node.scale = Vector3(0.6, 0.6, 0.6)
    served_[#served_ + 1] = { node = node, spot = spotIdx, puffs = puffs, pop = 0.0 }
    local rating, bonus = RatingOf(perfect_, need)
    reward = reward + bonus
    servedCount_ = servedCount_ + 1
    coins_ = coins_ + reward
    CookingHUD.SetStats(servedCount_, TARGET_SERVED, coins_)
    local msg = string.format("出餐：%s（%s）+¥%d", name, rating, reward)
    if servedCount_ == TARGET_SERVED then
        msg = msg .. " · 今晚目标达成！"
        CookingHUD.Toast(msg, 2.8)
    else
        CookingHUD.Toast(msg, 2.0)
    end
    ResetToIdle()
end

local function Press()
    local act = Evaluate(lastPx_, lastPz_)
    if act == nil then
        return
    end
    if act == "startTomato" then
        recipe_ = "tomato"
        step_ = "chop"
        chopDone_ = 0
        stirDone_ = 0
        perfect_ = 0
        CookingHUD.Toast("开始做 番茄炒蛋", 1.2)
    elseif act == "startPorridge" then
        recipe_ = "porridge"
        step_ = "rice"
        stirDone_ = 0
        perfect_ = 0
        CookingHUD.Toast("开始熬 砂锅粥", 1.2)
    elseif act == "chop" then
        StartChop()
    elseif act == "egg" then
        StartEgg()
    elseif act == "toWok" then
        StartLoading()
    elseif act == "stir" then
        DoStir()
    elseif act == "rice" then
        StartLid("rice")
    elseif act == "water" then
        StartLid("water")
    elseif act == "stirPorridge" then
        DoPorridgeStir()
    elseif act == "serveTomato" then
        ServeDish("tomato")
    elseif act == "servePorridge" then
        ServeDish("porridge")
    end
end

-- ===== 每帧动画 =====

---@param dt number
local function UpdateChop(dt)
    if chopT_ < 0 then
        return
    end
    chopT_ = chopT_ + dt
    local t = chopT_
    local target = chopTarget_
    local rest = KNIFE_REST
    local aboveY = BOARD_TOP + CHOP_LIFT
    local downY = BOARD_TOP + 0.004

    -- 命中判定：越过落刀时刻即触发（低帧率下跨过整个区间也不会漏判）
    if t >= CHOP_IMPACT_T and not chopImpact_ then
        chopImpact_ = true
        local idx = chopDone_ + 1
        local tom = tomatoes_[idx]
        if tom ~= nil then
            tom.node:SetDeepEnabled(false)
            tom.chopped = true
            for _, half in ipairs(tom.halves) do
                half:SetDeepEnabled(true)
            end
        end
        chopDone_ = chopDone_ + 1
        if chopDone_ >= TOMATO_NEED then
            step_ = "egg"
            CookingHUD.Toast("番茄切好了，接着打蛋", 1.2)
        end
    end

    if t < 0.14 then
        local k = t / 0.14
        local pos = LerpVec(rest, Vector3(target.x, aboveY, target.z), k)
        knifeNode_.position = pos
        knifeNode_.rotation = Quaternion(10.0 * (1.0 - k), Vector3.UP)
    elseif t < 0.24 then
        local k = (t - 0.14) / 0.10
        knifeNode_.position = Vector3(target.x, aboveY + (downY - aboveY) * k, target.z)
        knifeNode_.rotation = Quaternion.IDENTITY
    elseif t < 0.32 then
        knifeNode_.position = Vector3(target.x, downY, target.z)
        knifeNode_.rotation = Quaternion.IDENTITY
    else
        local k = math.min(1.0, (t - 0.32) / (CHOP_TIME - 0.32))
        local pos = LerpVec(Vector3(target.x, downY, target.z), rest, k)
        pos.y = pos.y + 0.08 * math.sin(math.pi * k)
        knifeNode_.position = pos
        knifeNode_.rotation = Quaternion(10.0 * k, Vector3.UP)
    end
    if t >= CHOP_TIME then
        chopT_ = -1.0
        knifeNode_.position = rest
        knifeNode_.rotation = KNIFE_REST_ROT
    end
end

---@param dt number
local function UpdateEgg(dt)
    if eggT_ < 0 then
        return
    end
    eggT_ = eggT_ + dt
    local t = eggT_
    local above = Vector3(BOWL_POS.x, BOARD_TOP + 0.21, BOWL_POS.z)
    local drop = Vector3(BOWL_POS.x, BOARD_TOP + 0.085, BOWL_POS.z)
    if t < 0.32 then
        local k = t / 0.32
        local pos = LerpVec(EGG_A_REST, above, k)
        pos.y = pos.y + 0.10 * math.sin(math.pi * k)
        eggA_.position = pos
        eggA_.rotation = Quaternion(65.0 * k, Vector3.RIGHT)
    elseif t < EGG_CRACK_T then
        local k = (t - 0.32) / (EGG_CRACK_T - 0.32)
        eggA_.position = LerpVec(above, drop, k)
        eggA_.rotation = Quaternion(65.0 + 25.0 * k, Vector3.RIGHT)
    else
        eggA_.position = drop
    end
    if t >= EGG_CRACK_T and not eggCracked_ then
        eggCracked_ = true
        eggA_:SetDeepEnabled(false)
        eggLiquidNode_:SetDeepEnabled(true)
        PlayChop(1.25, 0.8)
    end
    if eggT_ >= EGG_TIME then
        eggT_ = -1.0
        step_ = "toWok"
        CookingHUD.Toast("备菜完成，端去炒锅下锅", 1.4)
    end
end

---@param dt number
local function UpdateLoading(dt)
    if loadT_ < 0 then
        return
    end
    loadT_ = loadT_ + dt
    for _, p in ipairs(pieces_) do
        local k = math.max(0.0, math.min(1.0, (loadT_ - p.delay) / 0.38))
        local s = p.startLocal
        local e = p.endLocal
        p.node.position = Vector3(
            s.x + (e.x - s.x) * k,
            s.y + (e.y - s.y) * k + 0.34 * math.sin(math.pi * k),
            s.z + (e.z - s.z) * k)
        local sc = p.scale * (0.7 + 0.3 * k)
        p.node.scale = Vector3(sc, sc, sc)
    end
    if loadT_ >= LOAD_TIME then
        loadT_ = -1.0
        step_ = "stir"
        stirDone_ = 0
        perfect_ = 0
        gaugeT_ = 0.0
        for _, p in ipairs(pieces_) do
            p.node.position = p.base
            p.node.rotation = p.baseRot
            p.node.scale = Vector3(p.scale, p.scale, p.scale)
        end
        if oilNode_ ~= nil then
            oilNode_:SetDeepEnabled(true)
        end
        if flameNode_ ~= nil then
            flameNode_:SetDeepEnabled(true)
        end
        SetSteam(wokSteam_, true)
        CookingHUD.Toast("食材下锅！看准绿区翻炒", 1.6)
    end
end

---@param dt number
local function UpdateToss(dt)
    if tossT_ < 0 then
        return
    end
    tossT_ = tossT_ + dt
    local p = math.min(1.0, tossT_ / TOSS_TIME)
    local bounce = math.sin(math.pi * p)
    wokNode_.position = Vector3(WOK_BASE.x, WOK_BASE.y + 0.055 * bounce, WOK_BASE.z)
    wokNode_.rotation = Quaternion(6.0 * bounce, Vector3.RIGHT)
    for _, piece in ipairs(pieces_) do
        local jump = math.sin(math.pi * p) * (0.075 + 0.045 * math.sin(piece.phase))
        local a = piece.angle + 0.55 * p
        local x = math.cos(a) * piece.radius
        local z = math.sin(a) * piece.radius
        piece.node.position = Vector3(x, piece.base.y + jump, z)
        local spin = (piece.kind == "tomato" and 1.0 or -1.0) * 110.0 * p
        piece.node.rotation = Quaternion(math.deg(a) + spin, Vector3.UP)
    end
    if tossT_ >= TOSS_TIME then
        tossT_ = -1.0
        wokNode_.position = WOK_BASE
        wokNode_.rotation = Quaternion.IDENTITY
        for _, piece in ipairs(pieces_) do
            piece.node.position = piece.base
            piece.node.rotation = piece.baseRot
        end
    end
end

---@param dt number
local function UpdateLid(dt)
    if lidT_ < 0 then
        return
    end
    lidT_ = lidT_ + dt
    local p = math.min(1.0, lidT_ / LID_TIME)
    local lift = math.sin(math.pi * p)
    lidNode_.rotation = Quaternion(-58.0 * lift, Vector3.RIGHT)
    if p >= 0.35 and not lidApplied_ then
        lidApplied_ = true
        if lidPurpose_ == "rice" then
            riceNode_:SetDeepEnabled(true)
        else
            riceNode_:SetDeepEnabled(false)
            porridgeNode_:SetDeepEnabled(true)
        end
    end
    if lidT_ >= LID_TIME then
        lidT_ = -1.0
        if lidPurpose_ == "rice" then
            lidNode_.rotation = Quaternion.IDENTITY
            step_ = "water"
            CookingHUD.Toast("米下锅了，接着加水", 1.2)
        else
            step_ = "stirPorridge"
            stirDone_ = 0
            perfect_ = 0
            gaugeT_ = 0.0
            SetSteam(potSteam_, true)
            -- 熬粥时锅盖留一条缝（绕后铰链抬起 20°），露出粥面和木勺
            lidNode_.rotation = Quaternion(-20.0, Vector3.RIGHT)
            CookingHUD.Toast("水开了！看准绿区搅拌熬粥", 1.6)
        end
    end
end

---@param dt number
local function UpdateWobble(dt)
    if wobbleT_ < 0 then
        return
    end
    wobbleT_ = wobbleT_ + dt
    local p = math.min(1.0, wobbleT_ / 0.45)
    local s = math.sin(math.pi * p)
    if porridgeNode_ ~= nil then
        porridgeNode_.rotation = Quaternion(50.0 * s, Vector3.UP)
        local sc = 1.0 + 0.025 * s
        porridgeNode_.scale = Vector3(sc, 1.0, sc)
    end
    if wobbleT_ >= 0.45 then
        wobbleT_ = -1.0
        if porridgeNode_ ~= nil then
            porridgeNode_.rotation = Quaternion.IDENTITY
            porridgeNode_.scale = Vector3.ONE
        end
    end
end

---@param list SteamPuff[]
---@param t number
local function UpdateSteamList(list, t)
    for _, s in ipairs(list) do
        if s.active then
            local p = (t * s.speed + s.phase) % 1.0
            local fade = math.sin(math.pi * p)
            s.node.position = Vector3(
                s.base.x + s.dx + 0.025 * math.sin(t * 2.0 + s.phase * 6.0),
                s.base.y + p * s.rise,
                s.base.z + s.dz + 0.025 * math.cos(t * 1.7 + s.phase * 5.0))
            local sc = 0.018 + p * 0.050 * fade + 0.010 * fade
            s.node.scale = Vector3(sc, sc * 1.2, sc)
        end
    end
end

---@param dt number
local function UpdateServed(dt)
    for _, d in ipairs(served_) do
        if d.pop < 1.0 then
            d.pop = math.min(1.0, d.pop + dt / 0.22)
            local k = 1.0 - (1.0 - d.pop) * (1.0 - d.pop)
            local sc = 0.6 + 0.4 * k
            d.node.scale = Vector3(sc, sc, sc)
        end
        UpdateSteamList(d.puffs, steamTime_)
    end
end

-- ===== HUD / 按钮 / 光圈 =====

local function UpdateHud(inKitchen)
    local visible = inKitchen or recipe_ ~= "idle"
    CookingHUD.SetVisible(visible)
    local title = "后厨备餐"
    local stepText = "番茄炒蛋 / 砂锅粥"
    local hint = "站到发光圆环处：案板做番茄炒蛋，汤锅熬砂锅粥"
    if recipe_ == "idle" then
        if action_ == "startTomato" then
            hint = "按 E / 空格 或点右下按钮，开始做番茄炒蛋"
        elseif action_ == "startPorridge" then
            hint = "按 E / 空格 或点右下按钮，开始熬砂锅粥"
        end
    elseif recipe_ == "tomato" then
        title = "番茄炒蛋"
        if step_ == "chop" then
            stepText = string.format("切番茄 %d/%d", chopDone_, TOMATO_NEED)
            hint = action_ ~= nil and "按 E / 空格 或点右下按钮切一刀" or "走到案板前的光圈处"
        elseif step_ == "egg" then
            stepText = "打蛋入碗"
            hint = action_ ~= nil and "按 E / 空格 或点右下按钮打蛋" or "走到案板前的光圈处"
        elseif step_ == "eggAnim" then
            stepText = "打蛋入碗…"
            hint = ""
        elseif step_ == "toWok" then
            stepText = "备菜完成 · 去炒锅下锅"
            hint = action_ ~= nil and "按 E / 空格 或点右下按钮下锅" or "走到燃气灶左侧炒锅前"
        elseif step_ == "loading" then
            stepText = "食材下锅…"
            hint = ""
        elseif step_ == "stir" then
            stepText = string.format("翻炒 %d/%d", stirDone_, TOSS_NEED)
            hint = action_ ~= nil and "看准绿区按 E / 空格 或点右下按钮" or "走到炒锅前的光圈处"
        elseif step_ == "toPlate" then
            stepText = "出锅！端到中央岛台装盘"
            hint = action_ ~= nil and "按 E / 空格 或点右下按钮出餐" or "走到岛台前的光圈处"
        end
    elseif recipe_ == "porridge" then
        title = "砂锅粥"
        if step_ == "rice" then
            stepText = "加米"
            hint = action_ ~= nil and "按 E / 空格 或点右下按钮加米" or "走到汤锅前的光圈处"
        elseif step_ == "riceAnim" then
            stepText = "加米…"
            hint = ""
        elseif step_ == "water" then
            stepText = "加水"
            hint = action_ ~= nil and "按 E / 空格 或点右下按钮加水" or "走到汤锅前的光圈处"
        elseif step_ == "waterAnim" then
            stepText = "加水…"
            hint = ""
        elseif step_ == "stirPorridge" then
            stepText = string.format("搅拌熬粥 %d/%d", stirDone_, PORRIDGE_STIR_NEED)
            hint = action_ ~= nil and "看准绿区按 E / 空格 或点右下按钮" or "走到汤锅前的光圈处"
        elseif step_ == "toPlate" then
            stepText = "粥熬好了！端到中央岛台出餐"
            hint = action_ ~= nil and "按 E / 空格 或点右下按钮出餐" or "走到岛台前的光圈处"
        end
    end
    CookingHUD.SetState(title, stepText, hint)
    local showGauge = step_ == "stir" or step_ == "stirPorridge"
    if showGauge then
        CookingHUD.SetGauge(true, GaugePointer(), ZONE_HALF,
            string.format("完美火候 %d · 指针落在绿区时按下", perfect_))
    else
        CookingHUD.SetGauge(false, 0.0, ZONE_HALF, "")
    end

    -- 右侧常驻步骤指引
    local guideTitle = "后厨做菜"
    ---@type { text: string, state: string }[]
    local guideLines = {}
    local footer = ""
    if recipe_ == "idle" then
        if not inKitchen then
            guideTitle = "后厨做菜"
            guideLines = {
                { text = "从左侧墙「厨房」门进入后厨", state = "info" },
                { text = "案板（左）：番茄炒蛋", state = "todo" },
                { text = "汤锅（右）：砂锅粥", state = "todo" },
            }
            footer = "靠近操作台会自动聚焦"
        else
            guideTitle = "选择菜品"
            guideLines = {
                { text = "案板（左）：番茄炒蛋", state = action_ == "startTomato" and "current" or "todo" },
                { text = "汤锅（右）：砂锅粥", state = action_ == "startPorridge" and "current" or "todo" },
            }
            footer = "站进光圈后按 E / 点右下按钮"
        end
    elseif recipe_ == "tomato" then
        guideTitle = "番茄炒蛋"
        local cur = 1
        if step_ == "egg" or step_ == "eggAnim" then
            cur = 2
        elseif step_ == "toWok" or step_ == "loading" then
            cur = 3
        elseif step_ == "stir" then
            cur = 4
        elseif step_ == "toPlate" then
            cur = 5
        end
        local texts = {
            string.format("切番茄 %d/%d", chopDone_, TOMATO_NEED),
            "打蛋入碗",
            "炒锅下锅",
            string.format("翻炒 %d/%d", stirDone_, TOSS_NEED),
            "岛台装盘出餐",
        }
        for i = 1, 5 do
            local state = "todo"
            if i < cur then
                state = "done"
            elseif i == cur then
                state = "current"
            end
            guideLines[i] = { text = texts[i] or "", state = state }
        end
        footer = action_ ~= nil and "按 E / 空格 或点右下按钮" or "跟着地面光圈 / 空中箭头走"
    elseif recipe_ == "porridge" then
        guideTitle = "砂锅粥"
        local cur = 1
        if step_ == "water" or step_ == "waterAnim" then
            cur = 2
        elseif step_ == "stirPorridge" then
            cur = 3
        elseif step_ == "toPlate" then
            cur = 4
        end
        local texts = {
            "汤锅加米",
            "加水",
            string.format("搅拌熬粥 %d/%d", stirDone_, PORRIDGE_STIR_NEED),
            "岛台出餐",
        }
        for i = 1, 4 do
            local state = "todo"
            if i < cur then
                state = "done"
            elseif i == cur then
                state = "current"
            end
            guideLines[i] = { text = texts[i] or "", state = state }
        end
        footer = action_ ~= nil and "按 E / 空格 或点右下按钮" or "跟着地面光圈 / 空中箭头走"
    end
    CookingHUD.SetGuide(guideTitle, guideLines, footer)
end

--- 自定义琥珀色圆形动作按钮（替换 VirtualControls 默认描边圆）
---@param btn VirtualButton
local function StyleActionButton(btn)
    btn.render = function(self, ctx)
        if not self:isVisible() or not self._shouldShow then
            return
        end
        local x, y = self:getCenter()
        local r = self.radius * self.currentScale
        local alpha = math.floor(255 * math.max(0.0, math.min(1.0, self.currentOpacity)))
        local pressed = self.isModernPressed
        -- 外发光
        nvgBeginPath(ctx)
        nvgCircle(ctx, x, y, r + 8)
        nvgFillColor(ctx, nvgRGBA(255, 190, 90, math.floor(alpha * (pressed and 0.24 or 0.15))))
        nvgFill(ctx)
        -- 主圆：上下渐变琥珀
        local grad = nvgLinearGradient(ctx, x, y - r, x, y + r,
            nvgRGBA(255, 216, 132, alpha),
            nvgRGBA(222, 142, 44, alpha))
        nvgBeginPath(ctx)
        nvgCircle(ctx, x, y, r)
        nvgFillPaint(ctx, grad)
        nvgFill(ctx)
        -- 深棕描边
        nvgBeginPath(ctx)
        nvgCircle(ctx, x, y, r - 1.5)
        nvgStrokeColor(ctx, nvgRGBA(74, 42, 14, 225))
        nvgStrokeWidth(ctx, 3)
        nvgStroke(ctx)
        -- 内高光弧
        nvgBeginPath(ctx)
        nvgArc(ctx, x, y, r - 9, -math.pi * 0.86, -math.pi * 0.22, NVG_CW)
        nvgStrokeColor(ctx, nvgRGBA(255, 250, 226, 120))
        nvgStrokeWidth(ctx, 3)
        nvgStroke(ctx)
        -- 按钮文字（自动缩到圆内）
        nvgFontFace(ctx, "vcfont")
        local baseSize = r * 0.48
        nvgFontSize(ctx, baseSize)
        local _, bounds = nvgTextBounds(ctx, 0, 0, self.label, nil)
        local textW = bounds and (bounds[3] - bounds[1]) or 0
        if textW > r * 1.45 then
            nvgFontSize(ctx, baseSize * (r * 1.45 / textW))
        end
        nvgTextAlign(ctx, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
        nvgFillColor(ctx, nvgRGBA(58, 32, 12, alpha))
        nvgText(ctx, x, y - 1, self.label, nil)
    end
end

--- 当前引导目标：返回世界坐标点、名称、以及是否还需要屏幕方向箭头
---@param px number
---@param pz number
---@param inKitchen boolean
---@return number|nil tx
---@return number|nil tz
---@return string label
---@return boolean wantArrow
local function GuideTarget(px, pz, inKitchen)
    if recipe_ ~= "idle" then
        local st = StepStation()
        if st == nil then
            return nil, nil, "", false
        end
        local label = "操作台"
        if st == STATIONS.prep then
            label = STATION_LABELS.prep
        elseif st == STATIONS.wok then
            label = STATION_LABELS.wok
        elseif st == STATIONS.pot then
            label = STATION_LABELS.pot
        elseif st == STATIONS.pass then
            label = STATION_LABELS.pass
        end
        return st.stand.x, st.stand.z, label, not InStation(px, pz, st)
    elseif inKitchen then
        local st = nil ---@type table|nil
        local label = ""
        if action_ == "startTomato" then
            st = STATIONS.prep
            label = STATION_LABELS.prep
        elseif action_ == "startPorridge" then
            st = STATIONS.pot
            label = STATION_LABELS.pot
        else
            local dpx, dpz = px - STATIONS.prep.stand.x, pz - STATIONS.prep.stand.z
            local dox, doz = px - STATIONS.pot.stand.x, pz - STATIONS.pot.stand.z
            if dpx * dpx + dpz * dpz <= dox * dox + doz * doz then
                st = STATIONS.prep
                label = STATION_LABELS.prep
            else
                st = STATIONS.pot
                label = STATION_LABELS.pot
            end
        end
        return st.stand.x, st.stand.z, label, not InStation(px, pz, st)
    end
    return KITCHEN_DOOR.x, KITCHEN_DOOR.z, KITCHEN_DOOR.label, true
end

--- 地面站位光圈 + 悬浮箭头路标 + 屏幕方向箭头：标出当前/下一步要站的位置
---@param inKitchen boolean
---@param px number
---@param pz number
---@param dt number
local function UpdateMarkers(inKitchen, px, pz, dt)
    markerTime_ = markerTime_ + dt
    local target1 = nil ---@type Vector3|nil
    local target2 = nil ---@type Vector3|nil
    local way1 = nil ---@type Vector3|nil
    local way2 = nil ---@type Vector3|nil
    local active = action_ ~= nil
    if recipe_ ~= "idle" then
        local st = StepStation()
        if st ~= nil then
            target1 = st.stand
            way1 = st.way
        end
    elseif inKitchen then
        way1 = STATIONS.prep.way
        way2 = STATIONS.pot.way
        if pz < -7.25 then
            -- 空闲时只在后厨操作台过道里显示两个起始站位光圈（在岛台前不显示）
            target1 = STATIONS.prep.stand
            target2 = STATIONS.pot.stand
        end
    else
        -- 空闲且不在后厨：光圈与箭头指向左侧墙的厨房门洞
        target1 = KITCHEN_DOOR.stand
        way1 = KITCHEN_DOOR.way
    end

    -- 地面光圈
    local targets = { target1, target2 }
    for i = 1, #markers_ do
        local node = markers_[i]
        local target = targets[i]
        if target ~= nil then
            node:SetDeepEnabled(true)
            local pulse = active and 0.08 or 0.04
            local speed = active and 6.0 or 3.0
            local sc = 1.0 + pulse * math.sin(markerTime_ * speed + i * 1.3)
            node:SetScale(sc)
            node.position = Vector3(target.x, target.y + 0.004 * math.sin(markerTime_ * speed + i), target.z)
        else
            node:SetDeepEnabled(false)
        end
    end

    -- 悬浮箭头路标（远距离也能看见下一步去哪）
    local ways = { way1, way2 }
    for i = 1, #waypoints_ do
        local node = waypoints_[i]
        local w = ways[i]
        if w ~= nil then
            node:SetDeepEnabled(true)
            local bob = 0.07 * math.sin(markerTime_ * 3.2 + i * 1.7)
            node.position = Vector3(w.x, w.y + bob, w.z)
            local sc = 1.25 * (1.0 + 0.10 * math.sin(markerTime_ * 5.0 + i))
            node:SetScale(sc)
        else
            node:SetDeepEnabled(false)
        end
    end

    -- 屏幕方向箭头：相对玩家当前视线，指向下一个目标方位
    local tx, tz, label, wantArrow = GuideTarget(px, pz, inKitchen)
    local shown = false
    if wantArrow and tx ~= nil and tz ~= nil then
        local dx, dz = tx - px, tz - pz
        local dist = math.sqrt(dx * dx + dz * dz)
        if dist >= 0.25 then
            local yaw = Player.GetYaw()
            local fx, fz = -math.sin(yaw), -math.cos(yaw)
            -- 与 Player.Update 的相机右向量保持一致（左手系朝 -Z 时屏幕右 = -X）
            local rx, rz = -math.cos(yaw), math.sin(yaw)
            local fwdComp = dx * fx + dz * fz
            local rightComp = dx * rx + dz * rz
            local angle = math.atan2(rightComp, fwdComp)
            CookingHUD.SetArrow(true, 0.5 + 0.38 * math.sin(angle),
                0.5 - 0.38 * math.cos(angle), angle, false, label, dist)
            shown = true
        end
    end
    if not shown then
        CookingHUD.SetArrow(false, 0.5, 0.5, 0.0, false, "", 0.0)
    end
end

-- ===== 对外接口 =====

---@param dt number
---@param px number 玩家 X
---@param pz number 玩家 Z
function Cooking.Update(dt, px, pz)
    lastPx_, lastPz_ = px, pz
    if root_ == nil then
        return
    end
    UpdateChop(dt)
    UpdateEgg(dt)
    UpdateLoading(dt)
    UpdateToss(dt)
    UpdateLid(dt)
    UpdateWobble(dt)
    steamTime_ = steamTime_ + dt
    UpdateSteamList(wokSteam_, steamTime_)
    UpdateSteamList(potSteam_, steamTime_)
    UpdateServed(dt)

    -- 节奏条指针：站在对应操作台前才推进
    if step_ == "stir" and InStation(px, pz, STATIONS.wok) then
        gaugeT_ = gaugeT_ + dt
    elseif step_ == "stirPorridge" and InStation(px, pz, STATIONS.pot) then
        gaugeT_ = gaugeT_ + dt
    end
    -- 蒸汽：烹饪/出锅阶段持续
    if recipe_ == "tomato" and (step_ == "stir" or step_ == "toPlate") then
        SetSteam(wokSteam_, true)
    elseif recipe_ ~= "tomato" then
        SetSteam(wokSteam_, false)
    end
    if recipe_ == "porridge" and (step_ == "stirPorridge" or step_ == "toPlate") then
        SetSteam(potSteam_, true)
    elseif recipe_ ~= "porridge" then
        SetSteam(potSteam_, false)
    end

    local act, label, station = Evaluate(px, pz)
    action_ = act
    actionLabel_ = label
    actionStation_ = station
    if button_ ~= nil then
        if act ~= nil then
            button_.label = label or "操作"
            button_:setEnabled(true)
            button_:setVisible(true)
        else
            button_:setEnabled(false)
            button_:setVisible(false)
        end
    end

    -- 相机自动聚焦到操作台（动画期间保持聚焦）
    local focusSt = FocusStation(px, pz)
    if focusSt ~= nil then
        Player.SetFocus(focusSt.focus)
    else
        Player.SetFocus(nil)
    end

    local inKitchen = px > 6.2 and px < 12.3 and pz > -10.1 and pz < -4.1
    if inKitchen and not wasInKitchen_ and not tutorialShown_ then
        tutorialShown_ = true
        CookingHUD.Toast("站进光圈 → 按 E / 点右下按钮 → 跟着右侧步骤出餐", 3.4)
    end
    wasInKitchen_ = inKitchen
    UpdateMarkers(inKitchen, px, pz, dt)
    UpdateHud(inKitchen)
    CookingHUD.Update(dt)
end

-- 供输入层/自动化测试触发的统一动作入口（与右下角按钮等价）
Cooking.Press = Press

---@return { recipe: string, step: string, chop: integer, stir: integer, perfect: integer, served: integer, coins: integer }
function Cooking.GetState()
    return {
        recipe = recipe_,
        step = step_,
        chop = chopDone_,
        stir = stirDone_,
        perfect = perfect_,
        served = servedCount_,
        coins = coins_,
    }
end

---@param scene Scene
---@param materials table<string, Material>
function Cooking.Build(scene, materials)
    scene_ = scene
    materials_ = materials
    tomatoes_ = {}
    pieces_ = {}
    wokSteam_ = {}
    potSteam_ = {}
    served_ = {}
    markers_ = {}
    waypoints_ = {}
    chopSources_ = {}
    nextSpot_ = 1
    servedCount_ = 0
    coins_ = 0
    markerTime_ = 0.0
    steamTime_ = 0.0
    wasInKitchen_ = false
    tutorialShown_ = false

    root_ = scene_:CreateChild("CookingDynamics")
    CreateCookingMaterials()
    BuildPrepBoard()
    BuildWok()
    BuildPot()
    BuildMarkers()
    BuildWaypoints()
    BuildAudio()
    CookingHUD.Init()
    CookingHUD.SetStats(0, TARGET_SERVED, 0)
    ResetToIdle()

    button_ = VirtualControls.CreateButton({
        position = Vector2(-235, -240),
        alignment = { HA_RIGHT, VA_BOTTOM },
        radius = 104,
        label = "操作",
        keyBinding = { key = KEY_E, label = "E" },
        keyBindings = { "SPACE" },
        alwaysShow = true,
        visible = false,
        enabled = false,
        color = { 255, 200, 104 },
        pressedColor = { 255, 240, 190 },
        opacity = 0.92,
        activeOpacity = 1.0,
        on_press = function()
            Press()
        end,
    })
    StyleActionButton(button_)
    print("[Cooking] 后厨做菜玩法已就绪：番茄炒蛋（案板→炒锅→岛台）、砂锅粥（汤锅→岛台）")
end

return Cooking
