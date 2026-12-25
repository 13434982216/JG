-- Game/MarketUI.lua
-- 动漫画风「食材采购中心」弹窗：
--   · 三大分类（烧烤生串 9 种 / 吧台酒水 4 种 / 后厨食材 2 种）+ 「一键补齐缺货」；
--   · 左栏可滚动商品卡片（直接显示高清烤串/酒水插画、进价与卖价、实时库存进度条、+/- 批发选货）；
--   · 右栏「今日进货单」购物车明细、余额预览、确认进货（配清脆提示音）与资金见底应急周转兜底。
local UI = require("urhox-libs/UI")
local AnimeUI = require("Game.AnimeUI")
local ShopEconomy = require("Game.ShopEconomy")
local C = AnimeUI.C

local MarketUI = {}

local PAPER      = { C.paper[1], C.paper[2], C.paper[3], 255 }
local PAPER2     = { C.paper2[1], C.paper2[2], C.paper2[3], 255 }
local PAPER3     = { C.paper3[1], C.paper3[2], C.paper3[3], 255 }
local INK        = { C.ink[1], C.ink[2], C.ink[3], 255 }
local INK2       = { C.ink2[1], C.ink2[2], C.ink2[3], 255 }
local INK3       = { C.ink3[1], C.ink3[2], C.ink3[3], 255 }
local WHITE      = { 255, 255, 255, 255 }
local CORAL      = { C.coral[1], C.coral[2], C.coral[3], 255 }
local CORAL_DEEP = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 }
local SUNNY      = { C.sunny[1], C.sunny[2], C.sunny[3], 255 }
local SUNNY_DEEP = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 }
local GREEN      = { C.green[1], C.green[2], C.green[3], 255 }
local GREEN_DEEP = { C.greenDeep[1], C.greenDeep[2], C.greenDeep[3], 255 }
local SKY        = { C.sky[1], C.sky[2], C.sky[3], 255 }
local RED_DEEP   = { C.redDeep[1], C.redDeep[2], C.redDeep[3], 255 }

---@class MarketCardRefs
---@field def ShopItemDef
---@field root Panel
---@field stockLabel Label
---@field stockBadge Panel
---@field usageLabel Label
---@field barFill Panel
---@field barPreviewFill Panel
---@field qtyLabel Label
---@field minusBtn Button
---@field plusBtn Button

local built_ = false
local isOpen_ = false
---@type "bbq"|"drink"|"kitchen"
local activeTab_ = "bbq"
---@type table<string, integer>
local cart_ = {}

---@type (fun(open: boolean))|nil
local onOpenChange_ = nil
---@type SoundSource|nil
local dingSrc_ = nil

---@type Panel|nil
local overlay_
---@type Label|nil
local coinsLabel_
---@type Label|nil
local bannerLabel_
---@type Panel|nil
local bannerBox_
local bannerTimer_ = 0.0
---@type table<string, Button>
local tabBtns_ = {}
---@type table<string, Panel>
local catContainers_ = {}
---@type table<string, MarketCardRefs>
local cardRefs_ = {}
---@type Panel|nil
local cartListBox_
---@type Label|nil
local cartEmptyLabel_
---@type Label|nil
local cartTotalLabel_
---@type Label|nil
local cartRemainLabel_
---@type Button|nil
local checkoutBtn_
---@type Button|nil
local emergencyBtn_

local function PlayDing()
    if dingSrc_ == nil then
        return
    end
    local snd = cache:GetResource("Sound", "audio/sfx/bell_ding.mp3") --[[@as Sound|nil]]
    if snd ~= nil then
        dingSrc_:Play(snd, 0, 0.55)
    end
end

---@param text string
---@param ok boolean
local function ShowBanner(text, ok)
    if bannerBox_ == nil or bannerLabel_ == nil then
        return
    end
    bannerLabel_:SetText(text)
    bannerBox_:SetStyle({
        backgroundColor = ok and GREEN_DEEP or CORAL_DEEP,
    })
    bannerBox_:SetVisible(true)
    bannerTimer_ = 2.4
end

---@return integer totalCost
---@return integer totalQty
---@return integer lineCount
local function CalcCartSummary()
    local cost = 0
    local qty = 0
    local lines = 0
    for _, def in ipairs(ShopEconomy.ITEMS) do
        local q = cart_[def.key] or 0
        if q > 0 then
            cost = cost + q * def.cost
            qty = qty + q
            lines = lines + 1
        end
    end
    return cost, qty, lines
end

local function RefreshUI()
    if not built_ then
        return
    end
    local coins = ShopEconomy.GetCoins()
    if coinsLabel_ ~= nil then
        coinsLabel_:SetText(string.format("资金 ¥%d", coins))
    end

    -- 刷新标签页按钮与容器可见性
    for _, cat in ipairs({ "bbq", "drink", "kitchen" }) do
        local btn = tabBtns_[cat]
        local active = (activeTab_ == cat)
        if btn ~= nil then
            btn:SetStyle({
                backgroundColor = active and CORAL or PAPER2,
                textColor = active and WHITE or INK,
            })
        end
        local cont = catContainers_[cat]
        if cont ~= nil then
            cont:SetVisible(active)
        end
    end

    -- 刷新每张商品卡的真实余量 / 库容进度条、已用统计与采购预览条
    for _, def in ipairs(ShopEconomy.ITEMS) do
        local ref = cardRefs_[def.key]
        if ref ~= nil then
            local cur = ShopEconomy.GetStock(def.key)
            local maxS = math.max(1, def.maxStock)
            local used = ShopEconomy.GetUsed(def.key)
            local sel = cart_[def.key] or 0
            local statusCol
            local statusTxt
            if cur <= 0 then
                statusCol = CORAL_DEEP
                statusTxt = sel > 0 and string.format("0+%d/%d", sel, maxS) or string.format("缺货 0/%d", maxS)
            elseif cur < math.max(3, math.floor(def.safeStock * 0.5)) then
                statusCol = SUNNY_DEEP
                statusTxt = sel > 0 and string.format("%d+%d/%d", cur, sel, maxS) or string.format("%d/%d%s", cur, maxS, def.unit)
            else
                statusCol = GREEN_DEEP
                statusTxt = sel > 0 and string.format("%d+%d/%d", cur, sel, maxS) or string.format("%d/%d%s", cur, maxS, def.unit)
            end
            ref.stockLabel:SetText(statusTxt)
            ref.stockBadge:SetStyle({ backgroundColor = statusCol })
            ref.usageLabel:SetText(string.format("进¥%d 卖¥%d · 已用%d%s", def.cost, def.sellPrice, used, def.unit))
            local curRatio = math.max(0.0, math.min(1.0, cur / maxS))
            local afterRatio = math.max(curRatio, math.min(1.0, (cur + sel) / maxS))
            local addPct = math.max(0, math.floor((afterRatio - curRatio) * 100 + 0.5))
            ref.barFill:SetStyle({
                width = string.format("%d%%", math.floor(curRatio * 100 + 0.5)),
                backgroundColor = statusCol,
            })
            ref.barPreviewFill:SetStyle({
                width = string.format("%d%%", addPct),
            })
            ref.barPreviewFill:SetVisible(addPct > 0)
            if sel > 0 then
                ref.qtyLabel:SetText(string.format("+%d%s", sel, def.unit))
                ref.qtyLabel:SetStyle({ fontColor = CORAL_DEEP })
                ref.root:SetStyle({ borderColor = CORAL_DEEP, backgroundColor = { 255, 248, 232, 255 } })
            else
                ref.qtyLabel:SetText("0")
                ref.qtyLabel:SetStyle({ fontColor = INK3 })
                ref.root:SetStyle({ borderColor = INK, backgroundColor = PAPER })
            end
        end
    end

    -- 刷新右侧进货单购物车
    local totalCost, totalQty, lineCount = CalcCartSummary()
    if cartListBox_ ~= nil then
        cartListBox_:ClearChildren()
        if lineCount == 0 then
            if cartEmptyLabel_ ~= nil then
                cartEmptyLabel_:SetVisible(true)
            end
        else
            if cartEmptyLabel_ ~= nil then
                cartEmptyLabel_:SetVisible(false)
            end
            for _, def in ipairs(ShopEconomy.ITEMS) do
                local q = cart_[def.key] or 0
                if q > 0 then
                    local sub = q * def.cost
                    cartListBox_:AddChild(UI.Panel {
                        width = "100%", flexDirection = "row", alignItems = "center",
                        justifyContent = "space-between",
                        paddingHorizontal = 8, paddingVertical = 5,
                        backgroundColor = PAPER2, borderRadius = 10,
                        borderWidth = 2, borderColor = { C.ink[1], C.ink[2], C.ink[3], 80 },
                        children = {
                            UI.Label {
                                text = string.format("%s ×%d%s", def.short, q, def.unit),
                                fontSize = 13, fontWeight = "bold", fontColor = INK,
                                flexShrink = 1,
                            },
                            UI.Label {
                                text = string.format("¥%d", sub),
                                fontSize = 13, fontWeight = "bold", fontColor = CORAL_DEEP,
                            },
                        },
                    })
                end
            end
        end
    end

    if cartTotalLabel_ ~= nil then
        cartTotalLabel_:SetText(string.format("合计 ¥%d（%d 份）", totalCost, totalQty))
    end
    local remain = coins - totalCost
    if cartRemainLabel_ ~= nil then
        if totalQty == 0 then
            cartRemainLabel_:SetText(string.format("当前可用资金：¥%d", coins))
            cartRemainLabel_:SetStyle({ fontColor = INK2 })
        elseif remain >= 0 then
            cartRemainLabel_:SetText(string.format("进货后剩余：¥%d", remain))
            cartRemainLabel_:SetStyle({ fontColor = GREEN_DEEP })
        else
            cartRemainLabel_:SetText(string.format("资金不足，还差 ¥%d", -remain))
            cartRemainLabel_:SetStyle({ fontColor = RED_DEEP })
        end
    end
    if checkoutBtn_ ~= nil then
        local canBuy = totalQty > 0 and remain >= 0
        checkoutBtn_:SetText(totalQty > 0 and string.format("确认进货 (-¥%d)", totalCost) or "请先选择食材")
        checkoutBtn_:SetStyle({
            backgroundColor = canBuy and GREEN or PAPER3,
            textColor = canBuy and WHITE or INK3,
        })
    end
    if emergencyBtn_ ~= nil then
        emergencyBtn_:SetVisible(ShopEconomy.CanClaimEmergencyFund())
    end
end

---@param key string
---@param delta integer
local function AdjustCart(key, delta)
    local def = ShopEconomy.GetItem(key)
    if def == nil then
        return
    end
    local cur = ShopEconomy.GetStock(key)
    local room = math.max(0, def.maxStock - cur)
    local prev = cart_[key] or 0
    local nxt = math.max(0, math.min(room, prev + delta))
    if nxt == 0 then
        cart_[key] = nil
    else
        cart_[key] = nxt
    end
    RefreshUI()
end

--- 一键补齐所有低于安全库存的商品（预算内优先补最缺的）
local function AutoFillRestock()
    cart_ = {}
    local coins = ShopEconomy.GetCoins()
    local budget = coins
    -- 先按库存比例从低到高排序，最缺的先补
    local sorted = {} ---@type ShopItemDef[]
    for _, def in ipairs(ShopEconomy.ITEMS) do
        sorted[#sorted + 1] = def
    end
    table.sort(sorted, function(a, b)
        local ra = ShopEconomy.GetStock(a.key) / math.max(1, a.safeStock)
        local rb = ShopEconomy.GetStock(b.key) / math.max(1, b.safeStock)
        return ra < rb
    end)

    local addedLines = 0
    for _, def in ipairs(sorted) do
        local cur = ShopEconomy.GetStock(def.key)
        if cur < def.safeStock then
            local lack = def.safeStock - cur
            local packs = math.ceil(lack / def.pack)
            local qty = math.min(packs * def.pack, def.maxStock - cur)
            while qty > 0 and qty * def.cost > budget do
                qty = qty - def.pack
            end
            if qty > 0 then
                cart_[def.key] = qty
                budget = budget - qty * def.cost
                addedLines = addedLines + 1
            end
        end
    end
    if addedLines == 0 then
        ShowBanner("当前各项食材库存充足，无需补货！", true)
    else
        ShowBanner(string.format("已为您勾选 %d 种待补食材，点击右侧确认进货！", addedLines), true)
    end
    RefreshUI()
end

--- 构建一张商品卡片
---@param def ShopItemDef
---@return Panel
local function BuildItemCard(def)
    local iconWidget
    if def.image ~= nil then
        iconWidget = UI.Panel {
            width = 58, height = 58, borderRadius = 12,
            backgroundColor = PAPER2, borderWidth = 2, borderColor = INK,
            justifyContent = "center", alignItems = "center",
            padding = 4, flexShrink = 0,
            children = {
                UI.Panel {
                    width = "100%", height = "100%",
                    backgroundImage = def.image,
                    backgroundFit = "contain",
                    pointerEvents = "none",
                },
            },
        }
    else
        local bc = def.badgeColor
        iconWidget = UI.Panel {
            width = 58, height = 58, borderRadius = 12,
            backgroundColor = { bc[1], bc[2], bc[3], 255 },
            borderWidth = 2.5, borderColor = INK,
            justifyContent = "center", alignItems = "center",
            flexShrink = 0,
            children = {
                UI.Label {
                    text = def.badgeText, fontSize = 24, fontWeight = "bold",
                    fontColor = WHITE,
                    textStroke = { width = 2, color = INK },
                    pointerEvents = "none",
                },
            },
        }
    end

    local stockLabel = UI.Label {
        text = "库存 10", fontSize = 11, fontWeight = "bold", fontColor = WHITE,
        pointerEvents = "none",
    }
    local stockBadge = UI.Panel {
        paddingHorizontal = 7, paddingVertical = 2, borderRadius = 8,
        backgroundColor = GREEN_DEEP,
        children = { stockLabel },
    }
    local usageLabel = UI.Label {
        text = string.format("进¥%d 卖¥%d · 已用0%s", def.cost, def.sellPrice, def.unit),
        fontSize = 10.8, fontWeight = "bold", fontColor = INK2,
    }
    local barFill = UI.Panel {
        width = "30%", height = "100%", borderRadius = 4,
        backgroundColor = GREEN_DEEP,
    }
    local barPreviewFill = UI.Panel {
        width = "0%", height = "100%", borderRadius = 4,
        backgroundColor = SUNNY, visible = false,
    }
    local qtyLabel = UI.Label {
        text = "0", fontSize = 13, fontWeight = "bold", fontColor = INK3,
        width = 44, textAlign = "center",
    }
    local minusBtn = UI.Button {
        text = string.format("-%d", def.pack),
        height = 28, paddingHorizontal = 7, fontSize = 12, borderRadius = 9,
        backgroundColor = PAPER2, hoverBackgroundColor = PAPER3,
        pressedBackgroundColor = PAPER3, textColor = INK,
        borderWidth = 2, borderColor = INK,
        onClick = function()
            AdjustCart(def.key, -def.pack)
        end,
    }
    local plusBtn = UI.Button {
        text = string.format("+%d", def.pack),
        height = 28, paddingHorizontal = 7, fontSize = 12, borderRadius = 9,
        backgroundColor = SUNNY, hoverBackgroundColor = SUNNY_DEEP,
        pressedBackgroundColor = SUNNY_DEEP, textColor = INK,
        borderWidth = 2, borderColor = INK,
        onClick = function()
            AdjustCart(def.key, def.pack)
        end,
    }

    local card = UI.Panel {
        width = "48%", flexDirection = "column", gap = 6,
        paddingHorizontal = 10, paddingVertical = 9,
        backgroundColor = PAPER, borderRadius = 14,
        borderWidth = 2.5, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(3, 3, 95),
        children = {
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", gap = 9,
                children = {
                    iconWidget,
                    UI.Panel {
                        flexGrow = 1, flexShrink = 1, flexDirection = "column", gap = 3,
                        children = {
                            UI.Panel {
                                width = "100%", flexDirection = "row", alignItems = "center",
                                justifyContent = "space-between", gap = 4,
                                children = {
                                    UI.Label {
                                        text = def.name, fontSize = 14, fontWeight = "bold",
                                        fontColor = INK, flexShrink = 1,
                                    },
                                    stockBadge,
                                },
                            },
                            usageLabel,
                            -- 库存真实库容进度细条（绿/黄/红现存 + 琥珀金采购预览）
                            UI.Panel {
                                width = "100%", height = 8, borderRadius = 4,
                                flexDirection = "row", alignItems = "stretch",
                                backgroundColor = PAPER3, borderWidth = 1.5,
                                borderColor = { C.ink[1], C.ink[2], C.ink[3], 120 },
                                overflow = "hidden",
                                children = { barFill, barPreviewFill },
                            },
                        },
                    },
                },
            },
            -- 底部批发 +/- 行
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center",
                justifyContent = "space-between",
                children = {
                    UI.Label {
                        text = string.format("每份 ¥%d", def.cost * def.pack),
                        fontSize = 11, fontWeight = "bold", fontColor = INK3,
                    },
                    UI.Panel {
                        flexDirection = "row", alignItems = "center", gap = 4,
                        children = { minusBtn, qtyLabel, plusBtn },
                    },
                },
            },
        },
    }

    cardRefs_[def.key] = {
        def = def,
        root = card,
        stockLabel = stockLabel,
        stockBadge = stockBadge,
        usageLabel = usageLabel,
        barFill = barFill,
        barPreviewFill = barPreviewFill,
        qtyLabel = qtyLabel,
        minusBtn = minusBtn,
        plusBtn = plusBtn,
    }
    return card
end

--- 挂载食材采购中心弹窗到共享 UI 根
---@param scene Scene
---@param parentRoot Panel
---@param opts? { onOpenChange?: fun(open: boolean) }
function MarketUI.Build(scene, parentRoot, opts)
    if built_ then
        return
    end
    built_ = true
    onOpenChange_ = opts and opts.onOpenChange or nil

    local sndNode = scene:CreateChild("MarketAudio")
    dingSrc_ = sndNode:CreateComponent("SoundSource") --[[@as SoundSource]]

    coinsLabel_ = UI.Label {
        text = "资金 ¥180", fontSize = 15, fontWeight = "bold", fontColor = INK,
    }
    local coinsPill = UI.Panel {
        paddingHorizontal = 14, paddingVertical = 6, borderRadius = 14,
        backgroundColor = SUNNY, borderWidth = 2.5, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(2, 3, 100),
        children = { coinsLabel_ },
    }

    local closeBtn = UI.Button {
        text = "✕ 关闭", height = 34, paddingHorizontal = 14, fontSize = 13, borderRadius = 12,
        backgroundColor = PAPER2, hoverBackgroundColor = CORAL,
        pressedBackgroundColor = CORAL_DEEP, textColor = INK,
        borderWidth = 2.5, borderColor = INK,
        onClick = function()
            MarketUI.Close()
        end,
    }

    -- 分类标签按钮 + 一键补齐缺货（按当前目录实时计数）
    local tabMeta = {
        { id = "bbq",     label = string.format("烧烤生串 (%d)", #ShopEconomy.GetItemsByCategory("bbq")) },
        { id = "drink",   label = string.format("吧台酒水 (%d)", #ShopEconomy.GetItemsByCategory("drink")) },
        { id = "kitchen", label = string.format("后厨食材 (%d)", #ShopEconomy.GetItemsByCategory("kitchen")) },
    }
    local tabRowChildren = {} ---@type Widget[]
    for _, tm in ipairs(tabMeta) do
        local catId = tm.id
        local btn = UI.Button {
            text = tm.label, height = 34, paddingHorizontal = 14, fontSize = 13, borderRadius = 12,
            backgroundColor = PAPER2, hoverBackgroundColor = SUNNY,
            pressedBackgroundColor = CORAL_DEEP, textColor = INK,
            borderWidth = 2.5, borderColor = INK,
            onClick = function()
                activeTab_ = catId
                RefreshUI()
            end,
        }
        tabBtns_[catId] = btn
        tabRowChildren[#tabRowChildren + 1] = btn
    end
    local restockBtn = UI.Button {
        text = "一键补齐低库存", height = 34, paddingHorizontal = 14, fontSize = 13, borderRadius = 12,
        backgroundColor = SKY, hoverBackgroundColor = { 78, 186, 245, 255 },
        pressedBackgroundColor = { 58, 148, 236, 255 }, textColor = INK,
        borderWidth = 2.5, borderColor = INK,
        onClick = AutoFillRestock,
    }

    -- 三个分类的商品双列网格
    local scrollChildren = {} ---@type Widget[]
    for _, catId in ipairs({ "bbq", "drink", "kitchen" }) do
        local cards = {} ---@type Widget[]
        for _, def in ipairs(ShopEconomy.GetItemsByCategory(catId)) do
            cards[#cards + 1] = BuildItemCard(def)
        end
        local cont = UI.Panel {
            width = "100%", flexDirection = "row", flexWrap = "wrap",
            justifyContent = "space-between", gap = 9, padding = 4,
            visible = (catId == activeTab_),
            children = cards,
        }
        catContainers_[catId] = cont
        scrollChildren[#scrollChildren + 1] = cont
    end

    local goodsScroll = UI.ScrollView {
        flexGrow = 1, flexBasis = 0, width = "100%",
        scrollY = true, showScrollbar = true, scrollbarInteractive = true,
        paddingRight = 6,
        children = scrollChildren,
    }

    -- 右侧：进货单购物车
    cartEmptyLabel_ = UI.Label {
        text = "还没选货，点左侧「+」号\n或点上方「一键补齐低库存」",
        fontSize = 12, fontColor = INK3, textAlign = "center",
        marginTop = 26, whiteSpace = "normal",
    }
    cartListBox_ = UI.Panel {
        width = "100%", flexDirection = "column", gap = 6,
    }
    local cartScroll = UI.ScrollView {
        flexGrow = 1, flexBasis = 0, width = "100%",
        scrollY = true, showScrollbar = true,
        children = { cartEmptyLabel_, cartListBox_ },
    }
    cartTotalLabel_ = UI.Label {
        text = "合计 ¥0（0 份）", fontSize = 15, fontWeight = "bold", fontColor = INK,
    }
    cartRemainLabel_ = UI.Label {
        text = "当前可用资金：¥180", fontSize = 12, fontWeight = "bold", fontColor = INK2,
    }
    local clearBtn = UI.Button {
        text = "清空", height = 38, paddingHorizontal = 12, fontSize = 13, borderRadius = 12,
        backgroundColor = PAPER2, hoverBackgroundColor = PAPER3,
        pressedBackgroundColor = PAPER3, textColor = INK,
        borderWidth = 2.5, borderColor = INK,
        onClick = function()
            cart_ = {}
            RefreshUI()
        end,
    }
    checkoutBtn_ = UI.Button {
        text = "请先选择食材", height = 38, flexGrow = 1, flexShrink = 1,
        fontSize = 14, borderRadius = 12,
        backgroundColor = GREEN, hoverBackgroundColor = GREEN_DEEP,
        pressedBackgroundColor = GREEN_DEEP, textColor = WHITE,
        borderWidth = 2.5, borderColor = INK,
        onClick = function()
            local ok, _, _, msg = ShopEconomy.BuyCart(cart_)
            if ok then
                cart_ = {}
                PlayDing()
                ShowBanner(msg, true)
            else
                ShowBanner(msg, false)
            end
            RefreshUI()
        end,
    }
    emergencyBtn_ = UI.Button {
        text = "夜市应急周转 (+¥60)", height = 32, width = "100%",
        fontSize = 12, borderRadius = 10, visible = false,
        backgroundColor = SUNNY, hoverBackgroundColor = SUNNY_DEEP,
        pressedBackgroundColor = SUNNY_DEEP, textColor = INK,
        borderWidth = 2, borderColor = INK,
        onClick = function()
            if ShopEconomy.ClaimEmergencyFund() then
                PlayDing()
                ShowBanner("已领取 ¥60 应急进货款，快补齐食材继续营业吧！", true)
                RefreshUI()
            end
        end,
    }

    bannerLabel_ = UI.Label {
        text = "", fontSize = 13, fontWeight = "bold", fontColor = WHITE,
        textAlign = "center", pointerEvents = "none",
    }
    bannerBox_ = UI.Panel {
        width = "100%", paddingHorizontal = 14, paddingVertical = 6,
        borderRadius = 10, backgroundColor = GREEN_DEEP,
        borderWidth = 2, borderColor = INK,
        alignItems = "center", visible = false,
        children = { bannerLabel_ },
    }

    local modalCard = UI.Panel {
        width = "90%", height = "86%",
        flexDirection = "column", gap = 10,
        paddingHorizontal = 18, paddingVertical = 14,
        backgroundColor = PAPER2, borderRadius = 22,
        borderWidth = 3.5, borderColor = INK,
        boxShadow = AnimeUI.stickerShadow(6, 7, 150),
        children = {
            -- 顶栏
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center",
                justifyContent = "space-between", gap = 10,
                children = {
                    UI.Panel {
                        flexDirection = "column", gap = 1,
                        children = {
                            UI.Label {
                                text = "夜市批发市场 · 食材采购",
                                fontSize = 20, fontWeight = "bold", fontColor = CORAL_DEEP,
                                textStroke = { width = 1.5, color = WHITE },
                            },
                            UI.Label {
                                text = "补齐烧烤生串、吧台酒水与后厨招牌菜食材，库存实时同步到店里",
                                fontSize = 11, fontColor = INK2,
                            },
                        },
                    },
                    UI.Panel {
                        flexDirection = "row", alignItems = "center", gap = 10,
                        children = { coinsPill, closeBtn },
                    },
                },
            },
            -- 分类栏 + 一键补货
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center",
                justifyContent = "space-between", gap = 8,
                children = {
                    UI.Panel { flexDirection = "row", alignItems = "center", gap = 8, children = tabRowChildren },
                    restockBtn,
                },
            },
            -- 反馈横幅
            bannerBox_,
            -- 主体双栏（左商品网格 + 右进货单）
            UI.Panel {
                width = "100%", flexGrow = 1, flexBasis = 0,
                flexDirection = "row", gap = 12,
                children = {
                    UI.Panel {
                        flexGrow = 1, flexBasis = 0, flexShrink = 1, height = "100%",
                        flexDirection = "column",
                        backgroundColor = { 255, 248, 234, 255 }, borderRadius = 16,
                        borderWidth = 2.5, borderColor = INK, padding = 8,
                        children = { goodsScroll },
                    },
                    UI.Panel {
                        width = 256, flexShrink = 0, height = "100%",
                        flexDirection = "column", gap = 8,
                        padding = 12, backgroundColor = PAPER, borderRadius = 16,
                        borderWidth = 2.5, borderColor = INK,
                        boxShadow = AnimeUI.hardShadow(3, 4, 100),
                        children = {
                            UI.Label {
                                text = "今日进货清单", fontSize = 15, fontWeight = "bold",
                                fontColor = INK,
                            },
                            UI.Panel {
                                width = "100%", height = 2,
                                backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 45 },
                            },
                            cartScroll,
                            UI.Panel {
                                width = "100%", height = 2,
                                backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 45 },
                            },
                            cartTotalLabel_,
                            cartRemainLabel_,
                            emergencyBtn_,
                            UI.Panel {
                                width = "100%", flexDirection = "row", alignItems = "center", gap = 8,
                                children = { clearBtn, checkoutBtn_ },
                            },
                        },
                    },
                },
            },
        },
    }

    overlay_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        backgroundColor = { 16, 12, 32, 168 },
        justifyContent = "center", alignItems = "center",
        visible = false,
        children = { modalCard },
    }
    parentRoot:AddChild(overlay_)

    ShopEconomy.OnChange(function()
        if isOpen_ then
            RefreshUI()
        end
    end)
    RefreshUI()
    print(string.format("[MarketUI] 食材采购中心弹窗已就绪（%d 种商品 · 3 分类 · 一键补货）", #ShopEconomy.ITEMS))
end

---@param tab? "bbq"|"drink"|"kitchen"
function MarketUI.Open(tab)
    if not built_ or overlay_ == nil then
        return
    end
    if tab == "bbq" or tab == "drink" or tab == "kitchen" then
        activeTab_ = tab --[[@as "bbq"|"drink"|"kitchen"]]
    end
    isOpen_ = true
    overlay_:SetVisible(true)
    if bannerBox_ ~= nil then
        bannerBox_:SetVisible(false)
    end
    RefreshUI()
    if onOpenChange_ ~= nil then
        onOpenChange_(true)
    end
end

function MarketUI.Close()
    if not built_ or overlay_ == nil or not isOpen_ then
        return
    end
    isOpen_ = false
    overlay_:SetVisible(false)
    if onOpenChange_ ~= nil then
        onOpenChange_(false)
    end
end

---@return boolean
function MarketUI.IsOpen()
    return isOpen_
end

---@param dt number
function MarketUI.Update(dt)
    if bannerTimer_ > 0.0 then
        bannerTimer_ = bannerTimer_ - dt
        if bannerTimer_ <= 0.0 and bannerBox_ ~= nil then
            bannerBox_:SetVisible(false)
        end
    end
end

return MarketUI
