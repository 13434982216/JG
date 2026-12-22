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
local STOVE_Z = -9.64
local WOK_BASE = Vector3(8.34, 1.525, STOVE_Z)
local POT_BASE = Vector3(9.06, 1.525, STOVE_Z)
local BOWL_POS = Vector3(7.62, BOARD_TOP, -9.64)
local EGG_DISH_POS = Vector3(7.89, CT, -9.54)
local EGG_A_REST = Vector3(7.870, 1.528, -9.530)
local EGG_B_REST = Vector3(7.912, 1.528, -9.550)
local KNIFE_REST = Vector3(7.56, BOARD_TOP + 0.002, -9.42)
local KNIFE_REST_ROT = Quaternion(10.0, Vector3.UP)
local PASS_SPOTS = {
    Vector3(9.05, CT, -6.82),
    Vector3(9.90, CT, -6.57),
}

-- 操作台：站位判定 + 相机聚焦点 + 地面光圈站位
local STATIONS = {
    prep = {
        x = 7.50, z = -9.50, zoneHalf = 0.50,
        focus = Vector3(7.50, 1.56, -9.60),
        stand = Vector3(7.50, FLOOR_Y + 0.015, -8.95),
    },
    wok = {
        x = 8.34, z = -9.55, zoneHalf = 0.44,
        focus = Vector3(8.34, 1.64, -9.64),
        stand = Vector3(8.34, FLOOR_Y + 0.015, -8.95),
    },
    pot = {
        x = 9.06, z = -9.55, zoneHalf = 0.46,
        focus = Vector3(9.06, 1.80, -9.64),
        stand = Vector3(9.06, FLOOR_Y + 0.015, -8.95),
    },
    pass = {
        x = 9.30, z = -6.60, radius = 1.60,
        focus = Vector3(9.30, 1.56, -6.75),
        stand = Vector3(9.30, FLOOR_Y + 0.015, -5.72),
    },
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
---@field slices Node[]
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

---@class CookPiece
---@field node Node
---@field sm StaticModel
---@field base Vector3
---@field angle number
---@field radius number
---@field phase number
---@field kind string
---@field startLocal Vector3
---@field endLocal Vector3
---@field delay number
---@type CookPiece[]
local pieces_ = {}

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
    AddSolid("cookTomatoFlesh", Color(0.88, 0.30, 0.16, 1.0), 0.46)
    AddSolid("cookTomatoSeed", Color(0.96, 0.84, 0.52, 1.0), 0.52)
    AddSolid("cookTomatoCooked", Color(0.66, 0.12, 0.05, 1.0), 0.38)
    AddSolid("cookEggRaw", Color(0.98, 0.85, 0.36, 1.0), 0.30)
    AddSolid("cookEggYolk", Color(0.99, 0.70, 0.10, 1.0), 0.28)
    AddSolid("cookEggCooked", Color(0.97, 0.78, 0.25, 1.0), 0.48)
    AddSolid("cookRice", Color(0.95, 0.93, 0.86, 1.0), 0.62)
    AddSolid("cookPorridge", Color(0.97, 0.93, 0.82, 1.0), 0.42)
    AddSolid("cookOil", Color(0.62, 0.40, 0.10, 0.70), 0.08, 0.0, nil, true)
    AddSolid("cookFlame", Color(0.35, 0.62, 1.0, 1.0), 0.40, 0.0,
        Color(0.9, 1.9, 3.6, 1.0))
    AddSolid("cookSteam", Color(0.98, 0.96, 0.92, 0.11), 1.0, 0.0,
        Color(0.05, 0.05, 0.05, 1.0), true)
    AddSolid("cookMarker", Color(1.0, 0.72, 0.28, 1.0), 0.50, 0.0,
        Color(1.7, 0.95, 0.28, 1.0))
    local porcelain = AddSolid("cookPorcelain", Color(0.90, 0.88, 0.82, 1.0), 0.32)
    porcelain.cullMode = CULL_NONE
    materials_["cookPotSteel"] = TextureBaker.CreateMaterial("steel_bare", {
        color = Color(0.66, 0.69, 0.72, 1.0), roughnessScale = 1.0,
        vertexColor = true, doubleSided = true,
    })
    AddDishMaterial("cookDishTomatoEgg", "image/dish_fill_tomato_egg.png", 0.42)
end

-- ===== 案板道具：番茄、番茄片、蛋液碗、鸡蛋碟、菜刀 =====

local function BuildPrepBoard()
    -- 整颗番茄（带五片绿蒂）
    local tb = PropBuilder.new()
    tb:Add("ktTomato", SphereGeometry(0.05, 18, 14):Scale(1.0, 0.84, 1.0))
    for i = 0, 4 do
        local a = i * math.pi * 2.0 / 5.0
        tb:Add("ktScallion", BoxGeometry(0.032, 0.006, 0.014)
            :ApplyQuaternion(Quaternion(math.deg(a), Vector3.UP))
            :Translate(math.cos(a) * 0.014, 0.043, math.sin(a) * 0.014))
    end
    tb:Add("ktScallion", CylinderGeometry(0.008, 0.010, 0.020, 6):Translate(0, 0.052, 0))
    local tomatoProp = tb:Build()
    local tomatoSpots = {
        Vector3(7.29, BOARD_TOP + 0.042, -9.66),
        Vector3(7.43, BOARD_TOP + 0.042, -9.72),
        Vector3(7.29, BOARD_TOP + 0.042, -9.49),
    }

    -- 半圆番茄片：红皮 + 浅色果肉 + 籽
    local sb = PropBuilder.new()
    sb:Add("ktTomato", CylinderGeometry(0.040, 0.040, 0.010, 16, 1, false, 0, math.pi))
    sb:Add("cookTomatoFlesh", CylinderGeometry(0.034, 0.034, 0.004, 14, 1, false, 0, math.pi)
        :Translate(0, 0.007, 0))
    sb:Add("cookTomatoSeed", BoxGeometry(0.018, 0.003, 0.006):Translate(0.014, 0.010, 0.010))
    local sliceProp = sb:Build()
    local sliceOffsets = {
        { x = -0.045, z = 0.035, yaw = 25.0 },
        { x = 0.032, z = -0.030, yaw = 140.0 },
        { x = 0.008, z = 0.052, yaw = 260.0 },
    }
    for i, spot in ipairs(tomatoSpots) do
        local node = NewNode(root_, "CookTomato" .. i, spot)
        PropBuilder.Attach(node, tomatoProp, materials_)
        ---@type Node[]
        local slices = {}
        for k, off in ipairs(sliceOffsets) do
            local sl = NewNode(root_, "CookTomatoSlice" .. i .. "_" .. k,
                Vector3(spot.x + off.x, BOARD_TOP + 0.007, spot.z + off.z))
            sl.rotation = Quaternion(off.yaw, Vector3.UP)
            PropBuilder.Attach(sl, sliceProp, materials_)
            sl:SetEnabled(false)
            slices[k] = sl
        end
        tomatoes_[i] = { node = node, base = spot, slices = slices, chopped = false }
    end

    -- 蛋液碗（白碗 + 蛋液 + 蛋黄，默认隐藏蛋液）
    local bowlNode = NewNode(root_, "CookEggBowl", BOWL_POS)
    local bb = PropBuilder.new()
    bb:Add("porcelainW", CylinderGeometry(0.072, 0.048, 0.060, 20):Translate(0, 0.030, 0))
    bb:Add("porcelainW", TorusGeometry(0.070, 0.007, 8, 20)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.060, 0))
    PropBuilder.Attach(bowlNode, bb:Build(), materials_)
    eggLiquidNode_ = NewNode(bowlNode, "CookEggLiquid", Vector3(0, 0.050, 0))
    local lb = PropBuilder.new()
    lb:Add("cookEggRaw", CylinderGeometry(0.060, 0.055, 0.012, 18):Translate(0, 0.006, 0))
    lb:Add("cookEggYolk", SphereGeometry(0.022, 12, 10):Scale(1.0, 0.6, 1.0)
        :Translate(0.014, 0.016, 0.010))
    lb:Add("cookEggRaw", SphereGeometry(0.010, 8, 6):Translate(-0.024, 0.014, -0.016))
    PropBuilder.Attach(eggLiquidNode_, lb:Build(), materials_)
    eggLiquidNode_:SetEnabled(false)

    -- 小碟 + 两颗鸡蛋（放在案板右侧台面上）
    local dishNode = NewNode(root_, "CookEggDish", EGG_DISH_POS)
    local db = PropBuilder.new()
    db:Add("porcelainW", CylinderGeometry(0.058, 0.044, 0.024, 18):Translate(0, 0.012, 0))
    db:Add("porcelainW", TorusGeometry(0.056, 0.006, 8, 18)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.024, 0))
    PropBuilder.Attach(dishNode, db:Build(), materials_)
    local eggModel = SphereGeometry(0.028, 14, 12):Scale(1.0, 1.25, 1.0):ToModel()
    local eggB = NewNode(root_, "CookEggB", EGG_B_REST)
    AddModel(eggB, eggModel, materials_["porcelainW"])
    eggA_ = NewNode(root_, "CookEggA", EGG_A_REST)
    AddModel(eggA_, eggModel, materials_["porcelainW"])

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
        node:SetEnabled(false)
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
            s.node:SetEnabled(on)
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
    oilNode_:SetEnabled(false)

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
    flameNode_:SetEnabled(false)

    -- 锅内食材：6 块番茄 + 6 块蛋
    local tomatoModel = BoxGeometry(0.046, 0.026, 0.036):ToModel()
    local eggModel = SphereGeometry(0.028, 10, 8):Scale(1.35, 0.72, 1.05):ToModel()
    for i = 1, 12 do
        local kind = i <= 6 and "tomato" or "egg"
        local r = 0.045 + (i % 3) * 0.040
        local angle = i * 2.399
        local base = Vector3(math.cos(angle) * r, WokSurfaceY(r) + 0.018, math.sin(angle) * r)
        local node = NewNode(wokNode_, "CookPiece" .. i, base)
        local sm = AddModel(node, kind == "tomato" and tomatoModel or eggModel,
            kind == "tomato" and materials_["ktTomato"] or materials_["cookEggRaw"])
        node:SetEnabled(false)
        local startWorld = kind == "tomato"
            and Vector3(7.36 + (i % 3) * 0.04, 1.55, -9.60 - (i % 2) * 0.05)
            or Vector3(7.62 + (i % 2) * 0.02, 1.58, -9.64)
        local startLocal = Vector3(startWorld.x - WOK_BASE.x,
            startWorld.y - WOK_BASE.y, startWorld.z - WOK_BASE.z)
        pieces_[i] = {
            node = node, sm = sm, base = base, angle = angle, radius = r,
            phase = i * 0.7, kind = kind, startLocal = startLocal, endLocal = base,
            delay = (i - 1) * 0.03,
        }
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

    -- 米层（加米后出现）
    riceNode_ = NewNode(potNode_, "CookRiceLayer", Vector3(0, 0.176, 0))
    AddModel(riceNode_, CylinderGeometry(0.176, 0.176, 0.020, 24):ToModel(),
        materials_["cookRice"])
    riceNode_:SetEnabled(false)

    -- 粥面 + 葱花 + 小米粒 + 木勺（搅拌时整体转动）
    porridgeNode_ = NewNode(potNode_, "CookPorridge", Vector3.ZERO)
    AddModel(porridgeNode_, CylinderGeometry(0.176, 0.176, 0.014, 24):ToModel(),
        materials_["cookPorridge"])
    local dotModel = BoxGeometry(0.018, 0.005, 0.010):ToModel()
    local dots = {
        Vector3(-0.06, 0.214, 0.03), Vector3(0.05, 0.214, -0.04),
        Vector3(0.02, 0.214, 0.07), Vector3(-0.03, 0.214, -0.07),
        Vector3(0.09, 0.214, 0.02), Vector3(-0.08, 0.214, -0.02),
    }
    for i, d in ipairs(dots) do
        local dn = NewNode(porridgeNode_, "CookPorridgeScallion" .. i, d)
        AddModel(dn, dotModel, materials_["ktScallion"])
    end
    for i, d in ipairs({ Vector3(0.04, 0.214, 0.05), Vector3(-0.05, 0.214, -0.04) }) do
        local dn = NewNode(porridgeNode_, "CookPorridgeMillet" .. i, d)
        AddModel(dn, dotModel, materials_["cookEggCooked"])
    end
    -- 木勺（勺头在粥里，柄斜伸出锅沿）
    local lb2 = PropBuilder.new()
    PropTube(lb2, "bkWoodFurn", Vector3(0.045, 0.215, 0.020), Vector3(0.235, 0.365, -0.095), 0.012, 10)
    lb2:Add("ktSteel", SphereGeometry(0.038, 12, 8):Scale(1.0, 0.45, 1.0)
        :Translate(0.045, 0.212, 0.020))
    PropBuilder.Attach(porridgeNode_, lb2:Build(), materials_)
    porridgeNode_:SetEnabled(false)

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
        node:SetEnabled(false)
        markers_[i] = node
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
    pb:Add("cookPorridge", CylinderGeometry(0.098, 0.098, 0.012, 24):Translate(0, 0.082, 0))
    PropBuilder.Attach(node, pb:Build(), materials_)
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
        t.node:SetEnabled(true)
        t.chopped = false
        for _, sl in ipairs(t.slices) do
            sl:SetEnabled(false)
        end
    end
    if eggA_ ~= nil then
        eggA_:SetEnabled(true)
        eggA_.position = EGG_A_REST
        eggA_.rotation = Quaternion.IDENTITY
    end
    if eggLiquidNode_ ~= nil then
        eggLiquidNode_:SetEnabled(false)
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
        p.node:SetEnabled(false)
        p.node.position = p.base
        p.node.rotation = Quaternion.IDENTITY
        p.node.scale = Vector3.ONE
        p.sm.material = p.kind == "tomato" and materials_["ktTomato"] or materials_["cookEggRaw"]
    end
    if oilNode_ ~= nil then
        oilNode_:SetEnabled(false)
    end
    if flameNode_ ~= nil then
        flameNode_:SetEnabled(false)
    end
    SetSteam(wokSteam_, false)

    if lidNode_ ~= nil then
        lidNode_.position = Vector3(0, 0.265, -0.19)
        lidNode_.rotation = Quaternion.IDENTITY
    end
    if riceNode_ ~= nil then
        riceNode_:SetEnabled(false)
    end
    if porridgeNode_ ~= nil then
        porridgeNode_:SetEnabled(false)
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
        for _, sl in ipairs(t.slices) do
            sl:SetEnabled(false)
        end
    end
    if eggLiquidNode_ ~= nil then
        eggLiquidNode_:SetEnabled(false)
    end
    for _, p in ipairs(pieces_) do
        p.node:SetEnabled(true)
        p.node.position = p.startLocal
        p.node.scale = Vector3(0.7, 0.7, 0.7)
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
            p.sm.material = p.kind == "tomato"
                and materials_["cookTomatoCooked"] or materials_["cookEggCooked"]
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
            tom.node:SetEnabled(false)
            tom.chopped = true
            for _, sl in ipairs(tom.slices) do
                sl:SetEnabled(true)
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
        eggA_:SetEnabled(false)
        eggLiquidNode_:SetEnabled(true)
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
        local sc = 0.7 + 0.3 * k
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
            p.node.scale = Vector3.ONE
        end
        if oilNode_ ~= nil then
            oilNode_:SetEnabled(true)
        end
        if flameNode_ ~= nil then
            flameNode_:SetEnabled(true)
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
            piece.node.rotation = Quaternion.IDENTITY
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
            riceNode_:SetEnabled(true)
        else
            riceNode_:SetEnabled(false)
            porridgeNode_:SetEnabled(true)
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

--- 地面站位光圈：标出当前/下一步要站的位置
---@param inKitchen boolean
---@param pz number
local function UpdateMarkers(inKitchen, pz, dt)
    markerTime_ = markerTime_ + dt
    local target1 = nil ---@type Vector3|nil
    local target2 = nil ---@type Vector3|nil
    local active = action_ ~= nil
    if recipe_ ~= "idle" then
        local st = StepStation()
        if st ~= nil then
            target1 = st.stand
        end
    elseif inKitchen and pz < -7.25 then
        -- 空闲时只在后厨操作台过道里显示两个起始站位光圈（在岛台前不显示）
        target1 = STATIONS.prep.stand
        target2 = STATIONS.pot.stand
    end
    local targets = { target1, target2 }
    for i = 1, #markers_ do
        local node = markers_[i]
        local target = targets[i]
        if target ~= nil then
            node:SetEnabled(true)
            local pulse = active and 0.08 or 0.04
            local speed = active and 6.0 or 3.0
            local sc = 1.0 + pulse * math.sin(markerTime_ * speed + i * 1.3)
            node:SetScale(sc)
            node.position = Vector3(target.x, target.y + 0.004 * math.sin(markerTime_ * speed + i), target.z)
        else
            node:SetEnabled(false)
        end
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
    UpdateMarkers(inKitchen, pz, dt)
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
    chopSources_ = {}
    nextSpot_ = 1
    servedCount_ = 0
    coins_ = 0
    markerTime_ = 0.0
    steamTime_ = 0.0

    root_ = scene_:CreateChild("CookingDynamics")
    CreateCookingMaterials()
    BuildPrepBoard()
    BuildWok()
    BuildPot()
    BuildMarkers()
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
