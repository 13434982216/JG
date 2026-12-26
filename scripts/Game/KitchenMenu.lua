-- Game/KitchenMenu.lua
-- 后厨多菜品配方中心与非遮挡顶部选菜胶囊条：
--   · 管理 4 道夜宵招牌菜（铁锅蛋炒饭 / 爆炒花甲 / 手打牛肉丸汤 / 鲜虾砂锅粥）的完整步骤与真实食材消耗；
--   · 仅在玩家进入后厨且空闲时于顶部步骤卡正下方展示单行 34px 紧凑选菜条（支持鼠标/触屏点击与键盘 1-4）；
--   · 缺料时自动高亮提示并提供一键直达【食材采购 → 后厨食材】的迷你按钮；开做后自动收起，零遮挡。
local UI = require("urhox-libs/UI")
local AnimeUI = require("Game.AnimeUI")
local ShopEconomy = require("Game.ShopEconomy")
local C = AnimeUI.C

local KitchenMenu = {}

---@class KitchenIngredientReq
---@field key string
---@field count integer

---@class KitchenRecipeDef
---@field id "friedRice"|"stirClam"|"beefBallSoup"|"prawnPorridge"
---@field hotkey integer         1..4
---@field name string            全名
---@field shortName string       选菜条短名
---@field stove "wok"|"pot"      左灶炒锅 / 右灶汤锅
---@field ingredients KitchenIngredientReq[]
---@field baseReward integer     基础售价（元）
---@field goodBonus integer      不错火候奖励
---@field greatBonus integer     招牌火候奖励
---@field prepNeed integer       案板备料次数
---@field loadNeed integer       下锅次数（牛肉丸汤需连续挤丸 3 次，其余 1 次）
---@field cookNeed integer       火候节奏条操作次数
---@field startLabel string      空闲状态动作按钮文字
---@field prepVerb string        案板步骤按钮文字
---@field heatVerb string        起锅步骤按钮文字
---@field loadVerb string        下锅步骤按钮文字
---@field cookVerb string        火候翻炒/熬煮步骤按钮文字
---@field serveVerb string       出餐装盘步骤按钮文字
---@field prepStepName string    案板步骤展示名
---@field prepAnimText string    案板动画中文案
---@field heatReadyText string   备料完去灶台提示
---@field heatAnimText string    起锅动画中文案
---@field loadReadyText string   起锅完下锅提示
---@field loadAnimText string    下锅动画中文案
---@field cookStepName string    火候阶段展示名
---@field plateAnimText string   出锅装盘动画文案
---@field serveReadyText string  装盘提示
---@field gaugeHint string       节奏条下方提示
---@field idleSummary string     空闲状态简要流程
---@field guideStep1 string      右侧清单第1步（支持 %d/%d）
---@field guideStep2 string      右侧清单第2步
---@field guideStep3 string      右侧清单第3步（支持 %d/%d）
---@field guideStep4 string      右侧清单第4步
---@field accentColor number[]   菜品主题糖果色 {r,g,b}

---@type KitchenRecipeDef[]
KitchenMenu.RECIPES = {
    {
        id = "friedRice",
        hotkey = 1,
        name = "铁锅蛋炒饭",
        shortName = "1·蛋炒饭",
        stove = "wok",
        ingredients = {
            { key = "egg", count = 1 },
            { key = "rice", count = 1 },
        },
        baseReward = 20,
        goodBonus = 4,
        greatBonus = 10,
        prepNeed = 2,
        loadNeed = 1,
        cookNeed = 5,
        startLabel = "开炒",
        prepVerb = "打蛋",
        heatVerb = "起锅",
        loadVerb = "下饭",
        cookVerb = "颠锅",
        serveVerb = "放上餐盘",
        prepStepName = "打蛋入碗",
        prepAnimText = "打蛋入碗…",
        heatReadyText = "鸡蛋打好 · 去左灶起锅",
        heatAnimText = "热锅下油 · 摊蛋液…",
        loadReadyText = "蛋液摊开 · 倒米饭",
        loadAnimText = "米饭下锅…",
        cookStepName = "颠锅翻炒",
        plateAnimText = "出锅装盘…",
        serveReadyText = "起锅！到岛台放上餐盘端给顾客",
        gaugeHint = "完美火候 %d · 指针落在绿区时颠锅",
        idleSummary = "打蛋 → 起锅 → 下饭 → 颠锅 → 端给顾客",
        guideStep1 = "案板打蛋 %d/%d",
        guideStep2 = "左灶烧油 · 米饭下锅",
        guideStep3 = "颠锅翻炒 %d/%d",
        guideStep4 = "岛台放餐盘 · 端出送顾客",
        accentColor = { 250, 176, 56 },
    },
    {
        id = "stirClam",
        hotkey = 2,
        name = "爆炒花甲",
        shortName = "2·爆炒花甲",
        stove = "wok",
        ingredients = {
            { key = "clam", count = 1 },
            { key = "pepper", count = 1 },
        },
        baseReward = 34,
        goodBonus = 6,
        greatBonus = 14,
        prepNeed = 3,
        loadNeed = 1,
        cookNeed = 4,
        startLabel = "炒花甲",
        prepVerb = "切椒",
        heatVerb = "炝锅",
        loadVerb = "下花甲",
        cookVerb = "爆炒",
        serveVerb = "放上餐盘",
        prepStepName = "切小米椒蒜末",
        prepAnimText = "咚咚切小米椒…",
        heatReadyText = "配料备齐 · 去左灶炝锅",
        heatAnimText = "热油爆香蒜蓉辣椒…",
        loadReadyText = "红油爆香 · 倒鲜花甲",
        loadAnimText = "鲜活花甲哗啦下锅…",
        cookStepName = "旺火爆炒",
        plateAnimText = "花甲全开 · 淋汁出锅…",
        serveReadyText = "出锅！到岛台放上餐盘端给顾客",
        gaugeHint = "完美火候 %d · 绿区旺火爆炒让花甲开口",
        idleSummary = "切椒 → 炝红油 → 下花甲 → 爆炒 → 端给顾客",
        guideStep1 = "案板切小米椒 %d/%d",
        guideStep2 = "左灶炝油 · 鲜花甲下锅",
        guideStep3 = "旺火爆炒开口 %d/%d",
        guideStep4 = "岛台放餐盘 · 端出送顾客",
        accentColor = { 236, 98, 62 },
    },
    {
        id = "beefBallSoup",
        hotkey = 3,
        name = "手打牛肉丸汤",
        shortName = "3·牛肉丸汤",
        stove = "pot",
        ingredients = {
            { key = "beef", count = 1 },
            { key = "tofu", count = 1 },
        },
        baseReward = 38,
        goodBonus = 6,
        greatBonus = 14,
        prepNeed = 4,
        loadNeed = 3,
        cookNeed = 4,
        startLabel = "做丸汤",
        prepVerb = "捶肉",
        heatVerb = "烧汤",
        loadVerb = "挤丸",
        cookVerb = "熬汤",
        serveVerb = "放上餐盘",
        prepStepName = "双槌手打牛肉糜",
        prepAnimText = "双铁槌哐哐捶肉…",
        heatReadyText = "肉泥弹嫩 · 去右灶烧高汤",
        heatAnimText = "掀盖点火 · 高汤烧滚…",
        loadReadyText = "高汤微沸 · 挤丸下锅",
        loadAnimText = "手挤牛肉丸噗通入水…",
        cookStepName = "文火熬煮撇沫",
        plateAnimText = "丸子浮起 · 盛入青花汤碗…",
        serveReadyText = "汤鲜丸弹！到岛台放上餐盘端给顾客",
        gaugeHint = "完美火候 %d · 绿区搅动汤面防粘底",
        idleSummary = "双槌捶肉 → 烧汤 → 挤丸 → 熬煮 → 端给顾客",
        guideStep1 = "案板手打牛肉 %d/%d",
        guideStep2 = "右灶烧汤 · 挤牛肉丸下锅",
        guideStep3 = "文火搅拌熬煮 %d/%d",
        guideStep4 = "岛台放餐盘 · 端出送顾客",
        accentColor = { 196, 66, 76 },
    },
    {
        id = "prawnPorridge",
        hotkey = 4,
        name = "鲜虾砂锅粥",
        shortName = "4·鲜虾粥",
        stove = "pot",
        ingredients = {
            { key = "rice", count = 1 },
            { key = "prawn", count = 1 },
        },
        baseReward = 42,
        goodBonus = 8,
        greatBonus = 16,
        prepNeed = 3,
        loadNeed = 1,
        cookNeed = 4,
        startLabel = "熬虾粥",
        prepVerb = "理虾",
        heatVerb = "滚粥",
        loadVerb = "下鲜虾",
        cookVerb = "搅粥",
        serveVerb = "放上餐盘",
        prepStepName = "开背去虾线",
        prepAnimText = "精修基围虾开背…",
        heatReadyText = "鲜虾理净 · 去右灶滚米粥",
        heatAnimText = "掀盖熬煮珍珠米粥底…",
        loadReadyText = "粥底绵密 · 倒鲜虾姜丝",
        loadAnimText = "鲜活基围虾跃入滚粥…",
        cookStepName = "顺时搅粥提鲜",
        plateAnimText = "虾油金亮 · 盛入热砂锅…",
        serveReadyText = "鲜香浓郁！到岛台放上餐盘端给顾客",
        gaugeHint = "完美火候 %d · 绿区慢搅熬出金黄虾油",
        idleSummary = "理虾 → 滚粥 → 下鲜虾 → 搅粥 → 端给顾客",
        guideStep1 = "案板开背理虾 %d/%d",
        guideStep2 = "右灶滚粥 · 基围虾下锅",
        guideStep3 = "慢火搅粥提鲜 %d/%d",
        guideStep4 = "岛台放餐盘 · 端出送顾客",
        accentColor = { 244, 124, 82 },
    },
}

---@type table<string, KitchenRecipeDef>
local byId_ = {}
for _, r in ipairs(KitchenMenu.RECIPES) do
    byId_[r.id] = r
end

---@param id string
---@return KitchenRecipeDef
function KitchenMenu.GetRecipe(id)
    return byId_[id] or KitchenMenu.RECIPES[1]
end

--- 检查指定菜品全部食材是否充足
---@param id string
---@return boolean ok
---@return string[] missingNames
function KitchenMenu.CheckIngredients(id)
    local rec = KitchenMenu.GetRecipe(id)
    ---@type string[]
    local missing = {}
    for _, ing in ipairs(rec.ingredients) do
        if not ShopEconomy.CanConsume(ing.key, ing.count) then
            local def = ShopEconomy.GetItem(ing.key)
            missing[#missing + 1] = def ~= nil and def.name or ing.key
        end
    end
    return #missing == 0, missing
end

--- 扣减一道菜所需的全部真实库存
---@param id string
---@return boolean
function KitchenMenu.ConsumeIngredients(id)
    local ok = KitchenMenu.CheckIngredients(id)
    if not ok then
        return false
    end
    local rec = KitchenMenu.GetRecipe(id)
    for _, ing in ipairs(rec.ingredients) do
        ShopEconomy.Consume(ing.key, ing.count)
    end
    return true
end

--- 生成友好缺货提醒文案
---@param id string
---@return string
function KitchenMenu.FormatLackMessage(id)
    local _, missing = KitchenMenu.CheckIngredients(id)
    if #missing == 0 then
        return ""
    end
    return table.concat(missing, "、") .. "缺货！点【采购】或按 B 键进货"
end

---@param rec KitchenRecipeDef
---@param perfect integer
---@param need integer
---@return string rating, integer bonus
function KitchenMenu.RatingOf(rec, perfect, need)
    local ratio = need > 0 and (perfect / need) or 0.0
    if ratio >= 0.75 then
        return "招牌", rec.greatBonus
    end
    if ratio >= 0.4 then
        return "不错", rec.goodBonus
    end
    return "普通", 0
end

--- 返回该菜品所需食材库存摘要（紧凑写法如 "蛋8·米8 ¥20"）
---@param id string
---@return string
function KitchenMenu.FormatStockBrief(id)
    local rec = KitchenMenu.GetRecipe(id)
    ---@type string[]
    local parts = {}
    for _, ing in ipairs(rec.ingredients) do
        local def = ShopEconomy.GetItem(ing.key)
        local short = def ~= nil and def.short or ing.key
        local stock = ShopEconomy.GetStock(ing.key)
        parts[#parts + 1] = string.format("%s%d", short, stock)
    end
    return table.concat(parts, "·") .. string.format(" ¥%d", rec.baseReward)
end

-- ===== 顶部紧凑选菜条 UI（仅后厨空闲时显示） =====
local PAPER = { C.paper[1], C.paper[2], C.paper[3], 255 }
local PAPER2 = { C.paper2[1], C.paper2[2], C.paper2[3], 255 }
local INK = { C.ink[1], C.ink[2], C.ink[3], 255 }
local SUNNY = { C.sunny[1], C.sunny[2], C.sunny[3], 255 }
local CORAL = { C.coral[1], C.coral[2], C.coral[3], 255 }
local CORAL_DEEP = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 }
local MINT = { C.mint[1], C.mint[2], C.mint[3], 255 }
local GRAY_BG = { 216, 212, 224, 240 }
local GRAY_TXT = { 132, 122, 148, 255 }

---@type Panel|nil
local barHost_
---@type table<string, Button>
local recipeBtns_ = {}
---@type Label|nil
local briefLabel_
---@type Button|nil
local shopBtn_
---@type string
local selectedId_ = "friedRice"
local barVisible_ = false
---@type fun(id: string)|nil
local onSelectCb_
---@type fun()|nil
local onOpenMarketCb_
local stockBound_ = false
local lastBarTop_ = -1
local lastBarLeft_ = -1
local lastBarRight_ = -1

local function RefreshBar()
    if barHost_ == nil then
        return
    end
    for _, rec in ipairs(KitchenMenu.RECIPES) do
        local btn = recipeBtns_[rec.id]
        if btn ~= nil then
            local ok = KitchenMenu.CheckIngredients(rec.id)
            local isSel = (rec.id == selectedId_)
            local label = ok and rec.shortName or (rec.shortName .. "!")
            btn:SetText(label)
            if isSel then
                btn:SetStyle({
                    backgroundColor = ok and SUNNY or CORAL,
                    borderColor = INK,
                    borderWidth = 2.5,
                    textColor = INK,
                })
            elseif not ok then
                btn:SetStyle({
                    backgroundColor = GRAY_BG,
                    borderColor = { 160, 148, 174, 255 },
                    borderWidth = 2,
                    textColor = GRAY_TXT,
                })
            else
                btn:SetStyle({
                    backgroundColor = PAPER2,
                    borderColor = INK,
                    borderWidth = 2,
                    textColor = INK,
                })
            end
        end
    end
    local selOk = KitchenMenu.CheckIngredients(selectedId_)
    if briefLabel_ ~= nil then
        briefLabel_:SetText(KitchenMenu.FormatStockBrief(selectedId_))
        briefLabel_:SetStyle({
            fontColor = selOk and { 92, 74, 122, 255 } or CORAL_DEEP,
        })
    end
    if shopBtn_ ~= nil then
        shopBtn_:SetVisible(not selOk)
    end
end

---@param parentRoot Panel|nil
---@param onSelect fun(id: string)
---@param onOpenMarket? fun()
function KitchenMenu.BuildUI(parentRoot, onSelect, onOpenMarket)
    onSelectCb_ = onSelect
    onOpenMarketCb_ = onOpenMarket
    if parentRoot == nil or barHost_ ~= nil then
        return
    end
    recipeBtns_ = {}
    ---@type Widget[]
    local rowChildren = {}
    for _, rec in ipairs(KitchenMenu.RECIPES) do
        local rid = rec.id
        local btn = UI.Button {
            text = rec.shortName,
            height = 21,
            paddingHorizontal = 6,
            fontSize = 10.2,
            borderRadius = 8,
            backgroundColor = PAPER2,
            hoverBackgroundColor = SUNNY,
            pressedBackgroundColor = CORAL,
            textColor = INK,
            borderWidth = 1.6,
            borderColor = INK,
            onClick = function()
                KitchenMenu.Select(rid)
            end,
        }
        recipeBtns_[rid] = btn
        rowChildren[#rowChildren + 1] = btn
    end

    briefLabel_ = UI.Label {
        text = "",
        fontSize = 9.5,
        fontWeight = "bold",
        fontColor = { 92, 74, 122, 255 },
        marginLeft = 3,
        pointerEvents = "none",
    }
    rowChildren[#rowChildren + 1] = briefLabel_

    shopBtn_ = UI.Button {
        text = "采购",
        height = 20,
        paddingHorizontal = 6,
        fontSize = 9.8,
        borderRadius = 7,
        backgroundColor = MINT,
        hoverBackgroundColor = { 126, 232, 188, 255 },
        pressedBackgroundColor = SUNNY,
        textColor = INK,
        borderWidth = 1.6,
        borderColor = INK,
        visible = false,
        onClick = function()
            if onOpenMarketCb_ ~= nil then
                onOpenMarketCb_()
            end
        end,
    }
    rowChildren[#rowChildren + 1] = shopBtn_

    local pill = UI.Panel {
        flexDirection = "row",
        alignItems = "center",
        gap = 3.5,
        paddingHorizontal = 6,
        paddingVertical = 2.5,
        backgroundColor = PAPER,
        borderRadius = 11,
        borderWidth = 2.0,
        borderColor = INK,
        boxShadow = AnimeUI.stickerShadow(2, 3, 110),
        children = rowChildren,
    }

    barHost_ = UI.Panel {
        position = "absolute",
        top = 62,
        left = 0,
        right = 0,
        alignItems = "center",
        pointerEvents = "box-none",
        visible = false,
        children = { pill },
    }
    parentRoot:AddChild(barHost_)

    if not stockBound_ then
        stockBound_ = true
        ShopEconomy.OnChange(function()
            RefreshBar()
        end)
    end
    RefreshBar()
end

---@param cb fun()|nil
function KitchenMenu.SetOpenMarketCallback(cb)
    onOpenMarketCb_ = cb
end

---@param id string
function KitchenMenu.Select(id)
    local rec = byId_[id]
    if rec == nil then
        return
    end
    selectedId_ = rec.id
    RefreshBar()
    if onSelectCb_ ~= nil then
        onSelectCb_(rec.id)
    end
end

---@return string
function KitchenMenu.GetSelectedId()
    return selectedId_
end

--- 动态约束选菜条的安全显示区，保证在任何手机横屏/窄屏下都 100% 避让右侧纸质小票与左侧灵动岛，零重叠！
---@param topPx number
---@param leftPx number
---@param rightReservePx number
function KitchenMenu.SetLayoutBounds(topPx, leftPx, rightReservePx)
    if barHost_ == nil then
        return
    end
    local t = math.floor(topPx + 0.5)
    local l = math.floor(math.max(0, leftPx) + 0.5)
    local r = math.floor(math.max(0, rightReservePx) + 0.5)
    if t == lastBarTop_ and l == lastBarLeft_ and r == lastBarRight_ then
        return
    end
    lastBarTop_ = t
    lastBarLeft_ = l
    lastBarRight_ = r
    barHost_:SetStyle({ top = t, left = l, right = r })
end

---@param visible boolean
function KitchenMenu.SetBarVisible(visible)
    if barVisible_ == visible then
        return
    end
    barVisible_ = visible
    if barHost_ ~= nil then
        barHost_:SetVisible(visible)
        if visible then
            RefreshBar()
        end
    end
end

--- 检测数字键 1-4 快捷选菜（仅在选菜条显示时响应）
function KitchenMenu.PollHotkeys()
    if not barVisible_ or input == nil then
        return
    end
    if input:GetKeyPress(KEY_1) then
        KitchenMenu.Select("friedRice")
    elseif input:GetKeyPress(KEY_2) then
        KitchenMenu.Select("stirClam")
    elseif input:GetKeyPress(KEY_3) then
        KitchenMenu.Select("beefBallSoup")
    elseif input:GetKeyPress(KEY_4) then
        KitchenMenu.Select("prawnPorridge")
    end
end

return KitchenMenu
