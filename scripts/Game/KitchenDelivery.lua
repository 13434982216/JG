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
local PlateStock = require("Game.PlateStock")

local KitchenDelivery = {}

local ISLAND_PASS_SPOTS = {
    Vector3(9.42, 1.47, -7.01),
    Vector3(9.22, 1.47, -6.59),
    Vector3(9.84, 1.47, -6.59),
}

local FLOOR_Y = 0.57
local TABLE_TOP_Y = FLOOR_Y + 0.78          -- 1F 圆桌顶面 1.35 m
local BAR_TOP_Y = FLOOR_Y + 0.955 + 0.05    -- 1F 吧台外侧木台面 1.575 m
local EAT_DURATION = 14.0                   -- 顾客享用热菜/酒水时长（秒）
local RESPAWN_DELAY = 0.6                   -- 收盘翻台后下一位随机点餐顾客迅速推门入座（减少空窗期）
local DELIVER_TIP = 4                       -- 亲手端菜送达小费
local DRINK_TIP = 3                         -- 亲手端酒送达小费
local MATCH_BONUS = 6                       -- 精准命中顾客随机点单奖励
local COMBO_BONUS = 6                       -- 菜+酒套餐齐活额外小费
local CLEAN_TIP = 2                         -- 亲手收空餐盘翻台整理小费
local DELIVER_RADIUS = 2.65                 -- 桌前上菜/上酒/收餐盘舒适半径（米，覆盖圆桌任意一侧）
local DRINK_STATION_RADIUS = 2.35           -- 靠近吧台酒水台端酒的舒适半径（米，吧台内外两侧均轻松触发）
local TRASH_X = 7.38                        -- 后厨前左角不锈钢垃圾桶（对齐 BarKitchen.lua）
local TRASH_Z = -4.62
local TRASH_RADIUS = 1.55                   -- 靠近垃圾桶倒掉错菜/错酒半径（米）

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
---@field dynHandle DynamicCustomerHandle|nil
---@field custX number
---@field custZ number
---@field seatYaw number
---@field seatTop number
---@field curX number
---@field curY number
---@field curZ number
---@field yaw number
---@field path CustomerWaypoint[]|nil
---@field pathLen number
---@field walkT number
---@field walkDur number
---@field walkPhase number
---@field walkAmt number
---@field sitAmt number
---@field enteredDoor boolean
---@field platePos Vector3
---@field drinkPos Vector3
---@field standPos Vector3
---@field wayPos Vector3
---@field trayYaw number
---@field state "walking_in"|"ordering"|"eating"|"dirty"|"respawning"
---@field wantDishId string
---@field wantDrinkKey string|nil
---@field dishServed boolean
---@field drinkServed boolean
---@field staffDeliveringDish boolean
---@field staffDeliveringDrink boolean
---@field staffCooking boolean
---@field staffRunnerName string|nil
---@field staffDrinkRunnerName string|nil
---@field drinkReadyOnBar boolean
---@field dishNode Node|nil
---@field dishPuffs table[]
---@field drinkNode Node|nil
---@field timer number
---@field hiddenByBBQ boolean

---@class AmbientLeavingUnit
---@field dynHandle DynamicCustomerHandle
---@field state "standup"|"walking_out"
---@field standT number
---@field x number
---@field y number
---@field z number
---@field yaw number
---@field seatTop number
---@field sitAmt number
---@field path CustomerWaypoint[]
---@field pathLen number
---@field t number
---@field dur number
---@field walkPhase number
---@field walkAmt number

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
---@class BarReadyDrinkItem
---@field id integer
---@field drinkKey string
---@field stationIdx integer
---@field stationX number
---@field pos Vector3
---@field node Node
---@field targetKey string
---@field label string
---@field standPos Vector3
---@field seatX number
---@field seatZ number

---@type IslandTrayItem[]
local islandTrays_ = {}
---@type BarReadyDrinkItem[]
local barReadyDrinks_ = {}
local nextReadyDrinkId_ = 1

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

-- 堂食随机点餐动态顾客（真行走从店外进门、随机选空桌椅、随机不重样造型、吃完留脏盘走下台阶离店）
---@type AmbientDiner[]
local ambientDiners_ = {}
---@type AmbientLeavingUnit[]
local leavingAmbient_ = {}
local ambientBuilt_ = false
local nextOrderNo_ = 1
local ambientClock_ = 0.0
---@type integer[]
local variantDeck_ = {}
local variantPos_ = 0
---@type (fun())|nil
local onCustomerEnterCb_
local AMBIENT_WALK_SPEED = 1.48
local AMBIENT_EXIT_SPEED = 1.55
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
---@type (fun(): boolean)|nil
local onDiscardDirtyPlateCb_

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
---@return Vector3 platePos
---@return Vector3 drinkPos
---@return Vector3 standPos
---@return Vector3 wayPos
---@return string label
---@return number trayYaw
local function ComputeSeatGeometry(seatIdx, seat)
    if seat.isTable then
        local tx = (seat.x > 0) and 3.55 or -3.55
        local tz = (seat.z < -1.9) and -3.60 or -0.20
        local dx = seat.x - tx
        local dz = seat.z - tz
        local len = math.sqrt(dx * dx + dz * dz)
        local ux = (len > 1e-4) and (dx / len) or 0.0
        local uz = (len > 1e-4) and (dz / len) or 1.0
        -- 餐盘长边 0.44m 沿圆桌切线、短边 0.32m 沿径向（距桌心 0.46m → 径向 [0.30, 0.62]），内离酒瓶 8cm，四角稳落 R=0.70m 内！
        local pxDir, pzDir = -uz, ux
        local platePos = Vector3(tx + ux * 0.46, TABLE_TOP_Y, tz + uz * 0.46)
        local drinkPos = Vector3(tx + ux * 0.44 + pxDir * 0.33, TABLE_TOP_Y, tz + uz * 0.44 + pzDir * 0.33)
        local trayYaw = math.deg(math.atan(ux, uz))
        local standX = (tx > 0) and (tx - 1.58) or (tx + 1.58)
        local standPos = Vector3(standX, FLOOR_Y + 0.015, tz)
        local wayPos = Vector3(seat.x, FLOOR_Y + 2.02, seat.z)
        local side = (tx > 0) and "东" or "西"
        local row = (tz < -1.9) and "前" or "后"
        return platePos, drinkPos, standPos, wayPos, string.format("%s%s圆桌", side, row), trayYaw
    else
        local platePos = Vector3(seat.x, BAR_TOP_Y, -6.58)
        local drinkPos = Vector3(seat.x + 0.24, BAR_TOP_Y, -6.58)
        local standPos = Vector3(seat.x, FLOOR_Y + 0.015, -4.85)
        local wayPos = Vector3(seat.x, FLOOR_Y + 2.12, seat.z)
        return platePos, drinkPos, standPos, wayPos, string.format("吧台 %d 号客", seatIdx), 0.0
    end
end

-- ===== 动态堂食随机顾客：随机洗牌造型 + 随机空圆桌空椅子 + 真推门走路进店/吃完起身离店 =====

---@param ax number
---@param az number
---@param bx number
---@param bz number
---@return number
local function Dist2D(ax, az, bx, bz)
    local dx, dz = ax - bx, az - bz
    return math.sqrt(dx * dx + dz * dz)
end

---@param path CustomerWaypoint[]
---@return number
local function CalcPathLen(path)
    local total = 0.0
    for i = 2, #path do
        total = total + Dist2D(path[i - 1].x, path[i - 1].z, path[i].x, path[i].z)
    end
    return total
end

---@param path CustomerWaypoint[]
---@param s number
---@return number x, number z, number y, number dx, number dz
local function SampleWalkPath(path, s)
    local remain = s
    for i = 2, #path do
        local a, b = path[i - 1], path[i]
        local seg = Dist2D(a.x, a.z, b.x, b.z)
        if remain <= seg or i == #path then
            local u = (seg > 1e-5) and math.max(0.0, math.min(1.0, remain / seg)) or 1.0
            return a.x + (b.x - a.x) * u,
                a.z + (b.z - a.z) * u,
                a.y + (b.y - a.y) * u,
                b.x - a.x, b.z - a.z
        end
        remain = remain - seg
    end
    local last = path[#path]
    return last.x, last.z, last.y, 0.0, 0.0
end

---@param from number
---@param to number
---@param maxStep number
---@return number
local function TurnAngleToward(from, to, maxStep)
    local d = (to - from + math.pi) % (2.0 * math.pi) - math.pi
    if math.abs(d) <= maxStep then
        return to
    end
    return from + (d > 0 and maxStep or -maxStep)
end

--- 洗牌抽取不重样 3D 顾客造型编号（1..CUSTOMER_VARIANT_COUNT）
---@return integer
local function NextRandomVariant()
    local total = FrontBBQProps.CUSTOMER_VARIANT_COUNT or 7
    if #variantDeck_ ~= total or variantPos_ >= total then
        variantDeck_ = {}
        for i = 1, total do
            variantDeck_[i] = i
        end
        for i = total, 2, -1 do
            local j = math.random(1, i)
            variantDeck_[i], variantDeck_[j] = variantDeck_[j], variantDeck_[i]
        end
        variantPos_ = 0
    end
    variantPos_ = variantPos_ + 1
    return variantDeck_[variantPos_] or 1
end

---@param seat CustomerSeat
---@return string
local function TableTagOf(seat)
    local side = (seat.x > 0) and "东" or "西"
    local row = (seat.z < -1.9) and "前" or "后"
    return side .. row
end

--- 从 1F 全部 12 把圆桌椅中真正随机挑一把空椅子（避开前台在座顾客与有脏盘的座位，优先换一张新桌子）
---@param occupiedSeats? table<integer, boolean>
---@param prevTableTag? string
---@return integer|nil seatIdx
local function PickRandomTableSeat(occupiedSeats, prevTableTag)
    local seats = FrontBBQProps.SEATS
    local dirtySeats = {} ---@type table<integer, boolean>
    for _, dt in ipairs(dirtyTrays_) do
        if dt.seatIdx ~= nil and dt.seatIdx > 0 then
            dirtySeats[dt.seatIdx] = true
        end
    end
    local preferred = {} ---@type integer[]
    local fallback = {} ---@type integer[]
    for sIdx, s in ipairs(seats) do
        if s.isTable then
            local busy = (occupiedSeats ~= nil and occupiedSeats[sIdx] == true) or (dirtySeats[sIdx] == true)
            if not busy then
                fallback[#fallback + 1] = sIdx
                if prevTableTag == nil or TableTagOf(s) ~= prevTableTag then
                    preferred[#preferred + 1] = sIdx
                end
            end
        end
    end
    local pool = (#preferred > 0) and preferred or fallback
    if #pool == 0 then
        -- 极端满座兜底：任选一把圆桌椅
        for sIdx, s in ipairs(seats) do
            if s.isTable then
                pool[#pool + 1] = sIdx
            end
        end
    end
    if #pool == 0 then
        return nil
    end
    return pool[math.random(1, #pool)]
end

---@param prevDishId? string
---@param prevTableTag? string
---@param occupiedSeats? table<integer, boolean>
---@return AmbientDiner|nil
local function SpawnSingleAmbientDiner(prevDishId, prevTableTag, occupiedSeats)
    local seats = FrontBBQProps.SEATS
    local seatIdx = PickRandomTableSeat(occupiedSeats, prevTableTag)
    if seatIdx == nil then
        return nil
    end
    local seat = seats[seatIdx]
    if seat == nil then
        return nil
    end
    local variant = NextRandomVariant()
    local leanChoices = { 0.0, 0.30, 0.65, 0.85 }
    local leanVal = leanChoices[math.random(1, #leanChoices)]
    local platePos, drinkPos, standPos, wayPos, label, trayYaw = ComputeSeatGeometry(seatIdx, seat)
    local dynHandle = FrontBBQProps.CreateDynamicCustomer(
        root_, "KitchenAmbientDiner_" .. tostring(nextOrderNo_), variant, leanVal)
    if dynHandle == nil then
        return nil
    end
    -- 从店外经台阶、自动门走进来，经中央过道走向自己随机选中的圆桌椅子
    local via = { { x = 0.60, z = seat.z, y = FLOOR_Y } }
    local path = FrontBBQProps.BuildEntryPath(seat.x, seat.z, via)
    local pathLen = CalcPathLen(path)
    local startP = path[1]
    if startP == nil then
        return nil
    end
    local startYaw = math.pi * 0.5
    if #path >= 2 then
        startYaw = FrontBBQProps.FaceDir(path[2].x - startP.x, path[2].z - startP.z)
    end
    FrontBBQProps.UpdateDynamicCustomer(dynHandle, startP.x, startP.z, startYaw, true,
        0.0, 0.0, 0.0, 0.0, startP.y, 0.0, seat.seatTop)

    local wantDish, wantDrink = RollRandomDinerOrder(prevDishId)
    local orderNo = nextOrderNo_
    nextOrderNo_ = nextOrderNo_ + 1
    print(string.format("[KitchenDelivery] 第 #%02d 位堂食顾客（造型 %d）从门外进店，随机走向 %s（座位 %d）",
        orderNo, variant, label, seatIdx))
    return {
        orderNo = orderNo,
        seatIdx = seatIdx,
        key = "ambient:" .. tostring(seatIdx),
        label = label,
        shortTag = TableTagOf(seat),
        variant = variant,
        dynHandle = dynHandle,
        custX = seat.x,
        custZ = seat.z,
        seatYaw = seat.yaw,
        seatTop = seat.seatTop,
        curX = startP.x,
        curY = startP.y,
        curZ = startP.z,
        yaw = startYaw,
        path = path,
        pathLen = pathLen,
        walkT = 0.0,
        walkDur = math.max(1.2, pathLen / AMBIENT_WALK_SPEED),
        walkPhase = 0.0,
        walkAmt = 0.0,
        sitAmt = 0.0,
        enteredDoor = false,
        platePos = platePos,
        drinkPos = drinkPos,
        standPos = standPos,
        wayPos = wayPos,
        trayYaw = trayYaw,
        state = "walking_in",
        wantDishId = wantDish,
        wantDrinkKey = wantDrink,
        dishServed = false,
        drinkServed = false,
        staffDeliveringDish = false,
        staffDeliveringDrink = false,
        staffCooking = false,
        staffRunnerName = nil,
        staffDrinkRunnerName = nil,
        drinkReadyOnBar = false,
        dishNode = nil,
        dishPuffs = {},
        drinkNode = nil,
        timer = 0.0,
        hiddenByBBQ = false,
    }
end

local function BuildAmbientDiners()
    if ambientBuilt_ then
        return
    end
    ambientDiners_ = {}
    local first = SpawnSingleAmbientDiner(nil, nil, nil)
    if first ~= nil then
        ambientDiners_[1] = first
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
        -- 脏餐盘沿圆桌切线正对顾客，绝不穿插桌心装饰酒瓶或探出桌沿
        local rx, rz = pos.x - tx, pos.z - tz
        if rx * rx + rz * rz > 1e-4 then
            node.rotation = Quaternion(math.deg(math.atan(rx, rz)), Vector3.UP)
        end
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
        if not ad.hiddenByBBQ and ad.state == "ordering" and ad.wantDrinkKey ~= nil
            and (not ad.drinkServed) and (not ad.drinkReadyOnBar) and (not ad.staffDeliveringDrink) then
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

--- 查找对应酒水 key 所属的吧台酒水台序号 (1..4)
---@param drinkKey string
---@return integer
local function DrinkStationIndexOf(drinkKey)
    for i, dd in ipairs(DRINK_DEFS) do
        if dd.key == drinkKey then
            return i
        end
    end
    return 1
end

--- 检查当前是否有活跃堂食顾客点了指定酒水且尚未上酒/尚未摆上吧台待传/尚未配送中
---@param drinkKey string
---@return boolean needed
---@return string|nil otherWantName 若当前顾客点了别的酒，返回该酒名；没点酒返回 nil
---@return AmbientDiner|nil matchedDiner
local function CheckDrinkOrderMatch(drinkKey)
    local otherWant = nil ---@type string|nil
    for _, ad in ipairs(ambientDiners_) do
        if not ad.hiddenByBBQ and (ad.state == "walking_in" or ad.state == "ordering") then
            if ad.wantDrinkKey ~= nil and (not ad.drinkServed)
                and (not ad.drinkReadyOnBar) and (not ad.staffDeliveringDrink) then
                if ad.wantDrinkKey == drinkKey then
                    return true, nil, ad
                end
                if otherWant == nil then
                    otherWant = KitchenDelivery.GetDrinkDef(ad.wantDrinkKey).name
                end
            end
        end
    end
    return false, otherWant, nil
end

--- 内部辅助：在吧台西侧对应酒水台出杯位生成 3D 已打酒杯并挂入待传队列（不重复扣库存）
---@param ad AmbientDiner
---@param drinkKey string
---@return BarReadyDrinkItem
local function SpawnBarReadyDrink(ad, drinkKey)
    local stIdx = DrinkStationIndexOf(drinkKey)
    local sx = (FrontBBQProps.DRINK_X[stIdx] --[[@as number|nil]]) or -3.86
    -- 同一酒水台若已有未端走酒杯则微错开 9cm 防重叠
    local offsetZ = 0.0
    for _, b in ipairs(barReadyDrinks_) do
        if b.stationIdx == stIdx then
            offsetZ = offsetZ + 0.09
        end
    end
    local pos = Vector3(sx, BAR_TOP_Y + 0.012, FrontBBQProps.DRINK_Z + 0.16 + offsetZ)
    local id = nextReadyDrinkId_
    nextReadyDrinkId_ = nextReadyDrinkId_ + 1
    local dn = root_:CreateChild("BarReadyDrink_" .. drinkKey .. "_" .. tostring(id))
    dn.position = pos
    if drinkProps_[drinkKey] ~= nil then
        PropBuilder.Attach(dn, drinkProps_[drinkKey], materials_)
    end
    ad.drinkReadyOnBar = true
    local item = {
        id = id,
        drinkKey = drinkKey,
        stationIdx = stIdx,
        stationX = sx,
        pos = pos,
        node = dn,
        targetKey = ad.key,
        label = ad.label,
        standPos = ad.standPos,
        seatX = ad.custX,
        seatZ = ad.custZ,
    }
    barReadyDrinks_[#barReadyDrinks_ + 1] = item
    return item
end

--- 有传菜员在岗时，老板在吧台打完酒直接摆上吧台出杯位（不占老板双手），由传菜员自动端去给顾客！
---@param drinkKey string
---@return boolean ok
---@return string msg
function KitchenDelivery.PourDrinkForStaff(drinkKey)
    local dd = KitchenDelivery.GetDrinkDef(drinkKey)
    local needed, otherWant, ad = CheckDrinkOrderMatch(drinkKey)
    if not needed or ad == nil then
        -- 若吧台上已经打好了这杯酒且传菜员正在来端，温和提醒无需重打
        for _, b in ipairs(barReadyDrinks_) do
            if b.drinkKey == drinkKey then
                return false, string.format("【%s】已打好放在吧台，传菜员马上端过去！", dd.name)
            end
        end
        if otherWant ~= nil then
            return false, string.format("顾客没点【%s】！TA 点的是【%s】，请按小票打酒", dd.name, otherWant)
        end
        return false, string.format("当前没有顾客需要【%s】啦！", dd.name)
    end
    if not ShopEconomy.CanConsume(drinkKey, 1) then
        return false, dd.name .. "缺货啦！按 B 打开【食材采购 → 吧台酒水】补货"
    end
    ShopEconomy.Consume(drinkKey, 1)
    SpawnBarReadyDrink(ad, drinkKey)
    return true, string.format("已打好【%s】摆上吧台 · 传菜员马上端给 %s！", dd.name, ad.label)
end

--- 传菜员全部休息兜底：若吧台已有老板打好的同款酒杯，直接免费端起送给顾客（绝不二次扣库存！）
---@param drinkKey string
---@return boolean ok
---@return string msg
function KitchenDelivery.TakeDrinkFromStation(drinkKey)
    if carryingDrink_ ~= nil then
        return false, "餐盘上已经端着一杯酒啦，先送给顾客吧"
    end
    local dd = KitchenDelivery.GetDrinkDef(drinkKey)
    for i, b in ipairs(barReadyDrinks_) do
        if b.drinkKey == drinkKey then
            local ad = FindAmbientByKey(b.targetKey)
            if ad ~= nil then
                ad.drinkReadyOnBar = false
            end
            b.node:Remove()
            table.remove(barReadyDrinks_, i)
            carryingDrink_ = drinkKey
            handBobT_ = 0.0
            RebuildHandTrayVisual()
            return true, string.format("已端起吧台备好的【%s】！送到 %s", dd.name, b.label)
        end
    end
    local needed, otherWant = CheckDrinkOrderMatch(drinkKey)
    if not needed then
        if otherWant ~= nil then
            return false, string.format("顾客没点【%s】！TA 点的是【%s】，请按小票端酒", dd.name, otherWant)
        end
        return false, string.format("当前顾客没有点【%s】，请按右上角小票点单上酒！", dd.name)
    end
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

--- 将手中不需要的酒水原样放回吧台酒水台并退回库存
---@return boolean ok
---@return string msg
function KitchenDelivery.PutBackDrink()
    if carryingDrink_ == nil then
        return false, ""
    end
    local dk = carryingDrink_
    local dd = KitchenDelivery.GetDrinkDef(dk)
    carryingDrink_ = nil
    ShopEconomy.AddStock(dk, 1)
    RebuildHandTrayVisual()
    return true, string.format("已将【%s】放回吧台（库存已退回）", dd.name)
end

--- 将手中做错的热菜或酒水倒进后厨垃圾桶（热菜盘子自动回收为脏盘送去水槽清洗，严格守恒！）
---@return boolean ok
---@return string msg
function KitchenDelivery.DiscardCarryToTrash()
    if carryingDish_ == nil and carryingDrink_ == nil then
        return false, ""
    end
    local hadDish = carryingDish_ ~= nil
    local dishName = hadDish and carryingDish_.recipeName or nil
    local hadDrink = carryingDrink_ ~= nil
    local drinkName = hadDrink and KitchenDelivery.GetDrinkDef(carryingDrink_).name or nil
    carryingDish_ = nil
    carryingDrink_ = nil
    RebuildHandTrayVisual()
    if hadDish and onDiscardDirtyPlateCb_ ~= nil then
        onDiscardDirtyPlateCb_()
    end
    if hadDish and hadDrink then
        return true, string.format("已倒掉【%s + %s】，油盘已放去洗碗池待洗", dishName, drinkName)
    elseif hadDish then
        return true, string.format("已倒掉【%s】，油盘已放去洗碗池待洗", dishName)
    end
    return true, string.format("已倒掉【%s】", drinkName or "酒水")
end

--- 返回后厨垃圾桶世界坐标（用于做错菜时的指引箭头）
---@return Vector3
function KitchenDelivery.GetTrashWayPos()
    return Vector3(TRASH_X, FLOOR_Y + 0.95, TRASH_Z)
end

-- ===== 同步本帧所有活跃送餐/送酒目标 =====

---@param bbqDiners? { seatIdx: integer, x: number, z: number, yaw: number, seatTop: number, isTable: boolean, label: string }[]
local function RebuildActiveTargets(bbqDiners)
    activeTargets_ = {}
    local occupiedSeats = {} ---@type table<integer, boolean>

    -- 前台烧烤顾客由自取窗按烤串单服务，这里仅同步其占座信息防止堂食顾客撞座，绝不允许把后厨菜乱塞给烧烤顾客！
    if bbqDiners ~= nil then
        for _, bd in ipairs(bbqDiners) do
            occupiedSeats[bd.seatIdx] = true
        end
    end

    for _, ad in ipairs(ambientDiners_) do
        -- 若堂食顾客所选座位碰巧与前台烧烤顾客撞座，立即无缝改选另一把圆桌空椅子，绝不把活跃顾客和右侧小票隐藏！
        if occupiedSeats[ad.seatIdx] == true and (ad.state == "walking_in" or ad.state == "ordering") then
            local altIdx = PickRandomTableSeat(occupiedSeats, ad.shortTag)
            local altSeat = altIdx ~= nil and FrontBBQProps.SEATS[altIdx] or nil
            if altIdx ~= nil and altSeat ~= nil then
                local pPos, dPos, sPos, wPos, lbl, tYaw = ComputeSeatGeometry(altIdx, altSeat)
                ad.seatIdx = altIdx
                ad.key = "ambient:" .. tostring(altIdx)
                ad.label = lbl
                ad.shortTag = TableTagOf(altSeat)
                ad.custX = altSeat.x
                ad.custZ = altSeat.z
                ad.seatYaw = altSeat.yaw
                ad.seatTop = altSeat.seatTop
                ad.platePos = pPos
                ad.drinkPos = dPos
                ad.standPos = sPos
                ad.wayPos = wPos
                ad.trayYaw = tYaw
                if ad.state == "ordering" then
                    ad.curX, ad.curY, ad.curZ = altSeat.x, FLOOR_Y, altSeat.z
                else
                    local via = { { x = 0.60, z = altSeat.z, y = FLOOR_Y } }
                    local newPath = FrontBBQProps.BuildEntryPath(altSeat.x, altSeat.z, via)
                    ad.path = newPath
                    ad.pathLen = CalcPathLen(newPath)
                    ad.walkDur = math.max(1.2, ad.pathLen / AMBIENT_WALK_SPEED)
                    ad.walkT = math.min(ad.walkT, ad.walkDur * 0.6)
                end
            end
        end
        local hide = (occupiedSeats[ad.seatIdx] == true) or (ad.state == "dirty") or (ad.state == "respawning")
        if ad.hiddenByBBQ ~= hide then
            ad.hiddenByBBQ = hide
            if ad.dynHandle ~= nil and ad.dynHandle.node ~= nil then
                ad.dynHandle.node:SetDeepEnabled(not hide)
            end
        end
        if not hide and (ad.state == "ordering" or ad.state == "walking_in") then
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

--- 查找空闲的岛台出餐槽位（1..maxSpots，默认 3），同时返回槽位编号与精确摆盘世界坐标
---@param maxSpots? integer
---@return integer|nil spotIdx
---@return Vector3|nil spotPos
function KitchenDelivery.FindFreeIslandSpot(maxSpots)
    local limit = math.min(#ISLAND_PASS_SPOTS, maxSpots or #ISLAND_PASS_SPOTS)
    local used = {} ---@type table<integer, boolean>
    for _, tr in ipairs(islandTrays_) do
        used[tr.spotIdx] = true
    end
    for i = 1, limit do
        if not used[i] then
            return i, ISLAND_PASS_SPOTS[i]
        end
    end
    return nil, nil
end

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

-- ===== 严格点单匹配（必须按顾客点的菜和酒上，错菜/错酒坚决拒收！） =====

---@param tg DeliveryTarget
---@return boolean
local function DishMatchesTarget(tg)
    return carryingDish_ ~= nil and (not tg.dishServed)
        and tg.wantDishId ~= nil and tg.wantDishId == carryingDish_.recipeId
end

---@param tg DeliveryTarget
---@return boolean
local function DrinkMatchesTarget(tg)
    return carryingDrink_ ~= nil and (not tg.drinkServed)
        and tg.wantDrinkKey ~= nil and tg.wantDrinkKey == carryingDrink_
end

---@param tg DeliveryTarget
---@return boolean
local function TargetMatchesCarry(tg)
    return DishMatchesTarget(tg) or DrinkMatchesTarget(tg)
end

---@param tg DeliveryTarget
---@return string
local function DescribeMismatch(tg)
    local reasons = {} ---@type string[]
    if carryingDish_ ~= nil and not DishMatchesTarget(tg) then
        if tg.dishServed then
            if tg.wantDrinkKey ~= nil and not tg.drinkServed then
                local wantD = KitchenDelivery.GetDrinkDef(tg.wantDrinkKey).name
                reasons[#reasons + 1] = string.format("%s热菜已上齐，还差一杯【%s】", tg.label, wantD)
            else
                reasons[#reasons + 1] = string.format("%s热菜已经上过啦", tg.label)
            end
        elseif tg.wantDishId ~= nil then
            local wantRec = KitchenMenu.GetRecipe(tg.wantDishId)
            reasons[#reasons + 1] = string.format("%s点的是【%s】，没点【%s】！（可放回岛台或到后厨垃圾桶倒掉）",
                tg.label, wantRec.name, carryingDish_.recipeName)
        else
            reasons[#reasons + 1] = string.format("%s没有点后厨热菜", tg.label)
        end
    end
    if carryingDrink_ ~= nil and not DrinkMatchesTarget(tg) then
        local carryD = KitchenDelivery.GetDrinkDef(carryingDrink_).name
        if tg.wantDrinkKey == nil then
            reasons[#reasons + 1] = string.format("%s没有点酒水，没点【%s】！（可回吧台放回）", tg.label, carryD)
        elseif tg.drinkServed then
            reasons[#reasons + 1] = string.format("%s酒水已经上齐啦", tg.label)
        else
            local wantD = KitchenDelivery.GetDrinkDef(tg.wantDrinkKey).name
            reasons[#reasons + 1] = string.format("%s点的是【%s】，没点【%s】！（可回吧台放回）", tg.label, wantD, carryD)
        end
    end
    if #reasons == 0 then
        return "请按照顾客右上角小票点单上餐！"
    end
    return table.concat(reasons, " ")
end

---@param px number
---@param pz number
---@return DeliveryTarget|nil target
---@return number dist
function KitchenDelivery.FindNearestTarget(px, pz)
    local best = nil ---@type DeliveryTarget|nil
    local bestD = 9999.0
    for _, tg in ipairs(activeTargets_) do
        local d1 = math.sqrt((tg.custX - px) * (tg.custX - px) + (tg.custZ - pz) * (tg.custZ - pz))
        local d2 = math.sqrt((tg.standPos.x - px) * (tg.standPos.x - px) + (tg.standPos.z - pz) * (tg.standPos.z - pz))
        -- 同步计入到所在圆桌中心的距离：无论从圆桌哪一侧靠近，都不会错过上菜/端酒上桌按钮！
        local tx = (tg.custX > 0) and 3.55 or -3.55
        local tz = (tg.custZ < -1.9) and -3.60 or -0.20
        local d3 = math.sqrt((tx - px) * (tx - px) + (tz - pz) * (tz - pz))
        local d = math.min(d1, d2, d3)
        if d < bestD then
            bestD = d
            best = tg
        end
    end
    return best, bestD
end

--- 推荐送餐/送酒目标：只推荐与手中菜品或酒水真正匹配的顾客！（若全不匹配返回 nil）
---@param px number
---@param pz number
---@return DeliveryTarget|nil
function KitchenDelivery.GetRecommendedTarget(px, pz)
    local bestMatch = nil ---@type DeliveryTarget|nil
    local bestScore = 0
    local bestDist = 9999.0
    for _, tg in ipairs(activeTargets_) do
        local score = 0
        if DishMatchesTarget(tg) then
            score = score + 2
        end
        if DrinkMatchesTarget(tg) then
            score = score + 2
        end
        if score > 0 then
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

--- 返回当前活跃堂食点单的菜品与酒水需求（供后厨案板 HUD 提醒选菜是否对单）
---@return { label: string, dishId: string, dishName: string, dishServed: boolean, drinkKey: string|nil, drinkName: string|nil, drinkServed: boolean }|nil
function KitchenDelivery.GetActiveOrderDemand()
    for _, ad in ipairs(ambientDiners_) do
        if not ad.hiddenByBBQ and (ad.state == "walking_in" or ad.state == "ordering") then
            local rec = KitchenMenu.GetRecipe(ad.wantDishId)
            local dd = ad.wantDrinkKey ~= nil and KitchenDelivery.GetDrinkDef(ad.wantDrinkKey) or nil
            return {
                label = ad.label,
                dishId = ad.wantDishId,
                dishName = rec.name,
                dishServed = ad.dishServed,
                drinkKey = ad.wantDrinkKey,
                drinkName = dd ~= nil and dd.name or nil,
                drinkServed = ad.drinkServed,
            }
        end
    end
    return nil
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

--- 端到顾客桌前上菜/上酒并结账：严格按照顾客点的东西上，错菜/错酒当场拒收！
---@param px number
---@param pz number
---@return boolean ok
---@return string|nil rejectMsg
function KitchenDelivery.DeliverToCustomer(px, pz)
    if carryingDish_ == nil and carryingDrink_ == nil then
        return false, nil
    end
    local tg, dist = KitchenDelivery.FindNearestTarget(px, pz)
    if tg == nil or dist > DELIVER_RADIUS then
        return false, "请走近点了这道菜的顾客桌前再上餐"
    end

    local dishOk = DishMatchesTarget(tg)
    local drinkOk = DrinkMatchesTarget(tg)
    if not dishOk and not drinkOk then
        local msg = DescribeMismatch(tg)
        print("[KitchenDelivery] 拒收错餐：" .. msg)
        return false, msg
    end

    local totalReward = 0
    local parts = {} ---@type string[]
    local deliveredDish = false
    local ad = tg.isAmbient and FindAmbientByKey(tg.key) or nil

    -- 1. 仅上与点单严格匹配的热菜
    if dishOk and carryingDish_ ~= nil then
        local info = carryingDish_
        carryingDish_ = nil
        deliveredDish = true
        local dishPay = info.reward + DELIVER_TIP + MATCH_BONUS
        totalReward = totalReward + dishPay
        parts[#parts + 1] = string.format("%s(%s·点单命中!)", info.recipeName, info.rating)

        if ad ~= nil then
            local node, puffs = CreateTrayNode(root_, "TableServed_" .. info.recipeId .. "_" .. ad.key,
                ad.platePos, info.recipeId, nil)
            node.rotation = Quaternion(ad.trayYaw, Vector3.UP)
            ad.dishNode = node
            ad.dishPuffs = puffs
            ad.dishServed = true
        end
    end

    -- 2. 仅上与点单严格匹配的酒水
    if drinkOk and carryingDrink_ ~= nil then
        local dk = carryingDrink_
        local dd = KitchenDelivery.GetDrinkDef(dk)
        carryingDrink_ = nil
        local drinkPay = dd.price + DRINK_TIP + 3
        totalReward = totalReward + drinkPay
        parts[#parts + 1] = string.format("%s(点单对口!)", dd.name)

        if ad ~= nil then
            local dn = root_:CreateChild("TableDrink_" .. dk .. "_" .. ad.key)
            dn.position = ad.drinkPos
            if drinkProps_[dk] ~= nil then
                PropBuilder.Attach(dn, drinkProps_[dk], materials_)
            end
            ad.drinkNode = dn
            ad.drinkServed = true
        end
    end

    -- 若手中原本带了两样，其中不对的那样留在手里并追加提醒
    local leftoverNote = ""
    if carryingDish_ ~= nil or carryingDrink_ ~= nil then
        leftoverNote = " · " .. DescribeMismatch(tg)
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
            -- 若顾客已落座立即开吃；若仍在进店路上，待其落座瞬间立即开吃
            if ad.state == "ordering" then
                ad.state = "eating"
                ad.timer = EAT_DURATION
            end
        end
    end

    RebuildHandTrayVisual()

    if totalReward > 0 and onDeliveredCb_ ~= nil then
        local text = string.format("已上桌（%s）：%s +¥%d%s%s",
            tg.label, table.concat(parts, " + "), totalReward, comboNote, leftoverNote)
        onDeliveredCb_({
            text = text,
            totalReward = totalReward,
            countServed = deliveredDish,
        })
        return true, nil
    end
    return false, nil
end

--- 构建右上角「外卖订单小票风格」当前唯一 1 张订单（一单一单来，绝不堆满屏幕！）
--- 注意：一旦顾客上齐菜酒开始吃饭（eating），立刻不再显示他的订单 UI，改由顾客头顶圆形吃饭进度环展示！
---@param activeRecipeId string
---@return DeliveryOrderTicketData|nil
function KitchenDelivery.BuildSingleOrderTicket(activeRecipeId)
    -- 1. 仅展示尚未上齐菜酒的活跃堂食点餐单（进店中 / 点餐中 / 制作中 / 配送中）
    for _, ad in ipairs(ambientDiners_) do
        if not ad.hiddenByBBQ and (ad.state == "walking_in" or ad.state == "ordering") then
            local rec = KitchenMenu.GetRecipe(ad.wantDishId)
            local drinkDef = ad.wantDrinkKey ~= nil and KitchenDelivery.GetDrinkDef(ad.wantDrinkKey) or nil
            local items = {
                {
                    name = rec.name,
                    qty = ad.dishServed and "已上" or "x1",
                    done = ad.dishServed,
                },
            }
            local estTotal = rec.baseReward + DELIVER_TIP + MATCH_BONUS
            if drinkDef ~= nil then
                items[2] = {
                    name = drinkDef.name,
                    qty = ad.drinkServed and "已上" or "x1",
                    done = ad.drinkServed,
                }
                estTotal = estTotal + drinkDef.price + DRINK_TIP + COMBO_BONUS
            end

            local isMakingThis = (activeRecipeId == ad.wantDishId) and (not ad.dishServed)
            local isCarryingMatch = (carryingDish_ ~= nil and carryingDish_.recipeId == ad.wantDishId and not ad.dishServed)
                or (carryingDrink_ ~= nil and ad.wantDrinkKey == carryingDrink_ and not ad.drinkServed)
            local headerBg = { 255, 212, 76, 255 } -- 经典外卖平台明黄抬头
            local status, statusBg, actionText, progress, barCol
            if ad.state == "walking_in" then
                status = "进店中"
                statusBg = { 74, 166, 232, 255 }
                headerBg = { 196, 232, 255, 255 }
                actionText = "顾客正走向 " .. ad.label .. "，可提前备菜"
                progress = math.max(0.08, math.min(0.95, ad.walkT / math.max(0.1, ad.walkDur)))
                barCol = { 74, 166, 232, 255 }
            elseif ad.staffDeliveringDish and not ad.dishServed then
                local rName = ad.staffRunnerName or "传菜员"
                status = rName .. "出餐中"
                statusBg = { 54, 178, 108, 255 }
                actionText = "传菜员「" .. rName .. "」正端往 " .. ad.label
                progress = 0.80
                barCol = { 54, 178, 108, 255 }
            elseif ad.staffCooking and not ad.dishServed then
                status = "老陈掌勺中"
                statusBg = { 226, 94, 58, 255 }
                actionText = "后厨大厨「老陈」正在灶台现做 " .. rec.name
                progress = 0.52
                barCol = { 226, 94, 58, 255 }
            elseif ad.staffDeliveringDrink and drinkDef ~= nil and not ad.drinkServed then
                local drName = ad.staffDrinkRunnerName or "小柚"
                status = drName .. "端酒中"
                statusBg = { 56, 158, 232, 255 }
                actionText = "员工「" .. drName .. "」正端 " .. drinkDef.short .. " → " .. ad.label
                progress = 0.84
                barCol = { 56, 158, 232, 255 }
            elseif ad.drinkReadyOnBar and drinkDef ~= nil and not ad.drinkServed then
                status = "酒已打好"
                statusBg = { 56, 178, 128, 255 }
                actionText = drinkDef.short .. "已摆上吧台 · 传菜员马上端往 " .. ad.label
                progress = 0.72
                barCol = { 56, 178, 128, 255 }
            elseif isCarryingMatch then
                status = "配送中"
                statusBg = { 246, 152, 36, 255 }
                actionText = "端去 " .. ad.label .. " 按 E 上桌"
                progress = ad.dishServed and 0.80 or 0.62
                barCol = { 246, 152, 36, 255 }
            elseif isMakingThis then
                status = "制作中"
                statusBg = { 246, 152, 36, 255 }
                actionText = "制作中 · 做好放餐盘由员工/老板出餐"
                progress = 0.45
                barCol = { 246, 152, 36, 255 }
            elseif ad.dishServed and drinkDef ~= nil and not ad.drinkServed then
                status = "待上酒"
                statusBg = { 62, 162, 238, 255 }
                actionText = "去吧台西侧端 " .. drinkDef.short
                progress = 0.68
                barCol = { 62, 162, 238, 255 }
            else
                status = "新订单"
                statusBg = { 236, 86, 68, 255 }
                actionText = "点小票选菜 · 站案板开做"
                progress = ad.drinkServed and 0.45 or 0.16
                barCol = { 236, 86, 68, 255 }
            end

            return {
                orderNo = string.format("#%02d", ad.orderNo),
                headerTag = "堂食点单",
                headerBg = headerBg,
                status = status,
                statusBg = statusBg,
                address = "送至：" .. ad.label .. " · 堂食顾客",
                items = items,
                priceText = string.format("预计实收 ¥%d", estTotal),
                actionText = actionText,
                progress = progress,
                barColor = barCol,
                dishId = (not ad.dishServed) and ad.wantDishId or nil,
            }
        end
    end

    -- 2. 当前顾客吃完留脏盘（或有前台桌待收盘）：只展示最优先的 1 张「餐桌收盘单」！
    local dt = dirtyTrays_[1]
    if dt ~= nil then
        local extra = (#dirtyTrays_ > 1) and string.format("（余 %d 桌）", #dirtyTrays_) or ""
        return {
            orderNo = "收盘",
            headerTag = "翻台清洁单" .. extra,
            headerBg = { 148, 224, 248, 255 },
            status = "待收盘",
            statusBg = { 46, 158, 206, 255 },
            address = "餐位：" .. dt.label,
            items = {
                { name = "吃完空油污餐盘", qty = "待收", done = false },
            },
            priceText = string.format("整理小费 +¥%d", CLEAN_TIP),
            actionText = "走近餐桌按 E 收走洗碗",
            progress = 1.0,
            barColor = { 46, 158, 206, 255 },
            dishId = nil,
        }
    end

    return nil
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

--- 返回当前所有正在座位上吃饭的堂食顾客头顶 3D 锚点与进度（供头顶圆形吃饭进度环渲染）
---@return { x: number, y: number, z: number, progress: number, remainSec: integer }[]
function KitchenDelivery.GetEatingMarkers()
    local list = {} ---@type { x: number, y: number, z: number, progress: number, remainSec: integer }[]
    for _, ad in ipairs(ambientDiners_) do
        if not ad.hiddenByBBQ and ad.state == "eating" then
            local h = FrontBBQProps.CustomerHeight(ad.variant)
            local headH = h * (1.0 - 0.18 * (ad.sitAmt or 0.0))
            local prog = math.max(0.0, math.min(1.0, 1.0 - ad.timer / EAT_DURATION))
            list[#list + 1] = {
                x = ad.curX,
                y = ad.curY + headH + 0.28,
                z = ad.curZ,
                progress = prog,
                remainSec = math.max(1, math.ceil(ad.timer)),
            }
        end
    end
    return list
end

--- 员工系统专用 1：查找所有与当前堂食顾客点单匹配的岛台待端热菜清单（支持最多 3 位传菜员并发分头认领！）
---@return { spotIdx: integer, spotPos: Vector3, targetKey: string, label: string, seatX: number, seatZ: number, standPos: Vector3, recipeName: string }[]
function KitchenDelivery.FindAllStaffDishTasks()
    local tasks = {}
    local usedDiner = {}
    for _, tr in ipairs(islandTrays_) do
        for _, ad in ipairs(ambientDiners_) do
            if not usedDiner[ad.key] and not ad.hiddenByBBQ and ad.state == "ordering" and (not ad.dishServed)
                and (not ad.staffDeliveringDish) and ad.wantDishId == tr.info.recipeId then
                usedDiner[ad.key] = true
                tasks[#tasks + 1] = {
                    spotIdx = tr.spotIdx,
                    spotPos = tr.spotPos,
                    targetKey = ad.key,
                    label = ad.label,
                    seatX = ad.custX,
                    seatZ = ad.custZ,
                    standPos = ad.standPos,
                    recipeName = tr.info.recipeName,
                }
                break
            end
        end
    end
    return tasks
end

--- 兼容单传菜员调用：返回第 1 项待端热菜
---@return { spotIdx: integer, spotPos: Vector3, targetKey: string, label: string, seatX: number, seatZ: number, standPos: Vector3, recipeName: string }|nil
function KitchenDelivery.FindStaffDishTask()
    local list = KitchenDelivery.FindAllStaffDishTasks()
    return list[1]
end

--- 员工系统专用 1.5：同步某堂食订单当前是否正由员工端餐/上酒中（实时驱动纸质小票状态）
---@param targetKey string
---@param kind "dish"|"drink"
---@param active boolean
---@param staffName? string
function KitchenDelivery.SetStaffDelivering(targetKey, kind, active, staffName)
    local ad = FindAmbientByKey(targetKey)
    if ad == nil then return end
    if kind == "dish" then
        ad.staffDeliveringDish = active == true
        ad.staffRunnerName = active and (staffName or "传菜员") or nil
    else
        ad.staffDeliveringDrink = active == true
        ad.staffDrinkRunnerName = active and (staffName or "小柚") or nil
    end
end

--- 传菜员专用 A：查询吧台出杯位上所有老板已打好等待传菜员端走的酒水清单（多传菜员并发认领！）
---@return { readyId: integer, drinkKey: string, drinkName: string, stationIdx: integer, stationX: number, targetKey: string, label: string, standPos: Vector3, seatX: number, seatZ: number }[]
function KitchenDelivery.FindAllStaffReadyDrinks()
    local list = {}
    for _, b in ipairs(barReadyDrinks_) do
        local ad = FindAmbientByKey(b.targetKey)
        if ad ~= nil and (not ad.hiddenByBBQ) and (ad.state == "ordering" or ad.state == "walking_in")
            and (not ad.drinkServed) and (not ad.staffDeliveringDrink) then
            list[#list + 1] = {
                readyId = b.id,
                drinkKey = b.drinkKey,
                drinkName = KitchenDelivery.GetDrinkDef(b.drinkKey).name,
                stationIdx = b.stationIdx,
                stationX = b.stationX,
                targetKey = b.targetKey,
                label = ad.label,
                standPos = ad.standPos,
                seatX = ad.custX,
                seatZ = ad.custZ,
            }
        end
    end
    return list
end

--- 传菜员专用 B：传菜员走到酒水台真实端走老板打好的 3D 酒杯（吧台酒杯移除，标记配送中）
---@param readyId integer
---@param runnerName? string
---@return { drinkKey: string, targetKey: string, label: string, standPos: Vector3, seatX: number, seatZ: number }|nil
function KitchenDelivery.ClaimReadyDrinkForStaff(readyId, runnerName)
    for i, b in ipairs(barReadyDrinks_) do
        if b.id == readyId then
            table.remove(barReadyDrinks_, i)
            b.node:Remove()
            local ad = FindAmbientByKey(b.targetKey)
            if ad ~= nil then
                ad.drinkReadyOnBar = false
                ad.staffDeliveringDrink = true
                ad.staffDrinkRunnerName = runnerName or "传菜员"
            end
            return {
                drinkKey = b.drinkKey,
                targetKey = b.targetKey,
                label = b.label,
                standPos = b.standPos,
                seatX = b.seatX,
                seatZ = b.seatZ,
            }
        end
    end
    return nil
end

--- 传菜员专用 C：传菜员端酒半路下岗/休息时，把已扣库存的酒杯原样放回吧台出杯位（零损耗零卡单）
---@param targetKey string
---@param drinkKey string
function KitchenDelivery.ReturnReadyDrinkToBar(targetKey, drinkKey)
    local ad = FindAmbientByKey(targetKey)
    if ad == nil then return end
    ad.staffDeliveringDrink = false
    ad.staffDrinkRunnerName = nil
    if (not ad.drinkServed) and (ad.state == "ordering" or ad.state == "walking_in") then
        SpawnBarReadyDrink(ad, drinkKey)
    end
end

--- 传菜员专用 D：传菜员将老板已打好的酒端上堂食顾客圆桌并结账（库存打酒时已扣，不二次扣库存！）
---@param targetKey string
---@param drinkKey string
---@param staffBonus? integer
---@param runnerName? string
---@return boolean ok
function KitchenDelivery.CompleteStaffReadyDrinkDelivery(targetKey, drinkKey, staffBonus, runnerName)
    local ad = FindAmbientByKey(targetKey)
    if ad ~= nil then
        ad.staffDeliveringDrink = false
        ad.staffDrinkRunnerName = nil
        ad.drinkReadyOnBar = false
    end
    if ad == nil or (ad.state ~= "ordering" and ad.state ~= "walking_in") or ad.drinkServed or ad.wantDrinkKey ~= drinkKey then
        return false
    end
    local dd = KitchenDelivery.GetDrinkDef(drinkKey)
    local dn = root_:CreateChild("TableDrink_" .. drinkKey .. "_" .. ad.key)
    dn.position = ad.drinkPos
    if drinkProps_[drinkKey] ~= nil then
        PropBuilder.Attach(dn, drinkProps_[drinkKey], materials_)
    end
    ad.drinkNode = dn
    ad.drinkServed = true

    local totalPay = dd.price + DRINK_TIP + 3 + math.max(0, math.floor(staffBonus or 0))
    local comboNote = ""
    if ad.dishServed then
        totalPay = totalPay + COMBO_BONUS
        comboNote = string.format(" · 菜酒齐活+¥%d", COMBO_BONUS)
        if ad.state == "ordering" then
            ad.state = "eating"
            ad.timer = EAT_DURATION
        end
    end
    if onDeliveredCb_ ~= nil then
        onDeliveredCb_({
            text = string.format("%s已送酒（%s）：%s +¥%d%s",
                runnerName or "传菜员", ad.label, dd.name, totalPay, comboNote),
            totalReward = totalPay,
            countServed = false,
        })
    end
    return true
end

--- 员工系统专用（大厨老陈）：同步某堂食订单当前是否正由后厨大厨掌勺制作中
---@param targetKey string
---@param active boolean
function KitchenDelivery.SetStaffCooking(targetKey, active)
    local ad = FindAmbientByKey(targetKey)
    if ad == nil then return end
    ad.staffCooking = active == true
end

--- 员工系统专用（大厨老陈）：根据堂食点单派发下一道待炒/待熬的招牌菜
--- 自动避让岛台已有同款、玩家正在炒的同款、缺食材或无干净餐盘的情况！
---@param playerActiveRecipeId? string
---@return { targetKey: string, recipeId: string, recipeName: string, stove: "wok"|"pot", label: string }|nil task
---@return string|nil waitReason
function KitchenDelivery.FindStaffCookTask(playerActiveRecipeId)
    local freeIdx = KitchenDelivery.FindFreeIslandSpot()
    if freeIdx == nil then
        return nil, "岛台已满"
    end
    if not PlateStock.HasClean() then
        return nil, "缺干净餐盘"
    end
    -- 统计岛台上已经摆好的各道菜数量 + 玩家正在炒/手里正端的同款，杜绝重复炒剩菜！
    local supply = {} ---@type table<string, integer>
    for _, tr in ipairs(islandTrays_) do
        local rid = tr.info.recipeId
        supply[rid] = (supply[rid] or 0) + 1
    end
    if carryingDish_ ~= nil then
        supply[carryingDish_.recipeId] = (supply[carryingDish_.recipeId] or 0) + 1
    end
    if playerActiveRecipeId ~= nil and playerActiveRecipeId ~= "" and playerActiveRecipeId ~= "idle" then
        supply[playerActiveRecipeId] = (supply[playerActiveRecipeId] or 0) + 1
    end

    local firstMissing = nil ---@type string|nil
    for _, ad in ipairs(ambientDiners_) do
        if not ad.hiddenByBBQ and (ad.state == "ordering" or ad.state == "walking_in")
            and (not ad.dishServed) and (not ad.staffDeliveringDish) and (not ad.staffCooking) then
            local rid = ad.wantDishId
            if (supply[rid] or 0) > 0 then
                supply[rid] = supply[rid] - 1
            else
                local rec = KitchenMenu.GetRecipe(rid)
                if rec ~= nil then
                    -- 检查所有所需真实食材库存是否充足
                    local stockOk = true
                    local missKey = nil
                    for _, req in ipairs(rec.ingredients) do
                        if not ShopEconomy.CanConsume(req.key, req.count) then
                            stockOk = false
                            missKey = req.key
                            break
                        end
                    end
                    if stockOk then
                        return {
                            targetKey = ad.key,
                            recipeId = rec.id,
                            recipeName = rec.name,
                            stove = rec.stove,
                            label = ad.label,
                        }, nil
                    elseif firstMissing == nil then
                        local itemDef = missKey ~= nil and ShopEconomy.GetItem(missKey) or nil
                        firstMissing = "缺" .. (itemDef ~= nil and itemDef.name or rec.name)
                    end
                end
            end
        end
    end
    return nil, firstMissing
end

--- 员工系统专用（大厨老陈）：实际扣除食材与 1 只干净餐盘并将现做好的热菜装盘摆上中央岛台！
---@param recipeId string
---@param chefLevel integer 1..3
---@param bonusTip integer
---@return boolean ok
---@return string msg
function KitchenDelivery.CompleteStaffCookToIsland(recipeId, chefLevel, bonusTip)
    local rec = KitchenMenu.GetRecipe(recipeId)
    if rec == nil then
        return false, "未知菜品"
    end
    local spotIdx, spotPos = KitchenDelivery.FindFreeIslandSpot()
    if spotIdx == nil or spotPos == nil then
        return false, "岛台无空位"
    end
    for _, req in ipairs(rec.ingredients) do
        if not ShopEconomy.CanConsume(req.key, req.count) then
            return false, "食材不足"
        end
    end
    if not PlateStock.ConsumeClean("kitchen") then
        return false, "无干净餐盘"
    end
    for _, req in ipairs(rec.ingredients) do
        ShopEconomy.Consume(req.key, req.count)
    end
    local rating = (chefLevel >= 2) and "主厨招牌" or "不错"
    local bonus = (chefLevel >= 2) and rec.greatBonus or rec.goodBonus
    local reward = rec.baseReward + bonus + math.max(0, math.floor(bonusTip or 0))
    KitchenDelivery.PlaceOnIslandTray(spotIdx, spotPos, {
        recipeId = rec.id,
        recipeName = rec.name,
        rating = rating,
        reward = reward,
    })
    return true, rec.name
end

--- 员工系统专用 2：传菜员从岛台端起指定槽位的热菜（防与玩家重复抢同一盘）
---@param spotIdx integer
---@return KitchenDishInfo|nil
function KitchenDelivery.ClaimIslandTrayForStaff(spotIdx)
    for i, tr in ipairs(islandTrays_) do
        if tr.spotIdx == spotIdx then
            table.remove(islandTrays_, i)
            tr.node:Remove()
            return tr.info
        end
    end
    return nil
end

--- 员工系统专用 2.5：员工传菜途中被店长设为休息时，安全将热菜原样放回岛台（零丢菜零丢盘）
---@param spotIdx integer
---@param spotPos Vector3
---@param info KitchenDishInfo
function KitchenDelivery.ReturnStaffDishToIsland(spotIdx, spotPos, info)
    if info == nil or spotPos == nil then return end
    KitchenDelivery.PlaceOnIslandTray(spotIdx or 1, spotPos, info)
end

--- 员工系统专用 3：传菜员将热菜端到堂食圆桌顾客面前完成上桌结账
---@param targetKey string
---@param info KitchenDishInfo
---@param staffBonus? integer
---@return boolean ok
---@return integer pay
function KitchenDelivery.CompleteStaffDishDelivery(targetKey, info, staffBonus)
    local ad = FindAmbientByKey(targetKey)
    if ad ~= nil then
        ad.staffDeliveringDish = false
    end
    if ad == nil or ad.state ~= "ordering" or ad.dishServed then
        -- 目标已变化或被玩家抢先上菜：安全把盘子算作脏盘回收守恒，不丢盘
        if onDiscardDirtyPlateCb_ ~= nil then
            onDiscardDirtyPlateCb_()
        end
        return false, 0
    end
    local node, puffs = CreateTrayNode(root_, "TableServed_" .. info.recipeId .. "_" .. ad.key,
        ad.platePos, info.recipeId, nil)
    node.rotation = Quaternion(ad.trayYaw, Vector3.UP)
    ad.dishNode = node
    ad.dishPuffs = puffs
    ad.dishServed = true

    local totalPay = info.reward + DELIVER_TIP + MATCH_BONUS + math.max(0, math.floor(staffBonus or 0))
    local comboNote = ""
    local drinkDone = (ad.wantDrinkKey == nil) or ad.drinkServed
    if ad.dishServed and drinkDone then
        if ad.wantDrinkKey ~= nil then
            totalPay = totalPay + COMBO_BONUS
            comboNote = string.format(" · 菜酒齐活+¥%d", COMBO_BONUS)
        end
        ad.state = "eating"
        ad.timer = EAT_DURATION
    end
    if onDeliveredCb_ ~= nil then
        onDeliveredCb_({
            text = string.format("传菜员已上桌（%s）：%s +¥%d%s", ad.label, info.recipeName, totalPay, comboNote),
            totalReward = totalPay,
            countServed = true,
        })
    end
    return true, totalPay
end

--- 员工系统专用 4：查找点酒但尚未上酒且库存充足的堂食顾客（供调酒师小柚自动端酒上桌）
---@return { targetKey: string, drinkKey: string, drinkName: string, stationIdx: integer, stationX: number, label: string, standPos: Vector3, seatX: number, seatZ: number }|nil
function KitchenDelivery.FindStaffDrinkTask()
    local DX = FrontBBQProps.DRINK_X
    for _, ad in ipairs(ambientDiners_) do
        if not ad.hiddenByBBQ and ad.state == "ordering" and ad.wantDrinkKey ~= nil
            and (not ad.drinkServed) and (not ad.drinkReadyOnBar) and (not ad.staffDeliveringDrink) then
            if ShopEconomy.CanConsume(ad.wantDrinkKey, 1) then
                local stIdx = 1
                for i, dd in ipairs(DRINK_DEFS) do
                    if dd.key == ad.wantDrinkKey then
                        stIdx = i
                        break
                    end
                end
                return {
                    targetKey = ad.key,
                    drinkKey = ad.wantDrinkKey,
                    drinkName = KitchenDelivery.GetDrinkDef(ad.wantDrinkKey).name,
                    stationIdx = stIdx,
                    stationX = DX[stIdx] or -3.68,
                    label = ad.label,
                    standPos = ad.standPos,
                    seatX = ad.custX,
                    seatZ = ad.custZ,
                }
            end
        end
    end
    return nil
end

--- 员工系统专用 5：调酒师扣除 1 份真实酒水库存并送到堂食顾客桌上结账
---@param targetKey string
---@param drinkKey string
---@param staffBonus? integer
---@return boolean ok
function KitchenDelivery.CompleteStaffDrinkDelivery(targetKey, drinkKey, staffBonus)
    local ad = FindAmbientByKey(targetKey)
    if ad ~= nil then
        ad.staffDeliveringDrink = false
    end
    if ad == nil or ad.state ~= "ordering" or ad.drinkServed or ad.wantDrinkKey ~= drinkKey then
        return false
    end
    if not ShopEconomy.CanConsume(drinkKey, 1) then
        return false
    end
    ShopEconomy.Consume(drinkKey, 1)
    local dd = KitchenDelivery.GetDrinkDef(drinkKey)
    local dn = root_:CreateChild("TableDrink_" .. drinkKey .. "_" .. ad.key)
    dn.position = ad.drinkPos
    if drinkProps_[drinkKey] ~= nil then
        PropBuilder.Attach(dn, drinkProps_[drinkKey], materials_)
    end
    ad.drinkNode = dn
    ad.drinkServed = true

    local totalPay = dd.price + DRINK_TIP + 3 + math.max(0, math.floor(staffBonus or 0))
    local comboNote = ""
    if ad.dishServed then
        totalPay = totalPay + COMBO_BONUS
        comboNote = string.format(" · 菜酒齐活+¥%d", COMBO_BONUS)
        ad.state = "eating"
        ad.timer = EAT_DURATION
    end
    if onDeliveredCb_ ~= nil then
        onDeliveredCb_({
            text = string.format("调酒师已上酒（%s）：%s +¥%d%s", ad.label, dd.name, totalPay, comboNote),
            totalReward = totalPay,
            countServed = false,
        })
    end
    return true
end

--- 员工系统专用 6：查询桌面上待收的油污脏餐盘（供洗碗工阿强自动巡店收盘）
---@return { id: integer, label: string, pos: Vector3, standPos: Vector3, isBar: boolean }|nil
function KitchenDelivery.FindStaffDirtyTray()
    local dt = dirtyTrays_[1]
    if dt == nil then
        return nil
    end
    return {
        id = dt.id,
        label = dt.label,
        pos = dt.pos,
        standPos = dt.standPos,
        isBar = dt.isBar,
    }
end

--- 员工系统专用 7：洗碗工从桌面收走指定编号的油污脏餐盘并触发翻台释放座位
---@param dirtyId integer
---@return boolean ok
---@return string label
function KitchenDelivery.ClaimDirtyTrayForStaff(dirtyId)
    for i, dt in ipairs(dirtyTrays_) do
        if dt.id == dirtyId then
            local lbl = dt.label
            dt.node:Remove()
            table.remove(dirtyTrays_, i)
            if dt.onCleaned ~= nil then
                dt.onCleaned()
            end
            return true, lbl
        end
    end
    return false, ""
end

--- 判定玩家当前位置可执行的端盘 / 吧台端酒 / 上菜 / 倒掉错餐 / 放回错酒 / 收空餐盘动作
---@param px number
---@param pz number
---@param inPassStation boolean
---@param allowBarDrink boolean   是否允许在吧台酒水台直接端酒（晚班正在吧台内烤串时由前台管）
---@return string|nil action   "deliverDish" | "wrongDeliver" | "discardCarry" | "putBackDrink" | "addDrink" | "pickupDrink" | "putBackTray" | "pickupTray" | "clearDirtyTray"
---@return string|nil label
---@return string|nil extraArg  酒水 key 等附加信息
function KitchenDelivery.EvaluateAction(px, pz, inPassStation, allowBarDrink)
    -- 1. 手里正端着餐盘（热菜或酒水）
    if KitchenDelivery.IsCarrying() then
        local tg, dist = KitchenDelivery.FindNearestTarget(px, pz)
        if tg ~= nil and dist <= DELIVER_RADIUS then
            local dishOk = DishMatchesTarget(tg)
            local drinkOk = DrinkMatchesTarget(tg)
            if dishOk or drinkOk then
                local lbl = (dishOk and drinkOk) and "上菜上酒"
                    or (dishOk and "端给顾客" or "端酒上桌")
                return "deliverDish", lbl, nil
            end
            local wrongLbl = (carryingDish_ ~= nil and not tg.dishServed) and "菜不对"
                or ((carryingDrink_ ~= nil and tg.wantDrinkKey == nil) and "未点酒" or "不对单")
            return "wrongDeliver", wrongLbl, nil
        end
        -- 靠近后厨垃圾桶：允许倒掉做错的热菜/错酒（盘子自动变脏盘进水槽守恒！）
        if Dist2D(px, pz, TRASH_X, TRASH_Z) <= TRASH_RADIUS then
            return "discardCarry", "倒掉错餐", nil
        end
        -- 靠近吧台酒水台：手里端错酒可放回；手里没酒且该台正好是顾客点的酒可顺手加配
        if allowBarDrink then
            local dk = FindNearestDrinkStation(px, pz)
            if dk ~= nil then
                if carryingDrink_ ~= nil and not CheckDrinkOrderMatch(carryingDrink_) then
                    return "putBackDrink", "放回酒水", nil
                elseif carryingDrink_ == nil then
                    local dd = KitchenDelivery.GetDrinkDef(dk)
                    local needed = CheckDrinkOrderMatch(dk)
                    if needed then
                        return "addDrink", "加" .. dd.short, dk
                    end
                    return "addDrink", "未点" .. dd.short, dk
                end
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

    -- 4. 空手站在吧台 4 座酒水台前 → 若吧台已有备好酒杯（且无传菜员）可直接端起，或按顾客点单打酒/端酒
    if allowBarDrink then
        local dk = FindNearestDrinkStation(px, pz)
        if dk ~= nil then
            local dd = KitchenDelivery.GetDrinkDef(dk)
            local needed = CheckDrinkOrderMatch(dk)
            if needed then
                return "pickupDrink", "端" .. dd.short, dk
            end
            for _, b in ipairs(barReadyDrinks_) do
                if b.drinkKey == dk then
                    return "pickupReadyDrink", "代端" .. dd.short, dk
                end
            end
            return "wrongDrink", "未点" .. dd.short, dk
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

---@param fn (fun(): boolean)|nil
function KitchenDelivery.SetDiscardDirtyPlateHook(fn)
    onDiscardDirtyPlateCb_ = fn
end

---@param fn (fun())|nil
function KitchenDelivery.SetCustomerEnterHook(fn)
    onCustomerEnterCb_ = fn
end

--- 是否有堂食动态顾客正在进出店门口附近（供自动玻璃门感应滑开）
---@param x number
---@param z number
---@param radius number
---@return boolean
function KitchenDelivery.IsCustomerNearPoint(x, z, radius)
    local r2 = radius * radius
    for _, ad in ipairs(ambientDiners_) do
        if ad.state == "walking_in" and not ad.hiddenByBBQ then
            local dx, dz = ad.curX - x, ad.curZ - z
            if dx * dx + dz * dz < r2 then
                return true
            end
        end
    end
    for _, lv in ipairs(leavingAmbient_) do
        local dx, dz = lv.x - x, lv.z - z
        if dx * dx + dz * dz < r2 then
            return true
        end
    end
    return false
end

--- 每帧更新手持轻晃、热气、动态堂食顾客进店/落座/享用/起身离店与翻台新随机点单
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
    ambientClock_ = ambientClock_ + dt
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

    -- 3. 动态堂食顾客状态机：真走路进店 → 坐下点餐 → 享用完毕留脏盘并起身步行离店 → 翻台迎新随机顾客！
    local occupiedSeats = {} ---@type table<integer, boolean>
    if bbqDiners ~= nil then
        for _, bd in ipairs(bbqDiners) do
            occupiedSeats[bd.seatIdx] = true
        end
    end
    for _, ad in ipairs(ambientDiners_) do
        if ad.dishPuffs ~= nil and #ad.dishPuffs > 0 then
            updateSteamFn(ad.dishPuffs, steamTime)
        end
        if ad.state == "walking_in" then
            ad.walkT = ad.walkT + dt
            local u = math.max(0.0, math.min(1.0, ad.walkT / math.max(0.1, ad.walkDur)))
            local moveX, moveZ = 0.0, 0.0
            if ad.path ~= nil then
                ad.curX, ad.curZ, ad.curY, moveX, moveZ = SampleWalkPath(ad.path, u * ad.pathLen)
            end
            if not ad.enteredDoor and ad.curZ <= 3.74 then
                ad.enteredDoor = true
                if onCustomerEnterCb_ ~= nil then
                    onCustomerEnterCb_()
                end
            end
            if math.abs(moveX) + math.abs(moveZ) > 1e-4 then
                ad.yaw = TurnAngleToward(ad.yaw, FrontBBQProps.FaceDir(moveX, moveZ), 7.5 * dt)
            end
            ad.walkPhase = ad.walkPhase + dt * 9.5
            ad.walkAmt = math.min(1.0, ad.walkAmt + dt * 8.0)
            ad.sitAmt = 0.0
            local lean = 0.035 * math.sin(ad.walkPhase) * ad.walkAmt
            if not ad.hiddenByBBQ and ad.dynHandle ~= nil then
                FrontBBQProps.UpdateDynamicCustomer(ad.dynHandle, ad.curX, ad.curZ, ad.yaw, true,
                    0.0, lean, ad.walkPhase, ad.walkAmt, ad.curY, 0.0, ad.seatTop)
            end
            if u >= 1.0 then
                ad.curX, ad.curY, ad.curZ = ad.custX, FLOOR_Y, ad.custZ
                local drinkDone = (ad.wantDrinkKey == nil) or ad.drinkServed
                if ad.dishServed and drinkDone then
                    ad.state = "eating"
                    ad.timer = EAT_DURATION
                else
                    ad.state = "ordering"
                end
                RebuildActiveTargets(bbqDiners)
            end
        elseif ad.state == "ordering" or ad.state == "eating" then
            ad.walkAmt = math.max(0.0, ad.walkAmt - dt * 10.0)
            ad.yaw = TurnAngleToward(ad.yaw, ad.seatYaw, 5.5 * dt)
            if ad.walkAmt < 0.15 then
                ad.sitAmt = math.min(1.0, ad.sitAmt + dt * 4.2)
            end
            local bob = 0.003 * math.sin(ambientClock_ * 2.1 + ad.orderNo)
            if not ad.hiddenByBBQ and ad.dynHandle ~= nil then
                FrontBBQProps.UpdateDynamicCustomer(ad.dynHandle, ad.custX, ad.custZ, ad.yaw, true,
                    bob, 0.0, 0.0, ad.walkAmt, FLOOR_Y, ad.sitAmt, ad.seatTop)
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
                    -- 把顾客模型交接给离店队列：自然站起并走下台阶离开，绝不凭空瞬移消失！
                    if ad.dynHandle ~= nil then
                        local exitPath = FrontBBQProps.BuildExitPath(ad.custX, ad.custZ, FLOOR_Y)
                        local exitLen = CalcPathLen(exitPath)
                        leavingAmbient_[#leavingAmbient_ + 1] = {
                            dynHandle = ad.dynHandle,
                            state = "standup",
                            standT = 0.34,
                            x = ad.custX,
                            y = FLOOR_Y,
                            z = ad.custZ,
                            yaw = ad.yaw,
                            seatTop = ad.seatTop,
                            sitAmt = ad.sitAmt,
                            path = exitPath,
                            pathLen = exitLen,
                            t = 0.0,
                            dur = math.max(1.2, exitLen / AMBIENT_EXIT_SPEED),
                            walkPhase = 0.0,
                            walkAmt = 0.0,
                        }
                        ad.dynHandle = nil
                    end
                    ad.state = "dirty"
                    ad.hiddenByBBQ = true
                    local targetAd = ad
                    KitchenDelivery.AddTableDirtyTray(ad.platePos, ad.seatIdx, ad.label, false, function()
                        targetAd.state = "respawning"
                        targetAd.timer = RESPAWN_DELAY
                    end)
                end
            end
        elseif ad.state == "respawning" then
            ad.timer = ad.timer - dt
            if ad.timer <= 0.0 then
                -- 随机挑选全新圆桌空椅 + 洗牌随机造型，从门外推门走进来点全新随机菜！
                local oldDish = ad.wantDishId
                local oldTag = ad.shortTag
                if ad.dynHandle ~= nil and ad.dynHandle.node ~= nil then
                    ad.dynHandle.node:Remove()
                    ad.dynHandle = nil
                end
                local nextDiner = SpawnSingleAmbientDiner(oldDish, oldTag, occupiedSeats)
                if nextDiner ~= nil then
                    ambientDiners_[1] = nextDiner
                end
            end
        end
    end

    -- 3b. 吃饱起身离店的堂食顾客：站起来 → 走经中央过道 → 推开自动门走下台阶离开
    for i = #leavingAmbient_, 1, -1 do
        local lv = leavingAmbient_[i]
        if lv.state == "standup" then
            lv.standT = lv.standT - dt
            lv.sitAmt = math.max(0.0, lv.sitAmt - dt * 5.5)
            FrontBBQProps.UpdateDynamicCustomer(lv.dynHandle, lv.x, lv.z, lv.yaw, true,
                0.0, 0.0, 0.0, 0.0, lv.y, lv.sitAmt, lv.seatTop)
            if lv.standT <= 0.0 then
                lv.state = "walking_out"
                lv.sitAmt = 0.0
            end
        else
            lv.t = lv.t + dt
            local u = math.max(0.0, math.min(1.0, lv.t / math.max(0.1, lv.dur)))
            local moveX, moveZ = 0.0, 0.0
            lv.x, lv.z, lv.y, moveX, moveZ = SampleWalkPath(lv.path, u * lv.pathLen)
            if math.abs(moveX) + math.abs(moveZ) > 1e-4 then
                lv.yaw = TurnAngleToward(lv.yaw, FrontBBQProps.FaceDir(moveX, moveZ), 7.5 * dt)
            end
            lv.walkPhase = lv.walkPhase + dt * 9.5
            lv.walkAmt = math.min(1.0, lv.walkAmt + dt * 7.0)
            local lean = 0.035 * math.sin(lv.walkPhase) * lv.walkAmt
            FrontBBQProps.UpdateDynamicCustomer(lv.dynHandle, lv.x, lv.z, lv.yaw, true,
                0.0, lean, lv.walkPhase, lv.walkAmt, lv.y, 0.0, lv.seatTop)
            if u >= 1.0 then
                if lv.dynHandle.node ~= nil then
                    lv.dynHandle.node:Remove()
                end
                table.remove(leavingAmbient_, i)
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
    barReadyDrinks_ = {}
    nextReadyDrinkId_ = 1
    bbqServed_ = {}
    dirtyTrays_ = {}
    activeTargets_ = {}
    ambientDiners_ = {}
    leavingAmbient_ = {}
    ambientBuilt_ = false
    nextOrderNo_ = 1
    ambientClock_ = 0.0
    variantDeck_ = {}
    variantPos_ = 0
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
