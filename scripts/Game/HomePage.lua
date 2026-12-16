-- 像素风游戏首页 + 老板账本（采购食材 / 店铺装修）
-- 布局：全屏雨夜像素背景 + 左侧主菜单 + 老板账本弹层
local UI = require("urhox-libs/UI")
local PixelUI = require("Game.PixelUI")
local Ledger = require("Game.Ledger")

local P = PixelUI.COL
local HomePage = {}

local SHOP_PREVIEW = "image/pixel_shop_topdown_20261215141852.png"

-- ===== 状态 =====
local compact_ = false
local built_ = false
local homeVisible_ = false
local ledgerOpen_ = false
---@type "ingredient"|"decor"
local activeTab_ = "ingredient"
---@type table<string, integer>
local cart_ = {}

---@class HomePageOptions
---@field getCoins fun(): integer
---@field addCoins fun(delta: integer): integer
---@field getDay fun(): integer
---@field getDayTarget fun(day: integer): integer
---@field onStartBusiness fun()
---@field onDecorChange fun(key: string, owned: integer)|nil
---@field onTreeChange fun(key: string, stock: integer)|nil
---@field onHomeView fun(active: boolean)|nil
---@field onBlockChange fun(blocked: boolean)|nil

---@type HomePageOptions
local opts_ = {
    getCoins = function()
        return 0
    end,
    addCoins = function(delta)
        return delta
    end,
    getDay = function()
        return 1
    end,
    getDayTarget = function(day)
        return 120
    end,
    onStartBusiness = function() end,
    onDecorChange = nil,
    onTreeChange = nil,
    onHomeView = nil,
    onBlockChange = nil,
}

-- ===== 控件引用 =====
---@type Panel|nil
local root_
---@type Panel|nil
local ledgerRoot_
---@type Label|nil
local homeMoneyLabel_
---@type Label|nil
local homeDayLabel_
---@type Label|nil
local homeTargetLabel_
---@type Label|nil
local homeCompactInfo_
---@type Panel[] 
local homePips_ = {}
---@type Panel[] 
local previewPips_ = {}
---@type Label|nil
local ledgerMoneyLabel_
---@type Button|nil
local tabIngredientBtn_
---@type Button|nil
local tabDecorBtn_
---@type Panel|nil
local ingredientPage_
---@type Panel|nil
local decorPage_
---@type Label|nil
local cartTotalLabel_
---@type Label|nil
local cartBalanceLabel_
---@type Label|nil
local cartCountLabel_
---@type Label|nil
local cartBarTotalLabel_
---@type Panel|nil
local cartLinesContent_
---@type Label|nil
local decorComfortLabel_
---@type Label|nil
local decorOwnedLabel_
---@type Label|nil
local decorNextLabel_

---@class IngredientCardRef
---@field qty Label
---@field stock Label
---@type table<string, IngredientCardRef>
local ingredientCards_ = {}

---@class DecorCardRef
---@field owned Label
---@field button Button
---@type table<string, DecorCardRef>
local decorCards_ = {}

---@class TreeCardRef
---@field stock Label
---@field planted Label
---@field button Button
---@type table<string, TreeCardRef>
local treeCards_ = {}

-- ===== 小工具 =====
---@param n integer
---@return string
local function Money(n)
    return "¥" .. tostring(math.floor(n))
end

---@param text string
---@param size number
---@param color table|nil
---@param extra table|nil
---@return Label
local function Txt(text, size, color, extra)
    return PixelUI.Label(text, size, color, extra)
end

---@return Panel
local function Spacer()
    return UI.Panel { flexGrow = 1 }
end

---@param children Widget[]
---@param gap? number
---@param extra? table
---@return Panel
local function Row(children, gap, extra)
    local props = {
        width = "100%",
        flexDirection = "row",
        alignItems = "center",
        gap = gap or 0,
        children = children,
    }
    if extra ~= nil then
        for k, v in pairs(extra) do
            props[k] = v
        end
    end
    return UI.Panel(props)
end

---@param count integer
---@param size integer
---@return Panel[]
local function MakePips(count, size)
    local pips = {}
    for i = 1, count do
        pips[i] = UI.Panel {
            width = size,
            height = size,
            backgroundColor = P.recess,
            borderWidth = 2,
            borderColor = P.border,
        }
    end
    return pips
end

---@param pips Panel[]
---@param rating integer
local function RefreshPips(pips, rating)
    for i, pip in ipairs(pips) do
        pip:SetStyle({ backgroundColor = (i <= rating) and P.amber or P.recess })
    end
end

--- 像素提示条
---@param message string
---@param kind? "info"|"success"|"warning"
function HomePage.Toast(message, kind)
    local t = kind or "info"
    if t == "success" then
        UI.Toast.SuccessGlobal(message, 2.2)
    elseif t == "warning" then
        UI.Toast.WarningGlobal(message, 2.2)
    else
        UI.Toast.InfoGlobal(message, 2.2)
    end
end

-- ===== 购物车 =====
---@param key string
---@return integer
local function CartQty(key)
    return cart_[key] or 0
end

---@return integer total
---@return integer count
local function CartTotal()
    local total = 0
    local count = 0
    for _, item in ipairs(Ledger.INGREDIENTS) do
        local q = cart_[item.key] or 0
        if q > 0 then
            total = total + item.price * q
            count = count + q
        end
    end
    return total, count
end

---@return integer
local function Coins()
    return opts_.getCoins()
end

---@type fun()
local RefreshCart

---@param key string
---@param delta integer
local function ChangeCart(key, delta)
    local q = (cart_[key] or 0) + delta
    if q < 0 then q = 0 end
    if q > 99 then q = 99 end
    cart_[key] = q
    RefreshCart()
end

local function ClearCart()
    for _, item in ipairs(Ledger.INGREDIENTS) do
        cart_[item.key] = 0
    end
    RefreshCart()
end

local function ConfirmPurchase()
    local total, count = CartTotal()
    if count == 0 then
        HomePage.Toast("先点 + 选择要进的货", "info")
        return
    end
    local coins = Coins()
    if total > coins then
        HomePage.Toast(string.format("资金不够，还差 %s", Money(total - coins)), "warning")
        return
    end
    opts_.addCoins(-total)
    for _, item in ipairs(Ledger.INGREDIENTS) do
        local q = cart_[item.key] or 0
        if q > 0 then
            Ledger.AddStock(item.key, q * item.pack)
            cart_[item.key] = 0
        end
    end
    RefreshCart()
    HomePage.Refresh()
    HomePage.Toast(string.format("进货完成，食材已入库 · 花费 %s", Money(total)), "success")
end

---@param item DecorDef
local function BuyDecor(item)
    if item.owned >= item.max then
        HomePage.Toast("这件已经布置到上限了", "info")
        return
    end
    if Coins() < item.price then
        HomePage.Toast("资金不够，先营业赚点钱吧", "warning")
        return
    end
    opts_.addCoins(-item.price)
    item.owned = item.owned + 1
    if opts_.onDecorChange ~= nil then
        opts_.onDecorChange(item.key, item.owned)
    end
    HomePage.Refresh()
    HomePage.Toast(string.format("已布置「%s」", item.name), "success")
end

RefreshCart = function()
    local total, count = CartTotal()
    -- 食材卡片上的数量与库存
    for _, item in ipairs(Ledger.INGREDIENTS) do
        local ref = ingredientCards_[item.key]
        if ref ~= nil then
            ref.qty:SetText(tostring(cart_[item.key] or 0))
            ref.stock:SetText(string.format("库存 %d %s", item.stock, item.unit))
        end
    end
    if cartTotalLabel_ ~= nil then
        cartTotalLabel_:SetText(Money(total))
    end
    if cartBarTotalLabel_ ~= nil then
        cartBarTotalLabel_:SetText(Money(total))
    end
    if cartCountLabel_ ~= nil then
        cartCountLabel_:SetText(string.format("已选 %d 份", count))
    end
    if cartBalanceLabel_ ~= nil then
        cartBalanceLabel_:SetText(Money(Coins()))
    end
    -- 进货单明细
    if cartLinesContent_ ~= nil then
        cartLinesContent_:ClearChildren()
        if count == 0 then
            cartLinesContent_:AddChild(Txt("还没有选货", compact_ and 10 or 11, P.dim, { marginTop = 6 }))
        else
            for _, item in ipairs(Ledger.INGREDIENTS) do
                local q = cart_[item.key] or 0
                if q > 0 then
                    cartLinesContent_:AddChild(UI.Panel {
                        width = "100%",
                        flexDirection = "row",
                        alignItems = "center",
                        paddingVertical = 2,
                        children = {
                            Txt(item.name, compact_ and 10 or 12, P.text),
                            Txt(" x" .. tostring(q), compact_ and 10 or 12, P.dim),
                            Spacer(),
                            Txt(Money(item.price * q), compact_ and 10 or 12, P.amber),
                        },
                    })
                end
            end
        end
    end
end

--- 刷新首页与账本上的所有数字
function HomePage.Refresh()
    local coins = Coins()
    local day = opts_.getDay()
    if homeMoneyLabel_ ~= nil then
        homeMoneyLabel_:SetText(Money(coins))
    end
    if homeDayLabel_ ~= nil then
        homeDayLabel_:SetText("第 " .. tostring(day) .. " 天")
    end
    if homeTargetLabel_ ~= nil then
        homeTargetLabel_:SetText(Money(opts_.getDayTarget(day)))
    end
    if homeCompactInfo_ ~= nil then
        homeCompactInfo_:SetText(string.format("第 %d 天 · 目标 %s", day, Money(opts_.getDayTarget(day))))
    end
    if ledgerMoneyLabel_ ~= nil then
        ledgerMoneyLabel_:SetText(Money(coins))
    end
    RefreshPips(homePips_, Ledger.Rating())
    RefreshPips(previewPips_, Ledger.Rating())
    if decorComfortLabel_ ~= nil then
        decorComfortLabel_:SetText(tostring(Ledger.TotalComfort()))
    end
    if decorOwnedLabel_ ~= nil then
        decorOwnedLabel_:SetText(string.format("已布置 %d 件", Ledger.TotalOwned()))
    end
    if decorNextLabel_ ~= nil then
        local need = Ledger.NextRatingComfort()
        if need == nil then
            decorNextLabel_:SetText("已是满级口碑")
        else
            decorNextLabel_:SetText(string.format("再 +%d 舒适度升级", need - Ledger.TotalComfort()))
        end
    end
    for _, item in ipairs(Ledger.DECOR) do
        local ref = decorCards_[item.key]
        if ref ~= nil then
            ref.owned:SetText(string.format("%d/%d", item.owned, item.max))
            ref.button:SetDisabled(item.owned >= item.max)
            ref.button:SetText(item.owned >= item.max and "已布置" or ("购买 " .. Money(item.price)))
        end
    end
    for _, tree in ipairs(Ledger.TREES) do
        local ref = treeCards_[tree.key]
        if ref ~= nil then
            ref.stock:SetText(string.format("树苗 %d 棵", tree.stock))
            ref.planted:SetText(string.format("已种 %d/%d", tree.planted, tree.max))
            local full = tree.planted + tree.stock >= tree.max
            ref.button:SetDisabled(full)
            ref.button:SetText(full and "已种满" or ("买树苗 " .. Money(tree.price)))
        end
    end
    RefreshCart()
end

-- ===== 首页 =====
-- 结构：左上品牌与资金 / 左侧标题 + 两个按钮 / 右侧留给 3D 店铺场景，全程不加黑幕
local function BuildHome(parent)
    local edge = compact_ and 14 or 40
    local titleSize = compact_ and 20 or 34
    local subSize = compact_ and 9 or 12

    -- 左上角：品牌
    ---@type Panel
    local brand
    if compact_ then
        brand = Row({
            Txt("清馨", 22, P.amber, { whiteSpace = "nowrap" }),
            UI.Panel { width = 2, height = 14, backgroundColor = P.amber, marginHorizontal = 6 },
            UI.Panel {
                flexDirection = "column",
                gap = 0,
                children = {
                    Txt("快餐店", 11, P.text, { whiteSpace = "nowrap" }),
                    Txt("雨夜营业中", 7, P.dim, { whiteSpace = "nowrap" }),
                },
            },
        }, 0, { alignItems = "flex-end" })
    else
        brand = Row({
            Txt("清馨", 46, P.amber, { lineHeight = 1.0, whiteSpace = "nowrap" }),
            UI.Panel { width = 2, height = 32, backgroundColor = P.amber, marginHorizontal = 12 },
            UI.Panel {
                flexDirection = "column",
                gap = 3,
                children = {
                    Txt("快餐店", 18, P.text, { whiteSpace = "nowrap" }),
                    Txt("雨夜营业中 · 炉火不熄", 10, P.dim, { whiteSpace = "nowrap" }),
                },
            },
        }, 0, { alignItems = "flex-end" })
    end

    -- 资金 / 天数 / 目标 / 评级
    local infoCard
    if compact_ then
        homeMoneyLabel_ = Txt(Money(Coins()), 13, P.amber)
        homeCompactInfo_ = Txt("第 1 天 · 目标 " .. Money(opts_.getDayTarget(opts_.getDay())), 8, P.dim)
        homePips_ = MakePips(5, 8)
        local pipRow = UI.Panel { flexDirection = "row", gap = 2, children = homePips_ }
        infoCard = PixelUI.Panel(P.panel, {
            alignSelf = "flex-start",
            paddingHorizontal = 8,
            paddingVertical = 4,
            flexDirection = "row",
            alignItems = "center",
            gap = 6,
            children = {
                Txt("资金", 8, P.dim),
                homeMoneyLabel_,
                homeCompactInfo_,
                pipRow,
            },
        })
    else
        homeMoneyLabel_ = Txt(Money(Coins()), 20, P.amber)
        homeDayLabel_ = Txt("第 " .. tostring(opts_.getDay()) .. " 天", 11, P.text)
        homeTargetLabel_ = Txt(Money(opts_.getDayTarget(opts_.getDay())), 11, P.amber)
        homePips_ = MakePips(5, 12)
        local pipRow = UI.Panel { flexDirection = "row", gap = 3, children = homePips_ }
        infoCard = PixelUI.Panel(P.panel, {
            alignSelf = "flex-start",
            paddingHorizontal = 12,
            paddingVertical = 8,
            flexDirection = "row",
            alignItems = "center",
            gap = 10,
            children = {
                Txt("资金", 10, P.dim),
                homeMoneyLabel_,
                UI.Panel { width = 2, height = 16, backgroundColor = P.border },
                homeDayLabel_,
                UI.Panel { width = 2, height = 16, backgroundColor = P.border },
                Txt("目标", 10, P.dim),
                homeTargetLabel_,
                UI.Panel { width = 2, height = 16, backgroundColor = P.border },
                pipRow,
            },
        })
    end

    -- 标题区：大标题 + 一行说明，左侧竖排
    local titleBlock
    if compact_ then
        titleBlock = UI.Panel {
            flexDirection = "column",
            gap = 3,
            children = {
                Row({
                    UI.Panel { width = 4, height = 14, backgroundColor = P.amber },
                    Txt("今晚照常开门吗？", titleSize, P.text, { whiteSpace = "nowrap" }),
                }, 7, { alignItems = "center" }),
                Txt("进门是客，落座是缘。", subSize, P.dim, { whiteSpace = "nowrap" }),
            },
        }
    else
        titleBlock = UI.Panel {
            flexDirection = "column",
            gap = 8,
            children = {
                Row({
                    UI.Panel {
                        width = 6,
                        height = titleSize,
                        backgroundColor = P.amber,
                        boxShadow = PixelUI.BEVEL_AMBER,
                    },
                    Txt("今晚照常开门吗？", titleSize, P.text, { whiteSpace = "nowrap" }),
                }, 12, { alignItems = "center" }),
                Txt("进门是客，落座是缘。灶上老卤咕嘟着，等你点灯开张。", subSize, P.dim, { whiteSpace = "nowrap" }),
            },
        }
    end

    -- 两个按钮：开始营业 / 老板账本（采购与装修都在账本里）
    local startBtn
    local ledgerBtn
    if compact_ then
        startBtn = PixelUI.Button {
            text = "开始营业",
            fontSize = 12,
            width = 128,
            height = 34,
            primary = true,
            onClick = function()
                HomePage.StartBusiness()
            end,
        }
        ledgerBtn = PixelUI.Button {
            text = "老板账本",
            fontSize = 12,
            width = 128,
            height = 34,
            primary = false,
            onClick = function()
                HomePage.OpenLedger("ingredient")
            end,
        }
    else
        startBtn = PixelUI.Button {
            text = "开始营业",
            fontSize = 20,
            width = 264,
            height = 54,
            primary = true,
            onClick = function()
                HomePage.StartBusiness()
            end,
        }
        ledgerBtn = PixelUI.Button {
            text = "老板账本",
            fontSize = 16,
            width = 264,
            height = 46,
            primary = false,
            onClick = function()
                HomePage.OpenLedger("ingredient")
            end,
        }
    end

    ---@type Panel
    local buttonCol
    if compact_ then
        buttonCol = Row({ startBtn, ledgerBtn }, 8)
    else
        buttonCol = UI.Panel {
            width = "auto",
            flexDirection = "column",
            gap = 12,
            children = { startBtn, ledgerBtn },
        }
    end

    -- 左上信息 + 左侧标题按钮：整组浮在场景上方，不占满屏、不加黑幕
    local leftColumn = UI.Panel {
        width = compact_ and "100%" or 470,
        height = "100%",
        flexDirection = "column",
        gap = compact_ and 7 or 16,
        children = {
            brand,
            infoCard,
            Spacer(),
            titleBlock,
            buttonCol,
            Spacer(),
        },
    }

    local content = UI.Panel {
        width = "100%",
        height = "100%",
        padding = edge,
        flexDirection = "column",
        pointerEvents = "box-none",
        children = { leftColumn },
    }

    root_ = UI.Panel {
        id = "homePage",
        position = "absolute",
        left = 0,
        top = 0,
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        zIndex = 200,
        children = { content },
    }

    parent:AddChild(root_)
end

-- ===== 老板账本 =====
---@param item IngredientDef
---@return Panel
local function BuildIngredientCard(item)
    local iconSize = compact_ and 38 or 54
    local nameSize = compact_ and 12 or 15
    local descSize = compact_ and 8 or 10
    local tinySize = compact_ and 8 or 9
    local priceSize = compact_ and 10 or 12
    local stepBtn = compact_ and 22 or 26
    local qtyLabel = Txt("0", compact_ and 13 or 15, P.text, {
        width = compact_ and 24 or 28,
        textAlign = "center",
    })
    local stockLabel = Txt(string.format("库存 %d %s", item.stock, item.unit), compact_ and 9 or 10, P.dim)
    local minusBtn = PixelUI.Button {
        text = "-",
        fontSize = compact_ and 14 or 16,
        width = stepBtn,
        height = stepBtn,
        primary = false,
        onClick = function()
            ChangeCart(item.key, -1)
        end,
    }
    local plusBtn = PixelUI.Button {
        text = "+",
        fontSize = compact_ and 14 or 16,
        width = stepBtn,
        height = stepBtn,
        primary = false,
        onClick = function()
            ChangeCart(item.key, 1)
        end,
    }
    local card = PixelUI.Panel(P.panelHi, {
        width = compact_ and "100%" or "48.6%",
        padding = compact_ and 7 or 10,
        flexDirection = "row",
        alignItems = "center",
        gap = compact_ and 7 or 10,
        children = {
            UI.Panel {
                width = iconSize,
                height = iconSize,
                backgroundImage = item.icon,
                backgroundFit = "contain",
                backgroundColor = P.panelDark,
                borderWidth = 2,
                borderColor = P.border,
                boxShadow = PixelUI.BEVEL_RECESS,
            },
            UI.Panel {
                flexGrow = 1,
                flexShrink = 1,
                flexDirection = "column",
                gap = 2,
                children = {
                    Txt(item.name, nameSize, P.text),
                    Txt(item.desc, descSize, P.dim, { maxLines = 1 }),
                    stockLabel,
                },
            },
            UI.Panel {
                flexDirection = "column",
                alignItems = "flex-end",
                gap = 4,
                children = {
                    Txt(Money(item.price) .. "/份", priceSize, P.amber),
                    Txt(string.format("每份+%d %s", item.pack, item.unit), tinySize, P.dim),
                    Row({ minusBtn, qtyLabel, plusBtn }, 3, { width = "auto" }),
                },
            },
        },
    })
    ingredientCards_[item.key] = { qty = qtyLabel, stock = stockLabel }
    return card
end

---@param item DecorDef
---@return Panel
local function BuildDecorCard(item)
    local iconSize = compact_ and 38 or 54
    local nameSize = compact_ and 12 or 15
    local descSize = compact_ and 8 or 10
    local buyH = compact_ and 24 or 30
    local ownedLabel = Txt(string.format("%d/%d", item.owned, item.max), compact_ and 10 or 12, P.dim)
    local buyBtn = PixelUI.Button {
        text = item.owned >= item.max and "已布置" or ("购买 " .. Money(item.price)),
        fontSize = compact_ and 10 or 12,
        width = compact_ and 66 or 88,
        height = buyH,
        primary = true,
        onClick = function()
            BuyDecor(item)
        end,
    }
    buyBtn:SetDisabled(item.owned >= item.max)
    local card = PixelUI.Panel(P.panelHi, {
        width = compact_ and "100%" or "48.6%",
        padding = compact_ and 7 or 10,
        flexDirection = "row",
        alignItems = "center",
        gap = compact_ and 7 or 10,
        children = {
            UI.Panel {
                width = iconSize,
                height = iconSize,
                backgroundImage = item.icon,
                backgroundFit = "contain",
                backgroundColor = P.panelDark,
                borderWidth = 2,
                borderColor = P.border,
                boxShadow = PixelUI.BEVEL_RECESS,
            },
            UI.Panel {
                flexGrow = 1,
                flexShrink = 1,
                flexDirection = "column",
                gap = 2,
                children = {
                    Txt(item.name, nameSize, P.text),
                    Txt(item.desc, descSize, P.dim, { maxLines = 1 }),
                    Txt(string.format("舒适度 +%d", item.comfort), compact_ and 9 or 10, P.amber),
                },
            },
            UI.Panel {
                flexDirection = "column",
                alignItems = "flex-end",
                gap = 4,
                children = { ownedLabel, buyBtn },
            },
        },
    })
    decorCards_[item.key] = { owned = ownedLabel, button = buyBtn }
    return card
end

---@return Panel
local function BuildIngredientPage()
    local gap = compact_ and 6 or 8
    local cards = {}
    for _, item in ipairs(Ledger.INGREDIENTS) do
        cards[#cards + 1] = BuildIngredientCard(item)
    end
    local listContent = UI.Panel {
        width = "100%",
        flexDirection = "row",
        flexWrap = "wrap",
        gap = gap,
        children = cards,
    }
    local list = UI.ScrollView {
        flexGrow = 1,
        flexBasis = 0,
        showScrollbar = true,
        children = { listContent },
    }

    ---@type Widget[]
    local children = { list }
    if compact_ then
        cartBarTotalLabel_ = Txt("¥0", 14, P.amber)
        children[#children + 1] = UI.Panel {
            width = "100%",
            height = 42,
            flexDirection = "row",
            alignItems = "center",
            gap = 7,
            paddingHorizontal = 8,
            backgroundColor = P.panelDark,
            borderWidth = 2,
            borderColor = P.border,
            children = {
                Txt("合计", 10, P.dim),
                cartBarTotalLabel_,
                Spacer(),
                PixelUI.Button {
                    text = "清空",
                    fontSize = 10,
                    width = 52,
                    height = 28,
                    primary = false,
                    onClick = function()
                        ClearCart()
                    end,
                },
                PixelUI.Button {
                    text = "确认采购",
                    fontSize = 11,
                    width = 96,
                    height = 32,
                    primary = true,
                    onClick = function()
                        ConfirmPurchase()
                    end,
                },
            },
        }
    else
        cartLinesContent_ = UI.Panel { width = "100%", flexDirection = "column", gap = 2 }
        cartTotalLabel_ = Txt("¥0", 20, P.amber)
        cartBalanceLabel_ = Txt("¥0", 12, P.dim)
        cartCountLabel_ = Txt("已选 0 份", 10, P.dim)
        children[#children + 1] = PixelUI.Panel(P.panelDark, {
            width = 238,
            padding = 12,
            flexDirection = "column",
            gap = 8,
            children = {
                Row({ Txt("今日进货单", 15, P.text), Spacer(), cartCountLabel_ }),
                PixelUI.Divider(),
                UI.ScrollView {
                    flexGrow = 1,
                    flexBasis = 0,
                    children = { cartLinesContent_ },
                },
                PixelUI.Divider(),
                Row({ Txt("合计", 11, P.dim), Spacer(), cartTotalLabel_ }),
                Row({ Txt("结余", 10, P.dim), Spacer(), cartBalanceLabel_ }),
                PixelUI.Button {
                    text = "确认采购",
                    fontSize = 14,
                    width = "100%",
                    height = 42,
                    primary = true,
                    onClick = function()
                        ConfirmPurchase()
                    end,
                },
                Txt("买来的食材会存进后厨库存", 9, P.dim, { whiteSpace = "normal" }),
            },
        })
    end

    return UI.Panel {
        flexGrow = 1,
        flexBasis = 0,
        width = "100%",
        flexDirection = compact_ and "column" or "row",
        gap = 10,
        padding = compact_ and 8 or 14,
        children = children,
    }
end


---@param item TreeDef
local function BuyTreeSapling(item)
    if item.planted + item.stock >= item.max then
        HomePage.Toast(string.format("「%s」最多养 %d 棵，已经够了", item.name, item.max), "info")
        return
    end
    if Coins() < item.price then
        HomePage.Toast("资金不够，先营业赚点钱吧", "warning")
        return
    end
    opts_.addCoins(-item.price)
    Ledger.BuyTreeSapling(item.key)
    if opts_.onTreeChange ~= nil then
        opts_.onTreeChange(item.key, item.stock)
    end
    HomePage.Refresh()
    HomePage.Toast(string.format("买下了一棵「%s」树苗，去店门口种下吧", item.name), "success")
end

---@param item TreeDef
---@return Panel
local function BuildTreeCard(item)
    local iconSize = compact_ and 38 or 54
    local nameSize = compact_ and 12 or 15
    local descSize = compact_ and 8 or 10
    local buyH = compact_ and 24 or 30
    local stockLabel = Txt(string.format("树苗 %d 棵", item.stock), compact_ and 9 or 10, P.text)
    local plantedLabel = Txt(string.format("已种 %d/%d", item.planted, item.max), compact_ and 9 or 10, P.dim)
    local buyBtn = PixelUI.Button {
        text = "买树苗 " .. Money(item.price),
        fontSize = compact_ and 10 or 12,
        width = compact_ and 70 or 96,
        height = buyH,
        primary = true,
        onClick = function()
            BuyTreeSapling(item)
        end,
    }
    local card = PixelUI.Panel(P.panelHi, {
        width = compact_ and "100%" or "48.6%",
        padding = compact_ and 7 or 10,
        flexDirection = "row",
        alignItems = "center",
        gap = compact_ and 7 or 10,
        children = {
            UI.Panel {
                width = iconSize,
                height = iconSize,
                backgroundImage = item.icon,
                backgroundFit = "contain",
                backgroundColor = P.panelDark,
                borderWidth = 2,
                borderColor = P.border,
                boxShadow = PixelUI.BEVEL_RECESS,
            },
            UI.Panel {
                flexGrow = 1,
                flexShrink = 1,
                flexDirection = "column",
                gap = 2,
                children = {
                    Txt(item.name, nameSize, P.text),
                    Txt(item.desc, descSize, P.dim, { maxLines = 1 }),
                    Txt(string.format("舒适度 +%d / 棵", item.comfort), compact_ and 9 or 10, P.amber),
                },
            },
            UI.Panel {
                flexDirection = "column",
                alignItems = "flex-end",
                gap = 4,
                children = { stockLabel, plantedLabel, buyBtn },
            },
        },
    })
    treeCards_[item.key] = { stock = stockLabel, planted = plantedLabel, button = buyBtn }
    return card
end

---@return Panel
local function BuildDecorPage()
    local gap = compact_ and 6 or 8
    local cards = {}
    for _, item in ipairs(Ledger.DECOR) do
        cards[#cards + 1] = BuildDecorCard(item)
    end
    cards[#cards + 1] = UI.Panel {
        width = "100%",
        flexDirection = "row",
        alignItems = "center",
        gap = 8,
        marginTop = 4,
        children = {
            UI.Panel { width = 4, height = compact_ and 12 or 14, backgroundColor = P.amber },
            Txt("门口种树", compact_ and 11 or 13, P.text),
            Txt("买树苗后在店门口自由选位置种下，可随时挪动", compact_ and 8 or 9, P.dim),
        },
    }
    for _, tree in ipairs(Ledger.TREES) do
        cards[#cards + 1] = BuildTreeCard(tree)
    end
    local listContent = UI.Panel {
        width = "100%",
        flexDirection = "row",
        flexWrap = "wrap",
        gap = gap,
        children = cards,
    }
    local list = UI.ScrollView {
        flexGrow = 1,
        flexBasis = 0,
        showScrollbar = true,
        children = { listContent },
    }

    ---@type Widget[]
    local children = { list }
    if compact_ then
        previewPips_ = MakePips(5, 10)
        decorComfortLabel_ = Txt("0", 14, P.amber)
        decorOwnedLabel_ = Txt("已布置 0 件", 9, P.dim)
        local pipRow = UI.Panel { flexDirection = "row", gap = 2, children = previewPips_ }
        children[#children + 1] = UI.Panel {
            width = "100%",
            height = 38,
            flexDirection = "row",
            alignItems = "center",
            gap = 7,
            paddingHorizontal = 8,
            backgroundColor = P.panelDark,
            borderWidth = 2,
            borderColor = P.border,
            children = {
                Txt("评级", 9, P.dim),
                pipRow,
                Spacer(),
                decorComfortLabel_,
                Txt("舒适度", 8, P.dim),
                decorOwnedLabel_,
            },
        }
    else
        previewPips_ = MakePips(5, 14)
        decorComfortLabel_ = Txt("0", 24, P.amber)
        decorOwnedLabel_ = Txt("已布置 0 件", 11, P.dim)
        decorNextLabel_ = Txt("再 +16 舒适度升级", 10, P.dim, { whiteSpace = "normal" })
        local pipRow = UI.Panel { flexDirection = "row", gap = 3, children = previewPips_ }
        children[#children + 1] = PixelUI.Panel(P.panelDark, {
            width = 238,
            padding = 12,
            flexDirection = "column",
            gap = 8,
            children = {
                UI.Panel {
                    width = "100%",
                    height = 112,
                    backgroundImage = SHOP_PREVIEW,
                    backgroundFit = "cover",
                    borderWidth = 2,
                    borderColor = P.border,
                    boxShadow = PixelUI.BEVEL_RECESS,
                },
                Row({ Txt("店铺评级", 12, P.text), Spacer(), pipRow }),
                Row({ Txt("舒适度", 10, P.dim), Spacer(), decorComfortLabel_ }),
                decorNextLabel_,
                PixelUI.Divider(),
                decorOwnedLabel_,
                Txt("装修越好，店铺口碑越高", 9, P.dim, { whiteSpace = "normal" }),
            },
        })
    end

    return UI.Panel {
        flexGrow = 1,
        flexBasis = 0,
        width = "100%",
        flexDirection = compact_ and "column" or "row",
        gap = 10,
        padding = compact_ and 8 or 14,
        children = children,
    }
end

local function RefreshTabs()
    local ingActive = activeTab_ == "ingredient"
    if tabIngredientBtn_ ~= nil then
        tabIngredientBtn_:SetStyle({
            backgroundColor = ingActive and P.amber or P.btnDark,
            hoverBackgroundColor = ingActive and P.amberHi or P.btnDarkHi,
            pressedBackgroundColor = ingActive and P.amberLo or P.panelDark,
            textColor = ingActive and P.ink or P.text,
        })
    end
    if tabDecorBtn_ ~= nil then
        tabDecorBtn_:SetStyle({
            backgroundColor = (not ingActive) and P.amber or P.btnDark,
            hoverBackgroundColor = (not ingActive) and P.amberHi or P.btnDarkHi,
            pressedBackgroundColor = (not ingActive) and P.amberLo or P.panelDark,
            textColor = (not ingActive) and P.ink or P.text,
        })
    end
    if ingredientPage_ ~= nil then
        ingredientPage_:SetVisible(ingActive)
    end
    if decorPage_ ~= nil then
        decorPage_:SetVisible(not ingActive)
    end
end

local function BuildLedger(parent)
    local pad = compact_ and 8 or 14
    local headerH = compact_ and 38 or 60

    local closeBtn = PixelUI.Button {
        text = "关闭",
        fontSize = compact_ and 10 or 12,
        width = compact_ and 52 or 66,
        height = compact_ and 26 or 30,
        primary = false,
        onClick = function()
            HomePage.CloseLedger()
        end,
    }
    ledgerMoneyLabel_ = Txt(Money(Coins()), compact_ and 13 or 15, P.amber)
    local moneyChip = PixelUI.Panel(P.recess, {
        paddingHorizontal = 8,
        paddingVertical = 4,
        flexDirection = "row",
        alignItems = "center",
        gap = 5,
        children = {
            Txt("资金", compact_ and 9 or 10, P.dim),
            ledgerMoneyLabel_,
        },
    })

    local header = UI.Panel {
        width = "100%",
        height = headerH,
        flexDirection = "row",
        alignItems = "center",
        paddingHorizontal = pad,
        gap = compact_ and 6 or 10,
        borderBottomWidth = 2,
        borderBottomColor = P.border,
        children = {
            UI.Panel {
                width = compact_ and 6 or 8,
                height = compact_ and 20 or 28,
                backgroundColor = P.amber,
                boxShadow = PixelUI.BEVEL_AMBER,
            },
            UI.Panel {
                flexDirection = "column",
                gap = 1,
                children = {
                    Txt("老板账本", compact_ and 15 or 22, P.text),
                    Txt("采购食材 · 装修店铺", compact_ and 8 or 10, P.dim),
                },
            },
            Spacer(),
            moneyChip,
            closeBtn,
        },
    }

    tabIngredientBtn_ = PixelUI.Button {
        text = "食材采购",
        fontSize = compact_ and 10 or 13,
        width = compact_ and 70 or 104,
        height = compact_ and 26 or 34,
        primary = false,
        onClick = function()
            HomePage.SetTab("ingredient")
        end,
    }
    tabDecorBtn_ = PixelUI.Button {
        text = "店铺装修",
        fontSize = compact_ and 10 or 13,
        width = compact_ and 70 or 104,
        height = compact_ and 26 or 34,
        primary = false,
        onClick = function()
            HomePage.SetTab("decor")
        end,
    }
    ---@type Widget[]
    local tabBarChildren = { tabIngredientBtn_, tabDecorBtn_, Spacer() }
    if not compact_ then
        tabBarChildren[#tabBarChildren + 1] = Txt("选购 -> 结算 -> 入库", 9, P.dim)
    end
    local tabBar = UI.Panel {
        width = "100%",
        flexDirection = "row",
        alignItems = "center",
        gap = 8,
        paddingHorizontal = pad,
        paddingVertical = compact_ and 6 or 8,
        borderBottomWidth = 2,
        borderBottomColor = P.border,
        children = tabBarChildren,
    }

    ingredientPage_ = BuildIngredientPage()
    decorPage_ = BuildDecorPage()
    decorPage_:SetVisible(false)

    local content = UI.Panel {
        flexGrow = 1,
        flexBasis = 0,
        width = "100%",
        flexDirection = "column",
        children = { ingredientPage_, decorPage_ },
    }

    local footer = UI.Panel {
        width = "100%",
        height = compact_ and 22 or 30,
        alignItems = "center",
        justifyContent = "center",
        borderTopWidth = 2,
        borderTopColor = P.border,
        children = {
            Txt("食材会存进后厨 · 装修提升店铺评级", compact_ and 8 or 10, P.dim),
        },
    }

    ---@type Widget[]
    local bookChildren = { header, tabBar, content }
    if not compact_ then
        bookChildren[#bookChildren + 1] = footer
    end

    local book = PixelUI.Panel(P.panel, {
        width = compact_ and "98%" or "92%",
        height = compact_ and "94%" or "86%",
        maxWidth = 1060,
        maxHeight = 640,
        flexDirection = "column",
        boxShadow = {
            { x = 6, y = 6, blur = 0, color = { 0, 0, 0, 170 } },
            { x = 2, y = 2, blur = 0, color = P.bevHi, inset = true },
            { x = -2, y = -2, blur = 0, color = P.bevLo, inset = true },
        },
        -- 吃掉账本面板内的空白点击，避免冒泡到遮罩层把账本关掉
        onClick = function() end,
        children = bookChildren,
    })

    ledgerRoot_ = UI.Panel {
        id = "ledgerOverlay",
        position = "absolute",
        left = 0,
        top = 0,
        width = "100%",
        height = "100%",
        backgroundColor = { 4, 6, 10, 175 },
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "auto",
        transition = "opacity 0.18s easeOut",
        zIndex = 300,
        -- 点账本外的暗色遮罩直接收起账本
        onClick = function()
            HomePage.CloseLedger()
        end,
        children = { book },
    }
    ledgerRoot_:SetVisible(false)
    parent:AddChild(ledgerRoot_)
    RefreshTabs()
end

-- ===== 对外接口 =====
function HomePage.IsBlocking()
    return homeVisible_ or ledgerOpen_
end

--- 首页画面当前是否显示（供外部在构建完成后同步 HUD 显隐）
---@return boolean
function HomePage.IsHomeVisible()
    return homeVisible_
end

local function NotifyBlock()
    if opts_.onBlockChange ~= nil then
        opts_.onBlockChange(HomePage.IsBlocking())
    end
end

---@param visible boolean
function HomePage.SetHomeVisible(visible)
    homeVisible_ = visible
    if root_ ~= nil then
        root_:SetVisible(visible)
    end
    if not visible and ledgerOpen_ then
        HomePage.CloseLedger()
    end
    if opts_.onHomeView ~= nil then
        opts_.onHomeView(visible)
    end
    NotifyBlock()
end

function HomePage.StartBusiness()
    HomePage.SetHomeVisible(false)
    opts_.onStartBusiness()
end

---@param tab? "ingredient"|"decor"
function HomePage.OpenLedger(tab)
    if ledgerRoot_ == nil then
        return
    end
    if tab == "ingredient" then
        activeTab_ = "ingredient"
    elseif tab == "decor" then
        activeTab_ = "decor"
    end
    HomePage.Refresh()
    RefreshTabs()
    ledgerRoot_:SetVisible(true)
    ledgerOpen_ = true
    NotifyBlock()
end

function HomePage.CloseLedger()
    if ledgerRoot_ == nil then
        return
    end
    ledgerRoot_:SetVisible(false)
    ledgerOpen_ = false
    NotifyBlock()
end

---@param tab "ingredient"|"decor"
function HomePage.SetTab(tab)
    activeTab_ = tab
    RefreshTabs()
end

---@param parent Widget
---@param options HomePageOptions
function HomePage.Build(parent, options)
    if built_ then
        return
    end
    if options ~= nil then
        opts_.getCoins = options.getCoins or opts_.getCoins
        opts_.addCoins = options.addCoins or opts_.addCoins
        opts_.getDay = options.getDay or opts_.getDay
        opts_.getDayTarget = options.getDayTarget or opts_.getDayTarget
        opts_.onStartBusiness = options.onStartBusiness or opts_.onStartBusiness
        opts_.onDecorChange = options.onDecorChange
        opts_.onTreeChange = options.onTreeChange
        opts_.onHomeView = options.onHomeView
        opts_.onBlockChange = options.onBlockChange
    end
    compact_ = PixelUI.Compact == true
    BuildHome(parent)
    BuildLedger(parent)
    SubscribeToEvent("KeyDown", "HomePageHandleKeyDown")
    HomePage.Refresh()
    HomePage.SetHomeVisible(true)
    built_ = true
    print("[清馨] 像素风首页与老板账本已就绪")
end

--- 全局键盘事件：ESC 关闭账本
---@param eventType string
---@param eventData KeyDownEventData
function HomePageHandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()
    if key == KEY_ESCAPE and ledgerOpen_ then
        HomePage.CloseLedger()
    end
end

return HomePage
