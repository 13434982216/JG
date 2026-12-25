-- Game/KitchenDishes3D.lua
-- 后厨多菜品 3D 实体、5 格冷鲜 1:1 实时备料盆、右灶动态互动大汤锅与 3 款全新成品摆盘：
--   · 岛台左端 5 格冷鲜不锈钢份数盆：鲜活花甲(16)、青红小米椒(16)、黄牛肉(12)、嫩豆腐青菜(12)、基围虾(12)，严格 1:1 实时同步库存；
--   · 案板动态备料：菜刀咚咚切小米椒、双铁槌哐哐手打牛肉块压扁成泥、菜刀理虾开背；
--   · 左灶炒锅花甲模块：22 只双瓣可开合花甲随颠锅抛飞并逐步张口露橘黄蛤肉；
--   · 右灶动态互动大汤锅：取代原静态摆设，支持掀盖、蓝橙灶火、沸腾汤/粥面、挤牛肉丸噗通入水、鲜虾由生转红、木勺画圈搅拌与袅袅热气；
--   · 出餐成品：爆炒花甲大瓷盘、青花大碗手打牛肉丸汤、陶土双耳瓦煲鲜虾海鲜粥。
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

-- ===== 5 格冷鲜 1:1 实时库存节点 =====
---@type table<string, Node[]>
local stockNodes_ = {}

-- ===== 案板动态备料道具（3 道新菜各自独立分组，按需切换） =====
---@type Node|nil
local prepClamGroup_
---@type Node|nil
local prepClamKnife_
---@type Node[]
local prepPepperCuts_ = {}

---@type Node|nil
local prepBeefGroup_
---@type Node|nil
local prepBeefSlab_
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

-- ===== 左灶炒锅 · 爆炒花甲锅内动态组 =====
---@class ClamPiece
---@field node Node
---@field lid Node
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
---@type { node: Node, sm: StaticModel, base: Vector3, startLocal: Vector3, baseRot: Quaternion, phase: number }[]
local potPrawns_ = {}
---@type table[]
local potSteam_ = {}

---@type boolean
local potActive_ = false
---@type string
local potMode_ = ""       -- "beefBallSoup" | "prawnPorridge" | ""
---@type number
local potLidOpen_ = 0.0   -- 0 = 盖紧, 1 = 掀开靠边
---@type number
local potLadleT_ = -1.0   -- >=0 正在搅勺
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

---@param name string
---@param color Color
---@param roughness number
---@param metallic? number
---@param emissive? Color
---@param transparent? boolean
local function AddSolid(name, color, roughness, metallic, emissive, transparent)
    if materials_ == nil or materials_[name] ~= nil then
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

local function EnsureMaterials()
    -- 冷鲜碎冰垫
    AddSolid("kdIceBed",      Color(0.76, 0.88, 0.96, 1.0), 0.22, 0.05)
    AddSolid("kdTrayTrim",    Color(0.22, 0.26, 0.34, 1.0), 0.42, 0.50)
    -- 花甲（青灰贝壳 / 炒熟琥珀壳 / 肥美蛤肉 / 蒜蓉红油）
    AddSolid("kdClamShell",   Color(0.42, 0.39, 0.35, 1.0), 0.56, 0.05)
    AddSolid("kdClamCooked",  Color(0.72, 0.40, 0.22, 1.0), 0.34, 0.08)
    AddSolid("kdClamMeat",    Color(0.96, 0.62, 0.24, 1.0), 0.30, 0.0)
    AddSolid("kdChiliOil",    Color(0.84, 0.20, 0.08, 0.92), 0.14, 0.04, nil, true)
    -- 辣椒与蒜瓣
    AddSolid("kdPepperRed",   Color(0.88, 0.14, 0.12, 1.0), 0.32, 0.0)
    AddSolid("kdPepperGreen", Color(0.16, 0.62, 0.22, 1.0), 0.36, 0.0)
    AddSolid("kdGarlic",      Color(0.96, 0.93, 0.80, 1.0), 0.42, 0.0)
    -- 黄牛肉、手打肉泥、熟牛肉丸、嫩豆腐、青菜
    AddSolid("kdBeefRaw",     Color(0.68, 0.14, 0.16, 1.0), 0.38, 0.0)
    AddSolid("kdBeefPaste",   Color(0.82, 0.34, 0.34, 1.0), 0.34, 0.0)
    AddSolid("kdBeefFat",     Color(0.96, 0.90, 0.84, 1.0), 0.45, 0.0)
    AddSolid("kdMeatball",    Color(0.48, 0.30, 0.22, 1.0), 0.36, 0.0)
    AddSolid("kdTofu",        Color(0.97, 0.96, 0.91, 1.0), 0.28, 0.0)
    AddSolid("kdVegGreen",    Color(0.20, 0.66, 0.26, 1.0), 0.40, 0.0)
    -- 基围虾（生虾青透 / 熟虾橙红）
    AddSolid("kdPrawnRaw",    Color(0.64, 0.68, 0.72, 1.0), 0.28, 0.05)
    AddSolid("kdPrawnCooked", Color(0.96, 0.36, 0.16, 1.0), 0.24, 0.04)
    AddSolid("kdGinger",      Color(0.92, 0.82, 0.48, 1.0), 0.48, 0.0)
    -- 高汤 / 粥底 / 浓稠虾油粥 / 气泡
    AddSolid("kdBrothSoup",   Color(0.93, 0.90, 0.80, 0.90), 0.12, 0.02, nil, true)
    AddSolid("kdPorridgeRaw", Color(0.96, 0.95, 0.90, 0.96), 0.24, 0.0, nil, true)
    AddSolid("kdPorridgeRich",Color(0.96, 0.84, 0.56, 0.98), 0.20, 0.02, nil, true)
    AddSolid("kdBubble",      Color(1.00, 0.99, 0.96, 0.78), 0.15, 0.0, nil, true)
    -- 厨具与餐具（菜刀钢刃、木柄/木勺、青花瓷边、赤褐陶土瓦煲）
    AddSolid("kdBladeSteel",  Color(0.84, 0.86, 0.90, 1.0), 0.18, 0.88)
    AddSolid("kdWoodHandle",  Color(0.56, 0.34, 0.18, 1.0), 0.58, 0.0)
    AddSolid("kdBowlBlue",    Color(0.18, 0.36, 0.68, 1.0), 0.24, 0.05)
    AddSolid("kdClayPot",     Color(0.46, 0.22, 0.12, 1.0), 0.68, 0.02)
    AddSolid("kdClayDark",    Color(0.24, 0.12, 0.08, 1.0), 0.76, 0.02)
end

-- ===== 通用小型食材 3D 模型生成 =====

---@return Model
local function MakeSimplePrawnGeometryModel()
    -- 单一合并网格，便于整体切换生/熟材质
    local g1 = SphereGeometry(0.014, 10, 8):Scale(1.15, 0.82, 1.45):Translate(0.018, 0.004, -0.012)
    local g2 = SphereGeometry(0.012, 10, 8):Scale(1.0, 0.80, 1.25):Translate(0.004, 0.003, 0.006)
    local g3 = SphereGeometry(0.010, 8, 6):Scale(1.0, 0.76, 1.15):Translate(-0.012, 0.002, 0.014)
    local g4 = SphereGeometry(0.008, 8, 6):Scale(1.5, 0.32, 0.95):Translate(-0.024, 0.001, 0.006)
    return MergeGeometries({ g1, g2, g3, g4 }, false):ToModel()
end

---@return Model
local function MakePepperModel()
    local g1 = CylinderGeometry(0.003, 0.008, 0.052, 8)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
    local g2 = SphereGeometry(0.008, 8, 6):Translate(0, 0, -0.024)
    return MergeGeometries({ g1, g2 }, false):ToModel()
end

---@return Model
local function MakeClamHalfModel()
    return SphereGeometry(0.020, 10, 8):Scale(1.18, 0.34, 0.94):ToModel()
end

-- ===== 1. 岛台左端 5 格冷鲜 1:1 实时食材备料盆 =====

---@param parent Node
---@param name string
---@param pos Vector3
---@param w number
---@param d number
---@param useIce boolean
local function BuildColdPanShell(parent, name, pos, w, d, useIce)
    local pan = NewNode(parent, name, pos)
    local pb = PropBuilder.new()
    local h = 0.048
    -- 盆底 + 四壁
    pb:Add("ktSteel", ChamferBoxGeometry(w, 0.008, d, 0.002):Translate(0, 0.004, 0))
    pb:Add("ktSteel", ChamferBoxGeometry(w, h, 0.010, 0.002):Translate(0, h * 0.5, -d * 0.5 + 0.005))
    pb:Add("ktSteel", ChamferBoxGeometry(w, h, 0.010, 0.002):Translate(0, h * 0.5, d * 0.5 - 0.005))
    pb:Add("ktSteel", ChamferBoxGeometry(0.010, h, d, 0.002):Translate(-w * 0.5 + 0.005, h * 0.5, 0))
    pb:Add("ktSteel", ChamferBoxGeometry(0.010, h, d, 0.002):Translate(w * 0.5 - 0.005, h * 0.5, 0))
    -- 内部碎冰垫 / 保鲜瓷底
    if useIce then
        pb:Add("kdIceBed", ChamferBoxGeometry(w - 0.022, 0.014, d - 0.022, 0.004):Translate(0, 0.014, 0))
    else
        pb:Add("porcelainW", ChamferBoxGeometry(w - 0.022, 0.012, d - 0.022, 0.004):Translate(0, 0.013, 0))
    end
    PropBuilder.Attach(pan, pb:Build(), materials_)
    return pan
end

local function BuildKitchenStockPans()
    local baseY = CT + 0.020 -- 紧贴岛台左半边不锈钢底槽上表面
    stockNodes_ = {
        clam = {},
        pepper = {},
        beef = {},
        tofu = {},
        prawn = {},
    }

    -- (1) 鲜活花甲冰盆 (最多 16 只 1:1 显隐)
    local clamPan = BuildColdPanShell(root_, "StockPanClam", Vector3(8.20, baseY, -6.62), 0.24, 0.24, true)
    local clamHalfM = MakeClamHalfModel()
    for i = 1, 16 do
        local layer = (i <= 9) and 0 or 1
        local idx = (layer == 0) and (i - 1) or (i - 10)
        local cols = (layer == 0) and 3 or 3
        local col = idx % cols
        local row = math.floor(idx / cols)
        local ox = (col - 1) * 0.058 + ((row % 2 == 1) and 0.008 or -0.006)
        local oz = (row - 1) * 0.058 + ((layer == 1) and 0.014 or 0.0)
        local oy = 0.026 + layer * 0.020
        local cn = NewNode(clamPan, "StockClam" .. i, Vector3(ox, oy, oz))
        cn.rotation = Quaternion((i * 47) % 360, Vector3.UP)
        AddModel(cn, clamHalfM, materials_["kdClamShell"], false)
        local topN = NewNode(cn, "Top", Vector3(0, 0.008, 0))
        topN.rotation = Quaternion(10.0, Vector3.RIGHT)
        AddModel(topN, clamHalfM, materials_["kdClamShell"], false)
        stockNodes_.clam[i] = cn
    end

    -- (2) 鲜嫩黄牛肉盘 (最多 12 块厚切雪花牛肉 1:1 显隐)
    local beefPan = BuildColdPanShell(root_, "StockPanBeef", Vector3(8.48, baseY, -6.62), 0.24, 0.24, false)
    local beefSlabM = ChamferBoxGeometry(0.052, 0.022, 0.072, 0.006):ToModel()
    local beefMarbM = ChamferBoxGeometry(0.044, 0.004, 0.010, 0.001):ToModel()
    for i = 1, 12 do
        local layer = (i <= 6) and 0 or 1
        local idx = (layer == 0) and (i - 1) or (i - 7)
        local col = idx % 3
        local row = math.floor(idx / 3)
        local ox = (col - 1) * 0.062 + ((layer == 1) and 0.010 or 0.0)
        local oz = (row - 0.5) * 0.088
        local oy = 0.030 + layer * 0.023
        local bn = NewNode(beefPan, "StockBeef" .. i, Vector3(ox, oy, oz))
        bn.rotation = Quaternion(((i * 19) % 24) - 12, Vector3.UP)
        AddModel(bn, beefSlabM, materials_["kdBeefRaw"], false)
        local fatN = NewNode(bn, "Fat", Vector3(0, 0.011, 0.010))
        AddModel(fatN, beefMarbM, materials_["kdBeefFat"], false)
        stockNodes_.beef[i] = bn
    end

    -- (3) 鲜活基围虾冰盆 (最多 12 只弯身基围虾 1:1 显隐)
    local prawnPan = BuildColdPanShell(root_, "StockPanPrawn", Vector3(8.76, baseY, -6.62), 0.24, 0.24, true)
    local prawnM = MakeSimplePrawnGeometryModel()
    for i = 1, 12 do
        local layer = (i <= 6) and 0 or 1
        local idx = (layer == 0) and (i - 1) or (i - 7)
        local col = idx % 3
        local row = math.floor(idx / 3)
        local ox = (col - 1) * 0.062
        local oz = (row - 0.5) * 0.086 + ((layer == 1) and 0.012 or 0.0)
        local oy = 0.028 + layer * 0.019
        local pn = NewNode(prawnPan, "StockPrawn" .. i, Vector3(ox, oy, oz))
        pn.rotation = Quaternion((i * 53) % 360, Vector3.UP)
        pn.scale = Vector3(1.15, 1.15, 1.15)
        AddModel(pn, prawnM, materials_["kdPrawnRaw"], false)
        stockNodes_.prawn[i] = pn
    end

    -- (4) 青红小米椒篮 (最多 16 根青红小米椒 1:1 显隐)
    local pepPan = BuildColdPanShell(root_, "StockPanPepper", Vector3(8.33, baseY, -6.96), 0.28, 0.24, false)
    local pepM = MakePepperModel()
    for i = 1, 16 do
        local layer = (i <= 10) and 0 or 1
        local idx = (layer == 0) and (i - 1) or (i - 11)
        local col = idx % 5
        local row = math.floor(idx / 5)
        local ox = (col - 2) * 0.044 + ((layer == 1) and 0.020 or 0.0)
        local oz = (row - 0.5) * 0.074
        local oy = 0.026 + layer * 0.016
        local pn = NewNode(pepPan, "StockPepper" .. i, Vector3(ox, oy, oz))
        pn.rotation = Quaternion((i * 37) % 180 - 90, Vector3.UP)
        local mat = (i % 3 == 0) and materials_["kdPepperGreen"] or materials_["kdPepperRed"]
        AddModel(pn, pepM, mat, false)
        stockNodes_.pepper[i] = pn
    end

    -- (5) 嫩豆腐青菜保鲜盆 (最多 12 块白嫩豆腐 + 翠绿青菜叶 1:1 显隐)
    local tofuPan = BuildColdPanShell(root_, "StockPanTofu", Vector3(8.65, baseY, -6.96), 0.28, 0.24, false)
    local tofuBlockM = ChamferBoxGeometry(0.046, 0.024, 0.046, 0.004):ToModel()
    local leafM = SphereGeometry(0.022, 8, 6):Scale(1.4, 0.20, 0.85):ToModel()
    for i = 1, 12 do
        local layer = (i <= 8) and 0 or 1
        local idx = (layer == 0) and (i - 1) or (i - 9)
        local col = idx % 4
        local row = math.floor(idx / 4)
        local ox = (col - 1.5) * 0.056 + ((layer == 1) and 0.018 or 0.0)
        local oz = (row - 0.5) * 0.074
        local oy = 0.030 + layer * 0.025
        local tn = NewNode(tofuPan, "StockTofu" .. i, Vector3(ox, oy, oz))
        if i % 3 == 0 then
            AddModel(tn, leafM, materials_["kdVegGreen"], false)
            tn.rotation = Quaternion((i * 41) % 360, Vector3.UP)
        else
            AddModel(tn, tofuBlockM, materials_["kdTofu"], false)
        end
        stockNodes_.tofu[i] = tn
    end
end

--- 按当前真实库存 1:1 同步 5 格冷鲜备料盆的 3D 数量
function KitchenDishes3D.SyncStockVisuals()
    for key, nodes in pairs(stockNodes_) do
        local cur = math.max(0, ShopEconomy.GetStock(key))
        local vis = math.min(#nodes, cur)
        for i = 1, #nodes do
            nodes[i]:SetDeepEnabled(i <= vis)
        end
    end
end

-- ===== 2. 案板动态切配 / 捶肉 / 理虾道具 =====

---@param parent Node
---@param name string
---@return Node
local function BuildCleaverKnife(parent, name)
    local knife = NewNode(parent, name)
    local pb = PropBuilder.new()
    -- 亮钢宽刀刃
    pb:Add("kdBladeSteel", ChamferBoxGeometry(0.006, 0.074, 0.165, 0.002):Translate(0, 0.037, 0))
    -- 深色木柄
    pb:Add("kdWoodHandle", CylinderGeometry(0.014, 0.016, 0.095, 12)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.058, 0.125))
    PropBuilder.Attach(knife, pb:Build(), materials_)
    return knife
end

local function BuildPrepProps()
    local center = Vector3(7.50, BOARD_TOP, -9.58)
    local pepM = MakePepperModel()
    local prawnM = MakeSimplePrawnGeometryModel()
    local clamHalfM = MakeClamHalfModel()

    -- --- (A) 爆炒花甲案板组：青红小米椒 + 蒜瓣 + 切段 + 铁菜刀 + 花甲瓷盆 ---
    prepClamGroup_ = NewNode(root_, "PrepClamGroup", center)
    -- 整根待切青红辣椒
    for i = 1, 5 do
        local p = NewNode(prepClamGroup_, "WholePep" .. i,
            Vector3(-0.08 + (i - 3) * 0.030, 0.010, -0.02 + (i % 2) * 0.022))
        p.rotation = Quaternion(84.0 + i * 5.0, Vector3.UP)
        local mat = (i % 2 == 0) and materials_["kdPepperGreen"] or materials_["kdPepperRed"]
        AddModel(p, pepM, mat, true)
    end
    -- 蒜瓣
    local garlicM = SphereGeometry(0.012, 8, 6):Scale(1.2, 0.7, 0.9):ToModel()
    for i = 1, 4 do
        local g = NewNode(prepClamGroup_, "Garlic" .. i, Vector3(0.05 + i * 0.018, 0.009, 0.05))
        AddModel(g, garlicM, materials_["kdGarlic"], false)
    end
    -- 切碎的小米椒圈（随切刀次数逐步增多）
    prepPepperCuts_ = {}
    local cutM = CylinderGeometry(0.007, 0.007, 0.005, 8):ToModel()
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
    for i = 1, 7 do
        local ang = i * 2.3
        local r = (i == 1) and 0.0 or 0.046
        local cn = NewNode(clamBowl, "BowlClam" .. i, Vector3(math.cos(ang) * r, 0.032 + (i % 2) * 0.010, math.sin(ang) * r))
        cn.rotation = Quaternion(i * 55, Vector3.UP)
        AddModel(cn, clamHalfM, materials_["kdClamShell"], false)
    end
    prepClamKnife_ = BuildCleaverKnife(prepClamGroup_, "PrepClamKnife")
    prepClamKnife_.position = Vector3(0.04, 0.025, 0.02)
    prepClamKnife_.rotation = Quaternion(-12.0, Vector3.UP)
    prepClamGroup_:SetDeepEnabled(false)

    -- --- (B) 手打潮汕牛肉丸汤案板组：厚牛肉块 + 双不锈钢铁槌 + 豆腐青菜小碗 ---
    prepBeefGroup_ = NewNode(root_, "PrepBeefGroup", center)
    prepBeefSlab_ = NewNode(prepBeefGroup_, "PrepBeefSlab", Vector3(-0.02, 0.026, 0.01))
    local slabPb = PropBuilder.new()
    slabPb:Add("kdBeefRaw", SphereGeometry(0.088, 16, 12):Scale(1.18, 0.46, 0.96))
    slabPb:Add("kdBeefFat", SphereGeometry(0.024, 8, 6):Scale(1.6, 0.3, 0.4):Translate(0.02, 0.036, 0.01))
    slabPb:Add("kdBeefFat", SphereGeometry(0.020, 8, 6):Scale(1.4, 0.3, 0.4):Translate(-0.03, 0.034, -0.02))
    PropBuilder.Attach(prepBeefSlab_, slabPb:Build(), materials_)

    -- 豆腐青菜配料小碗
    local tofuBowl = NewNode(prepBeefGroup_, "PrepTofuBowl", Vector3(0.20, 0.0, -0.09))
    local tb = PropBuilder.new()
    tb:Add("porcelainW", CylinderGeometry(0.082, 0.062, 0.046, 20):Translate(0, 0.023, 0))
    for i = 1, 4 do
        local ax = ((i % 2) - 0.5) * 0.048
        local az = (math.floor((i - 1) / 2) - 0.5) * 0.048
        tb:Add("kdTofu", ChamferBoxGeometry(0.034, 0.024, 0.034, 0.004):Translate(ax, 0.048, az))
    end
    tb:Add("kdVegGreen", SphereGeometry(0.024, 8, 6):Scale(1.3, 0.25, 0.9):Translate(0.032, 0.056, 0.026))
    PropBuilder.Attach(tofuBowl, tb:Build(), materials_)

    -- 双手打牛肉方形大铁槌
    local function BuildMallet(mName)
        local m = NewNode(prepBeefGroup_, mName)
        local mp = PropBuilder.new()
        mp:Add("kdBladeSteel", ChamferBoxGeometry(0.032, 0.034, 0.140, 0.004):Translate(0, 0.020, -0.050))
        mp:Add("kdWoodHandle", CylinderGeometry(0.012, 0.014, 0.125, 10)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.020, 0.080))
        PropBuilder.Attach(m, mp:Build(), materials_)
        return m
    end
    prepBeefMalletL_ = BuildMallet("PrepBeefMalletL")
    prepBeefMalletL_.position = Vector3(-0.11, 0.065, 0.06)
    prepBeefMalletL_.rotation = Quaternion(14.0, Vector3.UP)
    prepBeefMalletR_ = BuildMallet("PrepBeefMalletR")
    prepBeefMalletR_.position = Vector3(0.09, 0.065, 0.06)
    prepBeefMalletR_.rotation = Quaternion(-14.0, Vector3.UP)
    prepBeefGroup_:SetDeepEnabled(false)

    -- --- (C) 鲜虾砂锅粥案板组：6 只鲜活基围虾 + 姜片 + 菜刀 ---
    prepPrawnGroup_ = NewNode(root_, "PrepPrawnGroup", center)
    prepPrawnItems_ = {}
    for i = 1, 6 do
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        local pn = NewNode(prepPrawnGroup_, "PrepPrawn" .. i,
            Vector3(-0.10 + col * 0.085, 0.014, -0.04 + row * 0.072))
        pn.rotation = Quaternion(20.0 + i * 18.0, Vector3.UP)
        pn.scale = Vector3(1.30, 1.30, 1.30)
        AddModel(pn, prawnM, materials_["kdPrawnRaw"], true)
        prepPrawnItems_[i] = pn
    end
    -- 姜片小碟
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
    -- 炝锅红油蒜蓉汁底
    wokClamOilNode_ = NewNode(wokNode_, "WokClamOil", Vector3(0, 0.032, 0))
    AddModel(wokClamOilNode_, CylinderGeometry(0.140, 0.100, 0.008, 22):ToModel(),
        materials_["kdChiliOil"], false)
    wokClamOilNode_:SetDeepEnabled(false)

    -- 22 只双瓣可开合花甲
    wokClams_ = {}
    local halfM = MakeClamHalfModel()
    local meatM = SphereGeometry(0.012, 8, 6):Scale(1.15, 0.52, 0.85):ToModel()
    for i = 1, 22 do
        local f = (i - 0.5) / 22
        local r = 0.024 + math.sqrt(f) * 0.125
        local ang = i * 2.39996
        local bx = math.cos(ang) * r
        local bz = math.sin(ang) * r
        local by = WokSurfaceY(r) + 0.010 + (i % 3) * 0.005
        local basePos = Vector3(bx, by, bz)
        local startPos = Vector3(-0.46 + (i % 5) * 0.03, 0.28 + (i % 4) * 0.03, -0.05 + (i % 3) * 0.04)
        local cn = NewNode(wokNode_, "WokClam" .. i, basePos)
        local baseRot = Quaternion((i * 61) % 360, Vector3.UP)
        cn.rotation = baseRot
        -- 下壳 + 肥美橘黄蛤肉
        AddModel(cn, halfM, materials_["kdClamShell"], false)
        local meatN = NewNode(cn, "Meat", Vector3(0, 0.004, 0.002))
        AddModel(meatN, meatM, materials_["kdClamMeat"], false)
        -- 可开合上壳（枢轴在后缘）
        local lid = NewNode(cn, "Lid", Vector3(0, 0.007, -0.014))
        local lidMesh = NewNode(lid, "LidMesh", Vector3(0, 0.0, 0.014))
        AddModel(lidMesh, halfM, materials_["kdClamShell"], false)
        cn:SetDeepEnabled(false)
        wokClams_[i] = {
            node = cn,
            lid = lid,
            base = basePos,
            startLocal = startPos,
            baseRot = baseRot,
            openAt = 0.15 + ((i - 1) / 22.0) * 0.72,
            maxOpen = 36.0 + (i % 4) * 5.0,
            spin = 150.0 + (i % 5) * 38.0,
            jump = 0.11 + (i % 4) * 0.025,
            phase = (i % 6) * 0.04,
            scale = 0.94 + (i % 3) * 0.08,
        }
    end

    -- 锅内小米椒段点缀
    wokPepperBits_ = {}
    local bitM = CylinderGeometry(0.008, 0.008, 0.006, 8):ToModel()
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

-- ===== 4. 右灶 · 动态互动不锈钢大汤锅（取代原静态摆设） =====

local function BuildInteractivePot()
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

    -- 可动锅盖（独立子节点）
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
    potLiquidSM_ = AddModel(potLiquidNode_, CylinderGeometry(0.178, 0.172, 0.016, 26):ToModel(),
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

    -- 锅内潮汕牛肉丸（12 颗，分 3 批挤丸落水）
    potMeatballs_ = {}
    local ballM = SphereGeometry(0.022, 12, 10):Scale(1.0, 0.90, 1.0):ToModel()
    for i = 1, 12 do
        local a = i * 2.39996
        local r = 0.024 + math.sqrt((i - 0.5) / 12.0) * 0.118
        local bp = Vector3(math.cos(a) * r, 0.202, math.sin(a) * r)
        local batch = math.floor((i - 1) / 4) + 1
        local bn = NewNode(potRoot_, "PotMeatball" .. i, bp)
        AddModel(bn, ballM, materials_["kdMeatball"], false)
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

    -- 锅内嫩豆腐丁与翠绿青菜叶
    potTofuBits_ = {}
    local tofuM = ChamferBoxGeometry(0.024, 0.016, 0.024, 0.003):ToModel()
    local vegM = SphereGeometry(0.019, 8, 6):Scale(1.4, 0.22, 0.9):ToModel()
    for i = 1, 10 do
        local a = i * 1.9 + 0.5
        local r = 0.045 + (i % 3) * 0.036
        local bp = Vector3(math.cos(a) * r, 0.204, math.sin(a) * r)
        local tn = NewNode(potRoot_, "PotTofuBit" .. i, bp)
        if i <= 6 then
            AddModel(tn, tofuM, materials_["kdTofu"], false)
        else
            AddModel(tn, vegM, materials_["kdVegGreen"], false)
        end
        tn:SetDeepEnabled(false)
        potTofuBits_[i] = { node = tn, base = bp, phase = i * 0.9 }
    end

    -- 锅内基围虾（8 只，熬煮时从青灰生虾变成橙红熟虾）
    potPrawns_ = {}
    local prawnM = MakeSimplePrawnGeometryModel()
    for i = 1, 8 do
        local a = (i - 1) / 8 * math.pi * 2 + 0.3
        local r = 0.075 + (i % 2) * 0.036
        local bp = Vector3(math.cos(a) * r, 0.206, math.sin(a) * r)
        local rot = Quaternion(math.deg(a) + 90.0, Vector3.UP)
        local pn = NewNode(potRoot_, "PotPrawn" .. i, bp)
        pn.rotation = rot
        pn.scale = Vector3(1.22, 1.22, 1.22)
        local sm = AddModel(pn, prawnM, materials_["kdPrawnRaw"], false)
        pn:SetDeepEnabled(false)
        potPrawns_[i] = {
            node = pn,
            sm = sm,
            base = bp,
            startLocal = Vector3(-0.32 + (i % 3) * 0.04, 0.42 + (i % 4) * 0.03, 0.02),
            baseRot = rot,
            phase = i * 0.82,
        }
    end

    -- 大木勺（搅汤 / 搅粥，尺寸严格收在锅腔内零穿壁）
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

-- ===== 5. 出餐成品 3D 摆盘（3 款全新招牌菜） =====

---@param recipeId string
---@param spot Vector3
---@return Node, table[]
function KitchenDishes3D.CreateServedDish(recipeId, spot)
    local node = NewNode(root_, "Served_" .. recipeId, spot)
    local pb = PropBuilder.new()

    if recipeId == "stirClam" then
        -- 爆炒花甲大白瓷深盘
        pb:Add("porcelainW", CylinderGeometry(0.168, 0.118, 0.024, 28):Translate(0, 0.012, 0))
        pb:Add("porcelainW", TorusGeometry(0.166, 0.009, 8, 28)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.024, 0))
        pb:Add("kdChiliOil", CylinderGeometry(0.132, 0.112, 0.006, 24):Translate(0, 0.024, 0))
        -- 14 只大开口酱香花甲 + 肥美蛤肉 + 红绿辣椒圈
        for i = 1, 14 do
            local a = i * 2.39996
            local r = 0.018 + math.sqrt((i - 0.5) / 14.0) * 0.106
            local cx, cz = math.cos(a) * r, math.sin(a) * r
            local cy = 0.032 + (1.0 - r / 0.12) * 0.024
            local q = Quaternion((i * 55) % 360, Vector3.UP)
            pb:Add("kdClamCooked", SphereGeometry(0.020, 8, 6):Scale(1.18, 0.34, 0.94)
                :ApplyQuaternion(q):Translate(cx, cy, cz))
            pb:Add("kdClamCooked", SphereGeometry(0.020, 8, 6):Scale(1.18, 0.34, 0.94)
                :ApplyQuaternion(Quaternion(-42.0, Vector3.RIGHT))
                :ApplyQuaternion(q):Translate(cx, cy + 0.014, cz))
            pb:Add("kdClamMeat", SphereGeometry(0.011, 8, 6):Scale(1.1, 0.55, 0.85)
                :Translate(cx, cy + 0.007, cz))
        end
        for i = 1, 10 do
            local a = i * 1.85
            local r = 0.028 + (i % 4) * 0.024
            local mat = (i % 3 == 0) and "kdPepperGreen"
                or ((i % 3 == 1) and "kdPepperRed" or "ktScallion")
            pb:Add(mat, CylinderGeometry(0.007, 0.007, 0.005, 8)
                :Translate(math.cos(a) * r, 0.056, math.sin(a) * r))
        end
        PropBuilder.Attach(node, pb:Build(), materials_)

    elseif recipeId == "beefBallSoup" then
        -- 青花大汤碗 + 奶白高汤 + 6 颗潮汕牛肉丸 + 嫩白豆腐 + 青菜 + 白瓷汤勺
        pb:Add("porcelainW", LatheGeometry({
            Vector2(0.0, 0.0), Vector2(0.072, 0.0), Vector2(0.128, 0.048),
            Vector2(0.146, 0.095), Vector2(0.140, 0.098), Vector2(0.120, 0.052),
            Vector2(0.068, 0.014), Vector2(0.0, 0.014),
        }, 28))
        pb:Add("kdBowlBlue", TorusGeometry(0.143, 0.005, 6, 28)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.092, 0))
        pb:Add("kdBowlBlue", TorusGeometry(0.132, 0.004, 6, 24)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(0, 0.068, 0))
        pb:Add("kdBrothSoup", CylinderGeometry(0.128, 0.114, 0.012, 24):Translate(0, 0.074, 0))
        for i = 1, 6 do
            local a = (i - 1) / 6 * math.pi * 2 + 0.25
            local r = (i == 1) and 0.012 or 0.062
            pb:Add("kdMeatball", SphereGeometry(0.022, 12, 10):Scale(1.0, 0.88, 1.0)
                :Translate(math.cos(a) * r, 0.084, math.sin(a) * r))
        end
        for i = 1, 4 do
            local a = (i - 1) * 1.57 + 0.7
            pb:Add("kdTofu", ChamferBoxGeometry(0.024, 0.016, 0.024, 0.003)
                :Translate(math.cos(a) * 0.078, 0.082, math.sin(a) * 0.078))
        end
        for i = 1, 4 do
            local a = i * 1.6
            pb:Add("kdVegGreen", SphereGeometry(0.020, 8, 6):Scale(1.3, 0.22, 0.85)
                :Translate(math.cos(a) * 0.048, 0.086, math.sin(a) * 0.048))
        end
        -- 白瓷汤勺斜靠碗沿
        pb:Add("porcelainW", ChamferBoxGeometry(0.016, 0.006, 0.115, 0.002)
            :ApplyQuaternion(Quaternion(-28.0, Vector3.RIGHT))
            :Translate(0.08, 0.105, 0.06))
        PropBuilder.Attach(node, pb:Build(), materials_)

    else
        -- 鲜虾瓦煲砂锅海鲜粥：赤褐双耳陶土砂锅 + 金油乳白粥面 + 5 只橙红大虾花环 + 葱花姜丝
        pb:Add("kdClayDark", CylinderGeometry(0.115, 0.105, 0.022, 24):Translate(0, 0.011, 0))
        pb:Add("kdClayPot", LatheGeometry({
            Vector2(0.0, 0.018), Vector2(0.118, 0.018), Vector2(0.144, 0.058),
            Vector2(0.140, 0.102), Vector2(0.148, 0.112), Vector2(0.136, 0.114),
            Vector2(0.128, 0.098), Vector2(0.106, 0.032), Vector2(0.0, 0.032),
        }, 28))
        -- 双陶耳
        for _, sx in ipairs({ -0.148, 0.148 }) do
            pb:Add("kdClayPot", ChamferBoxGeometry(0.036, 0.020, 0.056, 0.006):Translate(sx, 0.092, 0))
        end
        -- 浓稠虾油金黄粥面
        pb:Add("kdPorridgeRich", CylinderGeometry(0.126, 0.120, 0.014, 24):Translate(0, 0.092, 0))
        -- 5 只橙红熟基围虾绕成花环
        for i = 1, 5 do
            local a = (i - 1) / 5 * math.pi * 2
            local cx, cz = math.cos(a) * 0.066, math.sin(a) * 0.066
            local q = Quaternion(math.deg(a) + 90.0, Vector3.UP)
            pb:Add("kdPrawnCooked", SphereGeometry(0.015, 10, 8):Scale(1.2, 0.82, 1.5)
                :ApplyQuaternion(q):Translate(cx, 0.105, cz))
            pb:Add("kdPrawnCooked", SphereGeometry(0.012, 8, 6):Scale(1.0, 0.78, 1.25)
                :ApplyQuaternion(q):Translate(cx * 0.78, 0.104, cz * 0.78))
        end
        for i = 1, 8 do
            local a = i * 2.2
            local r = 0.020 + (i % 3) * 0.024
            local mat = (i % 2 == 0) and "ktScallion" or "kdGinger"
            pb:Add(mat, ChamferBoxGeometry(0.010, 0.004, 0.006, 0.001)
                :Translate(math.cos(a) * r, 0.106, math.sin(a) * r))
        end
        PropBuilder.Attach(node, pb:Build(), materials_)
    end

    local puffs = {}
    if buildSteamFn_ ~= nil and setSteamFn_ ~= nil then
        puffs = buildSteamFn_(node, "ServedSteam_" .. recipeId, Vector3(0, 0.11, 0), 5, 0.040, 0.32)
        setSteamFn_(puffs, true)
    end
    return node, puffs
end

-- ===== 状态控制接口（供 FriedRice 主状态机驱动） =====

--- 根据当前选中/制作中的菜品切换案板上的 3D 备料道具
---@param recipeId string
function KitchenDishes3D.ShowPrepForRecipe(recipeId)
    if prepClamGroup_ ~= nil then
        prepClamGroup_:SetDeepEnabled(recipeId == "stirClam")
    end
    if prepBeefGroup_ ~= nil then
        prepBeefGroup_:SetDeepEnabled(recipeId == "beefBallSoup")
    end
    if prepPrawnGroup_ ~= nil then
        prepPrawnGroup_:SetDeepEnabled(recipeId == "prawnPorridge")
    end
end

--- 重置全部新菜动态道具（回到空闲状态）
---@param selectedRecipeId string
function KitchenDishes3D.ResetAll(selectedRecipeId)
    -- 案板切段与牛肉恢复初始状态
    for _, c in ipairs(prepPepperCuts_) do
        c:SetDeepEnabled(false)
    end
    if prepBeefSlab_ ~= nil then
        prepBeefSlab_.scale = Vector3(1.0, 1.0, 1.0)
        prepBeefSlab_.position = Vector3(-0.02, 0.026, 0.01)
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
        pn.position = Vector3(-0.10 + col * 0.085, 0.014, -0.04 + row * 0.072)
        pn.scale = Vector3(1.30, 1.30, 1.30)
    end

    -- 炒锅花甲复位隐藏
    if wokClamOilNode_ ~= nil then
        wokClamOilNode_:SetDeepEnabled(false)
    end
    for _, cl in ipairs(wokClams_) do
        cl.node:SetDeepEnabled(false)
        cl.node.position = cl.base
        cl.node.rotation = cl.baseRot
        cl.node.scale = Vector3(cl.scale, cl.scale, cl.scale)
        cl.lid.rotation = Quaternion.IDENTITY
    end
    for _, pb in ipairs(wokPepperBits_) do
        pb.node:SetDeepEnabled(false)
        pb.node.position = pb.base
    end

    -- 右灶汤锅复位闭合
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
        pr.sm.material = materials_["kdPrawnRaw"]
    end
    if setSteamFn_ ~= nil then
        setSteamFn_(potSteam_, false)
    end

    KitchenDishes3D.ShowPrepForRecipe(selectedRecipeId)
end

--- 案板备料动画（t ∈ [0, 1]，done 为当前已完成次数，need 为总次数）
---@param recipeId string
---@param t number
---@param done integer
---@param need integer
function KitchenDishes3D.UpdatePrepAnim(recipeId, t, done, need)
    local strike = math.sin(math.min(1.0, t) * math.pi)
    if recipeId == "stirClam" then
        if prepClamKnife_ ~= nil then
            -- 高举再猛劈落砧板
            local chopY = 0.016 + 0.145 * (1.0 - strike)
            local xOff = -0.05 + (done / math.max(1, need)) * 0.11
            prepClamKnife_.position = Vector3(xOff, chopY, 0.01)
            prepClamKnife_.rotation = Quaternion(-12.0, Vector3.UP)
                * Quaternion(-22.0 * (1.0 - strike), Vector3.RIGHT)
        end
        -- 切下瞬间增加辣椒碎段
        local targetCuts = math.floor(((done + (t >= 0.45 and 1 or 0)) / math.max(1, need)) * #prepPepperCuts_)
        for i = 1, #prepPepperCuts_ do
            prepPepperCuts_[i]:SetDeepEnabled(i <= targetCuts)
        end
    elseif recipeId == "beefBallSoup" then
        -- 双铁槌左右交替砸下，牛肉逐次压扁变弹性肉泥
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
            local sy = math.max(0.45, 1.0 - 0.38 * prog - squash)
            local sz = 1.0 + 0.28 * prog + squash * 0.45
            prepBeefSlab_.scale = Vector3(sx, sy, sz)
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
        local pulse = 1.30 + 0.14 * strike
        if prepPrawnItems_[idx1] ~= nil then
            prepPrawnItems_[idx1].scale = Vector3(pulse, pulse, pulse)
        end
        if prepPrawnItems_[idx2] ~= nil then
            prepPrawnItems_[idx2].scale = Vector3(pulse, pulse, pulse)
        end
    end
end

-- ===== 左灶花甲炒锅驱动 =====

---@param t number 0..1 炝锅热油动画
function KitchenDishes3D.UpdateClamHeat(t)
    if wokClamOilNode_ ~= nil then
        wokClamOilNode_:SetDeepEnabled(true)
        local sc = 0.35 + 0.65 * math.min(1.0, t * 1.4)
        wokClamOilNode_.scale = Vector3(sc, 1.0, sc)
    end
    for i, pb in ipairs(wokPepperBits_) do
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

---@param t number 0..1 花甲下锅抛物线飞入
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

---@param tossProgress number 0..1 单次颠锅抛飞进度
---@param cookProgress number 0..1 总体爆炒开口进度
function KitchenDishes3D.UpdateClamToss(tossProgress, cookProgress)
    local arc = math.sin(math.max(0.0, math.min(1.0, tossProgress)) * math.pi)
    for _, cl in ipairs(wokClams_) do
        cl.node:SetDeepEnabled(true)
        cl.node.position = Vector3(cl.base.x, cl.base.y + cl.jump * arc, cl.base.z)
        cl.node.rotation = cl.baseRot * Quaternion(arc * cl.spin, Vector3.RIGHT)
        local openRatio = math.max(0.0, math.min(1.0, (cookProgress - cl.openAt) / 0.25))
        cl.lid.rotation = Quaternion(-cl.maxOpen * openRatio, Vector3.RIGHT)
    end
    for _, pb in ipairs(wokPepperBits_) do
        pb.node:SetDeepEnabled(true)
        pb.node.position = Vector3(pb.base.x, pb.base.y + pb.jump * arc, pb.base.z)
    end
end

function KitchenDishes3D.SettleClams(cookProgress)
    for _, cl in ipairs(wokClams_) do
        cl.node.position = cl.base
        cl.node.rotation = cl.baseRot
        local openRatio = math.max(0.0, math.min(1.0, (cookProgress - cl.openAt) / 0.25))
        cl.lid.rotation = Quaternion(-cl.maxOpen * openRatio, Vector3.RIGHT)
    end
    for _, pb in ipairs(wokPepperBits_) do
        pb.node.position = pb.base
    end
end

---@param t number 0..1 出锅清空炒锅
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

---@param t number 0..1 掀盖 + 高汤/粥底升起沸腾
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

--- 下料入汤锅动画（牛肉丸按 batch 1..3 分批噗通入水；鲜虾整批跃入滚粥）
---@param recipeId string
---@param batch integer
---@param t number 0..1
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

--- 触发一次木勺画圈搅拌，并推进汤/粥熟度着色
---@param cookProgress number 0..1
function KitchenDishes3D.TriggerPotStir(cookProgress)
    potLadleT_ = 0.0
    potCookProgress_ = math.max(0.0, math.min(1.0, cookProgress))
    if potLadleNode_ ~= nil then
        potLadleNode_:SetDeepEnabled(true)
    end
    if potMode_ == "prawnPorridge" then
        -- 鲜虾按搅拌次数逐步由青灰转成橙红熟虾，粥底泛金橙虾油
        local cookedCount = math.floor(potCookProgress_ * #potPrawns_ + 0.5)
        for i, pr in ipairs(potPrawns_) do
            pr.sm.material = (i <= cookedCount) and materials_["kdPrawnCooked"] or materials_["kdPrawnRaw"]
        end
        if potLiquidSM_ ~= nil and potCookProgress_ >= 0.5 then
            potLiquidSM_.material = materials_["kdPorridgeRich"]
        end
    end
end

--- 盛汤/盛粥出锅结束火苗
function KitchenDishes3D.FinishPotCook()
    if potFlameNode_ ~= nil then
        potFlameNode_:SetDeepEnabled(false)
    end
    if potLadleNode_ ~= nil then
        potLadleNode_:SetDeepEnabled(false)
    end
end

--- 每帧更新右灶汤锅沸腾、火舌跳动、牛肉丸/鲜虾翻滚与木勺搅动
---@param dt number
---@param flameTime number
function KitchenDishes3D.Update(dt, flameTime)
    -- 右灶火舌实时跳动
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
    -- 汤面微微沸腾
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
    -- 锅内牛肉丸、豆腐青菜、鲜虾随热汤轻轻翻滚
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
    -- 大木勺画圈搅拌动画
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
    BuildKitchenStockPans()
    BuildPrepProps()
    BuildWokClamGroup()
    BuildInteractivePot()
    KitchenDishes3D.SyncStockVisuals()
    KitchenDishes3D.ResetAll("friedRice")
    print("[KitchenDishes3D] 已构建 5 格冷鲜 1:1 备料盆 + 动态右灶汤锅 + 爆炒花甲/牛肉丸汤/鲜虾粥全套 3D 道具")
end

return KitchenDishes3D
