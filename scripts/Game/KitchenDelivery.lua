-- Game/KitchenDelivery.lua
-- 全店堂食随机点餐（后厨 4 道热菜 + 吧台 4 种酒水）、第一人称胡桃木餐盘端送、
-- 以及「吃完餐盘留在桌面由玩家亲手收走去洗碗」完整餐馆服务闭环：
--   1. 每桌堂食顾客自动随机点餐：1 道后厨招牌菜 + 80% 概率随机加点 1 杯吧台酒水（扎啤/白酒/红酒/威士忌）；
--   2. 玩家做好热菜放上岛台胡桃木餐盘 → 第一人称端起；路过 1F 西侧 4 座酒水台可直接端酒，或顺手把酒杯加到已端热菜的餐盘上一趟送齐；
--   3. 送到顾客桌前按【端给顾客 / 上酒】落桌结账（命中点单奖 + 套餐齐活奖 + 送餐小费）；
--   4. 堂食顾客与前台烧烤顾客吃完后，空油污脏餐盘 + 空酒杯留在桌面上，玩家走近按【收餐盘】收进第一人称脏盘摞端去后厨洗碗池清洗翻台！
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local Player = require("Game.Player")
local FrontBBQProps = require("Game.FrontBBQProps")
local KitchenMenu = require("Game.KitchenMenu")
local ShopEconomy = require("Game.ShopEconomy")

local KitchenDelivery = {}

local FLOOR_Y = 0.57
local TABLE_TOP_Y = FLOOR_Y + 0.78          -- 1F 圆桌顶面 1.35 m
local BAR_TOP_Y = FLOOR_Y + 0.955 + 0.05    -- 1F 吧台外侧木台面 1.575 m
local EAT_DURATION = 14.0                   -- 顾客享用热菜/酒水时长（秒）
local RESPAWN_DELAY = 2.6                   -- 收盘翻台后下一位随机点餐顾客入座间隔（秒）
local DELIVER_TIP = 4                       -- 亲手端菜送达小费
local DRINK_TIP = 3                         -- 亲手端酒送达小费
local MATCH_BONUS = 6                       -- 精准命中顾客随机点单奖励
local COMBO_BONUS = 6                       -- 菜+酒套餐齐活额外小费
local CLEAN_TIP = 2                         -- 亲手收空餐盘翻台整理小费
local DELIVER_RADIUS = 2.30                 -- 桌前上菜/上酒/收餐盘舒适半径（米）
local DRINK_STATION_RADIUS = 1.65           -- 靠近吧台酒水台端酒的舒适半径（米）

---@class KitchenDrinkDef
---@field key "beer"|"baijiu"|"wine"|"whiskey"
---@field name string
---@field short string
---@field price integer

---@type KitchenDrinkDef[]
local DRINK_DEFS = {
    { key = "beer",    name = "冰镇扎啤",   short = "扎啤",   price = 8  },
    { key = "baijiu",  name = "浓香白酒",   short = "白酒",   price = 12 },
    { key = "wine",    name = "干红葡萄酒", short = "红酒",   price = 18 },
    { key = "whiskey", name = "单一威士忌", short = "威士忌", price = 16 },
}

---@type table<string, KitchenDrinkDef>
local DRINK_BY_KEY = {}
for _, dd in ipairs(DRINK_DEFS) do
    DRINK_BY_KEY[dd.key] = dd
end

local RECIPE_IDS = { "friedRice", "stirClam", "beefBallSoup", "prawnPorridge" }

---@class KitchenDishInfo
---@field recipeId string
---@field recipeName string
---@field rating string
---@field reward integer

---@class IslandTrayItem
---@field spotIdx integer
---@field spotPos Vector3
---@field info KitchenDishInfo
---@field node Node
---@field puffs table[]
---@field pop number

---@class DeliveryTarget
---@field key string
---@field label string
---@field seatIdx integer
---@field custX number
---@field custZ number
---@field platePos Vector3
---@field drinkPos Vector3
---@field standPos Vector3
---@field wayPos Vector3
---@field isTable boolean
---@field isAmbient boolean
---@field wantDishId string|nil
---@field wantDrinkKey string|nil
---@field dishServed boolean
---@field drinkServed boolean

---@class DirtyTableTray
---@field id integer
---@field seatIdx integer
---@field label string
---@field pos Vector3
---@field standPos Vector3
---@field wayPos Vector3
---@field isBar boolean
---@field node Node
---@field onCleaned (fun())|nil

---@class AmbientDiner
---@field orderNo integer
---@field seatIdx integer
---@field key string
---@field label string
---@field shortTag string
---@field variant integer
---@field node Node
---@field custX number
---@field custZ number
---@field platePos Vector3
---@field drinkPos Vector3
---@field standPos Vector3
---@field wayPos Vector3
---@field state "ordering"|"eating"|"dirty"|"respawning"
---@field wantDishId string
---@field wantDrinkKey string|nil
---@field dishServed boolean
---@field drinkServed boolean
---@field dishNode Node|nil
---@field dishPuffs table[]
---@field drinkNode Node|nil
---@field timer number
---@field hiddenByBBQ boolean

---@type Scene
local scene_
---@type Node
local root_
---@type table<string, Material>
local materials_
---@type (fun(parent: Node, name: string, base: Vector3, count: integer, spread: number, rise: number): table[])|nil
local buildSteamFn_
---@type (fun(list: table[], on: boolean))|nil
local setSteamFn_
---@type (fun(recipeId: string, parent: Node, localPos: Vector3): Node, table[])|nil
local attachDishFn_

---@type PropBuilderProp|nil
local trayProp_
---@type table<string, PropBuilderProp>
local drinkProps_ = {}
---@type PropBuilderProp|nil
local dirtyTrayProp_
---@type IslandTrayItem[]
local islandTrays_ = {}

-- 第一人称手持餐盘（支持单独端热菜、单独端酒、或「热菜 + 酒水」一盘同端！）
---@type Node|nil
local handRoot_
---@type Node|nil
local handTrayNode_
---@type KitchenDishInfo|nil
local carryingDish_
---@type string|nil
local carryingDrink_
local handBobT_ = 0.0
local lastPlayerX_ = 0.0
local lastPlayerZ_ = 0.0

-- 堂食随机点餐顾客（东前、东后靠窗圆桌，各自动随机点菜 + 点酒，吃完留脏盘等玩家亲手收走翻台！）
---@type AmbientDiner[]
local ambientDiners_ = {}
local ambientBuilt_ = false
local nextOrderNo_ = 1
-- 前台营业在座顾客桌上的热菜/酒水（吃完后同样留脏盘由玩家收）
---@type { targetKey: string, seatIdx: integer, label: string, platePos: Vector3, isTable: boolean, node: Node, puffs: table[], remain: number, pop: number }[]
local bbqServed_ = {}
-- 全店餐桌/吧台上等待玩家亲手收走的油污脏餐盘列表
---@type DirtyTableTray[]
local dirtyTrays_ = {}
local nextDirtyId_ = 1
-- 本帧可上菜/上酒目标
---@type DeliveryTarget[]
local activeTargets_ = {}

---@type (fun(summary: { text: string, totalReward: integer, countServed: boolean }))|nil
local onDeliveredCb_
---@type (fun(): boolean)|nil
local canCarryDirtyFn_
---@type (fun(): boolean)|nil
local addCarryDirtyFn_
---@type (fun(label: string, tip: integer))|nil
local onClearedDirtyCb_

-- ===== 材质、胡桃木餐盘、4 款酒杯与油污脏餐盘 3D 模型 =====

---@param name string
---@param color Color
---@param roughness number
---@param metallic? number
---@param transparent? boolean
local function AddMat(name, color, roughness, metallic, transparent)
    if materials_[name] ~= nil then
        return
    end
    local tech = transparent and "Techniques/PBR/PBRNoTextureAlpha.xml"
        or "Techniques/PBR/PBRNoTexture.xml"
    local m = Material()
    m:SetTechnique(0, cache:GetResource("Technique", tech))
    m:SetShaderParameter("MatDiffColor", Variant(color))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.30, 0.30, 0.30, 18.0)))
    m:SetShaderParameter("Roughness", Variant(roughness))
    m:SetShaderParameter("Metallic", Variant(metallic or 0.0))
    materials_[name] = m
end

local function EnsureMaterials()
    if materials_["kdTrayWood"] == nil then
        local m = Material()
        local tex = cache:GetResource("Texture2D", "image/tex_basket_wood.png")
        if tex ~= nil then
            m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
            m:SetTexture(TU_DIFFUSE, tex)
            m:SetShaderParameter("MatDiffColor", Variant(Color(0.56, 0.36, 0.22, 1.0)))
        else
            m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
            m:SetShaderParameter("MatDiffColor", Variant(Color(0.42, 0.24, 0.14, 1.0)))
        end
        m:SetShaderParameter("MatSpecColor", Variant(Color(0.28, 0.28, 0.28, 16.0)))
        m:SetShaderParameter("Roughness", Variant(0.44))
        m:SetShaderParameter("Metallic", Variant(0.05))
        materials_["kdTrayWood"] = m
    end
    AddMat("kdTrayPad",      Color(0.22, 0.16, 0.13, 1.0), 0.72, 0.0)
    AddMat("kdTrayBrass",    Color(0.84, 0.66, 0.30, 1.0), 0.28, 0.82)
    AddMat("kdGlassClear",   Color(0.92, 0.96, 1.00, 0.42), 0.08, 0.05, true)
    AddMat("kdBeerAmber",    Color(0.95, 0.66, 0.12, 0.92), 0.14, 0.02, true)
    AddMat("kdBeerFoam",     Color(0.99, 0.98, 0.94, 1.0), 0.55, 0.0)
    AddMat("kdBaijiuLiq",    Color(0.94, 0.97, 1.00, 0.68), 0.08, 0.02, true)
    AddMat("kdWineRed",      Color(0.46, 0.04, 0.10, 0.94), 0.12, 0.02, true)
    AddMat("kdWhiskeyGold",  Color(0.76, 0.36, 0.08, 0.92), 0.12, 0.02, true)
    AddMat("kdDirtyStain",   Color(0.42, 0.20, 0.09, 0.92), 0.38, 0.0, true)
    AddMat("kdDirtyOil",     Color(0.72, 0.30, 0.08, 0.88), 0.22, 0.0, true)
    AddMat("kdChopstick",    Color(0.68, 0.20, 0.14, 1.0), 0.46, 0.0)
end

local function BuildSharedProps()
    -- 1. 胡桃木黄铜双把餐盘
    local pb = PropBuilder.new()
    local w, d = 0.44, 0.32
    pb:Add("kdTrayWood", ChamferBoxGeometry(w, 0.014, d, 0.004):Translate(0, 0.007, 0))
    pb:Add("kdTrayPad",  ChamferBoxGeometry(w - 0.044, 0.004, d - 0.044, 0.002):Translate(0, 0.015, 0))
    pb:Add("kdTrayWood", ChamferBoxGeometry(w, 0.024, 0.016, 0.003):Translate(0, 0.018, -d * 0.5 + 0.008))
    pb:Add("kdTrayWood", ChamferBoxGeometry(w, 0.024, 0.016, 0.003):Translate(0, 0.018,  d * 0.5 - 0.008))
    pb:Add("kdTrayWood", ChamferBoxGeometry(0.016, 0.024, d, 0.003):Translate(-w * 0.5 + 0.008, 0.018, 0))
    pb:Add("kdTrayWood", ChamferBoxGeometry(0.016, 0.024, d, 0.003):Translate( w * 0.5 - 0.008, 0.018, 0))
    for _, sx in ipairs({ -w * 0.5 - 0.012, w * 0.5 + 0.012 }) do
        pb:Add("kdTrayBrass", ChamferBoxGeometry(0.016, 0.010, 0.11, 0.003):Translate(sx, 0.028, 0))
        pb:Add("kdTrayBrass", ChamferBoxGeometry(0.016, 0.016, 0.014, 0.002):Translate(sx, 0.020, -0.046))
        pb:Add("kdTrayBrass", ChamferBoxGeometry(0.016, 0.016, 0.014, 0.002):Translate(sx, 0.020,  0.046))
    end
    trayProp_ = pb:Build()

    -- 2. 4 款精致 3D 酒水杯（扎啤 / 白酒 / 红酒 / 威士忌）
    drinkProps_ = {}
    -- (a) 冰镇扎啤：大扎玻璃杯 + 金黄酒液 + 绵密白沫 + 侧把手
    local bBeer = PropBuilder.new()
    bBeer:Add("kdGlassClear", CylinderGeometry(0.044, 0.038, 0.138, 20):Translate(0, 0.069, 0))
    bBeer:Add("kdBeerAmber",  CylinderGeometry(0.039, 0.034, 0.102, 18):Translate(0, 0.056, 0))
    bBeer:Add("kdBeerFoam",   CylinderGeometry(0.041, 0.040, 0.028, 18):Translate(0, 0.120, 0))
    bBeer:Add("kdBeerFoam",   SphereGeometry(0.036, 12, 8):Scale(1.05, 0.42, 1.05):Translate(0, 0.135, 0))
    bBeer:Add("kdGlassClear", ChamferBoxGeometry(0.014, 0.072, 0.014, 0.003):Translate(0.052, 0.070, 0))
    bBeer:Add("kdGlassClear", ChamferBoxGeometry(0.020, 0.012, 0.014, 0.003):Translate(0.044, 0.100, 0))
    bBeer:Add("kdGlassClear", ChamferBoxGeometry(0.020, 0.012, 0.014, 0.003):Translate(0.044, 0.040, 0))
    drinkProps_.beer = bBeer:Build()

    -- (b) 浓香白酒：精巧白瓷小酒盅 + 晶莹酒面 + 迷你酒壶
    local bBaijiu = PropBuilder.new()
    bBaijiu:Add("porcelainW",  LatheGeometry({
        Vector2(0.0, 0.0), Vector2(0.022, 0.0), Vector2(0.028, 0.026),
        Vector2(0.032, 0.058), Vector2(0.028, 0.060), Vector2(0.024, 0.014), Vector2(0.0, 0.014),
    }, 18):Translate(-0.024, 0, 0))
    bBaijiu:Add("kdBaijiuLiq", CylinderGeometry(0.026, 0.023, 0.038, 16):Translate(-0.024, 0.034, 0))
    -- 配套蓝花小白瓷分酒壶
    bBaijiu:Add("porcelainW",  LatheGeometry({
        Vector2(0.0, 0.0), Vector2(0.026, 0.0), Vector2(0.036, 0.035),
        Vector2(0.032, 0.075), Vector2(0.016, 0.105), Vector2(0.020, 0.120), Vector2(0.0, 0.120),
    }, 18):Translate(0.032, 0, 0))
    drinkProps_.baijiu = bBaijiu:Build()

    -- (c) 干红葡萄酒：优雅水晶高脚杯 + 宝石红酒液
    local bWine = PropBuilder.new()
    bWine:Add("kdGlassClear", CylinderGeometry(0.034, 0.034, 0.006, 20):Translate(0, 0.003, 0))
    bWine:Add("kdGlassClear", CylinderGeometry(0.005, 0.006, 0.074, 12):Translate(0, 0.040, 0))
    bWine:Add("kdGlassClear", LatheGeometry({
        Vector2(0.0, 0.074), Vector2(0.014, 0.080), Vector2(0.040, 0.112),
        Vector2(0.038, 0.158), Vector2(0.034, 0.168), Vector2(0.031, 0.168),
        Vector2(0.035, 0.116), Vector2(0.010, 0.084), Vector2(0.0, 0.084),
    }, 20))
    bWine:Add("kdWineRed",    SphereGeometry(0.034, 14, 10):Scale(1.0, 0.82, 1.0):Translate(0, 0.108, 0))
    drinkProps_.wine = bWine:Build()

    -- (d) 单一威士忌：厚底古典晶钻方杯 + 琥珀酒液 + 透明大冰球
    local bWhiskey = PropBuilder.new()
    bWhiskey:Add("kdGlassClear", CylinderGeometry(0.042, 0.039, 0.092, 16):Translate(0, 0.046, 0))
    bWhiskey:Add("kdWhiskeyGold", CylinderGeometry(0.037, 0.035, 0.052, 16):Translate(0, 0.038, 0))
    bWhiskey:Add("kdGlassClear", ChamferBoxGeometry(0.028, 0.026, 0.028, 0.005)
        :ApplyQuaternion(Quaternion(22.0, Vector3.UP)):Translate(0.004, 0.050, 0.002))
    drinkProps_.whiskey = bWhiskey:Build()

    -- 3. 吃完后的 3D 油污脏餐盘（胡桃木底盘 + 沾红油酱渍空瓷盘 + 散落红筷子 + 空杯）
    local bDirty = PropBuilder.new()
    bDirty:Add("kdTrayWood", ChamferBoxGeometry(0.38, 0.014, 0.28, 0.004):Translate(0, 0.007, 0))
    bDirty:Add("kdTrayPad",  ChamferBoxGeometry(0.34, 0.004, 0.24, 0.002):Translate(0, 0.015, 0))
    bDirty:Add("porcelainW", CylinderGeometry(0.125, 0.092, 0.016, 22):Translate(-0.035, 0.024, 0))
    bDirty:Add("porcelainW", TorusGeometry(0.122, 0.007, 6, 22)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(-0.035, 0.032, 0))
    -- 明显油污酱汁残渍，一眼识别待收！
    bDirty:Add("kdDirtyStain", CylinderGeometry(0.064, 0.056, 0.004, 14):Translate(-0.055, 0.033, 0.015))
    bDirty:Add("kdDirtyOil",   CylinderGeometry(0.044, 0.038, 0.004, 12):Translate(0.005, 0.033, -0.026))
    bDirty:Add("kdDirtyStain", SphereGeometry(0.018, 8, 6):Scale(1.3, 0.3, 0.9):Translate(-0.02, 0.035, 0.035))
    -- 斜放一双用过的红漆筷子
    bDirty:Add("kdChopstick", CylinderGeometry(0.003, 0.004, 0.21, 8)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
        :ApplyQuaternion(Quaternion(22.0, Vector3.UP)):Translate(-0.02, 0.040, 0.02))
    bDirty:Add("kdChopstick", CylinderGeometry(0.003, 0.004, 0.21, 8)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
        :ApplyQuaternion(Quaternion(28.0, Vector3.UP)):Translate(-0.01, 0.040, 0.04))
    -- 旁边喝剩一点底的空玻璃杯
    bDirty:Add("kdGlassClear", CylinderGeometry(0.034, 0.030, 0.095, 16):Translate(0.125, 0.062, -0.02))
    dirtyTrayProp_ = bDirty:Build()
end

-- ===== 随机点餐辅助 =====

---@param excludeDishId? string
---@return string dishId, string|nil drinkKey
local function RollRandomDinerOrder(excludeDishId)
    local candidates = {} ---@type string[]
    for _, rid in ipairs(RECIPE_IDS) do
        if rid ~= excludeDishId then
            candidates[#candidates + 1] = rid
        end
    end
    local dishId = candidates[math.random(1, #candidates)] or RECIPE_IDS[1]
    -- 80% 概率顺便随机点 1 杯吧台酒水（扎啤 / 白酒 / 红酒 / 威士忌）
    local drinkKey = nil ---@type string|nil
    if math.random() < 0.80 then
        drinkKey = DRINK_DEFS[math.random(1, #DRINK_DEFS)].key
    end
    return dishId, drinkKey
end

---@param key string
---@return KitchenDrinkDef
function KitchenDelivery.GetDrinkDef(key)
    return DRINK_BY_KEY[key] or DRINK_DEFS[1]
end

--- 生成带热菜和/或酒水的胡桃木餐盘节点
---@param parent Node
---@param name string
---@param pos Vector3
---@param recipeId string|nil
---@param drinkKey string|nil
---@return Node, table[]
local function CreateTrayNode(parent, name, pos, recipeId, drinkKey)
    local node = parent:CreateChild(name)
    node.position = pos
    if trayProp_ ~= nil then
        PropBuilder.Attach(node, trayProp_, materials_)
    end
    local puffs = {}
    if recipeId ~= nil and attachDishFn_ ~= nil then
        local dishX = (drinkKey ~= nil) and -0.055 or 0.0
        local _, dishPuffs = attachDishFn_(recipeId, node, Vector3(dishX, 0.018, 0.0))
        puffs = dishPuffs or {}
    end
    if drinkKey ~= nil and drinkProps_[drinkKey] ~= nil then
        local drinkN = node:CreateChild("TrayDrink_" .. drinkKey)
        drinkN.position = Vector3((recipeId ~= nil) and 0.145 or 0.0, 0.018, 0.0)
        PropBuilder.Attach(drinkN, drinkProps_[drinkKey], materials_)
    end
    return node, puffs
end

local function RebuildHandTrayVisual()
    if handTrayNode_ ~= nil then
        handTrayNode_:Remove()
        handTrayNode_ = nil
    end
    if handRoot_ == nil then
        return
    end
    if carryingDish_ == nil and carryingDrink_ == nil then
        handRoot_:SetDeepEnabled(false)
        return
    end
    handRoot_:SetDeepEnabled(true)
    local rid = carryingDish_ ~= nil and carryingDish_.recipeId or nil
    local n, puffs = CreateTrayNode(handRoot_, "HandCarryTray_" .. tostring(rid or carryingDrink_),
        Vector3(0.0, 0.0, 0.0), rid, carryingDrink_)
    n.scale = Vector3(0.76, 0.76, 0.76)
    if setSteamFn_ ~= nil then
        setSteamFn_(puffs, false)
    end
    handTrayNode_ = n
end

-- ===== 1F 座位桌面几何计算 =====

---@param seatIdx integer
---@param seat CustomerSeat
---@return Vector3 platePos, Vector3 drinkPos, Vector3 standPos, Vector3 wayPos, string label
local function ComputeSeatGeometry(seatIdx, seat)
    if seat.isTable then
        local tx = (seat.x > 0) and 3.55 or -3.55
        local tz = (seat.z < -1.9) and -3.60 or -0.20
        local dx = seat.x - tx
        local dz = seat.z - tz
        local len = math.sqrt(dx * dx + dz * dz)
        local ux = (len > 1e-4) and (dx / len) or 0.0
        local uz = (len > 1e-4) and (dz / len) or 1.0
        -- 切线方向用于热菜旁摆酒杯，绝不重叠
        local pxDir, pzDir = -uz, ux
        local platePos = Vector3(tx + ux * 0.40, TABLE_TOP_Y, tz + uz * 0.40)
        local drinkPos = Vector3(tx + ux * 0.44 + pxDir * 0.25, TABLE_TOP_Y, tz + uz * 0.44 + pzDir * 0.25)
        local standX = (tx > 0) and (tx - 1.58) or (tx + 1.58)
        local standPos = Vector3(standX, FLOOR_Y + 0.015, tz)
        local wayPos = Vector3(seat.x, FLOOR_Y + 2.02, seat.z)
        local side = (tx > 0) and "东" or "西"
        local row = (tz < -1.9) and "前" or "后"
        return platePos, drinkPos, standPos, wayPos, string.format("%s%s圆桌", side, row)
    else
        local platePos = Vector3(seat.x, BAR_TOP_Y, -6.58)
        local drinkPos = Vector3(seat.x + 0.24, BAR_TOP_Y, -6.58)
        local standPos = Vector3(seat.x, FLOOR_Y + 0.015, -4.85)
        local wayPos = Vector3(seat.x, FLOOR_Y + 2.12, seat.z)
        return platePos, drinkPos, standPos, wayPos, string.format("吧台 %d 号客", seatIdx)
    end
end

-- ===== 2 位东排靠窗圆桌随机点餐堂食顾客（吃喝完留脏盘待玩家亲手收走翻台！） =====

local function BuildAmbientDiners()
    if ambientBuilt_ then
        return
    end
    ambientDiners_ = {}
    local seats = FrontBBQProps.SEATS
    ---@type { tx: number, tz: number, variant: integer }[]
    local picks = {
        { tx = 3.55, tz = -3.60, variant = 2 },
        { tx = 3.55, tz = -0.20, variant = 5 },
    }
    local prevDish = nil ---@type string|nil
    for idx, pk in ipairs(picks) do
        local bestSeatIdx = nil ---@type integer|nil
        local bestDist = 999.0
        for sIdx, s in ipairs(seats) do
            if s.isTable then
                local stx = (s.x > 0) and 3.55 or -3.55
                local stz = (s.z < -1.9) and -3.60 or -0.20
                if math.abs(stx - pk.tx) < 0.2 and math.abs(stz - pk.tz) < 0.2 then
                    local d = math.abs(s.x)
                    if d < bestDist then
                        bestDist = d
                        bestSeatIdx = sIdx
                    end
                end
            end
        end
        if bestSeatIdx ~= nil then
            local seat = seats[bestSeatIdx]
            if seat ~= nil then
                local platePos, drinkPos, standPos, wayPos, label = ComputeSeatGeometry(bestSeatIdx, seat)
                local node = FrontBBQProps.AttachSeatedCustomer(
                    root_, "KitchenAmbientDiner" .. idx, pk.variant,
                    seat.x, seat.z, seat.yaw, seat.seatTop, 0.25)
                if node ~= nil then
                    local wantDish, wantDrink = RollRandomDinerOrder(prevDish)
                    prevDish = wantDish
                    local orderNo = nextOrderNo_
                    nextOrderNo_ = nextOrderNo_ + 1
                    local shortTag = (idx == 1) and "东前" or "东后"
                    ambientDiners_[#ambientDiners_ + 1] = {
                        orderNo = orderNo,
                        seatIdx = bestSeatIdx,
                        key = "ambient:" .. tostring(bestSeatIdx),
                        label = label,
                        shortTag = shortTag,
                        variant = pk.variant,
                        node = node,
                        custX = seat.x,
                        custZ = seat.z,
                        platePos = platePos,
                        drinkPos = drinkPos,
                        standPos = standPos,
                        wayPos = wayPos,
                        state = "ordering",
                        wantDishId = wantDish,
                        wantDrinkKey = wantDrink,
                        dishServed = false,
                        drinkServed = false,
                        dishNode = nil,
                        dishPuffs = {},
                        drinkNode = nil,
                        timer = 0.0,
                        hiddenByBBQ = false,
                    }
                end
            end
        end
    end
    if #ambientDiners_ > 0 then
        ambientBuilt_ = true
    end
end

-- ===== 桌面待收油污脏餐盘管理（前台烧烤 + 后厨堂食共用！） =====

--- 在指定桌面/吧台位置放下一只吃完的 3D 油污脏餐盘，等待玩家亲手走近按【收餐盘】收去洗碗
---@param pos Vector3
---@param seatIdx integer
---@param label string
---@param isBar boolean
---@param onCleaned? fun()
function KitchenDelivery.AddTableDirtyTray(pos, seatIdx, label, isBar, onCleaned)
    local id = nextDirtyId_
    nextDirtyId_ = nextDirtyId_ + 1
    local node = root_:CreateChild("DirtyTableTray_" .. tostring(id))
    node.position = pos
    if dirtyTrayProp_ ~= nil then
        PropBuilder.Attach(node, dirtyTrayProp_, materials_)
    end
    local standPos
    if isBar then
        standPos = Vector3(pos.x, FLOOR_Y + 0.015, -4.85)
    else
        local tx = (pos.x > 0) and 3.55 or -3.55
        local tz = (pos.z < -1.9) and -3.60 or -0.20
        local sx = (tx > 0) and (tx - 1.58) or (tx + 1.58)
        standPos = Vector3(sx, FLOOR_Y + 0.015, tz)
    end
    local wayPos = Vector3(pos.x, pos.y + 0.65, pos.z)
    dirtyTrays_[#dirtyTrays_ + 1] = {
        id = id,
        seatIdx = seatIdx,
        label = label,
        pos = pos,
        standPos = standPos,
        wayPos = wayPos,
        isBar = isBar,
        node = node,
        onCleaned = onCleaned,
    }
end

---@return integer
function KitchenDelivery.GetDirtyTrayCount()
    return #dirtyTrays_
end

---@param px number
---@param pz number
---@return DirtyTableTray|nil tray
---@return number dist
---@return integer idx
local function FindNearestDirtyTray(px, pz)
    local best = nil ---@type DirtyTableTray|nil
    local bestD = 9999.0
    local bestIdx = 0
    for i, dt in ipairs(dirtyTrays_) do
        local d1 = math.sqrt((dt.pos.x - px) * (dt.pos.x - px) + (dt.pos.z - pz) * (dt.pos.z - pz))
        local d2 = math.sqrt((dt.standPos.x - px) * (dt.standPos.x - px) + (dt.standPos.z - pz) * (dt.standPos.z - pz))
        local d = math.min(d1, d2)
        if d < bestD then
            bestD = d
            best = dt
            bestIdx = i
        end
    end
    return best, bestD, bestIdx
end

---@return DirtyTableTray|nil
function KitchenDelivery.GetNearestDirtyTray(px, pz)
    local dt = FindNearestDirtyTray(px, pz)
    return dt
end

--- 玩家走近餐桌按【收餐盘】：收走桌面 3D 脏盘、翻台释放座位、直接叠进第一人称手持脏盘摞！
---@param px number
---@param pz number
---@return boolean ok
---@return string reason
function KitchenDelivery.ClearNearestDirtyTray(px, pz)
    local dt, dist, idx = FindNearestDirtyTray(px, pz)
    if dt == nil or dist > DELIVER_RADIUS then
        return false, "走近有空盘的餐桌再收拾"
    end
    if canCarryDirtyFn_ ~= nil and not canCarryDirtyFn_() then
        return false, "手里脏盘端满啦（4/4）！先去后厨水槽放下"
    end
    if addCarryDirtyFn_ ~= nil then
        local added = addCarryDirtyFn_()
        if not added then
            return false, "手里脏盘端满啦！先去后厨水槽放下"
        end
    end
    dt.node:Remove()
    table.remove(dirtyTrays_, idx)
    if dt.onCleaned ~= nil then
        dt.onCleaned()
    end
    if onClearedDirtyCb_ ~= nil then
        onClearedDirtyCb_(dt.label, CLEAN_TIP)
    end
    return true, dt.label
end

-- ===== 4 座 1F 吧台酒水台检测（随时可端酒或给手中的热菜餐盘顺手加酒！） =====

---@param px number
---@param pz number
---@return string|nil drinkKey
---@return integer|nil stationIdx
local function FindNearestDrinkStation(px, pz)
    local DX = FrontBBQProps.DRINK_X
    local DZ = FrontBBQProps.DRINK_Z
    local bestKey = nil ---@type string|nil
    local bestIdx = nil ---@type integer|nil
    local bestD = 9999.0
    -- 允许站在吧台内侧过道或吧台外侧客席靠近酒水台时轻松端酒
    if px < -5.2 or px > -2.1 or pz < -9.2 or pz > -4.8 then
        return nil, nil
    end
    for i = 1, #DRINK_DEFS do
        local x = DX[i]
        if x ~= nil then
            local d = math.sqrt((x - px) * (x - px) + (DZ - pz) * (DZ - pz))
            if d < bestD then
                bestD = d
                bestKey = DRINK_DEFS[i].key
                bestIdx = i
            end
        end
    end
    if bestD <= DRINK_STATION_RADIUS then
        return bestKey, bestIdx
    end
    return nil, nil
end

--- 返回某位堂食顾客当前最需要的一杯酒水对应的酒水台站位（用于引导玩家去吧台端酒）
---@return { drinkKey: string, def: KitchenDrinkDef, standPos: Vector3, wayPos: Vector3, tableLabel: string }|nil
function KitchenDelivery.GetNeededDrinkStation()
    for _, ad in ipairs(ambientDiners_) do
        if not ad.hiddenByBBQ and ad.state == "ordering" and ad.wantDrinkKey ~= nil and not ad.drinkServed then
            local dk = ad.wantDrinkKey
            for i, dd in ipairs(DRINK_DEFS) do
                if dd.key == dk then
                    local sx = FrontBBQProps.DRINK_X[i] or -3.86
                    local sz = FrontBBQProps.DRINK_Z
                    return {
                        drinkKey = dk,
                        def = dd,
                        standPos = Vector3(sx, FLOOR_Y + 0.015, -5.45),
                        wayPos = Vector3(sx, BAR_TOP_Y + 0.55, sz),
                        tableLabel = ad.label,
                    }
                end
            end
        end
    end
    return nil
end

--- 从吧台酒水台端起 1 杯指定酒水（消耗真实库存；若已端热菜则直接加到同一个木餐盘一趟端走！）
---@param drinkKey string
---@return boolean ok
---@return string msg
function KitchenDelivery.TakeDrinkFromStation(drinkKey)
    if carryingDrink_ ~= nil then
        return false, "餐盘上已经端着一杯酒啦，先送给顾客吧"
    end
    local dd = KitchenDelivery.GetDrinkDef(drinkKey)
    if not ShopEconomy.CanConsume(drinkKey, 1) then
        return false, dd.name .. "缺货啦！按 B 打开【食材采购 → 吧台酒水】补货"
    end
    ShopEconomy.Consume(drinkKey, 1)
    carryingDrink_ = drinkKey
    handBobT_ = 0.0
    RebuildHandTrayVisual()
    if carryingDish_ ~= nil then
        return true, string.format("餐盘加配【%s】！热菜美酒一趟端给顾客", dd.name)
    end
    return true, string.format("已端起【%s】！送到点酒的顾客桌前", dd.name)
end

-- ===== 同步本帧所有活跃送餐/送酒目标 =====

---@param targetKey string
---@return boolean
local function HasBBQServed(targetKey)
    for _, ts in ipairs(bbqServed_) do
        if ts.targetKey == targetKey then
            return true
        end
    end
    return false
end

---@param bbqDiners? { seatIdx: integer, x: number, z: number, yaw: number, seatTop: number, isTable: boolean, label: string }[]
local function RebuildActiveTargets(bbqDiners)
    activeTargets_ = {}
    local occupiedSeats = {} ---@type table<integer, boolean>

    if bbqDiners ~= nil then
        for _, bd in ipairs(bbqDiners) do
            occupiedSeats[bd.seatIdx] = true
            local seat = FrontBBQProps.SEATS[bd.seatIdx]
            if seat ~= nil then
                local platePos, drinkPos, standPos, wayPos, label = ComputeSeatGeometry(bd.seatIdx, seat)
                local key = "bbq:" .. tostring(bd.seatIdx)
                if not HasBBQServed(key) then
                    activeTargets_[#activeTargets_ + 1] = {
                        key = key,
                        label = (bd.label ~= nil and bd.label ~= "") and bd.label or label,
                        seatIdx = bd.seatIdx,
                        custX = bd.x,
                        custZ = bd.z,
                        platePos = platePos,
                        drinkPos = drinkPos,
                        standPos = standPos,
                        wayPos = wayPos,
                        isTable = bd.isTable,
                        isAmbient = false,
                        wantDishId = nil,
                        wantDrinkKey = nil,
                        dishServed = false,
                        drinkServed = false,
                    }
                end
            end
        end
    end

    for _, ad in ipairs(ambientDiners_) do
        local hide = (occupiedSeats[ad.seatIdx] == true) or (ad.state == "dirty") or (ad.state == "respawning")
        if ad.hiddenByBBQ ~= hide then
            ad.hiddenByBBQ = hide
            ad.node:SetDeepEnabled(not hide)
        end
        if not hide and ad.state == "ordering" then
            activeTargets_[#activeTargets_ + 1] = {
                key = ad.key,
                label = ad.label,
                seatIdx = ad.seatIdx,
                custX = ad.custX,
                custZ = ad.custZ,
                platePos = ad.platePos,
                drinkPos = ad.drinkPos,
                standPos = ad.standPos,
                wayPos = ad.wayPos,
                isTable = true,
                isAmbient = true,
                wantDishId = ad.wantDishId,
                wantDrinkKey = ad.wantDrinkKey,
                dishServed = ad.dishServed,
                drinkServed = ad.drinkServed,
            }
        end
    end
end

-- ===== 岛台餐盘管理 =====

---@param spotIdx integer
---@param spotPos Vector3
---@param info KitchenDishInfo
function KitchenDelivery.PlaceOnIslandTray(spotIdx, spotPos, info)
    for i = #islandTrays_, 1, -1 do
        if islandTrays_[i].spotIdx == spotIdx then
            islandTrays_[i].node:Remove()
            table.remove(islandTrays_, i)
        end
    end
    local node, puffs = CreateTrayNode(root_, "IslandTray_" .. info.recipeId .. "_" .. tostring(spotIdx),
        spotPos, info.recipeId, nil)
    node.scale = Vector3(0.65, 0.65, 0.65)
    islandTrays_[#islandTrays_ + 1] = {
        spotIdx = spotIdx,
        spotPos = spotPos,
        info = info,
        node = node,
        puffs = puffs,
        pop = 0.0,
    }
end

---@return boolean
function KitchenDelivery.HasPendingTray()
    return #islandTrays_ > 0
end

---@return integer
function KitchenDelivery.GetPendingCount()
    return #islandTrays_
end

---@return boolean
function KitchenDelivery.IsCarrying()
    return carryingDish_ ~= nil or carryingDrink_ ~= nil
end

---@return KitchenDishInfo|nil
function KitchenDelivery.GetCarryDish()
    return carryingDish_
end

---@return string|nil
function KitchenDelivery.GetCarryDrink()
    return carryingDrink_
end

---@param px number
---@param pz number
---@return KitchenDishInfo|nil
function KitchenDelivery.PickupTray(px, pz)
    if carryingDish_ ~= nil or #islandTrays_ == 0 then
        return nil
    end
    local bestIdx = #islandTrays_
    local bestD2 = 9999.0
    for i, tr in ipairs(islandTrays_) do
        local dx = tr.spotPos.x - px
        local dz = tr.spotPos.z - pz
        local d2 = dx * dx + dz * dz
        if d2 < bestD2 then
            bestD2 = d2
            bestIdx = i
        end
    end
    local picked = table.remove(islandTrays_, bestIdx)
    if picked == nil then
        return nil
    end
    picked.node:Remove()
    carryingDish_ = picked.info
    handBobT_ = 0.0
    RebuildHandTrayVisual()
    return carryingDish_
end

---@param spotIdx integer
---@param spotPos Vector3
---@return boolean
function KitchenDelivery.PutBackTray(spotIdx, spotPos)
    if carryingDish_ == nil then
        return false
    end
    local info = carryingDish_
    carryingDish_ = nil
    RebuildHandTrayVisual()
    KitchenDelivery.PlaceOnIslandTray(spotIdx, spotPos, info)
    return true
end

-- ===== 智能目标匹配（优先精准匹配点这道菜 / 这杯酒的顾客！） =====

---@param tg DeliveryTarget
---@return boolean
local function TargetCanAcceptCarry(tg)
    if carryingDish_ ~= nil and not tg.dishServed then
        return true
    end
    if carryingDrink_ ~= nil and not tg.drinkServed then
        return true
    end
    return false
end

---@param px number
---@param pz number
---@return DeliveryTarget|nil target
---@return number dist
function KitchenDelivery.FindNearestTarget(px, pz)
    local best = nil ---@type DeliveryTarget|nil
    local bestD = 9999.0
    for _, tg in ipairs(activeTargets_) do
        if TargetCanAcceptCarry(tg) then
            local d1 = math.sqrt((tg.custX - px) * (tg.custX - px) + (tg.custZ - pz) * (tg.custZ - pz))
            local d2 = math.sqrt((tg.standPos.x - px) * (tg.standPos.x - px) + (tg.standPos.z - pz) * (tg.standPos.z - pz))
            local d = math.min(d1, d2)
            if d < bestD then
                bestD = d
                best = tg
            end
        end
    end
    return best, bestD
end

--- 推荐送餐/送酒目标：优先指给正好点了手里这道热菜/这款酒水的顾客！
---@param px number
---@param pz number
---@return DeliveryTarget|nil
function KitchenDelivery.GetRecommendedTarget(px, pz)
    local bestMatch = nil ---@type DeliveryTarget|nil
    local bestScore = -1
    local bestDist = 9999.0
    for _, tg in ipairs(activeTargets_) do
        if TargetCanAcceptCarry(tg) then
            local score = 0
            if carryingDish_ ~= nil and not tg.dishServed and tg.wantDishId == carryingDish_.recipeId then
                score = score + 2
            end
            if carryingDrink_ ~= nil and not tg.drinkServed and tg.wantDrinkKey == carryingDrink_ then
                score = score + 2
            end
            local d = math.sqrt((tg.standPos.x - px) * (tg.standPos.x - px) + (tg.standPos.z - pz) * (tg.standPos.z - pz))
            if score > bestScore or (score == bestScore and d < bestDist) then
                bestScore = score
                bestDist = d
                bestMatch = tg
            end
        end
    end
    return bestMatch
end

---@param key string
---@return AmbientDiner|nil
local function FindAmbientByKey(key)
    for _, ad in ipairs(ambientDiners_) do
        if ad.key == key then
            return ad
        end
    end
    return nil
end

--- 端到顾客桌前上菜/上酒并结账！
---@param px number
---@param pz number
---@return boolean ok
function KitchenDelivery.DeliverToCustomer(px, pz)
    if carryingDish_ == nil and carryingDrink_ == nil then
        return false
    end
    local tg, dist = KitchenDelivery.FindNearestTarget(px, pz)
    if tg == nil or dist > DELIVER_RADIUS then
        return false
    end

    local totalReward = 0
    local parts = {} ---@type string[]
    local deliveredDish = false
    local ad = tg.isAmbient and FindAmbientByKey(tg.key) or nil

    -- 1. 上热菜
    if carryingDish_ ~= nil and not tg.dishServed then
        local info = carryingDish_
        carryingDish_ = nil
        deliveredDish = true
        local dishPay = info.reward + DELIVER_TIP
        local matchTag = ""
        if tg.wantDishId ~= nil and tg.wantDishId == info.recipeId then
            dishPay = dishPay + MATCH_BONUS
            matchTag = "·点单命中!"
        end
        totalReward = totalReward + dishPay
        parts[#parts + 1] = string.format("%s(%s%s)", info.recipeName, info.rating, matchTag)

        if ad ~= nil then
            local node, puffs = CreateTrayNode(root_, "TableServed_" .. info.recipeId .. "_" .. ad.key,
                ad.platePos, info.recipeId, nil)
            ad.dishNode = node
            ad.dishPuffs = puffs
            ad.dishServed = true
        else
            local node, puffs = CreateTrayNode(root_, "TableServed_" .. info.recipeId .. "_" .. tg.key,
                tg.platePos, info.recipeId, nil)
            bbqServed_[#bbqServed_ + 1] = {
                targetKey = tg.key,
                seatIdx = tg.seatIdx,
                label = tg.label,
                platePos = tg.platePos,
                isTable = tg.isTable,
                node = node,
                puffs = puffs,
                remain = EAT_DURATION,
                pop = 0.0,
            }
        end
    end

    -- 2. 上酒水
    if carryingDrink_ ~= nil and not tg.drinkServed then
        local dk = carryingDrink_
        local dd = KitchenDelivery.GetDrinkDef(dk)
        carryingDrink_ = nil
        local drinkPay = dd.price + DRINK_TIP
        local matchTag = ""
        if tg.wantDrinkKey ~= nil and tg.wantDrinkKey == dk then
            drinkPay = drinkPay + 3
            matchTag = "·对口!"
        end
        totalReward = totalReward + drinkPay
        parts[#parts + 1] = string.format("%s(%s)", dd.name, matchTag ~= "" and "点单对口" or "畅饮")

        if ad ~= nil then
            local dn = root_:CreateChild("TableDrink_" .. dk .. "_" .. ad.key)
            dn.position = ad.drinkPos
            if drinkProps_[dk] ~= nil then
                PropBuilder.Attach(dn, drinkProps_[dk], materials_)
            end
            ad.drinkNode = dn
            ad.drinkServed = true
        else
            local dn = root_:CreateChild("TableDrink_" .. dk .. "_" .. tg.key)
            dn.position = tg.drinkPos
            if drinkProps_[dk] ~= nil then
                PropBuilder.Attach(dn, drinkProps_[dk], materials_)
            end
            bbqServed_[#bbqServed_ + 1] = {
                targetKey = tg.key .. "_drink",
                seatIdx = tg.seatIdx,
                label = tg.label,
                platePos = tg.drinkPos,
                isTable = tg.isTable,
                node = dn,
                puffs = {},
                remain = EAT_DURATION,
                pop = 0.0,
            }
        end
    end

    -- 3. 堂食顾客整单齐活判定（热菜已上，且没点酒或酒也上齐 → 套餐奖励并开始享用！）
    local comboNote = ""
    if ad ~= nil then
        local drinkDone = (ad.wantDrinkKey == nil) or ad.drinkServed
        if ad.dishServed and drinkDone then
            if ad.wantDrinkKey ~= nil then
                totalReward = totalReward + COMBO_BONUS
                comboNote = string.format(" · 菜酒齐活+¥%d", COMBO_BONUS)
            end
            ad.state = "eating"
            ad.timer = EAT_DURATION
        end
    end

    RebuildHandTrayVisual()

    if totalReward > 0 and onDeliveredCb_ ~= nil then
        local text = string.format("已上桌（%s）：%s +¥%d%s",
            tg.label, table.concat(parts, " + "), totalReward, comboNote)
        onDeliveredCb_({
            text = text,
            totalReward = totalReward,
            countServed = deliveredDish,
        })
        return true
    end
    return false
end

--- 构建左侧「堂食非烧烤订单栏」的标准订单卡数据（最多 3 张：点餐中 / 享用中 / 待收空盘）
---@param activeRecipeId string   当前正在灶台做的菜（"idle" 表示未在做）
---@return KitchenOrderCardData[]
function KitchenDelivery.BuildOrderCards(activeRecipeId)
    local cards = {} ---@type KitchenOrderCardData[]

    -- 1. 堂食顾客随机点餐单（后厨热菜 + 吧台酒水）
    for _, ad in ipairs(ambientDiners_) do
        if not ad.hiddenByBBQ and (ad.state == "ordering" or ad.state == "eating") then
            local rec = KitchenMenu.GetRecipe(ad.wantDishId)
            local drinkDef = ad.wantDrinkKey ~= nil and KitchenDelivery.GetDrinkDef(ad.wantDrinkKey) or nil
            local dishMark = ad.dishServed and "✓" or "○"
            local itemParts = { dishMark .. " " .. rec.name }
            local estTotal = rec.baseReward + DELIVER_TIP + MATCH_BONUS
            if drinkDef ~= nil then
                local drinkMark = ad.drinkServed and "✓" or "○"
                itemParts[#itemParts + 1] = drinkMark .. " " .. drinkDef.short
                estTotal = estTotal + drinkDef.price + DRINK_TIP + COMBO_BONUS
            end

            local isMakingThis = (activeRecipeId == ad.wantDishId) and (not ad.dishServed)
            local isCarryingMatch = (carryingDish_ ~= nil and carryingDish_.recipeId == ad.wantDishId and not ad.dishServed)
                or (carryingDrink_ ~= nil and ad.wantDrinkKey == carryingDrink_ and not ad.drinkServed)
            local status, statusBg, foot, progress, barCol
            if ad.state == "eating" then
                status = "享用中"
                statusBg = { 76, 196, 128, 255 }
                foot = string.format("用餐中 · %ds 后收盘", math.max(1, math.ceil(ad.timer)))
                progress = math.max(0.0, math.min(1.0, ad.timer / EAT_DURATION))
                barCol = { 76, 196, 128, 255 }
            elseif isCarryingMatch then
                status = "送餐中"
                statusBg = { 246, 174, 46, 255 }
                foot = "端去 " .. ad.label .. " 上桌！"
                progress = ad.dishServed and 0.75 or 0.55
                barCol = { 246, 174, 46, 255 }
            elseif isMakingThis then
                status = "制作中"
                statusBg = { 246, 174, 46, 255 }
                foot = "正在制作 · 约¥" .. tostring(estTotal)
                progress = 0.45
                barCol = { 246, 174, 46, 255 }
            elseif ad.dishServed and drinkDef ~= nil and not ad.drinkServed then
                status = "待上酒"
                statusBg = { 72, 172, 240, 255 }
                foot = "去吧台西侧端 " .. drinkDef.short
                progress = 0.60
                barCol = { 72, 172, 240, 255 }
            else
                status = "待出餐"
                statusBg = { 236, 98, 76, 255 }
                foot = string.format("点卡切菜 · 约¥%d", estTotal)
                progress = (ad.drinkServed and 0.40 or 0.12)
                barCol = { 236, 98, 76, 255 }
            end

            local stripCol = { rec.accentColor[1], rec.accentColor[2], rec.accentColor[3], 255 }
            cards[#cards + 1] = {
                tag = ad.shortTag,
                stripColor = stripCol,
                title = string.format("#%02d %s", ad.orderNo, ad.label),
                status = status,
                statusBg = statusBg,
                items = table.concat(itemParts, "  "),
                foot = foot,
                progress = progress,
                barColor = barCol,
                highlight = isMakingThis or isCarryingMatch,
                dishId = (not ad.dishServed) and ad.wantDishId or nil,
            }
            if #cards >= 3 then
                break
            end
        end
    end

    -- 2. 吃完留桌待收的空餐盘单（补进左侧订单卡，一眼看见哪张桌要收拾翻台！）
    for _, dt in ipairs(dirtyTrays_) do
        if #cards >= 3 then
            break
        end
        cards[#cards + 1] = {
            tag = "收盘",
            stripColor = { 56, 178, 214, 255 },
            title = dt.label,
            status = "待收盘",
            statusBg = { 56, 178, 214, 255 },
            items = "空油污餐盘 · 吃完待收走",
            foot = "走近按 E 收走去洗碗",
            progress = 1.0,
            barColor = { 56, 178, 214, 255 },
            highlight = false,
            dishId = nil,
        }
    end

    return cards
end

--- 返回当前堂食随机点餐摘要（供 CookingHUD 右侧常驻展示，零新增遮挡面板！）
---@return { text: string, state: "done"|"current"|"todo"|"info" }[]
function KitchenDelivery.GetOrderSummaryLines()
    ---@type { text: string, state: "done"|"current"|"todo"|"info" }[]
    local lines = {}
    for _, ad in ipairs(ambientDiners_) do
        if not ad.hiddenByBBQ and ad.state == "ordering" then
            local rec = KitchenMenu.GetRecipe(ad.wantDishId)
            local dishPart = ad.dishServed and ("✓" .. rec.name) or rec.name
            local drinkPart = ""
            if ad.wantDrinkKey ~= nil then
                local dd = KitchenDelivery.GetDrinkDef(ad.wantDrinkKey)
                drinkPart = " + " .. (ad.drinkServed and ("✓" .. dd.short) or dd.short)
            end
            lines[#lines + 1] = {
                text = string.format("%s点单：%s%s", ad.label, dishPart, drinkPart),
                state = "current",
            }
        elseif ad.state == "eating" then
            lines[#lines + 1] = {
                text = string.format("%s正在享用热菜（%ds）", ad.label, math.max(1, math.ceil(ad.timer))),
                state = "info",
            }
        end
    end
    if #dirtyTrays_ > 0 then
        lines[#lines + 1] = {
            text = string.format("待收空餐盘：%d 桌（走近按 E 收盘）", #dirtyTrays_),
            state = "current",
        }
    end
    return lines
end

--- 判定玩家当前位置可执行的端盘 / 吧台端酒 / 上菜 / 收空餐盘动作
---@param px number
---@param pz number
---@param inPassStation boolean
---@param allowBarDrink boolean   是否允许在吧台酒水台直接端酒（晚班正在吧台内烤串时由前台管）
---@return string|nil action   "deliverDish" | "addDrink" | "pickupDrink" | "putBackTray" | "pickupTray" | "clearDirtyTray"
---@return string|nil label
---@return string|nil extraArg  酒水 key 等附加信息
function KitchenDelivery.EvaluateAction(px, pz, inPassStation, allowBarDrink)
    -- 1. 手里正端着餐盘（热菜或酒水）
    if KitchenDelivery.IsCarrying() then
        local tg, dist = KitchenDelivery.FindNearestTarget(px, pz)
        if tg ~= nil and dist <= DELIVER_RADIUS then
            local lbl = (carryingDish_ ~= nil and carryingDrink_ ~= nil) and "上菜上酒"
                or (carryingDish_ ~= nil and "端给顾客" or "端酒上桌")
            return "deliverDish", lbl, nil
        end
        -- 手里端着热菜还没加酒，路过吧台酒水台可顺手加酒！
        if carryingDrink_ == nil and allowBarDrink then
            local dk = FindNearestDrinkStation(px, pz)
            if dk ~= nil then
                local dd = KitchenDelivery.GetDrinkDef(dk)
                return "addDrink", "加" .. dd.short, dk
            end
        end
        if carryingDish_ ~= nil and inPassStation then
            return "putBackTray", "放回岛台", nil
        end
        return nil, nil, nil
    end

    -- 2. 空手靠近有吃完脏盘的餐桌/吧台 → 亲手收餐盘！
    local dt, dDist = FindNearestDirtyTray(px, pz)
    if dt ~= nil and dDist <= DELIVER_RADIUS then
        return "clearDirtyTray", "收餐盘", nil
    end

    -- 3. 空手站在岛台出餐口且有待端热菜餐盘 → 端起餐盘！
    if #islandTrays_ > 0 and inPassStation then
        return "pickupTray", "端起餐盘", nil
    end

    -- 4. 空手站在吧台 4 座酒水台前 → 端酒送堂食顾客！
    if allowBarDrink then
        local dk = FindNearestDrinkStation(px, pz)
        if dk ~= nil then
            local dd = KitchenDelivery.GetDrinkDef(dk)
            return "pickupDrink", "端" .. dd.short, dk
        end
    end

    return nil, nil, nil
end

---@param cb fun(summary: { text: string, totalReward: integer, countServed: boolean })|nil
function KitchenDelivery.SetOnDelivered(cb)
    onDeliveredCb_ = cb
end

---@param canCarryFn (fun(): boolean)|nil
---@param addCarryFn (fun(): boolean)|nil
---@param onClearedCb? fun(label: string, tip: integer)
function KitchenDelivery.SetDirtyClearHooks(canCarryFn, addCarryFn, onClearedCb)
    canCarryDirtyFn_ = canCarryFn
    addCarryDirtyFn_ = addCarryFn
    onClearedDirtyCb_ = onClearedCb
end

--- 每帧更新手持轻晃、热气、堂食顾客享用倒计时（吃完留在桌面成油污脏盘！）与翻台新随机点单
---@param dt number
---@param px number
---@param pz number
---@param steamTime number
---@param updateSteamFn fun(list: table[], t: number)
---@param bbqDiners? { seatIdx: integer, x: number, z: number, yaw: number, seatTop: number, isTable: boolean, label: string }[]
function KitchenDelivery.Update(dt, px, pz, steamTime, updateSteamFn, bbqDiners)
    if root_ == nil then
        return
    end
    if not ambientBuilt_ then
        BuildAmbientDiners()
    end
    RebuildActiveTargets(bbqDiners)

    -- 1. 岛台待端餐盘弹出 + 热气
    for _, tr in ipairs(islandTrays_) do
        if tr.pop < 1.0 then
            tr.pop = math.min(1.0, tr.pop + dt / 0.22)
            local s = 0.65 + 0.35 * math.sin(tr.pop * math.pi * 0.5)
            tr.node.scale = Vector3(s, s, s)
        end
        updateSteamFn(tr.puffs, steamTime)
    end

    -- 2. 第一人称手持餐盘步态自然轻晃
    local moveSpeed = math.sqrt((px - lastPlayerX_) * (px - lastPlayerX_) + (pz - lastPlayerZ_) * (pz - lastPlayerZ_))
    lastPlayerX_, lastPlayerZ_ = px, pz
    if KitchenDelivery.IsCarrying() and handRoot_ ~= nil then
        local walking = moveSpeed > 0.002
        handBobT_ = handBobT_ + dt * (walking and 8.5 or 2.2)
        local ampY = walking and 0.012 or 0.004
        local ampX = walking and 0.010 or 0.003
        handRoot_.position = Vector3(
            0.08 + math.sin(handBobT_ * 0.5) * ampX,
            -0.21 + math.abs(math.sin(handBobT_)) * ampY,
            0.60)
        handRoot_.rotation = Quaternion(-18.0 + math.sin(handBobT_) * (walking and 2.0 or 0.5), Vector3.RIGHT)
            * Quaternion(math.cos(handBobT_ * 0.5) * (walking and 2.2 or 0.4), Vector3.FORWARD)
    end

    -- 3. 堂食随机点餐顾客享用完毕 → 原地留油污脏餐盘在桌上，等玩家亲手收走后才翻台迎新随机点单顾客！
    for _, ad in ipairs(ambientDiners_) do
        if ad.dishPuffs ~= nil and #ad.dishPuffs > 0 then
            updateSteamFn(ad.dishPuffs, steamTime)
        end
        if ad.state == "eating" then
            ad.timer = ad.timer - dt
            if ad.timer <= 0.0 then
                -- 移除食物餐盘与酒杯，原地留下待收的油污脏餐盘！
                if ad.dishNode ~= nil then
                    ad.dishNode:Remove()
                    ad.dishNode = nil
                end
                ad.dishPuffs = {}
                if ad.drinkNode ~= nil then
                    ad.drinkNode:Remove()
                    ad.drinkNode = nil
                end
                ad.state = "dirty"
                ad.node:SetDeepEnabled(false)
                ad.hiddenByBBQ = true
                local targetAd = ad
                KitchenDelivery.AddTableDirtyTray(ad.platePos, ad.seatIdx, ad.label, false, function()
                    targetAd.state = "respawning"
                    targetAd.timer = RESPAWN_DELAY
                end)
            end
        elseif ad.state == "respawning" then
            ad.timer = ad.timer - dt
            if ad.timer <= 0.0 then
                -- 玩家收拾干净后迎来下一位新随机点餐顾客（单号递增）！
                local newDish, newDrink = RollRandomDinerOrder(ad.wantDishId)
                ad.orderNo = nextOrderNo_
                nextOrderNo_ = nextOrderNo_ + 1
                ad.wantDishId = newDish
                ad.wantDrinkKey = newDrink
                ad.dishServed = false
                ad.drinkServed = false
                ad.state = "ordering"
                ad.hiddenByBBQ = false
                ad.node:SetDeepEnabled(true)
            end
        end
    end

    -- 4. 送到前台营业顾客桌上的热菜/酒水：享用完毕同样原位留脏盘由玩家收走！
    for i = #bbqServed_, 1, -1 do
        local bs = bbqServed_[i]
        if bs.pop < 1.0 then
            bs.pop = math.min(1.0, bs.pop + dt / 0.24)
            local s = 0.62 + 0.38 * math.sin(bs.pop * math.pi * 0.5)
            bs.node.scale = Vector3(s, s, s)
        end
        updateSteamFn(bs.puffs, steamTime)
        bs.remain = bs.remain - dt
        if bs.remain <= 0.0 then
            bs.node:Remove()
            table.remove(bbqServed_, i)
            -- 仅热菜产生餐桌脏盘（不重复叠加）
            if not bs.targetKey:find("_drink$") then
                KitchenDelivery.AddTableDirtyTray(bs.platePos, bs.seatIdx, bs.label, not bs.isTable, nil)
            end
        end
    end
end

---@return { carrying: boolean, carryRecipe: string|nil, carryDrink: string|nil, pendingTrays: integer, dirtyTrays: integer, targets: integer, orders: { label: string, dishId: string, drinkKey: string|nil, state: string }[] }
function KitchenDelivery.GetState()
    local orders = {} ---@type { label: string, dishId: string, drinkKey: string|nil, state: string }[]
    for _, ad in ipairs(ambientDiners_) do
        orders[#orders + 1] = {
            label = ad.label,
            dishId = ad.wantDishId,
            drinkKey = ad.wantDrinkKey,
            state = ad.state,
        }
    end
    return {
        carrying = KitchenDelivery.IsCarrying(),
        carryRecipe = carryingDish_ ~= nil and carryingDish_.recipeId or nil,
        carryDrink = carryingDrink_,
        pendingTrays = #islandTrays_,
        dirtyTrays = #dirtyTrays_,
        targets = #activeTargets_,
        orders = orders,
    }
end

-- ===== 构建入口 =====

---@param scene Scene
---@param materials table<string, Material>
---@param buildSteamFn fun(parent: Node, name: string, base: Vector3, count: integer, spread: number, rise: number): table[]
---@param setSteamFn fun(list: table[], on: boolean)
---@param attachDishFn fun(recipeId: string, parent: Node, localPos: Vector3): Node, table[]
function KitchenDelivery.Build(scene, materials, buildSteamFn, setSteamFn, attachDishFn)
    scene_ = scene
    materials_ = materials
    buildSteamFn_ = buildSteamFn
    setSteamFn_ = setSteamFn
    attachDishFn_ = attachDishFn
    islandTrays_ = {}
    bbqServed_ = {}
    dirtyTrays_ = {}
    activeTargets_ = {}
    ambientDiners_ = {}
    ambientBuilt_ = false
    nextOrderNo_ = 1
    carryingDish_ = nil
    carryingDrink_ = nil
    handTrayNode_ = nil
    handBobT_ = 0.0
    nextDirtyId_ = 1

    root_ = scene_:CreateChild("KitchenDeliveryDynamics")
    EnsureMaterials()
    BuildSharedProps()
    BuildAmbientDiners()

    local cam = Player.GetCameraNode()
    if cam ~= nil then
        handRoot_ = cam:CreateChild("KitchenHandTrayRoot")
        handRoot_.position = Vector3(0.08, -0.21, 0.60)
        handRoot_.rotation = Quaternion(-18.0, Vector3.RIGHT)
        handRoot_:SetDeepEnabled(false)
    end
    print("[KitchenDelivery] 堂食随机点餐（4 道热菜 + 4 种酒水）与餐桌收盘翻台闭环已就绪")
end

return KitchenDelivery
