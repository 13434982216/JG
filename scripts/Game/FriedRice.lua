-- 后厨做菜玩法：四大夜宵招牌菜统一调度
--   1. 铁锅蛋炒饭（左灶）：案板打蛋 x2 → 起锅烧油 → 米饭下锅 → 绿区颠锅 x5 → 岛台装盘
--   2. 爆炒花甲（左灶）：案板切小米椒 x3 → 炝红油 → 鲜花甲下锅 → 绿区爆炒开口 x4 → 岛台大盘出餐
--   3. 手打牛肉丸汤（右灶）：双槌手打牛肉 x4 → 掀盖烧高汤 → 挤丸下锅 x3 → 文火搅拌熬煮 x4 → 青花碗出餐
--   4. 鲜虾砂锅粥（右灶）：案板开背理虾 x3 → 掀盖滚米粥 → 基围虾下锅 → 慢火搅粥提鲜 x4 → 陶土瓦煲出餐
-- 体验要点：
--   · 后厨空闲时在顶部紧凑选菜条切换 4 道招牌菜（点击或按 1-4），开做自动隐藏，零遮挡；
--   · 按下操作按钮时相机才自动聚焦到当前操作台（Player.SetFocus），走进光圈不抢视角；
--   · 全部 7 种后厨食材与 ShopEconomy 实时联动，采购/消耗 1:1 反映到案板篮/米斗与岛台 5 格冷鲜盆。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")
local CookingHUD = require("Game.CookingHUD")
local KitchenMenu = require("Game.KitchenMenu")
local KitchenDishes3D = require("Game.KitchenDishes3D")
local KitchenDelivery = require("Game.KitchenDelivery")
local Player = require("Game.Player")
local ShopEconomy = require("Game.ShopEconomy")
local PlateStock = require("Game.PlateStock")
local StaffState = require("Game.StaffState")
require "urhox-libs.UI.VirtualControls"

local FriedRice = {}

-- ===== 与 BarKitchen 对齐的几何常量 =====
local FLOOR_Y = 0.57
local CT = 1.47                     -- 操作台面高度
local BOARD_TOP = 1.5175            -- 案板上表面
local STOVE_Z = -9.64
-- 中式铁炒锅落在燃气灶左灶眼（炉头 x=8.34、台面 1.47 + 锅架 0.05）
local WOK_X = 8.34
local WOK_NODE_Y = 1.525
local WOK_BASE = Vector3(WOK_X, WOK_NODE_Y, STOVE_Z)
local WOK_RIM_Y = WOK_NODE_Y + 0.108   -- 锅沿 1.633
local BOWL_POS = Vector3(7.54, BOARD_TOP, -9.52)
local RICE_BOWL_POS = Vector3(7.60, BOARD_TOP, -9.74)
local SCALLION_DISH_POS = Vector3(7.30, BOARD_TOP, -9.58)
local EGG_A_REST = Vector3(7.79, 1.530, -9.47)
local EGG_B_REST = Vector3(7.81, 1.530, -9.57)
-- 岛台右侧 3 个严格按胡桃木餐盘物理尺寸（0.47×0.32m）错落品字形排布的零重叠摆盘位：
-- 彼此间隔 10~15 cm，与左侧 5 格冷鲜盆（x<=8.87）留空 >=11.5cm，与右后角瓷盘摞（10.04,-7.04）留空 >=16cm，完全零穿模！
local PASS_SPOTS = {
    Vector3(9.42, CT, -7.01),
    Vector3(9.22, CT, -6.59),
    Vector3(9.84, CT, -6.59),
}

-- 操作台：站位判定 + 相机聚焦点 + 地面光圈站位 + 悬浮箭头路标位置
local STATIONS = {
    prep = {
        x = 7.50, z = -9.50, zoneHalf = 0.50,
        focus = Vector3(7.50, 1.56, -9.60),
        stand = Vector3(7.50, FLOOR_Y + 0.015, -8.95),
        way = Vector3(7.50, 1.98, -9.55),
    },
    wok = {
        x = 8.34, z = -9.55, zoneHalf = 0.44,
        focus = Vector3(8.34, 1.66, -9.64),
        stand = Vector3(8.34, FLOOR_Y + 0.015, -8.95),
        way = Vector3(8.34, 1.98, -9.55),
    },
    pot = {
        x = 9.06, z = -9.55, zoneHalf = 0.44,
        focus = Vector3(9.06, 1.74, -9.64),
        stand = Vector3(9.06, FLOOR_Y + 0.015, -8.95),
        way = Vector3(9.06, 2.02, -9.55),
    },
    pass = {
        x = 9.30, z = -6.60, radius = 1.60,
        focus = Vector3(9.30, 1.56, -6.75),
        stand = Vector3(9.30, FLOOR_Y + 0.015, -5.72),
        way = Vector3(9.50, 2.20, -6.80),
    },
}

-- 厨房入口（空闲且不在后厨时，引导箭头指向这里）
local KITCHEN_DOOR = {
    x = 6.15, z = -8.30,
    stand = Vector3(5.70, FLOOR_Y + 0.015, -8.30),
    way = Vector3(5.42, 1.98, -8.30),
    label = "厨房入口",
}

local STATION_LABELS = {
    prep = "案板",
    wok = "左灶炒锅",
    pot = "右灶汤锅",
    pass = "出餐口",
}

-- 玩法数值
local TARGET_SERVED = 5
local ZONE_HALF = 0.17              -- 绿区半宽（节奏条 0..1）
local GAUGE_SPEED = 0.85            -- 指针往返频率（次/秒）
local EGG_TIME = 0.55
local EGG_CRACK_T = 0.42
local HEAT_TIME = 0.72              -- 点火、倒油/烧汤
local LOAD_TIME = 0.65
local TOSS_TIME = 0.45
local WOK_STEAM_RISE = 0.46

-- ===== 状态 =====
---@type Scene|nil
local scene_
---@type Node|nil
local root_
---@type table<string, Material>|nil
local materials_
---@type VirtualButton|nil
local button_

---@type "idle"|"friedRice"|"stirClam"|"beefBallSoup"|"prawnPorridge"
local recipe_ = "idle"
local step_ = ""
local eggDone_ = 0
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
local flameTime_ = 0.0
local focusActive_ = false      -- 只有按下操作按钮后才聚焦当前操作台
local focusHoldStation_ = nil ---@type table|nil
local focusHoldT_ = 0.0         -- 出餐后短暂聚焦岛台，展示成品装盘
local lastPx_, lastPz_ = 0.0, 0.0
local action_ = nil ---@type string|nil
local actionLabel_ = nil ---@type string|nil
local actionStation_ = nil ---@type table|nil

-- 多菜品扩展状态与专属音效集中挂表（保持顶层局部变量精简）
local multi_ = {
    selected = "friedRice", ---@type "friedRice"|"stirClam"|"beefBallSoup"|"prawnPorridge"
    loadDone = 0,
    eggBowlNode = nil,      ---@type Node|nil
    riceBowlNode = nil,     ---@type Node|nil
    scallionNode = nil,     ---@type Node|nil
    beatSound = nil,        ---@type Sound|nil
    squeezeSound = nil,     ---@type Sound|nil
    waterSound = nil,       ---@type Sound|nil
    bellSound = nil,        ---@type Sound|nil
    sfxSource = nil,        ---@type SoundSource|nil
    openMarketCb = nil,     ---@type fun()|nil
    getBbqDinersFn = nil,   ---@type (fun(): table[])|nil
    onDishFinishedFn = nil, ---@type fun()|nil
    canCarryDirtyFn = nil,  ---@type (fun(): boolean)|nil
    addCarryDirtyFn = nil,  ---@type (fun(): boolean)|nil
    allowBarDrink = true,
    actionExtra = nil,      ---@type string|nil
}

-- 动画计时（-1 = 未进行）
local eggT_ = -1.0
local eggCracked_ = false
local heatT_ = -1.0
local loadT_ = -1.0
local tossT_ = -1.0
local plateT_ = -1.0

-- ===== 动态节点 =====
---@type Node|nil
local eggLiquidNode_
---@type Node|nil
local wokNode_
---@type Node|nil
local wokOilNode_
---@type Node|nil
local flameNode_
---@type Node|nil
local spatulaNode_
---@type Node|nil
local riceMoundNode_
---@type Node|nil
local eggInWokNode_
---@type Node[]
local eggNodes_ = {}
---@type Node|nil
local riceBowlMoundNode_
---@type Node|nil
local riceBinFillNode_
---@type Node[]
local eggBasketNodes_ = {}
local kitchenStockBound_ = false
---@type Node[]
local markers_ = {}
---@type Node[]
local waypoints_ = {}
---@type Node[]
local flameTongues_ = {}

---@class FryPiece
---@field node Node
---@field sm StaticModel
---@field base Vector3
---@field radius number
---@field angle number
---@field phase number
---@field kind string
---@field matName string
---@field startLocal Vector3
---@field endLocal Vector3
---@field delay number
---@field scale number
---@field baseRot Quaternion
---@type FryPiece[]
local pieces_ = {}

---@type Model|nil
local eggModel_
---@type Model|nil
local riceGrainModel_
---@type Model|nil
local eggBitModel_
---@type Model|nil
local scallionModel_
---@type Model|nil
local carrotModel_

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

-- ===== 通用工具 =====

---@param v number
---@param lo number
---@param hi number
---@return number
local function Clamp(v, lo, hi)
    if v < lo then
        return lo
    elseif v > hi then
        return hi
    end
    return v
end

---@param a Vector3
---@param b Vector3
---@param t number
---@return Vector3
local function LerpVec(a, b, t)
    return Vector3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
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

-- 锅里米粒的生→熟着色：刚下锅是生白米，越颠越金黄（progress 0..1）
---@type { name: string, raw: Color, cooked: Color }[]
local WOK_GRAIN_TINT = {
    { name = "cookWokGrainA",
      raw = Color(0.97, 0.94, 0.84, 1.0), cooked = Color(0.99, 0.84, 0.42, 1.0) },
    { name = "cookWokGrainB",
      raw = Color(0.93, 0.88, 0.74, 1.0), cooked = Color(0.94, 0.68, 0.28, 1.0) },
    { name = "cookWokGrainEgg",
      raw = Color(0.99, 0.86, 0.46, 1.0), cooked = Color(1.00, 0.78, 0.22, 1.0) },
}

--- 设置锅里米粒的熟度 0..1（0 = 生白米，1 = 炒透的金黄油亮）
---@param progress number
local function ApplyGrainTint(progress)
    if materials_ == nil then
        return
    end
    local t = Clamp(progress, 0.0, 1.0)
    for _, tint in ipairs(WOK_GRAIN_TINT) do
        local mat = materials_[tint.name]
        if mat ~= nil then
            mat:SetShaderParameter("MatDiffColor", Variant(tint.raw:Lerp(tint.cooked, t)))
        end
    end
end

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

-- ===== 材质初始化 =====

local function CreateCookingMaterials()
    -- 米粒颗粒材质：生米 / 炒熟后的金黄色系，逐颗混搭出粒粒分明的饭堆
    AddSolid("cookGrainRawA", Color(0.98, 0.95, 0.86, 1.0), 0.56)
    AddSolid("cookGrainRawB", Color(0.93, 0.89, 0.78, 1.0), 0.60)
    AddSolid("cookGrainGoldA", Color(0.99, 0.84, 0.44, 1.0), 0.40)
    AddSolid("cookGrainGoldB", Color(0.95, 0.71, 0.31, 1.0), 0.38)
    AddSolid("cookGrainEgg", Color(1.00, 0.88, 0.42, 1.0), 0.42)
    -- 锅里饭堆专用材质：随颠锅次数由生白渐变到金黄
    AddSolid("cookWokGrainA", Color(0.97, 0.94, 0.84, 1.0), 0.54)
    AddSolid("cookWokGrainB", Color(0.93, 0.88, 0.74, 1.0), 0.56)
    AddSolid("cookWokGrainEgg", Color(0.99, 0.86, 0.46, 1.0), 0.42)
    -- 铸铁炒锅：外壁带金属光泽、内壁是养出来的深色油膜
    AddSolid("cookWokIron", Color(0.075, 0.078, 0.082, 1.0), 0.42, 0.62)
    AddSolid("cookWokSeasoned", Color(0.105, 0.088, 0.072, 1.0), 0.30, 0.35)
    AddSolid("cookWokHandle", Color(0.30, 0.19, 0.11, 1.0), 0.72)
    AddSolid("cookBasketWood", Color(0.76, 0.56, 0.34, 1.0), 0.74)
    AddSolid("cookBinTrim", Color(0.54, 0.31, 0.16, 1.0), 0.68)
    AddSolid("cookSpatula", Color(0.62, 0.65, 0.68, 1.0), 0.32, 0.75)
    AddSolid("cookFlame", Color(0.18, 0.46, 1.0, 1.0), 0.40, 0.0,
        Color(0.42, 1.25, 3.1, 1.0))
    AddSolid("cookFlameCore", Color(0.45, 0.75, 1.0, 1.0), 0.40, 0.0,
        Color(1.0, 2.0, 3.4, 1.0))
    -- 灶眼蓝光晕（平铺在灶面上，从俯视角度也能看出火在烧）
    AddSolid("cookBurnerGlow", Color(0.22, 0.50, 1.0, 0.34), 0.9, 0.0,
        Color(0.18, 0.45, 0.95, 1.0), true)
    AddSolid("cookEggShell", Color(0.92, 0.87, 0.76, 1.0), 0.55)
    AddSolid("cookEggLiquid", Color(0.98, 0.74, 0.10, 1.0), 0.12)
    AddSolid("cookEggYolk", Color(0.99, 0.70, 0.10, 1.0), 0.26)
    AddSolid("cookEggCooked", Color(0.97, 0.68, 0.10, 1.0), 0.48)
    AddSolid("cookEggWhite", Color(0.98, 0.95, 0.86, 1.0), 0.35)
    AddSolid("cookRiceGrain", Color(0.96, 0.93, 0.82, 1.0), 0.58)
    AddSolid("cookCarrot", Color(0.94, 0.46, 0.10, 1.0), 0.45)
    AddSolid("cookOil", Color(0.72, 0.48, 0.12, 0.55), 0.08, 0.0, nil, true)
    AddSolid("cookSteam", Color(0.98, 0.96, 0.92, 0.11), 1.0, 0.0,
        Color(0.05, 0.05, 0.05, 1.0), true)
    AddSolid("cookMarker", Color(1.0, 0.72, 0.28, 1.0), 0.50, 0.0,
        Color(1.7, 0.95, 0.28, 1.0))
    AddSolid("cookGuideArrow", Color(1.0, 0.84, 0.36, 1.0), 0.42, 0.0,
        Color(2.4, 1.35, 0.38, 1.0))
    local porcelain = AddSolid("cookPorcelain", Color(0.90, 0.88, 0.82, 1.0), 0.32)
    porcelain.cullMode = CULL_NONE
    materials_["cookPotSteel"] = TextureBaker.CreateMaterial("steel_bare", {
        color = Color(0.66, 0.69, 0.72, 1.0), roughnessScale = 1.0,
        vertexColor = true, doubleSided = true,
    })
end

-- 前向声明（下方定义，供案板/炒锅/成品盘构建复用）
---@class GrainMoundExtra
---@field mat string 材质名
---@field count integer 颗数
---@field w number 宽
---@field h number 厚
---@field d number 长

---@class GrainMoundOpts
---@field seed integer 固定随机种子（保证每次构建一致）
---@field count integer 米粒颗数
---@field grainMats string[] 米粒材质名（逐颗随机挑）
---@field grainLength number 米粒半长
---@field grainWidth number 米粒半宽
---@field grainHeight number 米粒半厚
---@field extras? GrainMoundExtra[] 混在饭里的配料碎
---@field surface? fun(r: number): number 锅底弧面高度函数（半径为米）；不传按平底算

---@type fun(parent: Node, name: string, rx: number, rz: number, height: number, pos: Vector3, baseY: number, opts: GrainMoundOpts): Node
local BuildGrainMound
---@type fun(parent: Node, name: string, base: Vector3, count: integer, spread: number, rise: number): SteamPuff[]
local BuildSteam

-- ===== 案板：蛋碗、两颗鸡蛋、生米碗、葱花小碟 =====

local function BuildPrepBoard()
    eggModel_ = BuildEggModel()
    local dotModel = BoxGeometry(0.016, 0.006, 0.010):ToModel()

    -- 蛋液碗（打蛋后出现蛋液）
    local bowl = NewNode(root_, "CookEggBowl", BOWL_POS)
    multi_.eggBowlNode = bowl
    local bb = PropBuilder.new()
    bb:Add("cookPorcelain", LatheGeometry({
        Vector2(0.0, 0.006), Vector2(0.050, 0.006), Vector2(0.072, 0.034),
        Vector2(0.085, 0.068), Vector2(0.090, 0.074), Vector2(0.083, 0.076),
        Vector2(0.070, 0.040), Vector2(0.040, 0.018), Vector2(0.0, 0.018),
    }, 22))
    PropBuilder.Attach(bowl, bb:Build(), materials_)
    eggLiquidNode_ = NewNode(bowl, "CookEggLiquid", Vector3(0, 0.030, 0))
    AddModel(eggLiquidNode_, SphereGeometry(0.060, 16, 10):Scale(1.0, 0.18, 1.0):ToModel(),
        materials_["cookEggWhite"], false)
    local yolk = NewNode(eggLiquidNode_, "CookEggYolk", Vector3(0.008, 0.012, -0.004))
    AddModel(yolk, SphereGeometry(0.024, 12, 8):Scale(1.0, 0.5, 1.0):ToModel(),
        materials_["cookEggYolk"], false)
    eggLiquidNode_:SetDeepEnabled(false)

    -- 两颗鸡蛋
    eggNodes_ = {}
    for i, pos in ipairs({ EGG_A_REST, EGG_B_REST }) do
        local node = NewNode(root_, "CookEgg" .. i, pos)
        node.scale = Vector3(0.028, 0.028, 0.028)
        AddModel(node, eggModel_, materials_["cookEggShell"])
        eggNodes_[i] = node
    end

    -- 生米碗（装米饭，下锅时从这里飞过去；米量随大米库存实时升降）
    local riceBowl = NewNode(root_, "CookRiceBowl", RICE_BOWL_POS)
    multi_.riceBowlNode = riceBowl
    local rb = PropBuilder.new()
    rb:Add("cookPorcelain", LatheGeometry({
        Vector2(0.0, 0.006), Vector2(0.058, 0.006), Vector2(0.088, 0.040),
        Vector2(0.108, 0.082), Vector2(0.114, 0.090), Vector2(0.104, 0.092),
        Vector2(0.088, 0.048), Vector2(0.052, 0.020), Vector2(0.0, 0.020),
    }, 24))
    PropBuilder.Attach(riceBowl, rb:Build(), materials_)
    -- 碗里的生米也做成颗粒状，和锅里 / 成品盘同一套观感
    riceBowlMoundNode_ = BuildGrainMound(riceBowl, "RiceBowlMound", 0.060, 0.060, 0.042, Vector3(0, 0, 0), 0.030, {
        seed = 20261221, count = 130,
        grainMats = { "cookGrainRawA", "cookGrainRawB" },
        grainLength = 0.0085, grainWidth = 0.0052, grainHeight = 0.0034,
    })

    -- ===== 案板旁后厨实时库存实体 1：木质土鸡蛋篮（10 颗独立 3D 土鸡蛋，随鸡蛋库存实时增减） =====
    local basketPos = Vector3(7.14, CT, -9.80)
    local basketNode = NewNode(root_, "KitchenEggBasket", basketPos)
    local bk = PropBuilder.new()
    -- 浅木底盘 + 四周矮木框
    bk:Add("cookBasketWood", BoxGeometry(0.24, 0.014, 0.19):Translate(0, 0.007, 0))
    bk:Add("cookBinTrim", BoxGeometry(0.25, 0.042, 0.014):Translate(0, 0.026, -0.095))
    bk:Add("cookBinTrim", BoxGeometry(0.25, 0.042, 0.014):Translate(0, 0.026,  0.095))
    bk:Add("cookBinTrim", BoxGeometry(0.014, 0.042, 0.19):Translate(-0.118, 0.026, 0))
    bk:Add("cookBinTrim", BoxGeometry(0.014, 0.042, 0.19):Translate( 0.118, 0.026, 0))
    PropBuilder.Attach(basketNode, bk:Build(), materials_)

    eggBasketNodes_ = {}
    local eggOffsets = {
        -- 下层 9 颗（3×3 整齐铺满篮底）
        { -0.072, 0.023, -0.052,  10 },
        {  0.000, 0.023, -0.052, -15 },
        {  0.072, 0.023, -0.052,  22 },
        { -0.072, 0.023,  0.000, -18 },
        {  0.000, 0.023,  0.000,  12 },
        {  0.072, 0.023,  0.000,  -8 },
        { -0.072, 0.023,  0.052,  16 },
        {  0.000, 0.023,  0.052, -20 },
        {  0.072, 0.023,  0.052,   6 },
        -- 上层 7 颗（错位叠放，共 16 颗严格 1:1 显隐）
        { -0.048, 0.054, -0.032,  26 },
        {  0.012, 0.054, -0.034, -24 },
        {  0.062, 0.054, -0.028,  14 },
        { -0.052, 0.054,  0.026, -12 },
        {  0.004, 0.054,  0.028,  19 },
        {  0.056, 0.054,  0.026, -16 },
        {  0.002, 0.082, -0.002,  28 },
    }
    for ei, off in ipairs(eggOffsets) do
        local en = NewNode(basketNode, "BasketEgg" .. ei, Vector3(off[1], off[2], off[3]))
        en.scale = Vector3(0.026, 0.026, 0.026)
        en.rotation = Quaternion(off[4], Vector3.UP) * Quaternion(18.0, Vector3.RIGHT)
        AddModel(en, eggModel_, materials_["cookEggShell"])
        eggBasketNodes_[ei] = en
    end

    -- ===== 案板旁后厨实时库存实体 2：复古木米斗（内部米面高度随大米库存 0..50 实时升降） =====
    local binPos = Vector3(7.14, CT, -9.45)
    local binNode = NewNode(root_, "KitchenRiceBin", binPos)
    local rn = PropBuilder.new()
    -- 四面围板 + 底板（中空木斗，方便一眼看见米面高度）
    rn:Add("cookBasketWood", BoxGeometry(0.22, 0.016, 0.20):Translate(0, 0.008, 0))
    rn:Add("cookBasketWood", BoxGeometry(0.22, 0.140, 0.016):Translate(0, 0.078, -0.092))
    rn:Add("cookBasketWood", BoxGeometry(0.22, 0.140, 0.016):Translate(0, 0.078,  0.092))
    rn:Add("cookBasketWood", BoxGeometry(0.016, 0.140, 0.17):Translate(-0.102, 0.078, 0))
    rn:Add("cookBasketWood", BoxGeometry(0.016, 0.140, 0.17):Translate( 0.102, 0.078, 0))
    -- 顶部深木口沿装饰框
    rn:Add("cookBinTrim", BoxGeometry(0.236, 0.014, 0.022):Translate(0, 0.148, -0.094))
    rn:Add("cookBinTrim", BoxGeometry(0.236, 0.014, 0.022):Translate(0, 0.148,  0.094))
    rn:Add("cookBinTrim", BoxGeometry(0.022, 0.014, 0.210):Translate(-0.104, 0.148, 0))
    rn:Add("cookBinTrim", BoxGeometry(0.022, 0.014, 0.210):Translate( 0.104, 0.148, 0))
    PropBuilder.Attach(binNode, rn:Build(), materials_)

    -- 可缩放升降的珍珠白米体（原点在底面，scale.y = 0.018..0.132 对应 0..满斗）
    riceBinFillNode_ = NewNode(binNode, "KitchenRiceFill", Vector3(0, 0.016, 0))
    AddModel(riceBinFillNode_, BoxGeometry(0.184, 1.0, 0.164):Translate(0, 0.5, 0):ToModel(),
        materials_["cookRiceGrain"], false)
    -- 顶层微微隆起的白米丘，增强满斗视觉
    local cap = NewNode(riceBinFillNode_, "KitchenRiceCap", Vector3(0, 1.0, 0))
    AddModel(cap, SphereGeometry(0.092, 14, 8):Scale(0.95, 0.22, 0.85):ToModel(),
        materials_["cookGrainRawA"], false)

    -- 葱花小碟
    local dish = NewNode(root_, "CookScallionDish", SCALLION_DISH_POS)
    multi_.scallionNode = dish
    local db = PropBuilder.new()
    db:Add("porcelainW", CylinderGeometry(0.058, 0.044, 0.024, 18):Translate(0, 0.012, 0))
    PropBuilder.Attach(dish, db:Build(), materials_)
    for i = 1, 7 do
        local a = (i - 1) * 0.9
        local rr = 0.018 + (i % 3) * 0.012
        local dn = NewNode(dish, "DishScallion" .. i,
            Vector3(math.cos(a) * rr, 0.028, math.sin(a) * rr))
        dn.rotation = Quaternion(i * 47.0, Vector3.UP)
        AddModel(dn, dotModel, materials_["ktScallion"], false)
    end
end

-- ===== 铁锅动态内容（锅体 + 火苗 + 油面 + 炒饭堆 + 配料粒 + 锅铲） =====

--- 颗粒饭堆：几百颗独立米粒（可混蛋碎/葱花/胡萝卜丁）实打实堆成一小堆，
--- 取代整张贴图曲面，近看粒粒分明。返回饭堆节点（用 SetDeepEnabled 显隐）。
---@param parent Node
---@param name string
---@param rx number
---@param rz number
---@param height number
---@param pos Vector3
---@param baseY number
---@param opts GrainMoundOpts
---@return Node
BuildGrainMound = function(parent, name, rx, rz, height, pos, baseY, opts)
    local node = parent:CreateChild(name)
    node.position = pos
    local b = PropBuilder.new()
    local rng = opts.seed
    ---@return number
    local function Rand()
        rng = (rng * 48271) % 2147483647
        return rng / 2147483647
    end
    ---@param rr number
    ---@param a number
    ---@param lift number
    ---@return Vector3
    local function SurfacePoint(rr, a, lift)
        local rim = 1.0 + 0.045 * math.sin(a * 4.0 + 0.7) + 0.02 * math.sin(a * 7.0)
        local bump = 0.86 + 0.14 * math.sin(a * 3.0 + rr * 5.0 + 0.4)
        local base = baseY
        if opts.surface ~= nil then
            -- 贴着凹锅的弧面铺开：半径越大锅底越高
            base = opts.surface(rr * ((rx >= rz) and rx or rz))
        end
        local h = base + height * (1.0 - rr * rr) * bump + lift
        return Vector3(rx * rr * math.cos(a) * rim, h, rz * rr * math.sin(a) * rim)
    end
    local grainBase = SphereGeometry(1.0, 6, 4)
    local hl, hw, hh = opts.grainLength, opts.grainWidth, opts.grainHeight
    local grainMats = opts.grainMats
    -- 米粒：椭圆内均匀撒点 + 随机朝向 + 随机大小，叠出饭堆厚度
    for _ = 1, opts.count do
        local rr = math.sqrt(Rand()) * 0.98
        local a = Rand() * math.pi * 2.0
        local p = SurfacePoint(rr, a, Rand() * 0.008 + (1.0 - rr) * 0.007)
        local s = 0.80 + Rand() * 0.40
        local rot = Quaternion(Rand() * 360.0, Vector3.UP)
            * Quaternion((Rand() - 0.5) * 50.0, Vector3.RIGHT)
            * Quaternion((Rand() - 0.5) * 30.0, Vector3.FORWARD)
        local grain = grainBase:Clone():Scale(hl * s, hh * s, hw * s)
            :ApplyQuaternion(rot):Translate(p.x, p.y, p.z)
        local mat = grainMats[math.floor(Rand() * #grainMats) % #grainMats + 1] or grainMats[1]
        b:Add(mat, grain, { castShadows = false })
    end
    -- 混在饭里的配料碎（蛋碎 / 葱花 / 胡萝卜丁）
    if opts.extras ~= nil then
        for _, ex in ipairs(opts.extras) do
            local boxBase = BoxGeometry(ex.w, ex.h, ex.d)
            for _ = 1, ex.count do
                local rr = math.sqrt(Rand()) * 0.94
                local a = Rand() * math.pi * 2.0
                local p = SurfacePoint(rr, a, 0.006 + Rand() * 0.010)
                local rot = Quaternion(Rand() * 360.0, Vector3.UP)
                    * Quaternion(Rand() * 180.0, Vector3.RIGHT)
                local sc = 0.8 + Rand() * 0.5
                local geo = boxBase:Clone():Scale(sc, 1.0, sc)
                    :ApplyQuaternion(rot):Translate(p.x, p.y, p.z)
                b:Add(ex.mat, geo, { castShadows = false })
            end
        end
    end
    PropBuilder.Attach(node, b:Build(), materials_)
    return node
end

--- 锅壁高度：跟着铸铁锅的凹弧面算，配料粒贴着锅面才不悬空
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

--- 一节铁锅的剖面（半径, 高度），绕 Y 轴旋转出有壁厚的凹锅
--- 外壁黑铁、内壁养锅油膜、锅沿包边；另外加单柄中式炒勺的长木柄
local function BuildWok()
    wokNode_ = NewNode(root_, "CookIronWok", WOK_BASE)
    local wb = PropBuilder.new()
    wb:Add("cookWokIron", LatheGeometry({
        Vector2(0.0, 0.0), Vector2(0.09, 0.006), Vector2(0.17, 0.028),
        Vector2(0.235, 0.068), Vector2(0.265, 0.108),
        Vector2(0.252, 0.112), Vector2(0.222, 0.080), Vector2(0.16, 0.044),
        Vector2(0.085, 0.022), Vector2(0.0, 0.016),
    }, 32))
    wb:Add("cookWokSeasoned", LatheGeometry({
        Vector2(0.0, 0.018), Vector2(0.085, 0.024), Vector2(0.16, 0.046),
        Vector2(0.222, 0.082), Vector2(0.252, 0.114), Vector2(0.265, 0.110),
    }, 32))
    -- 锅沿卷边 + 铆钉，锅口不再是一张纸片
    wb:Add("cookWokIron", TorusGeometry(0.258, 0.009, 8, 32)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.110, 0))
    -- 单柄：铁质连接颈 + 木柄 + 尾端挂环
    PropTube(wb, "cookWokIron", Vector3(0, 0.040, 0.238), Vector3(0, 0.100, 0.430), 0.019, 12)
    PropTube(wb, "cookWokHandle", Vector3(0, 0.078, 0.360), Vector3(0, 0.112, 0.560), 0.024, 12)
    wb:Add("cookWokIron", TorusGeometry(0.022, 0.005, 6, 12)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.116, 0.575))
    PropBuilder.Attach(wokNode_, wb:Build(), materials_)

    -- 灶眼蓝色燃气火苗：整个火圈都在锅底下方（台面 CT 与锅底 WOK_NODE_Y 之间的缝隙），
    -- 火舌最高只舔到锅底外壁底面，绝不伸进锅壁内侧。
    -- 空间只有 ~5cm，火舌做矮（0.032 高、最大抖动 1.14 倍 → 顶 1.519 < 锅底 1.525）。
    local FLAME_Y = CT + 0.004
    flameNode_ = NewNode(root_, "CookWokFlame", Vector3(WOK_X, FLAME_Y, STOVE_Z))
    local fb = PropBuilder.new()
    -- 灶面上的蓝光晕 + 内圈炉头火环
    fb:Add("cookBurnerGlow", CylinderGeometry(0.215, 0.215, 0.002, 28):Translate(0, 0.013, 0),
        { castShadows = false })
    fb:Add("cookFlameCore", TorusGeometry(0.092, 0.006, 6, 24)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.016, 0),
        { castShadows = false })
    PropBuilder.Attach(flameNode_, fb:Build(), materials_)
    flameTongues_ = {}
    -- 内圈：贴着炉头的矮火舌（锅底正下方，最大抖动顶 1.524 < 锅底 1.525）
    for i = 0, 11 do
        local a = i * math.pi / 6.0
        local node = NewNode(flameNode_, "FlameTongue" .. i,
            Vector3(math.cos(a) * 0.092, 0.016, math.sin(a) * 0.092))
        AddModel(node, ConeGeometry(0.015, 0.030, 6):Translate(0, 0.015, 0):ToModel(),
            materials_["cookFlame"], false)
        flameTongues_[#flameTongues_ + 1] = node
    end
    -- 外圈：锅底下方一圈细密的小蓝火（半径 0.19，在锅外壁外侧；最高 1.552 时锅外壁仅 r≈0.165）。
    -- 从正面俯视能看到火苗尖从锅底边缘探出来，又绝不会穿进锅壁内侧。
    for i = 0, 23 do
        local a = i * math.pi / 12.0 + math.pi / 24.0
        local h = 0.042 + (i % 3) * 0.006
        local node = NewNode(flameNode_, "SideFlameTongue" .. i,
            Vector3(math.cos(a) * 0.19, 0.016, math.sin(a) * 0.19))
        AddModel(node, ConeGeometry(0.011, h, 6):Translate(0, h * 0.5, 0):ToModel(),
            materials_["cookFlame"], false)
        flameTongues_[#flameTongues_ + 1] = node
    end
    flameNode_:SetDeepEnabled(false)

    -- 锅底油面：点火后出现
    wokOilNode_ = NewNode(wokNode_, "CookWokOil", Vector3(0, 0.024, 0))
    AddModel(wokOilNode_, CylinderGeometry(0.150, 0.150, 0.004, 28):ToModel(),
        materials_["cookOil"], false)
    wokOilNode_:SetDeepEnabled(false)

    -- 蛋液先下锅摊成蛋饼，再倒米饭
    eggInWokNode_ = NewNode(wokNode_, "CookEggInWok", Vector3(0, 0.030, 0))
    AddModel(eggInWokNode_,
        CylinderGeometry(0.125, 0.120, 0.012, 24):Scale(1.0, 1.0, 0.92):ToModel(),
        materials_["cookEggCooked"], false)
    local eggEdge = NewNode(eggInWokNode_, "EggCrispEdge", Vector3(0, 0.006, 0))
    AddModel(eggEdge, TorusGeometry(0.120, 0.009, 6, 24)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):ToModel(),
        materials_["cookEggShell"], false)
    eggInWokNode_:SetDeepEnabled(false)

    -- 炒饭堆：几百颗米粒颗粒堆成一小丘，混蛋碎 / 葱花 / 胡萝卜丁；
    -- 米粒材质随颠锅次数由生白渐变到金黄（ApplyGrainTint）
    riceMoundNode_ = BuildGrainMound(wokNode_, "CookWokRiceMound", 0.158, 0.154,
        0.038, Vector3(0, 0, 0), 0.0, {
            seed = 20261224, count = 640,
            surface = WokSurfaceY,
            grainMats = { "cookWokGrainA", "cookWokGrainA", "cookWokGrainB", "cookWokGrainEgg" },
            grainLength = 0.009, grainWidth = 0.0055, grainHeight = 0.0035,
            extras = {
                { mat = "cookEggCooked", count = 64, w = 0.011, h = 0.004, d = 0.008 },
                { mat = "ktScallion", count = 20, w = 0.010, h = 0.004, d = 0.006 },
                { mat = "cookCarrot", count = 22, w = 0.006, h = 0.004, d = 0.006 },
            },
        })
    riceMoundNode_:SetDeepEnabled(false)

    -- 锅铲：不锈钢铲头 + 弯颈 + 木柄，翻炒时贴着锅面划动
    spatulaNode_ = NewNode(wokNode_, "CookSpatula")
    local sb = PropBuilder.new()
    sb:Add("cookSpatula", ChamferBoxGeometry(0.075, 0.008, 0.095, 0.004)
        :Translate(0, 0, 0))
    PropTube(sb, "cookSpatula", Vector3(0, 0.004, 0.050), Vector3(0, 0.055, 0.170), 0.008, 8)
    PropTube(sb, "cookWokHandle", Vector3(0, 0.045, 0.145), Vector3(0, 0.090, 0.330), 0.015, 10)
    PropBuilder.Attach(spatulaNode_, sb:Build(), materials_)
    spatulaNode_:SetDeepEnabled(false)

    -- 可抛起的配料粒：米粒 / 蛋碎 / 葱花 / 胡萝卜丁
    riceGrainModel_ = SphereGeometry(0.009, 8, 6):Scale(1.8, 0.55, 0.85):ToModel()
    eggBitModel_ = BoxGeometry(0.022, 0.011, 0.017):ToModel()
    scallionModel_ = BoxGeometry(0.014, 0.006, 0.010):ToModel()
    carrotModel_ = BoxGeometry(0.012, 0.009, 0.012):ToModel()
    pieces_ = {}
    local kinds = { "rice", "egg", "scallion", "carrot" }
    local models = { riceGrainModel_, eggBitModel_, scallionModel_, carrotModel_ }
    local mats = { "cookRiceGrain", "cookEggCooked", "ktScallion", "cookCarrot" }
    for i = 1, 32 do
        local idx = (i - 1) % 4 + 1
        local kind = kinds[idx] or "rice"
        local angle = i * 2.399
        local radius = 0.035 + 0.115 * (((i * 37) % 11) / 10.0)
        local base = Vector3(math.cos(angle) * radius,
            WokSurfaceY(radius) + 0.030 + 0.016 * (1.0 - radius / 0.15),
            math.sin(angle) * radius)
        local node = NewNode(wokNode_, "CookWokPiece" .. i, base)
        local baseRot = Quaternion(i * 43.0, Vector3.UP)
        node.rotation = baseRot
        local sm = AddModel(node, models[idx] or riceGrainModel_,
            materials_[mats[idx] or "cookRiceGrain"], false)
        -- 下锅动画从案板的生米碗起飞
        local startWorld = Vector3(
            RICE_BOWL_POS.x + ((i % 3) - 1) * 0.035,
            RICE_BOWL_POS.y + 0.12 + (i % 2) * 0.03,
            RICE_BOWL_POS.z + ((i % 4) - 1.5) * 0.025)
        local startLocal = Vector3(startWorld.x - WOK_X,
            startWorld.y - WOK_NODE_Y, startWorld.z - STOVE_Z)
        pieces_[i] = {
            node = node, sm = sm, base = base, radius = radius, angle = angle,
            phase = i * 0.7, kind = kind, matName = mats[idx] or "cookRiceGrain",
            startLocal = startLocal, endLocal = base,
            delay = (i - 1) * 0.022, scale = 1.0, baseRot = baseRot,
        }
        node:SetDeepEnabled(false)
    end
    wokSteam_ = BuildSteam(root_, "CookWokSteam",
        Vector3(WOK_X, WOK_RIM_Y + 0.02, STOVE_Z), 12, 0.095, WOK_STEAM_RISE)
end

-- ===== 蒸汽 =====

---@return SteamPuff[]
BuildSteam = function(parent, name, base, count, spread, rise)
    ---@type SteamPuff[]
    local list = {}
    local model = SphereGeometry(1.0, 8, 6):Scale(1.0, 1.25, 1.0):ToModel()
    for i = 1, count do
        local node = NewNode(parent, name .. i)
        AddModel(node, model, materials_["cookSteam"], false)
        node:SetDeepEnabled(false)
        list[i] = {
            node = node,
            base = base,
            phase = (i - 1) / count,
            dx = math.cos((i - 1) * 2.399) * spread,
            dz = math.sin((i - 1) * 2.399) * spread,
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

-- ===== 地面站位光圈 =====

local function BuildMarkers()
    local mb = PropBuilder.new()
    mb:Add("cookMarker", TorusGeometry(0.36, 0.026, 8, 32)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)), { castShadows = false })
    mb:Add("cookMarker", TorusGeometry(0.27, 0.010, 6, 28)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)), { castShadows = false })
    local markerProp = mb:Build()
    local node = NewNode(root_, "CookMarker1")
    PropBuilder.Attach(node, markerProp, materials_)
    node:SetDeepEnabled(false)
    markers_[1] = node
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
    local node = NewNode(root_, "CookWaypoint1")
    PropBuilder.Attach(node, prop, materials_)
    node:SetDeepEnabled(false)
    waypoints_[1] = node
end

-- ===== 成品：铁锅蛋炒饭盘 =====

---@param spot Vector3
---@param parent? Node
---@return Node, SteamPuff[]
local function CreateFriedRicePlate(spot, parent)
    local node = NewNode(parent or root_, "ServedFriedRice", spot)
    local pb = PropBuilder.new()
    pb:Add("porcelainW", CylinderGeometry(0.155, 0.110, 0.018, 28):Translate(0, 0.009, 0))
    pb:Add("porcelainW", TorusGeometry(0.153, 0.008, 8, 28)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.018, 0))
    PropBuilder.Attach(node, pb:Build(), materials_)
    -- 成品饭堆同样是颗粒米粒（金黄酱香 + 蛋碎 / 葱花 / 胡萝卜丁）
    BuildGrainMound(node, "PlateRiceMound", 0.116, 0.116, 0.040,
        Vector3(0, 0.024, 0), 0.006, {
            seed = 20261225, count = 300,
            grainMats = { "cookGrainGoldA", "cookGrainGoldA", "cookGrainGoldB", "cookGrainEgg" },
            grainLength = 0.0085, grainWidth = 0.0052, grainHeight = 0.0034,
            extras = {
                { mat = "cookEggCooked", count = 36, w = 0.010, h = 0.004, d = 0.007 },
                { mat = "ktScallion", count = 16, w = 0.010, h = 0.004, d = 0.006 },
                { mat = "cookCarrot", count = 12, w = 0.006, h = 0.004, d = 0.006 },
            },
        })
    local puffs = BuildSteam(node, "PlateSteam", Vector3(0, 0.07, 0), 4, 0.035, 0.28)
    SetSteam(puffs, true)
    return node, puffs
end

-- ===== 音效 =====

local function BuildAudio()
    chopSound_ = cache:GetResource("Sound", "audio/sfx/chop_trotter.mp3")
    stirSound_ = cache:GetResource("Sound", "audio/sfx/stir_fry_beef.mp3")
    multi_.beatSound = cache:GetResource("Sound", "audio/sfx/beat_beef.mp3")
    multi_.squeezeSound = cache:GetResource("Sound", "audio/sfx/squeeze_beef_ball.mp3")
    multi_.waterSound = cache:GetResource("Sound", "audio/sfx/beef_ball_water.mp3")
    multi_.bellSound = cache:GetResource("Sound", "audio/sfx/bell_ding.mp3")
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
    local mn = NewNode(root_, "CookMultiSfxAudio")
    multi_.sfxSource = mn:CreateComponent("SoundSource")
    if multi_.sfxSource ~= nil then
        multi_.sfxSource.soundType = SOUND_EFFECT
    end
end

---@param sound Sound|nil
---@param rate? number
---@param gain? number
local function PlayMultiSfx(sound, rate, gain)
    if sound == nil or multi_.sfxSource == nil then
        return
    end
    multi_.sfxSource:Play(sound, sound:GetFrequency() * (rate or 1.0), gain or 0.9)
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

-- ===== 步骤判定 =====

---@return string
local function ActiveRecipeId()
    return (recipe_ ~= "idle") and recipe_ or multi_.selected
end

---@return KitchenRecipeDef
local function ActiveRecipeDef()
    return KitchenMenu.GetRecipe(ActiveRecipeId())
end

--- 当前菜品对应的灶台工位（左灶炒锅 / 右灶汤锅）
---@return table
local function CurrentStoveStation()
    local def = ActiveRecipeDef()
    return (def.stove == "pot") and STATIONS.pot or STATIONS.wok
end

--- 按当前菜品切换案板中央工作道具（蛋炒饭蛋碗米碗 vs 切椒/捶牛肉/理虾；常驻鸡蛋篮与木米斗保持显示）
local function ApplyPrepBoardMode()
    local curId = ActiveRecipeId()
    local isRice = (curId == "friedRice")
    if multi_.eggBowlNode ~= nil then
        multi_.eggBowlNode:SetDeepEnabled(isRice)
        if not isRice and eggLiquidNode_ ~= nil then
            eggLiquidNode_:SetDeepEnabled(false)
        end
    end
    if multi_.riceBowlNode ~= nil then
        multi_.riceBowlNode:SetDeepEnabled(isRice)
        if isRice and riceBowlMoundNode_ ~= nil then
            local riceCur = math.max(0, ShopEconomy.GetStock("rice"))
            riceBowlMoundNode_:SetDeepEnabled(riceCur > 0)
        end
    end
    if multi_.scallionNode ~= nil then
        multi_.scallionNode:SetDeepEnabled(isRice)
    end
    local eggCur = math.max(0, ShopEconomy.GetStock("egg"))
    for i, node in ipairs(eggNodes_) do
        if isRice then
            if recipe_ == "idle" then
                node:SetDeepEnabled(i <= eggCur)
            else
                node:SetDeepEnabled(i > eggDone_)
            end
        else
            node:SetDeepEnabled(false)
        end
    end
    KitchenDishes3D.ShowPrepForRecipe(curId)
end

local function Animating()
    return eggT_ >= 0 or heatT_ >= 0 or loadT_ >= 0 or tossT_ >= 0 or plateT_ >= 0
end

---@param px number
---@param pz number
---@return string|nil action
---@return string|nil label
---@return table|nil station
local function Evaluate(px, pz)
    multi_.actionExtra = nil
    if Animating() then
        return nil, nil, nil
    end
    local inPass = InStation(px, pz, STATIONS.pass)
    -- 1. 手里正端着餐盘（热菜、酒水、或菜+酒）：优先上菜上酒 / 路过吧台顺带加酒 / 回岛台暂放
    if KitchenDelivery.IsCarrying() then
        local dAct, dLabel, extra = KitchenDelivery.EvaluateAction(px, pz, inPass, multi_.allowBarDrink)
        if dAct ~= nil then
            multi_.actionExtra = extra
            return dAct, dLabel, nil
        end
        return nil, nil, nil
    end
    local def = ActiveRecipeDef()
    if recipe_ == "idle" then
        -- 2. 空闲状态：支持桌前亲手「收餐盘」、岛台「端起餐盘」、吧台「打酒(有传菜员自动端)/端酒」以及案板开做新菜
        local dAct, dLabel, extra = KitchenDelivery.EvaluateAction(px, pz, inPass, multi_.allowBarDrink)
        if dAct ~= nil then
            multi_.actionExtra = extra
            if dAct == "pickupDrink" and StaffState.HasWorkingRole("runner") and extra ~= nil then
                local dd = KitchenDelivery.GetDrinkDef(extra)
                dLabel = "打" .. dd.short
            end
            return dAct, dLabel, (dAct == "pickupTray") and STATIONS.pass or nil
        end
        if InStation(px, pz, STATIONS.prep) then
            if not PlateStock.HasClean() then
                return "startRecipe", "缺盘·先洗碗", STATIONS.prep
            end
            return "startRecipe", def.startLabel, STATIONS.prep
        end
        return nil, nil, nil
    end
    local stoveSt = CurrentStoveStation()
    if step_ == "egg" then
        if InStation(px, pz, STATIONS.prep) then
            return "egg", def.prepVerb, STATIONS.prep
        end
    elseif step_ == "toHeat" then
        if InStation(px, pz, stoveSt) then
            return "toHeat", def.heatVerb, stoveSt
        end
    elseif step_ == "toWok" then
        if InStation(px, pz, stoveSt) then
            return "toWok", def.loadVerb, stoveSt
        end
    elseif step_ == "stir" then
        if InStation(px, pz, stoveSt) then
            return "stir", def.cookVerb, stoveSt
        end
    elseif step_ == "toPlate" then
        if inPass then
            if not PlateStock.HasClean() then
                return "serveDish", "缺盘·先洗碗", STATIONS.pass
            end
            return "serveDish", def.serveVerb, STATIONS.pass
        end
    end
    return nil, nil, nil
end

--- 当前步骤对应的操作台（用于相机聚焦、光圈和提示）
---@return table|nil
local function StepStation()
    if recipe_ == "idle" then
        return nil
    end
    if step_ == "egg" or step_ == "eggAnim" then
        return STATIONS.prep
    elseif step_ == "toHeat" or step_ == "heating" or step_ == "toWok"
        or step_ == "loading" or step_ == "stir" or step_ == "finishing"
        or step_ == "plating" then
        return CurrentStoveStation()
    elseif step_ == "toPlate" then
        return STATIONS.pass
    end
    return nil
end

---@param px number
---@param pz number
---@return table|nil
local function FocusStation(px, pz)
    if focusHoldT_ > 0 and focusHoldStation_ ~= nil then
        if InStation(px, pz, focusHoldStation_) then
            return focusHoldStation_
        end
        return nil
    end
    if not focusActive_ then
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

-- ===== 状态重置 =====

local function ResetToIdle()
    recipe_ = "idle"
    step_ = ""
    focusActive_ = false
    eggDone_ = 0
    multi_.loadDone = 0
    stirDone_ = 0
    perfect_ = 0
    gaugeT_ = 0.0
    eggT_ = -1.0
    heatT_ = -1.0
    loadT_ = -1.0
    tossT_ = -1.0
    plateT_ = -1.0

    if eggLiquidNode_ ~= nil then
        eggLiquidNode_:SetDeepEnabled(false)
    end
    for i, node in ipairs(eggNodes_) do
        node.position = (i == 1) and EGG_A_REST or EGG_B_REST
        node.rotation = Quaternion.IDENTITY
        node.scale = Vector3(0.028, 0.028, 0.028)
    end
    -- 锅常驻灶眼，只收起锅里正在烹饪的食材、火苗与热气
    if wokNode_ ~= nil then
        wokNode_.position = WOK_BASE
        wokNode_.rotation = Quaternion.IDENTITY
        wokNode_:SetDeepEnabled(true)
    end
    if flameNode_ ~= nil then
        flameNode_:SetDeepEnabled(false)
    end
    if spatulaNode_ ~= nil then
        spatulaNode_:SetDeepEnabled(false)
    end
    if wokOilNode_ ~= nil then
        wokOilNode_:SetDeepEnabled(false)
    end
    if eggInWokNode_ ~= nil then
        eggInWokNode_:SetDeepEnabled(false)
    end
    if riceMoundNode_ ~= nil then
        riceMoundNode_:SetDeepEnabled(false)
    end
    ApplyGrainTint(0.0)
    for _, p in ipairs(pieces_) do
        p.node:SetDeepEnabled(false)
        p.node.position = p.base
        p.node.rotation = p.baseRot
        p.node.scale = Vector3(p.scale, p.scale, p.scale)
        p.sm.material = materials_[p.matName]
    end
    SetSteam(wokSteam_, false)
    KitchenDishes3D.SetCookingActive(false)
    KitchenDishes3D.ResetAll(multi_.selected)
    ApplyPrepBoardMode()
end

-- ===== 各步骤操作 =====

local function StartEgg()
    -- 每一道菜第一次案板备料时，真实扣减该菜品全部所需食材库存
    if eggDone_ == 0 then
        if not KitchenMenu.CheckIngredients(recipe_) then
            CookingHUD.Toast(KitchenMenu.FormatLackMessage(recipe_), 2.4)
            ResetToIdle()
            return
        end
        KitchenMenu.ConsumeIngredients(recipe_)
    end
    step_ = "eggAnim"
    eggT_ = 0.0
    eggCracked_ = false
    if recipe_ == "beefBallSoup" then
        PlayMultiSfx(multi_.beatSound, 0.94 + math.random() * 0.14, 0.95)
    elseif recipe_ == "stirClam" or recipe_ == "prawnPorridge" then
        PlayChop(0.95 + math.random() * 0.16, 0.9)
    end
end

--- 起锅：左灶点火烧油（蛋炒饭摊蛋液 / 花甲炝红油）或右灶掀盖点火烧高汤/滚粥
local function StartHeat()
    step_ = "heating"
    heatT_ = 0.0
    local def = ActiveRecipeDef()
    if def.stove == "pot" then
        KitchenDishes3D.StartPotHeat(recipe_ --[[@as "beefBallSoup"|"prawnPorridge"]])
        PlayMultiSfx(multi_.waterSound, 0.92, 0.72)
        return
    end
    if flameNode_ ~= nil then
        flameNode_:SetDeepEnabled(true)
    end
    if recipe_ == "friedRice" then
        if wokOilNode_ ~= nil then
            wokOilNode_:SetDeepEnabled(true)
            wokOilNode_.scale = Vector3(0.35, 1.0, 0.35)
        end
        if eggInWokNode_ ~= nil then
            eggInWokNode_:SetDeepEnabled(false)
        end
        if eggLiquidNode_ ~= nil then
            eggLiquidNode_:SetDeepEnabled(true)
        end
    else
        KitchenDishes3D.UpdateClamHeat(0.0)
    end
    PlayStir(0.82, 0.55)
end

--- 主料下锅：生米 / 鲜花甲 / 牛肉丸（分3批挤丸） / 基围虾
local function StartLoading()
    step_ = "loading"
    loadT_ = 0.0
    if recipe_ == "friedRice" then
        if riceMoundNode_ ~= nil then
            riceMoundNode_:SetDeepEnabled(false)
        end
        for _, p in ipairs(pieces_) do
            p.node:SetDeepEnabled(true)
            p.node.position = p.startLocal
            p.node.rotation = p.baseRot
            local sc0 = p.scale * 0.7
            p.node.scale = Vector3(sc0, sc0, sc0)
            p.sm.material = materials_[p.matName]
        end
        ApplyGrainTint(0.0)
        PlayStir(1.0)
    elseif recipe_ == "stirClam" then
        KitchenDishes3D.UpdateClamLoad(0.0)
        PlayStir(1.05, 0.90)
    elseif recipe_ == "beefBallSoup" then
        PlayMultiSfx(multi_.squeezeSound, 0.95 + math.random() * 0.14, 0.95)
    elseif recipe_ == "prawnPorridge" then
        KitchenDishes3D.UpdatePotLoad("prawnPorridge", 1, 0.0)
        PlayMultiSfx(multi_.waterSound, 1.04, 0.88)
    end
end

local function DoStir()
    if step_ ~= "stir" then
        return
    end
    local def = ActiveRecipeDef()
    local need = def.cookNeed
    local perfect = math.abs(GaugePointer() - 0.5) <= ZONE_HALF
    stirDone_ = stirDone_ + 1
    if perfect then
        perfect_ = perfect_ + 1
        CookingHUD.Toast("火候正好！", 0.7)
        CookingHUD.FlashGauge(1.0)
    else
        CookingHUD.Toast(def.cookVerb .. " +1", 0.5)
    end
    tossT_ = 0.0
    local prog = stirDone_ / math.max(1, need)
    if recipe_ == "friedRice" then
        ApplyGrainTint(prog)
        if stirDone_ == 2 then
            for _, p in ipairs(pieces_) do
                if p.kind == "rice" then
                    p.sm.material = materials_["cookEggCooked"]
                end
            end
        end
        PlayStir(0.94 + math.random() * 0.14)
    elseif recipe_ == "stirClam" then
        PlayStir(0.98 + math.random() * 0.18, 0.95)
    else
        KitchenDishes3D.TriggerPotStir(prog)
        PlayMultiSfx(multi_.waterSound, 0.96 + math.random() * 0.12, 0.82)
    end
    if stirDone_ >= need then
        step_ = "finishing"
    end
end

local function ServeDish()
    local def = ActiveRecipeDef()
    local spotIdx = KitchenDelivery.FindFreeIslandSpot(#PASS_SPOTS)
    if spotIdx == nil then
        CookingHUD.Toast("岛台出餐位放满啦，先【端起餐盘】送给顾客！", 2.0)
        return
    end
    local spot = PASS_SPOTS[spotIdx]
    if spot == nil then
        return
    end
    if not PlateStock.ConsumeClean("kitchen") then
        CookingHUD.Toast(string.format("干净餐盘用光啦（0/%d）！转身去旁边洗碗池洗一只盘子就能装盘！",
            PlateStock.GetTotal()), 2.6)
        focusActive_ = false
        return
    end
    nextSpot_ = (spotIdx % #PASS_SPOTS) + 1
    local rating, bonus = KitchenMenu.RatingOf(def, perfect_, def.cookNeed)
    local reward = def.baseReward + bonus
    -- 放到中央岛台的 3D 胡桃木餐盘上，等玩家亲手端出去送给顾客才结算入账！
    KitchenDelivery.PlaceOnIslandTray(spotIdx, spot, {
        recipeId = recipe_,
        recipeName = def.name,
        rating = rating,
        reward = reward,
    })
    PlayMultiSfx(multi_.bellSound, 1.0, 0.90)
    if StaffState.HasWorkingRole("runner") then
        CookingHUD.Toast(string.format("已装盘：%s（%s，余净盘 %d/%d）· 传菜员马上出餐！",
            def.name, rating, PlateStock.GetCleanCount(), PlateStock.GetTotal()), 2.2)
    else
        CookingHUD.Toast(string.format("已装盘：%s（%s，余净盘 %d/%d）· 点【端起餐盘】送给顾客！",
            def.name, rating, PlateStock.GetCleanCount(), PlateStock.GetTotal()), 2.2)
    end
    ResetToIdle()
    focusHoldStation_ = STATIONS.pass
    focusHoldT_ = 0.85
end

local function Press()
    local act = Evaluate(lastPx_, lastPz_)
    if act == nil then
        return
    end
    if act == "pickupTray" then
        focusActive_ = false
        focusHoldT_ = 0.0
        focusHoldStation_ = nil
        Player.ClearFocus()
        local stashNote = ""
        if multi_.stashDirtyCarryFn ~= nil then
            local moved, dest = multi_.stashDirtyCarryFn()
            if moved > 0 then
                stashNote = string.format("脏盘已放%s · ", dest ~= "" and dest or "水槽旁")
            end
        end
        local picked = KitchenDelivery.PickupTray(lastPx_, lastPz_)
        if picked ~= nil then
            PlayChop(1.35, 0.55)
            CookingHUD.Toast(string.format("%s已端起 %s！走出厨房送到顾客桌前", stashNote, picked.recipeName), 2.3)
        end
        return
    elseif act == "deliverDish" or act == "wrongDeliver" then
        focusActive_ = false
        focusHoldT_ = 0.0
        focusHoldStation_ = nil
        Player.ClearFocus()
        local ok, rejectMsg = KitchenDelivery.DeliverToCustomer(lastPx_, lastPz_)
        if not ok and rejectMsg ~= nil then
            CookingHUD.Toast(rejectMsg, 2.8)
        end
        return
    elseif act == "discardCarry" then
        focusActive_ = false
        focusHoldT_ = 0.0
        focusHoldStation_ = nil
        Player.ClearFocus()
        local ok, msg = KitchenDelivery.DiscardCarryToTrash()
        if ok and msg ~= "" then
            PlayChop(0.85, 0.55)
            CookingHUD.Toast(msg, 2.2)
        end
        return
    elseif act == "putBackDrink" then
        focusActive_ = false
        focusHoldT_ = 0.0
        focusHoldStation_ = nil
        Player.ClearFocus()
        local ok, msg = KitchenDelivery.PutBackDrink()
        if ok and msg ~= "" then
            PlayMultiSfx(multi_.waterSound, 0.95, 0.55)
            CookingHUD.Toast(msg, 1.8)
        end
        return
    elseif act == "pickupDrink" or act == "addDrink" or act == "pickupReadyDrink" or act == "wrongDrink" then
        focusActive_ = false
        focusHoldT_ = 0.0
        focusHoldStation_ = nil
        Player.ClearFocus()
        local dk = multi_.actionExtra
        if dk ~= nil then
            local ok, msg
            if act == "pickupDrink" and StaffState.HasWorkingRole("runner") and (not KitchenDelivery.IsCarrying()) then
                -- 有传菜员在岗：老板打完酒直接摆上吧台出杯位，传菜员立刻来端给顾客（不占老板双手！）
                ok, msg = KitchenDelivery.PourDrinkForStaff(dk)
            else
                ok, msg = KitchenDelivery.TakeDrinkFromStation(dk)
            end
            if ok then
                PlayMultiSfx(multi_.waterSound, 1.18, 0.72)
            end
            CookingHUD.Toast(msg, 2.2)
        end
        return
    elseif act == "clearDirtyTray" then
        focusActive_ = false
        focusHoldT_ = 0.0
        focusHoldStation_ = nil
        Player.ClearFocus()
        local ok, info = KitchenDelivery.ClearNearestDirtyTray(lastPx_, lastPz_)
        if not ok then
            CookingHUD.Toast(info, 2.0)
        end
        return
    elseif act == "putBackTray" then
        local spotIdx = KitchenDelivery.FindFreeIslandSpot(#PASS_SPOTS)
        local spot = spotIdx and PASS_SPOTS[spotIdx] or nil
        if spotIdx ~= nil and spot ~= nil and KitchenDelivery.PutBackTray(spotIdx, spot) then
            PlayChop(1.10, 0.5)
            CookingHUD.Toast("已将餐盘放回出餐岛台", 1.4)
        else
            CookingHUD.Toast("岛台出餐位已满，直接端给顾客吧！", 1.6)
        end
        return
    end

    focusActive_ = true
    if act == "startRecipe" then
        if not PlateStock.HasClean() then
            CookingHUD.Toast(string.format("干净餐盘用光啦（0/%d）！先去收桌上的脏盘，到旁边洗碗池洗净再来做菜！",
                PlateStock.GetTotal()), 2.6)
            focusActive_ = false
            return
        end
        local targetId = multi_.selected
        if not KitchenMenu.CheckIngredients(targetId) then
            CookingHUD.Toast(KitchenMenu.FormatLackMessage(targetId), 2.4)
            focusActive_ = false
            return
        end
        recipe_ = targetId
        step_ = "egg"
        eggDone_ = 0
        multi_.loadDone = 0
        stirDone_ = 0
        perfect_ = 0
        KitchenDishes3D.SetCookingActive(true)
        ApplyPrepBoardMode()
        CookingHUD.Toast("开始做 " .. KitchenMenu.GetRecipe(targetId).name, 1.2)
    elseif act == "egg" then
        StartEgg()
    elseif act == "toHeat" then
        StartHeat()
    elseif act == "toWok" then
        StartLoading()
    elseif act == "stir" then
        DoStir()
    elseif act == "serveDish" then
        ServeDish()
    end
end

-- ===== 每帧动画 =====

---@param dt number
local function UpdateEgg(dt)
    if eggT_ < 0 then
        return
    end
    local def = ActiveRecipeDef()
    local dur = (recipe_ == "friedRice") and EGG_TIME or 0.42
    eggT_ = eggT_ + dt
    local t = eggT_

    if recipe_ == "friedRice" then
        local eggNode = eggNodes_[eggDone_ + 1]
        if eggNode == nil then
            eggT_ = -1.0
            return
        end
        local rest = (eggDone_ == 0) and EGG_A_REST or EGG_B_REST
        local above = Vector3(BOWL_POS.x, BOARD_TOP + 0.21, BOWL_POS.z)
        local drop = Vector3(BOWL_POS.x, BOARD_TOP + 0.085, BOWL_POS.z)
        if t < 0.32 then
            local k = t / 0.32
            local pos = LerpVec(rest, above, k)
            pos.y = pos.y + 0.10 * math.sin(math.pi * k)
            eggNode.position = pos
            eggNode.rotation = Quaternion(65.0 * k, Vector3.RIGHT)
        elseif t < EGG_CRACK_T then
            local k = (t - 0.32) / (EGG_CRACK_T - 0.32)
            eggNode.position = LerpVec(above, drop, k)
            eggNode.rotation = Quaternion(65.0 + 25.0 * k, Vector3.RIGHT)
        else
            eggNode.position = drop
        end
        if t >= EGG_CRACK_T and not eggCracked_ then
            eggCracked_ = true
            eggNode:SetDeepEnabled(false)
            if eggLiquidNode_ ~= nil then
                eggLiquidNode_:SetDeepEnabled(true)
            end
            PlayChop(1.25, 0.8)
        end
    else
        KitchenDishes3D.UpdatePrepAnim(recipe_, math.min(1.0, t / dur), eggDone_, def.prepNeed)
    end

    if eggT_ >= dur then
        eggT_ = -1.0
        eggDone_ = eggDone_ + 1
        if eggDone_ >= def.prepNeed then
            step_ = "toHeat"
            CookingHUD.Toast(def.heatReadyText, 1.5)
        else
            step_ = "egg"
            CookingHUD.Toast(string.format("%s %d/%d", def.prepStepName, eggDone_, def.prepNeed), 0.9)
        end
    end
end

--- 起锅动画：左灶烧油/炝锅 或 右灶掀盖烧汤/滚粥
---@param dt number
local function UpdateHeat(dt)
    if heatT_ < 0 then
        return
    end
    local def = ActiveRecipeDef()
    heatT_ = heatT_ + dt
    local p = math.min(1.0, heatT_ / HEAT_TIME)

    if recipe_ == "friedRice" then
        if wokOilNode_ ~= nil then
            local oilP = math.min(1.0, p / 0.55)
            local s = 0.35 + 0.65 * oilP
            wokOilNode_.scale = Vector3(s, 1.0, s)
        end
        if eggLiquidNode_ ~= nil then
            local bowl = eggLiquidNode_:GetParent()
            if bowl ~= nil then
                if p < 0.28 then
                    bowl.position = BOWL_POS
                    bowl.rotation = Quaternion.IDENTITY
                elseif p < 0.72 then
                    local k = (p - 0.28) / 0.44
                    local toWok = Vector3(WOK_X + 0.10, WOK_RIM_Y + 0.10, STOVE_Z + 0.08)
                    bowl.position = LerpVec(BOWL_POS, toWok, k)
                    bowl.rotation = Quaternion(72.0 * k, Vector3.RIGHT)
                else
                    local k = (p - 0.72) / 0.28
                    local fromWok = Vector3(WOK_X + 0.10, WOK_RIM_Y + 0.10, STOVE_Z + 0.08)
                    bowl.position = LerpVec(fromWok, BOWL_POS, k)
                    bowl.rotation = Quaternion(72.0 * (1.0 - k), Vector3.RIGHT)
                end
            end
            eggLiquidNode_:SetDeepEnabled(p < 0.68)
        end
        if p >= 0.60 and eggInWokNode_ ~= nil and not eggInWokNode_:IsEnabled() then
            eggInWokNode_:SetDeepEnabled(true)
            eggInWokNode_.scale = Vector3(0.30, 1.0, 0.30)
            PlayStir(1.12, 0.75)
        end
        if eggInWokNode_ ~= nil and eggInWokNode_:IsEnabled() then
            local k = math.min(1.0, (p - 0.60) / 0.28)
            eggInWokNode_.scale = Vector3(0.30 + 0.70 * k, 0.4 + 0.6 * k, 0.30 + 0.70 * k)
        end
    elseif recipe_ == "stirClam" then
        KitchenDishes3D.UpdateClamHeat(p)
    else
        KitchenDishes3D.UpdatePotHeat(p)
    end

    if heatT_ >= HEAT_TIME then
        heatT_ = -1.0
        if recipe_ == "friedRice" then
            if eggLiquidNode_ ~= nil then
                local bowl = eggLiquidNode_:GetParent()
                if bowl ~= nil then
                    bowl.position = BOWL_POS
                    bowl.rotation = Quaternion.IDENTITY
                end
                eggLiquidNode_:SetDeepEnabled(false)
            end
            if wokOilNode_ ~= nil then
                wokOilNode_.scale = Vector3.ONE
            end
            if eggInWokNode_ ~= nil then
                eggInWokNode_.scale = Vector3.ONE
            end
        end
        step_ = "toWok"
        CookingHUD.Toast(def.loadReadyText, 1.5)
    end
end

---@param dt number
local function UpdateLoading(dt)
    if loadT_ < 0 then
        return
    end
    local def = ActiveRecipeDef()
    local dur = (recipe_ == "beefBallSoup") and 0.48 or LOAD_TIME
    loadT_ = loadT_ + dt
    local p = math.min(1.0, loadT_ / dur)

    if recipe_ == "friedRice" then
        for _, pc in ipairs(pieces_) do
            local k = Clamp((loadT_ - pc.delay) / 0.38, 0.0, 1.0)
            local s = pc.startLocal
            local e = pc.endLocal
            pc.node.position = Vector3(
                s.x + (e.x - s.x) * k,
                s.y + (e.y - s.y) * k + 0.30 * math.sin(math.pi * k),
                s.z + (e.z - s.z) * k)
            local sc = pc.scale * (0.7 + 0.3 * k)
            pc.node.scale = Vector3(sc, sc, sc)
        end
    elseif recipe_ == "stirClam" then
        KitchenDishes3D.UpdateClamLoad(p)
    else
        local batch = multi_.loadDone + 1
        KitchenDishes3D.UpdatePotLoad(recipe_, batch, p)
    end

    if loadT_ >= dur then
        loadT_ = -1.0
        multi_.loadDone = multi_.loadDone + 1
        if recipe_ == "beefBallSoup" then
            PlayMultiSfx(multi_.waterSound, 1.05 + multi_.loadDone * 0.05, 0.78)
        end
        if multi_.loadDone < def.loadNeed then
            step_ = "toWok"
            CookingHUD.Toast(string.format("%s %d/%d", def.loadVerb, multi_.loadDone, def.loadNeed), 1.0)
            return
        end
        step_ = "stir"
        stirDone_ = 0
        perfect_ = 0
        gaugeT_ = 0.0
        if recipe_ == "friedRice" then
            if riceMoundNode_ ~= nil then
                riceMoundNode_:SetDeepEnabled(true)
            end
            for _, pc in ipairs(pieces_) do
                pc.node.position = pc.base
                pc.node.rotation = pc.baseRot
                pc.node.scale = Vector3(pc.scale, pc.scale, pc.scale)
            end
            if spatulaNode_ ~= nil then
                spatulaNode_:SetDeepEnabled(true)
            end
            if eggInWokNode_ ~= nil then
                eggInWokNode_:SetDeepEnabled(false)
            end
            SetSteam(wokSteam_, true)
        elseif recipe_ == "stirClam" then
            KitchenDishes3D.SettleClams(0.0)
            if spatulaNode_ ~= nil then
                spatulaNode_:SetDeepEnabled(true)
            end
            SetSteam(wokSteam_, true)
        end
        CookingHUD.Toast("看准绿区" .. def.cookVerb .. "！", 1.5)
    end
end

---@param dt number
local function UpdateToss(dt)
    if tossT_ < 0 then
        return
    end
    local def = ActiveRecipeDef()
    tossT_ = tossT_ + dt
    local p = math.min(1.0, tossT_ / TOSS_TIME)

    if def.stove == "wok" then
        local push = math.sin(math.pi * p)
        local forward = 0.075 * math.sin(math.pi * p * 0.85)
        if wokNode_ ~= nil then
            wokNode_.position = Vector3(WOK_X, WOK_NODE_Y + 0.055 * push, STOVE_Z + forward)
            wokNode_.rotation = Quaternion(9.0 * push * (1.0 - 0.5 * p), Vector3.RIGHT)
        end
        if spatulaNode_ ~= nil then
            local sweep = math.sin(math.pi * p)
            local a = -0.9 + 1.8 * p
            spatulaNode_.position = Vector3(math.cos(a) * 0.085,
                0.048 + 0.012 * sweep, math.sin(a) * 0.085)
            spatulaNode_.rotation = Quaternion(math.deg(a) + 90.0, Vector3.UP)
                * Quaternion(18.0 * sweep, Vector3.RIGHT)
        end
        if recipe_ == "friedRice" then
            for _, piece in ipairs(pieces_) do
                local jump = push * (0.090 + 0.040 * math.sin(piece.phase))
                local a = piece.angle + 0.55 * p
                piece.node.position = Vector3(math.cos(a) * piece.radius,
                    piece.base.y + jump, math.sin(a) * piece.radius)
                local spin = (piece.kind == "rice" and 1.0 or -1.0) * 110.0 * p
                piece.node.rotation = Quaternion(math.deg(a) + spin, Vector3.UP)
            end
        elseif recipe_ == "stirClam" then
            KitchenDishes3D.UpdateClamToss(p, stirDone_ / math.max(1, def.cookNeed))
        end
    end

    if tossT_ >= TOSS_TIME then
        tossT_ = -1.0
        if step_ == "finishing" then
            step_ = "plating"
            plateT_ = 0.0
        end
        if def.stove == "wok" then
            if wokNode_ ~= nil then
                wokNode_.position = WOK_BASE
                wokNode_.rotation = Quaternion.IDENTITY
            end
            if spatulaNode_ ~= nil then
                spatulaNode_.position = Vector3(0.06, 0.048, 0.05)
                spatulaNode_.rotation = Quaternion(45.0, Vector3.UP)
            end
            if recipe_ == "friedRice" then
                for _, piece in ipairs(pieces_) do
                    piece.node.position = piece.base
                    piece.node.rotation = piece.baseRot
                end
            elseif recipe_ == "stirClam" then
                KitchenDishes3D.SettleClams(stirDone_ / math.max(1, def.cookNeed))
            end
        end
    end
end

--- 出锅装盘：左灶炒锅倾斜出锅 / 右灶汤锅熄火收勺
---@param dt number
local function UpdatePlating(dt)
    if plateT_ < 0 then
        return
    end
    local def = ActiveRecipeDef()
    plateT_ = plateT_ + dt
    local duration = (def.stove == "pot") and 0.65 or 0.80
    local p = math.min(1.0, plateT_ / duration)

    if def.stove == "wok" then
        if wokNode_ ~= nil then
            local tilt = math.sin(math.pi * 0.5 * math.min(1.0, p / 0.7))
            wokNode_.rotation = Quaternion(-48.0 * tilt, Vector3.RIGHT)
            wokNode_.position = Vector3(WOK_X + 0.05 * tilt,
                WOK_NODE_Y + 0.04 * tilt, STOVE_Z + 0.06 * tilt)
        end
        if spatulaNode_ ~= nil then
            spatulaNode_.rotation = Quaternion(30.0 + 60.0 * p, Vector3.UP)
            spatulaNode_.position = Vector3(0.05, 0.05 + 0.12 * p, 0.10 + 0.18 * p)
        end
        if recipe_ == "stirClam" then
            KitchenDishes3D.UpdateClamPlating(p)
        end
        if p >= 0.62 then
            if riceMoundNode_ ~= nil then
                riceMoundNode_:SetDeepEnabled(false)
            end
            if eggInWokNode_ ~= nil then
                eggInWokNode_:SetDeepEnabled(false)
            end
            for _, piece in ipairs(pieces_) do
                piece.node:SetDeepEnabled(false)
            end
            if spatulaNode_ ~= nil then
                spatulaNode_:SetDeepEnabled(false)
            end
            if flameNode_ ~= nil then
                flameNode_:SetDeepEnabled(false)
            end
        end
    else
        if p >= 0.55 then
            KitchenDishes3D.FinishPotCook()
        end
    end

    if plateT_ >= duration then
        plateT_ = -1.0
        if def.stove == "wok" then
            if wokNode_ ~= nil then
                wokNode_.position = WOK_BASE
                wokNode_.rotation = Quaternion.IDENTITY
            end
            if wokOilNode_ ~= nil then
                wokOilNode_:SetDeepEnabled(false)
            end
        end
        step_ = "toPlate"
        CookingHUD.Toast(def.name .. "出锅！端到出餐口装盘", 1.8)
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

-- ===== HUD / 按钮 =====

local function UpdateHud(inKitchen)
    local carrying = KitchenDelivery.IsCarrying()
    local pendingCount = KitchenDelivery.GetPendingCount()
    local dirtyCount = KitchenDelivery.GetDirtyTrayCount()
    local hasTableAction = (action_ == "clearDirtyTray" or action_ == "pickupDrink" or action_ == "addDrink")
    local visible = inKitchen or recipe_ ~= "idle" or carrying or pendingCount > 0 or dirtyCount > 0 or hasTableAction
    CookingHUD.SetVisible(visible)

    -- 1. 玩家正端着餐盘送餐/送酒（支持单菜、单酒、或菜+酒同端）
    if carrying then
        local dish = KitchenDelivery.GetCarryDish()
        local drinkKey = KitchenDelivery.GetCarryDrink()
        local carryParts = {} ---@type string[]
        if dish ~= nil then
            carryParts[#carryParts + 1] = dish.recipeName
        end
        if drinkKey ~= nil then
            carryParts[#carryParts + 1] = KitchenDelivery.GetDrinkDef(drinkKey).name
        end
        local carryText = table.concat(carryParts, " + ")
        local tg = KitchenDelivery.GetRecommendedTarget(lastPx_, lastPz_)
        local targetLabel = tg ~= nil and tg.label or nil
        local stepText
        local hint
        if targetLabel == nil then
            local demand = KitchenDelivery.GetActiveOrderDemand()
            if demand ~= nil then
                stepText = string.format("点单不符！顾客要【%s%s】", demand.dishName,
                    (demand.drinkName ~= nil and not demand.drinkServed) and (" + " .. demand.drinkName) or "")
            else
                stepText = "当前无匹配顾客点单"
            end
            if action_ == "discardCarry" then
                hint = "按 E / 点右下按钮【倒掉错餐】（盘子将送去洗碗池）"
            elseif action_ == "putBackDrink" then
                hint = "按 E / 点右下按钮【放回酒水】退回吧台库存"
            elseif action_ == "putBackTray" then
                hint = "按 E【放回岛台】暂存，或到后厨前左角垃圾桶按 E 倒掉"
            else
                hint = "必须按顾客点的东西上！请放回岛台或到后厨前左角垃圾桶倒掉重做"
            end
            CookingHUD.SetState("点单不符 · " .. carryText, stepText, hint)
            CookingHUD.SetGauge(false, 0.0, ZONE_HALF, "")
            CookingHUD.SetGuide("按顾客点单上菜", {
                { text = "手中餐盘：" .. carryText .. "（不对单）", state = "current" },
                { text = "放到岛台暂存 或 后厨垃圾桶倒掉重做", state = "todo" },
            }, "必须严格按照右上角小票点单上餐！")
            return
        end
        if action_ == "deliverDish" then
            stepText = "已到 " .. targetLabel .. " 桌前"
            hint = "按 E / 空格 或点右下按钮【" .. (actionLabel_ or "端给顾客") .. "】上桌结账"
        elseif action_ == "addDrink" then
            stepText = "路过吧台酒水台"
            hint = "按 E / 点右下按钮【" .. (actionLabel_ or "加酒") .. "】顺手配齐，或直接走去 " .. targetLabel
        else
            stepText = "送往 " .. targetLabel
            hint = inKitchen and "穿过左侧门帘走出厨房，把餐盘端到顾客桌前"
                or ("跟着光圈送到 " .. targetLabel .. "（路过吧台酒水台可顺手加酒）")
        end
        CookingHUD.SetState("端盘送餐 · " .. carryText, stepText, hint)
        CookingHUD.SetGauge(false, 0.0, ZONE_HALF, "")
        local gLines = {
            { text = "手中餐盘：" .. carryText, state = "done" },
            { text = "送到 " .. targetLabel .. " 桌前上桌", state = "current" },
        }
        if tg ~= nil and tg.wantDrinkKey ~= nil and not tg.drinkServed and drinkKey == nil then
            local wantDrinkName = KitchenDelivery.GetDrinkDef(tg.wantDrinkKey).name
            gLines[#gLines + 1] = { text = "该桌还点了：" .. wantDrinkName .. "（吧台西侧可端）", state = "todo" }
        end
        CookingHUD.SetGuide("端盘送餐", gLines,
            action_ == "deliverDish" and "按 E / 点右下按钮上桌收钱" or "跟着指引箭头走")
        return
    end

    -- 2. 空手走到有待收脏盘的餐桌前，或站在吧台酒水台前准备端酒
    if recipe_ == "idle" and action_ == "clearDirtyTray" then
        local dt = KitchenDelivery.GetNearestDirtyTray(lastPx_, lastPz_)
        local lbl = dt ~= nil and dt.label or "餐桌"
        CookingHUD.SetState("收拾餐桌 · " .. lbl, "顾客已吃完，留有空脏餐盘",
            "按 E / 空格 或点右下按钮【收餐盘】端去后厨水槽洗碗")
        CookingHUD.SetGauge(false, 0.0, ZONE_HALF, "")
        CookingHUD.SetGuide("餐桌收盘翻台", {
            { text = lbl .. " 留有待收空餐盘", state = "current" },
            { text = "端进后厨双槽水槽清洗消毒", state = "todo" },
        }, "按 E / 点右下按钮【收餐盘】")
        return
    elseif recipe_ == "idle" and action_ == "pickupDrink" and multi_.actionExtra ~= nil then
        local dd = KitchenDelivery.GetDrinkDef(multi_.actionExtra)
        local demand = KitchenDelivery.GetActiveOrderDemand()
        local isWanted = demand ~= nil and (not demand.drinkServed) and demand.drinkKey == dd.key
        local subHint
        if isWanted then
            subHint = "按 E / 空格 或点右下按钮【" .. (actionLabel_ or "端酒") .. "】送给点酒顾客"
        elseif demand ~= nil and demand.drinkName ~= nil and not demand.drinkServed then
            subHint = string.format("顾客点的是【%s】，没点【%s】！请按小票选酒台", demand.drinkName, dd.name)
        else
            subHint = "当前顾客没有点【" .. dd.name .. "】，请按右上角小票点单上酒"
        end
        CookingHUD.SetState("吧台端酒 · " .. dd.name,
            string.format("现存 %d 杯 · 售价 ¥%d", ShopEconomy.GetStock(dd.key), dd.price),
            subHint)
        CookingHUD.SetGauge(false, 0.0, ZONE_HALF, "")
        local orderLines = KitchenDelivery.GetOrderSummaryLines()
        if #orderLines == 0 then
            orderLines = { { text = "按右上角小票点单端酒", state = "current" } }
        end
        CookingHUD.SetGuide("堂食顾客随机点单", orderLines,
            isWanted and "按 E / 点右下按钮端起酒水" or "请按顾客点单选择对应酒水台")
        return
    end

    local def = ActiveRecipeDef()
    local stoveLabel = (def.stove == "pot") and STATION_LABELS.pot or STATION_LABELS.wok
    local stepText = "准备开做 · 按 1-4 切菜"
    local hint = "从左侧墙「厨房」门进入后厨"
    if recipe_ == "idle" then
        local stockOk = KitchenMenu.CheckIngredients(def.id)
        if pendingCount > 0 then
            stepText = string.format("岛台有 %d 份热菜待端给顾客", pendingCount)
            if action_ == "pickupTray" then
                hint = "按 E / 空格 或点右下按钮【端起餐盘】送出厨房"
            elseif not inKitchen then
                hint = "进后厨岛台端起餐盘，送给大厅等菜顾客"
            else
                hint = "走到出餐岛台按【端起餐盘】送给顾客（也可继续做新菜）"
            end
        elseif not inKitchen and dirtyCount > 0 then
            stepText = string.format("大厅有 %d 桌吃完空餐盘待收", dirtyCount)
            hint = "走到有脏餐盘的餐桌旁按【收餐盘】，端进后厨洗碗翻台"
        elseif not inKitchen then
            hint = "进后厨做菜，或在吧台西侧端酒送给点单顾客"
        elseif not stockOk then
            stepText = "食材缺货"
            hint = KitchenMenu.FormatLackMessage(def.id)
        elseif action_ == "startRecipe" then
            local demand = KitchenDelivery.GetActiveOrderDemand()
            if demand ~= nil and (not demand.dishServed) and demand.dishId ~= def.id then
                hint = string.format("注意：顾客点的是【%s】！点右上小票可一键切菜（按 E 仍可做%s）",
                    demand.dishName, def.name)
            else
                hint = "按 E / 空格 或点右下按钮，开始做" .. def.name
            end
        else
            local demand = KitchenDelivery.GetActiveOrderDemand()
            if demand ~= nil and (not demand.dishServed) and demand.dishId ~= def.id then
                hint = string.format("顾客点的是【%s】，请点右上小票或按 1-4 切菜后再开做", demand.dishName)
            else
                hint = "看右上订单小票选菜 (1-4)，站案板光圈开做"
            end
        end
    elseif step_ == "egg" then
        stepText = string.format("%s %d/%d", def.prepStepName, eggDone_, def.prepNeed)
        hint = action_ ~= nil and ("按 E / 空格 或点右下按钮" .. def.prepVerb) or "走到案板前的光圈处"
    elseif step_ == "eggAnim" then
        stepText = def.prepAnimText
        hint = ""
    elseif step_ == "toHeat" then
        stepText = def.heatReadyText
        hint = action_ ~= nil and ("按 E / 空格 或点右下按钮" .. def.heatVerb) or ("走到" .. stoveLabel .. "前的光圈处")
    elseif step_ == "heating" then
        stepText = def.heatAnimText
        hint = ""
    elseif step_ == "toWok" then
        if def.loadNeed > 1 then
            stepText = string.format("%s %d/%d", def.loadReadyText, multi_.loadDone, def.loadNeed)
        else
            stepText = def.loadReadyText
        end
        hint = action_ ~= nil and ("按 E / 空格 或点右下按钮" .. def.loadVerb) or ("走到" .. stoveLabel .. "前的光圈处")
    elseif step_ == "loading" then
        stepText = def.loadAnimText
        hint = ""
    elseif step_ == "stir" then
        stepText = string.format("%s %d/%d", def.cookStepName, stirDone_, def.cookNeed)
        hint = action_ ~= nil and "看准绿区按 E / 空格 或点右下按钮" or ("走到" .. stoveLabel .. "前的光圈处")
    elseif step_ == "finishing" or step_ == "plating" then
        stepText = def.plateAnimText
        hint = ""
    elseif step_ == "toPlate" then
        stepText = def.serveReadyText
        hint = action_ ~= nil and ("按 E / 空格 或点右下按钮" .. def.serveVerb) or "走到出餐岛台前的光圈处"
    end
    CookingHUD.SetState(def.name, stepText, hint)
    local showGauge = step_ == "stir"
    if showGauge then
        CookingHUD.SetGauge(true, GaugePointer(), ZONE_HALF,
            string.format(def.gaugeHint, perfect_))
    else
        CookingHUD.SetGauge(false, 0.0, ZONE_HALF, "")
    end

    -- 右侧常驻步骤指引（非烧烤订单票已在左侧正式展示，右侧保持清爽的操作步骤指引）
    local guideTitle = def.name
    ---@type { text: string, state: string }[]
    local guideLines = {}
    local footer = ""
    if recipe_ == "idle" then
        if pendingCount > 0 then
            guideLines = {
                { text = string.format("岛台餐盘已备好 %d 份热菜", pendingCount), state = "done" },
                { text = "走到岛台前按【端起餐盘】", state = "current" },
                { text = "路过吧台可加酒 → 送至顾客桌", state = "todo" },
            }
            footer = action_ == "pickupTray" and "按 E / 点右下按钮端起餐盘" or "站到出餐岛台光圈端起"
        elseif inKitchen then
            guideLines = {
                { text = "看左侧订单 · 点卡或按 1-4 选菜", state = "info" },
                { text = "到案板前开始：" .. def.prepStepName, state = "current" },
                { text = def.guideStep2, state = "todo" },
                { text = def.guideStep4, state = "todo" },
            }
            footer = action_ ~= nil and "按 E / 点右下按钮开始" or "站进光圈后按 E / 点右下按钮"
        else
            guideLines = {
                { text = "左侧为非烧烤堂食订单与待收空盘", state = "info" },
                { text = "后厨做热菜 · 西侧吧台端 4 种酒水", state = "todo" },
                { text = "吃完留桌餐盘请亲自走近按 E 收走", state = "todo" },
            }
            footer = dirtyCount > 0 and "先去桌边按 E 收空餐盘去洗碗" or "按左侧订单出餐享点单加奖"
        end
    else
        local cur = 1
        if step_ == "toWok" or step_ == "loading" then
            cur = 2
        elseif step_ == "stir" or step_ == "finishing" or step_ == "plating" then
            cur = 3
        elseif step_ == "toPlate" then
            cur = 4
        elseif step_ ~= "egg" and step_ ~= "eggAnim" then
            cur = 2
        end
        local texts = {
            string.format(def.guideStep1, eggDone_, def.prepNeed),
            def.guideStep2,
            string.format(def.guideStep3, stirDone_, def.cookNeed),
            def.guideStep4,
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
        footer = action_ ~= nil and "按 E / 空格 或点右下按钮" or "跟着光圈 / 箭头走"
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
        nvgBeginPath(ctx)
        nvgCircle(ctx, x, y, r + 8)
        nvgFillColor(ctx, nvgRGBA(255, 190, 90, math.floor(alpha * (pressed and 0.24 or 0.15))))
        nvgFill(ctx)
        local grad = nvgLinearGradient(ctx, x, y - r, x, y + r,
            nvgRGBA(255, 216, 132, alpha),
            nvgRGBA(222, 142, 44, alpha))
        nvgBeginPath(ctx)
        nvgCircle(ctx, x, y, r)
        nvgFillPaint(ctx, grad)
        nvgFill(ctx)
        nvgBeginPath(ctx)
        nvgCircle(ctx, x, y, r - 1.5)
        nvgStrokeColor(ctx, nvgRGBA(74, 42, 14, 225))
        nvgStrokeWidth(ctx, 3)
        nvgStroke(ctx)
        nvgBeginPath(ctx)
        nvgArc(ctx, x, y, r - 9, -math.pi * 0.86, -math.pi * 0.22, NVG_CW)
        nvgStrokeColor(ctx, nvgRGBA(255, 250, 226, 120))
        nvgStrokeWidth(ctx, 3)
        nvgStroke(ctx)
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

-- ===== 引导目标与投影 =====

--- 当前引导目标：目标路标世界坐标、名称、是否还需要屏幕指引
---@param px number
---@param pz number
---@param inKitchen boolean
---@return number|nil tx
---@return number|nil ty
---@return number|nil tz
---@return string label
---@return boolean wantArrow
local function GuideTarget(px, pz, inKitchen)
    if KitchenDelivery.IsCarrying() then
        local tg = KitchenDelivery.GetRecommendedTarget(px, pz)
        if tg ~= nil then
            return tg.wayPos.x, tg.wayPos.y, tg.wayPos.z, "送餐 · " .. tg.label, action_ ~= "deliverDish"
        end
        -- 手中餐盘与顾客点单不符：指引去后厨垃圾桶倒掉（或回岛台暂放）
        local trashPos = KitchenDelivery.GetTrashWayPos()
        return trashPos.x, trashPos.y, trashPos.z, "点单不符·去垃圾桶倒掉", action_ ~= "discardCarry"
    end
    if recipe_ ~= "idle" then
        local st = StepStation()
        if st == nil then
            return nil, nil, nil, "", false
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
        return st.way.x, st.way.y, st.way.z, label, not InStation(px, pz, st)
    elseif KitchenDelivery.HasPendingTray() then
        local st = STATIONS.pass
        return st.way.x, st.way.y, st.way.z, "端起餐盘", not InStation(px, pz, st)
    elseif not inKitchen and KitchenDelivery.GetDirtyTrayCount() > 0 then
        local dt = KitchenDelivery.GetNearestDirtyTray(px, pz)
        if dt ~= nil then
            return dt.wayPos.x, dt.wayPos.y, dt.wayPos.z, "收餐盘 · " .. dt.label, action_ ~= "clearDirtyTray"
        end
    elseif inKitchen then
        local st = STATIONS.prep
        return st.way.x, st.way.y, st.way.z, STATION_LABELS.prep, not InStation(px, pz, st)
    end
    return KITCHEN_DOOR.way.x, KITCHEN_DOOR.way.y, KITCHEN_DOOR.way.z, KITCHEN_DOOR.label, true
end

--- 把世界目标点投影到屏幕；画面内返回锚定坐标，画面外返回屏幕边缘方向点
---@param tx number
---@param ty number
---@param tz number
---@param px number
---@param pz number
---@return number u 0..1
---@return number v 0..1
---@return number angle 箭头旋转角
---@return boolean anchored 是否画面内锚定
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
    -- 画面外：按相对视线方位放到屏幕边缘
    local hdx, hdz = tx - px, tz - pz
    local hfx, hfz = -math.sin(yaw), -math.cos(yaw)
    local hrx, hrz = -math.cos(yaw), math.sin(yaw)
    local fwdComp = hdx * hfx + hdz * hfz
    local rightComp = hdx * hrx + hdz * hrz
    local angle = math.atan2(rightComp, fwdComp)
    local dirX = math.sin(angle)
    local dirY = -math.cos(angle)
    local marginL = 0.09
    local marginR = CookingHUD.IsOrderTicketVisible() and 0.27 or 0.09
    local marginT = 0.20
    local marginB = 0.27
    local txEdge, tyEdge = math.huge, math.huge
    if dirX > 1e-4 then
        txEdge = (1.0 - marginR - 0.5) / dirX
    elseif dirX < -1e-4 then
        txEdge = (marginL - 0.5) / dirX
    end
    if dirY > 1e-4 then
        tyEdge = (1.0 - marginB - 0.5) / dirY
    elseif dirY < -1e-4 then
        tyEdge = (marginT - 0.5) / dirY
    end
    local tEdge = math.min(txEdge, tyEdge)
    if tEdge == math.huge then
        tEdge = 0.35
    end
    return 0.5 + dirX * tEdge, 0.5 + dirY * tEdge, angle, false
end

--- 地面站位光圈 + 悬浮 3D 箭头 + 屏幕指引箭头
---@param inKitchen boolean
---@param px number
---@param pz number
---@param dt number
local function UpdateMarkers(inKitchen, px, pz, dt)
    markerTime_ = markerTime_ + dt
    local target = nil ---@type Vector3|nil
    local way = nil ---@type Vector3|nil
    local active = action_ ~= nil
    if KitchenDelivery.IsCarrying() then
        local tg = KitchenDelivery.GetRecommendedTarget(px, pz)
        if tg ~= nil then
            target = tg.standPos
            way = tg.wayPos
        end
    elseif recipe_ ~= "idle" then
        local st = StepStation()
        if st ~= nil then
            target = st.stand
            way = st.way
        end
    elseif KitchenDelivery.HasPendingTray() and (not StaffState.HasWorkingRole("runner")) then
        target = STATIONS.pass.stand
        way = STATIONS.pass.way
    elseif (not StaffState.HasWorkingRole("bartender")) and KitchenDelivery.GetNeededDrinkStation() ~= nil then
        local ds = KitchenDelivery.GetNeededDrinkStation()
        if ds ~= nil then
            target = ds.standPos
            way = ds.wayPos
        end
    elseif not inKitchen and KitchenDelivery.GetDirtyTrayCount() > 0 and (not StaffState.HasWorkingRole("busser")) then
        local dirtyT = KitchenDelivery.GetNearestDirtyTray(px, pz)
        if dirtyT ~= nil then
            target = dirtyT.standPos
            way = dirtyT.wayPos
        end
    elseif inKitchen then
        target = STATIONS.prep.stand
        way = STATIONS.prep.way
    else
        target = KITCHEN_DOOR.stand
        way = KITCHEN_DOOR.way
    end

    -- 地面光圈
    for i, node in ipairs(markers_) do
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

    -- 悬浮 3D 箭头路标
    for i, node in ipairs(waypoints_) do
        if way ~= nil then
            node:SetDeepEnabled(true)
            local bob = 0.07 * math.sin(markerTime_ * 3.2 + i * 1.7)
            node.position = Vector3(way.x, way.y + bob, way.z)
            local sc = 1.25 * (1.0 + 0.10 * math.sin(markerTime_ * 5.0 + i))
            node:SetScale(sc)
        else
            node:SetDeepEnabled(false)
        end
    end

    -- 屏幕指引箭头（画面内锚定在目标上方 / 画面外贴边指方向）
    local tx, ty, tz, label, wantArrow = GuideTarget(px, pz, inKitchen)
    local shown = false
    if wantArrow and tx ~= nil and ty ~= nil and tz ~= nil then
        local dx, dz = tx - px, tz - pz
        local dist = math.sqrt(dx * dx + dz * dz)
        if dist >= 0.25 then
            local u, v, angle, anchored = ProjectGuideArrow(tx, ty, tz, px, pz)
            CookingHUD.SetArrow(true, u, v, angle, anchored, label, dist)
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
---@param suppressUI? boolean true = 其他系统接管 HUD / 按钮 / 聚焦，本模块暂停 UI 输出
---@param allowBarDrink? boolean 是否允许在 1F 吧台酒水台直接端酒给堂食顾客（默认 true）
function FriedRice.Update(dt, px, pz, suppressUI, allowBarDrink)
    lastPx_, lastPz_ = px, pz
    multi_.allowBarDrink = (allowBarDrink ~= false)
    if root_ == nil then
        return
    end
    UpdateEgg(dt)
    UpdateHeat(dt)
    UpdateLoading(dt)
    UpdateToss(dt)
    UpdatePlating(dt)
    steamTime_ = steamTime_ + dt
    flameTime_ = flameTime_ + dt
    UpdateSteamList(wokSteam_, steamTime_)
    UpdateSteamList(KitchenDishes3D.GetPotSteam(), steamTime_)
    KitchenDishes3D.Update(dt, flameTime_)
    local bbqDiners = multi_.getBbqDinersFn ~= nil and multi_.getBbqDinersFn() or nil
    KitchenDelivery.Update(dt, px, pz, steamTime_, UpdateSteamList, bbqDiners)
    -- 无论玩家此刻在吧台烤串、大厅走动、水槽洗碗还是后厨炒菜，只要店里有顾客，右侧长方形纸质外卖小票始终实时显示并同步状态！
    CookingHUD.SetSingleOrderTicket(KitchenDelivery.BuildSingleOrderTicket(recipe_))
    UpdateServed(dt)

    -- 火舌随火候抖动，锅铲闲置时轻微摆动
    if flameNode_ ~= nil and flameNode_:IsEnabled() then
        for i, node in ipairs(flameTongues_) do
            local f = 0.80 + 0.24 * math.sin(flameTime_ * 13.0 + i * 2.1)
                + 0.10 * math.sin(flameTime_ * 27.0 + i)
            node.scale = Vector3(1.0, math.max(0.45, f), 1.0)
        end
    end
    if spatulaNode_ ~= nil and spatulaNode_:IsEnabled() and tossT_ < 0 and plateT_ < 0 then
        local sway = 0.06 * math.sin(flameTime_ * 2.4)
        spatulaNode_.position = Vector3(0.06 + sway, 0.048, 0.05 - sway * 0.5)
        spatulaNode_.rotation = Quaternion(45.0 + sway * 20.0, Vector3.UP)
    end

    -- 节奏条指针：站在对应灶眼（左灶炒锅或右灶汤锅）前才推进
    if step_ == "stir" and InStation(px, pz, CurrentStoveStation()) then
        gaugeT_ = gaugeT_ + dt
    end
    -- 左灶蒸汽：起锅后到出锅余温阶段持续
    if flameNode_ ~= nil and flameNode_:IsEnabled() then
        SetSteam(wokSteam_, true)
    elseif (step_ == "toPlate" or step_ == "plating") and ActiveRecipeDef().stove == "wok" then
        SetSteam(wokSteam_, true)
    elseif recipe_ == "idle" or ActiveRecipeDef().stove ~= "wok" then
        SetSteam(wokSteam_, false)
    end

    if suppressUI then
        action_, actionLabel_, actionStation_ = nil, nil, nil
        KitchenMenu.SetBarVisible(false)
        if button_ ~= nil then
            button_:setEnabled(false)
            button_:setVisible(false)
        end
        for _, node in ipairs(markers_) do
            node:SetDeepEnabled(false)
        end
        for _, node in ipairs(waypoints_) do
            node:SetDeepEnabled(false)
        end
        return
    end

    local inKitchen = px > 6.2 and px < 12.3 and pz > -10.1 and pz < -4.1
    -- 仅在进入后厨、空闲且未端餐盘时显示顶部单行紧凑选菜条，开做或端盘即隐藏，绝不挡视野
    KitchenMenu.SetBarVisible(inKitchen and recipe_ == "idle" and not KitchenDelivery.IsCarrying())
    KitchenMenu.PollHotkeys()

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

    if focusHoldT_ > 0 then
        focusHoldT_ = focusHoldT_ - dt
        if focusHoldT_ <= 0 then
            focusHoldT_ = 0.0
            focusHoldStation_ = nil
        end
    end
    local focusSt = FocusStation(px, pz)
    if focusSt ~= nil then
        Player.SetFocus(focusSt.focus)
    elseif focusActive_ then
        Player.SetFocus(nil)
        focusActive_ = false
    end

    if inKitchen and not wasInKitchen_ and not tutorialShown_ then
        tutorialShown_ = true
        CookingHUD.Toast("后厨可做 4 道夜宵招牌菜（按 1-4 切菜），里侧水槽可洗碗！", 3.6)
    end
    wasInKitchen_ = inKitchen
    UpdateMarkers(inKitchen, px, pz, dt)
    CookingHUD.SetStats(servedCount_, TARGET_SERVED, ShopEconomy.GetCoins(), "出餐")
    UpdateHud(inKitchen)
    CookingHUD.Update(dt)
end

--- 后厨是否正在做菜流程中（供洗碗区协调优先级）
---@return boolean
function FriedRice.IsBusy()
    return recipe_ ~= "idle"
end

--- 玩家当前是否正端着后厨热菜餐盘准备送给顾客
---@return boolean
function FriedRice.IsCarrying()
    return KitchenDelivery.IsCarrying()
end

--- 绑定外部大厅在座顾客查询与餐桌脏盘亲手收拾入洗碗的回调
---@param getBbqDinersFn (fun(): table[])|nil
---@param canCarryDirtyFn (fun(): boolean)|nil
---@param addCarryDirtyFn (fun(): boolean)|nil
---@param stashDirtyCarryFn? (fun(): integer, string)|nil
function FriedRice.SetDeliveryHooks(getBbqDinersFn, canCarryDirtyFn, addCarryDirtyFn, stashDirtyCarryFn)
    multi_.getBbqDinersFn = getBbqDinersFn
    multi_.canCarryDirtyFn = canCarryDirtyFn
    multi_.addCarryDirtyFn = addCarryDirtyFn
    if stashDirtyCarryFn ~= nil then
        multi_.stashDirtyCarryFn = stashDirtyCarryFn
    end
    KitchenDelivery.SetDirtyClearHooks(canCarryDirtyFn, addCarryDirtyFn, function(label, tip)
        coins_ = coins_ + tip
        ShopEconomy.AddCoins(tip, false)
        PlayMultiSfx(multi_.bellSound, 1.24, 0.72)
        CookingHUD.SetStats(servedCount_, TARGET_SERVED, ShopEconomy.GetCoins())
        CookingHUD.Toast(string.format("已收起 %s 空餐盘（+¥%d）· 端去后厨水槽洗碗", label, tip), 2.1)
    end)
end

---@return boolean
function FriedRice.HasPendingTray()
    return KitchenDelivery.HasPendingTray()
end

--- 返回当前所有正在吃饭的堂食顾客头顶进度锚点（供全店头顶圆形吃饭进度环统一渲染）
---@return { x: number, y: number, z: number, progress: number, remainSec: integer }[]
function FriedRice.GetEatingMarkers()
    return KitchenDelivery.GetEatingMarkers()
end

--- 暴露堂食配送模块引用（供员工系统安全读写待传热菜、堂食酒水与餐桌脏盘）
function FriedRice.GetDeliveryModule()
    return KitchenDelivery
end

--- 在指定桌面/吧台留下一只待玩家亲手收走的油污脏餐盘（供 FrontBBQ 顾客吃完调用）
---@param pos Vector3
---@param seatIdx integer
---@param label string
---@param isBar boolean
---@param onCleaned? fun()
function FriedRice.AddTableDirtyTray(pos, seatIdx, label, isBar, onCleaned)
    KitchenDelivery.AddTableDirtyTray(pos, seatIdx, label, isBar, onCleaned)
end

---@return integer
function FriedRice.GetDirtyTrayCount()
    return KitchenDelivery.GetDirtyTrayCount()
end

---@param fn (fun())|nil
function FriedRice.SetCustomerEnterHook(fn)
    KitchenDelivery.SetCustomerEnterHook(fn)
end

---@param fn (fun(): boolean)|nil
function FriedRice.SetDiscardDirtyPlateHook(fn)
    KitchenDelivery.SetDiscardDirtyPlateHook(fn)
end

---@param x number
---@param z number
---@param radius number
---@return boolean
function FriedRice.IsAmbientCustomerNearPoint(x, z, radius)
    return KitchenDelivery.IsCustomerNearPoint(x, z, radius)
end

--- 玩家当前是否正在大厅桌旁准备收空盘，或准备在酒水台端酒给堂食客（供 HouseScene 避让前台 HUD）
---@param px number
---@param pz number
---@param allowBarDrink boolean
---@param inBarBehind? boolean
---@return boolean
function FriedRice.WantsTableAction(px, pz, allowBarDrink, inBarBehind)
    if KitchenDelivery.IsCarrying() then
        return true
    end
    if recipe_ ~= "idle" then
        return false
    end
    local act = KitchenDelivery.EvaluateAction(px, pz, InStation(px, pz, STATIONS.pass), allowBarDrink)
    if inBarBehind then
        -- 吧台内侧仅当「命中堂食点单需要打酒」或「无传菜员需代端已备好酒」时接管动作按钮，不误挡日常烤串！
        if act == "pickupDrink" then
            return true
        end
        if act == "pickupReadyDrink" and (not StaffState.HasWorkingRole("runner")) then
            return true
        end
        return false
    end
    return act == "clearDirtyTray" or act == "pickupDrink" or act == "pickupReadyDrink" or act == "wrongDrink"
end

--- 切换当前预选的后厨菜品（仅在空闲态生效）
---@param id "friedRice"|"stirClam"|"beefBallSoup"|"prawnPorridge"
function FriedRice.SelectRecipe(id)
    if recipe_ ~= "idle" then
        return
    end
    local rec = KitchenMenu.GetRecipe(id)
    multi_.selected = rec.id
    ApplyPrepBoardMode()
    if KitchenMenu.GetSelectedId() ~= rec.id then
        KitchenMenu.Select(rec.id)
    end
end

--- 注册缺料时一键跳转【食材采购 → 后厨食材】的回调
---@param cb fun()|nil
function FriedRice.SetOpenMarketCallback(cb)
    multi_.openMarketCb = cb
    KitchenMenu.SetOpenMarketCallback(cb)
end

--- 供输入层/自动化测试触发的统一动作入口（与右下角按钮等价）
FriedRice.Press = Press

---@return { recipe: string, selected: string, step: string, egg: integer, load: integer, stir: integer, perfect: integer, served: integer, coins: integer, carrying: boolean, carryDrink: string|nil, pendingTrays: integer, dirtyTrays: integer }
function FriedRice.GetState()
    local ds = KitchenDelivery.GetState()
    return {
        recipe = recipe_,
        selected = multi_.selected,
        step = step_,
        egg = eggDone_,
        load = multi_.loadDone,
        stir = stirDone_,
        perfect = perfect_,
        served = servedCount_,
        coins = coins_,
        carrying = ds.carrying,
        carryDrink = ds.carryDrink,
        pendingTrays = ds.pendingTrays,
        dirtyTrays = ds.dirtyTrays,
    }
end

--- 按实时库存同步后厨全部 7 种 3D 食材实体（鸡蛋篮 16 颗 + 木米斗/生米碗 + 岛台 5 格冷鲜备料盆）
local function SyncKitchenStockVisuals()
    local eggCur = math.max(0, ShopEconomy.GetStock("egg"))
    local eggVis = math.min(#eggBasketNodes_, eggCur)
    for i = 1, #eggBasketNodes_ do
        eggBasketNodes_[i]:SetDeepEnabled(i <= eggVis)
    end
    if recipe_ == "idle" and ActiveRecipeId() == "friedRice" then
        for i, node in ipairs(eggNodes_) do
            node:SetDeepEnabled(i <= eggCur)
        end
    end

    local riceCur = math.max(0, ShopEconomy.GetStock("rice"))
    local ratio = math.max(0.0, math.min(1.0, riceCur / 16.0))
    if riceBowlMoundNode_ ~= nil then
        local showBowlMound = (ActiveRecipeId() == "friedRice") and (riceCur > 0)
        if not showBowlMound then
            riceBowlMoundNode_:SetDeepEnabled(false)
        else
            riceBowlMoundNode_:SetDeepEnabled(true)
            local sy = 0.22 + 0.96 * ratio
            riceBowlMoundNode_.scale = Vector3(0.86 + 0.16 * ratio, sy, 0.86 + 0.16 * ratio)
        end
    end
    if riceBinFillNode_ ~= nil then
        if riceCur <= 0 then
            riceBinFillNode_:SetDeepEnabled(false)
        else
            riceBinFillNode_:SetDeepEnabled(true)
            local fillH = 0.015 + 0.120 * ratio
            riceBinFillNode_.scale = Vector3(1.0, fillH, 1.0)
        end
    end
    KitchenDishes3D.SyncStockVisuals()
end

---@param scene Scene
---@param materials table<string, Material>
function FriedRice.Build(scene, materials)
    scene_ = scene
    materials_ = materials
    pieces_ = {}
    eggNodes_ = {}
    eggBasketNodes_ = {}
    riceBowlMoundNode_ = nil
    riceBinFillNode_ = nil
    multi_.selected = "friedRice"
    multi_.loadDone = 0
    multi_.eggBowlNode = nil
    multi_.riceBowlNode = nil
    multi_.scallionNode = nil
    markers_ = {}
    waypoints_ = {}
    served_ = {}
    chopSources_ = {}
    flameTongues_ = {}
    wokSteam_ = {}
    nextSpot_ = 1
    servedCount_ = 0
    coins_ = 0
    markerTime_ = 0.0
    steamTime_ = 0.0
    flameTime_ = 0.0
    wasInKitchen_ = false
    tutorialShown_ = false

    root_ = scene_:CreateChild("FriedRiceDynamics")
    CreateCookingMaterials()
    BuildPrepBoard()
    BuildWok()
    KitchenDishes3D.Build(root_, wokNode_, materials_, BuildSteam, SetSteam)
    KitchenDelivery.Build(scene_, materials_, BuildSteam, SetSteam, function(rid, parentNode, localPos)
        if rid == "friedRice" then
            return CreateFriedRicePlate(localPos, parentNode)
        end
        return KitchenDishes3D.CreateServedDish(rid, localPos, parentNode)
    end)
    KitchenDelivery.SetOnDelivered(function(summary)
        if summary.countServed then
            servedCount_ = servedCount_ + 1
        end
        coins_ = coins_ + summary.totalReward
        ShopEconomy.AddCoins(summary.totalReward, summary.countServed)
        PlayMultiSfx(multi_.bellSound, 1.06, 0.96)
        CookingHUD.SetStats(servedCount_, TARGET_SERVED, ShopEconomy.GetCoins())
        local msg = summary.text
        if summary.countServed and servedCount_ == TARGET_SERVED then
            msg = msg .. " · 今晚后厨目标达成！"
            CookingHUD.Toast(msg, 2.8)
        else
            CookingHUD.Toast(msg, 2.4)
        end
    end)
    if multi_.canCarryDirtyFn ~= nil or multi_.addCarryDirtyFn ~= nil then
        FriedRice.SetDeliveryHooks(multi_.getBbqDinersFn, multi_.canCarryDirtyFn,
            multi_.addCarryDirtyFn, multi_.stashDirtyCarryFn)
    end
    BuildMarkers()
    BuildWaypoints()
    BuildAudio()
    CookingHUD.Init()
    CookingHUD.SetOnOrderCardClick(function(dishId)
        if recipe_ == "idle" then
            FriedRice.SelectRecipe(dishId --[[@as "friedRice"|"stirClam"|"beefBallSoup"|"prawnPorridge"]])
            CookingHUD.Toast("已按订单小票选菜：" .. KitchenMenu.GetRecipe(dishId).name, 1.3)
        end
    end)
    KitchenMenu.BuildUI(CookingHUD.GetRoot(), function(id)
        if recipe_ == "idle" then
            multi_.selected = id --[[@as "friedRice"|"stirClam"|"beefBallSoup"|"prawnPorridge"]]
            ApplyPrepBoardMode()
            CookingHUD.Toast("已切换菜单：" .. KitchenMenu.GetRecipe(id).name, 1.0)
        end
    end, multi_.openMarketCb)
    CookingHUD.SetStats(0, TARGET_SERVED, 0)
    ResetToIdle()
    SyncKitchenStockVisuals()
    if not kitchenStockBound_ then
        kitchenStockBound_ = true
        ShopEconomy.OnChange(SyncKitchenStockVisuals)
        Player.OnFocusCleared(function()
            focusActive_ = false
            focusHoldT_ = 0.0
            focusHoldStation_ = nil
        end)
    end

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
    print("[FriedRice] 后厨四大招牌菜已就绪：铁锅蛋炒饭 / 爆炒花甲 / 手打牛肉丸汤 / 鲜虾砂锅粥")
end

return FriedRice
