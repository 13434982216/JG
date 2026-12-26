-- Game/ShopEconomy.lua
-- 全店统一经济与食材采购库存系统：
--   · 管理老板资金钱包、经营天数、20 种真实商品（9 种烧烤生串 + 4 种吧台酒水 + 7 种后厨招牌菜食材）的实时库存；
--   · 与前台烧烤（取串/倒酒/营收）、后厨四大招牌菜（蛋炒饭/爆炒花甲/牛肉丸汤/鲜虾砂锅粥）、后厨洗碗（小费）双向联动；
--   · 支持 UrhoX 本地文件持久化存档（shop_economy_v1.json）。
local ShopEconomy = {}

local SAVE_PATH = "shop_economy_live_v2.json"
local DEFAULT_COINS = 180
-- 正式经营模式（关闭无限金币测试开关，恢复真实开店资金与消费营收）
local UNLIMITED_TEST_COINS = false
local UNLIMITED_COINS_AMOUNT = 999999

---@class ShopItemDef
---@field key string
---@field name string
---@field short string
---@field category "bbq"|"drink"|"kitchen"
---@field cost integer       单件进货成本（元）
---@field sellPrice integer  单件基础售价（元，展示用）
---@field pack integer       每次采购加减份数（如 5 串 / 3 杯 / 4 份）
---@field unit string        单位名（串 / 杯 / 份）
---@field initStock integer  新开店初始库存
---@field safeStock integer  推荐安全库存（低于此值触发补货提醒与一键补齐）
---@field maxStock integer   冷柜/货架上限
---@field image? string      商品展示图（项目已有高清素材）
---@field badgeColor number[] 无图时的糖果色徽章底色 {r,g,b}
---@field badgeText string   徽章短字

---@type ShopItemDef[]
ShopEconomy.ITEMS = {
    -- ===== 烧烤生串（9 种，全部绑定现有高清熟串插画） =====
    {
        key = "lamb", name = "羊肉串", short = "羊肉", category = "bbq",
        cost = 3, sellPrice = 6, pack = 5, unit = "串", initStock = 14, safeStock = 12, maxStock = 80,
        image = "image/front_bbq/bbq_skewer_lamb_cooked_20261224104911.png",
        badgeColor = { 232, 92, 74 }, badgeText = "羊",
    },
    {
        key = "wing", name = "烤鸡翅", short = "鸡翅", category = "bbq",
        cost = 4, sellPrice = 9, pack = 5, unit = "串", initStock = 12, safeStock = 10, maxStock = 80,
        image = "image/front_bbq/bbq_skewer_wing_cooked_20261224104911.png",
        badgeColor = { 242, 146, 52 }, badgeText = "翅",
    },
    {
        key = "shrimp", name = "烤大虾", short = "大虾", category = "bbq",
        cost = 4, sellPrice = 9, pack = 5, unit = "串", initStock = 10, safeStock = 10, maxStock = 80,
        image = "image/front_bbq/bbq_skewer_shrimp_cooked_v2_20261225020051.png",
        badgeColor = { 255, 118, 86 }, badgeText = "虾",
    },
    {
        key = "squid", name = "烤鱿鱼", short = "鱿鱼", category = "bbq",
        cost = 4, sellPrice = 8, pack = 5, unit = "串", initStock = 10, safeStock = 10, maxStock = 80,
        image = "image/front_bbq/bbq_skewer_squid_cooked_20261225015954.png",
        badgeColor = { 228, 102, 132 }, badgeText = "鱿",
    },
    {
        key = "eggplant", name = "烤茄子", short = "茄子", category = "bbq",
        cost = 3, sellPrice = 8, pack = 5, unit = "串", initStock = 10, safeStock = 10, maxStock = 80,
        image = "image/front_bbq/bbq_skewer_eggplant_cooked_20261225015956.png",
        badgeColor = { 142, 92, 206 }, badgeText = "茄",
    },
    {
        key = "sausage", name = "烤香肠", short = "香肠", category = "bbq",
        cost = 2, sellPrice = 5, pack = 5, unit = "串", initStock = 14, safeStock = 12, maxStock = 80,
        image = "image/front_bbq/bbq_skewer_sausage_cooked_v2_20261225020048.png",
        badgeColor = { 218, 72, 72 }, badgeText = "肠",
    },
    {
        key = "gluten", name = "烤面筋", short = "面筋", category = "bbq",
        cost = 2, sellPrice = 4, pack = 5, unit = "串", initStock = 12, safeStock = 10, maxStock = 80,
        image = "image/front_bbq/bbq_skewer_gluten_cooked_v2_20261225020049.png",
        badgeColor = { 236, 158, 62 }, badgeText = "筋",
    },
    {
        key = "chive", name = "烤韭菜", short = "韭菜", category = "bbq",
        cost = 2, sellPrice = 4, pack = 5, unit = "串", initStock = 12, safeStock = 10, maxStock = 80,
        image = "image/front_bbq/bbq_skewer_chive_cooked_20261225015956.png",
        badgeColor = { 74, 178, 96 }, badgeText = "韭",
    },
    {
        key = "bun", name = "烤馒头片", short = "馒头", category = "bbq",
        cost = 1, sellPrice = 3, pack = 5, unit = "串", initStock = 12, safeStock = 10, maxStock = 80,
        image = "image/front_bbq/bbq_skewer_bun_cooked_20261224104912.png",
        badgeColor = { 236, 192, 102 }, badgeText = "馍",
    },

    -- ===== 吧台酒水（4 种，对应 4 座酒水台） =====
    {
        key = "beer", name = "冰镇扎啤", short = "扎啤", category = "drink",
        cost = 3, sellPrice = 8, pack = 3, unit = "杯", initStock = 8, safeStock = 6, maxStock = 50,
        image = "image/front_bbq/drink_sign_beer.png",
        badgeColor = { 242, 176, 44 }, badgeText = "啤",
    },
    {
        key = "baijiu", name = "浓香白酒", short = "白酒", category = "drink",
        cost = 5, sellPrice = 12, pack = 3, unit = "杯", initStock = 6, safeStock = 5, maxStock = 50,
        image = "image/front_bbq/drink_sign_baijiu.png",
        badgeColor = { 104, 176, 232 }, badgeText = "白",
    },
    {
        key = "wine", name = "干红葡萄酒", short = "红酒", category = "drink",
        cost = 8, sellPrice = 18, pack = 3, unit = "杯", initStock = 6, safeStock = 5, maxStock = 50,
        image = "image/front_bbq/drink_sign_wine.png",
        badgeColor = { 176, 44, 72 }, badgeText = "红",
    },
    {
        key = "whiskey", name = "单一威士忌", short = "威士忌", category = "drink",
        cost = 7, sellPrice = 16, pack = 3, unit = "杯", initStock = 6, safeStock = 5, maxStock = 50,
        image = "image/front_bbq/drink_sign_whiskey.png",
        badgeColor = { 196, 114, 42 }, badgeText = "威",
    },

    -- ===== 后厨招牌菜食材（7 种，对应蛋炒饭 / 爆炒花甲 / 牛肉丸汤 / 鲜虾砂锅粥） =====
    {
        key = "rice", name = "优质珍珠米", short = "大米", category = "kitchen",
        cost = 4, sellPrice = 12, pack = 4, unit = "份", initStock = 8, safeStock = 6, maxStock = 50,
        image = "image/kitchen_icons/rice_20261225170150.png",
        badgeColor = { 236, 198, 120 }, badgeText = "米",
    },
    {
        key = "egg", name = "农家土鸡蛋", short = "鸡蛋", category = "kitchen",
        cost = 3, sellPrice = 10, pack = 4, unit = "份", initStock = 8, safeStock = 6, maxStock = 50,
        image = "image/kitchen_icons/egg_20261225170148.png",
        badgeColor = { 250, 166, 56 }, badgeText = "蛋",
    },
    {
        key = "clam", name = "鲜活花甲", short = "花甲", category = "kitchen",
        cost = 5, sellPrice = 18, pack = 4, unit = "份", initStock = 8, safeStock = 6, maxStock = 50,
        image = "image/kitchen_icons/clam_20261225170150.png",
        badgeColor = { 236, 134, 68 }, badgeText = "蛤",
    },
    {
        key = "pepper", name = "青红小米椒", short = "辣椒", category = "kitchen",
        cost = 2, sellPrice = 6, pack = 5, unit = "份", initStock = 10, safeStock = 8, maxStock = 50,
        image = "image/kitchen_icons/pepper_20261225170149.png",
        badgeColor = { 226, 56, 56 }, badgeText = "椒",
    },
    {
        key = "beef", name = "鲜嫩黄牛肉", short = "牛肉", category = "kitchen",
        cost = 6, sellPrice = 20, pack = 4, unit = "份", initStock = 8, safeStock = 6, maxStock = 50,
        image = "image/kitchen_icons/beef_20261225170149.png",
        badgeColor = { 188, 52, 62 }, badgeText = "牛",
    },
    {
        key = "tofu", name = "嫩豆腐青菜", short = "豆腐", category = "kitchen",
        cost = 3, sellPrice = 8, pack = 4, unit = "份", initStock = 8, safeStock = 6, maxStock = 50,
        image = "image/kitchen_icons/tofu_20261225170148.png",
        badgeColor = { 92, 186, 118 }, badgeText = "豆",
    },
    {
        key = "prawn", name = "鲜活基围虾", short = "鲜虾", category = "kitchen",
        cost = 6, sellPrice = 22, pack = 4, unit = "份", initStock = 8, safeStock = 6, maxStock = 50,
        image = "image/kitchen_icons/prawn_20261225170151.png",
        badgeColor = { 246, 116, 84 }, badgeText = "虾",
    },
}

---@type table<string, ShopItemDef>
local itemByKey_ = {}
for _, def in ipairs(ShopEconomy.ITEMS) do
    itemByKey_[def.key] = def
end

local initialized_ = false
local coins_ = DEFAULT_COINS
local day_ = 1
local totalEarned_ = 0
local totalSpent_ = 0
local totalServed_ = 0
local dishesWashed_ = 0
local revenueBonusRate_ = 0.0
---@class NightLedgerRecord
---@field night integer          第几晚
---@field revenue integer        当晚净营业额（扣损耗后）
---@field grossRevenue integer   当晚毛营业额（含小费）
---@field loss integer           焦串/洒酒损耗金额
---@field served integer         当晚成功接待顾客数
---@field left integer           当晚等不及离开顾客数
---@field quota integer          当晚固定客流配额（基础 + 装修）
---@field perfectSkewers integer 完美烤串数
---@field totalSkewers integer   烤串总数
---@field drinksServed integer   出酒杯数
---@field reputation integer     剩余口碑 (0..3)
---@field durationSec integer    实际营业耗时（秒，上限 1800）
---@field floors integer         当晚楼层数
---@field charm integer          当晚装修魅力值
---@field rating string          评级字母（"S"|"A"|"B"|"C"|"歇"）
---@field ratingText string      完整评级文案
---@field endReason string       "completed"|"timeout"|"reputation"

---@type table<string, integer>
local stock_ = {}
---@type table<string, integer>
local bought_ = {}
---@type table<string, integer>
local used_ = {}
---@type NightLedgerRecord[]
local nightRecords_ = {}
---@type (fun())[]
local listeners_ = {}
---@type (fun(key: string, delta: integer, newStock: integer, source: string))[]
local deltaListeners_ = {}

local function Notify()
    for i = 1, #listeners_ do
        local ok, err = pcall(listeners_[i])
        if not ok then
            print("[ShopEconomy] listener error: " .. tostring(err))
        end
    end
end

---@param key string
---@param delta integer
---@param newStock integer
---@param source string
local function NotifyDelta(key, delta, newStock, source)
    if delta == 0 then
        return
    end
    for i = 1, #deltaListeners_ do
        local ok, err = pcall(deltaListeners_[i], key, delta, newStock, source)
        if not ok then
            print("[ShopEconomy] deltaListener error: " .. tostring(err))
        end
    end
end

local function ResetDefaults()
    coins_ = UNLIMITED_TEST_COINS and UNLIMITED_COINS_AMOUNT or DEFAULT_COINS
    day_ = 1
    totalEarned_ = 0
    totalSpent_ = 0
    totalServed_ = 0
    dishesWashed_ = 0
    stock_ = {}
    bought_ = {}
    used_ = {}
    nightRecords_ = {}
    for _, def in ipairs(ShopEconomy.ITEMS) do
        stock_[def.key] = def.initStock
        bought_[def.key] = 0
        used_[def.key] = 0
    end
end

--- 本地持久化存档
function ShopEconomy.Save()
    if fileSystem == nil or cjson == nil then
        return
    end
    local payload = {
        v = 3,
        coins = coins_,
        day = day_,
        totalEarned = totalEarned_,
        totalSpent = totalSpent_,
        totalServed = totalServed_,
        dishesWashed = dishesWashed_,
        stock = stock_,
        bought = bought_,
        used = used_,
        nightRecords = nightRecords_,
    }
    local okEnc, text = pcall(cjson.encode, payload)
    if not okEnc or type(text) ~= "string" then
        return
    end
    local file = File(SAVE_PATH, FILE_WRITE)
    if file ~= nil and file:IsOpen() then
        file:WriteString(text)
        file:Close()
    end
end

--- 初始化（优先读档，无档时初始化默认开店资金与库存）
function ShopEconomy.Init()
    if initialized_ then
        return
    end
    initialized_ = true
    ResetDefaults()

    if fileSystem ~= nil and cjson ~= nil and fileSystem:FileExists(SAVE_PATH) then
        local file = File(SAVE_PATH, FILE_READ)
        if file ~= nil and file:IsOpen() then
            local raw = file:ReadString()
            file:Close()
            local ok, data = pcall(cjson.decode, raw)
            if ok and type(data) == "table" then
                if type(data.coins) == "number" and data.coins >= 0 then
                    coins_ = math.floor(data.coins)
                end
                if type(data.day) == "number" and data.day >= 1 then
                    day_ = math.floor(data.day)
                end
                if type(data.totalEarned) == "number" and data.totalEarned >= 0 then
                    totalEarned_ = math.floor(data.totalEarned)
                end
                if type(data.totalSpent) == "number" and data.totalSpent >= 0 then
                    totalSpent_ = math.floor(data.totalSpent)
                end
                if type(data.totalServed) == "number" and data.totalServed >= 0 then
                    totalServed_ = math.floor(data.totalServed)
                end
                if type(data.dishesWashed) == "number" and data.dishesWashed >= 0 then
                    dishesWashed_ = math.floor(data.dishesWashed)
                end
                if type(data.stock) == "table" then
                    for _, def in ipairs(ShopEconomy.ITEMS) do
                        local v = data.stock[def.key]
                        if type(v) == "number" and v >= 0 then
                            stock_[def.key] = math.min(def.maxStock, math.floor(v))
                        end
                    end
                end
                if type(data.bought) == "table" then
                    for _, def in ipairs(ShopEconomy.ITEMS) do
                        local v = data.bought[def.key]
                        if type(v) == "number" and v >= 0 then
                            bought_[def.key] = math.floor(v)
                        end
                    end
                end
                if type(data.used) == "table" then
                    for _, def in ipairs(ShopEconomy.ITEMS) do
                        local v = data.used[def.key]
                        if type(v) == "number" and v >= 0 then
                            used_[def.key] = math.floor(v)
                        end
                    end
                end
                if type(data.nightRecords) == "table" then
                    nightRecords_ = {}
                    for i = 1, #data.nightRecords do
                        local r = data.nightRecords[i]
                        if type(r) == "table" then
                            nightRecords_[#nightRecords_ + 1] = {
                                night = math.max(1, math.floor(tonumber(r.night) or i)),
                                revenue = math.max(0, math.floor(tonumber(r.revenue) or 0)),
                                grossRevenue = math.max(0, math.floor(tonumber(r.grossRevenue) or tonumber(r.revenue) or 0)),
                                loss = math.max(0, math.floor(tonumber(r.loss) or 0)),
                                served = math.max(0, math.floor(tonumber(r.served) or 0)),
                                left = math.max(0, math.floor(tonumber(r.left) or 0)),
                                quota = math.max(1, math.floor(tonumber(r.quota) or 8)),
                                perfectSkewers = math.max(0, math.floor(tonumber(r.perfectSkewers) or 0)),
                                totalSkewers = math.max(0, math.floor(tonumber(r.totalSkewers) or 0)),
                                drinksServed = math.max(0, math.floor(tonumber(r.drinksServed) or 0)),
                                reputation = math.max(0, math.min(3, math.floor(tonumber(r.reputation) or 0))),
                                durationSec = math.max(0, math.floor(tonumber(r.durationSec) or 0)),
                                floors = math.max(1, math.floor(tonumber(r.floors) or 2)),
                                charm = math.max(0, math.floor(tonumber(r.charm) or 0)),
                                rating = type(r.rating) == "string" and r.rating or "B",
                                ratingText = type(r.ratingText) == "string" and r.ratingText or "正常营业",
                                endReason = type(r.endReason) == "string" and r.endReason or "completed",
                            }
                        end
                    end
                end
                if UNLIMITED_TEST_COINS then
                    coins_ = UNLIMITED_COINS_AMOUNT
                end
                print(string.format("[ShopEconomy] 已读档：第 %d 天 · 资金 ¥%d · 总库存 %d%s",
                    day_, coins_, ShopEconomy.GetTotalStock(),
                    UNLIMITED_TEST_COINS and " [无限金额测试模式]" or ""))
                return
            end
        end
    end
    print(string.format("[ShopEconomy] 新店开张初始化：第 %d 天 · 启动资金 ¥%d · 总库存 %d%s",
        day_, coins_, ShopEconomy.GetTotalStock(),
        UNLIMITED_TEST_COINS and " [无限金额测试模式]" or ""))
end

---@param key string
---@return ShopItemDef|nil
function ShopEconomy.GetItem(key)
    return itemByKey_[key]
end

---@param category "bbq"|"drink"|"kitchen"
---@return ShopItemDef[]
function ShopEconomy.GetItemsByCategory(category)
    local out = {} ---@type ShopItemDef[]
    for _, def in ipairs(ShopEconomy.ITEMS) do
        if def.category == category then
            out[#out + 1] = def
        end
    end
    return out
end

---@return integer
function ShopEconomy.GetCoins()
    return coins_
end

---@return integer
function ShopEconomy.GetDay()
    return day_
end

---@return integer
function ShopEconomy.GetTotalEarned()
    return totalEarned_
end

---@return integer
function ShopEconomy.GetTotalServed()
    return totalServed_
end

---@param count? integer
function ShopEconomy.AddDishesWashed(count)
    local n = math.max(0, math.floor(count or 1))
    if n <= 0 then
        return
    end
    dishesWashed_ = dishesWashed_ + n
    ShopEconomy.Save()
    Notify()
end

---@return integer
function ShopEconomy.GetDishesWashed()
    return dishesWashed_
end

--- 返回某分类商品的累计消耗总数（"bbq"=烧烤串数 / "drink"=出酒杯数 / "kitchen"=后厨耗材份数）
---@param category "bbq"|"drink"|"kitchen"
---@return integer
function ShopEconomy.GetCategoryUsed(category)
    local sum = 0
    for _, def in ipairs(ShopEconomy.ITEMS) do
        if def.category == category then
            sum = sum + (used_[def.key] or 0)
        end
    end
    return sum
end

--- 累计获得 S 级好评的营业晚数
---@return integer
function ShopEconomy.GetSGradeCount()
    local n = 0
    for i = 1, #nightRecords_ do
        if nightRecords_[i].rating == "S" then
            n = n + 1
        end
    end
    return n
end

---@param rate number 装修魅力带来的营业收益额外加成比例（如 0.15 表示 +15%）
function ShopEconomy.SetRevenueBonusRate(rate)
    revenueBonusRate_ = math.max(0.0, tonumber(rate) or 0.0)
end

---@return number
function ShopEconomy.GetRevenueBonusRate()
    return revenueBonusRate_
end

---@param delta integer
---@param countOrder? boolean
---@param noBonus? boolean true = 纯入账/退款，不叠加装修小费加成
---@return integer
function ShopEconomy.AddCoins(delta, countOrder, noBonus)
    local add = math.floor(delta or 0)
    if add == 0 then
        return coins_
    end
    if add > 0 and not noBonus and revenueBonusRate_ > 0.001 then
        add = math.floor(add * (1.0 + revenueBonusRate_) + 0.5)
    end
    coins_ = math.max(0, coins_ + add)
    if add > 0 then
        totalEarned_ = totalEarned_ + add
    else
        totalSpent_ = totalSpent_ + (-add)
    end
    if countOrder then
        totalServed_ = totalServed_ + 1
    end
    ShopEconomy.Save()
    Notify()
    return coins_
end

--- 安全扣款（供店铺装修、叠建楼层等消费使用）
---@param amount integer
---@return boolean ok
---@return string msg
function ShopEconomy.SpendCoins(amount)
    local cost = math.max(0, math.floor(amount or 0))
    if cost <= 0 then
        return true, "无需扣费"
    end
    if not UNLIMITED_TEST_COINS then
        if coins_ < cost then
            return false, string.format("资金不足，还差 ¥%d", cost - coins_)
        end
        coins_ = coins_ - cost
    else
        coins_ = UNLIMITED_COINS_AMOUNT
    end
    totalSpent_ = totalSpent_ + cost
    ShopEconomy.Save()
    Notify()
    return true, string.format("已支付 ¥%d", cost)
end

--- 完成一整班营业，天数 +1
function ShopEconomy.AdvanceDay()
    day_ = day_ + 1
    ShopEconomy.Save()
    Notify()
end

---@param key string
---@return integer
function ShopEconomy.GetStock(key)
    return stock_[key] or 0
end

---@param key string
---@return integer
function ShopEconomy.GetMaxStock(key)
    local def = itemByKey_[key]
    return def ~= nil and def.maxStock or 50
end

---@param key string
---@return integer
function ShopEconomy.GetUsed(key)
    return used_[key] or 0
end

---@param key string
---@return integer
function ShopEconomy.GetBought(key)
    return bought_[key] or 0
end

---@param key string
---@param count integer
---@return boolean
function ShopEconomy.CanConsume(key, count)
    local need = math.max(0, math.floor(count or 0))
    return (stock_[key] or 0) >= need
end

--- 消耗指定食材库存，不足返回 false（不扣成负数）
---@param key string
---@param count integer
---@return boolean ok
---@return integer remaining
function ShopEconomy.Consume(key, count)
    local need = math.max(0, math.floor(count or 0))
    local cur = stock_[key] or 0
    if cur < need then
        return false, cur
    end
    if need == 0 then
        return true, cur
    end
    stock_[key] = cur - need
    used_[key] = (used_[key] or 0) + need
    ShopEconomy.Save()
    NotifyDelta(key, -need, stock_[key], "consume")
    Notify()
    return true, stock_[key]
end

---@param key string
---@param count integer
---@return integer
function ShopEconomy.AddStock(key, count)
    local def = itemByKey_[key]
    local add = math.max(0, math.floor(count or 0))
    local maxS = def ~= nil and def.maxStock or 99
    local prev = stock_[key] or 0
    local nextV = math.min(maxS, prev + add)
    local actual = nextV - prev
    stock_[key] = nextV
    if actual > 0 then
        bought_[key] = (bought_[key] or 0) + actual
    end
    ShopEconomy.Save()
    if actual > 0 then
        NotifyDelta(key, actual, nextV, "buy")
    end
    Notify()
    return nextV
end

---@return integer
function ShopEconomy.GetTotalStock()
    local sum = 0
    for _, def in ipairs(ShopEconomy.ITEMS) do
        sum = sum + (stock_[def.key] or 0)
    end
    return sum
end

---@return integer
function ShopEconomy.GetTotalMaxStock()
    local sum = 0
    for _, def in ipairs(ShopEconomy.ITEMS) do
        sum = sum + def.maxStock
    end
    return sum
end

---@return integer
function ShopEconomy.GetTotalUsed()
    local sum = 0
    for _, def in ipairs(ShopEconomy.ITEMS) do
        sum = sum + (used_[def.key] or 0)
    end
    return sum
end

---@return integer
function ShopEconomy.GetTotalBought()
    local sum = 0
    for _, def in ipairs(ShopEconomy.ITEMS) do
        sum = sum + (bought_[def.key] or 0)
    end
    return sum
end

--- 返回缺货（=0）和低库存（< safeStock）的商品数量
---@return integer outCount 缺货种数
---@return integer lowCount 低库存种数（含缺货）
function ShopEconomy.GetAlertCounts()
    local outCount = 0
    local lowCount = 0
    for _, def in ipairs(ShopEconomy.ITEMS) do
        local s = stock_[def.key] or 0
        if s <= 0 then
            outCount = outCount + 1
            lowCount = lowCount + 1
        elseif s < math.max(3, math.floor(def.safeStock * 0.5)) then
            lowCount = lowCount + 1
        end
    end
    return outCount, lowCount
end

--- 批量结算采购车：cart[key] = 购买件数（单品数量，非包数）
---@param cart table<string, integer>
---@return boolean ok
---@return integer totalCost
---@return integer totalQty
---@return string msg
function ShopEconomy.BuyCart(cart)
    local totalCost = 0
    local totalQty = 0
    local toAdd = {} ---@type { key: string, qty: integer }[]
    for _, def in ipairs(ShopEconomy.ITEMS) do
        local rawQty = math.floor(cart[def.key] or 0)
        if rawQty > 0 then
            local cur = stock_[def.key] or 0
            local room = math.max(0, def.maxStock - cur)
            local qty = math.min(rawQty, room)
            if qty > 0 then
                totalCost = totalCost + qty * def.cost
                totalQty = totalQty + qty
                toAdd[#toAdd + 1] = { key = def.key, qty = qty }
            end
        end
    end
    if totalQty <= 0 then
        return false, 0, 0, "进货单还是空的哦"
    end
    if not UNLIMITED_TEST_COINS then
        if totalCost > coins_ then
            return false, totalCost, totalQty, string.format("资金不足，还差 ¥%d", totalCost - coins_)
        end
        coins_ = coins_ - totalCost
    else
        coins_ = UNLIMITED_COINS_AMOUNT
    end
    totalSpent_ = totalSpent_ + totalCost
    for _, entry in ipairs(toAdd) do
        stock_[entry.key] = (stock_[entry.key] or 0) + entry.qty
        bought_[entry.key] = (bought_[entry.key] or 0) + entry.qty
    end
    ShopEconomy.Save()
    for _, entry in ipairs(toAdd) do
        NotifyDelta(entry.key, entry.qty, stock_[entry.key], "buy")
    end
    Notify()
    print(string.format("[ShopEconomy] 采购成交：共 %d 件，花费 ¥%d，余额 ¥%d", totalQty, totalCost, coins_))
    return true, totalCost, totalQty, string.format("进货成功！入库 %d 份，花费 ¥%d", totalQty, totalCost)
end

--- 防死档应急周转金：资金低于 ¥25 且存在缺货食材时可领取 ¥60
---@return boolean
function ShopEconomy.CanClaimEmergencyFund()
    local outCount = ShopEconomy.GetAlertCounts()
    return coins_ < 25 and outCount > 0
end

---@return boolean
function ShopEconomy.ClaimEmergencyFund()
    if not ShopEconomy.CanClaimEmergencyFund() then
        return false
    end
    coins_ = coins_ + 60
    ShopEconomy.Save()
    Notify()
    print("[ShopEconomy] 领取夜市应急周转金 +¥60，当前余额 ¥" .. tostring(coins_))
    return true
end

--- 记录一晚营业账单到店长账本（自动持久化，最多保留最近 99 晚）
---@param rec NightLedgerRecord
function ShopEconomy.RecordNightReport(rec)
    if type(rec) ~= "table" then
        return
    end
    local entry = {
        night = math.max(1, math.floor(tonumber(rec.night) or day_)),
        revenue = math.max(0, math.floor(tonumber(rec.revenue) or 0)),
        grossRevenue = math.max(0, math.floor(tonumber(rec.grossRevenue) or tonumber(rec.revenue) or 0)),
        loss = math.max(0, math.floor(tonumber(rec.loss) or 0)),
        served = math.max(0, math.floor(tonumber(rec.served) or 0)),
        left = math.max(0, math.floor(tonumber(rec.left) or 0)),
        quota = math.max(1, math.floor(tonumber(rec.quota) or 8)),
        perfectSkewers = math.max(0, math.floor(tonumber(rec.perfectSkewers) or 0)),
        totalSkewers = math.max(0, math.floor(tonumber(rec.totalSkewers) or 0)),
        drinksServed = math.max(0, math.floor(tonumber(rec.drinksServed) or 0)),
        reputation = math.max(0, math.min(3, math.floor(tonumber(rec.reputation) or 0))),
        durationSec = math.max(0, math.floor(tonumber(rec.durationSec) or 0)),
        floors = math.max(1, math.floor(tonumber(rec.floors) or 2)),
        charm = math.max(0, math.floor(tonumber(rec.charm) or 0)),
        rating = type(rec.rating) == "string" and rec.rating or "B",
        ratingText = type(rec.ratingText) == "string" and rec.ratingText or "正常营业",
        endReason = type(rec.endReason) == "string" and rec.endReason or "completed",
    }
    nightRecords_[#nightRecords_ + 1] = entry
    while #nightRecords_ > 99 do
        table.remove(nightRecords_, 1)
    end
    ShopEconomy.Save()
    Notify()
    print(string.format("[ShopEconomy] 已记入店长账本：第 %d 晚 · 实收 ¥%d · 接待 %d/%d 位 · 用时 %ds · 评级 %s",
        entry.night, entry.revenue, entry.served, entry.quota, entry.durationSec, entry.rating))
end

---@return NightLedgerRecord[]
function ShopEconomy.GetNightRecords()
    return nightRecords_
end

---@class LedgerSummary
---@field totalNights integer
---@field totalRevenue integer
---@field totalServed integer
---@field totalQuota integer
---@field bestRevenue integer
---@field bestNight integer
---@field avgRevenue integer
---@field sCount integer

---@return LedgerSummary
function ShopEconomy.GetLedgerSummary()
    local totalNights = #nightRecords_
    local totalRev = 0
    local totalServed = 0
    local totalQuota = 0
    local bestRev = 0
    local bestNight = 0
    local sCount = 0
    for i = 1, totalNights do
        local r = nightRecords_[i]
        totalRev = totalRev + r.revenue
        totalServed = totalServed + r.served
        totalQuota = totalQuota + r.quota
        if r.revenue > bestRev then
            bestRev = r.revenue
            bestNight = r.night
        end
        if r.rating == "S" then
            sCount = sCount + 1
        end
    end
    local avgRev = totalNights > 0 and math.floor(totalRev / totalNights + 0.5) or 0
    return {
        totalNights = totalNights,
        totalRevenue = totalRev,
        totalServed = totalServed,
        totalQuota = totalQuota,
        bestRevenue = bestRev,
        bestNight = bestNight,
        avgRevenue = avgRev,
        sCount = sCount,
    }
end

---@param fn fun()
function ShopEconomy.OnChange(fn)
    listeners_[#listeners_ + 1] = fn
end

---@param fn fun(key: string, delta: integer, newStock: integer, source: string)
function ShopEconomy.OnDelta(fn)
    deltaListeners_[#deltaListeners_ + 1] = fn
end

return ShopEconomy
