-- 前台炭火烧烤（自取档口）玩法：
--   顾客点单出票 → 订单盒取生串 → 8 炉位烤串（绿区翻面 / 金区起串）→ 齐单端盘
--   → 对号放进 A/B/C 取餐口 → 按铃叫号 → 顾客自己走到取餐口端走。
-- 3D 道具与贴图在 Game/FrontBBQProps.lua，HUD 在 Game/FrontBBQHUD.lua。
local FrontBBQProps = require("Game.FrontBBQProps")
local FrontBBQHUD = require("Game.FrontBBQHUD")
local CookingHUD = require("Game.CookingHUD")
local Player = require("Game.Player")
require "urhox-libs.UI.VirtualControls"

local FrontBBQ = {}
FrontBBQ._ext = {
    delivery = require("Game.FrontBBQDelivery"),
    staffState = require("Game.StaffState"),
    onTrayReturned = nil, ---@type (fun())|nil
    getReturnedCount = nil, ---@type (fun(): integer)|nil
    plateStock = require("Game.PlateStock"),
    onRecoverDirtyPlate = nil, ---@type (fun(): boolean)|nil
    onStashDirtyCarry = nil, ---@type (fun(): integer, string)|nil
    getExtraEatingMarkers = nil, ---@type (fun(): { x: number, y: number, z: number, progress: number, remainSec: integer }[])|nil
    getStaffMarkers = nil, ---@type (fun(): { kind: "bubble"|"eatRing", x: number, y: number, z: number, text?: string, lane?: integer, style?: string, progress?: number, remainSec?: integer }[])|nil
    getDirtySummary = nil, ---@type (fun(): { tableDirty: integer, returnDirty: integer, carryDirty: integer, sinkDirty: integer, washing: integer })|nil
    plateVisualBound = false,
    externalCarry = false,
    variantDeck = {}, ---@type integer[]
    variantPos = 0,
    paused = false,
    economy = nil, ---@type table|nil
    onNeedRestock = nil, ---@type (fun(tab: "bbq"|"drink"))|nil
    -- 每晚固定客流（随装修提升）+ 30 分钟一晚倒计时 + 账本记账状态（全放 _ext 避免超出 Lua 200 局部变量上限）
    nightDuration = 1800.0,
    nightRemaining = 1800.0,
    nightElapsed = 0.0,
    nightQuota = 8,
    nightTargetRev = 435,
    leftCount = 0,
    endReason = "completed",
    nightRecorded = false,
    getNightQuota = nil, ---@type (fun(): integer)|nil
    getShopMeta = nil, ---@type (fun(): integer, integer)|nil
}

--- 根据全店脏盘分布拼出贴心缺盘提示文案（告诉玩家盘子在哪、去哪收/洗）
---@return string
function FrontBBQ._ext.formatNoPlateMsg()
    local ps = FrontBBQ._ext.plateStock
    local total = ps.GetTotal()
    local info = FrontBBQ._ext.getDirtySummary and FrontBBQ._ext.getDirtySummary() or nil
    if info ~= nil then
        if info.sinkDirty > 0 or info.washing > 0 then
            return string.format("干净餐盘用光了（0/%d）！后厨水槽还有 %d 只待洗，掀暖帘进去洗盘子！",
                total, info.sinkDirty + info.washing)
        elseif info.carryDirty > 0 then
            return string.format("干净餐盘用光了（0/%d）！先把手里 %d 只脏盘抱进后厨水槽洗净！",
                total, info.carryDirty)
        elseif info.tableDirty > 0 then
            return string.format("干净餐盘用光了（0/%d）！餐桌上有 %d 只空脏盘，快去收进后厨洗碗！",
                total, info.tableDirty)
        elseif info.returnDirty > 0 then
            return string.format("干净餐盘用光了（0/%d）！门口回收台有 %d 只脏盘，抱进后厨洗碗！",
                total, info.returnDirty)
        end
    end
    return string.format("干净餐盘用光了（0/%d）！等顾客吃完去收脏盘，进后厨双槽洗碗池洗净！", total)
end

--- 为订单领用并锁定 1 只干净餐盘（已有盘直接返回 true；没盘返回 false）
---@param t BBQTicket
---@return boolean
function FrontBBQ._ext.ensureTicketPlate(t)
    if t.hasPlate then
        return true
    end
    local ps = FrontBBQ._ext.plateStock
    if not ps.ConsumeClean("bbq") then
        return false
    end
    t.hasPlate = true
    if t.trayLoc == "none" then
        t.trayLoc = "pass"
    end
    return true
end

--- 释放订单时回收它占用的餐盘（没装过菜/酒退回干净盘；已装菜/酒送后厨脏盘暂存区，保证全店总盘守恒）
---@param t BBQTicket
function FrontBBQ._ext.recoverTicketPlate(t)
    if not t.hasPlate then
        return
    end
    t.hasPlate = false
    local ps = FrontBBQ._ext.plateStock
    local dirty = (t.doneCount > 0) or (t.drinkDone > 0)
    if dirty and FrontBBQ._ext.onRecoverDirtyPlate ~= nil then
        if not FrontBBQ._ext.onRecoverDirtyPlate() then
            ps.ReturnClean(1, "bbq_fallback")
        end
    else
        ps.ReturnClean(1, "bbq_cancel_clean")
    end
end

--- 查找空闲的顾客用餐托盘槽位（1..DINER_TRAY_COUNT），修复超过 8 单时 trayIndex 越界问题
---@param diners BBQDiner[]
---@return integer
function FrontBBQ._ext.acquireDinerTrayIndex(diners)
    local used = {} ---@type table<integer, boolean>
    for _, d in ipairs(diners) do
        if d.trayIndex ~= nil then
            used[d.trayIndex] = true
        end
    end
    for i = 1, FrontBBQProps.DINER_TRAY_COUNT do
        if not used[i] then
            return i
        end
    end
    return 1
end

--- 不重样洗牌抽取下一位顾客外观编号（1..CUSTOMER_VARIANT_COUNT）
---@return integer
function FrontBBQ._ext.nextVariant()
    local total = FrontBBQProps.CUSTOMER_VARIANT_COUNT or 2
    local deck = FrontBBQ._ext.variantDeck
    if #deck ~= total or FrontBBQ._ext.variantPos >= total then
        deck = {}
        for i = 1, total do
            deck[i] = i
        end
        for i = total, 2, -1 do
            local j = math.random(1, i)
            deck[i], deck[j] = deck[j], deck[i]
        end
        FrontBBQ._ext.variantDeck = deck
        FrontBBQ._ext.variantPos = 0
    end
    FrontBBQ._ext.variantPos = FrontBBQ._ext.variantPos + 1
    return deck[FrontBBQ._ext.variantPos] or 1
end

local FLOOR_Y = FrontBBQProps.FLOOR_Y
local TIER_TOP = FrontBBQProps.TIER_TOP
local GRILL_Y = FrontBBQProps.GRILL_Y
local SLOT_X = FrontBBQProps.SLOT_X
local SLOT_COUNT = #SLOT_X
local SLOT_Z = FrontBBQProps.SLOT_Z
local RAW_X = FrontBBQProps.RAW_X
local RAW_Z = FrontBBQProps.RAW_Z
local PASS_X = FrontBBQProps.PASS_X
local PASS_Z = FrontBBQProps.PASS_Z
local PASS_Y = FrontBBQProps.PASS_Y
local BAY_X = FrontBBQProps.BAY_X
local BAY_Z = FrontBBQProps.BAY_Z
local BAY_TOP = FrontBBQProps.BAY_TOP
local BAY_STAND_Z = FrontBBQProps.BAY_STAND_Z
local START_X = FrontBBQProps.START_X
local START_Z = FrontBBQProps.START_Z
local DRINK_X = FrontBBQProps.DRINK_X
local DRINK_Z = FrontBBQProps.DRINK_Z
local DRINK_TOP = FrontBBQProps.DRINK_TOP
local DRINK_KINDS = FrontBBQProps.DRINK_KINDS
local TRAY_RETURN_STAND_X = FrontBBQProps.TRAY_RETURN_STAND_X
local TRAY_RETURN_STAND_Z = FrontBBQProps.TRAY_RETURN_STAND_Z
local WAIT_SPOTS = FrontBBQProps.WAIT_SPOTS
local SEATS = FrontBBQProps.SEATS
local CUSTOMER_POOL_SIZE = FrontBBQProps.CUSTOMER_POOL_SIZE
local DINER_TRAY_COUNT = FrontBBQProps.DINER_TRAY_COUNT
local CUSTOMER_WALK_SPEED = 1.45  -- 顾客进店走路速度（米/秒）
local CUSTOMER_EXIT_SPEED = 1.55  -- 顾客离店走路速度（米/秒）
local DINER_EAT_TIME = 15.0       -- 顾客拿到餐后端回桌上吃饭的时间（秒）

local TARGET_SERVED = 8
local MAX_ACTIVE = 3
local HAND_MAX = 18
local GRACE = 1.2
local BURN_TIME = 0.9
local HEAT_LIMIT = 60.0
local HEAT_WARN = 40.0
local FLIP_ANIM = 0.28
local GAME_OVER_DELAY = 0.9
local POUR_GRACE = 1.0          -- 倒过绿区后的宽限时间（秒）
local POUR_SPILL_TIME = 0.8     -- 洒酒后清理时间（秒）

-- ===== 食材与订单 =====
---@class BBQKindDef
---@field name string
---@field t1 number
---@field f0 number
---@field f1 number
---@field t2 number
---@field p0 number
---@field p1 number
---@field price integer
---@field tip integer
local KINDS = {
    -- f0/f1、p0/p1 已按整单批量操作调过：全部 9 种食材的翻面/起串完美区均有重叠，
    -- 同一单的串一起翻、一起起时也能全部落在完美区。
    eggplant = { name = "烤茄子",   t1 = 4.2, f0 = 0.42, f1 = 0.80, t2 = 5.0, p0 = 0.42, p1 = 0.95, price = 8, tip = 2 },
    wing     = { name = "烤鸡翅",   t1 = 4.0, f0 = 0.45, f1 = 0.80, t2 = 4.8, p0 = 0.42, p1 = 0.95, price = 9, tip = 2 },
    shrimp   = { name = "烤大虾",   t1 = 3.2, f0 = 0.52, f1 = 0.85, t2 = 3.8, p0 = 0.55, p1 = 0.95, price = 9, tip = 2 },
    squid    = { name = "烤鱿鱼",   t1 = 3.1, f0 = 0.52, f1 = 0.85, t2 = 3.7, p0 = 0.56, p1 = 0.95, price = 8, tip = 2 },
    lamb     = { name = "羊肉串",   t1 = 3.0, f0 = 0.55, f1 = 0.85, t2 = 3.6, p0 = 0.60, p1 = 0.95, price = 6, tip = 2 },
    sausage  = { name = "烤香肠",   t1 = 2.8, f0 = 0.55, f1 = 0.88, t2 = 3.2, p0 = 0.60, p1 = 0.96, price = 5, tip = 2 },
    gluten   = { name = "烤面筋",   t1 = 2.6, f0 = 0.58, f1 = 0.90, t2 = 3.0, p0 = 0.62, p1 = 0.98, price = 4, tip = 2 },
    chive    = { name = "烤韭菜",   t1 = 2.4, f0 = 0.58, f1 = 0.92, t2 = 2.6, p0 = 0.62, p1 = 1.00, price = 4, tip = 2 },
    bun      = { name = "烤馒头片", t1 = 2.2, f0 = 0.60, f1 = 0.90, t2 = 2.4, p0 = 0.65, p1 = 1.00, price = 3, tip = 2 },
}
local KIND_ORDER = { "eggplant", "wing", "shrimp", "squid", "lamb", "sausage", "gluten", "chive", "bun" }
local SHORT_NAMES = {
    eggplant = "茄子", wing = "鸡翅", shrimp = "大虾", squid = "鱿鱼",
    lamb = "羊肉", sausage = "香肠", gluten = "面筋", chive = "韭菜", bun = "馒头",
}

---@class BBQDrinkDef
---@field name string
---@field short string
---@field price integer
---@field tip integer
---@field dur number    倒满时间（秒）
---@field p0 number     完美出酒窗口起点（比例）
---@field p1 number     完美出酒窗口终点（比例）
local DRINK_DEFS = {
    beer    = { name = "扎啤",   short = "扎啤",   price = 8,  tip = 2, dur = 2.6, p0 = 0.60, p1 = 0.90 },
    baijiu  = { name = "白酒",   short = "白酒",   price = 12, tip = 2, dur = 2.2, p0 = 0.62, p1 = 0.92 },
    wine    = { name = "红酒",   short = "红酒",   price = 18, tip = 2, dur = 3.0, p0 = 0.58, p1 = 0.90 },
    whiskey = { name = "威士忌", short = "威士忌", price = 16, tip = 2, dur = 2.8, p0 = 0.60, p1 = 0.90 },
}
local DRINK_ORDER = { "beer", "baijiu", "wine", "whiskey" }

---@class BBQOrderDef
---@field patience number
---@field items { kind: string, count: integer }[]
---@field drinks { kind: string, count: integer }[]
-- 每单 5–6 支，整单一起取串、一起上炉、一起翻面/起串（现实烧烤摊一次烤一批）；
-- 8 单覆盖全部 9 种烧烤食材（羊肉/鸡翅/馒头/面筋/香肠/茄子/鱿鱼/大虾/韭菜），
-- 任意连续 3 单占炉数 ≤ 8，且每单附带 1–2 杯酒（扎啤/白酒/红酒/威士忌）。
---@type BBQOrderDef[]
local ORDERS = {
    { patience = 290, items = { { kind = "lamb", count = 3 }, { kind = "sausage", count = 2 } },
        drinks = { { kind = "beer", count = 1 } } },
    { patience = 285, items = { { kind = "gluten", count = 3 }, { kind = "wing", count = 2 } },
        drinks = { { kind = "beer", count = 1 } } },
    { patience = 285, items = { { kind = "eggplant", count = 2 }, { kind = "chive", count = 3 } },
        drinks = { { kind = "baijiu", count = 1 } } },
    { patience = 280, items = { { kind = "squid", count = 3 }, { kind = "bun", count = 3 } },
        drinks = { { kind = "wine", count = 1 } } },
    { patience = 280, items = { { kind = "shrimp", count = 3 }, { kind = "gluten", count = 3 } },
        drinks = { { kind = "beer", count = 2 } } },
    { patience = 280, items = { { kind = "eggplant", count = 3 }, { kind = "sausage", count = 3 } },
        drinks = { { kind = "baijiu", count = 1 }, { kind = "wine", count = 1 } } },
    { patience = 320, items = { { kind = "shrimp", count = 2 }, { kind = "squid", count = 2 }, { kind = "chive", count = 2 } },
        drinks = { { kind = "whiskey", count = 1 }, { kind = "beer", count = 1 } } },
    { patience = 320, items = { { kind = "wing", count = 2 }, { kind = "lamb", count = 2 }, { kind = "eggplant", count = 2 } },
        drinks = { { kind = "whiskey", count = 1 }, { kind = "wine", count = 1 } } },
    { patience = 285, items = { { kind = "lamb", count = 3 }, { kind = "chive", count = 2 } },
        drinks = { { kind = "beer", count = 2 } } },
    { patience = 320, items = { { kind = "shrimp", count = 2 }, { kind = "wing", count = 2 }, { kind = "bun", count = 2 } },
        drinks = { { kind = "baijiu", count = 1 }, { kind = "beer", count = 1 } } },
    { patience = 320, items = { { kind = "squid", count = 2 }, { kind = "sausage", count = 2 }, { kind = "gluten", count = 2 } },
        drinks = { { kind = "wine", count = 1 }, { kind = "whiskey", count = 1 } } },
    { patience = 320, items = { { kind = "lamb", count = 2 }, { kind = "shrimp", count = 2 }, { kind = "eggplant", count = 2 } },
        drinks = { { kind = "beer", count = 1 }, { kind = "baijiu", count = 1 } } },
}
local LANE_LETTERS = { "A", "B", "C" }

--- 随机点餐生成器：每桌顾客真正随机组合 2~3 种烧烤生串（共 5~6 串）+ 1~2 杯随机酒水
---@return BBQOrderDef
function FrontBBQ._ext.generateRandomOrder()
    -- 1. 从 9 种烧烤生串洗牌随机挑选 2 或 3 种
    local pool = {} ---@type string[]
    for i = 1, #KIND_ORDER do
        pool[i] = KIND_ORDER[i]
    end
    for i = #pool, 2, -1 do
        local j = math.random(1, i)
        pool[i], pool[j] = pool[j], pool[i]
    end
    local kindCount = (math.random() < 0.55) and 2 or 3
    local items = {} ---@type { kind: string, count: integer }[]
    if kindCount == 2 then
        local c1 = math.random(2, 3)
        local c2 = (c1 == 3) and math.random(2, 3) or 3
        items[1] = { kind = pool[1], count = c1 }
        items[2] = { kind = pool[2], count = c2 }
    else
        items[1] = { kind = pool[1], count = 2 }
        items[2] = { kind = pool[2], count = 2 }
        items[3] = { kind = pool[3], count = (math.random() < 0.5) and 1 or 2 }
    end

    -- 2. 从 4 种吧台酒水随机挑选 1 或 2 杯（支持同款 2 杯或两款各 1 杯）
    local dPool = {} ---@type string[]
    for i = 1, #DRINK_ORDER do
        dPool[i] = DRINK_ORDER[i]
    end
    for i = #dPool, 2, -1 do
        local j = math.random(1, i)
        dPool[i], dPool[j] = dPool[j], dPool[i]
    end
    local drinks = {} ---@type { kind: string, count: integer }[]
    local drinkMode = math.random(1, 3)
    if drinkMode == 1 then
        drinks[1] = { kind = dPool[1], count = 1 }
    elseif drinkMode == 2 then
        drinks[1] = { kind = dPool[1], count = 2 }
    else
        drinks[1] = { kind = dPool[1], count = 1 }
        drinks[2] = { kind = dPool[2], count = 1 }
    end

    local patience = (kindCount == 3) and math.random(290, 340) or math.random(260, 300)
    return { patience = patience, items = items, drinks = drinks }
end

--- 按当晚固定客流数量计算本晚目标营业额（基础餐酒价之和，小费另计）
---@param quota integer
---@return integer
function FrontBBQ._ext.calcTargetRev(quota)
    local n = math.max(1, math.floor(quota or TARGET_SERVED))
    local total = 0
    for i = 1, n do
        local def = ORDERS[((i - 1) % #ORDERS) + 1]
        for _, item in ipairs(def.items) do
            total = total + item.count * KINDS[item.kind].price
        end
        for _, drink in ipairs(def.drinks or {}) do
            total = total + drink.count * DRINK_DEFS[drink.kind].price
        end
    end
    return total
end

--- 读取当前装修等级对应的每晚固定顾客人数（基础 8 + 装修扩容）
---@return integer
function FrontBBQ._ext.resolveQuota()
    if FrontBBQ._ext.getNightQuota ~= nil then
        local q = math.floor(FrontBBQ._ext.getNightQuota() or TARGET_SERVED)
        if q >= 1 then
            return q
        end
    end
    return TARGET_SERVED
end

FrontBBQ.TARGET_REVENUE = FrontBBQ._ext.calcTargetRev(TARGET_SERVED)
local LANE_RGB = {
    { 0.86, 0.34, 0.25 },
    { 0.92, 0.67, 0.24 },
    { 0.29, 0.66, 0.60 },
}
local C_GREEN = { 46, 178, 104, 255 }
local C_AMBER = { 214, 128, 30, 255 }
local C_RED = { 226, 64, 84, 255 }
local C_CREAM = { 240, 140, 60, 255 }
local C_MUTED = { 150, 138, 172, 255 }
local C_WHITE = { 255, 255, 255, 255 }
local C_LANE_UI = {
    { 214, 58, 68, 255 },
    { 186, 112, 20, 255 },
    { 24, 136, 132, 255 },
}
-- 状态胶囊底色（动漫画风高饱和糖果色，配白字 + 深靛描边）
local STATUS_BG_GREEN = { 76, 204, 118, 255 }
local STATUS_BG_AMBER = { 250, 160, 44, 255 }
local STATUS_BG_RED = { 255, 86, 96, 255 }

-- ===== 运行时类型 =====
---@class BBQTicket
---@field id integer
---@field lane integer
---@field patienceMax number
---@field patience number
---@field need table<string, integer>
---@field done table<string, integer>
---@field activeRaw table<string, integer>
---@field needDrinks table<string, integer>
---@field doneDrinks table<string, integer>
---@field drinkTotal integer
---@field drinkDone integer
---@field drinkKinds string[]
---@field perfectDrinks integer
---@field normalDrinks integer
---@field total integer
---@field doneCount integer
---@field doneKinds string[]
---@field perfectSkewers integer
---@field normalSkewers integer
---@field flips integer
---@field rawTaken integer
---@field hasPlate boolean
---@field complete boolean
---@field trayLoc string 'none'|'pass'|'carried'|'bay'
---@field trayBay integer|nil
---@field heat number
---@field cold boolean
---@field warnedHeat boolean
---@field tipsOk boolean
---@field called boolean
---@field confused boolean
---@field pendingBay boolean
---@field enteredDoor? boolean
---@field custState string 'toWait'|'seated'|'waiting'|'standup'|'toBay'|'pickup'|'confused'
---@field seat integer|nil
---@field seatX number
---@field seatZ number
---@field seatYaw number
---@field seatTop number
---@field seatIsTable boolean
---@field sitAmt number
---@field standT number
---@field cx number
---@field cz number
---@field cy number
---@field sx number
---@field sz number
---@field tx number
---@field tz number
---@field ct number
---@field cdur number
---@field moveX number
---@field moveZ number
---@field path CustomerWaypoint[]|nil
---@field pathLen number
---@field pool integer
---@field gender integer
---@field yaw number
---@field pickupT number
---@field walkPhase number
---@field walkAmt number

---@class BBQSlot
---@field state string 'empty'|'cooking'|'burnt'
---@field lane integer
---@field ticketId integer|nil
---@field kind string|nil
---@field count integer 这一炉位一起烤的串数（同单同种）
---@field stage integer
---@field t number
---@field perfectFlip boolean
---@field anim string|nil
---@field animT number
---@field burnT number

---@class BBQHandItem
---@field ticketId integer
---@field lane integer
---@field kind string
---@field count integer 手里这一批同种生串的支数

---@class BBQReturning
---@field pool integer
---@field gender integer
---@field lane integer
---@field x number
---@field z number
---@field y number
---@field path CustomerWaypoint[]
---@field pathLen number
---@field moveX number
---@field moveZ number
---@field t number
---@field dur number
---@field yaw number
---@field bubble string
---@field bubbleT number
---@field walkPhase number
---@field walkAmt number
---@field sitAmt number
---@field seatTop number

---@class BBQDrinkStation
---@field kind string
---@field state string 'idle'|'pouring'|'spilled'
---@field ticketId integer|nil
---@field t number
---@field spillT number

---@class BBQDiner
---@field id integer
---@field pool integer
---@field gender integer
---@field lane integer
---@field seat integer
---@field seatX number
---@field seatZ number
---@field seatYaw number
---@field seatTop number
---@field seatIsTable boolean
---@field trayIndex integer
---@field trayKinds string[]
---@field trayDrinks string[]
---@field state string 'toSeat'|'eating'|'standup'|'toReturn'
---@field standT number
---@field x number
---@field z number
---@field y number
---@field path CustomerWaypoint[]
---@field pathLen number
---@field moveX number
---@field moveZ number
---@field t number
---@field dur number
---@field yaw number
---@field walkPhase number
---@field walkAmt number
---@field sitAmt number
---@field eatT number
---@field trayOnTable? boolean

---@class BBQTarget
---@field kind string 'none'|'start'|'box'|'slot'|'pass'|'bay'|'drink'|'deliver'
---@field index integer
---@field action string|nil
---@field label string
---@field hint? string
---@field enabled boolean
---@field warning boolean
---@field ticket BBQTicket|nil
---@field x number
---@field y number
---@field z number
---@field w number
---@field d number

-- ===== 模块状态 =====
---@type Node|nil
local root_
---@type Node|nil
local cameraNode_
---@type VirtualButton|nil
local button_
local mode_ = "idle"
local shiftSuccess_ = true
local endTimer_ = 0.0
local prevShowBBQ_ = false
local time_ = 0.0
local lastPx_, lastPz_ = 0.0, 0.0
-- 操作聚焦状态：仅按下操作按钮后才聚焦（owned = 当前相机是否由前台烧烤接管）
---@class FrontBBQFocus
---@field owned boolean
---@field applied boolean
---@field holdT number
---@field point Vector3|nil
---@field key string|nil
---@field anchorX number
---@field anchorZ number
---@field pointFor fun(t: BBQTarget|nil): Vector3|nil
---@field trigger fun(t: BBQTarget|nil, hold: number)
---@field holds table<string, number>
---@type FrontBBQFocus
local Focus = {
    owned = false, applied = false, holdT = 0.0, point = nil, key = nil, anchorX = 0.0, anchorZ = 0.0,
    holds = {
        start = 1.0, take = 0.6, place = 0.9, flip = 0.7, pull = 0.6,
        carryTray = 0.6, placeBay = 0.9, ringBell = 1.2, retrieveTray = 0.6,
        pourStart = 0.4, pourStop = 0.6,
    },
}

local served_ = 0
local coins_ = 0
local perfectTotal_ = 0
local normalTotal_ = 0
local burntTotal_ = 0
local perfectDrinks_ = 0
local normalDrinks_ = 0
local spilledDrinks_ = 0
local wrongCount_ = 0
local reputation_ = 3
local nextOrder_ = 1
local spawnTimer_ = 0.0

---@type table<integer, BBQTicket|nil>
local laneTickets_ = { nil, nil, nil }
---@type table<integer, BBQTicket>
local ticketById_ = {}
---@type BBQSlot[]
local slots_ = {}
---@type BBQDrinkStation[]
local drinkStations_ = {}
---@type BBQHandItem[]
local hand_ = {}
---@type table<integer, integer|nil>
local bayTray_ = { nil, nil, nil }
local carriedTicket_ = nil ---@type integer|nil
---@type BBQReturning[]
local returning_ = {}
---@type BBQDiner[]
local diners_ = {}
---@type table<integer, boolean>
local poolUsed_ = {}
---@type table<integer, boolean>
local seatOwner_ = {}
local bellBounce_ = { 0.0, 0.0, 0.0 }
local target_ = nil ---@type BBQTarget|nil

-- ===== 小工具 =====
local function Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function Lerp(a, b, t)
    return a + (b - a) * t
end

local function Dist(ax, az, bx, bz)
    local dx, dz = ax - bx, az - bz
    return math.sqrt(dx * dx + dz * dz)
end

---@param path CustomerWaypoint[]
---@return number
local function PathLength(path)
    local total = 0.0
    for i = 2, #path do
        total = total + Dist(path[i - 1].x, path[i - 1].z, path[i].x, path[i].z)
    end
    return total
end

--- 沿折线路径推进已走距离 s，返回位置、地面高度和当前路段方向
---@param path CustomerWaypoint[]
---@param s number
---@return number x
---@return number z
---@return number y
---@return number dirX
---@return number dirZ
local function SamplePath(path, s)
    local remain = s
    for i = 2, #path do
        local a, b = path[i - 1], path[i]
        local segLen = Dist(a.x, a.z, b.x, b.z)
        if remain <= segLen or i == #path then
            local u = (segLen > 1e-5) and Clamp(remain / segLen, 0.0, 1.0) or 1.0
            return a.x + (b.x - a.x) * u,
                a.z + (b.z - a.z) * u,
                a.y + (b.y - a.y) * u,
                b.x - a.x, b.z - a.z
        end
        remain = remain - segLen
    end
    local p = path[#path]
    return p.x, p.z, p.y, 0.0, 0.0
end

local function ShortestAngle(from, to)
    return (to - from + math.pi) % (2.0 * math.pi) - math.pi
end

---@param from number
---@param to number
---@param maxStep number
---@return number
local function TurnToward(from, to, maxStep)
    local d = ShortestAngle(from, to)
    if math.abs(d) <= maxStep then return to end
    return from + (d > 0 and maxStep or -maxStep)
end

---@param px number
---@param pz number
---@return boolean
local function IsBehindBar(px, pz)
    return px > -4.85 and px < 5.9 and pz < -7.78 and pz > -9.45
end

---@param px number
---@param pz number
---@return boolean
local function NearBar(px, pz)
    return px > -5.4 and px < 5.75 and pz > -9.45 and pz < -4.1
end

---@param px number
---@param pz number
---@return boolean
local function InStartZone(px, pz)
    return IsBehindBar(px, pz) and Dist(px, pz, START_X, START_Z) <= 0.72
end

---@param px number
---@param xs number[]
---@return integer
local function NearestIndex(px, xs)
    local best, bestD = 1, math.huge
    for i, x in ipairs(xs) do
        local d = math.abs(px - x)
        if d < bestD then best, bestD = i, d end
    end
    return best
end

---@param index integer
---@return BBQSlot
local function MakeEmptySlot(index)
    local _ = index
    return {
        state = "empty", lane = 0, ticketId = nil, kind = nil, count = 0, stage = 1, t = 0,
        perfectFlip = false, anim = nil, animT = 0, burnT = 0,
    }
end

---@param t BBQTicket
---@return integer
local function OnGrillCount(t)
    local n = 0
    for i = 1, SLOT_COUNT do
        local s = slots_[i]
        if s.state == "cooking" and s.ticketId == t.id then n = n + (s.count or 1) end
    end
    return n
end

---@param t BBQTicket
---@return integer
local function InHandCount(t)
    local n = 0
    for _, it in ipairs(hand_) do
        if it.ticketId == t.id then n = n + (it.count or 1) end
    end
    return n
end

--- 手里一共几支串
---@return integer
local function HandSkewerCount()
    local n = 0
    for _, it in ipairs(hand_) do
        n = n + (it.count or 1)
    end
    return n
end

--- 该单还没取的生串总数（一次取串会把剩余全部取走）
---@param t BBQTicket
---@return integer
local function RemainingRawCount(t)
    local n = 0
    for _, kind in ipairs(KIND_ORDER) do
        local need = t.need[kind] or 0
        local used = (t.done[kind] or 0) + (t.activeRaw[kind] or 0)
        if used < need then
            n = n + (need - used)
        end
    end
    return n
end

--- 某单在炉上指定阶段的串数（按炉位上的支数累计）
---@param ticketId integer|nil
---@param stage integer
---@return integer
local function CountTicketStage(ticketId, stage)
    if ticketId == nil then return 0 end
    local n = 0
    for i = 1, SLOT_COUNT do
        local s = slots_[i]
        if s.state == "cooking" and s.ticketId == ticketId and s.stage == stage then
            n = n + (s.count or 1)
        end
    end
    return n
end

---@param t BBQTicket
---@return string
local function ItemsSummary(t)
    local parts = {}
    local allOne = true
    for _, kind in ipairs(KIND_ORDER) do
        local n = t.need[kind] or 0
        if n > 1 then allOne = false end
    end
    for _, kind in ipairs(DRINK_ORDER) do
        local n = t.needDrinks[kind] or 0
        if n > 1 then allOne = false end
    end
    for _, kind in ipairs(KIND_ORDER) do
        local n = t.need[kind] or 0
        if n > 0 then
            if allOne then
                parts[#parts + 1] = SHORT_NAMES[kind]
            else
                parts[#parts + 1] = string.format("%s×%d", SHORT_NAMES[kind], n)
            end
        end
    end
    for _, kind in ipairs(DRINK_ORDER) do
        local n = t.needDrinks[kind] or 0
        if n > 0 then
            local nm = DRINK_DEFS[kind].short
            if allOne then
                parts[#parts + 1] = nm
            else
                parts[#parts + 1] = string.format("%s×%d", nm, n)
            end
        end
    end
    if allOne and #parts > 1 then
        return table.concat(parts, "、") .. "各1"
    end
    return table.concat(parts, "·")
end

---@return integer|nil
local function AcquirePool()
    for i = 1, CUSTOMER_POOL_SIZE do
        if not poolUsed_[i] then
            poolUsed_[i] = true
            return i
        end
    end
    return nil
end

---@param pool integer|nil
local function ReleasePool(pool)
    if pool ~= nil then
        poolUsed_[pool] = false
    end
end

--- 随机分配一个空座位：自然混合「前台吧台高脚凳（~50%，可直接递餐）」与「下方大厅圆桌（~50%，玩家亲手端送 / 未来员工传餐）」
---@return integer|nil
local function AcquireSeat()
    local stools = {} ---@type integer[]
    local tables = {} ---@type integer[]
    for i = 1, #SEATS do
        if not seatOwner_[i] then
            if SEATS[i].isTable then
                tables[#tables + 1] = i
            else
                stools[#stools + 1] = i
            end
        end
    end
    local pool
    if #stools > 0 and #tables > 0 then
        -- 统计当前活跃烧烤单中前台座与下方圆桌的数量，保持平衡且随机分布
        local barActive, tblActive = 0, 0
        for l = 1, 3 do
            local tk = laneTickets_[l]
            if tk ~= nil then
                if tk.seatIsTable then
                    tblActive = tblActive + 1
                else
                    barActive = barActive + 1
                end
            end
        end
        if barActive == 0 and tblActive > 0 then
            pool = stools
        elseif tblActive == 0 and barActive > 0 then
            pool = tables
        else
            pool = (math.random() < 0.50) and stools or tables
        end
    else
        pool = (#stools > 0) and stools or tables
    end
    if #pool == 0 then
        return nil
    end
    local pick = pool[math.random(1, #pool)]
    seatOwner_[pick] = true
    return pick
end

---@param t BBQTicket
local function ReleaseTicketSeat(t)
    if t.seat ~= nil then
        seatOwner_[t.seat] = nil
        t.seat = nil
    end
end

local function Say(text, duration, color)
    FrontBBQHUD.Toast(text, duration or 1.5, color)
end

-- ===== 音效 =====
---@type Sound|nil
local sizzleSound_
---@type SoundSource|nil
local sizzleSource_
---@type Sound|nil
local bellSound_
---@type SoundSource|nil
local bellSource_
local sizzleCooldown_ = 0.0

local function PlaySizzle(rate, gain)
    if sizzleSound_ == nil or sizzleSource_ == nil or sizzleCooldown_ > 0 then return end
    sizzleSource_:Play(sizzleSound_, sizzleSound_:GetFrequency() * (rate or 1.0), gain or 0.65)
    sizzleCooldown_ = 0.18
end

local function PlayBell()
    if bellSound_ == nil or bellSource_ == nil then return end
    -- Play 的第二个参数是采样率 Hz（0 表示使用音频自身采样率），不是倍速
    bellSource_:Play(bellSound_, 0, 0.95)
end

---@type Sound|nil
local pourSound_
---@type SoundSource|nil
local pourSource_
---@type Sound|nil
local clinkSound_
---@type SoundSource|nil
local clinkSource_
---@type Sound|nil
local spillSound_
---@type SoundSource|nil
local spillSource_

local function PlayPourStart()
    if pourSound_ == nil or pourSource_ == nil then return end
    pourSource_:Play(pourSound_, 0, 0.78)
end

local function PlayDrinkClink()
    if pourSource_ ~= nil then pourSource_:Stop() end
    if clinkSound_ == nil or clinkSource_ == nil then
        PlayBell()
        return
    end
    clinkSource_:Play(clinkSound_, 0, 0.9)
end

local function PlayDrinkSpill()
    if pourSource_ ~= nil then pourSource_:Stop() end
    if spillSound_ == nil or spillSource_ == nil then return end
    spillSource_:Play(spillSound_, 0, 0.85)
end

-- ===== 餐盘视觉同步 =====
---@param t BBQTicket
local function SyncTray(t)
    local lane = t.lane
    local trayNode = FrontBBQProps.GetTrayNode(lane)
    if trayNode == nil then return end
    if t.trayLoc == "none" or t.trayLoc == "staff" or ((not t.hasPlate) and t.doneCount <= 0 and t.drinkDone <= 0) then
        FrontBBQProps.SetTrayVisible(lane, false)
        return
    end
    FrontBBQProps.SetTrayVisible(lane, true)
    FrontBBQProps.SetTraySkewers(lane, t.doneKinds)
    FrontBBQProps.SetTrayDrinks(lane, t.drinkKinds)
    if t.trayLoc == "carried" then
        if cameraNode_ ~= nil then
            FrontBBQ._ext.delivery.UpdateHandPose(trayNode, cameraNode_, lastPx_, lastPz_, 0.0)
        end
    elseif t.trayLoc == "bay" and t.trayBay ~= nil then
        trayNode:SetParent(root_)
        trayNode.position = Vector3(BAY_X[t.trayBay], BAY_TOP + 0.004, BAY_Z)
        trayNode.rotation = Quaternion.IDENTITY
        trayNode.scale = Vector3(1.0, 1.0, 1.0)
    else
        trayNode:SetParent(root_)
        trayNode.position = Vector3(PASS_X[lane], PASS_Y, PASS_Z)
        trayNode.rotation = Quaternion.IDENTITY
        trayNode.scale = Vector3(1.0, 1.0, 1.0)
    end
end

---@param lane integer
local function HideLaneTray(lane)
    FrontBBQProps.SetTraySkewers(lane, {})
    FrontBBQProps.SetTrayDrinks(lane, {})
    FrontBBQProps.SetTrayVisible(lane, false)
    local node = FrontBBQProps.GetTrayNode(lane)
    if node ~= nil and root_ ~= nil then
        node:SetParent(root_)
    end
end

-- ===== 对局重置 =====
local function ResetSession()
    -- 先把上一班未结完的活跃订单 / 用餐中顾客占用的盘子安全回收，严格保证全店总盘数守恒！
    for lane = 1, 3 do
        local oldT = laneTickets_[lane]
        if oldT ~= nil then
            FrontBBQ._ext.recoverTicketPlate(oldT)
        end
    end
    for _, oldD in ipairs(diners_) do
        local _ = oldD
        if FrontBBQ._ext.onRecoverDirtyPlate ~= nil then
            if not FrontBBQ._ext.onRecoverDirtyPlate() then
                FrontBBQ._ext.plateStock.ReturnClean(1, "bbq_reset_diner")
            end
        else
            FrontBBQ._ext.plateStock.ReturnClean(1, "bbq_reset_diner")
        end
    end

    laneTickets_ = { nil, nil, nil }
    ticketById_ = {}
    slots_ = {}
    for i = 1, SLOT_COUNT do
        slots_[i] = MakeEmptySlot(i)
        FrontBBQProps.ShowSlotSkewer(i, nil)
    end
    hand_ = {}
    drinkStations_ = {}
    for i = 1, #DRINK_KINDS do
        drinkStations_[i] = { kind = DRINK_KINDS[i], state = "idle", ticketId = nil, t = 0.0, spillT = 0.0 }
        FrontBBQProps.SetDrinkGlow(i, 0.45, 0.36, 0.24, 0.16)
    end
    bayTray_ = { nil, nil, nil }
    carriedTicket_ = nil
    returning_ = {}
    diners_ = {}
    poolUsed_ = {}
    seatOwner_ = {}
    bellBounce_ = { 0.0, 0.0, 0.0 }
    for lane = 1, 3 do
        HideLaneTray(lane)
        FrontBBQProps.SetBayFlag(lane, nil, nil)
        FrontBBQProps.SetBellBounce(lane, 0.0)
        FrontBBQProps.SetBayGlow(lane, 0.45, 0.36, 0.24, 0.16)
    end
    for i = 1, DINER_TRAY_COUNT do
        FrontBBQProps.HideDinerTray(i)
    end
    for i = 1, CUSTOMER_POOL_SIZE do
        FrontBBQProps.SetCustomer(i, 1, 0, 0, 0, false, 0, 0)
    end
    served_ = 0
    coins_ = 0
    perfectTotal_ = 0
    normalTotal_ = 0
    burntTotal_ = 0
    perfectDrinks_ = 0
    normalDrinks_ = 0
    spilledDrinks_ = 0
    wrongCount_ = 0
    reputation_ = 3
    nextOrder_ = 1
    spawnTimer_ = 0.8
    FrontBBQ._ext.variantPos = 0
    FrontBBQ._ext.variantDeck = {}
    target_ = nil
    FrontBBQProps.SetSelector(0, 0, 0, 1, 1, false)
end

local function HideActionButton()
    if button_ ~= nil then
        button_:setEnabled(false)
        button_:setVisible(false)
    end
end

local function BeginShift()
    ResetSession()
    local quota = FrontBBQ._ext.resolveQuota()
    local targetRev = FrontBBQ._ext.calcTargetRev(quota)
    local nightNum = (FrontBBQ._ext.economy ~= nil and FrontBBQ._ext.economy.GetDay ~= nil)
        and FrontBBQ._ext.economy.GetDay() or 1
    FrontBBQ._ext.nightQuota = quota
    FrontBBQ._ext.nightTargetRev = targetRev
    FrontBBQ._ext.nightElapsed = 0.0
    FrontBBQ._ext.nightRemaining = FrontBBQ._ext.nightDuration
    FrontBBQ._ext.leftCount = 0
    FrontBBQ._ext.endReason = "completed"
    FrontBBQ._ext.nightRecorded = false
    FrontBBQ.TARGET_REVENUE = targetRev

    mode_ = "playing"
    shiftSuccess_ = true
    endTimer_ = 0.0
    FrontBBQProps.SetOpenRingVisible(false)
    FrontBBQHUD.HideSummary()
    FrontBBQHUD.SetStats(0, quota, 0, 3, targetRev, nightNum)
    FrontBBQHUD.SetNightTimer(true, nightNum, FrontBBQ._ext.nightRemaining, true, quota)
    Say(string.format("第 %d 晚开烤！今晚固定 %d 位顾客 · 限时 30 分钟", nightNum, quota), 2.8, C_AMBER)
    print(string.format("[FrontBBQ] 第 %d 晚开始营业：本晚固定客流 %d 位（装修扩容后）· 目标营业额 ¥%d · 30:00 倒计时启动",
        nightNum, quota, targetRev))
end

local function ReturnToIdle()
    ResetSession()
    local quota = FrontBBQ._ext.resolveQuota()
    local targetRev = FrontBBQ._ext.calcTargetRev(quota)
    FrontBBQ._ext.nightQuota = quota
    FrontBBQ._ext.nightTargetRev = targetRev
    FrontBBQ._ext.nightElapsed = 0.0
    FrontBBQ._ext.nightRemaining = FrontBBQ._ext.nightDuration
    FrontBBQ._ext.leftCount = 0
    FrontBBQ._ext.endReason = "completed"
    FrontBBQ._ext.nightRecorded = false
    FrontBBQ.TARGET_REVENUE = targetRev

    mode_ = "idle"
    shiftSuccess_ = true
    endTimer_ = 0.0
    FrontBBQHUD.HideSummary()
    FrontBBQHUD.SetGauge(false, "", "", "", 0, 0, 0, 1, false, false)
    FrontBBQHUD.SetTickets({})
    FrontBBQProps.SetOpenRingVisible(true)
    HideActionButton()
end

-- ===== 订单 / 顾客 =====
---@param t BBQTicket
local function FreeTicketCore(t)
    ReleaseTicketSeat(t)
    if laneTickets_[t.lane] == t then
        laneTickets_[t.lane] = nil
    end
    ticketById_[t.id] = nil
    for i = 1, #drinkStations_ do
        local st = drinkStations_[i]
        if st.state == "pouring" and st.ticketId == t.id then
            st.state = "idle"
            st.ticketId = nil
            st.t = 0.0
            st.spillT = 0.0
        end
    end
    for i = 1, SLOT_COUNT do
        local s = slots_[i]
        if s.state == "cooking" and s.ticketId == t.id then
            FrontBBQProps.ShowSlotSkewer(i, nil)
            slots_[i] = MakeEmptySlot(i)
        end
    end
    for i = #hand_, 1, -1 do
        if hand_[i].ticketId == t.id then
            table.remove(hand_, i)
        end
    end
    for bay = 1, 3 do
        if bayTray_[bay] == t.id then
            bayTray_[bay] = nil
        end
    end
    if carriedTicket_ == t.id then
        carriedTicket_ = nil
    end
    if laneTickets_[t.lane] == nil then
        HideLaneTray(t.lane)
        FrontBBQProps.SetBayFlag(t.lane, nil, nil)
        FrontBBQProps.SetBayGlow(t.lane, 0.45, 0.36, 0.24, 0.16)
    end
    t.trayLoc = "none"
    t.trayBay = nil
end

---@param orderId integer
---@return boolean
local function SpawnTicket(orderId)
    local lane = nil
    for l = 1, 3 do
        if laneTickets_[l] == nil then lane = l; break end
    end
    if lane == nil then return false end
    local def = FrontBBQ._ext.generateRandomOrder()
    local need, done, activeRaw = {}, {}, {}
    local total = 0
    for _, item in ipairs(def.items) do
        need[item.kind] = item.count
        done[item.kind] = 0
        activeRaw[item.kind] = 0
        total = total + item.count
    end
    local needDrinks, doneDrinks = {}, {}
    local drinkTotal = 0
    for _, item in ipairs(def.drinks or {}) do
        needDrinks[item.kind] = (needDrinks[item.kind] or 0) + item.count
        doneDrinks[item.kind] = 0
        drinkTotal = drinkTotal + item.count
    end
    local pool = AcquirePool()
    if pool == nil then return false end
    local seatIdx = AcquireSeat()
    local seat = seatIdx and SEATS[seatIdx] or nil
    local targetX, targetZ, via
    if seat ~= nil then
        targetX, targetZ = seat.x, seat.z
        if seat.isTable then
            -- 圆桌椅子从中央过道绕过去
            via = { { x = 0.60, z = seat.z, y = FLOOR_Y } }
        end
    else
        local spot = WAIT_SPOTS[lane]
        targetX, targetZ = spot.x, spot.z
    end
    -- 从店外经台阶、自动门走进来，到分配好的座位（吧凳优先，坐满去圆桌）
    local path = FrontBBQProps.BuildEntryPath(targetX, targetZ, via)
    local pathLen = PathLength(path)
    local start = path[1]
    local seatYaw = seat and seat.yaw or (math.pi * 0.5)
    local seatTop = seat and seat.seatTop or FLOOR_Y
    local seatIsTable = seat ~= nil and seat.isTable or false
    ---@type BBQTicket
    local t = {
        id = orderId, lane = lane, patienceMax = def.patience, patience = def.patience,
        need = need, done = done, activeRaw = activeRaw,
        needDrinks = needDrinks, doneDrinks = doneDrinks, drinkTotal = drinkTotal, drinkDone = 0,
        drinkKinds = {}, perfectDrinks = 0, normalDrinks = 0,
        total = total, doneCount = 0, doneKinds = {},
        perfectSkewers = 0, normalSkewers = 0, flips = 0, rawTaken = 0, hasPlate = false, complete = false,
        trayLoc = "none", trayBay = nil, heat = 0.0, cold = false, warnedHeat = false, tipsOk = true,
        called = false, confused = false, pendingBay = false, custState = "toWait",
        seat = seatIdx, seatX = targetX, seatZ = targetZ, seatYaw = seatYaw, seatTop = seatTop,
        seatIsTable = seatIsTable, sitAmt = 0.0, standT = 0.0,
        cx = start.x, cz = start.z, cy = start.y, sx = start.x, sz = start.z, tx = targetX, tz = targetZ,
        ct = 0.0, cdur = Clamp(pathLen / CUSTOMER_WALK_SPEED, 1.0, 40.0),
        moveX = 0.0, moveZ = 0.0, path = path, pathLen = pathLen,
        pool = pool, gender = FrontBBQ._ext.nextVariant(),
        yaw = math.pi * 0.5, pickupT = 0.0, walkPhase = 0.0, walkAmt = 0.0,
    }
    laneTickets_[lane] = t
    ticketById_[orderId] = t
    FrontBBQProps.SetBayFlag(lane, lane, orderId)
    FrontBBQProps.SetBayGlow(lane, LANE_RGB[lane][1] * 0.6, LANE_RGB[lane][2] * 0.6, LANE_RGB[lane][3] * 0.6, 0.32)
    HideLaneTray(lane)
    spawnTimer_ = 4.0
    Say(string.format("新单：%02d 号 · %s 口 · %s", orderId, LANE_LETTERS[lane], ItemsSummary(t)), 2.0, C_LANE_UI[lane])
    return true
end

---@param t BBQTicket
---@return integer
local function TicketPerfectBilling(t)
    if t.cold then return 0 end
    return t.perfectSkewers
end

---@param t BBQTicket
---@return integer
local function TicketPerfectDrinkBilling(t)
    if t.cold then return 0 end
    return t.perfectDrinks
end

---@param t BBQTicket
---@return integer
local function TicketBasePrice(t)
    local base = 0
    for _, kind in ipairs(KIND_ORDER) do
        base = base + (t.need[kind] or 0) * KINDS[kind].price
    end
    for _, kind in ipairs(DRINK_ORDER) do
        base = base + (t.needDrinks[kind] or 0) * DRINK_DEFS[kind].price
    end
    return base
end

---@param t BBQTicket
---@return integer
local function TicketTips(t)
    if not t.tipsOk or t.cold then return 0 end
    local tips = (t.perfectSkewers + t.perfectDrinks) * 2
    if t.patience / t.patienceMax > 0.5 then
        tips = tips + 2
    end
    return tips
end

--- 齐单判定：必须按顾客点单逐项核对，每种烤串与每种酒水全部做齐才算齐单
---@param t BBQTicket
---@param announce boolean
local function RefreshComplete(t, announce)
    if t.complete then return end
    if t.doneCount < t.total or t.drinkDone < t.drinkTotal then
        return
    end
    for kind, need in pairs(t.need) do
        if (t.done[kind] or 0) < need then
            return
        end
    end
    for kind, need in pairs(t.needDrinks) do
        if (t.doneDrinks[kind] or 0) < need then
            return
        end
    end
    t.complete = true
    -- 齐单立即通知员工传餐系统（前台吧台座 + 下方圆桌均支持由传菜员自动出餐！）
    FrontBBQ._ext.delivery.NotifyOrderReady(t)
    if announce then
        if FrontBBQ._ext.staffState.HasWorkingRole("runner") then
            local fullLbl = FrontBBQ._ext.delivery.SeatLabels(t.seatIsTable, t.seatX, t.seatZ, t.seat)
            Say(string.format("%02d 号齐了！传菜员马上出餐 → %s", t.id, fullLbl), 2.1, { 184, 246, 206, 255 })
        elseif t.seatIsTable then
            local fullLbl = FrontBBQ._ext.delivery.SeatLabels(true, t.seatX, t.seatZ, t.seat)
            Say(string.format("%02d 号齐了！端盘送到 %s", t.id, fullLbl), 2.2, { 255, 226, 158, 255 })
        else
            Say(string.format("%02d 号齐了！端盘直接递给前台顾客", t.id), 2.0, { 255, 226, 158, 255 })
        end
    end
end

---@param t BBQTicket
local function BeginToBay(t)
    local sx, sz = t.cx, t.cz
    local tx, tz = BAY_X[t.lane], BAY_STAND_Z
    local wasTable = t.seatIsTable
    -- 座位继续保留：顾客取完餐还要端回自己的座位吃
    local path = FrontBBQProps.BuildSeatToBayPath(sx, sz, tx, tz, wasTable)
    local pathLen = PathLength(path)
    t.custState = "toBay"
    t.sx, t.sz = sx, sz
    t.tx, t.tz = tx, tz
    t.ct = 0.0
    t.cdur = Clamp(pathLen / 0.95, 1.0, 6.0)
    t.path = path
    t.pathLen = pathLen
    t.moveX, t.moveZ = tx - sx, tz - sz
    t.cy = FLOOR_Y
    t.pickupT = 0.0
end

---@param t BBQTicket
local function SendToBay(t)
    if t.custState == "toBay" or t.custState == "standup" then return end
    -- 还在从店外走进来的顾客：先走到座位，再起身去取餐口，避免穿墙/穿门
    if t.custState == "toWait" then
        t.pendingBay = true
        return
    end
    -- 坐着的顾客先站起来，再走向取餐口
    if t.custState == "seated" then
        t.custState = "standup"
        t.standT = 0.28
        t.pickupT = 0.0
        return
    end
    BeginToBay(t)
end

---@param t BBQTicket
---@param bubble string
local function StartReturning(t, bubble)
    local pool = t.pool
    t.pool = 0
    ReleaseTicketSeat(t)
    -- 从当前位置走回店外（经中央过道 → 自动门 → 台阶 → 人行道）
    local path = FrontBBQProps.BuildExitPath(t.cx, t.cz, t.cy)
    local pathLen = PathLength(path)
    local dur = Clamp(pathLen / CUSTOMER_EXIT_SPEED, 0.8, 40.0)
    ---@type BBQReturning
    local r = {
        pool = pool, gender = t.gender, lane = t.lane,
        x = t.cx, z = t.cz, y = t.cy,
        path = path, pathLen = pathLen, moveX = 0.0, moveZ = 0.0,
        t = 0.0, dur = dur, yaw = t.yaw, bubble = bubble, bubbleT = math.min(dur, 3.0),
        walkPhase = 0.0, walkAmt = 0.0,
        sitAmt = t.sitAmt or 0.0, seatTop = t.seatTop or FLOOR_Y,
    }
    returning_[#returning_ + 1] = r
end

--- 顾客端在手里的餐盘位置（身前双手处，随朝向偏移）
---@param x number
---@param z number
---@param y number 脚下地面高度
---@param yaw number
---@return number
---@return number
---@return number
local function HandTrayPos(x, z, y, yaw)
    local fx, fz = math.cos(yaw), -math.sin(yaw)
    return x + fx * 0.30, y + 0.92, z + fz * 0.30
end

--- 顾客取完餐：双手端着餐盘回自己的座位，放桌上慢慢吃；吃完端起空盘送到回收台再走
---@param t BBQTicket
local function StartDiner(t)
    if t.seat == nil then
        FrontBBQ._ext.recoverTicketPlate(t)
        StartReturning(t, "谢谢！")
        return
    end
    -- 座位与餐盘所有权转交给 diner（t.seat / t.hasPlate 置空，FreeTicketCore 不再释放）
    local seatIdx = t.seat
    t.seat = nil
    t.hasPlate = false
    local kinds = {}
    for i = 1, #t.doneKinds do
        kinds[i] = t.doneKinds[i]
    end
    local drinks = {}
    for i = 1, #t.drinkKinds do
        drinks[i] = t.drinkKinds[i]
    end
    -- 从取餐口回座位：反向使用 座位→取餐口 路线
    local seatPath = FrontBBQProps.BuildSeatToBayPath(t.seatX, t.seatZ, t.cx, t.cz, t.seatIsTable)
    local path = {} ---@type CustomerWaypoint[]
    for i = #seatPath, 1, -1 do
        local p = seatPath[i]
        path[#path + 1] = { x = p.x, z = p.z, y = p.y }
    end
    local pathLen = PathLength(path)
    local dur = Clamp(pathLen / 1.15, 1.0, 8.0)
    local trayIndex = FrontBBQ._ext.acquireDinerTrayIndex(diners_)
    ---@type BBQDiner
    local d = {
        id = t.id, pool = t.pool, gender = t.gender, lane = t.lane, seat = seatIdx,
        seatX = t.seatX, seatZ = t.seatZ, seatYaw = t.seatYaw, seatTop = t.seatTop,
        seatIsTable = t.seatIsTable,
        trayIndex = trayIndex, trayKinds = kinds, trayDrinks = drinks,
        state = "toSeat", standT = 0.0,
        x = t.cx, z = t.cz, y = FLOOR_Y,
        path = path, pathLen = pathLen, moveX = 0.0, moveZ = 0.0,
        t = 0.0, dur = dur, yaw = t.yaw,
        walkPhase = 0.0, walkAmt = 0.0, sitAmt = 0.0, eatT = 0.0,
    }
    diners_[#diners_ + 1] = d
    -- 取到餐的瞬间就双手端起餐盘（串 + 酒都在盘上）
    local hx, hy, hz = HandTrayPos(d.x, d.z, d.y, d.yaw)
    FrontBBQProps.PlaceDinerTray(d.trayIndex, hx, hy, hz, d.trayKinds, d.trayDrinks, d.yaw)
end

--- 前台直递 / 下方圆桌亲手端送 / 员工传餐：直接把餐盘摆到顾客面前的吧台或圆桌上，顾客坐着立刻开吃！
---@param t BBQTicket
function FrontBBQ._ext.startDirectDiner(t)
    if t.seat == nil then
        FrontBBQ._ext.recoverTicketPlate(t)
        StartReturning(t, "谢谢！")
        return
    end
    local seatIdx = t.seat
    t.seat = nil
    t.hasPlate = false
    local kinds = {}
    for i = 1, #t.doneKinds do
        kinds[i] = t.doneKinds[i]
    end
    local drinks = {}
    for i = 1, #t.drinkKinds do
        drinks[i] = t.drinkKinds[i]
    end
    local trayIndex = FrontBBQ._ext.acquireDinerTrayIndex(diners_)
    local alreadySeated = (t.custState == "seated" or t.custState == "waiting")
    local dState = alreadySeated and "eating" or "toSeat"
    local walkPath = { { x = t.cx, z = t.cz, y = t.cy }, { x = t.seatX, z = t.seatZ, y = FLOOR_Y } }
    local walkLen = PathLength(walkPath)
    if not alreadySeated and t.path ~= nil then
        walkPath = t.path
        walkLen = t.pathLen
    end
    ---@type BBQDiner
    local d = {
        id = t.id, pool = t.pool, gender = t.gender, lane = t.lane, seat = seatIdx,
        seatX = t.seatX, seatZ = t.seatZ, seatYaw = t.seatYaw, seatTop = t.seatTop,
        seatIsTable = t.seatIsTable,
        trayIndex = trayIndex, trayKinds = kinds, trayDrinks = drinks,
        state = dState, standT = 0.0,
        x = alreadySeated and t.seatX or t.cx,
        z = alreadySeated and t.seatZ or t.cz,
        y = alreadySeated and FLOOR_Y or t.cy,
        path = walkPath, pathLen = walkLen, moveX = 0.0, moveZ = 0.0,
        t = alreadySeated and 0.0 or t.ct,
        dur = alreadySeated and 1.0 or math.max(0.5, t.cdur),
        yaw = alreadySeated and t.seatYaw or t.yaw,
        walkPhase = t.walkPhase or 0.0, walkAmt = alreadySeated and 0.0 or t.walkAmt,
        sitAmt = alreadySeated and 1.0 or t.sitAmt,
        eatT = DINER_EAT_TIME,
        trayOnTable = true,
    }
    diners_[#diners_ + 1] = d
    -- 直接把 3D 烤串 + 酒水餐盘稳稳摆到顾客面前的吧台或圆桌上（圆桌按切向对齐零穿模）
    local dist = d.seatIsTable and 0.64 or 0.85
    local fx = math.cos(d.seatYaw)
    local fz = -math.sin(d.seatYaw)
    local py = d.seatIsTable and (FLOOR_Y + 0.784) or (FrontBBQProps.BAR_TOP + 0.004)
    local tx, tz = d.seatX + fx * dist, d.seatZ + fz * dist
    FrontBBQProps.PlaceDinerTray(d.trayIndex, tx, py, tz, d.trayKinds, d.trayDrinks,
        d.seatIsTable and d.seatYaw or 0.0)
end

--- 完成前台直递 / 亲手端送下方圆桌 / 员工传餐结账
---@param t BBQTicket
---@param byStaff? boolean 是否由员工传餐完成
function FrontBBQ._ext.completeDirectDelivery(t, byStaff)
    local base = TicketBasePrice(t)
    local tableTip = t.seatIsTable and FrontBBQ._ext.delivery.TABLE_DELIVER_TIP or 0
    local tips = TicketTips(t) + tableTip
    local perfectBill = TicketPerfectBilling(t)
    local normalBill = t.total - perfectBill
    local perfectDrinkBill = TicketPerfectDrinkBilling(t)
    local normalDrinkBill = t.drinkTotal - perfectDrinkBill
    coins_ = coins_ + base + tips
    if FrontBBQ._ext.economy ~= nil then
        FrontBBQ._ext.economy.AddCoins(base + tips, true)
    end
    perfectTotal_ = perfectTotal_ + perfectBill
    normalTotal_ = normalTotal_ + normalBill
    perfectDrinks_ = perfectDrinks_ + perfectDrinkBill
    normalDrinks_ = normalDrinks_ + normalDrinkBill
    served_ = served_ + 1

    local fullLbl = FrontBBQ._ext.delivery.SeatLabels(t.seatIsTable, t.seatX, t.seatZ, t.seat)
    local wasTable = t.seatIsTable
    local tid = t.id
    local lane = t.lane
    if carriedTicket_ == tid then
        carriedTicket_ = nil
    end
    if t.trayBay ~= nil and bayTray_[t.trayBay] == tid then
        bayTray_[t.trayBay] = nil
    end
    FrontBBQ._ext.startDirectDiner(t)
    FreeTicketCore(t)
    PlayBell()

    local tipText = tips > 0 and string.format("（含小费 ¥%d）", tips) or ""
    if byStaff then
        Say(string.format("员工已送达 %02d 号（%s）！+¥%d%s", tid, fullLbl, base + tips, tipText), 2.1, C_CREAM)
    elseif wasTable then
        Say(string.format("已端给 %02d 号（%s）！+¥%d%s", tid, fullLbl, base + tips, tipText), 2.1, C_CREAM)
    else
        Say(string.format("已递给 %02d 号（%s）！+¥%d%s", tid, fullLbl, base + tips, tipText), 2.0, C_CREAM)
    end
    local quota = FrontBBQ._ext.nightQuota or TARGET_SERVED
    print(string.format("[FrontBBQ] %s送达 %02d 号（%s，%s口）：基础 %d 小费 %d，累计 %d/%d，营业额 %d",
        byStaff and "员工" or (wasTable and "亲手端桌" or "前台直递"),
        tid, fullLbl, LANE_LETTERS[lane], base, tips, served_, quota, coins_))
    if (served_ + FrontBBQ._ext.leftCount) >= quota and mode_ == "playing" then
        FrontBBQ._ext.endReason = "completed"
        shiftSuccess_ = true
        mode_ = "ending"
        endTimer_ = GAME_OVER_DELAY
    end
end

---@param t BBQTicket
local function CompletePickup(t)
    local base = TicketBasePrice(t)
    local tips = TicketTips(t)
    local perfectBill = TicketPerfectBilling(t)
    local normalBill = t.total - perfectBill
    local perfectDrinkBill = TicketPerfectDrinkBilling(t)
    local normalDrinkBill = t.drinkTotal - perfectDrinkBill
    coins_ = coins_ + base + tips
    if FrontBBQ._ext.economy ~= nil then
        FrontBBQ._ext.economy.AddCoins(base + tips, true)
    end
    perfectTotal_ = perfectTotal_ + perfectBill
    normalTotal_ = normalTotal_ + normalBill
    perfectDrinks_ = perfectDrinks_ + perfectDrinkBill
    normalDrinks_ = normalDrinks_ + normalDrinkBill
    served_ = served_ + 1

    local bay = t.trayBay or t.lane
    bayTray_[bay] = nil
    StartDiner(t)
    local lane = t.lane
    FreeTicketCore(t)
    FrontBBQProps.SetBayGlow(bay, 0.45, 0.36, 0.24, 0.16)
    local tipText = tips > 0 and string.format("（含小费 ¥%d）", tips) or ""
    Say(string.format("%02d 号取餐！+¥%d%s", t.id, base + tips, tipText), 2.0, C_CREAM)
    local quota = FrontBBQ._ext.nightQuota or TARGET_SERVED
    print(string.format("[FrontBBQ] 完成 %02d 号（%s口）：基础 %d 小费 %d，累计 %d/%d，营业额 %d",
        t.id, LANE_LETTERS[lane], base, tips, served_, quota, coins_))
    if (served_ + FrontBBQ._ext.leftCount) >= quota and mode_ == "playing" then
        FrontBBQ._ext.endReason = "completed"
        shiftSuccess_ = true
        mode_ = "ending"
        endTimer_ = GAME_OVER_DELAY
    end
end

---@param t BBQTicket
local function LeaveAngry(t)
    reputation_ = math.max(0, reputation_ - 1)
    FrontBBQ._ext.leftCount = (FrontBBQ._ext.leftCount or 0) + 1
    Say(string.format("%02d 号等不及走了… 口碑 -1", t.id), 2.4, { 255, 128, 104, 255 })
    StartReturning(t, "算了，不吃了！")
    FrontBBQ._ext.recoverTicketPlate(t)
    FreeTicketCore(t)
    print(string.format("[FrontBBQ] %02d 号顾客离开，剩余口碑 %d", t.id, reputation_))
    if reputation_ <= 0 and mode_ == "playing" then
        FrontBBQ._ext.endReason = "reputation"
        shiftSuccess_ = false
        mode_ = "ending"
        endTimer_ = GAME_OVER_DELAY
    elseif (served_ + FrontBBQ._ext.leftCount) >= (FrontBBQ._ext.nightQuota or TARGET_SERVED) and mode_ == "playing" then
        FrontBBQ._ext.endReason = "completed"
        shiftSuccess_ = (served_ > 0)
        mode_ = "ending"
        endTimer_ = GAME_OVER_DELAY
    end
end

-- ===== 炉位操作 =====
---@param slotIndex integer
---@param item BBQHandItem
local function PlaceOnSlot(slotIndex, item)
    local slot = slots_[slotIndex]
    slot.state = "cooking"
    slot.lane = item.lane
    slot.ticketId = item.ticketId
    slot.kind = item.kind
    slot.count = item.count or 1
    slot.stage = 1
    slot.t = 0.0
    slot.perfectFlip = false
    slot.anim = nil
    slot.animT = 0.0
    slot.burnT = 0.0
    FrontBBQProps.ShowSlotSkewer(slotIndex, item.kind, slot.count)
    FrontBBQProps.SetSlotTint(slotIndex, item.kind, Color(1.0, 1.0, 1.0, 1.0), 0.62, Color(0.05, 0.02, 0.01, 1.0), 0.0)
end

--- 把手里所有生串一次性上炉：从目标炉位向两侧找最近空位
---@param targetSlot integer
local function PlaceHandOnGrill(targetSlot)
    if #hand_ == 0 then return end
    local empties = {} ---@type integer[]
    for i = 1, SLOT_COUNT do
        if slots_[i].state == "empty" then
            empties[#empties + 1] = i
        end
    end
    table.sort(empties, function(a, b)
        local da, db = math.abs(a - targetSlot), math.abs(b - targetSlot)
        if da ~= db then return da < db end
        return a < b
    end)
    local placed, placedSkewers = 0, 0
    while #hand_ > 0 and placed < #empties do
        local item = table.remove(hand_, 1)
        local slotIndex = empties[placed + 1]
        PlaceOnSlot(slotIndex, item)
        placed = placed + 1
        placedSkewers = placedSkewers + (item.count or 1)
    end
    local remain = HandSkewerCount()
    if placed == 0 then
        Say("炉位不够，先起串", 1.1, C_MUTED)
    elseif remain > 0 then
        Say(string.format("上炉 ×%d，炉位不够还剩 %d 支", placedSkewers, remain), 1.2, C_MUTED)
    else
        Say(string.format("上炉 ×%d", placedSkewers), 0.8, C_CREAM)
    end
end

---@param slotIndex integer
---@param perfect boolean
local function DoFlipSlot(slotIndex, perfect)
    local slot = slots_[slotIndex]
    if slot.state ~= "cooking" or slot.stage ~= 1 then return end
    local t = slot.ticketId and ticketById_[slot.ticketId] or nil
    slot.stage = 2
    slot.t = 0.0
    slot.perfectFlip = perfect
    slot.anim = "flip"
    slot.animT = 0.0
    if t ~= nil then t.flips = t.flips + (slot.count or 1) end
end

--- 一次翻面：把同一单所有第一面的串一起翻掉，各自按自己的火候判完美
---@param targetSlot integer
local function FlipBatch(targetSlot)
    local slot0 = slots_[targetSlot]
    local tid = slot0.ticketId
    if tid == nil then return end
    local count, perfectCount = 0, 0
    for i = 1, SLOT_COUNT do
        local s = slots_[i]
        if s.state == "cooking" and s.ticketId == tid and s.stage == 1 then
            local kd = KINDS[s.kind]
            local perfect = s.t >= kd.f0 * kd.t1 and s.t <= kd.f1 * kd.t1
            local n = s.count or 1
            DoFlipSlot(i, perfect)
            count = count + n
            if perfect then perfectCount = perfectCount + n end
        end
    end
    if count == 0 then return end
    PlaySizzle(1.0 + (perfectCount == count and 0.08 or -0.05), 0.75)
    if perfectCount == count then
        Say(count > 1 and string.format("完美翻面 ×%d！", count) or "完美翻面！", 0.9, { 150, 230, 156, 255 })
        FrontBBQHUD.FlashGauge(1.0)
    elseif perfectCount > 0 then
        Say(string.format("翻面 ×%d（完美 ×%d）", count, perfectCount), 0.9, C_MUTED)
    else
        Say(string.format("翻面 ×%d，火候偏了", count), 0.9, C_MUTED)
    end
end

---@param slotIndex integer
---@param perfect boolean
local function DoPullSlot(slotIndex, perfect)
    local slot = slots_[slotIndex]
    if slot.state ~= "cooking" or slot.stage ~= 2 then return end
    local t = slot.ticketId and ticketById_[slot.ticketId] or nil
    local n = slot.count or 1
    if t ~= nil then
        t.done[slot.kind] = (t.done[slot.kind] or 0) + n
        t.doneCount = t.doneCount + n
        t.activeRaw[slot.kind] = math.max(0, (t.activeRaw[slot.kind] or 0) - n)
        for _ = 1, n do
            t.doneKinds[#t.doneKinds + 1] = slot.kind
        end
        if perfect then t.perfectSkewers = t.perfectSkewers + n else t.normalSkewers = t.normalSkewers + n end
        if t.trayLoc == "none" then t.trayLoc = "pass" end
    end
    FrontBBQProps.ShowSlotSkewer(slotIndex, nil)
    slots_[slotIndex] = MakeEmptySlot(slotIndex)
end

--- 一次起串：把同一单所有第二面的串一起起掉，各自按自己的火候判完美
---@param targetSlot integer
local function PullBatch(targetSlot)
    local slot0 = slots_[targetSlot]
    local tid = slot0.ticketId
    if tid == nil then return end
    local t = ticketById_[tid]
    local count, perfectCount = 0, 0
    for i = 1, SLOT_COUNT do
        local s = slots_[i]
        if s.state == "cooking" and s.ticketId == tid and s.stage == 2 then
            local kd = KINDS[s.kind]
            local perfect = s.perfectFlip and s.t >= kd.p0 * kd.t2 and s.t <= kd.p1 * kd.t2
            local n = s.count or 1
            if perfect then perfectCount = perfectCount + n end
            DoPullSlot(i, perfect)
            count = count + n
        end
    end
    if count == 0 then return end
    PlaySizzle(1.15, 0.7)
    if t ~= nil then
        SyncTray(t)
        RefreshComplete(t, true)
        if not t.complete then
            if perfectCount == count then
                Say(count > 1 and string.format("完美起串 ×%d！", count) or "完美起串！", 0.8, { 255, 226, 158, 255 })
            else
                Say(string.format("起串 ×%d", count), 0.6, C_MUTED)
            end
        end
    end
end

---@param slotIndex integer
local function DoBurn(slotIndex)
    local slot = slots_[slotIndex]
    if slot.state ~= "cooking" then return end
    local t = slot.ticketId and ticketById_[slot.ticketId] or nil
    local n = slot.count or 1
    if t ~= nil then
        t.activeRaw[slot.kind] = math.max(0, (t.activeRaw[slot.kind] or 0) - n)
    end
    local kindDef = KINDS[slot.kind]
    burntTotal_ = burntTotal_ + n
    Say(string.format("%s烤焦了 ×%d！损耗 -¥%d", kindDef.name, n, n * 2), 1.6, { 255, 122, 96, 255 })
    PlaySizzle(0.72, 0.8)
    slot.state = "burnt"
    slot.burnT = BURN_TIME
    slot.anim = nil
    FrontBBQProps.SetSlotTint(slotIndex, slot.kind, Color(0.22, 0.18, 0.15, 1.0), 0.95, Color(0.0, 0.0, 0.0, 1.0), 1.0)
end

-- ===== 生串盒 / 餐盘 / 取餐口 =====
--- 一次取串：把这单还没取的生串全部拿进手里
---@param lane integer
local function TakeRaw(lane)
    local t = laneTickets_[lane]
    if t == nil then return end
    local takeList = {} ---@type { kind: string, count: integer }[]
    local totalAdd = 0
    for _, kind in ipairs(KIND_ORDER) do
        local need = t.need[kind] or 0
        local used = (t.done[kind] or 0) + (t.activeRaw[kind] or 0)
        local left = math.max(0, need - used)
        if left > 0 then
            takeList[#takeList + 1] = { kind = kind, count = left }
            totalAdd = totalAdd + left
        end
    end
    if totalAdd == 0 then
        Say("这单的生串都拿完了", 1.1, C_MUTED)
        return
    end
    if HandSkewerCount() + totalAdd > HAND_MAX then
        Say("手里拿不下了，先上炉", 1.1, C_MUTED)
        return
    end
    -- 有限餐盘校验：尚未领盘且干净盘已用完时，禁止开烤并提示去后厨洗碗！
    if (not t.hasPlate) and (not FrontBBQ._ext.plateStock.HasClean()) then
        Say(FrontBBQ._ext.formatNoPlateMsg(), 2.8, C_RED)
        return
    end
    -- 食材库存校验与实时扣减（与采购系统闭环联动）
    local econ = FrontBBQ._ext.economy
    if econ ~= nil then
        local lacks = {} ---@type string[]
        for _, entry in ipairs(takeList) do
            local have = econ.GetStock(entry.kind)
            if have < entry.count then
                lacks[#lacks + 1] = string.format("%s(剩%d需%d)",
                    SHORT_NAMES[entry.kind], have, entry.count)
            end
        end
        if #lacks > 0 then
            Say("食材不足：" .. table.concat(lacks, "、") .. " · 请点下方【食材采购】补货！", 2.6, { 255, 118, 96, 255 })
            if FrontBBQ._ext.onNeedRestock ~= nil then
                FrontBBQ._ext.onNeedRestock("bbq")
            end
            return
        end
        for _, entry in ipairs(takeList) do
            econ.Consume(entry.kind, entry.count)
        end
    end
    -- 首次领用并锁定 1 只干净餐盘放到装盘位，烤熟后绝不会因无盘卡死烤焦！
    if not t.hasPlate then
        if FrontBBQ._ext.ensureTicketPlate(t) then
            SyncTray(t)
        end
    end
    local parts = {}
    local lowParts = {} ---@type string[]
    for _, entry in ipairs(takeList) do
        -- 同种串合成一批放进手里，上炉时整批占一个炉位一起烤
        hand_[#hand_ + 1] = { ticketId = t.id, lane = lane, kind = entry.kind, count = entry.count }
        t.activeRaw[entry.kind] = (t.activeRaw[entry.kind] or 0) + entry.count
        t.rawTaken = t.rawTaken + entry.count
        parts[#parts + 1] = string.format("%s×%d", SHORT_NAMES[entry.kind], entry.count)
        if econ ~= nil and econ.GetStock(entry.kind) <= 3 then
            lowParts[#lowParts + 1] = string.format("%s剩%d", SHORT_NAMES[entry.kind], econ.GetStock(entry.kind))
        end
    end
    if #lowParts > 0 then
        Say(string.format("取串：%s（注意补货：%s）", table.concat(parts, "、"), table.concat(lowParts, "、")),
            1.8, C_AMBER)
    else
        Say(string.format("取串：%02d 号 · %s", t.id, table.concat(parts, "、")), 1.1, C_LANE_UI[lane])
    end
end

---@param lane integer
local function CarryTray(lane)
    local t = laneTickets_[lane]
    if t == nil or not t.complete or t.trayLoc ~= "pass" then
        Say("这单还没齐", 1.1, C_MUTED)
        return
    end
    if carriedTicket_ ~= nil then
        Say("手里已经端着餐盘了", 1.1, C_MUTED)
        return
    end
    -- 若玩家刚收完桌面脏盘跑回吧台端烤串，自动帮玩家将手里脏盘暂放门口回收台腾出双手，绝不卡死也不穿模！
    local stashPrefix = ""
    if FrontBBQ._ext.onStashDirtyCarry ~= nil then
        local moved, dest = FrontBBQ._ext.onStashDirtyCarry()
        if moved > 0 then
            stashPrefix = string.format("脏盘已放%s · ", dest ~= "" and dest or "回收台")
        end
    end
    t.trayLoc = "carried"
    carriedTicket_ = t.id
    SyncTray(t)
    if t.seatIsTable then
        local fullLbl = FrontBBQ._ext.delivery.SeatLabels(true, t.seatX, t.seatZ, t.seat)
        Say(string.format("%s端盘：%02d 号 → 走出吧台送到 %s", stashPrefix, t.id, fullLbl), 2.0, C_CREAM)
    else
        Say(string.format("%s端盘：%02d 号 → 走到前台直接递给顾客", stashPrefix, t.id), 1.8, C_CREAM)
    end
end

--- 手里端着烧烤盘时允许暂时放回装盘位，腾出手去翻炉子上的串
function FrontBBQ._ext.putBackCarriedTray()
    if carriedTicket_ == nil then return end
    local t = ticketById_[carriedTicket_]
    carriedTicket_ = nil
    if t == nil then return end
    t.trayLoc = "pass"
    SyncTray(t)
    Say(string.format("已将 %02d 号暂放回装盘位", t.id), 1.2, C_MUTED)
end

---@param bay integer
local function PlaceBay(bay)
    if carriedTicket_ == nil then return end
    local t = ticketById_[carriedTicket_]
    if t == nil then carriedTicket_ = nil; return end
    if bayTray_[bay] ~= nil then
        Say(string.format("%s 口已经有餐盘了", LANE_LETTERS[bay]), 1.2, C_MUTED)
        return
    end
    local correct = (t.lane == bay)
    carriedTicket_ = nil
    bayTray_[bay] = t.id
    t.trayBay = bay
    t.trayLoc = "bay"
    t.heat = 0.0
    t.cold = false
    t.warnedHeat = false
    SyncTray(t)
    if correct then
        Say(string.format("已放入 %s 口，记得按铃叫号", LANE_LETTERS[bay]), 1.6, { 150, 230, 156, 255 })
    else
        t.tipsOk = false
        t.confused = true
        wrongCount_ = wrongCount_ + 1
        FrontBBQProps.SetBayGlow(bay, 0.95, 0.25, 0.18, 1.0)
        Say(string.format("放错了！%02d 号应在 %s 口，顾客正走过来…", t.id, LANE_LETTERS[t.lane]), 2.4, { 255, 120, 96, 255 })
        SendToBay(t)
    end
end

---@param bay integer
local function RingBell(bay)
    local tid = bayTray_[bay]
    if tid == nil then return end
    local t = ticketById_[tid]
    if t == nil then return end
    if t.lane ~= bay then
        Say("这不是它的取餐口，先取回餐盘", 1.4, { 255, 120, 96, 255 })
        return
    end
    if t.called or t.confused then
        Say("顾客已经在过来了", 1.0, C_MUTED)
        return
    end
    t.called = true
    bellBounce_[bay] = 0.001
    SendToBay(t)
    Say(string.format("叮铃！请 %02d 号到 %s 口取餐", t.id, LANE_LETTERS[bay]), 2.0, { 255, 226, 158, 255 })
    PlayBell()
    print(string.format("[FrontBBQ] 按铃 %02d 号 → %s 口", t.id, LANE_LETTERS[bay]))
end

---@param bay integer
local function RetrieveTray(bay)
    local tid = bayTray_[bay]
    if tid == nil or carriedTicket_ ~= nil then return end
    local t = ticketById_[tid]
    if t == nil then bayTray_[bay] = nil; return end
    bayTray_[bay] = nil
    t.trayBay = nil
    t.trayLoc = "carried"
    carriedTicket_ = tid
    SyncTray(t)
    Say(string.format("取回 %02d 号餐盘，请放到 %s 口", t.id, LANE_LETTERS[t.lane]), 1.8, C_CREAM)
end

-- ===== 酒水台操作 =====
--- 该酒水位当前应接的单：还没倒够这种酒的活跃订单里最早出票的那张
---@param stationIndex integer
---@return BBQTicket|nil
local function PeekDrinkTicket(stationIndex)
    local station = drinkStations_[stationIndex]
    if station == nil then return nil end
    local kind = station.kind
    local pouringTicket = nil
    for i = 1, #drinkStations_ do
        local s = drinkStations_[i]
        if s.state == "pouring" and s.kind == kind then
            pouringTicket = s.ticketId
        end
    end
    ---@type BBQTicket|nil
    local best = nil
    for l = 1, 3 do
        local t = laneTickets_[l]
        if t ~= nil and t.id ~= pouringTicket then
            local need = t.needDrinks[kind] or 0
            local done = t.doneDrinks[kind] or 0
            if done < need and (best == nil or t.id < best.id) then
                best = t
            end
        end
    end
    return best
end

---@param stationIndex integer
---@param perfect boolean
local function FinishPour(stationIndex, perfect)
    local station = drinkStations_[stationIndex]
    if station == nil or station.state ~= "pouring" then return end
    local kind = station.kind
    local t = station.ticketId and ticketById_[station.ticketId] or nil
    station.state = "idle"
    station.ticketId = nil
    station.t = 0.0
    if t == nil then return end
    t.doneDrinks[kind] = (t.doneDrinks[kind] or 0) + 1
    t.drinkDone = t.drinkDone + 1
    t.drinkKinds[#t.drinkKinds + 1] = kind
    if perfect then
        t.perfectDrinks = t.perfectDrinks + 1
    else
        t.normalDrinks = t.normalDrinks + 1
    end
    if t.trayLoc == "none" then t.trayLoc = "pass" end
    SyncTray(t)
    RefreshComplete(t, true)
    if not t.complete then
        if perfect then
            Say(string.format("完美出酒：%02d 号 %s！", t.id, DRINK_DEFS[kind].name), 1.2, { 150, 230, 156, 255 })
            FrontBBQHUD.FlashGauge(1.0)
        else
            Say(string.format("出酒：%02d 号 %s", t.id, DRINK_DEFS[kind].name), 1.0, C_MUTED)
        end
    end
end

---@param stationIndex integer
---@return boolean
local function StartPour(stationIndex)
    local station = drinkStations_[stationIndex]
    if station == nil or station.state ~= "idle" then return false end
    local t = PeekDrinkTicket(stationIndex)
    if t == nil then
        Say(string.format("没有要%s的单", DRINK_DEFS[station.kind].name), 1.1, C_MUTED)
        return false
    end
    -- 有限餐盘校验：该单尚未领盘且无干净盘时，先去后厨洗盘子！
    if (not t.hasPlate) and (not FrontBBQ._ext.plateStock.HasClean()) then
        Say(FrontBBQ._ext.formatNoPlateMsg(), 2.8, C_RED)
        return false
    end
    -- 酒水库存校验与扣减
    local econ = FrontBBQ._ext.economy
    if econ ~= nil then
        if not econ.CanConsume(station.kind, 1) then
            Say(string.format("%s卖光啦！请点下方【食材采购】补货", DRINK_DEFS[station.kind].name),
                2.4, { 255, 118, 96, 255 })
            if FrontBBQ._ext.onNeedRestock ~= nil then
                FrontBBQ._ext.onNeedRestock("drink")
            end
            return false
        end
        econ.Consume(station.kind, 1)
    end
    if not t.hasPlate then
        if FrontBBQ._ext.ensureTicketPlate(t) then
            SyncTray(t)
        end
    end
    station.state = "pouring"
    station.ticketId = t.id
    station.t = 0.0
    Say(string.format("接酒：%02d 号 %s · 绿区停手", t.id, DRINK_DEFS[station.kind].name), 1.5, C_LANE_UI[t.lane])
    PlayPourStart()
    return true
end

---@param stationIndex integer
---@return boolean
local function StopPour(stationIndex)
    local station = drinkStations_[stationIndex]
    if station == nil or station.state ~= "pouring" then return false end
    local dd = DRINK_DEFS[station.kind]
    if station.t < dd.p0 * dd.dur then
        Say("还没倒满", 0.9, C_MUTED)
        return false
    end
    local perfect = station.t <= dd.p1 * dd.dur
    FinishPour(stationIndex, perfect)
    PlayDrinkClink()
    return true
end

---@param stationIndex integer
local function SpillPour(stationIndex)
    local station = drinkStations_[stationIndex]
    if station == nil or station.state ~= "pouring" then return end
    local dd = DRINK_DEFS[station.kind]
    spilledDrinks_ = spilledDrinks_ + 1
    Say(string.format("%s洒了！损耗 -¥2", dd.name), 1.4, { 255, 122, 96, 255 })
    PlayDrinkSpill()
    station.state = "spilled"
    station.spillT = POUR_SPILL_TIME
    station.ticketId = nil
    station.t = 0.0
end

---@param dt number
local function UpdateDrinkStations(dt)
    for i = 1, #drinkStations_ do
        local station = drinkStations_[i]
        if station.state == "pouring" then
            local dd = DRINK_DEFS[station.kind]
            station.t = station.t + dt
            if station.t >= dd.dur + POUR_GRACE then
                SpillPour(i)
            end
        elseif station.state == "spilled" then
            station.spillT = station.spillT - dt
            if station.spillT <= 0.0 then
                station.state = "idle"
                station.spillT = 0.0
            end
        end
    end
end

-- ===== 逐帧逻辑 =====
---@param dt number
local function UpdateSlots(dt)
    for i = 1, SLOT_COUNT do
        local slot = slots_[i]
        if slot.state == "cooking" then
            local kd = KINDS[slot.kind]
            local dur = (slot.stage == 1) and kd.t1 or kd.t2
            slot.t = slot.t + dt
            if slot.anim == "flip" then
                slot.animT = slot.animT + dt
                local u = Clamp(slot.animT / FLIP_ANIM, 0.0, 1.0)
                local node = FrontBBQProps.GetSlotNode(i, slot.kind)
                if node ~= nil then
                    local lift = math.sin(math.pi * u) * 0.075
                    node.position = Vector3(SLOT_X[i], GRILL_Y + lift, SLOT_Z)
                    node.rotation = Quaternion(180.0 * u, Vector3(0, 0, 1))
                end
                if u >= 1.0 then
                    slot.anim = nil
                    if node ~= nil then
                        node.position = Vector3(SLOT_X[i], GRILL_Y, SLOT_Z)
                        node.rotation = Quaternion(180.0, Vector3(0, 0, 1))
                    end
                end
            end
            local total = (slot.stage == 1) and (slot.t / kd.t1 * 0.5) or (0.5 + slot.t / kd.t2 * 0.5)
            -- 生串贴图 → 熟串贴图按烤制进度混合；超出烤制时间后逐渐烤焦变暗
            local cook = Clamp(total, 0.0, 1.0)
            local burn = Clamp((total - 1.0) / 0.3, 0.0, 1.0)
            local tintR = 1.0 - 0.58 * burn
            local tintG = 1.0 - 0.64 * burn
            local tintB = 1.0 - 0.72 * burn
            local rough = Lerp(0.62, 0.42, cook) + 0.48 * burn
            local ek = 0.05 * (1.0 - burn) * cook
            FrontBBQProps.SetSlotTint(i, slot.kind, Color(tintR, tintG, tintB, 1.0), rough,
                Color(ek, ek * 0.4, ek * 0.15, 1.0), cook)
            if slot.t >= dur + GRACE then
                DoBurn(i)
            end
        elseif slot.state == "burnt" then
            slot.burnT = slot.burnT - dt
            local node = FrontBBQProps.GetSlotNode(i, slot.kind)
            if node ~= nil then
                local s = 1.0 + 0.04 * math.sin(slot.burnT * 40.0)
                node.scale = Vector3(s, s, s)
                node.position = Vector3(SLOT_X[i], GRILL_Y + 0.01 * math.sin(slot.burnT * 30.0), SLOT_Z)
            end
            if slot.burnT <= 0.0 then
                FrontBBQProps.ShowSlotSkewer(i, nil)
                slots_[i] = MakeEmptySlot(i)
            end
        end
    end
end

---@param t BBQTicket
---@param dt number
---@return boolean 是否仍在活动
local function UpdateTicket(t, dt)
    -- 耐心（进店走路/取餐/员工端盘配送途中不扣耐心，避免员工端着菜跑到半路顾客生气走单）
    local drain = 1.0
    if t.custState == "toWait" or t.custState == "pickup" or t.trayLoc == "staff" then
        drain = 0.0
    elseif t.confused then
        drain = 1.15
    elseif t.called then
        drain = 0.0
    end
    if drain > 0.0 then
        t.patience = t.patience - dt * drain
        if t.patience <= 0.0 then
            t.patience = 0.0
            LeaveAngry(t)
            return false
        end
    end

    -- 保温
    if t.trayBay ~= nil and not t.cold then
        t.heat = t.heat + dt
        if not t.warnedHeat and t.heat >= HEAT_WARN then
            t.warnedHeat = true
            Say(string.format("%02d 号餐快凉了，快按铃！", t.id), 1.6, { 255, 206, 120, 255 })
        end
        if t.heat >= HEAT_LIMIT then
            t.cold = true
            t.tipsOk = false
            Say(string.format("%02d 号餐凉了…完美串降为普通", t.id), 1.8, { 255, 150, 120, 255 })
        end
    end

    -- 顾客移动
    if t.custState == "toWait" then
        t.ct = t.ct + dt
        local u = Clamp(t.ct / t.cdur, 0.0, 1.0)
        if t.path ~= nil then
            t.cx, t.cz, t.cy, t.moveX, t.moveZ = SamplePath(t.path, u * t.pathLen)
        else
            t.cx = Lerp(t.sx, t.tx, u)
            t.cz = Lerp(t.sz, t.tz, u)
        end
        -- 顾客踏入店门（越过自动玻璃门 z=3.74）瞬间，触发清脆现实迎宾门铃「叮当♪」
        if not t.enteredDoor and t.cz <= 3.74 then
            t.enteredDoor = true
            if FrontBBQ._ext.onCustomerEnter ~= nil then
                FrontBBQ._ext.onCustomerEnter()
            end
        end
        if u >= 1.0 then
            t.cx, t.cz, t.cy = t.tx, t.tz, FLOOR_Y
            t.custState = (t.seat ~= nil) and "seated" or "waiting"
            if t.pendingBay then
                t.pendingBay = false
                SendToBay(t)
            end
        end
    elseif t.custState == "standup" then
        -- 从座位站起来，再走向取餐口
        t.cy = FLOOR_Y
        t.standT = t.standT - dt
        if t.standT <= 0.0 then
            t.standT = 0.0
            BeginToBay(t)
        end
    elseif t.custState == "toBay" then
        t.ct = t.ct + dt
        local u = Clamp(t.ct / t.cdur, 0.0, 1.0)
        if t.path ~= nil then
            t.cx, t.cz, t.cy, t.moveX, t.moveZ = SamplePath(t.path, u * t.pathLen)
        else
            t.cx = Lerp(t.sx, t.tx, u)
            t.cz = Lerp(t.sz, t.tz, u)
            t.cy = FLOOR_Y
        end
        if u >= 1.0 then
            t.cx, t.cz = t.tx, t.tz
            t.cy = FLOOR_Y
            local hasTray = (t.trayBay ~= nil and t.trayBay == t.lane and bayTray_[t.lane] == t.id)
            if hasTray and (t.called or t.confused) then
                t.custState = "pickup"
                t.pickupT = 0.0
            else
                t.custState = "confused"
            end
        end
    elseif t.custState == "pickup" then
        t.cx, t.cz = t.tx, t.tz
        t.cy = FLOOR_Y
        t.pickupT = t.pickupT + dt
        if t.pickupT >= 0.9 then
            CompletePickup(t)
            return false
        end
    elseif t.custState == "confused" then
        t.cx, t.cz = t.tx, t.tz
        t.cy = FLOOR_Y
        if t.trayBay == t.lane and bayTray_[t.lane] == t.id then
            t.custState = "pickup"
            t.pickupT = 0.15
        end
    end
    return true
end

---@param dt number
local function UpdateReturning(dt)
    for i = #returning_, 1, -1 do
        local r = returning_[i]
        r.t = r.t + dt
        local u = Clamp(r.t / r.dur, 0.0, 1.0)
        r.x, r.z, r.y, r.moveX, r.moveZ = SamplePath(r.path, u * r.pathLen)
        local want = FrontBBQProps.FaceDir(r.moveX, r.moveZ)
        r.yaw = TurnToward(r.yaw, want, 7.0 * dt)
        r.walkPhase = r.walkPhase + dt * 9.5
        r.walkAmt = math.min(1.0, r.walkAmt + dt * 5.0)
        r.sitAmt = math.max(0.0, r.sitAmt - dt * 7.0)
        local lean = 0.035 * math.sin(r.walkPhase) * r.walkAmt
        FrontBBQProps.SetCustomer(r.pool, r.gender, r.x, r.z, r.yaw, true,
            0.0, lean, r.walkPhase, r.walkAmt, r.y, r.sitAmt, r.seatTop)
        r.bubbleT = math.max(0.0, r.bubbleT - dt)
        if r.t >= r.dur then
            FrontBBQProps.SetCustomer(r.pool, r.gender, r.x, r.z, r.yaw, false, 0, 0, 0, 0, r.y)
            ReleasePool(r.pool)
            table.remove(returning_, i)
        end
    end
end

---@param d BBQDiner
---@return number x
---@return number y
---@return number z
local function DinerTrayPos(d)
    local dist = d.seatIsTable and 0.64 or 0.85
    local fx = math.cos(d.seatYaw)
    local fz = -math.sin(d.seatYaw)
    local y = d.seatIsTable and (FLOOR_Y + 0.784) or (FrontBBQProps.BAR_TOP + 0.004)
    return d.seatX + fx * dist, y, d.seatZ + fz * dist
end

---@param dt number
local function UpdateDiners(dt)
    for i = #diners_, 1, -1 do
        local d = diners_[i]
        if d.state == "toSeat" then
            d.t = d.t + dt
            local u = Clamp(d.t / d.dur, 0.0, 1.0)
            d.x, d.z, d.y, d.moveX, d.moveZ = SamplePath(d.path, u * d.pathLen)
            local want = FrontBBQProps.FaceDir(d.moveX, d.moveZ)
            d.yaw = TurnToward(d.yaw, want, 7.0 * dt)
            d.walkPhase = d.walkPhase + dt * 9.5
            d.walkAmt = math.min(1.0, d.walkAmt + dt * 8.0)
            d.sitAmt = 0.0
            local lean = 0.035 * math.sin(d.walkPhase) * d.walkAmt
            FrontBBQProps.SetCustomer(d.pool, d.gender, d.x, d.z, d.yaw, true,
                0.0, lean, d.walkPhase, d.walkAmt, d.y, 0.0, d.seatTop)
            -- 若不是玩家/员工已提前摆在桌上的餐盘，顾客才双手端着餐盘走回座位
            if not d.trayOnTable then
                local bob = 0.004 * math.abs(math.sin(d.walkPhase)) * d.walkAmt
                local hx, hy, hz = HandTrayPos(d.x, d.z, d.y, d.yaw)
                FrontBBQProps.PlaceDinerTray(d.trayIndex, hx, hy + bob, hz, d.trayKinds, d.trayDrinks, d.yaw)
            end
            if u >= 1.0 then
                d.x, d.z, d.y = d.seatX, d.seatZ, FLOOR_Y
                d.state = "eating"
                d.eatT = DINER_EAT_TIME
                d.walkAmt = 0.0
                -- 坐下：餐盘放到面前桌上/吧台上（圆桌按顾客朝向切向正摆，绝不悬空或撞桌心装饰酒瓶）
                local tx, ty, tz = DinerTrayPos(d)
                FrontBBQProps.PlaceDinerTray(d.trayIndex, tx, ty, tz, d.trayKinds, d.trayDrinks,
                    d.seatIsTable and d.seatYaw or 0.0)
            end
        elseif d.state == "eating" then
            -- 坐着慢慢吃：餐盘已经放在面前桌上/吧台上
            d.eatT = d.eatT - dt
            d.x, d.z, d.y = d.seatX, d.seatZ, FLOOR_Y
            d.yaw = TurnToward(d.yaw, d.seatYaw, 5.0 * dt)
            d.walkAmt = 0.0
            d.sitAmt = math.min(1.0, d.sitAmt + dt * 4.0)
            local bob = 0.003 * math.sin(time_ * 2.0 + d.id)
            FrontBBQProps.SetCustomer(d.pool, d.gender, d.x, d.z, d.yaw, true,
                bob, 0.0, 0.0, 0.0, FLOOR_Y, d.sitAmt, d.seatTop)
            if d.eatT <= 0.0 then
                -- 吃完了：先站起来，再端起空餐盘送去回收台
                d.state = "standup"
                d.standT = 0.32
            end
        elseif d.state == "standup" then
            d.standT = d.standT - dt
            d.x, d.z, d.y = d.seatX, d.seatZ, FLOOR_Y
            d.yaw = TurnToward(d.yaw, d.seatYaw, 5.0 * dt)
            d.walkAmt = 0.0
            d.sitAmt = math.max(0.0, d.sitAmt - dt * 6.0)
            FrontBBQProps.SetCustomer(d.pool, d.gender, d.x, d.z, d.yaw, true,
                0.0, 0.0, 0.0, 0.0, FLOOR_Y, d.sitAmt, d.seatTop)
            if d.standT <= 0.0 then
                d.standT = 0.0
                d.sitAmt = 0.0
                if FrontBBQ._ext.onLeaveDirtyTray ~= nil then
                    -- 吃完把油污脏餐盘与空杯留在餐桌/吧台上，由玩家亲手收走翻台并端去后厨洗碗！
                    local tx, ty, tz = DinerTrayPos(d)
                    local occupiedSeat = d.seat
                    local seatLabel = d.seatIsTable and string.format("%02d 号圆桌", d.id)
                        or string.format("吧台 %d 号位", occupiedSeat or d.id)
                    FrontBBQProps.HideDinerTray(d.trayIndex)
                    FrontBBQ._ext.onLeaveDirtyTray(
                        Vector3(tx, ty, tz),
                        occupiedSeat or 0,
                        seatLabel,
                        not d.seatIsTable,
                        function()
                            if occupiedSeat ~= nil then
                                seatOwner_[occupiedSeat] = nil
                            end
                        end)
                    -- 顾客吃饱空手满意离店
                    local exitPath = FrontBBQProps.BuildExitPath(d.seatX, d.seatZ, FLOOR_Y)
                    local exitLen = PathLength(exitPath)
                    local exitDur = Clamp(exitLen / CUSTOMER_EXIT_SPEED, 0.8, 40.0)
                    ---@type BBQReturning
                    local r = {
                        pool = d.pool, gender = d.gender, lane = d.lane,
                        x = d.seatX, z = d.seatZ, y = FLOOR_Y,
                        path = exitPath, pathLen = exitLen, moveX = 0.0, moveZ = 0.0,
                        t = 0.0, dur = exitDur, yaw = d.seatYaw,
                        bubble = "吃饱喝足，太香了！", bubbleT = 2.8,
                        walkPhase = 0.0, walkAmt = 0.0, sitAmt = 0.0, seatTop = d.seatTop,
                    }
                    returning_[#returning_ + 1] = r
                    table.remove(diners_, i)
                else
                    -- 兜底：无桌面脏盘回调时沿用旧回收台路径
                    if d.seat ~= nil then
                        seatOwner_[d.seat] = nil
                    end
                    local path = FrontBBQProps.BuildSeatToBayPath(d.seatX, d.seatZ,
                        TRAY_RETURN_STAND_X, TRAY_RETURN_STAND_Z, d.seatIsTable)
                    local pathLen = PathLength(path)
                    d.state = "toReturn"
                    d.t = 0.0
                    d.dur = Clamp(pathLen / 1.10, 1.0, 14.0)
                    d.path = path
                    d.pathLen = pathLen
                    d.moveX, d.moveZ = 0.0, 0.0
                    d.walkAmt = 0.0
                    d.walkPhase = 0.0
                end
            end
        elseif d.state == "toReturn" then
            d.t = d.t + dt
            local u = Clamp(d.t / d.dur, 0.0, 1.0)
            d.x, d.z, d.y, d.moveX, d.moveZ = SamplePath(d.path, u * d.pathLen)
            local want = FrontBBQProps.FaceDir(d.moveX, d.moveZ)
            d.yaw = TurnToward(d.yaw, want, 7.0 * dt)
            d.walkPhase = d.walkPhase + dt * 9.5
            d.walkAmt = math.min(1.0, d.walkAmt + dt * 8.0)
            d.sitAmt = 0.0
            local lean = 0.035 * math.sin(d.walkPhase) * d.walkAmt
            FrontBBQProps.SetCustomer(d.pool, d.gender, d.x, d.z, d.yaw, true,
                0.0, lean, d.walkPhase, d.walkAmt, d.y, 0.0, d.seatTop)
            local bob = 0.004 * math.abs(math.sin(d.walkPhase)) * d.walkAmt
            local hx, hy, hz = HandTrayPos(d.x, d.z, d.y, d.yaw)
            -- 吃完了：端的是空餐盘回回收台
            FrontBBQProps.PlaceDinerTray(d.trayIndex, hx, hy + bob, hz, {}, {}, d.yaw)
            if u >= 1.0 then
                -- 到回收台：空餐盘交给洗碗系统叠成油污脏盘（打烊也不消失）；无回调时走原叠放
                d.x, d.z, d.y = TRAY_RETURN_STAND_X, TRAY_RETURN_STAND_Z, FLOOR_Y
                if FrontBBQ._ext.onTrayReturned ~= nil then
                    FrontBBQProps.HideDinerTray(d.trayIndex)
                    FrontBBQ._ext.onTrayReturned()
                else
                    FrontBBQProps.PlaceReturnedTray(d.trayIndex)
                end
                local path = FrontBBQProps.BuildExitPath(d.x, d.z, FLOOR_Y)
                local pathLen = PathLength(path)
                local dur = Clamp(pathLen / CUSTOMER_EXIT_SPEED, 0.8, 40.0)
                ---@type BBQReturning
                local r = {
                    pool = d.pool, gender = d.gender, lane = d.lane,
                    x = d.x, z = d.z, y = FLOOR_Y,
                    path = path, pathLen = pathLen, moveX = 0.0, moveZ = 0.0,
                    t = 0.0, dur = dur, yaw = d.yaw, bubble = "餐盘放好啦，谢谢！", bubbleT = 3.0,
                    walkPhase = 0.0, walkAmt = 0.0, sitAmt = 0.0, seatTop = d.seatTop,
                }
                returning_[#returning_ + 1] = r
                table.remove(diners_, i)
            end
        end
    end
end

---@param t BBQTicket
---@param dt number
local function UpdateCustomerVisual(t, dt)
    if t.pool <= 0 then return end
    local moving = (t.custState == "toWait" or t.custState == "toBay")
    local seated = (t.custState == "seated" or t.custState == "standup")
    local want
    if moving then
        local dx, dz = t.moveX, t.moveZ
        if math.abs(dx) + math.abs(dz) < 1e-5 then
            dx, dz = t.tx - t.cx, t.tz - t.cz
        end
        want = FrontBBQProps.FaceDir(dx, dz)
    elseif seated then
        want = t.seatYaw
    else
        want = FrontBBQProps.FaceDir(0.0 - t.cx, -6.9 - t.cz)
    end
    local turnRate = moving and 7.0 or (seated and 5.0 or 3.0)
    t.yaw = TurnToward(t.yaw, want, turnRate * dt)
    -- 走路动画：移动时推进相位，停下时权重平滑收住，避免腿瞬间弹回
    if moving then
        t.walkPhase = t.walkPhase + dt * 9.5
    end
    local step = dt * (moving and 8.0 or 10.0)
    t.walkAmt = t.walkAmt + Clamp((moving and 1.0 or 0.0) - t.walkAmt, -step, step)
    -- 坐姿：走到座位并收住步态后再坐下；被叫号/离开时立刻开始站起
    local targetSit = (t.custState == "seated" and t.walkAmt < 0.15) and 1.0 or 0.0
    local sitRate = (targetSit > t.sitAmt) and 4.0 or 7.0
    t.sitAmt = t.sitAmt + Clamp(targetSit - t.sitAmt, -dt * sitRate, dt * sitRate)
    local bob, lean = 0.003 * math.sin(time_ * 2.0 + t.id), 0.0
    if t.walkAmt > 0.001 then
        lean = 0.035 * math.sin(t.walkPhase) * t.walkAmt
    end
    if t.custState == "pickup" then
        bob = 0.01 * math.abs(math.sin(time_ * 6.0))
    end
    FrontBBQProps.SetCustomer(t.pool, t.gender, t.cx, t.cz, t.yaw, true, bob, lean,
        t.walkPhase, t.walkAmt, t.cy, t.sitAmt, t.seatTop)
end

-- ===== 目标与按钮 =====
---@return BBQTarget
local function MakeTarget(kind, index)
    return { kind = kind, index = index, action = nil, label = "", enabled = false, warning = false,
        ticket = nil, x = 0, y = 0, z = 0, w = 0.4, d = 0.6 }
end

---@param px number
---@param pz number
---@return BBQTarget
local function Evaluate(px, pz)
    if mode_ == "idle" then
        if InStartZone(px, pz) then
            local t = MakeTarget("start", 0)
            t.action = "start"; t.label = "开烤"; t.enabled = true
            t.x, t.y, t.z = START_X, FLOOR_Y + 0.03, START_Z
            return t
        end
        return MakeTarget("none", 0)
    end
    if mode_ ~= "playing" then
        return MakeTarget("none", 0)
    end
    -- 手里正端着烧烤餐盘时：坐前台吧台的顾客可直接递给顾客；坐下方圆桌的顾客可走出吧台亲手端到桌前！
    if carriedTicket_ ~= nil then
        local ct = ticketById_[carriedTicket_]
        if ct == nil then
            carriedTicket_ = nil
        else
            return FrontBBQ._ext.delivery.EvaluateCarryTarget(
                px, pz, ct, PASS_X[ct.lane], TIER_TOP + 0.048, PASS_Z)
        end
    end
    if not IsBehindBar(px, pz) then
        return MakeTarget("none", 0)
    end

    -- 酒水台区（前台吧台左端，与烤炉同侧，面向顾客）
    if px < -2.95 then
        if px < -4.70 then return MakeTarget("none", 0) end
        local idx = NearestIndex(px, DRINK_X)
        local t = MakeTarget("drink", idx)
        local station = drinkStations_[idx]
        local dd = DRINK_DEFS[station.kind]
        t.x, t.y, t.z, t.w, t.d = DRINK_X[idx], DRINK_TOP + 0.14, DRINK_Z, 0.36, 0.24
        if station.state == "pouring" then
            local tk = station.ticketId and ticketById_[station.ticketId] or nil
            t.ticket = tk
            t.action = "pourStop"
            t.label = "停手"
            t.enabled = true
        elseif station.state == "spilled" then
            t.label = "清理中"
        else
            local tk = PeekDrinkTicket(idx)
            if tk ~= nil then
                t.ticket = tk
                t.action = "pourStart"
                if (not tk.hasPlate) and (not FrontBBQ._ext.plateStock.HasClean()) then
                    t.label = "缺盘·去洗碗"
                    t.warning = true
                else
                    t.label = string.format("接酒·%02d号", tk.id)
                end
                t.enabled = true
            else
                t.label = string.format("%s · 暂无单", dd.short)
            end
        end
        return t
    end

    -- 订单盒区
    if px < -1.5 then
        local idx = NearestIndex(px, RAW_X)
        local t = MakeTarget("box", idx)
        t.x, t.y, t.z, t.w, t.d = RAW_X[idx], TIER_TOP + 0.235, RAW_Z, 0.42, 0.50
        local tk = laneTickets_[idx]
        t.ticket = tk
        if tk == nil then
            t.label = "空盒"
        else
            local remain = RemainingRawCount(tk)
            if remain <= 0 then
                t.label = "已取完"
            elseif (not tk.hasPlate) and (not FrontBBQ._ext.plateStock.HasClean()) then
                t.action = "take"; t.label = "缺盘·去洗碗"; t.enabled = true; t.warning = true
            elseif HandSkewerCount() + remain > HAND_MAX then
                t.label = "手满了"
            else
                t.action = "take"; t.label = string.format("取串 ×%d", remain); t.enabled = true
            end
        end
        return t
    end
    -- 烤炉区
    if px < 1.5 then
        local idx = NearestIndex(px, SLOT_X)
        local t = MakeTarget("slot", idx)
        local slot = slots_[idx]
        t.x, t.y, t.z, t.w, t.d = SLOT_X[idx], GRILL_Y + 0.015, SLOT_Z, 0.30, 0.62
        if slot.state == "empty" then
            if #hand_ > 0 then
                local item = hand_[1]
                t.ticket = ticketById_[item.ticketId]
                t.action = "place"; t.label = string.format("上炉 ×%d", HandSkewerCount()); t.enabled = true
            else
                t.label = "没生串"
            end
        elseif slot.state == "burnt" then
            t.label = "清炉中"
        else
            t.ticket = ticketById_[slot.ticketId]
            if slot.stage == 1 then
                local n = CountTicketStage(slot.ticketId, 1)
                t.action = "flip"
                t.label = (n > 1) and string.format("翻面 ×%d", n) or "翻面"
                t.enabled = true
            else
                local n = CountTicketStage(slot.ticketId, 2)
                t.action = "pull"
                t.label = (n > 1) and string.format("起串 ×%d", n) or "起串"
                t.enabled = true
            end
        end
        return t
    end
    -- 装盘区
    if px < 2.86 then
        local bestLane, bestD = nil, math.huge
        for l = 1, 3 do
            local tk = laneTickets_[l]
            if tk ~= nil and tk.complete and tk.trayLoc == "pass" then
                local d = math.abs(px - PASS_X[l])
                if d < bestD then bestLane, bestD = l, d end
            end
        end
        if bestLane == nil then
            local laneIdx = NearestIndex(px, PASS_X)
            local tk = laneTickets_[laneIdx]
            local t = MakeTarget("pass", laneIdx)
            t.x, t.y, t.z, t.w, t.d = PASS_X[laneIdx], TIER_TOP + 0.048, PASS_Z, 0.34, 0.48
            t.ticket = tk
            if tk ~= nil and tk.trayLoc == "staff" then
                t.label = "员工配送中"
            elseif tk ~= nil and tk.trayLoc == "pass" then
                t.label = "还没齐"
            else
                t.label = "空盘位"
            end
            return t
        end
        local tk = laneTickets_[bestLane]
        local t = MakeTarget("pass", bestLane)
        t.ticket = tk
        t.x, t.y, t.z, t.w, t.d = PASS_X[bestLane], TIER_TOP + 0.048, PASS_Z, 0.34, 0.48
        if carriedTicket_ ~= nil then
            t.label = "先送餐"
        elseif FrontBBQ._ext.staffState.HasWorkingRole("runner") then
            t.action = "carryTray"; t.label = "代端盘"; t.enabled = true
        else
            t.action = "carryTray"; t.label = "端盘"; t.enabled = true
        end
        return t
    end
    -- 取餐口区
    if px <= 4.50 then
        local idx = NearestIndex(px, BAY_X)
        local t = MakeTarget("bay", idx)
        t.x, t.y, t.z, t.w, t.d = BAY_X[idx], BAY_TOP + 0.010, BAY_Z, 0.48, 0.60
        local bid = bayTray_[idx]
        if carriedTicket_ ~= nil then
            local ct = ticketById_[carriedTicket_]
            t.ticket = ct
            if ct == nil then
                t.label = "端稳了"
            elseif bid ~= nil then
                t.label = "该口有盘"
            else
                t.action = "placeBay"
                t.label = "放入" .. LANE_LETTERS[idx] .. "口"
                t.enabled = true
                t.warning = (ct.lane ~= idx)
            end
        elseif bid ~= nil then
            local bt = ticketById_[bid]
            t.ticket = bt
            if bt == nil then
                t.action = "retrieveTray"; t.label = "取回餐盘"; t.enabled = true
            elseif bt.lane == idx then
                if not bt.called and not bt.confused then
                    t.action = "ringBell"; t.label = "按铃叫号"; t.enabled = true
                elseif bt.confused then
                    t.label = "马上来取"
                else
                    t.label = "已叫号"
                end
            else
                t.action = "retrieveTray"; t.label = "取回餐盘"; t.enabled = true; t.warning = true
            end
        else
            t.label = "空取餐口"
        end
        return t
    end
    return MakeTarget("none", 0)
end

local function UpdateActionButton()
    if button_ == nil then return end
    if FrontBBQ._ext.externalCarry then
        HideActionButton()
        return
    end
    if mode_ == "playing" and target_ ~= nil and target_.kind ~= "none"
        and (IsBehindBar(lastPx_, lastPz_) or carriedTicket_ ~= nil) then
        button_.warning = target_.warning
        button_.softDisabled = not target_.enabled
        button_.label = target_.label
        button_:setEnabled(true)
        button_:setVisible(true)
    elseif mode_ == "idle" and target_ ~= nil and target_.kind == "start" then
        button_.warning = false
        button_.softDisabled = false
        button_.label = target_.label
        button_:setEnabled(true)
        button_:setVisible(true)
    else
        HideActionButton()
    end
end

-- 按下操作按钮时才触发聚焦
---@param t BBQTarget|nil
---@param hold number
Focus.trigger = function(t, hold)
    local pt = Focus.pointFor(t)
    if pt == nil then return end
    Focus.point = pt
    Focus.key = string.format("%s:%d", tostring(t.kind), t.index or 0)
    Focus.anchorX = lastPx_
    Focus.anchorZ = lastPz_
    Focus.holdT = math.max(Focus.holdT, hold or 0.8)
end

---@return boolean handled
local function Press()
    if mode_ == "idle" then
        if target_ ~= nil and target_.action == "start" then
            Focus.trigger(target_, Focus.holds.start)
            BeginShift()
            return true
        end
        return false
    end
    if mode_ ~= "playing" or target_ == nil or target_.action == nil then
        if target_ ~= nil and (target_.hint or target_.label ~= "") and mode_ == "playing" then
            Say(target_.hint or target_.label, target_.hint and 1.6 or 0.9, target_.hint and C_AMBER or C_MUTED)
        end
        return false
    end
    if not target_.enabled then
        Say(target_.label, 0.9, C_MUTED)
        return false
    end
    local act = target_.action
    Focus.trigger(target_, Focus.holds[act] or 1.2)
    if act == "take" then
        TakeRaw(target_.index)
    elseif act == "place" then
        PlaceHandOnGrill(target_.index)
    elseif act == "flip" then
        local slot = slots_[target_.index]
        local kd = KINDS[slot.kind]
        if slot.state ~= "cooking" or slot.stage ~= 1 then return false end
        if slot.t < kd.f0 * kd.t1 then
            Say("还没到翻面时机", 0.9, C_MUTED)
            return false
        end
        FlipBatch(target_.index)
    elseif act == "pull" then
        local slot = slots_[target_.index]
        local kd = KINDS[slot.kind]
        if slot.state ~= "cooking" or slot.stage ~= 2 then return false end
        if slot.t < kd.p0 * kd.t2 then
            Say("还没熟透，再烤一会儿", 0.9, C_MUTED)
            return false
        end
        PullBatch(target_.index)
    elseif act == "carryTray" then
        CarryTray(target_.index)
    elseif act == "putBackTray" then
        FrontBBQ._ext.putBackCarriedTray()
    elseif act == "deliverDirect" or act == "deliverTable" then
        local ct = carriedTicket_ and ticketById_[carriedTicket_] or nil
        if ct ~= nil then
            FrontBBQ._ext.completeDirectDelivery(ct, false)
        end
    elseif act == "placeBay" then
        PlaceBay(target_.index)
    elseif act == "ringBell" then
        RingBell(target_.index)
    elseif act == "retrieveTray" then
        RetrieveTray(target_.index)
    elseif act == "pourStart" then
        return StartPour(target_.index)
    elseif act == "pourStop" then
        return StopPour(target_.index)
    end
    return true
end

-- ===== 投影与 HUD 数据 =====
---@param wx number
---@param wy number
---@param wz number
---@return number|nil u
---@return number|nil v
local function ProjectPoint(wx, wy, wz)
    local eye = Player.GetCameraPosition()
    local yaw = Player.GetYaw()
    local pitch = Player.GetPitch()
    local cp = math.cos(pitch)
    local fx, fy, fz = -math.sin(yaw) * cp, math.sin(pitch), -math.cos(yaw) * cp
    local rx, rz = -math.cos(yaw), math.sin(yaw)
    local ux, uy, uz = math.sin(pitch) * math.sin(yaw), cp, math.cos(yaw) * math.sin(pitch)
    local dx, dy, dz = wx - eye.x, wy - eye.y, wz - eye.z
    local zc = dx * fx + dy * fy + dz * fz
    if zc <= 0.15 then return nil, nil end
    local xc = dx * rx + dz * rz
    local yc = dx * ux + dy * uy + dz * uz
    local w = graphics:GetWidth()
    local h = graphics:GetHeight()
    local aspect = (h > 0) and (w / h) or (16.0 / 9.0)
    local tanV = math.tan(math.rad(45.0 * 0.5))
    local tanH = tanV * aspect
    local u = 0.5 + (xc / (zc * tanH)) * 0.5
    local v = 0.5 - (yc / (zc * tanV)) * 0.5
    if u < -0.10 or u > 1.10 or v < -0.10 or v > 1.10 then return nil, nil end
    return u, v
end

---@param t BBQTicket
---@param highlight boolean
---@return table
local function TicketCardData(t, highlight)
    local lane = t.lane
    local statusText, statusColor, statusBg = "烤制中", C_WHITE, STATUS_BG_AMBER
    local inBayCorrect = (t.trayLoc == "bay" and t.trayBay == t.lane)
    local inBayWrong = (t.trayLoc == "bay" and t.trayBay ~= t.lane)
    if inBayWrong then
        statusText, statusColor, statusBg = "放错口", C_WHITE, STATUS_BG_RED
    elseif inBayCorrect then
        if t.called then
            if t.custState == "pickup" then
                statusText, statusColor, statusBg = "取餐中", C_WHITE, STATUS_BG_GREEN
            elseif t.confused then
                statusText, statusColor, statusBg = "等餐中", C_WHITE, STATUS_BG_RED
            else
                statusText, statusColor, statusBg = "已叫号", C_WHITE, STATUS_BG_GREEN
            end
        elseif t.confused then
            statusText, statusColor, statusBg = "等餐中", C_WHITE, STATUS_BG_RED
        else
            statusText, statusColor, statusBg = "待按铃", C_WHITE, STATUS_BG_AMBER
        end
    elseif t.trayLoc == "staff" then
        statusText = "员工配送中"
        statusColor, statusBg = C_WHITE, STATUS_BG_GREEN
    elseif t.trayLoc == "carried" then
        statusText = t.seatIsTable and "端去送桌" or "前台直递"
        statusColor, statusBg = C_WHITE, STATUS_BG_GREEN
    elseif t.complete then
        if FrontBBQ._ext.staffState.HasWorkingRole("runner") then
            statusText = "员工来出餐"
            statusColor, statusBg = C_WHITE, STATUS_BG_GREEN
        else
            statusText = t.seatIsTable and "端盘送桌" or "端盘直递"
            statusColor, statusBg = C_WHITE, STATUS_BG_AMBER
        end
    else
        statusText = string.format("制作中 %d/%d", t.doneCount + t.drinkDone, t.total + t.drinkTotal)
    end

    local footText, footColor, prog, barColor = "", C_AMBER, 0.0, C_AMBER
    if t.trayLoc == "bay" then
        if t.cold then
            footText, footColor, prog, barColor = "已放凉", C_RED, 0.0, C_RED
        else
            local left = math.max(0.0, HEAT_LIMIT - t.heat)
            footText = string.format("保温 %d s", math.ceil(left))
            footColor = (left <= 10.0) and C_RED or C_GREEN
            prog = Clamp(t.heat / HEAT_LIMIT, 0.0, 1.0)
            barColor = footColor
        end
    else
        local pr = Clamp(t.patience / t.patienceMax, 0.0, 1.0)
        footText = string.format("耐心 %d%%", math.floor(pr * 100.0 + 0.5))
        footColor = (pr < 0.25) and C_RED or ((pr < 0.5) and C_AMBER or C_GREEN)
        prog = pr
        barColor = footColor
    end
    local _, shortSeat = FrontBBQ._ext.delivery.SeatLabels(t.seatIsTable, t.seatX, t.seatZ, t.seat)
    return {
        lane = lane, laneLetter = LANE_LETTERS[lane],
        numText = string.format("%02d号·%s", t.id, shortSeat),
        statusText = statusText, statusColor = statusColor, statusBg = statusBg,
        itemsText = ItemsSummary(t), footText = footText, footColor = footColor,
        progress = prog, barColor = barColor, highlight = highlight,
    }
end

---@return BBQTicket|nil
local function GuideTicket()
    if target_ ~= nil and target_.ticket ~= nil and ticketById_[target_.ticket.id] ~= nil then
        return target_.ticket
    end
    if carriedTicket_ ~= nil and ticketById_[carriedTicket_] ~= nil then
        return ticketById_[carriedTicket_]
    end
    for l = 1, 3 do
        if laneTickets_[l] ~= nil then return laneTickets_[l] end
    end
    return nil
end

---@param t BBQTicket
---@return string
local function GuideTextFor(t)
    if t.trayLoc == "bay" and t.trayBay ~= t.lane then
        return string.format("放错口！取回到 %s 口", LANE_LETTERS[t.lane])
    end
    return string.format("端盘 → 放入 %s 口", LANE_LETTERS[t.lane])
end

local function UpdateGuide()
    if mode_ == "idle" then
        FrontBBQHUD.SetGuide("前台炭火烧烤", "自取档口 · 站到烤炉前开烤", {
            { text = "从吧台右端绕进吧内", state = "current" },
            { text = "站到烤炉前的光圈按 E 开烤", state = "current" },
            { text = "整单取串，一次上炉 · 翻面 · 起串", state = "todo" },
        }, "烤串、装盘、按铃都在吧内完成")
        return
    end
    if mode_ ~= "playing" then
        FrontBBQHUD.SetGuide("今晚打烊", "", {
            { text = "正在结算今晚的营业…", state = "info" },
        }, "", false)
        return
    end
    -- 有可用操作时，右下按钮和 3D 浮标已经给出提示，隐藏左侧步骤面板避免遮挡画面；
    -- 离开操作位 / 没有可执行动作时再显示步骤指引。
    local showGuide = not (target_ ~= nil and target_.action ~= nil and target_.enabled)
    local t = GuideTicket()
    if t == nil then
        FrontBBQHUD.SetGuide("等顾客点单…", "", {
            { text = "站到烤炉前等新订单出票", state = "info" },
            { text = "订单出现后，先去左侧订单盒取生串", state = "todo" },
        }, "最多同时 3 单，对应 A/B/C 三个取餐口", showGuide)
        return
    end
    local total = t.total
    local out = OnGrillCount(t) + InHandCount(t)
    local placed = math.min(total, out + t.doneCount)
    local rows = {}
    rows[1] = { text = string.format("取生串 %d/%d", math.min(t.rawTaken, total), total),
        state = (t.rawTaken > 0) and "done" or "current" }
    rows[2] = { text = string.format("上炉 %d/%d", placed, total),
        state = (placed >= total) and "done" or ((out > 0) and "current" or "todo") }
    rows[3] = { text = string.format("翻面 %d/%d", math.min(t.flips, total), total),
        state = (t.flips >= total) and "done" or ((t.flips > 0 or OnGrillCount(t) > 0) and "current" or "todo") }
    rows[4] = { text = string.format("起串 %d/%d", t.doneCount, total),
        state = (t.doneCount >= total) and "done" or ((t.flips > 0) and "current" or "todo") }
    if t.drinkTotal > 0 then
        rows[5] = { text = string.format("接酒 %d/%d", t.drinkDone, t.drinkTotal),
            state = (t.drinkDone >= t.drinkTotal) and "done" or ((t.doneCount >= total) and "current" or "todo") }
    else
        rows[5] = { text = "无需接酒", state = "done" }
    end
    local s6 = "todo"
    if t.trayLoc == "bay" then
        s6 = (t.trayBay == t.lane) and "done" or "current"
    elseif t.complete then
        s6 = "current"
    end
    rows[6] = { text = GuideTextFor(t), state = s6 }
    local s7 = "todo"
    if t.called and not t.confused then
        s7 = "done"
    elseif t.trayLoc == "bay" and t.trayBay == t.lane and not t.called and not t.confused then
        s7 = "current"
    end
    rows[7] = { text = "按铃叫号", state = s7 }
    local footer = ""
    if target_ ~= nil and target_.action ~= nil then
        footer = "按 E / 空格 或右下按钮：" .. target_.label
    elseif target_ ~= nil and target_.label ~= "" then
        footer = target_.label
    end
    FrontBBQHUD.SetGuide(string.format("本单 · %02d 号", t.id),
        string.format("%s 口 · %s", LANE_LETTERS[t.lane], ItemsSummary(t)), rows, footer, showGuide)
end

-- ===== 下一步指引：屏幕中央方向箭头指向下一步该去的目标 =====
---@param kind string
---@param index integer
---@return number|nil x
---@return number|nil z
---@return string label
local function GuideArrowTarget(kind, index)
    if kind == "start" then
        return START_X, START_Z, "开烤光圈"
    elseif kind == "box" then
        return RAW_X[index], RAW_Z, "生串盒 " .. LANE_LETTERS[index] .. " 口"
    elseif kind == "slot" then
        return SLOT_X[index], SLOT_Z, string.format("烤炉 %d 号位", index)
    elseif kind == "pass" then
        return PASS_X[index], PASS_Z, "装盘位 " .. LANE_LETTERS[index] .. " 口"
    elseif kind == "bay" then
        return BAY_X[index], BAY_Z, "取餐口 " .. LANE_LETTERS[index] .. " 口"
    elseif kind == "deliver" then
        local tk = ticketById_[index]
        if tk ~= nil then
            local _, shortSeat = FrontBBQ._ext.delivery.SeatLabels(tk.seatIsTable, tk.seatX, tk.seatZ, tk.seat)
            local actLbl = tk.seatIsTable and ("端去" .. shortSeat) or ("递给前台" .. string.format("%02d号", tk.id))
            return tk.seatX, tk.seatZ, actLbl
        end
    elseif kind == "drink" then
        local st = drinkStations_[index]
        local name = (st ~= nil) and DRINK_DEFS[st.kind].name or "酒水"
        return DRINK_X[index], DRINK_Z, name .. "台"
    elseif kind == "wash" then
        local info = FrontBBQ._ext.getDirtySummary and FrontBBQ._ext.getDirtySummary() or nil
        if info ~= nil and info.sinkDirty <= 0 and info.carryDirty <= 0 and info.returnDirty > 0 then
            return FrontBBQProps.TRAY_RETURN_X, FrontBBQProps.TRAY_RETURN_Z, "缺盘·去门口收脏盘"
        end
        return 5.80, -8.30, "缺盘·去后厨洗碗"
    end
    return nil, nil, ""
end

--- 计算当前最该做的下一步（按紧急度与流程顺序）
---@return string kind
---@return integer index
local function NextGuideTarget()
    -- 1) 手里端着餐盘 → 坐前台直接指向前台顾客，坐下面指向下方圆桌顾客
    if carriedTicket_ ~= nil then
        local t = ticketById_[carriedTicket_]
        if t ~= nil then return "deliver", t.id end
    end
    -- 2) 正在倒酒 → 去该酒水台停手（防止洒酒）
    for i = 1, #drinkStations_ do
        if drinkStations_[i].state == "pouring" then return "drink", i end
    end
    -- 3) 放错口的餐盘 → 去取回
    for bay = 1, 3 do
        local bid = bayTray_[bay]
        if bid ~= nil then
            local t = ticketById_[bid]
            if t ~= nil and t.lane ~= bay then return "bay", bay end
        end
    end
    -- 4) 正确口已放好、还没按铃 → 去按铃叫号
    for bay = 1, 3 do
        local bid = bayTray_[bay]
        if bid ~= nil then
            local t = ticketById_[bid]
            if t ~= nil and t.lane == bay and not t.called and not t.confused then
                return "bay", bay
            end
        end
    end
    -- 5) 炉上有串已到翻面/起串窗口（最紧急的优先）
    local bestSlot, bestRemain = nil, math.huge
    for i = 1, SLOT_COUNT do
        local s = slots_[i]
        if s.state == "cooking" and s.kind ~= nil then
            local kd = KINDS[s.kind]
            local ready, remain
            if s.stage == 1 then
                ready = s.t >= kd.f0 * kd.t1
                remain = kd.t1 + GRACE - s.t
            else
                ready = s.t >= kd.p0 * kd.t2
                remain = kd.t2 + GRACE - s.t
            end
            if ready and remain < bestRemain then
                bestSlot, bestRemain = i, remain
            end
        end
    end
    if bestSlot ~= nil then return "slot", bestSlot end
    -- 6) 齐单的餐盘在装盘位 → 仅在「无传菜员在岗」时引导玩家自己端盘；有任意传菜员在岗即交由其出餐！
    if not FrontBBQ._ext.staffState.HasWorkingRole("runner") then
        for l = 1, 3 do
            local t = laneTickets_[l]
            if t ~= nil and t.complete and t.trayLoc == "pass" then return "pass", l end
        end
    end
    -- 7) 手里有生串 → 去最近的空炉位上炉
    if #hand_ > 0 then
        local emptyIdx, bestD = nil, math.huge
        for i = 1, SLOT_COUNT do
            if slots_[i].state == "empty" then
                local d = math.abs(SLOT_X[i] - lastPx_)
                if d < bestD then emptyIdx, bestD = i, d end
            end
        end
        if emptyIdx ~= nil then return "slot", emptyIdx end
    end
    -- 8) 有待接的酒 → 仅在「无调酒师在岗」时优先催玩家去酒水台；有小柚在岗时由她自动调酒入盘！
    local hasClean = FrontBBQ._ext.plateStock.HasClean()
    local blockedByPlate = false
    if not FrontBBQ._ext.staffState.IsWorking("bartender") then
        for l = 1, 3 do
            local t = laneTickets_[l]
            if t ~= nil then
                for di, kind in ipairs(DRINK_ORDER) do
                    local need = t.needDrinks[kind] or 0
                    local done = t.doneDrinks[kind] or 0
                    if done < need then
                        if t.hasPlate or hasClean then
                            local st = drinkStations_[di]
                            if st ~= nil and st.state == "idle" then return "drink", di end
                        else
                            blockedByPlate = true
                        end
                    end
                end
            end
        end
    end
    -- 9) 有单还没取生串 → 去对应生串盒（仅对已领盘或当前有净盘的单）
    for l = 1, 3 do
        local t = laneTickets_[l]
        if t ~= nil and RemainingRawCount(t) > 0 then
            if t.hasPlate or hasClean then
                return "box", l
            else
                blockedByPlate = true
            end
        end
    end
    -- 10) 炉上还有串在烤（未到窗口）→ 指向最接近窗口的炉位
    local watchSlot, watchT = nil, math.huge
    for i = 1, SLOT_COUNT do
        local s = slots_[i]
        if s.state == "cooking" and s.kind ~= nil then
            local kd = KINDS[s.kind]
            local targetT = (s.stage == 1) and (kd.f0 * kd.t1) or (kd.p0 * kd.t2)
            local dt = math.max(0.0, targetT - s.t)
            if dt < watchT then watchSlot, watchT = i, dt end
        end
    end
    if watchSlot ~= nil then return "slot", watchSlot end
    if blockedByPlate then return "wash", 0 end
    return "none", 0
end

-- 所有摆位的总体悬浮标签（只标区域用途，不逐个标 A/B/C 或炉位编号）
FrontBBQ.StationLabels = function()
    local items = {}
    -- 生串盒（A/B/C 三个盒子中间；实时标明缺货食材，避免看不清哪格库存不足）
    local u, v = ProjectPoint(RAW_X[2], TIER_TOP + 0.21 + 0.52, RAW_Z)
    if u ~= nil and v ~= nil then
        local rawText = "生串盒"
        local rawAccent = C_AMBER
        local econ = FrontBBQ._ext.economy
        if econ ~= nil then
            local lacks = {} ---@type string[]
            local seen = {} ---@type table<string, boolean>
            -- 优先标出当前在场订单不够取的食材（例如：大虾剩1需3）
            for l = 1, 3 do
                local tk = laneTickets_[l]
                if tk ~= nil then
                    for _, kind in ipairs(KIND_ORDER) do
                        local need = (tk.need[kind] or 0) - ((tk.done[kind] or 0) + (tk.activeRaw[kind] or 0))
                        if need > 0 and not seen[kind] then
                            local have = econ.GetStock(kind)
                            if have < need then
                                seen[kind] = true
                                lacks[#lacks + 1] = string.format("%s(%d/%d)", SHORT_NAMES[kind], have, need)
                            end
                        end
                    end
                end
            end
            -- 其次标出已彻底售空的食材
            for _, kind in ipairs(KIND_ORDER) do
                if not seen[kind] and econ.GetStock(kind) <= 0 then
                    seen[kind] = true
                    lacks[#lacks + 1] = SHORT_NAMES[kind] .. "空"
                end
            end
            if #lacks > 0 then
                local shown = {} ---@type string[]
                for idx = 1, math.min(2, #lacks) do
                    shown[idx] = lacks[idx]
                end
                local tail = (#lacks > 2) and "…" or ""
                rawText = "缺货：" .. table.concat(shown, "·") .. tail
                rawAccent = C_RED
            end
        end
        items[#items + 1] = { kind = "tag", u = u, v = v, text = rawText, accent = rawAccent }
    end
    -- 炭火烤炉（炉排左中上方，避开顶部订单票、飘字与屏幕中央方向箭头）
    u, v = ProjectPoint(-0.45, GRILL_Y + 0.24, SLOT_Z - 0.02)
    if u ~= nil and v ~= nil then
        items[#items + 1] = { kind = "tag", u = u, v = v, text = "炭火烤炉", accent = C_RED }
    end
    -- 装盘位（A/B/C 三个装盘位中间）
    u, v = ProjectPoint(PASS_X[2], TIER_TOP + 0.048 + 0.42, PASS_Z)
    if u ~= nil and v ~= nil then
        items[#items + 1] = { kind = "tag", u = u, v = v, text = "装盘位", accent = C_AMBER }
    end
    -- 干净备用餐盘摞（实时显示有限餐盘余量；用光时变红提醒洗碗）
    u, v = ProjectPoint(FrontBBQProps.CLEAN_STACK_X, TIER_TOP + 0.36, FrontBBQProps.CLEAN_STACK_Z)
    if u ~= nil and v ~= nil then
        local ps = FrontBBQ._ext.plateStock
        local c, tot = ps.GetCleanCount(), ps.GetTotal()
        local txt = (c <= 0) and string.format("净盘 0/%d · 去洗碗!", tot)
            or string.format("净盘 %d/%d", c, tot)
        local acc = (c <= 0) and C_RED or ((c == 1) and C_AMBER or C_GREEN)
        items[#items + 1] = { kind = "tag", u = u, v = v, text = txt, accent = acc }
    end
    -- 取餐口（A/B/C 三个取餐口中间，高于餐盘提醒气泡）
    u, v = ProjectPoint(BAY_X[2], 2.55, BAY_Z + 0.25)
    if u ~= nil and v ~= nil then
        items[#items + 1] = { kind = "tag", u = u, v = v, text = "取餐口", accent = C_AMBER }
    end
    -- 酒水台（4 个酒水台中间，高于接酒/倒酒气泡）
    local drinkMidX = (DRINK_X[1] + DRINK_X[#DRINK_X]) * 0.5
    u, v = ProjectPoint(drinkMidX, DRINK_TOP + 0.85, DRINK_Z + 0.02)
    if u ~= nil and v ~= nil then
        items[#items + 1] = { kind = "tag", u = u, v = v, text = "酒水台", accent = C_AMBER }
    end
    -- 开烤光圈
    u, v = ProjectPoint(START_X, FLOOR_Y + 1.05, START_Z)
    if u ~= nil and v ~= nil then
        items[#items + 1] = { kind = "tag", u = u, v = v, text = "开烤光圈", accent = C_AMBER }
    end
    -- 餐盘回收台
    u, v = ProjectPoint(FrontBBQProps.TRAY_RETURN_X, FrontBBQProps.TRAY_RETURN_TOP + 0.55, FrontBBQProps.TRAY_RETURN_Z)
    if u ~= nil and v ~= nil then
        local dirtyN = (FrontBBQ._ext.getReturnedCount ~= nil) and FrontBBQ._ext.getReturnedCount() or 0
        local retText = (dirtyN > 0) and string.format("餐盘回收台 · %d 只待洗", dirtyN) or "餐盘回收台"
        items[#items + 1] = { kind = "tag", u = u, v = v, text = retText, accent = C_AMBER }
    end
    return items
end

local function BuildMarkers()
    local items = FrontBBQ.StationLabels()
    if mode_ == "playing" or mode_ == "ending" then
        -- 炉位浮标
        for i = 1, SLOT_COUNT do
            local slot = slots_[i]
            local isTarget = (target_ ~= nil and target_.kind == "slot" and target_.index == i)
            if slot.state == "cooking" and slot.kind ~= nil then
                local u, v = ProjectPoint(SLOT_X[i], GRILL_Y + 0.24, SLOT_Z - 0.02)
                if u ~= nil and v ~= nil then
                    local kd = KINDS[slot.kind]
                    local dur = (slot.stage == 1) and kd.t1 or kd.t2
                    local z0 = (slot.stage == 1) and kd.f0 or kd.p0
                    local z1 = (slot.stage == 1) and kd.f1 or kd.p1
                    local grace = slot.t >= dur
                    local inZone = slot.t >= z0 * dur and slot.t <= z1 * dur
                    local late = slot.t > z1 * dur
                    local state = "cook"
                    local status = ""
                    if grace then
                        state = "grace"
                        status = string.format("快焦了！%.1fs", math.max(0.0, dur + GRACE - slot.t))
                    elseif inZone then
                        state = (slot.stage == 1) and "flip" or "pull"
                        status = (slot.stage == 1) and "翻面窗口！" or "起串窗口！"
                    elseif late then
                        state = "cook"
                        status = (slot.stage == 1) and "偏晚 · 可翻面" or "偏晚 · 可起串"
                    else
                        status = string.format("再烤 %.1fs", math.max(0.0, z0 * dur - slot.t))
                    end
                    local batchCount = slot.count or 1
                    local batchName = (batchCount > 1) and (kd.name .. "×" .. batchCount) or kd.name
                    items[#items + 1] = {
                        kind = "chip", u = u, v = v, lane = slot.lane, laneLetter = LANE_LETTERS[slot.lane],
                        name = batchName, stage = (slot.stage == 1) and "第一面" or "第二面",
                        prog = Clamp(slot.t / dur, 0.0, 1.0), z0 = z0, z1 = z1,
                        state = state, status = status, target = isTarget,
                    }
                end
            elseif slot.state == "empty" and isTarget then
                local u, v = ProjectPoint(SLOT_X[i], GRILL_Y + 0.24, SLOT_Z - 0.02)
                if u ~= nil and v ~= nil then
                    items[#items + 1] = { kind = "chip", u = u, v = v, state = "empty", target = true }
                end
            end
        end
        -- 酒水台提示：有单可接 / 正在倒酒 / 洒了清理 / 当前选中的台位
        for i = 1, #drinkStations_ do
            local station = drinkStations_[i]
            local dd = DRINK_DEFS[station.kind]
            local isTarget = (target_ ~= nil and target_.kind == "drink" and target_.index == i)
            local text, style, laneIdx = nil, "dark", 2
            if station.state == "pouring" then
                local tk = station.ticketId and ticketById_[station.ticketId] or nil
                if tk ~= nil then laneIdx = tk.lane end
                local inZone = station.t >= dd.p0 * dd.dur and station.t <= dd.p1 * dd.dur
                local grace = station.t >= dd.dur
                if grace then
                    text = string.format("%s 快洒了！", dd.short)
                elseif inZone then
                    text = string.format("%s 倒酒窗口！", dd.short)
                else
                    text = string.format("%s 倒酒中%s", dd.short,
                        tk and string.format(" · %02d号", tk.id) or "")
                end
            elseif station.state == "spilled" then
                text = string.format("%s 洒了，清理中", dd.short)
            else
                local tk = PeekDrinkTicket(i)
                if tk ~= nil then
                    laneIdx = tk.lane
                    text = string.format("接酒 · %02d号 %s", tk.id, dd.short)
                    style = "cream"
                elseif isTarget then
                    text = string.format("%s ¥%d · 暂无单", dd.short, dd.price)
                end
            end
            if text ~= nil then
                local u, v = ProjectPoint(DRINK_X[i], DRINK_TOP + 0.62, DRINK_Z + 0.02)
                if u ~= nil and v ~= nil then
                    items[#items + 1] = { kind = "bubble", u = u, v = v, text = text, lane = laneIdx, style = style }
                end
            end
        end
        -- 顾客气泡
        for l = 1, 3 do
            local t = laneTickets_[l]
            if t ~= nil then
                local text = nil
                if t.custState == "waiting" or t.custState == "seated" then
                    local _, shortSeat = FrontBBQ._ext.delivery.SeatLabels(t.seatIsTable, t.seatX, t.seatZ, t.seat)
                    if carriedTicket_ == t.id then
                        text = t.seatIsTable
                            and string.format("端到这里！%02d号(%s)", t.id, shortSeat)
                            or string.format("直接递我！%02d号", t.id)
                    elseif t.patience / t.patienceMax < 0.25 then
                        text = "还要多久呀…"
                    else
                        text = string.format("%02d号·%s等餐", t.id, shortSeat)
                    end
                elseif t.custState == "toBay" or t.custState == "standup" then
                    text = t.confused and "我的餐呢？" or string.format("%02d号 · 来取餐", t.id)
                elseif t.custState == "pickup" then
                    text = "谢谢！"
                elseif t.custState == "confused" then
                    text = "？ 我的餐呢"
                end
                if text ~= nil then
                    local h = FrontBBQProps.CustomerHeight(t.gender)
                    -- 坐下时头部更低，气泡跟着往下收一点
                    local bubbleH = h * (1.0 - 0.18 * (t.sitAmt or 0.0))
                    local u, v = ProjectPoint(t.cx, t.cy + bubbleH + 0.26, t.cz)
                    if u ~= nil and v ~= nil then
                        items[#items + 1] = { kind = "bubble", u = u, v = v, text = text, lane = t.lane, style = "cream" }
                    end
                end
            end
        end
        -- 返回出口的顾客气泡
        for _, r in ipairs(returning_) do
            if r.bubbleT > 0.0 then
                local h = FrontBBQProps.CustomerHeight(r.gender)
                local u, v = ProjectPoint(r.x, r.y + h + 0.26, r.z)
                if u ~= nil and v ~= nil then
                    items[#items + 1] = { kind = "bubble", u = u, v = v, text = r.bubble, lane = r.lane, style = "cream" }
                end
            end
        end
        -- 端回座位 / 吃完起身收盘的顾客气泡（正在吃饭的顾客改为头顶精致圆形进度环，见 appendEatingRings）
        for _, d in ipairs(diners_) do
            local text = nil
            if d.state == "toSeat" then
                text = string.format("%02d号 · 端去慢慢吃", d.id)
            elseif d.state == "toReturn" then
                text = string.format("%02d号 · 端盘去回收台", d.id)
            elseif d.state == "standup" then
                text = "吃完了，收餐盘"
            end
            if text ~= nil then
                local h = FrontBBQProps.CustomerHeight(d.gender)
                local bubbleH = h * (1.0 - 0.18 * (d.sitAmt or 0.0))
                local u, v = ProjectPoint(d.x, d.y + bubbleH + 0.26, d.z)
                if u ~= nil and v ~= nil then
                    items[#items + 1] = { kind = "bubble", u = u, v = v, text = text, lane = d.lane, style = "cream" }
                end
            end
        end
        -- 取餐口提醒
        for bay = 1, 3 do
            local bid = bayTray_[bay]
            if bid ~= nil then
                local t = ticketById_[bid]
                if t ~= nil and not (t.lane == bay and (t.called or t.confused)) then
                    local u, v = ProjectPoint(BAY_X[bay], 2.28, BAY_Z + 0.25)
                    if u ~= nil and v ~= nil then
                        local text
                        if t.lane ~= bay then
                            text = string.format("%s口放错！%02d号→%s口", LANE_LETTERS[bay], t.id, LANE_LETTERS[t.lane])
                        else
                            text = string.format("%s口 · %02d号待按铃", LANE_LETTERS[bay], t.id)
                        end
                        items[#items + 1] = { kind = "bubble", u = u, v = v, text = text, lane = bay, style = "dark" }
                    end
                end
            end
        end
    elseif mode_ == "idle" and IsBehindBar(lastPx_, lastPz_) and not InStartZone(lastPx_, lastPz_) then
        local u, v = ProjectPoint(START_X, FLOOR_Y + 1.05, START_Z)
        if u ~= nil and v ~= nil then
            items[#items + 1] = { kind = "bubble", u = u, v = v, text = "站进光圈 · 按 E 开烤", lane = 2, style = "dark" }
        end
    end
    -- 下一步指引：屏幕中央方向箭头，指向“做完当前操作后下一步该去的地方”
    local gKind, gIdx = "none", 0
    if mode_ == "playing" then
        gKind, gIdx = NextGuideTarget()
    elseif mode_ == "idle" and (NearBar(lastPx_, lastPz_) or IsBehindBar(lastPx_, lastPz_)) then
        gKind, gIdx = "start", 0
    end
    local gx, gz, gLabel = GuideArrowTarget(gKind, gIdx)
    local arrowShown = false
    if gx ~= nil and gz ~= nil then
        local dx, dz = gx - lastPx_, gz - lastPz_
        local dist = math.sqrt(dx * dx + dz * dz)
        if dist >= 0.35 then
            local yaw = Player.GetYaw()
            local fx, fz = -math.sin(yaw), -math.cos(yaw)
            -- 与 Player.Update 的相机右向量保持一致（左手系朝 -Z 时屏幕右 = -X）
            local rx, rz = -math.cos(yaw), math.sin(yaw)
            local fwdComp = dx * fx + dz * fz
            local rightComp = dx * rx + dz * rz
            local angle = math.atan2(rightComp, fwdComp)
            CookingHUD.SetArrow(true, 0.5, 0.5, angle, false, gLabel, dist)
            arrowShown = true
        end
    end
    if not arrowShown then
        CookingHUD.SetArrow(false, 0.5, 0.5, 0.0, false, "", 0.0)
    end
    FrontBBQ._ext.appendEatingRings(items)
    FrontBBQHUD.SetMarkers(items)
end

--- 将全店所有正在吃饭的顾客（前台烧烤在座吃饭 + 堂食热菜在座吃饭）的头顶圆形吃饭进度环投影并追加到 markers 列表
---@param items table[]
function FrontBBQ._ext.appendEatingRings(items)
    for _, d in ipairs(diners_) do
        if d.state == "eating" then
            local h = FrontBBQProps.CustomerHeight(d.gender)
            local headH = h * (1.0 - 0.18 * (d.sitAmt or 0.0))
            local u, v = ProjectPoint(d.x, d.y + headH + 0.28, d.z)
            if u ~= nil and v ~= nil then
                items[#items + 1] = {
                    kind = "eatRing",
                    u = u,
                    v = v,
                    progress = Clamp(1.0 - (d.eatT / DINER_EAT_TIME), 0.0, 1.0),
                    remainSec = math.max(1, math.ceil(d.eatT)),
                }
            end
        end
    end
    if FrontBBQ._ext.getExtraEatingMarkers ~= nil then
        local extra = FrontBBQ._ext.getExtraEatingMarkers()
        if extra ~= nil then
            for _, em in ipairs(extra) do
                local u, v = ProjectPoint(em.x, em.y, em.z)
                if u ~= nil and v ~= nil then
                    items[#items + 1] = {
                        kind = "eatRing",
                        u = u,
                        v = v,
                        progress = Clamp(em.progress or 0.0, 0.0, 1.0),
                        remainSec = math.max(1, math.ceil(em.remainSec or 1)),
                    }
                end
            end
        end
    end
    if FrontBBQ._ext.getStaffMarkers ~= nil then
        local smList = FrontBBQ._ext.getStaffMarkers()
        if smList ~= nil then
            for _, sm in ipairs(smList) do
                local u, v = ProjectPoint(sm.x, sm.y, sm.z)
                if u ~= nil and v ~= nil then
                    if sm.kind == "eatRing" then
                        items[#items + 1] = {
                            kind = "eatRing",
                            u = u,
                            v = v,
                            progress = Clamp(sm.progress or 0.0, 0.0, 1.0),
                            remainSec = math.max(1, math.ceil(sm.remainSec or 1)),
                        }
                    else
                        items[#items + 1] = {
                            kind = "bubble",
                            u = u,
                            v = v,
                            text = sm.text or "",
                            lane = sm.lane or 2,
                            style = sm.style or "cream",
                        }
                    end
                end
            end
        end
    end
end

local function UpdateHUD(dt)
    local nightNum = (FrontBBQ._ext.economy ~= nil and FrontBBQ._ext.economy.GetDay ~= nil)
        and FrontBBQ._ext.economy.GetDay() or 1
    -- 未开班时实时读取装修后的最新客流配额，装修完立即可见本晚客流增长
    if mode_ == "idle" then
        local q = FrontBBQ._ext.resolveQuota()
        if q ~= FrontBBQ._ext.nightQuota then
            FrontBBQ._ext.nightQuota = q
            FrontBBQ._ext.nightTargetRev = FrontBBQ._ext.calcTargetRev(q)
            FrontBBQ.TARGET_REVENUE = FrontBBQ._ext.nightTargetRev
        end
    end
    local quota = FrontBBQ._ext.nightQuota or TARGET_SERVED
    local targetRev = FrontBBQ._ext.nightTargetRev or FrontBBQ.TARGET_REVENUE
    local remainSec = (mode_ == "playing" or mode_ == "ending" or mode_ == "summary")
        and FrontBBQ._ext.nightRemaining or FrontBBQ._ext.nightDuration

    local inKitchen = lastPx_ > 6.2 and lastPx_ < 12.3 and lastPz_ > -10.1 and lastPz_ < -4.1
    local show = (not FrontBBQ._ext.externalCarry) and (not inKitchen)
        and ((mode_ ~= "idle") or NearBar(lastPx_, lastPz_))
    if show then
        CookingHUD.SetGroupVisible(false)
        CookingHUD.SetArrow(false, 0.5, 0.5, 0.0, false, "", 0.0)
    elseif prevShowBBQ_ then
        CookingHUD.SetGroupVisible(true)
    end
    prevShowBBQ_ = show
    FrontBBQHUD.SetVisible(show)
    -- 游戏内右上角始终显示「每晚营业 30:00 倒计时」紧凑胶囊（首页/弹窗/楼上由 Overlay 整体隐藏）
    FrontBBQHUD.SetNightTimer(true, nightNum, remainSec, mode_ == "playing", quota)
    if show then
        FrontBBQHUD.SetStats(served_, quota, coins_, reputation_, targetRev, nightNum)
        if mode_ == "playing" then
            local cards = {}
            for l = 1, 3 do
                local t = laneTickets_[l]
                if t ~= nil then
                    local hl = (target_ ~= nil and target_.ticket == t)
                    cards[l] = TicketCardData(t, hl)
                end
            end
            FrontBBQHUD.SetTickets(cards)

            -- 目标火候条
            if target_ ~= nil and target_.kind == "slot" then
                local slot = slots_[target_.index]
                if slot.state == "cooking" and slot.kind ~= nil then
                    local kd = KINDS[slot.kind]
                    local stage = slot.stage
                    local dur = (stage == 1) and kd.t1 or kd.t2
                    local z0 = (stage == 1) and kd.f0 or kd.p0
                    local z1 = (stage == 1) and kd.f1 or kd.p1
                    local grace = slot.t >= dur
                    local late = slot.t > z1 * dur
                    local tk = ticketById_[slot.ticketId]
                    local title = string.format("%02d 号 · %s · %s", tk and tk.id or 0, kd.name,
                        (stage == 1) and "第一面" or "第二面")
                    local tag, tagColor
                    if grace then
                        tag, tagColor = "宽限！", C_RED
                    elseif stage == 2 and slot.perfectFlip and slot.t <= z1 * dur then
                        tag, tagColor = "完美翻面 ✓ · 可完美起串", C_AMBER
                    elseif stage == 2 and not slot.perfectFlip and slot.t <= z1 * dur then
                        tag, tagColor = "可起串（普通）", C_AMBER
                    elseif slot.t < z0 * dur then
                        tag, tagColor = (stage == 1) and "翻面区未到" or "起串区未到", C_MUTED
                    else
                        tag, tagColor = (stage == 1) and "翻面窗口" or "起串窗口", C_GREEN
                    end
                    local hint = (stage == 1) and "绿区内按 E 翻面；条末后 1.2 秒内可补救" or "金区内按 E 起串；拖过宽限会焦"
                    FrontBBQHUD.SetGauge(true, title, hint, tag, Clamp(slot.t / dur, 0.0, 1.0), z0, z1, stage, grace, late, tagColor)
                else
                    FrontBBQHUD.SetGauge(false, "", "", "", 0, 0, 0, 1, false, false)
                end
            elseif target_ ~= nil and target_.kind == "drink" then
                local station = drinkStations_[target_.index]
                if station ~= nil and station.state == "pouring" then
                    local dd = DRINK_DEFS[station.kind]
                    local tk = station.ticketId and ticketById_[station.ticketId] or nil
                    local grace = station.t >= dd.dur
                    local late = station.t > dd.p1 * dd.dur
                    local title = string.format("%02d 号 · %s · 倒酒中", tk and tk.id or 0, dd.name)
                    local tag, tagColor
                    if grace then
                        tag, tagColor = "快洒了！", C_RED
                    elseif station.t < dd.p0 * dd.dur then
                        tag, tagColor = "还没倒满", C_MUTED
                    else
                        tag, tagColor = "倒酒窗口", C_GREEN
                    end
                    local hint = "绿区内按 E 停手；拖过宽限会洒掉重来"
                    FrontBBQHUD.SetGauge(true, title, hint, tag, Clamp(station.t / dd.dur, 0.0, 1.0),
                        dd.p0, dd.p1, 1, grace, late, tagColor)
                else
                    FrontBBQHUD.SetGauge(false, "", "", "", 0, 0, 0, 1, false, false)
                end
            else
                FrontBBQHUD.SetGauge(false, "", "", "", 0, 0, 0, 1, false, false)
            end
            UpdateGuide()
            BuildMarkers()
        else
            FrontBBQHUD.SetTickets({})
            FrontBBQHUD.SetGauge(false, "", "", "", 0, 0, 0, 1, false, false)
            if mode_ == "ending" or mode_ == "summary" then
                local stItems = FrontBBQ.StationLabels()
                FrontBBQ._ext.appendEatingRings(stItems)
                FrontBBQHUD.SetMarkers(stItems)
                UpdateGuide()
            else
                UpdateGuide()
                BuildMarkers()
            end
        end
    else
        -- 远离吧台时 HUD 面板收起，但摆位总体标签与全店吃饭顾客头顶圆形进度环始终显示
        local stItems = FrontBBQ.StationLabels()
        FrontBBQ._ext.appendEatingRings(stItems)
        FrontBBQHUD.SetMarkers(stItems)
    end
    -- 营业中 HouseScene 会跳过 Cooking.Update，这里补一次让屏幕中央方向箭头保持脉动
    if mode_ ~= "idle" then
        CookingHUD.Update(dt)
    end
    FrontBBQHUD.Update(dt)
end

-- ===== 结账单与账本记录生成 =====
---@return table summary
---@return NightLedgerRecord record
local function BuildSummaryAndRecord()
    local quota = FrontBBQ._ext.nightQuota or TARGET_SERVED
    local targetRev = math.max(1, FrontBBQ._ext.nightTargetRev or FrontBBQ.TARGET_REVENUE)
    local nightNum = (FrontBBQ._ext.economy ~= nil and FrontBBQ._ext.economy.GetDay ~= nil)
        and FrontBBQ._ext.economy.GetDay() or 1
    local elapsedSec = math.min(math.floor(FrontBBQ._ext.nightDuration), math.floor(FrontBBQ._ext.nightElapsed + 0.5))
    local mm = math.floor(elapsedSec / 60)
    local ss = elapsedSec % 60

    local hearts = string.format("%d/3", reputation_)
    local loss = (burntTotal_ + spilledDrinks_) * 2
    local net = math.max(0, coins_ - loss)
    local drinksTotal = perfectDrinks_ + normalDrinks_
    local skewersTotal = perfectTotal_ + normalTotal_ + burntTotal_

    local ratingCode = "C"
    local ratingLabel = "还在练手"
    local ratingFull
    if FrontBBQ._ext.endReason == "reputation" then
        ratingCode = "歇"
        ratingLabel = "提前打烊"
        ratingFull = "提前打烊 · 下次稳住火候"
    elseif net >= math.floor(targetRev * 1.08) then
        ratingCode = "S"
        ratingLabel = "炭火一哥"
        ratingFull = "评级 S · 炭火一哥"
    elseif net >= math.floor(targetRev * 0.90) then
        ratingCode = "A"
        ratingLabel = "熟练烤手"
        ratingFull = "评级 A · 熟练烤手"
    elseif net >= math.floor(targetRev * 0.65) then
        ratingCode = "B"
        ratingLabel = "稳步上手"
        ratingFull = "评级 B · 稳步上手"
    else
        ratingCode = "C"
        ratingLabel = "先稳火候"
        ratingFull = "评级 C · 先把串烤熟"
    end

    local subtitle
    if FrontBBQ._ext.endReason == "timeout" then
        subtitle = string.format("第 %d 晚 30:00 营业时间到！今晚共接待 %d/%d 位顾客，已自动记入店长账本", nightNum, served_, quota)
    elseif FrontBBQ._ext.endReason == "reputation" then
        subtitle = string.format("第 %d 晚口碑耗尽提前打烊，账单已记入首页【店长账本】", nightNum)
    else
        subtitle = string.format("第 %d 晚 %d/%d 位顾客全部接待完成，本晚数据已记入【店长账本】", nightNum, served_, quota)
    end

    local body = string.format(
        "接待顾客 %d / %d 位    净营业额 ¥%d    用时 %02d:%02d\n完美串 %d    普通串 %d    焦串 %d\n酒水 %d 杯（完美 %d）  洒酒 %d 次\n剩余口碑 %s    放错口 %d 次    损耗 -¥%d",
        served_, quota, net, mm, ss, perfectTotal_, normalTotal_, burntTotal_,
        drinksTotal, perfectDrinks_, spilledDrinks_, hearts, wrongCount_, loss)

    local floors, charm = 2, 0
    if FrontBBQ._ext.getShopMeta ~= nil then
        floors, charm = FrontBBQ._ext.getShopMeta()
    end

    local record = {
        night = nightNum,
        revenue = net,
        grossRevenue = coins_,
        loss = loss,
        served = served_,
        left = FrontBBQ._ext.leftCount or 0,
        quota = quota,
        perfectSkewers = perfectTotal_,
        totalSkewers = skewersTotal,
        drinksServed = drinksTotal,
        reputation = reputation_,
        durationSec = elapsedSec,
        floors = floors or 2,
        charm = charm or 0,
        rating = ratingCode,
        ratingText = ratingLabel,
        endReason = FrontBBQ._ext.endReason or "completed",
    }

    local summary = {
        success = shiftSuccess_,
        subtitle = subtitle,
        body = body,
        rating = ratingFull,
    }
    return summary, record
end

local function FrameUpdate(dt)
    time_ = time_ + dt
    sizzleCooldown_ = math.max(0.0, sizzleCooldown_ - dt)

    if mode_ == "playing" then
        -- 每晚 30 分钟营业倒计时（30:00 → 00:00）
        FrontBBQ._ext.nightElapsed = FrontBBQ._ext.nightElapsed + dt
        FrontBBQ._ext.nightRemaining = math.max(0.0, FrontBBQ._ext.nightDuration - FrontBBQ._ext.nightElapsed)
        if FrontBBQ._ext.nightRemaining <= 0.0 then
            FrontBBQ._ext.endReason = "timeout"
            shiftSuccess_ = (served_ > 0)
            mode_ = "ending"
            endTimer_ = GAME_OVER_DELAY
            Say("30 分钟打烊时间到！正在结算今晚营业账单…", 2.6, C_AMBER)
        end

        -- 按当晚固定客流配额依次出票（最多同时 3 位点单）
        local active = 0
        for l = 1, 3 do if laneTickets_[l] ~= nil then active = active + 1 end end
        local quota = FrontBBQ._ext.nightQuota or TARGET_SERVED
        if mode_ == "playing" and nextOrder_ <= quota and active < MAX_ACTIVE then
            spawnTimer_ = spawnTimer_ - dt
            if spawnTimer_ <= 0.0 then
                if SpawnTicket(nextOrder_) then
                    nextOrder_ = nextOrder_ + 1
                end
                spawnTimer_ = 4.0
            end
        end
        -- 活动订单更新（快照防止中途删除）
        local list = {}
        for l = 1, 3 do
            local t = laneTickets_[l]
            if t ~= nil then list[#list + 1] = t end
        end
        for _, t in ipairs(list) do
            if ticketById_[t.id] ~= nil then
                UpdateTicket(t, dt)
            end
        end
        UpdateSlots(dt)
        UpdateDrinkStations(dt)
        for l = 1, 3 do
            local t = laneTickets_[l]
            if t ~= nil and ticketById_[t.id] ~= nil then
                UpdateCustomerVisual(t, dt)
            end
        end
        -- 酒水台状态灯条
        for i = 1, #drinkStations_ do
            local station = drinkStations_[i]
            local pulse = 0.72 + 0.28 * math.sin(time_ * 6.0)
            if station.state == "pouring" then
                local dd = DRINK_DEFS[station.kind]
                local grace = station.t >= dd.dur
                local inZone = station.t >= dd.p0 * dd.dur and station.t <= dd.p1 * dd.dur
                if grace then
                    FrontBBQProps.SetDrinkGlow(i, 1.0, 0.22, 0.16, 1.1)
                elseif inZone then
                    FrontBBQProps.SetDrinkGlow(i, 0.42, 0.92, 0.48, 1.1 * pulse)
                else
                    FrontBBQProps.SetDrinkGlow(i, 0.95, 0.72, 0.30, 0.85 * pulse)
                end
            elseif station.state == "spilled" then
                FrontBBQProps.SetDrinkGlow(i, 1.0, 0.20, 0.14, 1.0)
            elseif PeekDrinkTicket(i) ~= nil then
                FrontBBQProps.SetDrinkGlow(i, 0.95, 0.72, 0.30, 0.85 * pulse)
            else
                FrontBBQProps.SetDrinkGlow(i, 0.45, 0.36, 0.24, 0.16)
            end
        end
        -- 取餐口灯带
        for bay = 1, 3 do
            local bid = bayTray_[bay]
            if bid ~= nil then
                local t = ticketById_[bid]
                local pulse = 0.82 + 0.18 * math.sin(time_ * 5.0)
                if t == nil then
                    FrontBBQProps.SetBayGlow(bay, 0.45, 0.36, 0.24, 0.16)
                elseif t.lane ~= bay then
                    FrontBBQProps.SetBayGlow(bay, 1.0, 0.25, 0.16, 1.0 * pulse)
                elseif t.called then
                    FrontBBQProps.SetBayGlow(bay, 0.42, 0.85, 0.46, 1.05)
                else
                    FrontBBQProps.SetBayGlow(bay, LANE_RGB[bay][1], LANE_RGB[bay][2], LANE_RGB[bay][3], 1.0 * pulse)
                end
            else
                local tk = laneTickets_[bay]
                if tk ~= nil and tk.trayLoc ~= "bay" then
                    FrontBBQProps.SetBayGlow(bay, LANE_RGB[bay][1] * 0.6, LANE_RGB[bay][2] * 0.6, LANE_RGB[bay][3] * 0.6, 0.28)
                elseif tk == nil then
                    FrontBBQProps.SetBayGlow(bay, 0.50, 0.38, 0.22, 0.12)
                end
            end
        end
    elseif mode_ == "ending" then
        endTimer_ = endTimer_ - dt
        if endTimer_ <= 0.0 then
            mode_ = "summary"
            HideActionButton()
            local summary, record = BuildSummaryAndRecord()
            if not FrontBBQ._ext.nightRecorded then
                FrontBBQ._ext.nightRecorded = true
                if FrontBBQ._ext.economy ~= nil then
                    if FrontBBQ._ext.economy.RecordNightReport ~= nil then
                        FrontBBQ._ext.economy.RecordNightReport(record)
                    end
                    FrontBBQ._ext.economy.AdvanceDay()
                end
            end
            FrontBBQHUD.ShowSummary(summary)
            print(string.format("[FrontBBQ] 第 %d 晚打烊：接待 %d/%d，净营业额 %d，用时 %ds，口碑 %d，原因=%s",
                record.night, record.served, record.quota, record.revenue, record.durationSec,
                reputation_, tostring(record.endReason)))
        end
    end

    UpdateReturning(dt)
    UpdateDiners(dt)
    -- 手持烧烤餐盘实时步态轻晃（位于相机正前方，走出吧台送下面圆桌时沉浸感拉满！）
    if carriedTicket_ ~= nil and cameraNode_ ~= nil then
        local ct = ticketById_[carriedTicket_]
        if ct ~= nil and ct.trayLoc == "carried" then
            local trayNode = FrontBBQProps.GetTrayNode(ct.lane)
            FrontBBQ._ext.delivery.UpdateHandPose(trayNode, cameraNode_, lastPx_, lastPz_, dt)
        end
    end
    for bay = 1, 3 do
        if bellBounce_[bay] > 0.0 then
            bellBounce_[bay] = bellBounce_[bay] + dt * 4.0
            if bellBounce_[bay] >= 1.0 then bellBounce_[bay] = 0.0 end
            FrontBBQProps.SetBellBounce(bay, bellBounce_[bay])
        end
    end
    FrontBBQProps.UpdateAmbient(time_)
end

-- ===== 动作按钮样式（沿用后厨琥珀圆钮，增加放错警告红 / 禁用灰）=====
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
        local enabled = not self.softDisabled
        local warning = self.warning == true
        -- 动漫画风：高饱和糖果色 + 深靛粗描边 + 硬投影 + 白色高光
        local c1 = { 255, 222, 104 }
        local c2 = { 250, 150, 48 }
        local ring = { 36, 28, 62 }
        if warning then
            c1 = { 255, 128, 120 }
            c2 = { 226, 62, 82 }
        elseif not enabled then
            c1 = { 206, 198, 222 }
            c2 = { 150, 140, 174 }
        end
        local sink = pressed and 3 or 0
        -- 漫画硬投影
        nvgBeginPath(ctx)
        nvgCircle(ctx, x + 5, y + 6, r)
        nvgFillColor(ctx, nvgRGBA(ring[1], ring[2], ring[3], math.floor(alpha * 0.42)))
        nvgFill(ctx)
        -- 外圈深靛粗描边
        nvgBeginPath(ctx)
        nvgCircle(ctx, x, y + sink, r + 6)
        nvgFillColor(ctx, nvgRGBA(ring[1], ring[2], ring[3], alpha))
        nvgFill(ctx)
        -- 主体渐变
        local grad = nvgLinearGradient(ctx, x, y - r + sink, x, y + r + sink,
            nvgRGBA(c1[1], c1[2], c1[3], alpha), nvgRGBA(c2[1], c2[2], c2[3], alpha))
        nvgBeginPath(ctx)
        nvgCircle(ctx, x, y + sink, r)
        nvgFillPaint(ctx, grad)
        nvgFill(ctx)
        -- 顶部白色高光弧 + 高光点
        nvgBeginPath(ctx)
        nvgArc(ctx, x, y + sink, r * 0.78, -math.pi * 0.88, -math.pi * 0.25, NVG_CW)
        nvgStrokeColor(ctx, nvgRGBA(255, 255, 255, enabled and 170 or 70))
        nvgStrokeWidth(ctx, r * 0.10)
        nvgStroke(ctx)
        nvgBeginPath(ctx)
        nvgCircle(ctx, x - r * 0.42, y + sink - r * 0.48, r * 0.075)
        nvgFillColor(ctx, nvgRGBA(255, 255, 255, enabled and 200 or 80))
        nvgFill(ctx)
        -- 内圈亮边
        nvgBeginPath(ctx)
        nvgCircle(ctx, x, y + sink, r - 5)
        nvgStrokeColor(ctx, nvgRGBA(255, 255, 255, enabled and 95 or 40))
        nvgStrokeWidth(ctx, 2.5)
        nvgStroke(ctx)
        -- 粗描边白字
        nvgFontFace(ctx, "vcfont")
        local label = self.label or "操作"
        local baseSize = r * 0.46
        nvgFontSize(ctx, baseSize)
        local _, bounds = nvgTextBounds(ctx, 0, 0, label, nil)
        local textW = bounds and (bounds[3] - bounds[1]) or 0
        if textW > r * 1.55 then
            nvgFontSize(ctx, baseSize * (r * 1.55 / textW))
        end
        nvgTextAlign(ctx, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
        local sw = math.max(2.5, r * 0.055)
        nvgFillColor(ctx, nvgRGBA(ring[1], ring[2], ring[3], alpha))
        for i = 1, 8 do
            local a = (i - 1) * math.pi / 4
            nvgText(ctx, x + math.cos(a) * sw, y + sink - 1 + math.sin(a) * sw, label, nil)
        end
        nvgFillColor(ctx, nvgRGBA(255, 255, 255, alpha))
        nvgText(ctx, x, y + sink - 1, label, nil)
    end
end

-- ===== 操作自动聚焦：按下操作按钮后才聚焦到操作点 =====
---@param t BBQTarget|nil
---@return Vector3|nil
Focus.pointFor = function(t)
    if t == nil or t.action == nil or not t.enabled then return nil end
    if t.kind == "start" then
        -- 开烤光圈：看向烤炉，开烤后马上要操作
        return Vector3(START_X, GRILL_Y + 0.08, SLOT_Z)
    elseif t.kind == "box" then
        return Vector3(RAW_X[t.index], TIER_TOP + 0.26, RAW_Z)
    elseif t.kind == "slot" then
        return Vector3(SLOT_X[t.index], GRILL_Y + 0.05, SLOT_Z)
    elseif t.kind == "pass" then
        return Vector3(PASS_X[t.index], TIER_TOP + 0.07, PASS_Z)
    elseif t.kind == "bay" then
        return Vector3(BAY_X[t.index], BAY_TOP + 0.12, BAY_Z)
    elseif t.kind == "drink" then
        return Vector3(DRINK_X[t.index], DRINK_TOP + 0.13, DRINK_Z + 0.06)
    end
    return nil
end

local function UpdateFocus(dt)
    -- 玩家拖动视角取消了软聚焦：同步清掉前台聚焦状态
    if Focus.applied and not Player.HasFocus() then
        Focus.holdT = 0.0
        Focus.owned = false
        Focus.applied = false
        Focus.point = nil
        Focus.key = nil
    end
    Focus.holdT = math.max(0.0, Focus.holdT - dt)
    -- 玩家一旦走开或目标切走，立刻取消聚焦，避免镜头跟着人转
    local moved = math.abs(lastPx_ - Focus.anchorX) + math.abs(lastPz_ - Focus.anchorZ) > 0.28
    local matches
    if Focus.key == "start:0" then
        matches = InStartZone(lastPx_, lastPz_)
    else
        matches = Focus.key ~= nil and target_ ~= nil and target_.kind ~= "none"
            and string.format("%s:%d", tostring(target_.kind), target_.index or 0) == Focus.key
    end
    if Focus.holdT > 0.0 and (moved or not matches) then
        Focus.holdT = 0.0
    end
    local pt = nil
    if Focus.holdT > 0.0 then
        pt = Focus.point
    elseif Focus.owned and not moved and mode_ == "playing" and target_ ~= nil
        and target_.kind == "drink" and target_.action == "pourStop" then
        -- 倒酒进行中且聚焦未被取消：持续聚焦，直到停手、走开或拖动视角
        pt = Focus.pointFor(target_)
    end
    if pt ~= nil then
        Player.SetFocus(pt, true)
        Focus.owned = true
        Focus.applied = true
    elseif Focus.owned then
        -- 聚焦结束：恢复自由视角；若已走出吧台区域（可能由后厨接管），不强行清空
        if mode_ ~= "idle" or NearBar(lastPx_, lastPz_) then
            Player.SetFocus(nil)
        end
        Focus.owned = false
        Focus.applied = false
        Focus.point = nil
        Focus.key = nil
    end
end

-- ===== 对外接口 =====
--- 暂停/恢复前台烧烤交互与计时（首页全景展示、食材采购弹窗开启时调用）
---@param paused boolean
function FrontBBQ.SetPaused(paused)
    FrontBBQ._ext.paused = paused and true or false
    if FrontBBQ._ext.paused then
        HideActionButton()
        FrontBBQProps.SetSelector(0, 0, 0, 1, 1, false)
    end
end

--- 绑定全店统一经济与库存系统（同时自动驱动 3D 生串盒与酒水台实时库存可视化）
---@param econ table
---@param onNeedRestock? fun(tab: "bbq"|"drink")
function FrontBBQ.SetEconomy(econ, onNeedRestock)
    FrontBBQ._ext.economy = econ
    FrontBBQ._ext.onNeedRestock = onNeedRestock
    if econ ~= nil then
        local function SyncVisuals()
            FrontBBQProps.SyncStockVisuals(econ.GetStock, econ.GetMaxStock)
        end
        SyncVisuals()
        if not FrontBBQ._ext.stockVisualBound and econ.OnChange ~= nil then
            FrontBBQ._ext.stockVisualBound = true
            econ.OnChange(SyncVisuals)
        end
    end
end

---@param dt number
---@param px number
---@param pz number
function FrontBBQ.Update(dt, px, pz)
    lastPx_, lastPz_ = px, pz
    if root_ == nil then
        return
    end
    if FrontBBQ._ext.paused then
        HideActionButton()
        FrontBBQProps.SetSelector(0, 0, 0, 1, 1, false)
        FrontBBQProps.UpdateAmbient(time_)
        return
    end
    FrameUpdate(dt)
    target_ = Evaluate(px, pz)
    if (not FrontBBQ._ext.externalCarry) and target_ ~= nil
        and (target_.kind == "box" or target_.kind == "slot" or target_.kind == "pass"
            or target_.kind == "bay" or target_.kind == "drink") then
        FrontBBQProps.SetSelector(target_.x, target_.y, target_.z, target_.w, target_.d, true)
    else
        FrontBBQProps.SetSelector(0, 0, 0, 1, 1, false)
    end
    UpdateFocus(dt)
    UpdateActionButton()
    UpdateHUD(dt)
end

--- 供输入层 / 自动化测试触发（与右下角按钮等价）
---@return boolean
function FrontBBQ.Press()
    return Press()
end

---@return table
function FrontBBQ.GetState()
    local lanes = {}
    for l = 1, 3 do
        local t = laneTickets_[l]
        if t ~= nil then
            lanes[l] = {
                id = t.id, lane = l, patience = t.patience, complete = t.complete,
                trayLoc = t.trayLoc, trayBay = t.trayBay, called = t.called, confused = t.confused,
                custState = t.custState, done = t.doneCount, total = t.total, heat = t.heat, cold = t.cold,
                seat = t.seat, seatIsTable = t.seatIsTable, seatX = t.seatX, seatZ = t.seatZ,
                drinkDone = t.drinkDone, drinkTotal = t.drinkTotal, drinkKinds = t.drinkKinds,
                doneDrinks = t.doneDrinks, needDrinks = t.needDrinks, perfectDrinks = t.perfectDrinks,
            }
        end
    end
    local slotStates = {}
    for i = 1, SLOT_COUNT do
        local s = slots_[i]
        slotStates[i] = { state = s.state, kind = s.kind, count = s.count, stage = s.stage, t = s.t, ticketId = s.ticketId }
    end
    local stationStates = {}
    for i = 1, #drinkStations_ do
        local s = drinkStations_[i]
        stationStates[i] = { kind = s.kind, state = s.state, ticketId = s.ticketId, t = s.t, spillT = s.spillT }
    end
    local dinerStates = {}
    for i, d in ipairs(diners_) do
        local tp = FrontBBQProps.GetDinerTrayPos(d.trayIndex)
        dinerStates[i] = {
            id = d.id, state = d.state, eatT = d.eatT, x = d.x, z = d.z, y = d.y, yaw = d.yaw, seat = d.seat,
            trayX = tp and tp.x or nil, trayY = tp and tp.y or nil, trayZ = tp and tp.z or nil,
            trayDrinks = d.trayDrinks, trayKinds = d.trayKinds,
        }
    end
    local guideKind, guideIdx = "none", 0
    if mode_ == "playing" then
        guideKind, guideIdx = NextGuideTarget()
    end
    return {
        mode = mode_, served = served_, targetServed = FrontBBQ._ext.nightQuota or TARGET_SERVED,
        coins = coins_, targetRevenue = FrontBBQ._ext.nightTargetRev or FrontBBQ.TARGET_REVENUE, reputation = reputation_,
        nightRemaining = FrontBBQ._ext.nightRemaining, nightDuration = FrontBBQ._ext.nightDuration,
        leftCount = FrontBBQ._ext.leftCount,
        perfect = perfectTotal_, normal = normalTotal_, burnt = burntTotal_, active = lanes,
        perfectDrinks = perfectDrinks_, normalDrinks = normalDrinks_, spilled = spilledDrinks_,
        slots = slotStates, stations = stationStates,
        handCount = HandSkewerCount(), carried = carriedTicket_, bayTray = { bayTray_[1], bayTray_[2], bayTray_[3] },
        diners = dinerStates,
        guide = { kind = guideKind, index = guideIdx },
        target = target_ and { kind = target_.kind, index = target_.index, action = target_.action, label = target_.label, enabled = target_.enabled, warning = target_.warning } or nil,
        nextOrder = nextOrder_, spawnTimer = spawnTimer_,
    }
end

--- 绑定每晚固定客流与店铺装修元数据（每晚顾客人数随装修增加，打烊写入账本）
---@param getNightQuota fun(): integer
---@param getShopMeta fun(): integer, integer
function FrontBBQ.SetNightConfigHooks(getNightQuota, getShopMeta)
    FrontBBQ._ext.getNightQuota = getNightQuota
    FrontBBQ._ext.getShopMeta = getShopMeta
    if mode_ == "idle" then
        local q = FrontBBQ._ext.resolveQuota()
        FrontBBQ._ext.nightQuota = q
        FrontBBQ._ext.nightTargetRev = FrontBBQ._ext.calcTargetRev(q)
        FrontBBQ.TARGET_REVENUE = FrontBBQ._ext.nightTargetRev
    end
end

--- 外部启动本晚营业（供快捷键或测试使用）
function FrontBBQ.BeginShift()
    BeginShift()
end

---@return boolean
function FrontBBQ.IsShiftActive()
    return mode_ == "playing" or mode_ == "ending" or mode_ == "summary"
end

--- 当前玩家手里是否正端着前台烧烤餐盘（用于与后厨/洗碗互斥，外出送圆桌单时不被打断）
---@return boolean
function FrontBBQ.IsCarryingTray()
    return mode_ == "playing" and carriedTicket_ ~= nil and ticketById_[carriedTicket_] ~= nil
end

--- 预留员工传餐接口 1：注册传菜员回调（下方圆桌烧烤单齐单后自动通知员工）
---@param fn (fun(order: { ticketId: integer, lane: integer, seatIdx: integer|nil, seatLabel: string, seatX: number, seatZ: number }))|nil
function FrontBBQ.RegisterStaffDeliveryHook(fn)
    FrontBBQ._ext.delivery.RegisterStaffHook(fn)
end

--- 员工传餐接口 2：查询当前装盘位/自取窗上所有待员工出餐的烧烤订单（前台吧台 + 下方圆桌全支持）
---@return { ticketId: integer, lane: integer, seatIdx: integer|nil, seatIsTable: boolean, seatLabel: string, seatX: number, seatZ: number, trayLoc: string, trayBay: integer|nil }[]
function FrontBBQ.GetPendingStaffDeliveries()
    return FrontBBQ._ext.delivery.ListPendingStaffOrders(laneTickets_)
end

--- 员工传餐接口 2.5：传菜员走到装盘位/自取窗，真实将 3D 烧烤餐盘端到自己双手托盘上（原装盘位餐盘消失防冲突）
---@param ticketId integer
---@return boolean ok
function FrontBBQ.ClaimTrayForStaff(ticketId)
    if mode_ ~= "playing" then
        return false
    end
    local t = ticketById_[ticketId]
    if t == nil or not t.complete then
        return false
    end
    if t.trayLoc ~= "pass" and t.trayLoc ~= "bay" then
        return false
    end
    if t.trayBay ~= nil and bayTray_[t.trayBay] == ticketId then
        bayTray_[t.trayBay] = nil
        FrontBBQProps.SetBayGlow(t.trayBay, 0.45, 0.36, 0.24, 0.16)
        t.trayBay = nil
    end
    t.trayLoc = "staff"
    SyncTray(t)
    return true
end

--- 员工传餐接口 2.6：员工在传餐途中下岗/休息时，将烧烤餐盘安全放回原装盘位（零丢盘零卡单）
---@param ticketId integer
function FrontBBQ.ReleaseStaffTray(ticketId)
    local t = ticketById_[ticketId]
    if t == nil or t.trayLoc ~= "staff" then
        return
    end
    t.trayLoc = "pass"
    SyncTray(t)
end

--- 员工传餐接口 3：由传菜员将指定编号的烧烤订单（前台吧台座或下方圆桌）送到顾客面前并完成结账开吃
---@param ticketId integer
---@param bonusTip? integer 员工升级额外好评小费
---@return boolean ok
function FrontBBQ.DeliverTicketByStaff(ticketId, bonusTip)
    if mode_ ~= "playing" then
        return false
    end
    local t = ticketById_[ticketId]
    if t == nil or not t.complete then
        return false
    end
    if t.trayLoc ~= "staff" and t.trayLoc ~= "pass" and t.trayLoc ~= "bay" then
        return false
    end
    local extra = math.max(0, math.floor(bonusTip or 0))
    if extra > 0 then
        coins_ = coins_ + extra
        if FrontBBQ._ext.economy ~= nil then
            FrontBBQ._ext.economy.AddCoins(extra, false)
        end
    end
    FrontBBQ._ext.completeDirectDelivery(t, true)
    return true
end

--- 查询玩家当前站在吧台酒水台附近时，前台烧烤档口是否正需要该酒水台（倒酒中或有烧烤单点该酒）
---@param px number
---@return boolean
function FrontBBQ.NeedsDrinkAtStation(px)
    if mode_ ~= "playing" or px < -4.70 or px > -2.85 then
        return false
    end
    local idx = NearestIndex(px, DRINK_X)
    local st = drinkStations_[idx]
    if st == nil then
        return false
    end
    if st.state == "pouring" or st.state == "spilled" then
        return true
    end
    return PeekDrinkTicket(idx) ~= nil
end

--- 员工调酒师接口 1：查找当前前台烧烤活跃单中需要倒酒且库存充足的工位与单号
---@return { ticketId: integer, lane: integer, drinkKey: string, drinkName: string, stationIdx: integer, stationX: number }|nil
function FrontBBQ.PeekStaffDrinkTask()
    if mode_ ~= "playing" then
        return nil
    end
    local econ = FrontBBQ._ext.economy
    for i = 1, #drinkStations_ do
        local st = drinkStations_[i]
        if st ~= nil and st.state == "idle" then
            local t = PeekDrinkTicket(i)
            if t ~= nil then
                local hasPlateOk = t.hasPlate or FrontBBQ._ext.plateStock.HasClean()
                local stockOk = (econ == nil) or econ.CanConsume(st.kind, 1)
                if hasPlateOk and stockOk then
                    return {
                        ticketId = t.id,
                        lane = t.lane,
                        drinkKey = st.kind,
                        drinkName = DRINK_DEFS[st.kind].name,
                        stationIdx = i,
                        stationX = DRINK_X[i],
                    }
                end
            end
        end
    end
    return nil
end

--- 员工调酒师接口 2：调酒师为指定烧烤单完成 1 杯完美接酒（消耗真实库存并自动入盘，若齐单立即触发传菜通知！）
---@param ticketId integer
---@param drinkKey string
---@param bonusTip? integer
---@return boolean ok
function FrontBBQ.CompleteStaffDrinkPour(ticketId, drinkKey, bonusTip)
    if mode_ ~= "playing" then
        return false
    end
    local t = ticketById_[ticketId]
    if t == nil then
        return false
    end
    local need = t.needDrinks[drinkKey] or 0
    local done = t.doneDrinks[drinkKey] or 0
    if done >= need then
        return false
    end
    if not FrontBBQ._ext.ensureTicketPlate(t) then
        return false
    end
    local econ = FrontBBQ._ext.economy
    if econ ~= nil then
        if not econ.CanConsume(drinkKey, 1) then
            return false
        end
        econ.Consume(drinkKey, 1)
    end
    t.doneDrinks[drinkKey] = done + 1
    t.drinkDone = t.drinkDone + 1
    t.drinkKinds[#t.drinkKinds + 1] = drinkKey
    t.perfectDrinks = t.perfectDrinks + 1
    if t.trayLoc == "none" then
        t.trayLoc = "pass"
    end
    local extra = math.max(0, math.floor(bonusTip or 0))
    if extra > 0 then
        coins_ = coins_ + extra
        if econ ~= nil then
            econ.AddCoins(extra, false)
        end
    end
    SyncTray(t)
    RefreshComplete(t, true)
    PlayBell()
    if not t.complete then
        Say(string.format("调酒师已配好：%02d 号 %s！", t.id, DRINK_DEFS[drinkKey].name), 1.4, { 178, 138, 255, 255 })
    end
    return true
end

--- 注册员工头顶状态气泡/工作进度环数据源（复用 FrontMarkers 渲染，零额外 UI 开销）
---@param fn (fun(): table[])|nil
function FrontBBQ.SetStaffMarkersProvider(fn)
    FrontBBQ._ext.getStaffMarkers = fn
end

---@return boolean
function FrontBBQ.IsHudVisible()
    return prevShowBBQ_
end

--- 注册顾客归还空餐盘到门口回收台时的回调（与后厨洗碗区联动）
---@param onReturn (fun())|nil
---@param getCount (fun(): integer)|nil
function FrontBBQ.SetDishwashHooks(onReturn, getCount)
    FrontBBQ._ext.onTrayReturned = onReturn
    FrontBBQ._ext.getReturnedCount = getCount
end

--- 注册有限餐盘的脏盘回收与分布查询回调（防丢盘守恒 + 精准缺盘引导）
---@param onRecoverDirty (fun(): boolean)|nil
---@param getDirtySummary (fun(): { tableDirty: integer, returnDirty: integer, carryDirty: integer, sinkDirty: integer, washing: integer })|nil
---@param onStashDirtyCarry? (fun(): integer, string)|nil
function FrontBBQ.SetPlateHooks(onRecoverDirty, getDirtySummary, onStashDirtyCarry)
    FrontBBQ._ext.onRecoverDirtyPlate = onRecoverDirty
    FrontBBQ._ext.getDirtySummary = getDirtySummary
    FrontBBQ._ext.onStashDirtyCarry = onStashDirtyCarry
end

--- 注册额外正在吃饭顾客（如后厨堂食热菜顾客）头顶进度数据源，统一渲染圆形吃饭进度环
---@param fn (fun(): { x: number, y: number, z: number, progress: number, remainSec: integer }[])|nil
function FrontBBQ.SetExtraEatingMarkersProvider(fn)
    FrontBBQ._ext.getExtraEatingMarkers = fn
end

--- 注册顾客吃完把脏餐盘留在桌面由玩家亲手收走的回调
---@param fn (fun(pos: Vector3, seatIdx: integer, label: string, isBar: boolean, onCleaned?: fun()))|nil
function FrontBBQ.SetTableDirtyHook(fn)
    FrontBBQ._ext.onLeaveDirtyTray = fn
end

--- 玩家正端着脏盘去后厨时，空闲态经过吧台附近不弹出吧台 HUD 抢走指引
---@param carrying boolean
function FrontBBQ.SetExternalCarry(carrying)
    FrontBBQ._ext.externalCarry = carrying == true
end

--- 注册顾客踏进店门时的迎宾门铃回调（状态挂于 FrontBBQ._ext，零新增局部变量）
---@param fn fun()
function FrontBBQ.SetCustomerEnterHook(fn)
    FrontBBQ._ext.onCustomerEnter = fn
end

--- 返回当前 1F 已就座（等待取餐或正在用餐）的真实营业顾客列表（供后厨端盘送餐直达顾客桌前）
---@return { seatIdx: integer, x: number, z: number, yaw: number, seatTop: number, isTable: boolean, label: string }[]
function FrontBBQ.GetSeatedDiners()
    local out = {} ---@type { seatIdx: integer, x: number, z: number, yaw: number, seatTop: number, isTable: boolean, label: string }[]
    local seen = {} ---@type table<integer, boolean>
    for l = 1, 3 do
        local t = laneTickets_[l]
        if t ~= nil and t.seat ~= nil and (t.custState == "seated" or t.custState == "waiting") and not seen[t.seat] then
            seen[t.seat] = true
            out[#out + 1] = {
                seatIdx = t.seat,
                x = t.seatX,
                z = t.seatZ,
                yaw = t.seatYaw,
                seatTop = t.seatTop,
                isTable = t.seatIsTable,
                label = string.format("%02d 号顾客", t.id),
            }
        end
    end
    for _, d in ipairs(diners_) do
        if d.seat ~= nil and d.state == "eating" and not seen[d.seat] then
            seen[d.seat] = true
            local s = SEATS[d.seat]
            out[#out + 1] = {
                seatIdx = d.seat,
                x = d.seatX,
                z = d.seatZ,
                yaw = d.seatYaw,
                seatTop = s and s.seatTop or FLOOR_Y,
                isTable = d.seatIsTable,
                label = string.format("%02d 号用餐客", d.id),
            }
        end
    end
    return out
end

--- 返回当前 1F 正在点单/就座/用餐的动态顾客平面位置列表（供全店满座测试自动避让，防重叠）
---@return { x: number, z: number }[]
function FrontBBQ.GetActiveCustomerPositions()
    local out = {} ---@type { x: number, z: number }[]
    for l = 1, 3 do
        local t = laneTickets_[l]
        if t ~= nil then
            out[#out + 1] = { x = t.cx, z = t.cz }
            if t.seat ~= nil then
                out[#out + 1] = { x = t.seatX, z = t.seatZ }
            end
        end
    end
    for _, d in ipairs(diners_) do
        out[#out + 1] = { x = d.x, z = d.z }
        out[#out + 1] = { x = d.seatX, z = d.seatZ }
    end
    return out
end

--- 是否有顾客（进店 / 离店途中）靠近指定点，供自动门感应使用
---@param x number
---@param z number
---@param radius number
---@return boolean
function FrontBBQ.IsCustomerNearPoint(x, z, radius)
    local r2 = radius * radius
    for l = 1, 3 do
        local t = laneTickets_[l]
        if t ~= nil then
            local dx, dz = t.cx - x, t.cz - z
            if dx * dx + dz * dz < r2 then return true end
        end
    end
    for _, r in ipairs(returning_) do
        local dx, dz = r.x - x, r.z - z
        if dx * dx + dz * dz < r2 then return true end
    end
    return false
end

---@param scene Scene
---@param materials table<string, Material>
---@param opts? table 酒架酒瓶复用选项（decalMaterial / addBottle）
function FrontBBQ.Build(scene, materials, opts)
    local _ = materials
    root_ = scene:CreateChild("FrontBBQDynamics")
    cameraNode_ = Player.GetCameraNode()
    FrontBBQProps.Build(scene, root_, opts)
    FrontBBQProps.SyncCleanPlateStack(FrontBBQ._ext.plateStock.GetCleanCount())
    if not FrontBBQ._ext.plateVisualBound then
        FrontBBQ._ext.plateVisualBound = true
        FrontBBQ._ext.plateStock.OnChange(function(clean)
            FrontBBQProps.SyncCleanPlateStack(clean)
        end)
    end
    FrontBBQHUD.Init()
    if not FrontBBQ._ext.focusClearBound then
        FrontBBQ._ext.focusClearBound = true
        Player.OnFocusCleared(function()
            Focus.owned = false
            Focus.applied = false
            Focus.holdT = 0.0
            Focus.point = nil
            Focus.key = nil
        end)
    end
    FrontBBQHUD.SetSummaryHandlers(function()
        if mode_ == "summary" then
            FrontBBQHUD.HideSummary()
            BeginShift()
        end
    end, function()
        if mode_ == "summary" then
            ReturnToIdle()
        end
    end)

    sizzleSound_ = cache:GetResource("Sound", "audio/sfx/stir_fry_beef.mp3")
    local an = root_:CreateChild("FrontBBQSizzleAudio")
    sizzleSource_ = an:CreateComponent("SoundSource")
    if sizzleSource_ ~= nil then
        sizzleSource_.soundType = SOUND_EFFECT
    end
    bellSound_ = cache:GetResource("Sound", "audio/sfx/bell_ding.mp3")
    local bn = root_:CreateChild("FrontBBQBellAudio")
    bellSource_ = bn:CreateComponent("SoundSource")
    if bellSource_ ~= nil then
        bellSource_.soundType = SOUND_EFFECT
    end
    -- 酒水音效：倒酒 / 出酒叮 / 洒酒
    pourSound_ = cache:GetResource("Sound", "audio/sfx/drink_pour.mp3")
    local pn = root_:CreateChild("FrontBBQPourAudio")
    pourSource_ = pn:CreateComponent("SoundSource")
    if pourSource_ ~= nil then pourSource_.soundType = SOUND_EFFECT end
    clinkSound_ = cache:GetResource("Sound", "audio/sfx/drink_clink.mp3")
    local cn = root_:CreateChild("FrontBBQClinkAudio")
    clinkSource_ = cn:CreateComponent("SoundSource")
    if clinkSource_ ~= nil then clinkSource_.soundType = SOUND_EFFECT end
    spillSound_ = cache:GetResource("Sound", "audio/sfx/drink_spill.mp3")
    local sn = root_:CreateChild("FrontBBQSpillAudio")
    spillSource_ = sn:CreateComponent("SoundSource")
    if spillSource_ ~= nil then spillSource_.soundType = SOUND_EFFECT end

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

    mode_ = "idle"
    ResetSession()
    FrontBBQProps.SetOpenRingVisible(true)
    FrontBBQHUD.SetVisible(false)
    print("[FrontBBQ] 前台炭火烧烤已就绪：A/B/C 三车道 · 8 炉位 · 9 种烧烤食材 · 4 种酒水台 · 3D 贴图烤串与顾客 · 自取窗")
end

return FrontBBQ
