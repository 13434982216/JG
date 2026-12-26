-- Game/KitchenDishes3D.lua
-- 后厨多菜品高仿真 3D 食材模型 + PBR 真实纹理贴图 + 5 格冷鲜 1:1 实时备料盆 + 动态右灶汤锅 + 3 款出餐成品：
--   · 全部核心食材均升级为解剖级仿真 3D 几何体 + 高清 PBR 表面纹理贴图（花甲壳纹、雪花黄牛肉、手打牛肉糜、
--     潮汕牛肉丸、青透/橙红基围虾壳、水嫩豆腐、上海青叶脉、红绿小米椒表皮、晶莹碎冰、蒜蓉红油、广式海鲜粥）；
--   · 岛台左端 5 格冷鲜不锈钢份数盆严格 1:1 实时同步 ShopEconomy 库存；
--   · 案板动态切椒/双铁槌手打牛肉(捶打实时转牛肉糜)/开背理虾；
--   · 左灶爆炒花甲(22 只双瓣花甲抛飞、逐只张口露橘黄蛤肉并转酱香红壳)；
--   · 右灶动态互动大汤锅(掀盖、蓝橙旺火、沸腾高汤/金油虾粥、挤牛肉丸落水、基围虾由生转红、木勺搅锅与蒸汽)；
--   · 出餐成品：爆炒花甲大瓷盘、青花碗手打牛肉丸汤、陶土双耳瓦煲鲜虾海鲜粥。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local ShopEconomy = require("Game.ShopEconomy")

local KitchenDishes3D = {}

local CT = 1.47
local BOARD_TOP = 1.5175
local STOVE_Z = -9.64
local POT_BASE = Vector3(9.06, 1.525, STOVE_Z)
local POT_RIM_Y = 1.525 + 0.268

---@type Node
local root_
---@type Node|nil
local wokNode_
---@type table<string, Material>
local materials_
---@type (fun(parent: Node, name: string, base: Vector3, count: integer, spread: number, rise: number): table[])|nil
local buildSteamFn_
---@type (fun(list: table[], on: boolean))|nil
local setSteamFn_

-- ===== 缓存共享高仿真食材 Model（构建一次，全局复用） =====
---@class CachedFoodModels
---@field clamHalf Model
---@field clamMeatBase Model
---@field clamMeatTongue Model
---@field beefCut Model
---@field beefSlab Model
---@field meatball Model
---@field tofuBlock Model
---@field bokchoyStem Model
---@field bokchoyLeaf Model
---@field prawnBody Model
---@field prawnTail Model
---@field prawnEye Model
---@field prawnWhisker Model
---@field pepperBody Model
---@field pepperStem Model
---@field garlicBulb Model
---@field iceChunk Model

---@type CachedFoodModels|nil
local models_

-- ===== 5 格冷鲜 1:1 实时库存节点 =====
---@type table<string, Node[]>
local stockNodes_ = {}

-- ===== 案板动态备料道具（3 道新菜各自独立分组，按需切换） =====
---@type Node|nil
local prepClamGroup_
---@type Node|nil
local prepClamKnife_
---@type Node[]
local prepWholePeppers_ = {}
---@type Node[]
local prepBowlClams_ = {}
---@type Node[]
local prepPepperCuts_ = {}

---@type Node|nil
local prepBeefGroup_
---@type Node|nil
local prepBeefSlab_
---@type StaticModel|nil
local prepBeefSlabSM_
---@type Node[]
local prepTofuItems_ = {}
---@type Node|nil
local prepBeefMalletL_
---@type Node|nil
local prepBeefMalletR_

---@type Node|nil
local prepPrawnGroup_
---@type Node|nil
local prepPrawnKnife_
---@type Node[]
local prepPrawnItems_ = {}
local prepCookingActive_ = false
local prepShownRecipe_ = "friedRice"

-- ===== 左灶炒锅 · 爆炒花甲锅内动态组 =====
---@class ClamPiece
---@field node Node
---@field lid Node
---@field botSM StaticModel
---@field topSM StaticModel
---@field base Vector3
---@field startLocal Vector3
---@field baseRot Quaternion
---@field openAt number
---@field maxOpen number
---@field spin number
---@field jump number
---@field phase number
---@field scale number

---@type Node|nil
local wokClamOilNode_
---@type ClamPiece[]
local wokClams_ = {}
---@type { node: Node, base: Vector3, startLocal: Vector3, phase: number, jump: number }[]
local wokPepperBits_ = {}

-- ===== 右灶 · 动态互动大汤锅 =====
---@type Node|nil
local potRoot_
---@type Node|nil
local potLidNode_
---@type Node|nil
local potFlameNode_
---@type Node[]
local potFlameTongues_ = {}
---@type Node|nil
local potLiquidNode_
---@type StaticModel|nil
local potLiquidSM_
---@type Node|nil
local potLadleNode_
---@type { node: Node, base: Vector3, phase: number }[]
local potBubbles_ = {}
---@type { node: Node, base: Vector3, batch: integer, dropStart: Vector3, phase: number, dropped: boolean }[]
local potMeatballs_ = {}
---@type { node: Node, base: Vector3, phase: number }[]
local potTofuBits_ = {}
---@type { node: Node, bodySM: StaticModel, tailSM: StaticModel, base: Vector3, startLocal: Vector3, baseRot: Quaternion, phase: number }[]
local potPrawns_ = {}
---@type table[]
local potSteam_ = {}

---@type boolean
local potActive_ = false
---@type string
local potMode_ = ""
---@type number
local potLidOpen_ = 0.0
---@type number
local potLadleT_ = -1.0
---@type number
local potCookProgress_ = 0.0

-- ===== 几何与材质辅助 =====

---@param parent Node
---@param name string
---@param pos? Vector3
---@return Node
local function NewNode(parent, name, pos)
    local n = parent:CreateChild(name)
    if pos ~= nil then
        n.position = pos
    end
    return n
end

---@param node Node
---@param model Model
---@param mat Material
---@param castShadows? boolean
---@return StaticModel
local function AddModel(node, model, mat, castShadows)
    local sm = node:CreateComponent("StaticModel")
    sm:SetModel(model)
    sm:SetMaterial(mat)
    sm.castShadows = castShadows ~= false
    return sm
end

---@param geos ProceduralGeometry[]
---@return Model
local function SafeMergeToModel(geos)
    local merged = MergeGeometries(geos, false)
    if merged ~= nil then
        return merged:ToModel()
    end
    return geos[1]:ToModel()
end

---@param name string
---@param color Color
---@param roughness number
---@param metallic? number
---@param emissive? Color
---@param transparent? boolean
local function AddSolid(name, color, roughness, metallic, emissive, transparent)
    if materials_[name] ~= nil then
        return
    end
    local tech = transparent and "Techniques/PBR/PBRNoTextureAlpha.xml"
        or "Techniques/PBR/PBRNoTexture.xml"
    local m = Material()
    m:SetTechnique(0, cache:GetResource("Technique", tech))
    m:SetShaderParameter("MatDiffColor", Variant(color))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.25, 0.25, 0.25, 16.0)))
    m:SetShaderParameter("Roughness", Variant(roughness))
    m:SetShaderParameter("Metallic", Variant(metallic or 0.0))
    if emissive ~= nil then
        m:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    materials_[name] = m
end

---@param name string
---@param texPath string
---@param fallbackColor Color
---@param roughness number
---@param tint? Color
---@param metallic? number
local function AddTextured(name, texPath, fallbackColor, roughness, tint, metallic)
    if materials_[name] ~= nil then
        return
    end
    local tex = cache:GetResource("Texture2D", texPath)
    if tex == nil then
        AddSolid(name, fallbackColor, roughness, metallic)
        return
    end
    local m = Material()
    m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    m:SetTexture(TU_DIFFUSE, tex)
    m:SetShaderParameter("MatDiffColor", Variant(tint or Color(1.0, 1.0, 1.0, 1.0)))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.30, 0.30, 0.30, 20.0)))
    m:SetShaderParameter("Roughness", Variant(roughness))
    m:SetShaderParameter("Metallic", Variant(metallic or 0.0))
    materials_[name] = m
end

local function EnsureMaterials()
    -- 1. 高清真实 PBR 纹理贴图材质
    AddTextured("kdIceBed",       "image/kitchen_tex/crushed_ice_20261225165922.png",        Color(0.76, 0.88, 0.96, 1.0), 0.16, Color(0.96, 0.99, 1.00, 1.0))
    AddTextured("kdClamShell",    "image/kitchen_tex/clam_surface_20261225170315.png",       Color(0.45, 0.42, 0.38, 1.0), 0.34, Color(1.00, 0.98, 0.96, 1.0))
    AddTextured("kdClamCooked",   "image/kitchen_tex/clam_surface_20261225170315.png",       Color(0.74, 0.42, 0.22, 1.0), 0.22, Color(1.05, 0.72, 0.44, 1.0))
    AddTextured("kdChiliOil",     "image/kitchen_tex/chili_oil_sauce_20261225170314.png",    Color(0.84, 0.22, 0.08, 1.0), 0.16, Color(1.00, 1.00, 1.00, 1.0))
    AddTextured("kdPepperRed",    "image/kitchen_tex/pepper_red_surface_20261225170312.png", Color(0.88, 0.14, 0.12, 1.0), 0.20, Color(1.00, 1.00, 1.00, 1.0))
    AddTextured("kdPepperGreen",  "image/tex_pepper_skin.png",                               Color(0.16, 0.62, 0.22, 1.0), 0.22, Color(1.00, 1.00, 1.00, 1.0))
    AddTextured("kdBeefRaw",      "image/kitchen_tex/beef_marble_20261225165910.png",        Color(0.70, 0.16, 0.18, 1.0), 0.28, Color(1.00, 1.00, 1.00, 1.0))
    AddTextured("kdBeefPaste",    "image/tex_beef_paste_20261214090446.png",                 Color(0.82, 0.34, 0.34, 1.0), 0.30, Color(1.00, 1.00, 1.00, 1.0))
    AddTextured("kdMeatball",     "image/tex_beef_ball_cooked_20261214110420.png",           Color(0.52, 0.32, 0.22, 1.0), 0.30, Color(1.04, 0.96, 0.92, 1.0))
    AddTextured("kdTofu",         "image/kitchen_tex/tofu_20261225165908.png",               Color(0.97, 0.96, 0.91, 1.0), 0.26, Color(1.00, 1.00, 1.00, 1.0))
    AddTextured("kdVegGreen",     "image/kitchen_tex/leaf_surface_20261225170306.png",       Color(0.20, 0.66, 0.26, 1.0), 0.28, Color(1.00, 1.00, 1.00, 1.0))
    AddTextured("kdPrawnRaw",     "image/kitchen_tex/prawn_raw_20261225165920.png",          Color(0.64, 0.68, 0.72, 1.0), 0.22, Color(0.98, 1.00, 1.00, 1.0))
    AddTextured("kdPrawnCooked",  "image/kitchen_tex/prawn_cooked_surface_20261225170303.png", Color(0.96, 0.36, 0.16, 1.0), 0.20, Color(1.00, 1.00, 1.00, 1.0))
    AddTextured("kdPorridgeRich", "image/kitchen_tex/porridge_rich_20261225170116.png",      Color(0.96, 0.86, 0.62, 1.0), 0.18, Color(1.00, 1.00, 1.00, 1.0))
    AddTextured("kdBasketWood",   "image/tex_basket_wood.png",                               Color(0.64, 0.44, 0.24, 1.0), 0.62, Color(1.00, 0.96, 0.90, 1.0))

    -- 2. 配套精细纯色辅助材质（花甲橘黄蛤肉、虾眼黑珠、虾须、青菜玉白梗、大蒜、高汤、厨具餐具）
    AddSolid("kdIceCrystal",  Color(0.86, 0.95, 1.00, 0.66), 0.10, 0.05, nil, true)
    AddSolid("kdClamBase",    Color(0.96, 0.86, 0.72, 1.0), 0.32, 0.0)
    AddSolid("kdClamMeat",    Color(0.98, 0.50, 0.14, 1.0), 0.24, 0.0)
    AddSolid("kdPepperStem",  Color(0.24, 0.54, 0.16, 1.0), 0.48, 0.0)
    AddSolid("kdGarlic",      Color(0.96, 0.93, 0.82, 1.0), 0.38, 0.0)
    AddSolid("kdBokchoyStem", Color(0.88, 0.95, 0.80, 1.0), 0.28, 0.0)
    AddSolid("kdPrawnEye",    Color(0.05, 0.05, 0.06, 1.0), 0.08, 0.15)
    AddSolid("kdWhiskerRaw",  Color(0.56, 0.46, 0.42, 1.0), 0.36, 0.0)
    AddSolid("kdWhiskerCook", Color(0.88, 0.32, 0.16, 1.0), 0.30, 0.0)
    AddSolid("kdGinger",      Color(0.92, 0.80, 0.42, 1.0), 0.44, 0.0)
    AddSolid("kdBrothSoup",   Color(0.94, 0.91, 0.82, 0.92), 0.12, 0.02, nil, true)
    AddSolid("kdPorridgeRaw", Color(0.96, 0.95, 0.90, 0.96), 0.22, 0.0, nil, true)
    AddSolid("kdBubble",      Color(1.00, 0.99, 0.96, 0.78), 0.14, 0.0, nil, true)
    AddSolid("kdBladeSteel",  Color(0.84, 0.86, 0.90, 1.0), 0.18, 0.88)
    AddSolid("kdWoodHandle",  Color(0.56, 0.34, 0.18, 1.0), 0.58, 0.0)
    AddSolid("kdBowlBlue",    Color(0.18, 0.36, 0.68, 1.0), 0.24, 0.05)
    AddSolid("kdClayPot",     Color(0.46, 0.22, 0.12, 1.0), 0.68, 0.02)
    AddSolid("kdClayDark",    Color(0.24, 0.12, 0.08, 1.0), 0.76, 0.02)
end

-- ===== 解剖级高仿真 3D 食材模型工厂 =====

local function BuildCachedFoodModels()
    -- (1) 花甲单瓣扇形鼓凸贝壳（后端收尖成壳顶 umbo + 拱顶主扇面 + 前端圆润唇沿）
    local clamMain = SphereGeometry(0.022, 16, 12):Scale(1.20, 0.42, 0.94):Translate(0, 0.002, 0.002)
    local clamUmbo = SphereGeometry(0.011, 10, 8):Scale(0.90, 0.56, 0.88):Translate(0, 0.004, -0.014)
    local clamHalf = SafeMergeToModel({ clamMain, clamUmbo })
    -- 花甲肥美蛤肉（奶白肉柱底座 + 弯曲橘红斧足舌尖）
    local clamMeatBase = SphereGeometry(0.013, 10, 8):Scale(1.15, 0.50, 0.86):ToModel()
    local clamMeatTongue = SafeMergeToModel({
        SphereGeometry(0.009, 10, 8):Scale(1.55, 0.46, 0.72):Translate(0.005, 0.003, 0.005),
        SphereGeometry(0.006, 8, 6):Scale(1.30, 0.42, 0.70):Translate(0.014, 0.002, 0.009),
    })

    -- (2) 自然厚切雪花黄牛肉排（柔和多瓣肉块轮廓，无呆板方棱）
    local beefCut = SafeMergeToModel({
        ChamferBoxGeometry(0.056, 0.022, 0.072, 0.008),
        SphereGeometry(0.026, 12, 10):Scale(1.15, 0.44, 1.35):Translate(0.006, 0.002, 0.004),
        SphereGeometry(0.022, 10, 8):Scale(1.05, 0.42, 1.10):Translate(-0.008, 0.001, -0.006),
    })
    -- 案板整块手打大牛肉块
    local beefSlab = SafeMergeToModel({
        SphereGeometry(0.088, 18, 14):Scale(1.22, 0.46, 0.96),
        SphereGeometry(0.058, 14, 10):Scale(1.12, 0.42, 0.92):Translate(0.044, -0.003, 0.016),
        SphereGeometry(0.052, 14, 10):Scale(1.06, 0.40, 0.88):Translate(-0.042, -0.003, -0.012),
    })

    -- (3) 正宗手工捏挤潮汕牛肉丸（微不规则饱满弹嫩球体）
    local meatball = SafeMergeToModel({
        SphereGeometry(0.022, 14, 12):Scale(1.04, 0.90, 0.98),
        SphereGeometry(0.015, 10, 8):Scale(1.0, 0.88, 1.0):Translate(0.006, 0.002, -0.003),
    })

    -- (4) 水嫩白豆腐方砖
    local tofuBlock = ChamferBoxGeometry(0.046, 0.025, 0.046, 0.0045):ToModel()

    -- (5) 真实上海青小油菜（玉白弧弯抱合菜梗 + 4 片舒展波浪翠绿带叶脉菜叶）
    local stemGeos = {} ---@type ProceduralGeometry[]
    local leafGeos = {} ---@type ProceduralGeometry[]
    for i = 1, 4 do
        local a = (i - 1) * 90.0 + 25.0
        local q = Quaternion(a, Vector3.UP)
        local st = SphereGeometry(0.011, 10, 8):Scale(0.90, 1.80, 0.52)
            :ApplyQuaternion(Quaternion(-18.0, Vector3.RIGHT))
            :Translate(0, 0.014, 0.007)
            :ApplyQuaternion(q)
        stemGeos[#stemGeos + 1] = st
        local lf = SphereGeometry(0.018, 12, 8):Scale(1.08, 0.22, 1.48)
            :ApplyQuaternion(Quaternion(-34.0, Vector3.RIGHT))
            :Translate(0, 0.032, 0.024)
            :ApplyQuaternion(q)
        leafGeos[#leafGeos + 1] = lf
    end
    -- 中心嫩芽心
    stemGeos[#stemGeos + 1] = SphereGeometry(0.010, 10, 8):Scale(1.0, 1.35, 1.0):Translate(0, 0.010, 0)
    local bokchoyStem = SafeMergeToModel(stemGeos)
    local bokchoyLeaf = SafeMergeToModel(leafGeos)

    -- (6) 解剖级弯月形 6 节大基围虾（头胸甲+尖额角 + 5节弓背渐变虾腹 + V形双扇尾鳍 + 双黑眼 + 两根弯长须）
    local bodyGeos = {} ---@type ProceduralGeometry[]
    -- 头胸甲（较粗饱满）+ 尖锐额角
    bodyGeos[#bodyGeos + 1] = SphereGeometry(0.0135, 12, 10):Scale(0.92, 0.96, 1.55)
        :ApplyQuaternion(Quaternion(-18.0, Vector3.UP)):Translate(0.018, 0.006, -0.012)
    bodyGeos[#bodyGeos + 1] = ConeGeometry(0.006, 0.018, 8)
        :ApplyQuaternion(Quaternion(-86.0, Vector3.RIGHT))
        :ApplyQuaternion(Quaternion(-24.0, Vector3.UP))
        :Translate(0.025, 0.008, -0.028)
    -- 5 节沿 C 形圆弧平滑渐细的虾腹体节
    local segSpecs = {
        { x = 0.012,  y = 0.0065, z = 0.004,  r = 0.0122, yaw = 14.0  },
        { x = 0.004,  y = 0.0058, z = 0.016,  r = 0.0108, yaw = 46.0  },
        { x = -0.008, y = 0.0050, z = 0.022,  r = 0.0094, yaw = 84.0  },
        { x = -0.020, y = 0.0042, z = 0.020,  r = 0.0080, yaw = 122.0 },
        { x = -0.028, y = 0.0034, z = 0.011,  r = 0.0066, yaw = 152.0 },
    }
    for _, sg in ipairs(segSpecs) do
        bodyGeos[#bodyGeos + 1] = SphereGeometry(sg.r, 12, 8):Scale(0.88, 0.92, 1.24)
            :ApplyQuaternion(Quaternion(sg.yaw, Vector3.UP))
            :Translate(sg.x, sg.y, sg.z)
    end
    local prawnBody = SafeMergeToModel(bodyGeos)

    -- V 形展开双片扇状尾鳍
    local prawnTail = SafeMergeToModel({
        SphereGeometry(0.009, 10, 6):Scale(0.55, 0.22, 1.55)
            :ApplyQuaternion(Quaternion(132.0, Vector3.UP)):Translate(-0.035, 0.003, 0.003),
        SphereGeometry(0.009, 10, 6):Scale(0.55, 0.22, 1.55)
            :ApplyQuaternion(Quaternion(176.0, Vector3.UP)):Translate(-0.028, 0.003, -0.002),
    })

    -- 一对黑亮凸起圆虾眼
    local prawnEye = SafeMergeToModel({
        SphereGeometry(0.0026, 8, 6):Translate(0.016, 0.011, -0.024),
        SphereGeometry(0.0026, 8, 6):Translate(0.028, 0.011, -0.019),
    })

    -- 两根优雅弧弯的修长虾须
    local prawnWhisker = SafeMergeToModel({
        TubeGeometry({
            Vector3(0.020, 0.007, -0.026),
            Vector3(0.014, 0.010, -0.044),
            Vector3(-0.004, 0.008, -0.048),
            Vector3(-0.022, 0.004, -0.038),
        }, 12, 0.0010, 6, false),
        TubeGeometry({
            Vector3(0.026, 0.007, -0.022),
            Vector3(0.034, 0.010, -0.038),
            Vector3(0.028, 0.008, -0.052),
            Vector3(0.012, 0.004, -0.056),
        }, 12, 0.0010, 6, false),
    })

    -- (7) 真实弧弯锥形小米椒（6 段平滑弯曲渐细椒身 + 五瓣绿萼托 + 微弯果蒂）
    local pepBodyGeos = {} ---@type ProceduralGeometry[]
    local pepSegs = {
        { x = 0.000, y = 0.000, z = -0.022, r = 0.0082 },
        { x = 0.001, y = 0.001, z = -0.012, r = 0.0078 },
        { x = 0.003, y = 0.002, z = -0.002, r = 0.0068 },
        { x = 0.006, y = 0.003, z = 0.008,  r = 0.0056 },
        { x = 0.010, y = 0.004, z = 0.017,  r = 0.0042 },
        { x = 0.015, y = 0.006, z = 0.025,  r = 0.0024 },
    }
    for i, ps in ipairs(pepSegs) do
        pepBodyGeos[#pepBodyGeos + 1] = SphereGeometry(ps.r, 10, 8):Scale(1.0, 0.96, 1.48)
            :ApplyQuaternion(Quaternion(i * 4.5, Vector3.UP))
            :Translate(ps.x, ps.y, ps.z)
    end
    local pepperBody = SafeMergeToModel(pepBodyGeos)
    local pepperStem = SafeMergeToModel({
        CylinderGeometry(0.0055, 0.0086, 0.006, 10)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
            :Translate(0.0, 0.001, -0.027),
        TubeGeometry({
            Vector3(0.0, 0.001, -0.029),
            Vector3(-0.002, 0.004, -0.038),
            Vector3(-0.006, 0.007, -0.044),
        }, 8, 0.0018, 6, false),
    })

    -- (8) 6 瓣紧抱真实大蒜头
    local garlicGeos = {} ---@type ProceduralGeometry[]
    for i = 1, 6 do
        local a = (i - 1) / 6 * math.pi * 2
        garlicGeos[#garlicGeos + 1] = SphereGeometry(0.0095, 10, 8):Scale(0.85, 1.15, 0.85)
            :Translate(math.cos(a) * 0.0075, 0.009, math.sin(a) * 0.0075)
    end
    garlicGeos[#garlicGeos + 1] = ConeGeometry(0.004, 0.014, 8):Translate(0, 0.022, 0)
    local garlicBulb = SafeMergeToModel(garlicGeos)

    -- (9) 多面体半透晶莹碎冰粒
    local iceChunk = ChamferBoxGeometry(0.018, 0.010, 0.015, 0.004):ToModel()

    models_ = {
        clamHalf = clamHalf,
        clamMeatBase = clamMeatBase,
        clamMeatTongue = clamMeatTongue,
        beefCut = beefCut,
        beefSlab = beefSlab,
        meatball = meatball,
        tofuBlock = tofuBlock,
        bokchoyStem = bokchoyStem,
        bokchoyLeaf = bokchoyLeaf,
        prawnBody = prawnBody,
        prawnTail = prawnTail,
        prawnEye = prawnEye,
        prawnWhisker = prawnWhisker,
        pepperBody = pepperBody,
        pepperStem = pepperStem,
        garlicBulb = garlicBulb,
        iceChunk = iceChunk,
    }
end

-- ===== 组合实例化辅助 =====

---@param parent Node
---@param name string
---@param pos Vector3
---@param rot Quaternion
---@param scale number
---@param isCooked boolean
---@return Node, StaticModel, StaticModel
local function SpawnRealisticPrawn(parent, name, pos, rot, scale, isCooked)
    local m = models_ --[[@as CachedFoodModels]]
    local pn = NewNode(parent, name, pos)
    pn.rotation = rot
    pn.scale = Vector3(scale, scale, scale)
    local bodyMat = isCooked and materials_["kdPrawnCooked"] or materials_["kdPrawnRaw"]
    local whiskMat = isCooked and materials_["kdWhiskerCook"] or materials_["kdWhiskerRaw"]
    local bodySM = AddModel(pn, m.prawnBody, bodyMat, false)
    local tailN = NewNode(pn, "Tail")
    local tailSM = AddModel(tailN, m.prawnTail, bodyMat, false)
    local eyeN = NewNode(pn, "Eyes")
    AddModel(eyeN, m.prawnEye, materials_["kdPrawnEye"], false)
    local whN = NewNode(pn, "Whiskers")
    AddModel(whN, m.prawnWhisker, whiskMat, false)
    return pn, bodySM, tailSM
end

---@param parent Node
---@param name string
---@param pos Vector3
---@param rot Quaternion
---@param scale number
---@param isRed boolean
---@return Node
local function SpawnRealisticPepper(parent, name, pos, rot, scale, isRed)
    local m = models_ --[[@as CachedFoodModels]]
    local pn = NewNode(parent, name, pos)
    pn.rotation = rot
    pn.scale = Vector3(scale, scale, scale)
    AddModel(pn, m.pepperBody, isRed and materials_["kdPepperRed"] or materials_["kdPepperGreen"], false)
    local stN = NewNode(pn, "Stem")
    AddModel(stN, m.pepperStem, materials_["kdPepperStem"], false)
    return pn
end

---@param parent Node
---@param name string
---@param pos Vector3
---@param rot Quaternion
---@param scale number
---@return Node
local function SpawnRealisticBokChoy(parent, name, pos, rot, scale)
    local m = models_ --[[@as CachedFoodModels]]
    local vn = NewNode(parent, name, pos)
    vn.rotation = rot
    vn.scale = Vector3(scale, scale, scale)
    AddModel(vn, m.bokchoyStem, materials_["kdBokchoyStem"], false)
    local lfN = NewNode(vn, "Leaves")
    AddModel(lfN, m.bokchoyLeaf, materials_["kdVegGreen"], false)
    return vn
end

---@param parent Node
---@param name string
---@param pos Vector3
---@param rot Quaternion
---@param scale number
---@param openDeg number
---@param isCooked boolean
---@return Node, Node, StaticModel, StaticModel
local function SpawnRealisticClam(parent, name, pos, rot, scale, openDeg, isCooked)
    local m = models_ --[[@as CachedFoodModels]]
    local cn = NewNode(parent, name, pos)
    cn.rotation = rot
    cn.scale = Vector3(scale, scale, scale)
    local shellMat = isCooked and materials_["kdClamCooked"] or materials_["kdClamShell"]
    local botSM = AddModel(cn, m.clamHalf, shellMat, false)
    local meatBaseN = NewNode(cn, "MeatBase", Vector3(0, 0.005, 0.002))
    AddModel(meatBaseN, m.clamMeatBase, materials_["kdClamBase"], false)
    local meatTongueN = NewNode(cn, "MeatTongue", Vector3(0, 0.006, 0.003))
    AddModel(meatTongueN, m.clamMeatTongue, materials_["kdClamMeat"], false)
    -- 真实铰链在壳顶后缘 z = -0.017
    local lid = NewNode(cn, "Lid", Vector3(0, 0.008, -0.017))
    lid.rotation = Quaternion(-openDeg, Vector3.RIGHT)
    local lidMesh = NewNode(lid, "LidMesh", Vector3(0, 0.0, 0.017))
    local topSM = AddModel(lidMesh, m.clamHalf, shellMat, false)
    return cn, lid, botSM, topSM
end

-- ===== 1. 岛台左端 5 格冷鲜 1:1 实时食材备料盆 =====

---@param parent Node
---@param name string
---@param pos Vector3
---@param w number
---@param d number
---@param padStyle "ice"|"porcelain"|"basket"
local function BuildColdPanShell(parent, name, pos, w, d, padStyle)
    local pan = NewNode(parent, name, pos)
    local pb = PropBuilder.new()
    local h = 0.048
    local wallMat = (padStyle == "basket") and "kdBasketWood" or "ktSteel"
    pb:Add(wallMat, ChamferBoxGeometry(w, 0.008, d, 0.002):Translate(0, 0.004, 0))
    pb:Add(wallMat, ChamferBoxGeometry(w, h, 0.010, 0.002):Translate(0, h * 0.5, -d * 0.5 + 0.005))
    pb:Add(wallMat, ChamferBoxGeometry(w, h, 0.010, 0.002):Translate(0, h * 0.5, d * 0.5 - 0.005))
    pb:Add(wallMat, ChamferBoxGeometry(0.010, h, d, 0.002):Translate(-w * 0.5 + 0.005, h * 0.5, 0))
    pb:Add(wallMat, ChamferBoxGeometry(0.010, h, d, 0.002):Translate(w * 0.5 - 0.005, h * 0.5, 0))
    if padStyle == "ice" then
        pb:Add("kdIceBed", ChamferBoxGeometry(w - 0.022, 0.014, d - 0.022, 0.004):Translate(0, 0.014, 0))
    elseif padStyle == "porcelain" then
        pb:Add("porcelainW", ChamferBoxGeometry(w - 0.022, 0.012, d - 0.022, 0.004):Translate(0, 0.013, 0))
    else
        pb:Add("kdBasketWood", ChamferBoxGeometry(w - 0.022, 0.010, d - 0.022, 0.003):Translate(0, 0.011, 0))
    end
    PropBuilder.Attach(pan, pb:Build(), materials_)

    -- 碎冰盆额外铺设晶莹半透冰粒，真实保鲜感拉满
    if padStyle == "ice" and models_ ~= nil then
        for i = 1, 8 do
            local ang = i * 2.35
            local rr = 0.030 + (i % 3) * 0.028
            local ic = NewNode(pan, "IceBit" .. i,
                Vector3(math.cos(ang) * rr, 0.022, math.sin(ang) * rr))
            ic.rotation = Quaternion(i * 43, Vector3.UP) * Quaternion(18.0, Vector3.RIGHT)
            AddModel(ic, models_.iceChunk, materials_["kdIceCrystal"], false)
        end
    end
    return pan
end

local function BuildKitchenStockPans()
    local m = models_ --[[@as CachedFoodModels]]
    local baseY = CT + 0.020
    stockNodes_ = {
        clam = {},
        pepper = {},
        beef = {},
        tofu = {},
        prawn = {},
    }

    -- (1) 鲜活花甲碎冰盆 (最多 16 只真纹双瓣花甲 1:1 显隐)
    local clamPan = BuildColdPanShell(root_, "StockPanClam", Vector3(8.16, baseY, -6.62), 0.24, 0.24, "ice")
    for i = 1, 16 do
        local layer = (i <= 9) and 0 or 1
        local idx = (layer == 0) and (i - 1) or (i - 10)
        local col = idx % 3
        local row = math.floor(idx / 3)
        local ox = (col - 1) * 0.060 + ((row % 2 == 1) and 0.007 or -0.005)
        local oz = (row - 1) * 0.060 + ((layer == 1) and 0.012 or 0.0)
        local oy = 0.025 + layer * 0.021
        local openDeg = (i % 5 == 0) and 14.0 or 4.0
        local cn = SpawnRealisticClam(clamPan, "StockClam" .. i,
            Vector3(ox, oy, oz),
            Quaternion((i * 47) % 360, Vector3.UP),
            0.96, openDeg, false)
        stockNodes_.clam[i] = cn
    end

    -- (2) 鲜嫩黄牛肉盘 (最多 12 块雪花大理石纹厚切黄牛肉 1:1 显隐)
    local beefPan = BuildColdPanShell(root_, "StockPanBeef", Vector3(8.44, baseY, -6.62), 0.24, 0.24, "porcelain")
    for i = 1, 12 do
        local layer = (i <= 6) and 0 or 1
        local idx = (layer == 0) and (i - 1) or (i - 7)
        local col = idx % 3
        local row = math.floor(idx / 3)
        local ox = (col - 1) * 0.064 + ((layer == 1) and 0.008 or 0.0)
        local oz = (row - 0.5) * 0.088
        local oy = 0.030 + layer * 0.023
        local bn = NewNode(beefPan, "StockBeef" .. i, Vector3(ox, oy, oz))
        bn.rotation = Quaternion(((i * 19) % 24) - 12, Vector3.UP)
        AddModel(bn, m.beefCut, materials_["kdBeefRaw"], false)
        stockNodes_.beef[i] = bn
    end

    -- (3) 鲜活基围虾碎冰盆 (最多 12 只多节带须大基围虾 1:1 显隐)
    local prawnPan = BuildColdPanShell(root_, "StockPanPrawn", Vector3(8.72, baseY, -6.62), 0.24, 0.24, "ice")
    for i = 1, 12 do
        local layer = (i <= 6) and 0 or 1
        local idx = (layer == 0) and (i - 1) or (i - 7)
        local col = idx % 3
        local row = math.floor(idx / 3)
        local ox = (col - 1) * 0.062
        local oz = (row - 0.5) * 0.086 + ((layer == 1) and 0.010 or 0.0)
        local oy = 0.026 + layer * 0.018
        local pn = SpawnRealisticPrawn(prawnPan, "StockPrawn" .. i,
            Vector3(ox, oy, oz),
            Quaternion((i * 53) % 360, Vector3.UP),
            0.92, false)
        stockNodes_.prawn[i] = pn
    end

    -- (4) 青红小米椒竹篮 (最多 16 根弯尖带绿蒂红绿小米椒 1:1 显隐)
    local pepPan = BuildColdPanShell(root_, "StockPanPepper", Vector3(8.29, baseY, -6.96), 0.28, 0.24, "basket")
    for i = 1, 16 do
        local layer = (i <= 10) and 0 or 1
        local idx = (layer == 0) and (i - 1) or (i - 11)
        local col = idx % 5
        local row = math.floor(idx / 5)
        local ox = (col - 2) * 0.045 + ((layer == 1) and 0.018 or 0.0)
        local oz = (row - 0.5) * 0.074
        local oy = 0.024 + layer * 0.015
        local pn = SpawnRealisticPepper(pepPan, "StockPepper" .. i,
            Vector3(ox, oy, oz),
            Quaternion((i * 37) % 180 - 90, Vector3.UP),
            0.96, i % 3 ~= 0)
        stockNodes_.pepper[i] = pn
    end

    -- (5) 嫩豆腐青菜保鲜盆 (最多 12 份水嫩压布纹豆腐砖 + 真实玉白梗上海青 1:1 显隐)
    local tofuPan = BuildColdPanShell(root_, "StockPanTofu", Vector3(8.61, baseY, -6.96), 0.28, 0.24, "porcelain")
    for i = 1, 12 do
        local layer = (i <= 8) and 0 or 1
        local idx = (layer == 0) and (i - 1) or (i - 9)
        local col = idx % 4
        local row = math.floor(idx / 4)
        local ox = (col - 1.5) * 0.056 + ((layer == 1) and 0.016 or 0.0)
        local oz = (row - 0.5) * 0.074
        local oy = 0.028 + layer * 0.024
        if i % 3 == 0 then
            local vn = SpawnRealisticBokChoy(tofuPan, "StockTofu" .. i,
                Vector3(ox, oy - 0.004, oz),
                Quaternion((i * 41) % 360, Vector3.UP) * Quaternion(72.0, Vector3.RIGHT),
                0.86)
            stockNodes_.tofu[i] = vn
        else
            local tn = NewNode(tofuPan, "StockTofu" .. i, Vector3(ox, oy, oz))
            AddModel(tn, m.tofuBlock, materials_["kdTofu"], false)
            stockNodes_.tofu[i] = tn
        end
    end
end

--- 空闲态同步案板食材实体（库存为 0 时案板和配料碗同步变空，不再误导显示满盘食材）
local function SyncPrepStockVisuals()
    if prepCookingActive_ then
        return
    end
    if prepShownRecipe_ == "stirClam" then
        local pepCur = math.max(0, ShopEconomy.GetStock("pepper"))
        for i = 1, #prepWholePeppers_ do
            prepWholePeppers_[i]:SetDeepEnabled(i <= pepCur)
        end
        local clamCur = math.max(0, ShopEconomy.GetStock("clam"))
        for i = 1, #prepBowlClams_ do
            prepBowlClams_[i]:SetDeepEnabled(i <= clamCur)
        end
        for _, c in ipairs(prepPepperCuts_) do
            c:SetDeepEnabled(false)
        end
    elseif prepShownRecipe_ == "beefBallSoup" then
        local beefCur = math.max(0, ShopEconomy.GetStock("beef"))
        if prepBeefSlab_ ~= nil then
            prepBeefSlab_:SetDeepEnabled(beefCur > 0)
        end
        local tofuCur = math.max(0, ShopEconomy.GetStock("tofu"))
        for i = 1, #prepTofuItems_ do
            prepTofuItems_[i]:SetDeepEnabled(tofuCur > 0)
        end
    elseif prepShownRecipe_ == "prawnPorridge" then
        local prawnCur = math.max(0, ShopEconomy.GetStock("prawn"))
        for i = 1, #prepPrawnItems_ do
            prepPrawnItems_[i]:SetDeepEnabled(i <= prawnCur)
        end
    end
end

--- 按当前真实库存 1:1 同步 5 格冷鲜备料盆与空闲态案板食材的 3D 数量
function KitchenDishes3D.SyncStockVisuals()
    for key, nodes in pairs(stockNodes_) do
        local cur = math.max(0, ShopEconomy.GetStock(key))
        local vis = math.min(#nodes, cur)
        for i = 1, #nodes do
            nodes[i]:SetDeepEnabled(i <= vis)
        end
    end
    SyncPrepStockVisuals()
end

---@param active boolean
function KitchenDishes3D.SetCookingActive(active)
    prepCookingActive_ = active == true
end

-- ===== 2. 案板动态切配 / 捶肉 / 理虾道具 =====

---@param parent Node
---@param name string
---@return Node
local function BuildCleaverKnife(parent, name)
    local knife = NewNode(parent, name)
    local pb = PropBuilder.new()
    pb:Add("kdBladeSteel", ChamferBoxGeometry(0.006, 0.074, 0.165, 0.002):Translate(0, 0.037, 0))
    pb:Add("kdWoodHandle", CylinderGeometry(0.014, 0.016, 0.095, 12)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.058, 0.125))
    PropBuilder.Attach(knife, pb:Build(), materials_)
    return knife
end

local function BuildPrepProps()
    local m = models_ --[[@as CachedFoodModels]]
    local center = Vector3(7.50, BOARD_TOP, -9.58)

    -- --- (A) 爆炒花甲案板组：弯尖带蒂青红小米椒 + 真实6瓣大蒜 + 切碎圈 + 铁菜刀 + 花甲瓷盆 ---
    prepClamGroup_ = NewNode(root_, "PrepClamGroup", center)
    prepWholePeppers_ = {}
    for i = 1, 5 do
        local pepN = SpawnRealisticPepper(prepClamGroup_, "WholePep" .. i,
            Vector3(-0.08 + (i - 3) * 0.030, 0.010, -0.02 + (i % 2) * 0.022),
            Quaternion(84.0 + i * 5.0, Vector3.UP),
            1.12, i % 2 == 1)
        prepWholePeppers_[i] = pepN
    end
    -- 两头饱满 6 瓣白蒜
    for i = 1, 2 do
        local g = NewNode(prepClamGroup_, "Garlic" .. i, Vector3(0.05 + i * 0.042, 0.002, 0.06))
        g.rotation = Quaternion(i * 40, Vector3.UP)
        AddModel(g, m.garlicBulb, materials_["kdGarlic"], true)
    end
    -- 切碎的小米椒圈与蒜末
    prepPepperCuts_ = {}
    local cutM = CylinderGeometry(0.0075, 0.0075, 0.005, 10):ToModel()
    for i = 1, 18 do
        local ang = i * 2.15
        local r = 0.020 + (i % 5) * 0.012
        local c = NewNode(prepClamGroup_, "PepCut" .. i,
            Vector3(0.03 + math.cos(ang) * r, 0.004, -0.01 + math.sin(ang) * r))
        local mat = (i % 3 == 0) and materials_["kdPepperGreen"]
            or ((i % 3 == 1) and materials_["kdPepperRed"] or materials_["kdGarlic"])
        AddModel(c, cutM, mat, false)
        c:SetDeepEnabled(false)
        prepPepperCuts_[i] = c
    end
    -- 案板右后方花甲备料大瓷碗
    local clamBowl = NewNode(prepClamGroup_, "PrepClamBowl", Vector3(0.18, 0.0, -0.10))
    local cb = PropBuilder.new()
    cb:Add("porcelainW", LatheGeometry({
        Vector2(0.0, 0.0), Vector2(0.068, 0.0), Vector2(0.095, 0.045),
        Vector2(0.090, 0.050), Vector2(0.064, 0.012), Vector2(0.0, 0.012),
    }, 20))
    PropBuilder.Attach(clamBowl, cb:Build(), materials_)
    prepBowlClams_ = {}
    for i = 1, 7 do
        local ang = i * 2.3
        local r = (i == 1) and 0.0 or 0.046
        local cn = SpawnRealisticClam(clamBowl, "BowlClam" .. i,
            Vector3(math.cos(ang) * r, 0.028 + (i % 2) * 0.010, math.sin(ang) * r),
            Quaternion(i * 55, Vector3.UP),
            0.94, 8.0, false)
        prepBowlClams_[i] = cn
    end
    prepClamKnife_ = BuildCleaverKnife(prepClamGroup_, "PrepClamKnife")
    prepClamKnife_.position = Vector3(0.04, 0.025, 0.02)
    prepClamKnife_.rotation = Quaternion(-12.0, Vector3.UP)
    prepClamGroup_:SetDeepEnabled(false)

    -- --- (B) 手打潮汕牛肉丸汤案板组：顶级雪花黄牛肉大块(捶打切换肉糜贴图!) + 双铁槌 + 豆腐青菜小碗 ---
    prepBeefGroup_ = NewNode(root_, "PrepBeefGroup", center)
    prepBeefSlab_ = NewNode(prepBeefGroup_, "PrepBeefSlab", Vector3(-0.02, 0.028, 0.01))
    prepBeefSlabSM_ = AddModel(prepBeefSlab_, m.beefSlab, materials_["kdBeefRaw"], true)

    -- 豆腐 + 真实上海青配料小碗
    local tofuBowl = NewNode(prepBeefGroup_, "PrepTofuBowl", Vector3(0.20, 0.0, -0.09))
    local tb = PropBuilder.new()
    tb:Add("porcelainW", LatheGeometry({
        Vector2(0.0, 0.0), Vector2(0.062, 0.0), Vector2(0.086, 0.046),
        Vector2(0.080, 0.048), Vector2(0.056, 0.012), Vector2(0.0, 0.012),
    }, 20))
    PropBuilder.Attach(tofuBowl, tb:Build(), materials_)
    prepTofuItems_ = {}
    for i = 1, 4 do
        local ax = ((i % 2) - 0.5) * 0.046
        local az = (math.floor((i - 1) / 2) - 0.5) * 0.046
        local tbn = NewNode(tofuBowl, "PrepTofuBlock" .. i, Vector3(ax, 0.042, az))
        tbn.scale = Vector3(0.75, 0.85, 0.75)
        AddModel(tbn, m.tofuBlock, materials_["kdTofu"], false)
        prepTofuItems_[#prepTofuItems_ + 1] = tbn
    end
    local bcN = SpawnRealisticBokChoy(tofuBowl, "PrepBokChoy", Vector3(0.036, 0.048, 0.028),
        Quaternion(25.0, Vector3.UP) * Quaternion(55.0, Vector3.RIGHT), 0.90)
    prepTofuItems_[#prepTofuItems_ + 1] = bcN

    -- 双手打牛肉方形大铁槌
    local function BuildMallet(mName)
        local ml = NewNode(prepBeefGroup_, mName)
        local mp = PropBuilder.new()
        mp:Add("kdBladeSteel", ChamferBoxGeometry(0.032, 0.034, 0.140, 0.004):Translate(0, 0.020, -0.050))
        mp:Add("kdWoodHandle", CylinderGeometry(0.012, 0.014, 0.125, 10)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.020, 0.080))
        PropBuilder.Attach(ml, mp:Build(), materials_)
        return ml
    end
    prepBeefMalletL_ = BuildMallet("PrepBeefMalletL")
    prepBeefMalletL_.position = Vector3(-0.11, 0.065, 0.06)
    prepBeefMalletL_.rotation = Quaternion(14.0, Vector3.UP)
    prepBeefMalletR_ = BuildMallet("PrepBeefMalletR")
    prepBeefMalletR_.position = Vector3(0.09, 0.065, 0.06)
    prepBeefMalletR_.rotation = Quaternion(-14.0, Vector3.UP)
    prepBeefGroup_:SetDeepEnabled(false)

    -- --- (C) 鲜虾砂锅粥案板组：6 只多节带须大基围虾 + 姜片碟 + 菜刀 ---
    prepPrawnGroup_ = NewNode(root_, "PrepPrawnGroup", center)
    prepPrawnItems_ = {}
    for i = 1, 6 do
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        local pn = SpawnRealisticPrawn(prepPrawnGroup_, "PrepPrawn" .. i,
            Vector3(-0.10 + col * 0.085, 0.012, -0.04 + row * 0.072),
            Quaternion(20.0 + i * 18.0, Vector3.UP),
            1.15, false)
        prepPrawnItems_[i] = pn
    end
    local gingerDish = NewNode(prepPrawnGroup_, "PrepGingerDish", Vector3(0.20, 0.0, -0.08))
    local gb = PropBuilder.new()
    gb:Add("porcelainW", CylinderGeometry(0.062, 0.048, 0.016, 18):Translate(0, 0.008, 0))
    for i = 1, 4 do
        gb:Add("kdGinger", CylinderGeometry(0.016, 0.016, 0.004, 10)
            :Translate((i - 2.5) * 0.014, 0.018 + (i % 2) * 0.003, ((i % 2) - 0.5) * 0.014))
    end
    PropBuilder.Attach(gingerDish, gb:Build(), materials_)
    prepPrawnKnife_ = BuildCleaverKnife(prepPrawnGroup_, "PrepPrawnKnife")
    prepPrawnKnife_.position = Vector3(0.06, 0.025, 0.06)
    prepPrawnKnife_.rotation = Quaternion(-25.0, Vector3.UP)
    prepPrawnGroup_:SetDeepEnabled(false)
end

-- ===== 3. 左灶炒锅 · 爆炒花甲锅内动态组 =====

---@param r number
---@return number
local function WokSurfaceY(r)
    return 0.024 + (r / 0.218) * (r / 0.218) * 0.068
end

local function BuildWokClamGroup()
    if wokNode_ == nil then
        return
    end
    -- 炝锅浓香蒜蓉辣椒红油汁底（贴真实 chili_oil_sauce 高清纹理）
    wokClamOilNode_ = NewNode(wokNode_, "WokClamOil", Vector3(0, 0.032, 0))
    AddModel(wokClamOilNode_, CylinderGeometry(0.145, 0.105, 0.008, 26):ToModel(),
        materials_["kdChiliOil"], false)
    wokClamOilNode_:SetDeepEnabled(false)

    -- 22 只双瓣可开合高仿真纹理花甲
    wokClams_ = {}
    for i = 1, 22 do
        local f = (i - 0.5) / 22
        local r = 0.024 + math.sqrt(f) * 0.125
        local ang = i * 2.39996
        local bx = math.cos(ang) * r
        local bz = math.sin(ang) * r
        local by = WokSurfaceY(r) + 0.010 + (i % 3) * 0.005
        local basePos = Vector3(bx, by, bz)
        local startPos = Vector3(-0.46 + (i % 5) * 0.03, 0.28 + (i % 4) * 0.03, -0.05 + (i % 3) * 0.04)
        local baseRot = Quaternion((i * 61) % 360, Vector3.UP)
        local sc = 0.92 + (i % 3) * 0.08
        local cn, lid, botSM, topSM = SpawnRealisticClam(wokNode_, "WokClam" .. i, basePos, baseRot, sc, 0.0, false)
        cn:SetDeepEnabled(false)
        wokClams_[i] = {
            node = cn,
            lid = lid,
            botSM = botSM,
            topSM = topSM,
            base = basePos,
            startLocal = startPos,
            baseRot = baseRot,
            openAt = 0.15 + ((i - 1) / 22.0) * 0.72,
            maxOpen = 40.0 + (i % 4) * 5.0,
            spin = 150.0 + (i % 5) * 38.0,
            jump = 0.11 + (i % 4) * 0.025,
            phase = (i % 6) * 0.04,
            scale = sc,
        }
    end

    wokPepperBits_ = {}
    local bitM = CylinderGeometry(0.0085, 0.0085, 0.006, 10):ToModel()
    for i = 1, 10 do
        local ang = i * 2.5
        local r = 0.035 + (i % 4) * 0.028
        local bx, bz = math.cos(ang) * r, math.sin(ang) * r
        local basePos = Vector3(bx, WokSurfaceY(r) + 0.022, bz)
        local bn = NewNode(wokNode_, "WokClamPep" .. i, basePos)
        local mat = (i % 3 == 0) and materials_["kdPepperGreen"]
            or ((i % 3 == 1) and materials_["kdPepperRed"] or materials_["kdGarlic"])
        AddModel(bn, bitM, mat, false)
        bn:SetDeepEnabled(false)
        wokPepperBits_[i] = {
            node = bn,
            base = basePos,
            startLocal = Vector3(-0.36, 0.24, 0.04),
            phase = i * 0.05,
            jump = 0.14 + (i % 3) * 0.02,
        }
    end
end

-- ===== 4. 右灶 · 动态互动不锈钢大汤锅 =====

local function BuildInteractivePot()
    local m = models_ --[[@as CachedFoodModels]]
    potRoot_ = NewNode(root_, "CookInteractivePot", POT_BASE)

    -- 锅身 + 双耳
    local pb = PropBuilder.new()
    pb:Add("cookPotSteel", LatheGeometry({
        Vector2(0.0, 0.015), Vector2(0.168, 0.015), Vector2(0.180, 0.030),
        Vector2(0.195, 0.255), Vector2(0.200, 0.262), Vector2(0.190, 0.268),
        Vector2(0.184, 0.255), Vector2(0.170, 0.045), Vector2(0.100, 0.032),
        Vector2(0.0, 0.032),
    }, 28))
    for _, sx in ipairs({ -0.205, 0.205 }) do
        pb:Add("ktDark", ChamferBoxGeometry(0.050, 0.032, 0.10, 0.008):Translate(sx, 0.205, 0))
    end
    PropBuilder.Attach(potRoot_, pb:Build(), materials_)

    -- 可动锅盖
    potLidNode_ = NewNode(potRoot_, "PotLid", Vector3(0, 0.276, 0))
    local lb = PropBuilder.new()
    lb:Add("cookPotSteel", CylinderGeometry(0.198, 0.204, 0.022, 24))
    lb:Add("cookPotSteel", TorusGeometry(0.198, 0.008, 6, 24)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.011, 0))
    lb:Add("ktDark", SphereGeometry(0.032, 12, 8):Translate(0, 0.035, 0))
    PropBuilder.Attach(potLidNode_, lb:Build(), materials_)

    -- 右灶燃气火圈（半径贴近汤锅底沿，确保蓝橙旺火清晰可见）
    potFlameNode_ = NewNode(root_, "PotFlame", Vector3(POT_BASE.x, POT_BASE.y - 0.008, STOVE_Z))
    AddModel(potFlameNode_, TorusGeometry(0.148, 0.013, 6, 24)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):ToModel(),
        materials_["cookFlameBlue"], false)
    local tongueM = SphereGeometry(0.022, 8, 6):Scale(0.68, 1.65, 0.68):Translate(0, 0.018, 0):ToModel()
    potFlameTongues_ = {}
    for i = 1, 12 do
        local a = (i - 1) / 12 * math.pi * 2
        local tn = NewNode(potFlameNode_, "PotFlameT" .. i,
            Vector3(math.cos(a) * 0.156, 0.006, math.sin(a) * 0.156))
        AddModel(tn, tongueM, materials_["cookFlameOrange"], false)
        potFlameTongues_[i] = tn
    end
    potFlameNode_:SetDeepEnabled(false)

    -- 动态汤面 / 粥面
    potLiquidNode_ = NewNode(potRoot_, "PotLiquid", Vector3(0, 0.196, 0))
    potLiquidSM_ = AddModel(potLiquidNode_, CylinderGeometry(0.178, 0.172, 0.016, 28):ToModel(),
        materials_["kdBrothSoup"], false)
    potLiquidNode_:SetDeepEnabled(false)

    -- 沸腾汤泡
    potBubbles_ = {}
    local bubM = SphereGeometry(0.010, 8, 6):Scale(1.0, 0.55, 1.0):ToModel()
    for i = 1, 8 do
        local a = i * 2.1
        local r = 0.035 + (i % 4) * 0.032
        local bp = Vector3(math.cos(a) * r, 0.206, math.sin(a) * r)
        local bn = NewNode(potRoot_, "PotBubble" .. i, bp)
        AddModel(bn, bubM, materials_["kdBubble"], false)
        bn:SetDeepEnabled(false)
        potBubbles_[i] = { node = bn, base = bp, phase = i * 0.78 }
    end

    -- 锅内潮汕手打牛肉丸（12 颗，全覆真实气孔筋丝牛肉丸 PBR 贴图）
    potMeatballs_ = {}
    for i = 1, 12 do
        local a = i * 2.39996
        local r = 0.024 + math.sqrt((i - 0.5) / 12.0) * 0.118
        local bp = Vector3(math.cos(a) * r, 0.202, math.sin(a) * r)
        local batch = math.floor((i - 1) / 4) + 1
        local bn = NewNode(potRoot_, "PotMeatball" .. i, bp)
        bn.rotation = Quaternion((i * 73) % 360, Vector3.UP)
        AddModel(bn, m.meatball, materials_["kdMeatball"], false)
        bn:SetDeepEnabled(false)
        potMeatballs_[i] = {
            node = bn,
            base = bp,
            batch = batch,
            dropStart = Vector3(bp.x * 0.5, 0.44 + (i % 4) * 0.035, bp.z * 0.5),
            phase = i * 0.65,
            dropped = false,
        }
    end

    -- 锅内水嫩豆腐丁 + 真实带叶脉上海青
    potTofuBits_ = {}
    for i = 1, 10 do
        local a = i * 1.9 + 0.5
        local r = 0.045 + (i % 3) * 0.036
        local bp = Vector3(math.cos(a) * r, 0.203, math.sin(a) * r)
        local tn
        if i <= 6 then
            tn = NewNode(potRoot_, "PotTofuBit" .. i, bp)
            tn.scale = Vector3(0.55, 0.68, 0.55)
            AddModel(tn, m.tofuBlock, materials_["kdTofu"], false)
        else
            tn = SpawnRealisticBokChoy(potRoot_, "PotTofuBit" .. i, bp,
                Quaternion(i * 65, Vector3.UP) * Quaternion(74.0, Vector3.RIGHT), 0.72)
        end
        tn:SetDeepEnabled(false)
        potTofuBits_[i] = { node = tn, base = bp, phase = i * 0.9 }
    end

    -- 锅内多节带须大基围虾（8 只，熬煮时整只虾身+尾扇同步从青透生虾转橙红白纹熟虾！）
    potPrawns_ = {}
    for i = 1, 8 do
        local a = (i - 1) / 8 * math.pi * 2 + 0.3
        local r = 0.072 + (i % 2) * 0.036
        local bp = Vector3(math.cos(a) * r, 0.205, math.sin(a) * r)
        local rot = Quaternion(math.deg(a) + 90.0, Vector3.UP)
        local pn, bodySM, tailSM = SpawnRealisticPrawn(potRoot_, "PotPrawn" .. i, bp, rot, 1.05, false)
        pn:SetDeepEnabled(false)
        potPrawns_[i] = {
            node = pn,
            bodySM = bodySM,
            tailSM = tailSM,
            base = bp,
            startLocal = Vector3(-0.32 + (i % 3) * 0.04, 0.42 + (i % 4) * 0.03, 0.02),
            baseRot = rot,
            phase = i * 0.82,
        }
    end

    -- 大木勺（严格收在锅腔内零穿壁）
    potLadleNode_ = NewNode(potRoot_, "PotLadle", Vector3(0.04, 0.24, 0.0))
    local sp = PropBuilder.new()
    sp:Add("kdWoodHandle", CylinderGeometry(0.008, 0.010, 0.28, 10)
        :ApplyQuaternion(Quaternion(14.0, Vector3.FORWARD)):Translate(0.032, 0.115, 0))
    sp:Add("kdWoodHandle", SphereGeometry(0.034, 12, 8):Scale(1.12, 0.45, 0.92):Translate(-0.004, -0.016, 0))
    PropBuilder.Attach(potLadleNode_, sp:Build(), materials_)
    potLadleNode_:SetDeepEnabled(false)

    if buildSteamFn_ ~= nil then
        potSteam_ = buildSteamFn_(root_, "PotSteam",
            Vector3(POT_BASE.x, POT_RIM_Y + 0.02, STOVE_Z), 12, 0.095, 0.48)
    end
end

-- ===== 5. 出餐成品 3D 摆盘（3 款高清纹理高仿真招牌菜） =====

---@param recipeId string
---@param spot Vector3
---@param parent? Node
---@return Node, table[]
function KitchenDishes3D.CreateServedDish(recipeId, spot, parent)
    local m = models_ --[[@as CachedFoodModels]]
    local node = NewNode(parent or root_, "Served_" .. recipeId, spot)
    local pb = PropBuilder.new()

    if recipeId == "stirClam" then
        -- 爆炒花甲大白瓷深盘 + 蒜蓉红油高清汁底
        pb:Add("porcelainW", CylinderGeometry(0.170, 0.120, 0.024, 28):Translate(0, 0.012, 0))
        pb:Add("porcelainW", TorusGeometry(0.168, 0.009, 8, 28)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.024, 0))
        pb:Add("kdChiliOil", CylinderGeometry(0.136, 0.116, 0.006, 26):Translate(0, 0.024, 0))
        PropBuilder.Attach(node, pb:Build(), materials_)
        -- 14 只大张口酱香真贝壳纹花甲 + 肥美橘黄蛤肉舌尖
        for i = 1, 14 do
            local a = i * 2.39996
            local r = 0.018 + math.sqrt((i - 0.5) / 14.0) * 0.106
            local cx, cz = math.cos(a) * r, math.sin(a) * r
            local cy = 0.030 + (1.0 - r / 0.12) * 0.024
            SpawnRealisticClam(node, "ServedClam" .. i,
                Vector3(cx, cy, cz),
                Quaternion((i * 55) % 360, Vector3.UP),
                0.96, 44.0, true)
        end
        -- 红绿小米椒圈与葱花
        local cutM = CylinderGeometry(0.007, 0.007, 0.005, 8):ToModel()
        for i = 1, 10 do
            local a = i * 1.85
            local r = 0.028 + (i % 4) * 0.024
            local mat = (i % 3 == 0) and materials_["kdPepperGreen"]
                or ((i % 3 == 1) and materials_["kdPepperRed"] or materials_["ktScallion"])
            local cn = NewNode(node, "ServedPep" .. i, Vector3(math.cos(a) * r, 0.058, math.sin(a) * r))
            AddModel(cn, cutM, mat, false)
        end

    elseif recipeId == "beefBallSoup" then
        -- 青花大汤碗 + 奶白清汤 + 白瓷汤勺
        pb:Add("porcelainW", LatheGeometry({
            Vector2(0.0, 0.0), Vector2(0.072, 0.0), Vector2(0.128, 0.048),
            Vector2(0.146, 0.095), Vector2(0.140, 0.098), Vector2(0.120, 0.052),
            Vector2(0.068, 0.014), Vector2(0.0, 0.014),
        }, 28))
        pb:Add("kdBowlBlue", TorusGeometry(0.143, 0.005, 6, 28)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.092, 0))
        pb:Add("kdBowlBlue", TorusGeometry(0.132, 0.004, 6, 24)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.068, 0))
        pb:Add("kdBrothSoup", CylinderGeometry(0.128, 0.114, 0.012, 26):Translate(0, 0.074, 0))
        pb:Add("porcelainW", ChamferBoxGeometry(0.016, 0.006, 0.115, 0.002)
            :ApplyQuaternion(Quaternion(-28.0, Vector3.RIGHT))
            :Translate(0.08, 0.105, 0.06))
        PropBuilder.Attach(node, pb:Build(), materials_)
        -- 6 颗真实气孔筋丝潮汕牛肉丸
        for i = 1, 6 do
            local a = (i - 1) / 6 * math.pi * 2 + 0.25
            local r = (i == 1) and 0.012 or 0.062
            local bn = NewNode(node, "ServedBall" .. i, Vector3(math.cos(a) * r, 0.084, math.sin(a) * r))
            bn.rotation = Quaternion(i * 67, Vector3.UP)
            AddModel(bn, m.meatball, materials_["kdMeatball"], false)
        end
        -- 4 块水嫩纹理豆腐丁 + 3 棵真实上海青
        for i = 1, 4 do
            local a = (i - 1) * 1.57 + 0.7
            local tn = NewNode(node, "ServedTofu" .. i, Vector3(math.cos(a) * 0.076, 0.082, math.sin(a) * 0.076))
            tn.scale = Vector3(0.54, 0.65, 0.54)
            AddModel(tn, m.tofuBlock, materials_["kdTofu"], false)
        end
        for i = 1, 3 do
            local a = i * 2.1
            SpawnRealisticBokChoy(node, "ServedVeg" .. i,
                Vector3(math.cos(a) * 0.048, 0.082, math.sin(a) * 0.048),
                Quaternion(i * 120, Vector3.UP) * Quaternion(72.0, Vector3.RIGHT), 0.74)
        end

    else
        -- 鲜虾瓦煲砂锅海鲜粥：赤褐双耳陶土砂锅 + 广式金油海鲜粥面高清纹理 + 5 只橙红带须大基围虾花环
        pb:Add("kdClayDark", CylinderGeometry(0.115, 0.105, 0.022, 24):Translate(0, 0.011, 0))
        pb:Add("kdClayPot", LatheGeometry({
            Vector2(0.0, 0.018), Vector2(0.118, 0.018), Vector2(0.144, 0.058),
            Vector2(0.140, 0.102), Vector2(0.148, 0.112), Vector2(0.136, 0.114),
            Vector2(0.128, 0.098), Vector2(0.106, 0.032), Vector2(0.0, 0.032),
        }, 28))
        for _, sx in ipairs({ -0.148, 0.148 }) do
            pb:Add("kdClayPot", ChamferBoxGeometry(0.036, 0.020, 0.056, 0.006):Translate(sx, 0.092, 0))
        end
        pb:Add("kdPorridgeRich", CylinderGeometry(0.128, 0.120, 0.014, 28):Translate(0, 0.092, 0))
        for i = 1, 8 do
            local a = i * 2.2
            local r = 0.020 + (i % 3) * 0.024
            local mat = (i % 2 == 0) and "ktScallion" or "kdGinger"
            pb:Add(mat, ChamferBoxGeometry(0.010, 0.004, 0.006, 0.001)
                :Translate(math.cos(a) * r, 0.106, math.sin(a) * r))
        end
        PropBuilder.Attach(node, pb:Build(), materials_)
        -- 5 只完整橙红白节纹大基围虾花环（带尾扇、黑眼与虾须！）
        for i = 1, 5 do
            local a = (i - 1) / 5 * math.pi * 2
            local cx, cz = math.cos(a) * 0.064, math.sin(a) * 0.064
            SpawnRealisticPrawn(node, "ServedPrawn" .. i,
                Vector3(cx, 0.101, cz),
                Quaternion(math.deg(a) + 90.0, Vector3.UP),
                0.96, true)
        end
    end

    local puffs = {}
    if buildSteamFn_ ~= nil and setSteamFn_ ~= nil then
        puffs = buildSteamFn_(node, "ServedSteam_" .. recipeId, Vector3(0, 0.11, 0), 5, 0.040, 0.32)
        setSteamFn_(puffs, true)
    end
    return node, puffs
end

-- ===== 状态控制接口（供 FriedRice 主状态机驱动） =====

---@param recipeId string
function KitchenDishes3D.ShowPrepForRecipe(recipeId)
    prepShownRecipe_ = recipeId
    if prepClamGroup_ ~= nil then
        prepClamGroup_:SetDeepEnabled(recipeId == "stirClam")
    end
    if prepBeefGroup_ ~= nil then
        prepBeefGroup_:SetDeepEnabled(recipeId == "beefBallSoup")
    end
    if prepPrawnGroup_ ~= nil then
        prepPrawnGroup_:SetDeepEnabled(recipeId == "prawnPorridge")
    end
    SyncPrepStockVisuals()
end

---@param selectedRecipeId string
function KitchenDishes3D.ResetAll(selectedRecipeId)
    for _, c in ipairs(prepPepperCuts_) do
        c:SetDeepEnabled(false)
    end
    if prepBeefSlab_ ~= nil then
        prepBeefSlab_.scale = Vector3(1.0, 1.0, 1.0)
        prepBeefSlab_.position = Vector3(-0.02, 0.028, 0.01)
    end
    if prepBeefSlabSM_ ~= nil then
        prepBeefSlabSM_.material = materials_["kdBeefRaw"]
    end
    if prepClamKnife_ ~= nil then
        prepClamKnife_.position = Vector3(0.04, 0.025, 0.02)
        prepClamKnife_.rotation = Quaternion(-12.0, Vector3.UP)
    end
    if prepBeefMalletL_ ~= nil then
        prepBeefMalletL_.position = Vector3(-0.11, 0.065, 0.06)
        prepBeefMalletL_.rotation = Quaternion(14.0, Vector3.UP)
    end
    if prepBeefMalletR_ ~= nil then
        prepBeefMalletR_.position = Vector3(0.09, 0.065, 0.06)
        prepBeefMalletR_.rotation = Quaternion(-14.0, Vector3.UP)
    end
    if prepPrawnKnife_ ~= nil then
        prepPrawnKnife_.position = Vector3(0.06, 0.025, 0.06)
        prepPrawnKnife_.rotation = Quaternion(-25.0, Vector3.UP)
    end
    for i, pn in ipairs(prepPrawnItems_) do
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        pn.position = Vector3(-0.10 + col * 0.085, 0.012, -0.04 + row * 0.072)
        pn.scale = Vector3(1.15, 1.15, 1.15)
    end

    if wokClamOilNode_ ~= nil then
        wokClamOilNode_:SetDeepEnabled(false)
    end
    for _, cl in ipairs(wokClams_) do
        cl.node:SetDeepEnabled(false)
        cl.node.position = cl.base
        cl.node.rotation = cl.baseRot
        cl.node.scale = Vector3(cl.scale, cl.scale, cl.scale)
        cl.lid.rotation = Quaternion.IDENTITY
        cl.botSM.material = materials_["kdClamShell"]
        cl.topSM.material = materials_["kdClamShell"]
    end
    for _, pb in ipairs(wokPepperBits_) do
        pb.node:SetDeepEnabled(false)
        pb.node.position = pb.base
    end

    potActive_ = false
    potMode_ = ""
    potLidOpen_ = 0.0
    potLadleT_ = -1.0
    potCookProgress_ = 0.0
    if potLidNode_ ~= nil then
        potLidNode_.position = Vector3(0, 0.276, 0)
        potLidNode_.rotation = Quaternion.IDENTITY
    end
    if potFlameNode_ ~= nil then
        potFlameNode_:SetDeepEnabled(false)
    end
    if potLiquidNode_ ~= nil then
        potLiquidNode_:SetDeepEnabled(false)
    end
    if potLadleNode_ ~= nil then
        potLadleNode_:SetDeepEnabled(false)
    end
    for _, b in ipairs(potBubbles_) do
        b.node:SetDeepEnabled(false)
    end
    for _, mb in ipairs(potMeatballs_) do
        mb.dropped = false
        mb.node:SetDeepEnabled(false)
        mb.node.position = mb.base
    end
    for _, tb in ipairs(potTofuBits_) do
        tb.node:SetDeepEnabled(false)
    end
    for _, pr in ipairs(potPrawns_) do
        pr.node:SetDeepEnabled(false)
        pr.node.position = pr.base
        pr.node.rotation = pr.baseRot
        pr.bodySM.material = materials_["kdPrawnRaw"]
        pr.tailSM.material = materials_["kdPrawnRaw"]
    end
    if setSteamFn_ ~= nil then
        setSteamFn_(potSteam_, false)
    end

    KitchenDishes3D.ShowPrepForRecipe(selectedRecipeId)
end

---@param recipeId string
---@param t number
---@param done integer
---@param need integer
function KitchenDishes3D.UpdatePrepAnim(recipeId, t, done, need)
    local strike = math.sin(math.min(1.0, t) * math.pi)
    if recipeId == "stirClam" then
        if prepClamKnife_ ~= nil then
            local chopY = 0.016 + 0.145 * (1.0 - strike)
            local xOff = -0.05 + (done / math.max(1, need)) * 0.11
            prepClamKnife_.position = Vector3(xOff, chopY, 0.01)
            prepClamKnife_.rotation = Quaternion(-12.0, Vector3.UP)
                * Quaternion(-22.0 * (1.0 - strike), Vector3.RIGHT)
        end
        local targetCuts = math.floor(((done + (t >= 0.45 and 1 or 0)) / math.max(1, need)) * #prepPepperCuts_)
        for i = 1, #prepPepperCuts_ do
            prepPepperCuts_[i]:SetDeepEnabled(i <= targetCuts)
        end
    elseif recipeId == "beefBallSoup" then
        local isLeft = (done % 2 == 0)
        local activeM = isLeft and prepBeefMalletL_ or prepBeefMalletR_
        local idleM = isLeft and prepBeefMalletR_ or prepBeefMalletL_
        if activeM ~= nil then
            local hitY = 0.036 + 0.16 * (1.0 - strike)
            activeM.position = Vector3(isLeft and -0.05 or 0.03, hitY, 0.02)
            activeM.rotation = Quaternion(isLeft and 8.0 or -8.0, Vector3.UP)
                * Quaternion(-35.0 * (1.0 - strike), Vector3.RIGHT)
        end
        if idleM ~= nil then
            idleM.position = Vector3(isLeft and 0.11 or -0.13, 0.12, 0.06)
        end
        if prepBeefSlab_ ~= nil then
            local prog = math.min(1.0, (done + math.min(1.0, t * 1.4)) / math.max(1, need))
            local squash = (t >= 0.35 and t <= 0.65) and 0.22 * math.sin((t - 0.35) / 0.30 * math.pi) or 0.0
            local sx = 1.0 + 0.32 * prog + squash * 0.45
            local sy = math.max(0.46, 1.0 - 0.36 * prog - squash)
            local sz = 1.0 + 0.28 * prog + squash * 0.45
            prepBeefSlab_.scale = Vector3(sx, sy, sz)
            -- 捶打过半，雪花牛肉块实时转变为丝丝粉嫩手打潮汕牛肉糜纹理！
            if prepBeefSlabSM_ ~= nil and prog >= 0.48 then
                prepBeefSlabSM_.material = materials_["kdBeefPaste"]
            end
        end
    elseif recipeId == "prawnPorridge" then
        if prepPrawnKnife_ ~= nil then
            local sliceY = 0.018 + 0.11 * (1.0 - strike)
            local xOff = -0.09 + (done / math.max(1, need)) * 0.18
            prepPrawnKnife_.position = Vector3(xOff, sliceY, 0.01)
            prepPrawnKnife_.rotation = Quaternion(-18.0, Vector3.UP)
                * Quaternion(-18.0 * (1.0 - strike), Vector3.RIGHT)
        end
        local idx1 = math.min(#prepPrawnItems_, done * 2 + 1)
        local idx2 = math.min(#prepPrawnItems_, done * 2 + 2)
        local pulse = 1.15 + 0.14 * strike
        if prepPrawnItems_[idx1] ~= nil then
            prepPrawnItems_[idx1].scale = Vector3(pulse, pulse, pulse)
        end
        if prepPrawnItems_[idx2] ~= nil then
            prepPrawnItems_[idx2].scale = Vector3(pulse, pulse, pulse)
        end
    end
end

-- ===== 左灶花甲炒锅驱动 =====

---@param t number
function KitchenDishes3D.UpdateClamHeat(t)
    if wokClamOilNode_ ~= nil then
        wokClamOilNode_:SetDeepEnabled(true)
        local sc = 0.35 + 0.65 * math.min(1.0, t * 1.4)
        wokClamOilNode_.scale = Vector3(sc, 1.0, sc)
    end
    for _, pb in ipairs(wokPepperBits_) do
        pb.node:SetDeepEnabled(t >= 0.35)
        if t >= 0.35 then
            local lt = math.min(1.0, (t - 0.35) / 0.60)
            local x = pb.startLocal.x + (pb.base.x - pb.startLocal.x) * lt
            local z = pb.startLocal.z + (pb.base.z - pb.startLocal.z) * lt
            local y = pb.startLocal.y + (pb.base.y - pb.startLocal.y) * lt + 0.12 * math.sin(lt * math.pi)
            pb.node.position = Vector3(x, y, z)
        end
    end
end

---@param t number
function KitchenDishes3D.UpdateClamLoad(t)
    for _, cl in ipairs(wokClams_) do
        cl.node:SetDeepEnabled(true)
        local lt = math.max(0.0, math.min(1.0, (t - cl.phase) / math.max(0.25, 1.0 - cl.phase)))
        local x = cl.startLocal.x + (cl.base.x - cl.startLocal.x) * lt
        local z = cl.startLocal.z + (cl.base.z - cl.startLocal.z) * lt
        local y = cl.startLocal.y + (cl.base.y - cl.startLocal.y) * lt + 0.14 * math.sin(lt * math.pi)
        cl.node.position = Vector3(x, y, z)
        cl.node.rotation = cl.baseRot * Quaternion(lt * 180.0, Vector3.RIGHT)
    end
end

---@param tossProgress number
---@param cookProgress number
function KitchenDishes3D.UpdateClamToss(tossProgress, cookProgress)
    local arc = math.sin(math.max(0.0, math.min(1.0, tossProgress)) * math.pi)
    for _, cl in ipairs(wokClams_) do
        cl.node:SetDeepEnabled(true)
        cl.node.position = Vector3(cl.base.x, cl.base.y + cl.jump * arc, cl.base.z)
        cl.node.rotation = cl.baseRot * Quaternion(arc * cl.spin, Vector3.RIGHT)
        local openRatio = math.max(0.0, math.min(1.0, (cookProgress - cl.openAt) / 0.25))
        cl.lid.rotation = Quaternion(-cl.maxOpen * openRatio, Vector3.RIGHT)
        if openRatio >= 0.4 then
            cl.botSM.material = materials_["kdClamCooked"]
            cl.topSM.material = materials_["kdClamCooked"]
        end
    end
    for _, pb in ipairs(wokPepperBits_) do
        pb.node:SetDeepEnabled(true)
        pb.node.position = Vector3(pb.base.x, pb.base.y + pb.jump * arc, pb.base.z)
    end
end

---@param cookProgress number
function KitchenDishes3D.SettleClams(cookProgress)
    for _, cl in ipairs(wokClams_) do
        cl.node.position = cl.base
        cl.node.rotation = cl.baseRot
        local openRatio = math.max(0.0, math.min(1.0, (cookProgress - cl.openAt) / 0.25))
        cl.lid.rotation = Quaternion(-cl.maxOpen * openRatio, Vector3.RIGHT)
        if openRatio >= 0.4 then
            cl.botSM.material = materials_["kdClamCooked"]
            cl.topSM.material = materials_["kdClamCooked"]
        end
    end
    for _, pb in ipairs(wokPepperBits_) do
        pb.node.position = pb.base
    end
end

---@param t number
function KitchenDishes3D.UpdateClamPlating(t)
    local sc = math.max(0.02, 1.0 - t)
    for _, cl in ipairs(wokClams_) do
        cl.node.scale = Vector3(cl.scale * sc, cl.scale * sc, cl.scale * sc)
    end
    if wokClamOilNode_ ~= nil and t >= 0.85 then
        wokClamOilNode_:SetDeepEnabled(false)
    end
end

-- ===== 右灶汤锅驱动 =====

---@param recipeId "beefBallSoup"|"prawnPorridge"
function KitchenDishes3D.StartPotHeat(recipeId)
    potActive_ = true
    potMode_ = recipeId
    potCookProgress_ = 0.0
    if potFlameNode_ ~= nil then
        potFlameNode_:SetDeepEnabled(true)
    end
    if potLiquidNode_ ~= nil and potLiquidSM_ ~= nil then
        potLiquidNode_:SetDeepEnabled(true)
        potLiquidSM_.material = (recipeId == "beefBallSoup")
            and materials_["kdBrothSoup"] or materials_["kdPorridgeRaw"]
        potLiquidNode_.scale = Vector3(0.45, 1.0, 0.45)
    end
    for _, b in ipairs(potBubbles_) do
        b.node:SetDeepEnabled(true)
    end
    if setSteamFn_ ~= nil then
        setSteamFn_(potSteam_, true)
    end
end

---@param t number
function KitchenDishes3D.UpdatePotHeat(t)
    potLidOpen_ = math.min(1.0, t * 1.4)
    if potLidNode_ ~= nil then
        local u = potLidOpen_
        potLidNode_.position = Vector3(0.25 * u, 0.276 - 0.16 * u + 0.08 * math.sin(u * math.pi), -0.18 * u)
        potLidNode_.rotation = Quaternion(-58.0 * u, Vector3.FORWARD)
    end
    if potLiquidNode_ ~= nil then
        local sc = 0.45 + 0.55 * math.min(1.0, t * 1.2)
        potLiquidNode_.scale = Vector3(sc, 1.0, sc)
    end
end

---@param recipeId string
---@param batch integer
---@param t number
function KitchenDishes3D.UpdatePotLoad(recipeId, batch, t)
    local lt = math.max(0.0, math.min(1.0, t))
    if recipeId == "beefBallSoup" then
        for _, mb in ipairs(potMeatballs_) do
            if mb.batch == batch then
                mb.node:SetDeepEnabled(true)
                local y = mb.dropStart.y + (mb.base.y - mb.dropStart.y) * (lt * lt)
                local x = mb.dropStart.x + (mb.base.x - mb.dropStart.x) * lt
                local z = mb.dropStart.z + (mb.base.z - mb.dropStart.z) * lt
                mb.node.position = Vector3(x, y, z)
                if lt >= 0.99 then
                    mb.dropped = true
                end
            end
        end
        if batch >= 2 then
            for i, tb in ipairs(potTofuBits_) do
                if (batch == 2 and i <= 6) or (batch >= 3) then
                    tb.node:SetDeepEnabled(true)
                end
            end
        end
    elseif recipeId == "prawnPorridge" then
        for _, pr in ipairs(potPrawns_) do
            pr.node:SetDeepEnabled(true)
            local x = pr.startLocal.x + (pr.base.x - pr.startLocal.x) * lt
            local z = pr.startLocal.z + (pr.base.z - pr.startLocal.z) * lt
            local y = pr.startLocal.y + (pr.base.y - pr.startLocal.y) * lt + 0.14 * math.sin(lt * math.pi)
            pr.node.position = Vector3(x, y, z)
            pr.node.rotation = pr.baseRot * Quaternion(lt * 120.0, Vector3.RIGHT)
        end
    end
end

---@param cookProgress number
function KitchenDishes3D.TriggerPotStir(cookProgress)
    potLadleT_ = 0.0
    potCookProgress_ = math.max(0.0, math.min(1.0, cookProgress))
    if potLadleNode_ ~= nil then
        potLadleNode_:SetDeepEnabled(true)
    end
    if potMode_ == "prawnPorridge" then
        local cookedCount = math.floor(potCookProgress_ * #potPrawns_ + 0.5)
        for i, pr in ipairs(potPrawns_) do
            local mat = (i <= cookedCount) and materials_["kdPrawnCooked"] or materials_["kdPrawnRaw"]
            pr.bodySM.material = mat
            pr.tailSM.material = mat
        end
        if potLiquidSM_ ~= nil and potCookProgress_ >= 0.45 then
            potLiquidSM_.material = materials_["kdPorridgeRich"]
        end
    end
end

function KitchenDishes3D.FinishPotCook()
    if potFlameNode_ ~= nil then
        potFlameNode_:SetDeepEnabled(false)
    end
    if potLadleNode_ ~= nil then
        potLadleNode_:SetDeepEnabled(false)
    end
end

---@param dt number
---@param flameTime number
function KitchenDishes3D.Update(dt, flameTime)
    if potFlameNode_ ~= nil and potFlameNode_:IsEnabled() then
        for i, fn in ipairs(potFlameTongues_) do
            local f = 0.80 + 0.24 * math.sin(flameTime * 13.5 + i * 2.1)
                + 0.10 * math.sin(flameTime * 25.0 + i)
            fn.scale = Vector3(1.0, math.max(0.45, f), 1.0)
        end
    end
    if not potActive_ then
        return
    end
    if potLiquidNode_ ~= nil and potLiquidNode_:IsEnabled() then
        potLiquidNode_.position = Vector3(0, 0.196 + 0.004 * math.sin(flameTime * 7.5), 0)
    end
    for _, b in ipairs(potBubbles_) do
        if b.node:IsEnabled() then
            local p = (flameTime * 2.2 + b.phase) % 1.0
            local sc = math.sin(p * math.pi)
            b.node.scale = Vector3(sc, sc, sc)
            b.node.position = Vector3(b.base.x, b.base.y + 0.012 * p, b.base.z)
        end
    end
    local swirl = (potLadleT_ >= 0) and (potLadleT_ * 2.4) or 0.0
    if potMode_ == "beefBallSoup" then
        for _, mb in ipairs(potMeatballs_) do
            if mb.dropped and mb.node:IsEnabled() then
                local bob = 0.007 * math.sin(flameTime * 4.8 + mb.phase)
                local ang = swirl * 0.6
                local ca, sa = math.cos(ang), math.sin(ang)
                local rx = mb.base.x * ca - mb.base.z * sa
                local rz = mb.base.x * sa + mb.base.z * ca
                mb.node.position = Vector3(rx, mb.base.y + bob, rz)
            end
        end
        for _, tb in ipairs(potTofuBits_) do
            if tb.node:IsEnabled() then
                tb.node.position = Vector3(tb.base.x, tb.base.y + 0.006 * math.sin(flameTime * 4.2 + tb.phase), tb.base.z)
            end
        end
    elseif potMode_ == "prawnPorridge" then
        for _, pr in ipairs(potPrawns_) do
            if pr.node:IsEnabled() then
                local bob = 0.006 * math.sin(flameTime * 4.4 + pr.phase)
                pr.node.position = Vector3(pr.base.x, pr.base.y + bob, pr.base.z)
            end
        end
    end
    if potLadleT_ >= 0 and potLadleNode_ ~= nil then
        potLadleT_ = potLadleT_ + dt / 0.48
        if potLadleT_ >= 1.0 then
            potLadleT_ = -1.0
        else
            local ang = potLadleT_ * math.pi * 2.0
            potLadleNode_.position = Vector3(math.cos(ang) * 0.052, 0.238, math.sin(ang) * 0.052)
            potLadleNode_.rotation = Quaternion(-math.deg(ang), Vector3.UP)
        end
    end
end

---@return table[]
function KitchenDishes3D.GetPotSteam()
    return potSteam_
end

-- ===== 构建入口 =====

---@param root Node
---@param wokNode Node|nil
---@param materials table<string, Material>
---@param buildSteamFn fun(parent: Node, name: string, base: Vector3, count: integer, spread: number, rise: number): table[]
---@param setSteamFn fun(list: table[], on: boolean)
function KitchenDishes3D.Build(root, wokNode, materials, buildSteamFn, setSteamFn)
    root_ = root
    wokNode_ = wokNode
    materials_ = materials
    buildSteamFn_ = buildSteamFn
    setSteamFn_ = setSteamFn
    potSteam_ = {}

    EnsureMaterials()
    BuildCachedFoodModels()
    BuildKitchenStockPans()
    BuildPrepProps()
    BuildWokClamGroup()
    BuildInteractivePot()
    KitchenDishes3D.SyncStockVisuals()
    KitchenDishes3D.ResetAll("friedRice")
    print("[KitchenDishes3D] 高仿真 PBR 纹理食材与互动双灶道具已就绪（14 套食材贴图 · 5 格冷鲜盆 · 动态汤锅 · 3 款新品摆盘）")
end

return KitchenDishes3D
