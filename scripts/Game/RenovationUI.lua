-- Game/RenovationUI.lua
-- 动漫画风「店铺装修 · 叠楼扩建中心」弹窗：
--   · Tab 1「叠建楼层」：1F~4F 建筑剖面卡片，一键叠建 3F / 4F（楼梯塔与屋顶同步自动长高），支持快捷前往参观；
--   · Tab 2「硬装风格」：按楼层（含 1F）独立切换 4 套硬装主题（暖木复古 / 京都和风 / 霓虹赛博 / 轻奢红砖），实时 3D 换装；
--   · Tab 3「楼层软装」：为 2F~4F 独立布置 4 大特色设施（观景卡座 / 高空威士忌吧台 / 灯笼打卡墙 / 可走出雨夜观景阳台）；
--   · 所有装修与叠楼实时提升「装修魅力」与全店营业收益加成，自动本地存档。
local UI = require("urhox-libs/UI")
local AnimeUI = require("Game.AnimeUI")
local ShopEconomy = require("Game.ShopEconomy")
local RenovationState = require("Game.RenovationState")
local BuildingManager = require("Game.BuildingManager")
local Player = require("Game.Player")
local C = AnimeUI.C

local RenovationUI = {}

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
local SKY_DEEP   = { C.skyDeep[1], C.skyDeep[2], C.skyDeep[3], 255 }

---@class FloorCardRefs
---@field floor integer
---@field statusBadge Panel
---@field statusText Label
---@field infoLabel Label
---@field actionBtn Button
---@field visitBtn Button

---@class ThemeCardRefs
---@field def ThemeDef
---@field statusLabel Label
---@field actionBtn Button

---@class FurnCardRefs
---@field def FurnitureDef
---@field statusLabel Label
---@field actionBtn Button

local built_ = false
local isOpen_ = false
---@type "floors"|"themes"|"furniture"
local activeTab_ = "floors"
local selectedThemeFloor_ = 2
local selectedFurnFloor_ = 2

---@type (fun(open: boolean))|nil
local onOpenChange_
---@type (fun(floor: integer))|nil
local onVisitFloor_
---@type SoundSource|nil
local dingSrc_

---@type Panel|nil
local overlay_
---@type Label|nil
local summaryLabel_
---@type Label|nil
local coinsLabel_
---@type Panel|nil
local bannerBox_
---@type Label|nil
local bannerLabel_
local bannerTimer_ = 0.0

---@type table<string, Button>
local tabBtns_ = {}
---@type table<string, Panel>
local tabPanels_ = {}
---@type table<integer, Button>
local themeFloorBtns_ = {}
---@type table<integer, Button>
local furnFloorBtns_ = {}
---@type table<integer, FloorCardRefs>
local floorCards_ = {}
---@type table<string, ThemeCardRefs>
local themeCards_ = {}
---@type table<string, FurnCardRefs>
local furnCards_ = {}

local function PlayDing()
    if dingSrc_ == nil then
        return
    end
    local snd = cache:GetResource("Sound", "audio/sfx/bell_ding.mp3") --[[@as Sound|nil]]
    if snd ~= nil then
        dingSrc_:Play(snd, 0, 0.60)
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
    bannerTimer_ = 2.6
end

local function RefreshUI()
    if not built_ then
        return
    end
    local coins = ShopEconomy.GetCoins()
    local builtFloors = RenovationState.GetBuiltFloors()
    local charm = RenovationState.GetCharmScore()
    local bonusPct = math.floor(RenovationState.GetBonusRate() * 100 + 0.5)

    if selectedThemeFloor_ > builtFloors then
        selectedThemeFloor_ = builtFloors
    end
    if selectedFurnFloor_ > builtFloors then
        selectedFurnFloor_ = math.max(2, builtFloors)
    end

    if summaryLabel_ ~= nil then
        summaryLabel_:SetText(string.format("已建 %d/%d 层  ·  魅力 %d  ·  营业加成 +%d%%",
            builtFloors, RenovationState.MAX_FLOORS, charm, bonusPct))
    end
    if coinsLabel_ ~= nil then
        coinsLabel_:SetText(string.format("资金 ¥%d", coins))
    end

    -- Tab 切换高亮
    for _, key in ipairs({ "floors", "themes", "furniture" }) do
        local active = (activeTab_ == key)
        local btn = tabBtns_[key]
        if btn ~= nil then
            btn:SetStyle({
                backgroundColor = active and CORAL or PAPER2,
                textColor = active and WHITE or INK,
            })
        end
        local pan = tabPanels_[key]
        if pan ~= nil then
            pan:SetVisible(active)
        end
    end

    -- 1. 刷新「叠建楼层」卡片
    for f = 1, RenovationState.MAX_FLOORS do
        local ref = floorCards_[f]
        local def = RenovationState.GetFloorDef(f)
        if ref ~= nil and def ~= nil then
            local isBuilt = (f <= builtFloors)
            local isNext = (f == builtFloors + 1)
            if isBuilt then
                local tk = RenovationState.GetFloorTheme(f)
                local tdef = RenovationState.GetThemeDef(tk)
                local tname = tdef ~= nil and tdef.name or "暖木复古酒馆"
                local furnTxt = (f == 1)
                    and "炭火烧烤主厅 · 后厨双槽洗碗"
                    or string.format("软装 %d/%d 项", RenovationState.CountFloorFurniture(f), #RenovationState.FURNITURE_SETS)
                ref.statusText:SetText("已建成")
                ref.statusBadge:SetStyle({ backgroundColor = GREEN_DEEP })
                ref.infoLabel:SetText(string.format("风格：%s  ·  %s  ·  +%d%% 收益",
                    tname, furnTxt, math.floor(def.bonus * 100 + 0.5)))
                ref.actionBtn:SetVisible(false)
                ref.visitBtn:SetVisible(true)
            elseif isNext then
                local canAfford = coins >= def.cost
                ref.statusText:SetText("可加盖")
                ref.statusBadge:SetStyle({ backgroundColor = SUNNY_DEEP })
                ref.infoLabel:SetText(string.format("加盖解锁新整层 + 自动接长观景楼梯  ·  收益 +%d%%",
                    math.floor(def.bonus * 100 + 0.5)))
                ref.actionBtn:SetVisible(true)
                ref.actionBtn:SetText(string.format("加盖 %dF  ¥%d", f, def.cost))
                ref.actionBtn:SetStyle({
                    backgroundColor = canAfford and CORAL or PAPER3,
                    textColor = canAfford and WHITE or INK3,
                })
                ref.visitBtn:SetVisible(false)
            else
                ref.statusText:SetText("未解锁")
                ref.statusBadge:SetStyle({ backgroundColor = { 126, 118, 138, 255 } })
                ref.infoLabel:SetText(string.format("需先建成 %dF 后可继续向上叠建  ·  造价 ¥%d",
                    f - 1, def.cost))
                ref.actionBtn:SetVisible(true)
                ref.actionBtn:SetText(string.format("需先建 %dF", f - 1))
                ref.actionBtn:SetStyle({ backgroundColor = PAPER3, textColor = INK3 })
                ref.visitBtn:SetVisible(false)
            end
        end
    end

    -- 2. 刷新「硬装风格」目标楼层选择与风格卡
    for f = 1, RenovationState.MAX_FLOORS do
        local btn = themeFloorBtns_[f]
        if btn ~= nil then
            local unlocked = (f <= builtFloors)
            local sel = (f == selectedThemeFloor_)
            btn:SetVisible(unlocked)
            btn:SetStyle({
                backgroundColor = sel and SKY or PAPER2,
                textColor = INK,
            })
        end
    end
    local curTheme = RenovationState.GetFloorTheme(selectedThemeFloor_)
    for _, def in ipairs(RenovationState.THEMES) do
        local ref = themeCards_[def.key]
        if ref ~= nil then
            local owned = RenovationState.IsThemeOwned(def.key)
            local using = (curTheme == def.key)
            if using then
                ref.statusLabel:SetText(string.format("%dF 使用中", selectedThemeFloor_))
                ref.statusLabel:SetStyle({ fontColor = GREEN_DEEP })
                ref.actionBtn:SetText("当前风格")
                ref.actionBtn:SetStyle({ backgroundColor = PAPER3, textColor = INK3 })
            elseif owned then
                ref.statusLabel:SetText("已拥有 · 免费切换")
                ref.statusLabel:SetStyle({ fontColor = SKY_DEEP })
                ref.actionBtn:SetText(string.format("应用到 %dF", selectedThemeFloor_))
                ref.actionBtn:SetStyle({ backgroundColor = GREEN, textColor = INK })
            else
                local canAfford = coins >= def.cost
                ref.statusLabel:SetText(string.format("解锁 +%d%% 全店收益",
                    math.floor(def.bonus * 100 + 0.5)))
                ref.statusLabel:SetStyle({ fontColor = INK2 })
                ref.actionBtn:SetText(string.format("购买 ¥%d", def.cost))
                ref.actionBtn:SetStyle({
                    backgroundColor = canAfford and SUNNY or PAPER3,
                    textColor = canAfford and INK or INK3,
                })
            end
        end
    end

    -- 3. 刷新「楼层软装」目标楼层选择与软装卡
    for f = 2, RenovationState.MAX_FLOORS do
        local btn = furnFloorBtns_[f]
        if btn ~= nil then
            local unlocked = (f <= builtFloors)
            local sel = (f == selectedFurnFloor_)
            btn:SetVisible(unlocked)
            btn:SetStyle({
                backgroundColor = sel and SKY or PAPER2,
                textColor = INK,
            })
        end
    end
    for _, def in ipairs(RenovationState.FURNITURE_SETS) do
        local ref = furnCards_[def.key]
        if ref ~= nil then
            local installed = RenovationState.HasFurniture(selectedFurnFloor_, def.key)
            if installed then
                ref.statusLabel:SetText(string.format("%dF 已实景安装", selectedFurnFloor_))
                ref.statusLabel:SetStyle({ fontColor = GREEN_DEEP })
                ref.actionBtn:SetText("已安装")
                ref.actionBtn:SetStyle({ backgroundColor = PAPER3, textColor = INK3 })
            else
                local canAfford = coins >= def.cost
                ref.statusLabel:SetText(string.format("安装后 +%d%% 营业收益",
                    math.floor(def.bonus * 100 + 0.5)))
                ref.statusLabel:SetStyle({ fontColor = INK2 })
                ref.actionBtn:SetText(string.format("布置 ¥%d", def.cost))
                ref.actionBtn:SetStyle({
                    backgroundColor = canAfford and CORAL or PAPER3,
                    textColor = canAfford and WHITE or INK3,
                })
            end
        end
    end
end

---@param tab? "floors"|"themes"|"furniture"
function RenovationUI.Open(tab)
    if not built_ then
        return
    end
    if tab == "floors" or tab == "themes" or tab == "furniture" then
        activeTab_ = tab --[[@as "floors"|"themes"|"furniture"]]
    end
    -- 自动默认选中玩家当前所在的楼层，装修所见即所得
    local curF = BuildingManager.GetFloorAtY(Player.GetFeetY())
    local builtFloors = RenovationState.GetBuiltFloors()
    selectedThemeFloor_ = math.max(1, math.min(builtFloors, curF))
    selectedFurnFloor_ = math.max(2, math.min(builtFloors, curF >= 2 and curF or 2))

    isOpen_ = true
    if overlay_ ~= nil then
        overlay_:SetVisible(true)
    end
    RefreshUI()
    if onOpenChange_ ~= nil then
        onOpenChange_(true)
    end
end

function RenovationUI.Close()
    if not built_ or not isOpen_ then
        return
    end
    isOpen_ = false
    if overlay_ ~= nil then
        overlay_:SetVisible(false)
    end
    if onOpenChange_ ~= nil then
        onOpenChange_(false)
    end
end

---@return boolean
function RenovationUI.IsOpen()
    return isOpen_
end

---@param dt number
function RenovationUI.Update(dt)
    if bannerTimer_ > 0.0 then
        bannerTimer_ = bannerTimer_ - dt
        if bannerTimer_ <= 0.0 and bannerBox_ ~= nil then
            bannerBox_:SetVisible(false)
        end
    end
end

--- 构建「叠建楼层」内容页
---@return Panel
local function BuildFloorsTab()
    local listChildren = {} ---@type any[]
    for f = RenovationState.MAX_FLOORS, 1, -1 do
        local def = RenovationState.GetFloorDef(f)
        if def ~= nil then
            local statusText = UI.Label {
                text = "已建成", fontSize = 11, fontWeight = "bold", fontColor = WHITE,
            }
            local statusBadge = UI.Panel {
                paddingHorizontal = 9, paddingVertical = 3, borderRadius = 10,
                backgroundColor = GREEN_DEEP,
                children = { statusText },
            }
            local infoLabel = UI.Label {
                text = def.subtitle, fontSize = 12, fontColor = INK2,
            }
            local actionBtn = UI.Button {
                text = string.format("加盖 %dF ¥%d", f, def.cost),
                height = 36, paddingHorizontal = 16, fontSize = 13, borderRadius = 12,
                backgroundColor = CORAL, hoverBackgroundColor = CORAL_DEEP,
                pressedBackgroundColor = CORAL_DEEP, textColor = WHITE,
                borderWidth = 2.5, borderColor = INK,
                onClick = function()
                    local ok, msg = RenovationState.BuildNextFloor(f)
                    if ok then
                        PlayDing()
                        selectedThemeFloor_ = f
                        selectedFurnFloor_ = math.max(2, f)
                    end
                    ShowBanner(msg, ok)
                    RefreshUI()
                end,
            }
            local visitBtn = UI.Button {
                text = "前往参观", height = 34, paddingHorizontal = 14,
                fontSize = 12, borderRadius = 11,
                backgroundColor = SKY, hoverBackgroundColor = SKY_DEEP,
                pressedBackgroundColor = SKY_DEEP, textColor = INK,
                borderWidth = 2, borderColor = INK,
                onClick = function()
                    RenovationUI.Close()
                    if onVisitFloor_ ~= nil then
                        onVisitFloor_(f)
                    end
                end,
            }

            floorCards_[f] = {
                floor = f,
                statusBadge = statusBadge,
                statusText = statusText,
                infoLabel = infoLabel,
                actionBtn = actionBtn,
                visitBtn = visitBtn,
            }

            local floorBadgeColor = (f == 1) and CORAL_DEEP
                or ((f == 2) and SUNNY_DEEP or ((f == 3) and SKY_DEEP or GREEN_DEEP))

            listChildren[#listChildren + 1] = UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center",
                justifyContent = "space-between", gap = 10,
                paddingHorizontal = 13, paddingVertical = 8,
                backgroundColor = WHITE, borderRadius = 14,
                borderWidth = 2.5, borderColor = INK,
                boxShadow = AnimeUI.hardShadow(2, 3, 95),
                children = {
                    UI.Panel {
                        flexDirection = "row", alignItems = "center", gap = 11,
                        flexGrow = 1, flexShrink = 1,
                        children = {
                            UI.Panel {
                                width = 46, height = 46, borderRadius = 12,
                                backgroundColor = floorBadgeColor,
                                borderWidth = 2.5, borderColor = INK,
                                justifyContent = "center", alignItems = "center",
                                children = {
                                    UI.Label {
                                        text = def.short, fontSize = 18, fontWeight = "bold",
                                        fontColor = WHITE,
                                    },
                                },
                            },
                            UI.Panel {
                                flexDirection = "column", gap = 2, flexGrow = 1, flexShrink = 1,
                                children = {
                                    UI.Panel {
                                        flexDirection = "row", alignItems = "center", gap = 8,
                                        children = {
                                            UI.Label {
                                                text = def.title, fontSize = 14, fontWeight = "bold",
                                                fontColor = INK,
                                            },
                                            statusBadge,
                                        },
                                    },
                                    UI.Label {
                                        text = def.subtitle, fontSize = 11, fontColor = INK3,
                                    },
                                    infoLabel,
                                },
                            },
                        },
                    },
                    UI.Panel {
                        flexDirection = "row", alignItems = "center", gap = 8,
                        children = { actionBtn, visitBtn },
                    },
                },
            }
        end
    end

    return UI.Panel {
        width = "100%", flexGrow = 1, flexBasis = 0, flexDirection = "column", gap = 7,
        children = {
            UI.Panel {
                paddingHorizontal = 12, paddingVertical = 6, borderRadius = 11,
                backgroundColor = PAPER2, borderWidth = 2, borderColor = { C.ink[1], C.ink[2], C.ink[3], 60 },
                children = {
                    UI.Label {
                        text = "提示：1F 西墙暖木拱门内就是「全景玻璃双跑楼梯塔」，进店左转可直接走楼梯上每一层！叠建新楼层时楼梯与屋顶自动长高。",
                        fontSize = 11, fontWeight = "bold", fontColor = INK2,
                    },
                },
            },
            UI.ScrollView {
                width = "100%", flexGrow = 1, flexBasis = 0,
                scrollY = true, showScrollbar = true,
                children = {
                    UI.Panel {
                        width = "100%", flexDirection = "column", gap = 7, padding = 2,
                        children = listChildren,
                    },
                },
            },
        },
    }
end

--- 构建「硬装风格」内容页
---@return Panel
local function BuildThemesTab()
    local selectorChildren = {
        UI.Label { text = "选择装修楼层：", fontSize = 13, fontWeight = "bold", fontColor = INK },
    } ---@type any[]
    for f = 1, RenovationState.MAX_FLOORS do
        local btn = UI.Button {
            text = string.format("%dF", f), height = 32, paddingHorizontal = 14,
            fontSize = 13, borderRadius = 11,
            backgroundColor = PAPER2, hoverBackgroundColor = SKY,
            pressedBackgroundColor = SKY_DEEP, textColor = INK,
            borderWidth = 2, borderColor = INK,
            onClick = function()
                selectedThemeFloor_ = f
                RefreshUI()
            end,
        }
        themeFloorBtns_[f] = btn
        selectorChildren[#selectorChildren + 1] = btn
    end

    local cards = {} ---@type any[]
    for _, def in ipairs(RenovationState.THEMES) do
        local statusLabel = UI.Label {
            text = "", fontSize = 12, fontWeight = "bold", fontColor = INK2,
        }
        local actionBtn = UI.Button {
            text = "应用", height = 34, paddingHorizontal = 14,
            fontSize = 13, borderRadius = 11,
            backgroundColor = SUNNY, hoverBackgroundColor = SUNNY_DEEP,
            pressedBackgroundColor = SUNNY_DEEP, textColor = INK,
            borderWidth = 2, borderColor = INK,
            onClick = function()
                local ok, msg = RenovationState.ApplyTheme(selectedThemeFloor_, def.key)
                if ok then
                    PlayDing()
                end
                ShowBanner(msg, ok)
                RefreshUI()
            end,
        }
        themeCards_[def.key] = {
            def = def, statusLabel = statusLabel, actionBtn = actionBtn,
        }

        cards[#cards + 1] = UI.Panel {
            width = "48.6%", flexDirection = "column", gap = 8,
            padding = 12, backgroundColor = WHITE, borderRadius = 15,
            borderWidth = 2.5, borderColor = INK,
            boxShadow = AnimeUI.hardShadow(2, 3, 95),
            children = {
                -- 3 色材质预览色条（地板 / 护墙板 / 灯光氛围）
                UI.Panel {
                    width = "100%", height = 28, flexDirection = "row", gap = 4,
                    children = {
                        UI.Panel {
                            flexGrow = 1, height = "100%", borderRadius = 7,
                            backgroundColor = { def.swatchFloor[1], def.swatchFloor[2], def.swatchFloor[3], 255 },
                            borderWidth = 1.5, borderColor = INK,
                            justifyContent = "center", alignItems = "center",
                            children = { UI.Label { text = "地板", fontSize = 10, fontWeight = "bold", fontColor = WHITE } },
                        },
                        UI.Panel {
                            flexGrow = 1, height = "100%", borderRadius = 7,
                            backgroundColor = { def.swatchWall[1], def.swatchWall[2], def.swatchWall[3], 255 },
                            borderWidth = 1.5, borderColor = INK,
                            justifyContent = "center", alignItems = "center",
                            children = { UI.Label { text = "墙面", fontSize = 10, fontWeight = "bold", fontColor = WHITE } },
                        },
                        UI.Panel {
                            flexGrow = 1, height = "100%", borderRadius = 7,
                            backgroundColor = { def.swatchGlow[1], def.swatchGlow[2], def.swatchGlow[3], 255 },
                            borderWidth = 1.5, borderColor = INK,
                            justifyContent = "center", alignItems = "center",
                            children = { UI.Label { text = "灯带", fontSize = 10, fontWeight = "bold", fontColor = INK } },
                        },
                    },
                },
                UI.Label { text = def.name, fontSize = 15, fontWeight = "bold", fontColor = INK },
                UI.Label { text = def.desc, fontSize = 11, fontColor = INK2 },
                UI.Panel {
                    width = "100%", flexDirection = "row", alignItems = "center",
                    justifyContent = "space-between",
                    children = { statusLabel, actionBtn },
                },
            },
        }
    end

    return UI.Panel {
        width = "100%", flexGrow = 1, flexBasis = 0, flexDirection = "column", gap = 10,
        visible = false,
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 8,
                paddingHorizontal = 12, paddingVertical = 7, borderRadius = 12,
                backgroundColor = PAPER2,
                children = selectorChildren,
            },
            UI.ScrollView {
                width = "100%", flexGrow = 1, flexBasis = 0,
                scrollY = true, showScrollbar = true,
                children = {
                    UI.Panel {
                        width = "100%", flexDirection = "row", flexWrap = "wrap",
                        gap = 10, padding = 2,
                        children = cards,
                    },
                },
            },
        },
    }
end

--- 构建「楼层软装」内容页
---@return Panel
local function BuildFurnitureTab()
    local selectorChildren = {
        UI.Label { text = "布置目标楼层：", fontSize = 13, fontWeight = "bold", fontColor = INK },
    } ---@type any[]
    for f = 2, RenovationState.MAX_FLOORS do
        local btn = UI.Button {
            text = string.format("%dF", f), height = 32, paddingHorizontal = 14,
            fontSize = 13, borderRadius = 11,
            backgroundColor = PAPER2, hoverBackgroundColor = SKY,
            pressedBackgroundColor = SKY_DEEP, textColor = INK,
            borderWidth = 2, borderColor = INK,
            onClick = function()
                selectedFurnFloor_ = f
                RefreshUI()
            end,
        }
        furnFloorBtns_[f] = btn
        selectorChildren[#selectorChildren + 1] = btn
    end
    selectorChildren[#selectorChildren + 1] = UI.Label {
        text = "（1F 为炭火烧烤功能区，2F~4F 可自由加装特色设施）",
        fontSize = 11, fontColor = INK3,
    }

    local cards = {} ---@type any[]
    for _, def in ipairs(RenovationState.FURNITURE_SETS) do
        local statusLabel = UI.Label {
            text = "", fontSize = 12, fontWeight = "bold", fontColor = INK2,
        }
        local actionBtn = UI.Button {
            text = string.format("布置 ¥%d", def.cost),
            height = 34, paddingHorizontal = 14, fontSize = 13, borderRadius = 11,
            backgroundColor = CORAL, hoverBackgroundColor = CORAL_DEEP,
            pressedBackgroundColor = CORAL_DEEP, textColor = WHITE,
            borderWidth = 2, borderColor = INK,
            onClick = function()
                local ok, msg = RenovationState.InstallFurniture(selectedFurnFloor_, def.key)
                if ok then
                    PlayDing()
                end
                ShowBanner(msg, ok)
                RefreshUI()
            end,
        }
        furnCards_[def.key] = {
            def = def, statusLabel = statusLabel, actionBtn = actionBtn,
        }

        cards[#cards + 1] = UI.Panel {
            width = "48.6%", flexDirection = "column", gap = 8,
            padding = 13, backgroundColor = WHITE, borderRadius = 15,
            borderWidth = 2.5, borderColor = INK,
            boxShadow = AnimeUI.hardShadow(2, 3, 95),
            children = {
                UI.Panel {
                    width = "100%", flexDirection = "row", alignItems = "center",
                    justifyContent = "space-between",
                    children = {
                        UI.Label { text = def.name, fontSize = 15, fontWeight = "bold", fontColor = INK },
                        UI.Panel {
                            paddingHorizontal = 8, paddingVertical = 2, borderRadius = 9,
                            backgroundColor = { def.badgeColor[1], def.badgeColor[2], def.badgeColor[3], 255 },
                            children = {
                                UI.Label { text = def.tag, fontSize = 11, fontWeight = "bold", fontColor = WHITE },
                            },
                        },
                    },
                },
                UI.Label { text = def.desc, fontSize = 11, fontColor = INK2 },
                UI.Panel {
                    width = "100%", flexDirection = "row", alignItems = "center",
                    justifyContent = "space-between",
                    children = { statusLabel, actionBtn },
                },
            },
        }
    end

    return UI.Panel {
        width = "100%", flexGrow = 1, flexBasis = 0, flexDirection = "column", gap = 10,
        visible = false,
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 8,
                paddingHorizontal = 12, paddingVertical = 7, borderRadius = 12,
                backgroundColor = PAPER2,
                children = selectorChildren,
            },
            UI.ScrollView {
                width = "100%", flexGrow = 1, flexBasis = 0,
                scrollY = true, showScrollbar = true,
                children = {
                    UI.Panel {
                        width = "100%", flexDirection = "row", flexWrap = "wrap",
                        gap = 10, padding = 2,
                        children = cards,
                    },
                },
            },
        },
    }
end

---@param scene Scene
---@param parentRoot Panel
---@param opts { onOpenChange?: fun(open: boolean), onVisitFloor?: fun(floor: integer) }
function RenovationUI.Build(scene, parentRoot, opts)
    if built_ then
        return
    end
    built_ = true
    opts = opts or {}
    onOpenChange_ = opts.onOpenChange
    onVisitFloor_ = opts.onVisitFloor

    local sndNode = scene:CreateChild("RenovationUISound")
    dingSrc_ = sndNode:CreateComponent("SoundSource") --[[@as SoundSource]]
    dingSrc_.soundType = SOUND_EFFECT

    summaryLabel_ = UI.Label {
        text = "已建 2/4 层 · 魅力 95 · 营业加成 +11%",
        fontSize = 12, fontWeight = "bold", fontColor = INK2,
    }
    coinsLabel_ = UI.Label {
        text = "资金 ¥180", fontSize = 15, fontWeight = "bold", fontColor = SUNNY_DEEP,
    }
    bannerLabel_ = UI.Label {
        text = "", fontSize = 13, fontWeight = "bold", fontColor = WHITE,
    }
    bannerBox_ = UI.Panel {
        width = "100%", paddingHorizontal = 14, paddingVertical = 7, borderRadius = 11,
        backgroundColor = GREEN_DEEP, visible = false,
        children = { bannerLabel_ },
    }

    local tabs = {
        { key = "floors", label = "叠建楼层 (1F~4F)" },
        { key = "themes", label = "硬装风格 (地板/墙/灯)" },
        { key = "furniture", label = "楼层软装 (卡座/吧台/阳台)" },
    }
    local tabRowChildren = {} ---@type any[]
    for _, t in ipairs(tabs) do
        local btn = UI.Button {
            text = t.label, height = 36, paddingHorizontal = 14,
            fontSize = 13, borderRadius = 12,
            backgroundColor = PAPER2, hoverBackgroundColor = CORAL,
            pressedBackgroundColor = CORAL_DEEP, textColor = INK,
            borderWidth = 2.5, borderColor = INK,
            onClick = function()
                activeTab_ = t.key
                RefreshUI()
            end,
        }
        tabBtns_[t.key] = btn
        tabRowChildren[#tabRowChildren + 1] = btn
    end

    tabPanels_["floors"] = BuildFloorsTab()
    tabPanels_["themes"] = BuildThemesTab()
    tabPanels_["furniture"] = BuildFurnitureTab()

    local modal = UI.Panel {
        width = 920, height = 570,
        flexDirection = "column", gap = 10, padding = 16,
        backgroundColor = PAPER, borderRadius = 22,
        borderWidth = 3.5, borderColor = INK,
        boxShadow = AnimeUI.stickerShadow(6, 8, 165),
        children = {
            -- 顶部标题栏
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center",
                justifyContent = "space-between",
                children = {
                    UI.Panel {
                        flexDirection = "column", gap = 2,
                        children = {
                            UI.Label {
                                text = "店铺装修 · 叠楼扩建", fontSize = 22, fontWeight = "bold",
                                fontColor = CORAL_DEEP,
                            },
                            summaryLabel_,
                        },
                    },
                    UI.Panel {
                        flexDirection = "row", alignItems = "center", gap = 10,
                        children = {
                            UI.Panel {
                                paddingHorizontal = 12, paddingVertical = 6, borderRadius = 12,
                                backgroundColor = PAPER2, borderWidth = 2.5, borderColor = INK,
                                children = { coinsLabel_ },
                            },
                            UI.Button {
                                text = "关闭", height = 36, paddingHorizontal = 14,
                                fontSize = 13, borderRadius = 12,
                                backgroundColor = PAPER2, hoverBackgroundColor = CORAL,
                                pressedBackgroundColor = CORAL_DEEP, textColor = INK,
                                borderWidth = 2.5, borderColor = INK,
                                onClick = function()
                                    RenovationUI.Close()
                                end,
                            },
                        },
                    },
                },
            },
            -- 提示横幅
            bannerBox_,
            -- 分类标签栏
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", gap = 10,
                children = tabRowChildren,
            },
            -- 内容主区
            tabPanels_["floors"],
            tabPanels_["themes"],
            tabPanels_["furniture"],
        },
    }

    overlay_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        backgroundColor = { 16, 12, 34, 155 },
        justifyContent = "center", alignItems = "center",
        visible = false,
        children = { modal },
    }
    parentRoot:AddChild(overlay_)

    ShopEconomy.OnChange(RefreshUI)
    RenovationState.OnChange(function()
        RefreshUI()
    end)
    RefreshUI()
    print("[RenovationUI] 动漫画风店铺装修与叠楼扩建中心已挂载")
end

return RenovationUI
