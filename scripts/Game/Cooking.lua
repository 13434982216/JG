-- 后厨做菜玩法：
--   1) 番茄炒蛋：案板切番茄 x3 → 打蛋 → 炒锅下锅 → 看准绿区翻炒 x5 → 岛台装盘出餐
--   2) 砂锅粥：汤锅加米 → 加水 → 看准绿区搅拌 x4 → 岛台出餐
-- 靠近对应操作台时，右下角出现圆形动作按钮（触摸 / E / 空格），顶部 HUD 显示步骤与节奏条。
-- 所有可动道具（番茄、菜刀、鸡蛋、炒锅、汤锅、蒸汽、成品盘）都是独立节点。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local CookingHUD = require("Game.CookingHUD")
require "urhox-libs.UI.VirtualControls"

local Cooking = {}

-- ===== 与 BarKitchen 对齐的几何常量 =====
local CT = 1.47                     -- 操作台面高度
local BOARD_TOP = 1.5175            -- 案板上表面
local STOVE_Z = -9.64
local WOK_BASE = Vector3(8.34, 1.525, STOVE_Z)
local POT_BASE = Vector3(9.06, 1.525, STOVE_Z)
local BOWL_POS = Vector3(7.64, BOARD_TOP, -9.66)
local EGG_START = Vector3(7.89, 1.511, -9.55)
local KNIFE_REST = Vector3(7.60, 1.526, -9.43)
local KNIFE_REST_ROT = Quaternion(12.0, Vector3.UP)
local PASS_SPOTS = {
    Vector3(9.05, CT, -6.82),
    Vector3(9.90, CT, -6.57),
}

-- 交互点（站到操作台前即可）
local STATIONS = {
    prep = { x = 7.50, z = -9.50, r = 1.35 },
    wok = { x = 8.34, z = -9.55, r = 1.35 },
    pot = { x = 9.06, z = -9.55, r = 1.35 },
    pass = { x = 9.30, z = -6.60, r = 1.75 },
}

-- 玩法数值
local TOMATO_NEED = 3
local TOSS_NEED = 5
local PORRIDGE_STIR_NEED = 4
local ZONE_HALF = 0.17              -- 绿区半宽（节奏条 0..1）
local GAUGE_SPEED = 0.85            -- 指针往返频率（次/秒）
local CHOP_TIME = 0.34
local EGG_TIME = 0.45
local LOAD_TIME = 0.55
local TOSS_TIME = 0.45
local LID_TIME = 0.90
local WOK_STEAM_RISE = 0.42
local POT_STEAM_RISE = 0.40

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
local lastPx_, lastPz_ = 0.0, 0.0
local action_ = nil ---@type string|nil
local actionLabel_ = nil ---@type string|nil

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
local eggNode_
---@type Node|nil
local eggLiquidNode_
---@type Node|nil
local knifeNode_
---@type Node|nil
local wokNode_
---@type Node|nil
local flameNode_
---@type Node|nil
local potNode_
---@type Node|nil
local lidNode_
---@type Node|nil
local riceNode_
---@type Node|nil
local porridgeNode_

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
---@param st { x: number, z: number, r: number }
---@return boolean
local function Near(px, pz, st)
    local dx, dz = px - st.x, pz - st.z
    return dx * dx + dz * dz <= st.r * st.r
end

-- ===== 材质 =====

local function CreateCookingMaterials()
    AddSolid("cookTomatoCooked", Color(0.68, 0.13, 0.06, 1.0), 0.42)
    AddSolid("cookEggCooked", Color(0.96, 0.76, 0.22, 1.0), 0.50)
    AddSolid("cookEggRaw", Color(0.97, 0.84, 0.34, 1.0), 0.32)
    AddSolid("cookRice", Color(0.93, 0.91, 0.84, 1.0), 0.65)
    AddSolid("cookPorridge", Color(0.94, 0.91, 0.82, 1.0), 0.50)
    AddSolid("cookFlame", Color(0.30, 0.60, 1.0, 1.0), 0.40, 0.0,
        Color(1.0, 2.0, 3.6, 1.0))
    AddSolid("cookSteam", Color(0.95, 0.95, 0.95, 0.16), 0.95, 0.0,
        Color(0.10, 0.10, 0.10, 1.0), true)
    AddDishMaterial("cookDishTomatoEgg", "image/dish_fill_tomato_egg.png", 0.42)
end

-- ===== 案板道具：番茄、切片、鸡蛋、蛋液碗、菜刀 =====

local function BuildPrepBoard()
    -- 整颗番茄（三个）
    local tb = PropBuilder.new()
    tb:Add("ktTomato", SphereGeometry(0.05, 16, 12):Scale(1.0, 0.86, 1.0))
    tb:Add("ktScallion", CylinderGeometry(0.012, 0.018, 0.012, 8):Translate(0, 0.046, 0))
    tb:Add("ktScallion", BoxGeometry(0.030, 0.006, 0.012):Translate(0.012, 0.043, 0))
    local tomatoProp = tb:Build()
    local tomatoSpots = {
        Vector3(7.29, BOARD_TOP + 0.043, -9.66),
        Vector3(7.43, BOARD_TOP + 0.043, -9.71),
        Vector3(7.30, BOARD_TOP + 0.043, -9.49),
    }
    local sliceModel = CylinderGeometry(0.036, 0.036, 0.008, 14):ToModel()
    local sliceOffsets = {
        Vector3(-0.045, 0.004, 0.030),
        Vector3(0.030, 0.004, -0.025),
        Vector3(0.005, 0.004, 0.048),
    }
    for i, spot in ipairs(tomatoSpots) do
        local node = NewNode(root_, "CookTomato" .. i, spot)
        PropBuilder.Attach(node, tomatoProp, materials_)
        ---@type Node[]
        local slices = {}
        for k, off in ipairs(sliceOffsets) do
            local sl = NewNode(root_, "CookTomatoSlice" .. i .. "_" .. k,
                Vector3(spot.x + off.x, BOARD_TOP + off.y, spot.z + off.z))
            sl.rotation = Quaternion(35.0 * k + i * 20.0, Vector3.UP)
            AddModel(sl, sliceModel, materials_["ktTomato"])
            sl:SetEnabled(false)
            slices[k] = sl
        end
        tomatoes_[i] = { node = node, base = spot, slices = slices, chopped = false }
    end

    -- 蛋液碗（白碗 + 碗底蛋液，蛋液默认隐藏）
    local bowlNode = NewNode(root_, "CookEggBowl", BOWL_POS)
    local bb = PropBuilder.new()
    bb:Add("porcelainW", CylinderGeometry(0.072, 0.048, 0.06, 20):Translate(0, 0.03, 0))
    bb:Add("porcelainW", TorusGeometry(0.070, 0.007, 8, 20)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.06, 0))
    PropBuilder.Attach(bowlNode, bb:Build(), materials_)
    eggLiquidNode_ = NewNode(bowlNode, "CookEggLiquid", Vector3(0, 0.050, 0))
    AddModel(eggLiquidNode_, CylinderGeometry(0.060, 0.055, 0.012, 18):ToModel(),
        materials_["cookEggRaw"])
    eggLiquidNode_:SetEnabled(false)

    -- 整颗鸡蛋（放在案板右侧台面上，打蛋时飞进碗里）
    eggNode_ = NewNode(root_, "CookWholeEgg", EGG_START)
    local eggModel = SphereGeometry(0.032, 12, 10):Scale(1.0, 1.22, 1.0):ToModel()
    AddModel(eggNode_, eggModel, materials_["porcelainW"])

    -- 菜刀（刀身平放在案板上，切配时抬起落下）
    knifeNode_ = NewNode(root_, "CookCleaver", KNIFE_REST)
    knifeNode_.rotation = KNIFE_REST_ROT
    local kb = PropBuilder.new()
    kb:Add("ktSteel", BoxGeometry(0.22, 0.008, 0.11))
    kb:Add("bkWoodFurn", ChamferBoxGeometry(0.13, 0.022, 0.032, 0.006):Translate(0.165, 0.006, 0))
    PropBuilder.Attach(knifeNode_, kb:Build(), materials_)
end

-- ===== 炒锅（动态：可颠锅、食材飞入、火环、蒸汽） =====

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
    local model = SphereGeometry(1.0, 10, 8):ToModel()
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
            speed = 0.55 + (i % 3) * 0.12,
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

    -- 锅底蓝色火环
    flameNode_ = NewNode(wokNode_, "CookFlame", Vector3(0, 0.018, 0))
    AddModel(flameNode_, TorusGeometry(0.21, 0.014, 8, 28)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):ToModel(),
        materials_["cookFlame"], false)
    flameNode_:SetEnabled(false)

    -- 锅内食材：5 块番茄 + 5 块蛋
    local tomatoModel = BoxGeometry(0.050, 0.028, 0.038):ToModel()
    local eggModel = SphereGeometry(0.030, 10, 8):Scale(1.35, 0.72, 1.05):ToModel()
    for i = 1, 10 do
        local kind = i <= 5 and "tomato" or "egg"
        local r = 0.05 + (i % 3) * 0.045
        local angle = i * 2.399
        local base = Vector3(math.cos(angle) * r, WokSurfaceY(r) + 0.018, math.sin(angle) * r)
        local node = NewNode(wokNode_, "CookPiece" .. i, base)
        local sm = AddModel(node, kind == "tomato" and tomatoModel or eggModel,
            kind == "tomato" and materials_["ktTomato"] or materials_["cookEggRaw"])
        node:SetEnabled(false)
        local startWorld = kind == "tomato"
            and Vector3(7.40 + (i % 3) * 0.03, 1.55, -9.58 - (i % 2) * 0.05)
            or Vector3(7.64 + (i % 2) * 0.02, 1.57, -9.66)
        local startLocal = Vector3(startWorld.x - WOK_BASE.x,
            startWorld.y - WOK_BASE.y, startWorld.z - WOK_BASE.z)
        pieces_[i] = {
            node = node, sm = sm, base = base, angle = angle, radius = r,
            phase = i * 0.7, kind = kind, startLocal = startLocal, endLocal = base,
            delay = (i - 1) * 0.035,
        }
    end

    wokSteam_ = BuildSteam(root_, "CookWokSteam", Vector3(8.34, 1.66, STOVE_Z), 8, 0.10, WOK_STEAM_RISE)
end

-- ===== 汤锅（动态：可揭盖、加米、加水、搅拌、蒸汽） =====

local function BuildPot()
    potNode_ = NewNode(root_, "CookPot", POT_BASE)
    local pb = PropBuilder.new()
    -- 锅身用开口圆筒，锅内的米层/粥面才看得见
    pb:Add("ktSteel", CylinderGeometry(0.195, 0.18, 0.26, 24, 1, true):Translate(0, 0.13, 0))
    pb:Add("ktDark", CylinderGeometry(0.172, 0.172, 0.02, 24):Translate(0, 0.02, 0))
    pb:Add("ktSteel", TorusGeometry(0.195, 0.012, 8, 24)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.26, 0))
    for _, sx in ipairs({ -0.205, 0.205 }) do
        pb:Add("ktDark", BoxGeometry(0.045, 0.03, 0.10):Translate(sx, 0.20, 0))
    end
    PropBuilder.Attach(potNode_, pb:Build(), materials_)

    -- 锅盖（独立节点，加米/加水时抬起）
    lidNode_ = NewNode(potNode_, "CookPotLid", Vector3(0, 0.26, 0))
    local lb = PropBuilder.new()
    lb:Add("ktSteel", CylinderGeometry(0.20, 0.205, 0.025, 24):Translate(0, 0.0125, 0))
    lb:Add("ktDark", SphereGeometry(0.032, 12, 8):Translate(0, 0.05, 0))
    PropBuilder.Attach(lidNode_, lb:Build(), materials_)

    -- 米层（加米后出现）
    riceNode_ = NewNode(potNode_, "CookRiceLayer", Vector3(0, 0.185, 0))
    AddModel(riceNode_, CylinderGeometry(0.165, 0.165, 0.020, 24):ToModel(),
        materials_["cookRice"])
    riceNode_:SetEnabled(false)

    -- 粥面 + 葱花（加水后出现，搅拌时轻微转动）
    porridgeNode_ = NewNode(potNode_, "CookPorridge", Vector3.ZERO)
    AddModel(porridgeNode_, CylinderGeometry(0.170, 0.170, 0.014, 24):ToModel(),
        materials_["cookPorridge"])
    local dotModel = BoxGeometry(0.018, 0.005, 0.010):ToModel()
    local dots = {
        Vector3(-0.06, 0.212, 0.03), Vector3(0.05, 0.212, -0.04),
        Vector3(0.02, 0.212, 0.07), Vector3(-0.03, 0.212, -0.07),
        Vector3(0.09, 0.212, 0.02), Vector3(-0.08, 0.212, -0.02),
    }
    for i, d in ipairs(dots) do
        local dn = NewNode(porridgeNode_, "CookPorridgeScallion" .. i, d)
        AddModel(dn, dotModel, materials_["ktScallion"])
    end
    porridgeNode_:SetEnabled(false)

    potSteam_ = BuildSteam(root_, "CookPotSteam", Vector3(9.06, 1.80, STOVE_Z), 6, 0.07, POT_STEAM_RISE)
end

-- ===== 成品：番茄炒蛋盘、砂锅粥碗 =====

---@param parent Node
local function BuildDishMound(parent)
    local node = parent:CreateChild("DishMound")
    local geo = node:CreateComponent("CustomGeometry")
    geo.castShadows = false
    geo.material = materials_["cookDishTomatoEgg"]
    geo:BeginGeometry(0, TRIANGLE_LIST)
    local radius = 0.118
    local rings = 4
    local segs = 24
    ---@param rr number
    ---@param a number
    ---@return Vector3
    local function Pos(rr, a)
        local r = radius * rr
        local h = 0.006 + 0.034 * (1.0 - rr * rr)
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
    node.position = Vector3(0, 0.018, 0)
end

---@param spot Vector3
---@return Node
local function CreateTomatoEggPlate(spot)
    local node = NewNode(root_, "ServedTomatoEgg", spot)
    local pb = PropBuilder.new()
    pb:Add("porcelainW", CylinderGeometry(0.15, 0.11, 0.018, 28):Translate(0, 0.009, 0))
    pb:Add("porcelainW", TorusGeometry(0.148, 0.008, 8, 28)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.018, 0))
    PropBuilder.Attach(node, pb:Build(), materials_)
    BuildDishMound(node)
    return node
end

---@param spot Vector3
---@return Node
local function CreatePorridgeBowl(spot)
    local node = NewNode(root_, "ServedPorridge", spot)
    local pb = PropBuilder.new()
    pb:Add("porcelainW", CylinderGeometry(0.115, 0.075, 0.09, 24):Translate(0, 0.045, 0))
    pb:Add("porcelainW", TorusGeometry(0.113, 0.008, 8, 24)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.09, 0))
    pb:Add("cookPorridge", CylinderGeometry(0.10, 0.10, 0.012, 24):Translate(0, 0.088, 0))
    PropBuilder.Attach(node, pb:Build(), materials_)
    local dotModel = BoxGeometry(0.018, 0.005, 0.010):ToModel()
    local dots = {
        Vector3(-0.04, 0.096, 0.02), Vector3(0.03, 0.096, -0.03),
        Vector3(0.05, 0.096, 0.03), Vector3(-0.02, 0.096, -0.05),
        Vector3(0.0, 0.096, 0.06),
    }
    for i, d in ipairs(dots) do
        local dn = NewNode(node, "PorridgeScallion" .. i, d)
        AddModel(dn, dotModel, materials_["ktScallion"])
    end
    return node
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
local function PlayChop(rate)
    if chopSound_ == nil or #chopSources_ == 0 then
        return
    end
    chopSourceIndex_ = chopSourceIndex_ % #chopSources_ + 1
    local src = chopSources_[chopSourceIndex_]
    if src ~= nil then
        src:Play(chopSound_, chopSound_:GetFrequency() * rate, 0.85)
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

-- ===== 交互判定与按钮 =====

---@return boolean
local function Animating()
    return chopT_ >= 0 or eggT_ >= 0 or loadT_ >= 0 or tossT_ >= 0 or lidT_ >= 0 or wobbleT_ >= 0
end

---@param px number
---@param pz number
---@return string|nil action
---@return string|nil label
local function Evaluate(px, pz)
    if Animating() then
        return nil, nil
    end
    if recipe_ == "idle" then
        local nearPrep = Near(px, pz, STATIONS.prep)
        local nearPot = Near(px, pz, STATIONS.pot)
        if nearPrep and nearPot then
            local dPrep = (px - STATIONS.prep.x) ^ 2 + (pz - STATIONS.prep.z) ^ 2
            local dPot = (px - STATIONS.pot.x) ^ 2 + (pz - STATIONS.pot.z) ^ 2
            if dPot < dPrep then
                return "startPorridge", "熬粥"
            end
            return "startTomato", "做番茄"
        elseif nearPrep then
            return "startTomato", "做番茄"
        elseif nearPot then
            return "startPorridge", "熬粥"
        end
        return nil, nil
    elseif recipe_ == "tomato" then
        if step_ == "chop" or step_ == "egg" then
            if Near(px, pz, STATIONS.prep) then
                if step_ == "chop" then
                    return "chop", "切番茄"
                end
                return "egg", "打蛋"
            end
        elseif step_ == "toWok" then
            if Near(px, pz, STATIONS.wok) then
                return "toWok", "下锅"
            end
        elseif step_ == "stir" then
            if Near(px, pz, STATIONS.wok) then
                return "stir", "翻炒"
            end
        elseif step_ == "toPlate" then
            if Near(px, pz, STATIONS.pass) then
                return "serveTomato", "出餐"
            end
        end
        return nil, nil
    elseif recipe_ == "porridge" then
        if step_ == "rice" or step_ == "water" or step_ == "stirPorridge" then
            if Near(px, pz, STATIONS.pot) then
                if step_ == "rice" then
                    return "rice", "加米"
                elseif step_ == "water" then
                    return "water", "加水"
                end
                return "stirPorridge", "搅拌"
            end
        elseif step_ == "toPlate" then
            if Near(px, pz, STATIONS.pass) then
                return "servePorridge", "出餐"
            end
        end
        return nil, nil
    end
    return nil, nil
end

---@return number
local function GaugePointer()
    local m = (gaugeT_ * GAUGE_SPEED) % 2.0
    if m <= 1.0 then
        return m
    end
    return 2.0 - m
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
    if eggNode_ ~= nil then
        eggNode_:SetEnabled(true)
        eggNode_.position = EGG_START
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
    if flameNode_ ~= nil then
        flameNode_:SetEnabled(false)
    end
    SetSteam(wokSteam_, false)

    if lidNode_ ~= nil then
        lidNode_.position = Vector3(0, 0.26, 0)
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
    PlayChop(1.15)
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
    local reward
    local name
    if kind == "tomato" then
        node = CreateTomatoEggPlate(spot)
        reward = 18 + perfect_ * 2
        name = "番茄炒蛋"
    else
        node = CreatePorridgeBowl(spot)
        reward = 12 + perfect_ * 2
        name = "砂锅粥"
    end
    served_[#served_ + 1] = { node = node, spot = spotIdx }
    servedCount_ = servedCount_ + 1
    coins_ = coins_ + reward
    CookingHUD.SetStats(servedCount_, coins_)
    CookingHUD.Toast(string.format("出餐成功：%s +¥%d（完美火候 %d）", name, reward, perfect_), 2.2)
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
    -- 命中判定：越过落刀时刻即触发（低帧率下跨过整个区间也不会漏判）
    if t >= 0.16 and not chopImpact_ then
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
    if t < 0.10 then
        local k = t / 0.10
        knifeNode_.position = Vector3(
            rest.x + (target.x - rest.x) * k,
            rest.y + (1.70 - rest.y) * k,
            rest.z + (target.z - rest.z) * k)
        knifeNode_.rotation = Quaternion(12.0 * (1.0 - k), Vector3.UP)
    elseif t < 0.20 then
        local k = (t - 0.10) / 0.10
        knifeNode_.position = Vector3(target.x, 1.70 - (1.70 - 1.545) * k, target.z)
        knifeNode_.rotation = Quaternion.IDENTITY
    else
        local k = math.min(1.0, (t - 0.20) / (CHOP_TIME - 0.20))
        knifeNode_.position = Vector3(
            target.x + (rest.x - target.x) * k,
            1.545 + (rest.y - 1.545) * k,
            target.z + (rest.z - target.z) * k)
        knifeNode_.rotation = Quaternion(12.0 * k, Vector3.UP)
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
    local k = math.min(1.0, eggT_ / EGG_TIME)
    local target = Vector3(BOWL_POS.x, 1.56, BOWL_POS.z)
    eggNode_.position = Vector3(
        EGG_START.x + (target.x - EGG_START.x) * k,
        EGG_START.y + (target.y - EGG_START.y) * k + 0.16 * math.sin(math.pi * k),
        EGG_START.z + (target.z - EGG_START.z) * k)
    if k >= 0.8 and not eggCracked_ then
        eggCracked_ = true
        eggNode_:SetEnabled(false)
        eggLiquidNode_:SetEnabled(true)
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
            s.y + (e.y - s.y) * k + 0.32 * math.sin(math.pi * k),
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
    wokNode_.position = Vector3(WOK_BASE.x, WOK_BASE.y + 0.05 * bounce, WOK_BASE.z)
    wokNode_.rotation = Quaternion(5.0 * bounce, Vector3.RIGHT)
    for _, piece in ipairs(pieces_) do
        local jump = math.sin(math.pi * p) * (0.06 + 0.04 * math.sin(piece.phase))
        local a = piece.angle + 0.5 * p
        local x = math.cos(a) * piece.radius
        local z = math.sin(a) * piece.radius
        piece.node.position = Vector3(x, piece.base.y + jump, z)
        local spin = (piece.kind == "tomato" and 1.0 or -1.0) * 90.0 * p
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
    lidNode_.position = Vector3(0, 0.26 + 0.20 * lift, 0)
    lidNode_.rotation = Quaternion(38.0 * lift, Vector3.RIGHT)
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
        lidNode_.position = Vector3(0, 0.26, 0)
        lidNode_.rotation = Quaternion.IDENTITY
        if lidPurpose_ == "rice" then
            step_ = "water"
            CookingHUD.Toast("米下锅了，接着加水", 1.2)
        else
            step_ = "stirPorridge"
            stirDone_ = 0
            perfect_ = 0
            gaugeT_ = 0.0
            SetSteam(potSteam_, true)
            -- 熬粥时锅盖半掩（前沿抬起），露出粥面与葱花
            lidNode_.position = Vector3(0, 0.30, 0)
            lidNode_.rotation = Quaternion(-24.0, Vector3.RIGHT)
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
        porridgeNode_.rotation = Quaternion(55.0 * s, Vector3.UP)
        local sc = 1.0 + 0.03 * s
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
            s.node.position = Vector3(
                s.base.x + s.dx + 0.03 * math.sin(t * 2.0 + s.phase * 6.0),
                s.base.y + p * s.rise,
                s.base.z + s.dz + 0.03 * math.cos(t * 1.7 + s.phase * 5.0))
            local sc = 0.02 + p * 0.07
            s.node.scale = Vector3(sc, sc, sc)
        end
    end
end

-- ===== HUD 文本 =====

local function UpdateHud()
    local inKitchen = lastPx_ > 6.25 and lastPx_ < 12.3 and lastPz_ > -10.1 and lastPz_ < -4.1
    local visible = inKitchen or recipe_ ~= "idle"
    CookingHUD.SetVisible(visible)
    local title = "后厨备餐"
    local stepText = ""
    local hint = ""
    if recipe_ == "idle" then
        stepText = "走到案板前做番茄炒蛋，或到汤锅前熬砂锅粥"
        hint = "靠近操作台后按 E / 空格，或点右下角按钮"
    elseif recipe_ == "tomato" then
        title = "番茄炒蛋"
        if step_ == "chop" then
            stepText = string.format("切番茄 %d/%d", chopDone_, TOMATO_NEED)
            hint = "在案板前切配"
        elseif step_ == "egg" then
            stepText = "打蛋入碗"
            hint = "在案板前打蛋"
        elseif step_ == "eggAnim" then
            stepText = "打蛋入碗…"
        elseif step_ == "toWok" then
            stepText = "备菜完成 · 去炒锅下锅"
            hint = "走到燃气灶左侧炒锅前"
        elseif step_ == "loading" then
            stepText = "食材下锅…"
        elseif step_ == "stir" then
            stepText = "翻炒（看准绿区按下）"
            hint = string.format("火候 %d/%d · 完美 %d", stirDone_, TOSS_NEED, perfect_)
        elseif step_ == "toPlate" then
            stepText = "出锅！端到中央岛台装盘出餐"
            hint = "走到岛台前"
        end
    elseif recipe_ == "porridge" then
        title = "砂锅粥"
        if step_ == "rice" then
            stepText = "加米"
            hint = "在汤锅前加米"
        elseif step_ == "riceAnim" then
            stepText = "加米…"
        elseif step_ == "water" then
            stepText = "加水"
            hint = "在汤锅前加水"
        elseif step_ == "waterAnim" then
            stepText = "加水…"
        elseif step_ == "stirPorridge" then
            stepText = "搅拌熬粥（看准绿区按下）"
            hint = string.format("搅拌 %d/%d · 完美 %d", stirDone_, PORRIDGE_STIR_NEED, perfect_)
        elseif step_ == "toPlate" then
            stepText = "粥熬好了！端到中央岛台出餐"
            hint = "走到岛台前"
        end
    end
    CookingHUD.SetState(title, stepText, hint)
    local showGauge = step_ == "stir" or step_ == "stirPorridge"
    if showGauge then
        CookingHUD.SetGauge(true, GaugePointer(), ZONE_HALF,
            string.format("完美火候 %d · 看准绿色区域按下", perfect_))
    else
        CookingHUD.SetGauge(false, 0.0, ZONE_HALF, "")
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

    -- 节奏条指针：站在对应操作台前才推进
    if step_ == "stir" and Near(px, pz, STATIONS.wok) then
        gaugeT_ = gaugeT_ + dt
    elseif step_ == "stirPorridge" and Near(px, pz, STATIONS.pot) then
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

    local act, label = Evaluate(px, pz)
    action_ = act
    actionLabel_ = label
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
    UpdateHud()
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
    chopSources_ = {}
    nextSpot_ = 1
    servedCount_ = 0
    coins_ = 0

    root_ = scene_:CreateChild("CookingDynamics")
    CreateCookingMaterials()
    BuildPrepBoard()
    BuildWok()
    BuildPot()
    BuildAudio()
    CookingHUD.Init()
    CookingHUD.SetStats(0, 0)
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
        opacity = 0.86,
        activeOpacity = 1.0,
        on_press = function()
            Press()
        end,
    })
    print("[Cooking] 后厨做菜玩法已就绪：番茄炒蛋（案板→炒锅→岛台）、砂锅粥（汤锅→岛台）")
end

return Cooking
