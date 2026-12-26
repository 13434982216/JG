-- Game/RenovationState.lua
-- 店铺装修与叠楼扩建状态管理（数据驱动 + 本地持久化）：
--   · 管理已建成楼层数（默认 2F 起步让玩家立即体验上楼，可逐层叠建至 4F）；
--   · 管理 4 套硬装主题（解锁后全楼层可随时独立切换，含 1F 实时换装）；
--   · 管理 2F~4F 每层独立的 4 大软装设施槽位（卡座餐桌 / 高空吧台 / 灯笼打卡墙 / 雨夜观景阳台）；
--   · 实时计算装修魅力分与营业收益加成，自动回写 ShopEconomy.SetRevenueBonusRate。
local ShopEconomy = require("Game.ShopEconomy")

local RenovationState = {}

local SAVE_PATH = "shop_renovation_live_v3.json"

RenovationState.MAX_FLOORS = 4
RenovationState.DEFAULT_FLOORS = 1
-- 每晚基础固定顾客人数，以及各项装修带来的每晚额外吸客数
RenovationState.BASE_NIGHT_CUSTOMERS = 8
RenovationState.CUSTOMERS_PER_EXTRA_FLOOR = 3
RenovationState.CUSTOMERS_PER_WHOLE_STYLE = 2
RenovationState.CUSTOMERS_PER_THEME = 1
RenovationState.CUSTOMERS_PER_FURNITURE = 1
RenovationState.CUSTOMERS_PER_OUTDOOR = 1

---@class FloorDef
---@field floor integer
---@field short string
---@field title string
---@field subtitle string
---@field cost integer
---@field bonus number      -- 该楼层带来的营业收益加成（如 0.12 = +12%）
---@field charm integer     -- 魅力值
---@field unlockNights integer -- 需要完成营业满多少晚才解锁（0 = 默认开放）
---@field unlockCharm? integer -- 需要店铺魅力达到多少才解锁
---@field unlockFloor? integer -- 需要已建楼层数
---@field image string      -- 3D 实景参考效果图

---@type FloorDef[]
RenovationState.FLOOR_DEFS = {
    {
        floor = 1, short = "1F", title = "一楼 · 炭火烧烤主厅",
        subtitle = "经典炭火烤炉、发光三层酒柜与后厨双槽洗碗区，深夜烟火核心主战场。",
        cost = 0, bonus = 0.0, charm = 20, unlockNights = 0,
        image = "image/renovation/floor_1f.png",
    },
    {
        floor = 2, short = "2F", title = "二楼 · 雨夜观景雅座",
        subtitle = "向上加盖二层宽敞雅座，自动落成西侧全景玻璃双跑楼梯塔与屋顶地标大招牌！",
        cost = 480, bonus = 0.06, charm = 35, unlockNights = 3, unlockCharm = 60,
        image = "image/renovation/floor_2f.png",
    },
    {
        floor = 3, short = "3F", title = "三楼 · 空中霓虹阁楼",
        subtitle = "向上叠建第三层宽敞整层空间，观景楼梯塔与屋顶招牌自动同步长高！",
        cost = 1280, bonus = 0.12, charm = 55, unlockNights = 7, unlockCharm = 160,
        image = "image/renovation/floor_3f.png",
    },
    {
        floor = 4, short = "4F", title = "四楼 · 星空顶层会所",
        subtitle = "四层雨夜不夜城制高点！正对漫天烟花绽放与璀璨街景，气势拉满。",
        cost = 2680, bonus = 0.18, charm = 80, unlockNights = 12, unlockCharm = 300,
        image = "image/renovation/floor_4f.png",
    },
}

---@class ThemeDef
---@field key string
---@field name string
---@field desc string
---@field cost integer
---@field bonus number
---@field charm integer
---@field unlockNights integer
---@field unlockCharm? integer
---@field unlockFloor? integer
---@field image string           -- 3D 实景参考效果图
---@field swatchFloor integer[]  -- UI 展示色块 {r,g,b}
---@field swatchWall integer[]   -- UI 展示色块 {r,g,b}
---@field swatchGlow integer[]   -- UI 展示灯光色 {r,g,b}

---@type ThemeDef[]
RenovationState.THEMES = {
    {
        key = "warm_wood",
        name = "暖木复古酒馆",
        desc = "深胡桃实木地板 × 暖栗护墙板 × 经典琥珀灯带，温暖治愈的深夜炭火氛围。",
        cost = 0, bonus = 0.0, charm = 10, unlockNights = 0,
        image = "image/renovation/theme_warm_wood.png",
        swatchFloor = { 134, 82, 46 },
        swatchWall = { 112, 70, 42 },
        swatchGlow = { 255, 168, 66 },
    },
    {
        key = "kyoto_izakaya",
        name = "京都和风居酒屋",
        desc = "温润浅柏木地板 × 米白灰泥木格栅 × 暖杏和纸光，素雅清爽的日式夜食风。",
        cost = 220, bonus = 0.05, charm = 25, unlockNights = 2,
        image = "image/renovation/theme_kyoto_izakaya.png",
        swatchFloor = { 188, 146, 94 },
        swatchWall = { 226, 212, 186 },
        swatchGlow = { 255, 206, 128 },
    },
    {
        key = "cyber_night",
        name = "霓虹赛博夜市",
        desc = "深岩灰工业磨砂地 × 暗靛蓝金属板墙 × 冰青霓虹灯带，冷暖对撞潮流酒廊。",
        cost = 560, bonus = 0.07, charm = 32, unlockNights = 6,
        image = "image/renovation/theme_cyber_night.png",
        swatchFloor = { 62, 68, 86 },
        swatchWall = { 46, 56, 92 },
        swatchGlow = { 98, 224, 255 },
    },
    {
        key = "luxury_brick",
        name = "典雅轻奢红砖",
        desc = "深红棕实木鱼骨地 × 复古酒红暖砖墙 × 香槟金吊光，高级感满满的复古会所。",
        cost = 980, bonus = 0.10, charm = 42, unlockNights = 10,
        image = "image/renovation/theme_luxury_brick.png",
        swatchFloor = { 118, 56, 44 },
        swatchWall = { 142, 48, 52 },
        swatchGlow = { 255, 214, 118 },
    },
}

---@class FurnitureDef
---@field key string
---@field name string
---@field desc string
---@field cost integer
---@field bonus number
---@field charm integer
---@field unlockNights integer
---@field unlockCharm? integer
---@field unlockFloor? integer
---@field tag string
---@field image string
---@field badgeColor integer[]

---@type FurnitureDef[]
RenovationState.FURNITURE_SETS = {
    {
        key = "booths",
        name = "观景卡座餐桌组",
        desc = "临窗布置 4 组实木圆桌与 12 把软包餐椅，配暖光小台灯、酒杯与垂挂锥形吊灯。",
        cost = 240, bonus = 0.05, charm = 20, unlockNights = 3,
        tag = "雅座", badgeColor = { 232, 132, 58 },
        image = "image/renovation/furn_booths.png",
    },
    {
        key = "lounge_bar",
        name = "高空威士忌吧台",
        desc = "后墙定制大理石弧角休闲吧台、三层发光满排藏酒柜、4 把高脚凳与冰桶调酒器。",
        cost = 420, bonus = 0.06, charm = 26, unlockNights = 5,
        tag = "酒廊", badgeColor = { 166, 72, 118 },
        image = "image/renovation/furn_lounge_bar.png",
    },
    {
        key = "lantern_wall",
        name = "和风灯笼打卡墙",
        desc = "天花垂挂两列共 10 盏红白发光日式灯笼，配实墙艺术画框、氛围灯条与落地绿植。",
        cost = 280, bonus = 0.04, charm = 18, unlockNights = 4,
        tag = "氛围", badgeColor = { 226, 72, 68 },
        image = "image/renovation/furn_lantern_wall.png",
    },
    {
        key = "balcony",
        name = "雨夜观景露台",
        desc = "推开正立面落地门即可步出！悬挑木露台、玻璃木护栏、红钢防雨檐串灯与高脚桌。",
        cost = 620, bonus = 0.06, charm = 28, unlockNights = 8,
        tag = "可走出", badgeColor = { 76, 166, 224 },
        image = "image/renovation/furn_balcony.png",
    },
}

---@class OutdoorDef
---@field key string
---@field name string
---@field desc string
---@field scope string
---@field cost integer
---@field bonus number
---@field charm integer
---@field unlockNights integer
---@field unlockCharm? integer
---@field unlockFloor? integer
---@field tag string
---@field image string
---@field badgeColor integer[]

---@type OutdoorDef[]
RenovationState.OUTDOOR_SETS = {
    {
        key = "menu_board",
        name = "门前发光菜单立牌",
        desc = "在店门迎客位摆上复古实木 A 字黑板发光广告牌，亮出今日推荐招牌价目招揽夜客。",
        scope = "门前迎客位 · 实木 A 字立牌 · 发光今日推荐菜单",
        cost = 80, bonus = 0.03, charm = 14, unlockNights = 0,
        tag = "广告牌", badgeColor = { 212, 148, 32 },
        image = "image/renovation/outdoor_menu_board.png",
    },
    {
        key = "umbrella_west",
        name = "西侧庭院雨伞雅座",
        desc = "门前西侧落成穿桌式八角双层透气大伞与圆桌四椅，配桌上风灯与伞骨暖灯。",
        scope = "门前西伞位 · 双层大伞 · 圆桌四椅 · 伞下挡雨",
        cost = 160, bonus = 0.04, charm = 18, unlockNights = 1,
        tag = "西伞位", badgeColor = { 196, 62, 68 },
        image = "image/renovation/outdoor_umbrella_west.png",
    },
    {
        key = "umbrella_east",
        name = "东侧庭院雨伞雅座",
        desc = "门前东侧对称撑起复古八角透气大伞与圆桌四椅，配风灯酒杯与伞下暖金光池。",
        scope = "门前东伞位 · 双层大伞 · 圆桌四椅 · 伞下挡雨",
        cost = 200, bonus = 0.04, charm = 18, unlockNights = 2,
        tag = "东伞位", badgeColor = { 218, 96, 54 },
        image = "image/renovation/outdoor_umbrella_east.png",
    },
    {
        key = "light_strings",
        name = "店外星空灯绳网",
        desc = "拉起雨棚下 5 道暖光串灯、跨街高空悬垂灯绳网、立面冰柱灯与花箱微灯！",
        scope = "跨街灯绳 · 雨棚串灯 · 立面冰柱灯 · 花箱微灯",
        cost = 320, bonus = 0.05, charm = 24, unlockNights = 3,
        tag = "灯绳", badgeColor = { 236, 152, 34 },
        image = "image/renovation/outdoor_light_strings.png",
    },
}

---@class WholeStyleDef
---@field key string
---@field name string
---@field short string
---@field desc string
---@field scope string
---@field cost integer
---@field bonus number
---@field charm integer
---@field unlockNights integer
---@field unlockCharm? integer
---@field unlockFloor? integer
---@field image string
---@field badgeColor integer[]
---@field defaultInteriorTheme string
---@field swatchBrick integer[]
---@field swatchAwning integer[]
---@field swatchNeon integer[]

---@type WholeStyleDef[]
RenovationState.WHOLE_STYLES = {
    {
        key = "classic_red",
        name = "经典雨夜红砖",
        short = "经典",
        desc = "深绯红砖外墙 × 红暗条纹雨棚 × 复古金字招牌与酒红双伞。",
        scope = "整栋外墙 · 雨棚 · 招牌 · 双伞 · 全楼室内",
        cost = 0, bonus = 0.0, charm = 15, unlockNights = 0,
        image = "image/renovation/whole_classic.png",
        badgeColor = { 166, 42, 46 },
        defaultInteriorTheme = "warm_wood",
        swatchBrick = { 118, 42, 46 },
        swatchAwning = { 168, 32, 38 },
        swatchNeon = { 255, 168, 66 },
    },
    {
        key = "sakura_pink",
        name = "樱花粉白甜梦",
        short = "粉白",
        desc = "樱花粉红主墙 × 纯雪白窗框线脚与雨棚双伞 × 温润浅实木室内。",
        scope = "1F~4F 粉红外墙 · 附楼 · 招牌/Logo · 双伞 · 室内",
        cost = 1180, bonus = 0.15, charm = 65, unlockNights = 6, unlockFloor = 2, unlockCharm = 130,
        image = "image/renovation/whole_sakura_pink.png",
        badgeColor = { 255, 108, 168 },
        defaultInteriorTheme = "sakura_pink",
        swatchBrick = { 255, 152, 196 },
        swatchAwning = { 255, 255, 255 },
        swatchNeon = { 255, 92, 156 },
    },
    {
        key = "christmas_wonder",
        name = "圣诞冬日童话",
        short = "圣诞",
        desc = "圣诞绯红砖墙 × 初雪纯白窗檐屋顶 × 红白糖果雨棚双伞 × 发光圣诞树、冬青花环与全楼彩灯。",
        scope = "整栋圣诞红白外墙 · 双圣诞树与彩灯花环 · 圣诞招牌 · 松绿暖木室内",
        cost = 2200, bonus = 0.18, charm = 75, unlockNights = 10, unlockFloor = 3, unlockCharm = 240,
        image = "image/renovation/whole_christmas.png",
        badgeColor = { 206, 36, 44 },
        defaultInteriorTheme = "christmas_wonder",
        swatchBrick = { 214, 42, 46 },
        swatchAwning = { 28, 122, 64 },
        swatchNeon = { 255, 212, 86 },
    },
}

---@type table<string, WholeStyleDef>
local wholeByKey_ = {}
for _, w in ipairs(RenovationState.WHOLE_STYLES) do
    wholeByKey_[w.key] = w
end

---@type table<string, ThemeDef>
local themeByKey_ = {}
for _, t in ipairs(RenovationState.THEMES) do
    themeByKey_[t.key] = t
end
-- 整栋樱花粉红配套室内硬装定义（同步供 GetThemeDef 查询名称与色票）
themeByKey_["sakura_pink"] = {
    key = "sakura_pink",
    name = "樱花甜梦粉红",
    desc = "浅樱奶油木地板 × 丝绒樱花粉护墙板 × 柔粉霓虹灯带，温柔梦幻的整栋粉红氛围。",
    cost = 0, bonus = 0.0, charm = 28, unlockNights = 0,
    image = "image/renovation/whole_sakura_pink.png",
    swatchFloor = { 234, 198, 194 },
    swatchWall = { 234, 174, 196 },
    swatchGlow = { 255, 148, 204 },
}
-- 整栋圣诞冬日童话配套室内硬装定义
themeByKey_["christmas_wonder"] = {
    key = "christmas_wonder",
    name = "圣诞暖炉木屋",
    desc = "温润红杉实木地板 × 圣诞松林墨绿护墙板 × 初雪白天花与暖金灯带，北欧冬夜酒馆风情。",
    cost = 0, bonus = 0.0, charm = 32, unlockNights = 0,
    image = "image/renovation/whole_christmas.png",
    swatchFloor = { 176, 114, 72 },
    swatchWall = { 26, 98, 54 },
    swatchGlow = { 255, 214, 92 },
}

---@type table<string, FurnitureDef>
local furnByKey_ = {}
for _, f in ipairs(RenovationState.FURNITURE_SETS) do
    furnByKey_[f.key] = f
end

---@type table<string, OutdoorDef>
local outdoorByKey_ = {}
for _, o in ipairs(RenovationState.OUTDOOR_SETS) do
    outdoorByKey_[o.key] = o
end

local initialized_ = false
local builtFloors_ = RenovationState.DEFAULT_FLOORS
local wholeStyle_ = "classic_red"
---@type table<string, boolean>
local ownedWholeStyles_ = {}
---@type table<string, boolean>
local ownedThemes_ = {}
---@type table<integer, string>
local floorThemes_ = {}
---@type table<integer, table<string, boolean>>
local floorFurniture_ = {}
---@type table<string, boolean>
local ownedOutdoor_ = {}
---@type (fun(reason: string))[]
local listeners_ = {}

local function Notify(reason)
    ShopEconomy.SetRevenueBonusRate(RenovationState.GetBonusRate())
    for i = 1, #listeners_ do
        local ok, err = pcall(listeners_[i], reason)
        if not ok then
            print("[RenovationState] listener error: " .. tostring(err))
        end
    end
end

local function ResetDefaults()
    builtFloors_ = RenovationState.DEFAULT_FLOORS
    wholeStyle_ = "classic_red"
    ownedWholeStyles_ = { classic_red = true }
    ownedThemes_ = { warm_wood = true }
    floorThemes_ = {
        [1] = "warm_wood",
        [2] = "warm_wood",
        [3] = "warm_wood",
        [4] = "warm_wood",
    }
    -- 默认从 1F 平层起家，2F~4F 软装在加盖对应楼层后自由添置
    floorFurniture_ = {
        [2] = {},
        [3] = {},
        [4] = {},
    }
    -- 店外两个雨伞位置与星空灯绳均为新增装修位置，开局默认待装修
    ownedOutdoor_ = {}
end

function RenovationState.Save()
    if fileSystem == nil or cjson == nil then
        return
    end
    local themesOut = {}
    for f = 1, RenovationState.MAX_FLOORS do
        themesOut[tostring(f)] = floorThemes_[f] or "warm_wood"
    end
    local furnOut = {}
    for f = 2, RenovationState.MAX_FLOORS do
        furnOut[tostring(f)] = floorFurniture_[f] or {}
    end
    local payload = {
        v = 3,
        builtFloors = builtFloors_,
        wholeStyle = wholeStyle_,
        ownedWholeStyles = ownedWholeStyles_,
        ownedThemes = ownedThemes_,
        floorThemes = themesOut,
        floorFurniture = furnOut,
        ownedOutdoor = ownedOutdoor_,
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

function RenovationState.Init()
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
                if type(data.builtFloors) == "number" then
                    local n = math.floor(data.builtFloors)
                    builtFloors_ = math.max(RenovationState.DEFAULT_FLOORS,
                        math.min(RenovationState.MAX_FLOORS, n))
                end
                if type(data.ownedWholeStyles) == "table" then
                    for k, v in pairs(data.ownedWholeStyles) do
                        if v == true and wholeByKey_[k] ~= nil then
                            ownedWholeStyles_[k] = true
                        end
                    end
                end
                ownedWholeStyles_["classic_red"] = true
                if type(data.wholeStyle) == "string" and wholeByKey_[data.wholeStyle] ~= nil
                    and ownedWholeStyles_[data.wholeStyle] then
                    wholeStyle_ = data.wholeStyle
                end
                if type(data.ownedThemes) == "table" then
                    for k, v in pairs(data.ownedThemes) do
                        if v == true and themeByKey_[k] ~= nil then
                            ownedThemes_[k] = true
                        end
                    end
                end
                ownedThemes_["warm_wood"] = true
                if ownedWholeStyles_["sakura_pink"] then
                    ownedThemes_["sakura_pink"] = true
                end
                if type(data.floorThemes) == "table" then
                    for f = 1, RenovationState.MAX_FLOORS do
                        local tk = data.floorThemes[tostring(f)] or data.floorThemes[f]
                        if type(tk) == "string" and themeByKey_[tk] ~= nil and ownedThemes_[tk] then
                            floorThemes_[f] = tk
                        end
                    end
                end
                if type(data.floorFurniture) == "table" then
                    for f = 2, RenovationState.MAX_FLOORS do
                        local src = data.floorFurniture[tostring(f)] or data.floorFurniture[f]
                        if type(src) == "table" then
                            local dst = {}
                            for fk, v in pairs(src) do
                                if v == true and furnByKey_[fk] ~= nil then
                                    dst[fk] = true
                                end
                            end
                            floorFurniture_[f] = dst
                        end
                    end
                end
                if type(data.ownedOutdoor) == "table" then
                    for okKey, v in pairs(data.ownedOutdoor) do
                        if v == true and outdoorByKey_[okKey] ~= nil then
                            ownedOutdoor_[okKey] = true
                        end
                    end
                end
                ShopEconomy.SetRevenueBonusRate(RenovationState.GetBonusRate())
                print(string.format("[RenovationState] 已读档：%d 层楼 · 魅力 %d · 收益加成 +%d%%",
                    builtFloors_, RenovationState.GetCharmScore(),
                    math.floor(RenovationState.GetBonusRate() * 100 + 0.5)))
                return
            end
        end
    end

    ShopEconomy.SetRevenueBonusRate(RenovationState.GetBonusRate())
    print(string.format("[RenovationState] 初始化完成：默认 %d 层楼 · 魅力 %d · 收益加成 +%d%%",
        builtFloors_, RenovationState.GetCharmScore(),
        math.floor(RenovationState.GetBonusRate() * 100 + 0.5)))
end

---@return string
function RenovationState.GetWholeStyle()
    return wholeStyle_
end

---@param key string
---@return WholeStyleDef|nil
function RenovationState.GetWholeStyleDef(key)
    return wholeByKey_[key]
end

---@param key string
---@return boolean
function RenovationState.IsWholeStyleOwned(key)
    return ownedWholeStyles_[key] == true
end

--- 返回玩家当前已完成营业的晚数（以店长账本与经营天数较大值为准，兼容旧存档）
---@return integer
function RenovationState.GetCompletedNights()
    local fromLedger = (ShopEconomy.GetNightRecords ~= nil) and #ShopEconomy.GetNightRecords() or 0
    local fromDay = math.max(0, (ShopEconomy.GetDay ~= nil and ShopEconomy.GetDay() or 1) - 1)
    return math.max(fromLedger, fromDay)
end

--- 判断指定「需完成营业满 needNights 晚」门槛是否已达成
---@param needNights? integer
---@return boolean unlocked
---@return integer completed
---@return integer remain
function RenovationState.IsUnlockedByNight(needNights)
    local req = math.max(0, math.floor(needNights or 0))
    local done = RenovationState.GetCompletedNights()
    if req <= 0 or done >= req then
        return true, done, 0
    end
    return false, done, req - done
end

--- 多维度校验任意装修项的解锁门槛（营业晚数 / 店铺魅力 / 已建楼层）
---@param def { unlockNights?: integer, unlockCharm?: integer, unlockFloor?: integer }
---@return boolean unlocked
---@return string shortBadge   -- 如 "满3晚·魅60" / "需2F·满6晚"
---@return string shortLine    -- 卡片小字（简洁清晰）
---@return string fullReason   -- 右侧详情/错误提示完整进度
function RenovationState.CheckRequirements(def)
    local reqN = math.max(0, math.floor(def.unlockNights or 0))
    local reqC = math.max(0, math.floor(def.unlockCharm or 0))
    local reqF = math.max(0, math.floor(def.unlockFloor or 0))

    local doneN = RenovationState.GetCompletedNights()
    local curC = RenovationState.GetCharmScore()
    local curF = builtFloors_

    local badges = {} ---@type string[]
    local shorts = {} ---@type string[]
    local details = {} ---@type string[]

    if reqF > 0 and curF < reqF then
        badges[#badges + 1] = string.format("需%dF", reqF)
        shorts[#shorts + 1] = string.format("需建成%dF", reqF)
        details[#details + 1] = string.format("建成 %dF（当前 %dF）", reqF, curF)
    end
    if reqN > 0 and doneN < reqN then
        badges[#badges + 1] = string.format("满%d晚", reqN)
        shorts[#shorts + 1] = string.format("营业%d/%d晚", doneN, reqN)
        details[#details + 1] = string.format("营业满 %d 晚（%d/%d）", reqN, doneN, reqN)
    end
    if reqC > 0 and curC < reqC then
        badges[#badges + 1] = string.format("魅%d", reqC)
        shorts[#shorts + 1] = string.format("魅力%d/%d", curC, reqC)
        details[#details + 1] = string.format("魅力达到 %d（%d/%d）", reqC, curC, reqC)
    end

    if #details == 0 then
        return true, "", "", ""
    end
    local shortBadge = table.concat(badges, "·")
    if #badges == 1 then
        shortBadge = shortBadge .. "锁"
    end
    return false, shortBadge, table.concat(shorts, " · "), "需 " .. table.concat(details, "、")
end

--- 返回下一个尚未达成的晚数解锁里程碑（供账本与装修引导展示）
---@return integer|nil nextNight
---@return string[] names
function RenovationState.GetNextUnlockMilestone()
    local done = RenovationState.GetCompletedNights()
    local bestNight = nil ---@type integer|nil
    local entries = {} ---@type { night: integer, name: string }[]
    for _, f in ipairs(RenovationState.FLOOR_DEFS) do
        if f.unlockNights > done then
            entries[#entries + 1] = { night = f.unlockNights, name = f.short .. "叠楼" }
        end
    end
    for _, w in ipairs(RenovationState.WHOLE_STYLES) do
        if w.unlockNights > done then
            entries[#entries + 1] = { night = w.unlockNights, name = w.name }
        end
    end
    for _, t in ipairs(RenovationState.THEMES) do
        if t.unlockNights > done then
            entries[#entries + 1] = { night = t.unlockNights, name = t.name }
        end
    end
    for _, fu in ipairs(RenovationState.FURNITURE_SETS) do
        if fu.unlockNights > done then
            entries[#entries + 1] = { night = fu.unlockNights, name = fu.name }
        end
    end
    for _, od in ipairs(RenovationState.OUTDOOR_SETS) do
        if od.unlockNights > done then
            entries[#entries + 1] = { night = od.unlockNights, name = od.name }
        end
    end
    for _, e in ipairs(entries) do
        if bestNight == nil or e.night < bestNight then
            bestNight = e.night
        end
    end
    if bestNight == nil then
        return nil, {}
    end
    local names = {} ---@type string[]
    for _, e in ipairs(entries) do
        if e.night == bestNight then
            names[#names + 1] = e.name
        end
    end
    return bestNight, names
end

--- 购买并/或一键将整栋楼（外墙砖/雨棚/招牌/庭院双伞/楼梯塔/全楼室内）切换为指定整栋风格
---@param styleKey string
---@return boolean ok
---@return string msg
function RenovationState.ApplyWholeStyle(styleKey)
    local def = wholeByKey_[styleKey]
    if def == nil then
        return false, "未知的整栋建筑风格"
    end
    if not ownedWholeStyles_[styleKey] then
        local unlocked, _, _, reason = RenovationState.CheckRequirements(def)
        if not unlocked then
            return false, string.format("解锁「%s」%s", def.name, reason)
        end
        local ok, err = ShopEconomy.SpendCoins(def.cost)
        if not ok then
            return false, err
        end
        ownedWholeStyles_[styleKey] = true
    end
    wholeStyle_ = styleKey
    local intTheme = def.defaultInteriorTheme or "warm_wood"
    ownedThemes_[intTheme] = true
    -- 一键同步整栋 1F~4F 全部楼层室内主题，实现真正整栋里外如一的焕新体验
    for f = 1, RenovationState.MAX_FLOORS do
        floorThemes_[f] = intTheme
    end
    RenovationState.Save()
    Notify("whole:" .. styleKey)
    print(string.format("[RenovationState] 整栋楼已一键切换为「%s」风格！", def.name))
    return true, string.format("整栋大楼已焕新为「%s」！快到首页或楼内欣赏吧！", def.name)
end

---@return integer
function RenovationState.GetBuiltFloors()
    return builtFloors_
end

---@param floor integer
---@return FloorDef|nil
function RenovationState.GetFloorDef(floor)
    return RenovationState.FLOOR_DEFS[floor]
end

---@param key string
---@return ThemeDef|nil
function RenovationState.GetThemeDef(key)
    return themeByKey_[key]
end

---@param key string
---@return boolean
function RenovationState.IsThemeOwned(key)
    return ownedThemes_[key] == true
end

---@param floor integer
---@return string
function RenovationState.GetFloorTheme(floor)
    return floorThemes_[floor] or "warm_wood"
end

---@param floor integer
---@param furnKey string
---@return boolean
function RenovationState.HasFurniture(floor, furnKey)
    local t = floorFurniture_[floor]
    return t ~= nil and t[furnKey] == true
end

---@param floor integer
---@return integer
function RenovationState.CountFloorFurniture(floor)
    local t = floorFurniture_[floor]
    if t == nil then
        return 0
    end
    local n = 0
    for _, f in ipairs(RenovationState.FURNITURE_SETS) do
        if t[f.key] then
            n = n + 1
        end
    end
    return n
end

---@param key string
---@return OutdoorDef|nil
function RenovationState.GetOutdoorDef(key)
    return outdoorByKey_[key]
end

---@param key string
---@return boolean
function RenovationState.HasOutdoor(key)
    return ownedOutdoor_[key] == true
end

---@return integer
function RenovationState.CountOutdoorInstalled()
    local n = 0
    for _, od in ipairs(RenovationState.OUTDOOR_SETS) do
        if ownedOutdoor_[od.key] then
            n = n + 1
        end
    end
    return n
end

--- 计算总装修魅力分
---@return integer
function RenovationState.GetCharmScore()
    local charm = 0
    for f = 1, builtFloors_ do
        local def = RenovationState.FLOOR_DEFS[f]
        if def ~= nil then
            charm = charm + def.charm
        end
        local tk = floorThemes_[f] or "warm_wood"
        local tdef = themeByKey_[tk]
        if tdef ~= nil then
            charm = charm + tdef.charm
        end
        if f >= 2 then
            local ft = floorFurniture_[f]
            if ft ~= nil then
                for _, fdef in ipairs(RenovationState.FURNITURE_SETS) do
                    if ft[fdef.key] then
                        charm = charm + fdef.charm
                    end
                end
            end
        end
    end
    for _, wdef in ipairs(RenovationState.WHOLE_STYLES) do
        if ownedWholeStyles_[wdef.key] then
            charm = charm + wdef.charm
        end
    end
    for _, odef in ipairs(RenovationState.OUTDOOR_SETS) do
        if ownedOutdoor_[odef.key] then
            charm = charm + odef.charm
        end
    end
    return charm
end

--- 计算总营业收益加成比例（0.0 ~ 0.95）
---@return number
function RenovationState.GetBonusRate()
    local rate = 0.0
    for f = 1, builtFloors_ do
        local def = RenovationState.FLOOR_DEFS[f]
        if def ~= nil then
            rate = rate + def.bonus
        end
        if f >= 2 then
            local ft = floorFurniture_[f]
            if ft ~= nil then
                for _, fdef in ipairs(RenovationState.FURNITURE_SETS) do
                    if ft[fdef.key] then
                        rate = rate + fdef.bonus
                    end
                end
            end
        end
    end
    for _, tdef in ipairs(RenovationState.THEMES) do
        if ownedThemes_[tdef.key] then
            rate = rate + tdef.bonus
        end
    end
    for _, wdef in ipairs(RenovationState.WHOLE_STYLES) do
        if ownedWholeStyles_[wdef.key] then
            rate = rate + wdef.bonus
        end
    end
    for _, odef in ipairs(RenovationState.OUTDOOR_SETS) do
        if ownedOutdoor_[odef.key] then
            rate = rate + odef.bonus
        end
    end
    return math.min(0.95, rate)
end

---@class CustomerQuotaBreakdown
---@field base integer        基础固定顾客数（8 位）
---@field floors integer      叠建新楼层增客（3F/4F 每层 +3）
---@field wholeStyles integer 解锁整栋风格增客（每套 +2）
---@field themes integer      解锁单层主题增客（每套 +1）
---@field furniture integer   购置特色家具增客（除 2F 默认卡座外每组 +1）
---@field outdoor integer     店外庭院外摆装修增客（每项 +1）
---@field bonus integer       装修总增客数
---@field total integer       每晚固定进店总顾客数

--- 计算每晚固定进店顾客数明细（基础 8 位 + 各项装修扩容增客）
---@return CustomerQuotaBreakdown
function RenovationState.GetCustomerBreakdown()
    local base = RenovationState.BASE_NIGHT_CUSTOMERS
    local extraFloors = math.max(0, builtFloors_ - RenovationState.DEFAULT_FLOORS)
    local floorsBonus = extraFloors * RenovationState.CUSTOMERS_PER_EXTRA_FLOOR

    local wholeOwned = 0
    for _, wdef in ipairs(RenovationState.WHOLE_STYLES) do
        if wdef.key ~= "classic_red" and ownedWholeStyles_[wdef.key] then
            wholeOwned = wholeOwned + 1
        end
    end
    local wholeBonus = wholeOwned * RenovationState.CUSTOMERS_PER_WHOLE_STYLE

    local themeOwned = 0
    for _, tdef in ipairs(RenovationState.THEMES) do
        if tdef.key ~= "warm_wood" and ownedThemes_[tdef.key] then
            themeOwned = themeOwned + 1
        end
    end
    local themesBonus = themeOwned * RenovationState.CUSTOMERS_PER_THEME

    local furnCount = 0
    for f = 2, builtFloors_ do
        local ft = floorFurniture_[f]
        if ft ~= nil then
            for _, fdef in ipairs(RenovationState.FURNITURE_SETS) do
                if ft[fdef.key] then
                    furnCount = furnCount + 1
                end
            end
        end
    end
    local furnBonus = furnCount * RenovationState.CUSTOMERS_PER_FURNITURE

    local outdoorBonus = RenovationState.CountOutdoorInstalled() * RenovationState.CUSTOMERS_PER_OUTDOOR

    local bonus = floorsBonus + wholeBonus + themesBonus + furnBonus + outdoorBonus
    return {
        base = base,
        floors = floorsBonus,
        wholeStyles = wholeBonus,
        themes = themesBonus,
        furniture = furnBonus,
        outdoor = outdoorBonus,
        bonus = bonus,
        total = base + bonus,
    }
end

---@return integer
function RenovationState.GetBaseCustomers()
    return RenovationState.BASE_NIGHT_CUSTOMERS
end

---@return integer
function RenovationState.GetRenovationCustomerBonus()
    return RenovationState.GetCustomerBreakdown().bonus
end

--- 每晚固定顾客人数（随店铺装修/叠楼自动增长）
---@return integer
function RenovationState.GetNightCustomerQuota()
    return RenovationState.GetCustomerBreakdown().total
end

--- 叠建下一层楼（严格按序 2F → 3F → 4F）
---@param targetFloor integer
---@return boolean ok
---@return string msg
function RenovationState.BuildNextFloor(targetFloor)
    if targetFloor <= builtFloors_ then
        return false, string.format("%dF 已经建成啦", targetFloor)
    end
    if targetFloor > builtFloors_ + 1 then
        return false, string.format("请先加盖 %dF 再继续叠建", builtFloors_ + 1)
    end
    local def = RenovationState.FLOOR_DEFS[targetFloor]
    if def == nil then
        return false, "已达当前最高楼层上限"
    end
    local unlocked, _, _, reason = RenovationState.CheckRequirements(def)
    if not unlocked then
        return false, string.format("加盖 %dF %s", targetFloor, reason)
    end
    local ok, err = ShopEconomy.SpendCoins(def.cost)
    if not ok then
        return false, err
    end
    builtFloors_ = targetFloor
    local wdef = wholeByKey_[wholeStyle_]
    local defaultTheme = (wdef ~= nil and wdef.defaultInteriorTheme) or "warm_wood"
    floorThemes_[targetFloor] = floorThemes_[targetFloor] or defaultTheme
    floorFurniture_[targetFloor] = floorFurniture_[targetFloor] or {}
    RenovationState.Save()
    Notify("floor:" .. tostring(targetFloor))
    print(string.format("[RenovationState] 叠建 %dF 成功！花费 ¥%d，现总高 %d 层",
        targetFloor, def.cost, builtFloors_))
    return true, string.format("恭喜！%s 落成封顶，楼梯已自动连通！", def.title)
end

--- 购买并/或切换指定楼层的硬装主题
---@param floor integer
---@param themeKey string
---@return boolean ok
---@return string msg
function RenovationState.ApplyTheme(floor, themeKey)
    if floor < 1 or floor > builtFloors_ then
        return false, "该楼层尚未建成"
    end
    local def = themeByKey_[themeKey]
    if def == nil then
        return false, "未知的装修风格"
    end
    if not ownedThemes_[themeKey] then
        local unlocked, _, _, reason = RenovationState.CheckRequirements(def)
        if not unlocked then
            return false, string.format("解锁「%s」%s", def.name, reason)
        end
        local ok, err = ShopEconomy.SpendCoins(def.cost)
        if not ok then
            return false, err
        end
        ownedThemes_[themeKey] = true
    elseif floorThemes_[floor] == themeKey then
        return false, string.format("%dF 已经在使用「%s」", floor, def.name)
    end
    floorThemes_[floor] = themeKey
    RenovationState.Save()
    Notify("theme:" .. tostring(floor))
    print(string.format("[RenovationState] %dF 已切换硬装主题为 %s", floor, def.name))
    return true, string.format("%dF 已焕新为「%s」！", floor, def.name)
end

--- 为指定高楼层（2F~4F）购买并安装软装设施
---@param floor integer
---@param furnKey string
---@return boolean ok
---@return string msg
function RenovationState.InstallFurniture(floor, furnKey)
    if floor < 2 or floor > builtFloors_ then
        return false, "请先在已建成的 2F 及以上楼层布置软装"
    end
    local def = furnByKey_[furnKey]
    if def == nil then
        return false, "未知软装项目"
    end
    floorFurniture_[floor] = floorFurniture_[floor] or {}
    if floorFurniture_[floor][furnKey] then
        return false, string.format("%dF 已安装「%s」", floor, def.name)
    end
    local unlocked, _, _, reason = RenovationState.CheckRequirements(def)
    if not unlocked then
        return false, string.format("布置「%s」%s", def.name, reason)
    end
    local ok, err = ShopEconomy.SpendCoins(def.cost)
    if not ok then
        return false, err
    end
    floorFurniture_[floor][furnKey] = true
    RenovationState.Save()
    Notify("furn:" .. tostring(floor) .. ":" .. furnKey)
    print(string.format("[RenovationState] %dF 已安装软装「%s」（¥%d）", floor, def.name, def.cost))
    return true, string.format("%dF 已安装「%s」！", floor, def.name)
end

--- 购买并安装店外庭院新增装修位置（西伞位 / 东伞位 / 星空灯绳）
---@param outdoorKey string
---@return boolean ok
---@return string msg
function RenovationState.InstallOutdoor(outdoorKey)
    local def = outdoorByKey_[outdoorKey]
    if def == nil then
        return false, "未知的庭院外摆装修项"
    end
    if ownedOutdoor_[outdoorKey] then
        return false, string.format("店外已布置「%s」", def.name)
    end
    local unlocked, _, _, reason = RenovationState.CheckRequirements(def)
    if not unlocked then
        return false, string.format("装修「%s」%s", def.name, reason)
    end
    local ok, err = ShopEconomy.SpendCoins(def.cost)
    if not ok then
        return false, err
    end
    ownedOutdoor_[outdoorKey] = true
    RenovationState.Save()
    Notify("outdoor:" .. outdoorKey)
    print(string.format("[RenovationState] 店外已落成「%s」（¥%d）", def.name, def.cost))
    return true, string.format("门前已焕新落成「%s」！快回全景欣赏吧！", def.name)
end

---@param fn fun(reason: string)
function RenovationState.OnChange(fn)
    listeners_[#listeners_ + 1] = fn
end

return RenovationState
