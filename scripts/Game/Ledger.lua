-- 老板账本：食材库存 / 店铺装修的纯数据层，不碰任何 UI
-- 主流程只通过这里的接口读写库存与装修进度，方便以后接存档
local Ledger = {}

-- 开局资金（由 main.lua 读取并写入 coins_）
Ledger.START_COINS = 320

---@class IngredientDef
---@field key string
---@field name string
---@field desc string
---@field icon string
---@field price integer 每份价格
---@field pack integer 每份入库数量
---@field stock integer 当前库存
---@field unit string 库存单位

---@type IngredientDef[]
Ledger.INGREDIENTS = {
    {
        key = "trotter",
        name = "卤猪脚",
        desc = "猪前蹄 · 老卤慢炖",
        icon = "image/pixel_icon_trotter_20261215140125.png",
        price = 24,
        pack = 5,
        stock = 6,
        unit = "只",
    },
    {
        key = "beef",
        name = "鲜牛肉",
        desc = "后腿肉 · 手打成丸",
        icon = "image/pixel_icon_beef_20261215140119.png",
        price = 32,
        pack = 5,
        stock = 6,
        unit = "份",
    },
    {
        key = "tomato",
        name = "番茄",
        desc = "沙瓤红果 · 现切现炒",
        icon = "image/pixel_icon_tomato_20261215140118.png",
        price = 8,
        pack = 5,
        stock = 6,
        unit = "颗",
    },
    {
        key = "egg",
        name = "鸡蛋",
        desc = "散养鲜蛋 · 滑嫩蛋液",
        icon = "image/pixel_icon_egg_20261215140119.png",
        price = 12,
        pack = 5,
        stock = 6,
        unit = "枚",
    },
    {
        key = "rice",
        name = "大米",
        desc = "东北长粒 · 一蒸一锅",
        icon = "image/pixel_icon_rice_20261215140120.png",
        price = 10,
        pack = 5,
        stock = 6,
        unit = "碗",
    },
    {
        key = "pepper",
        name = "青椒",
        desc = "薄皮青椒 · 配肉同炒",
        icon = "image/pixel_icon_pepper_20261215140117.png",
        price = 9,
        pack = 5,
        stock = 6,
        unit = "根",
    },
    {
        key = "sauce",
        name = "卤汁",
        desc = "八角桂皮 · 越卤越香",
        icon = "image/pixel_icon_sauce_20261215140120.png",
        price = 6,
        pack = 3,
        stock = 6,
        unit = "罐",
    },
}

---@class DecorDef
---@field key string
---@field name string
---@field desc string
---@field icon string
---@field price integer
---@field max integer 最多可布置数量
---@field comfort integer 每件增加的舒适度
---@field owned integer 当前已布置数量

---@type DecorDef[]
Ledger.DECOR = {
    {
        key = "table",
        name = "桌椅套装",
        desc = "实木方桌 + 两把餐椅",
        icon = "image/pixel_icon_table_20261215140210.png",
        price = 80,
        max = 6,
        comfort = 8,
        owned = 0,
    },
    {
        key = "lamp",
        name = "暖光吊灯",
        desc = "工业风灯罩 · 暖黄光",
        icon = "image/pixel_icon_lamp_20261215140159.png",
        price = 60,
        max = 6,
        comfort = 5,
        owned = 0,
    },
    {
        key = "sign",
        name = "霓虹招牌",
        desc = "雨夜里的那一点亮",
        icon = "image/pixel_icon_sign_20261215140202.png",
        price = 120,
        max = 1,
        comfort = 15,
        owned = 0,
    },
    {
        key = "wall",
        name = "砖纹墙纸",
        desc = "浅灰砖墙 · 干净耐看",
        icon = "image/pixel_icon_wall_20261215140202.png",
        price = 45,
        max = 1,
        comfort = 10,
        owned = 0,
    },
    {
        key = "plant",
        name = "绿植盆栽",
        desc = "混凝土花盆 · 阔叶绿植",
        icon = "image/pixel_icon_plant_20261215140203.png",
        price = 35,
        max = 4,
        comfort = 4,
        owned = 0,
    },
    {
        key = "floor",
        name = "木纹地板",
        desc = "浅木纹 · 久坐不冷",
        icon = "image/pixel_icon_floor_20261215140200.png",
        price = 70,
        max = 1,
        comfort = 12,
        owned = 0,
    },
    {
        key = "floor2",
        name = "加建二层",
        desc = "加盖一层楼 · 临窗雅座",
        icon = "image/pixel_icon_floor2_20261215152543.png",
        price = 260,
        max = 1,
        comfort = 25,
        owned = 0,
    },
}


---@class TreeDef
---@field key string
---@field name string
---@field desc string
---@field icon string
---@field price integer 每棵树苗价格
---@field max integer 广场最多同时种几棵
---@field comfort integer 每棵增加的舒适度
---@field stock integer 账本里未种下的树苗库存
---@field planted integer 已种在广场上的数量

---@type TreeDef[]
Ledger.TREES = {
    {
        key = "willow",
        name = "垂柳",
        desc = "枝条垂落 · 雨夜最有氛围",
        icon = "image/pixel_icon_willow.png",
        price = 90,
        max = 6,
        comfort = 6,
        stock = 0,
        planted = 0,
    },
    {
        key = "sakura",
        name = "樱花树",
        desc = "满树粉白 · 落瓣随风",
        icon = "image/pixel_icon_sakura.png",
        price = 120,
        max = 6,
        comfort = 8,
        stock = 0,
        planted = 0,
    },
}

--- 按 key 找食材
---@param key string
---@return IngredientDef|nil
function Ledger.FindIngredient(key)
    for _, item in ipairs(Ledger.INGREDIENTS) do
        if item.key == key then
            return item
        end
    end
    return nil
end

--- 按 key 找装修件
---@param key string
---@return DecorDef|nil
function Ledger.FindDecor(key)
    for _, item in ipairs(Ledger.DECOR) do
        if item.key == key then
            return item
        end
    end
    return nil
end

--- 当前食材库存
---@param key string
---@return integer
function Ledger.GetStock(key)
    local item = Ledger.FindIngredient(key)
    return item ~= nil and item.stock or 0
end

--- 入库（买到食材时调用）
---@param key string
---@param amount integer
function Ledger.AddStock(key, amount)
    local item = Ledger.FindIngredient(key)
    if item ~= nil and amount > 0 then
        item.stock = item.stock + amount
    end
end

--- 出库（做菜时调用）；库存不足返回 false
---@param key string
---@param amount integer
---@return boolean
function Ledger.ConsumeStock(key, amount)
    local item = Ledger.FindIngredient(key)
    if item == nil or amount <= 0 or item.stock < amount then
        return false
    end
    item.stock = item.stock - amount
    return true
end

--- 按 key 找树苗
---@param key string
---@return TreeDef|nil
function Ledger.FindTree(key)
    for _, item in ipairs(Ledger.TREES) do
        if item.key == key then
            return item
        end
    end
    return nil
end

--- 购买一棵树苗（账本调用）
---@param key string
---@return boolean ok
function Ledger.BuyTreeSapling(key)
    local item = Ledger.FindTree(key)
    if item == nil then
        return false
    end
    item.stock = item.stock + 1
    return true
end

--- 种下一棵：消耗一棵树苗库存（已种到上限返回 false）
---@param key string
---@return boolean ok
function Ledger.UseTreeSapling(key)
    local item = Ledger.FindTree(key)
    if item == nil or item.stock <= 0 or item.planted >= item.max then
        return false
    end
    item.stock = item.stock - 1
    return true
end

--- 种下成功后登记
---@param key string
function Ledger.MarkTreePlanted(key)
    local item = Ledger.FindTree(key)
    if item ~= nil then
        item.planted = item.planted + 1
    end
end

--- 收走一棵树：退回树苗库存
---@param key string
function Ledger.MarkTreeUprooted(key)
    local item = Ledger.FindTree(key)
    if item ~= nil and item.planted > 0 then
        item.planted = item.planted - 1
        item.stock = item.stock + 1
    end
end

--- 已种树总棵数
---@return integer
function Ledger.TreePlantedTotal()
    local total = 0
    for _, item in ipairs(Ledger.TREES) do
        total = total + item.planted
    end
    return total
end

--- 已布置的装修件数量
---@param key string
---@return integer
function Ledger.GetOwned(key)
    local item = Ledger.FindDecor(key)
    return item ~= nil and item.owned or 0
end

--- 店铺总舒适度
---@return integer
function Ledger.TotalComfort()
    local total = 0
    for _, item in ipairs(Ledger.DECOR) do
        total = total + item.comfort * item.owned
    end
    for _, tree in ipairs(Ledger.TREES) do
        total = total + tree.comfort * tree.planted
    end
    return total
end

--- 店铺评级（1~5 星）
---@return integer
function Ledger.Rating()
    local comfort = Ledger.TotalComfort()
    local thresholds = { 0, 16, 40, 70, 110 }
    local rating = 1
    for i = 2, #thresholds do
        if comfort >= thresholds[i] then
            rating = i
        end
    end
    return rating
end

--- 下一档评级需要的舒适度，已满级返回 nil
---@return integer|nil
function Ledger.NextRatingComfort()
    local thresholds = { 16, 40, 70, 110 }
    local comfort = Ledger.TotalComfort()
    for _, need in ipairs(thresholds) do
        if comfort < need then
            return need
        end
    end
    return nil
end

--- 已布置的装修件总件数
---@return integer
function Ledger.TotalOwned()
    local total = 0
    for _, item in ipairs(Ledger.DECOR) do
        total = total + item.owned
    end
    for _, tree in ipairs(Ledger.TREES) do
        total = total + tree.planted
    end
    return total
end

return Ledger
