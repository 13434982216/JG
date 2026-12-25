-- Game/MainHomeUI.lua
-- 3D 实时店铺全景首页 + 游戏内底部迷你快捷入口栏：
--   · 加载完成后默认展示门店 3D 实时全景（含雨夜斜雨、水洼倒影、烟花、两把庭院大伞与后厨附楼），
--     支持鼠标/触屏在画面空白处自由拖拽环顾全景，松手后缓慢优雅摇移；
--   · 点击「开始营业」后相机平滑飞镜切入店内第一人称视角；点击「食材采购」直接呼出采购中心；
--   · 进入店内后底部居中保留两枚轻巧动漫画风胶囊按钮（采购 / 全景首页），与所有 HUD/摇杆零重叠。
local UI = require("urhox-libs/UI")
local AnimeUI = require("Game.AnimeUI")
local ShopEconomy = require("Game.ShopEconomy")
local RenovationState = require("Game.RenovationState")
local BuildingManager = require("Game.BuildingManager")
local ShopSignage = require("Game.ShopSignage")
local RainWeather = require("Game.RainWeather")
local Player = require("Game.Player")
local C = AnimeUI.C

local MainHomeUI = {}

-- 首页标题栏同款矢量品牌 Logo 组件（与 3D 门头圆形霓虹 Logo 100% 共享 ShopSignage.DrawBrandLogo）
local BrandLogoWidget = UI.Widget:Extend("BrandLogoWidget")

function BrandLogoWidget:Init(props)
    UI.Widget.Init(self, props)
end

---@param nvg NVGContextWrapper
function BrandLogoWidget:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local r = math.min(l.w, l.h) * 0.48
    local cx = l.x + l.w * 0.5
    local cy = l.y + l.h * 0.5
    -- 漫画硬投影 + 统一矢量品牌徽章
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx + 2, cy + 3, r + 2)
    nvgFillColor(nvg, AnimeUI.rgba(C.ink, 95))
    nvgFill(nvg)
    local styleKey = RenovationState.GetWholeStyle()
    ShopSignage.DrawBrandLogo(nvg, cx, cy, r, false, "sans", styleKey)
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, r)
    nvgStrokeColor(nvg, AnimeUI.rgba(C.ink, 255))
    nvgStrokeWidth(nvg, 2.5)
    nvgStroke(nvg)
end

local PAPER      = { C.paper[1], C.paper[2], C.paper[3], 255 }
local PAPER2     = { C.paper2[1], C.paper2[2], C.paper2[3], 255 }
local INK        = { C.ink[1], C.ink[2], C.ink[3], 255 }
local INK2       = { C.ink2[1], C.ink2[2], C.ink2[3], 255 }
local WHITE      = { 255, 255, 255, 255 }
local CORAL      = { C.coral[1], C.coral[2], C.coral[3], 255 }
local CORAL_DEEP = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 }
local SUNNY      = { C.sunny[1], C.sunny[2], C.sunny[3], 255 }
local SUNNY_DEEP = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 }
local SKY        = { C.sky[1], C.sky[2], C.sky[3], 255 }
local SKY_DEEP   = { C.skyDeep[1], C.skyDeep[2], C.skyDeep[3], 255 }
local GREEN_DEEP = { C.greenDeep[1], C.greenDeep[2], C.greenDeep[3], 255 }

-- 3D 全景镜头基准：随叠建楼层数自动调节构图中心、半径与俯瞰高度，1F~4F 全栋尽收眼底
local buildingFloors_ = 2
local LOOK_TARGET = Vector3(0.15, 4.25, 1.8)
local ORBIT_RADIUS = 19.6
local BASE_HEIGHT = 7.45
local FLY_DURATION = 0.68

local built_ = false
local homeActive_ = true
local hasEnteredOnce_ = false
local modalBlocked_ = false

-- 相机巡航与拖拽状态
local orbitClock_ = 0.0
local userYaw_ = -0.24       -- 略偏西侧构图：同屏展示正面红雨棚双伞 + 西侧全景玻璃楼梯塔 + 东侧后厨附楼！
local userHeight_ = 0.0
local dragging_ = false
local lastDragX_ = 0.0
local lastDragY_ = 0.0

-- 飞镜入店过渡状态
local flying_ = false
local flyT_ = 0.0
local flyFromPos_ = Vector3(0, 8, 20)
local flyFromLook_ = Vector3(0, 4, 2)

---@type Node|nil
local cameraNode_
---@type (fun())|nil
local onOpenMarket_
---@type (fun())|nil
local onOpenRenovation_
---@type (fun(active: boolean))|nil
local onHomeActiveChange_

-- UI 控件引用
---@type Panel|nil
local homeRoot_
---@type Panel|nil
local hudBar_
---@type Button|nil
local startBtn_
---@type Label|nil
local dayLabel_
---@type Label|nil
local coinsLabel_
---@type Label|nil
local stockLabel_
---@type Label|nil
local floorsLabel_
---@type Panel|nil
local alertBadge_
---@type Label|nil
local alertText_
---@type Button|nil
local weatherBtn_
---@type Button|nil
local hudWeatherBtn_
---@type Button|nil
local marketBtn_
---@type Button|nil
local hudMarketBtn_
---@type Label|nil
local hudCoinsLabel_
---@type Label|nil
local hudFloorLabel_
local lastFloorBadge_ = ""

---@param v number
---@param lo number
---@param hi number
---@return number
local function Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

---@param t number
---@return number
local function EaseInOutCubic(t)
    if t < 0.5 then
        return 4.0 * t * t * t
    end
    local f = -2.0 * t + 2.0
    return 1.0 - (f * f * f) * 0.5
end

---@param a Vector3
---@param b Vector3
---@param t number
---@return Vector3
local function LerpVec(a, b, t)
    return Vector3(
        a.x + (b.x - a.x) * t,
        a.y + (b.y - a.y) * t,
        a.z + (b.z - a.z) * t
    )
end

--- 根据建筑总楼层数自动更新全景构图基准（上下留出呼吸余量，从门前双伞水洼到屋顶红霓虹招牌全框不裁边）
---@param floors integer
function MainHomeUI.SetBuildingFloors(floors)
    buildingFloors_ = math.max(1, math.min(4, math.floor(floors or 2)))
    if buildingFloors_ == 1 then
        LOOK_TARGET = Vector3(0.3, 2.35, 2.2)
        ORBIT_RADIUS = 17.5
        BASE_HEIGHT = 5.95
    elseif buildingFloors_ == 2 then
        LOOK_TARGET = Vector3(-0.35, 5.20, 1.2)
        ORBIT_RADIUS = 24.5
        BASE_HEIGHT = 8.90
    elseif buildingFloors_ == 3 then
        LOOK_TARGET = Vector3(-0.35, 7.15, 0.8)
        ORBIT_RADIUS = 29.8
        BASE_HEIGHT = 11.40
    elseif buildingFloors_ == 4 then
        LOOK_TARGET = Vector3(-0.35, 8.65, 0.5)
        ORBIT_RADIUS = 37.5
        BASE_HEIGHT = 13.80
    end
end

--- 计算当前全景相机位置（自动缓动巡航 + 玩家自由拖拽偏移）
---@return Vector3
local function ComputePanoramaPos()
    local autoSway = math.sin(orbitClock_ * 0.14) * 0.28
    local angle = userYaw_ + autoSway
    local h = Clamp(BASE_HEIGHT + userHeight_, 3.0, BASE_HEIGHT + 7.5)
    local x = LOOK_TARGET.x + math.sin(angle) * ORBIT_RADIUS
    local z = LOOK_TARGET.z + math.cos(angle) * ORBIT_RADIUS
    return Vector3(x, h, z)
end

local function RefreshStatus()
    if not built_ then
        return
    end
    local day = ShopEconomy.GetDay()
    local coins = ShopEconomy.GetCoins()
    local totalStock = ShopEconomy.GetTotalStock()
    local outCount, lowCount = ShopEconomy.GetAlertCounts()
    local floors = RenovationState.GetBuiltFloors()
    local bonusPct = math.floor(RenovationState.GetBonusRate() * 100 + 0.5)

    if dayLabel_ ~= nil then
        dayLabel_:SetText(string.format("第 %d 天", day))
    end
    if coinsLabel_ ~= nil then
        coinsLabel_:SetText(string.format("资金 ¥%d", coins))
    end
    if stockLabel_ ~= nil then
        stockLabel_:SetText(string.format("库存 %d", totalStock))
    end
    if floorsLabel_ ~= nil then
        floorsLabel_:SetText(string.format("%d层大楼 · 加成+%d%%", floors, bonusPct))
    end
    if alertBadge_ ~= nil and alertText_ ~= nil then
        if outCount > 0 then
            alertText_:SetText(string.format("%d 种缺货！", outCount))
            alertBadge_:SetStyle({ backgroundColor = CORAL_DEEP })
            alertBadge_:SetVisible(true)
        elseif lowCount > 0 then
            alertText_:SetText(string.format("%d 种偏低", lowCount))
            alertBadge_:SetStyle({ backgroundColor = SUNNY_DEEP })
            alertBadge_:SetVisible(true)
        else
            alertBadge_:SetVisible(false)
        end
    end
    if marketBtn_ ~= nil then
        if outCount > 0 then
            marketBtn_:SetText(string.format("食材采购（%d 缺货）", outCount))
        else
            marketBtn_:SetText("食材采购")
        end
    end
    if startBtn_ ~= nil then
        startBtn_:SetText(hasEnteredOnce_ and "继续营业" or "开始营业")
    end
    local wMode = RainWeather.GetMode()
    local SNOW_BG = { 226, 244, 255, 255 }
    if weatherBtn_ ~= nil then
        if wMode == "snow" then
            weatherBtn_:SetText("飘雪中 · 切晴夜")
            weatherBtn_:SetStyle({ backgroundColor = SNOW_BG })
        elseif wMode == "rain" then
            weatherBtn_:SetText("雨夜中 · 切雪夜")
            weatherBtn_:SetStyle({ backgroundColor = SKY })
        else
            weatherBtn_:SetText("晴夜 · 切雨夜")
            weatherBtn_:SetStyle({ backgroundColor = SUNNY })
        end
    end
    if hudWeatherBtn_ ~= nil then
        if wMode == "snow" then
            hudWeatherBtn_:SetText("飘雪中")
            hudWeatherBtn_:SetStyle({ backgroundColor = SNOW_BG })
        elseif wMode == "rain" then
            hudWeatherBtn_:SetText("雨夜中")
            hudWeatherBtn_:SetStyle({ backgroundColor = SKY })
        else
            hudWeatherBtn_:SetText("晴夜")
            hudWeatherBtn_:SetStyle({ backgroundColor = SUNNY })
        end
    end
    if hudCoinsLabel_ ~= nil then
        hudCoinsLabel_:SetText(string.format("钱包 ¥%d", coins))
    end
    if hudMarketBtn_ ~= nil then
        if outCount > 0 then
            hudMarketBtn_:SetText(string.format("采购(%d缺)", outCount))
            hudMarketBtn_:SetStyle({ backgroundColor = CORAL, textColor = WHITE })
        elseif lowCount > 0 then
            hudMarketBtn_:SetText(string.format("采购(%d低)", lowCount))
            hudMarketBtn_:SetStyle({ backgroundColor = SUNNY, textColor = INK })
        else
            hudMarketBtn_:SetText("食材采购")
            hudMarketBtn_:SetStyle({ backgroundColor = SUNNY, textColor = INK })
        end
    end
end

local function SyncVisibility()
    if homeRoot_ ~= nil then
        homeRoot_:SetVisible(homeActive_ and not modalBlocked_)
    end
    if hudBar_ ~= nil then
        hudBar_:SetVisible((not homeActive_) and (not flying_) and (not modalBlocked_))
    end
end

--- 开始/恢复营业：触发平滑飞镜切入第一人称
function MainHomeUI.EnterGameplay()
    if not homeActive_ or flying_ then
        return
    end
    hasEnteredOnce_ = true
    homeActive_ = false
    dragging_ = false
    flying_ = true
    flyT_ = 0.0
    if cameraNode_ ~= nil then
        flyFromPos_ = cameraNode_.position
    else
        flyFromPos_ = ComputePanoramaPos()
    end
    flyFromLook_ = LOOK_TARGET
    SyncVisibility()
    RefreshStatus()
    print("[MainHomeUI] 开始飞镜切入店内营业视角")
end

--- 立即退出首页进入第一人称（供装修弹窗「前往参观」某楼层直达使用）
function MainHomeUI.ExitHomeInstant()
    hasEnteredOnce_ = true
    homeActive_ = false
    flying_ = false
    dragging_ = false
    SyncVisibility()
    RefreshStatus()
    if onHomeActiveChange_ ~= nil then
        onHomeActiveChange_(false)
    end
end

--- 返回 3D 全景首页
function MainHomeUI.ShowHome()
    flying_ = false
    homeActive_ = true
    dragging_ = false
    SyncVisibility()
    RefreshStatus()
    if onHomeActiveChange_ ~= nil then
        onHomeActiveChange_(true)
    end
    print("[MainHomeUI] 返回 3D 店铺全景首页")
end

---@param open boolean
function MainHomeUI.SetMarketOpen(open)
    modalBlocked_ = open and true or false
    if modalBlocked_ then
        dragging_ = false
    end
    SyncVisibility()
    RefreshStatus()
end

--- 供外部（如快捷键 R 切换天气）实时刷新天气与状态按钮文字
function MainHomeUI.RefreshStatus()
    RefreshStatus()
end

---@param open boolean
function MainHomeUI.SetModalOpen(open)
    MainHomeUI.SetMarketOpen(open)
end

---@return boolean
function MainHomeUI.IsHomeActive()
    return homeActive_ or flying_
end

---@param parentRoot Panel
---@param opts { cameraNode: Node, onOpenMarket?: fun(), onOpenRenovation?: fun(), onHomeActiveChange?: fun(active: boolean) }
function MainHomeUI.Build(parentRoot, opts)
    if built_ then
        return
    end
    built_ = true
    cameraNode_ = opts.cameraNode
    onOpenMarket_ = opts.onOpenMarket
    onOpenRenovation_ = opts.onOpenRenovation
    onHomeActiveChange_ = opts.onHomeActiveChange
    MainHomeUI.SetBuildingFloors(RenovationState.GetBuiltFloors())

    -- ===== 1. 首页顶部左侧：店名招牌 + 紧凑经营状态胶囊 =====
    dayLabel_ = UI.Label {
        text = "第 1 天", fontSize = 13, fontWeight = "bold", fontColor = WHITE,
    }
    coinsLabel_ = UI.Label {
        text = "资金 ¥180", fontSize = 14, fontWeight = "bold", fontColor = SUNNY_DEEP,
    }
    stockLabel_ = UI.Label {
        text = "库存 150", fontSize = 13, fontWeight = "bold", fontColor = INK2,
    }
    floorsLabel_ = UI.Label {
        text = "2层大楼 · 加成+11%", fontSize = 12, fontWeight = "bold", fontColor = GREEN_DEEP,
    }
    alertText_ = UI.Label {
        text = "", fontSize = 11, fontWeight = "bold", fontColor = WHITE,
    }
    alertBadge_ = UI.Panel {
        paddingHorizontal = 8, paddingVertical = 3, borderRadius = 10,
        backgroundColor = CORAL_DEEP, visible = false,
        children = { alertText_ },
    }

    local titleBlock = UI.Panel {
        position = "absolute", top = 16, left = 18,
        flexDirection = "column", alignItems = "flex-start", gap = 8,
        pointerEvents = "box-none",
        children = {
            -- 漫画风招牌徽章（左侧嵌入与 3D 门头一致的炭火月夜双串圆形品牌 Logo）
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 12,
                paddingHorizontal = 14, paddingVertical = 9,
                backgroundColor = PAPER, borderRadius = 20,
                borderWidth = 3.5, borderColor = INK,
                boxShadow = AnimeUI.stickerShadow(5, 6, 145),
                children = {
                    BrandLogoWidget:new({
                        width = 58, height = 58, pointerEvents = "none",
                    }),
                    UI.Panel {
                        flexDirection = "column", alignItems = "flex-start", gap = 2,
                        children = {
                            UI.Label {
                                text = "雨夜烧烤酒吧",
                                fontSize = 29, fontWeight = "bold", fontColor = CORAL_DEEP,
                                textStroke = { width = 2.0, color = WHITE },
                                textShadow = { offsetX = 2, offsetY = 3, blur = 0, color = { C.ink[1], C.ink[2], C.ink[3], 100 } },
                            },
                            UI.Label {
                                text = "炭火烧烤 · 铁锅炒饭 · 雨夜全景小馆",
                                fontSize = 12, fontWeight = "bold", fontColor = INK2,
                            },
                        },
                    },
                },
            },
            -- 经营状态横条
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 10,
                paddingHorizontal = 12, paddingVertical = 6,
                backgroundColor = PAPER, borderRadius = 15,
                borderWidth = 3, borderColor = INK,
                boxShadow = AnimeUI.hardShadow(3, 4, 120),
                children = {
                    UI.Panel {
                        paddingHorizontal = 8, paddingVertical = 2, borderRadius = 9,
                        backgroundColor = CORAL_DEEP,
                        children = { dayLabel_ },
                    },
                    coinsLabel_,
                    UI.Panel { width = 2, height = 13, backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 55 } },
                    stockLabel_,
                    UI.Panel { width = 2, height = 13, backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 55 } },
                    floorsLabel_,
                    alertBadge_,
                },
            },
        },
    }

    -- ===== 2. 首页顶部右侧：三态天气切换（雨夜 ⇄ 飘雪 ⇄ 晴夜）+ 视角复位小按钮 =====
    weatherBtn_ = UI.Button {
        text = "雨夜中 · 切雪夜", height = 36, paddingHorizontal = 14,
        fontSize = 13, borderRadius = 14,
        backgroundColor = SKY, hoverBackgroundColor = SKY_DEEP,
        pressedBackgroundColor = SKY_DEEP, textColor = INK,
        borderWidth = 3, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(3, 4, 120),
        onClick = function()
            RainWeather.CycleMode()
            RefreshStatus()
        end,
    }
    local resetCamBtn = UI.Button {
        text = "全景复位", height = 36, paddingHorizontal = 12,
        fontSize = 12, borderRadius = 14,
        backgroundColor = PAPER, hoverBackgroundColor = PAPER2,
        pressedBackgroundColor = PAPER2, textColor = INK,
        borderWidth = 3, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(3, 4, 120),
        onClick = function()
            userYaw_ = -0.24
            userHeight_ = 0.0
            orbitClock_ = 0.0
        end,
    }
    local topRight = UI.Panel {
        position = "absolute", top = 54, right = 18,
        flexDirection = "row", alignItems = "center", gap = 8,
        children = { weatherBtn_, resetCamBtn },
    }

    -- ===== 3. 首页底部居中主行动区（尽量下沉贴底，完全让出中央 3D 烧烤店全景） =====
    startBtn_ = UI.Button {
        text = "开始营业", width = 180, height = 52,
        fontSize = 19, borderRadius = 18,
        backgroundColor = CORAL, hoverBackgroundColor = CORAL_DEEP,
        pressedBackgroundColor = CORAL_DEEP, textColor = WHITE,
        borderWidth = 3.5, borderColor = INK,
        boxShadow = AnimeUI.stickerShadow(5, 6, 150),
        onClick = function()
            MainHomeUI.EnterGameplay()
        end,
    }
    marketBtn_ = UI.Button {
        text = "食材采购", width = 172, height = 52,
        fontSize = 18, borderRadius = 18,
        backgroundColor = SUNNY, hoverBackgroundColor = SUNNY_DEEP,
        pressedBackgroundColor = SUNNY_DEEP, textColor = INK,
        borderWidth = 3.5, borderColor = INK,
        boxShadow = AnimeUI.stickerShadow(5, 6, 150),
        onClick = function()
            if onOpenMarket_ ~= nil then
                onOpenMarket_()
            end
        end,
    }
    local renoBtn = UI.Button {
        text = "装修叠楼", width = 172, height = 52,
        fontSize = 18, borderRadius = 18,
        backgroundColor = SKY, hoverBackgroundColor = SKY_DEEP,
        pressedBackgroundColor = SKY_DEEP, textColor = INK,
        borderWidth = 3.5, borderColor = INK,
        boxShadow = AnimeUI.stickerShadow(5, 6, 150),
        onClick = function()
            if onOpenRenovation_ ~= nil then
                onOpenRenovation_()
            end
        end,
    }

    local bottomDock = UI.Panel {
        position = "absolute", bottom = 18, left = 0, right = 0,
        flexDirection = "column", alignItems = "center", gap = 8,
        pointerEvents = "box-none",
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 14,
                children = { startBtn_, marketBtn_, renoBtn },
            },
            UI.Panel {
                paddingHorizontal = 14, paddingVertical = 4, borderRadius = 12,
                backgroundColor = { 24, 18, 46, 165 },
                borderWidth = 1.5, borderColor = { 255, 251, 240, 90 },
                pointerEvents = "none",
                children = {
                    UI.Label {
                        text = "拖动空白处环顾全景 · 西侧玻璃楼梯可走上各楼层 · B 采购 · V 装修叠楼 · H 首页",
                        fontSize = 11, fontColor = { 255, 248, 232, 235 },
                        pointerEvents = "none",
                    },
                },
            },
        },
    }

    -- 底层全屏拖拽感应层：空白区域按住即可左右环绕、上下微调俯瞰整栋烧烤店全景
    local dragLayer = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        backgroundColor = { 0, 0, 0, 0 },
        onPointerDown = function(ev)
            dragging_ = true
            lastDragX_ = ev.x or 0
            lastDragY_ = ev.y or 0
        end,
        onPointerMove = function(ev)
            if not dragging_ then
                return
            end
            local ex = ev.x or lastDragX_
            local ey = ev.y or lastDragY_
            local dx = ex - lastDragX_
            local dy = ey - lastDragY_
            lastDragX_ = ex
            lastDragY_ = ey
            userYaw_ = Clamp(userYaw_ - dx * 0.0055, -2.15, 2.15)
            userHeight_ = Clamp(userHeight_ + dy * 0.014, -2.6, 4.6)
        end,
        onPointerUp = function()
            dragging_ = false
        end,
    }

    homeRoot_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        pointerEvents = "box-none",
        children = { dragLayer, titleBlock, topRight, bottomDock },
    }
    parentRoot:AddChild(homeRoot_)

    -- ===== 4. 进入店内后的底部居中迷你快捷栏（零重叠，实时展示所在楼层） =====
    hudFloorLabel_ = UI.Label {
        text = "1F 主厅", fontSize = 12, fontWeight = "bold", fontColor = WHITE,
        pointerEvents = "none",
    }
    hudCoinsLabel_ = UI.Label {
        text = "钱包 ¥180", fontSize = 13, fontWeight = "bold", fontColor = GREEN_DEEP,
        pointerEvents = "none",
    }
    hudMarketBtn_ = UI.Button {
        text = "食材采购", height = 30, paddingHorizontal = 10,
        fontSize = 12, borderRadius = 11,
        backgroundColor = SUNNY, hoverBackgroundColor = SUNNY_DEEP,
        pressedBackgroundColor = SUNNY_DEEP, textColor = INK,
        borderWidth = 2, borderColor = INK,
        onClick = function()
            if onOpenMarket_ ~= nil then
                onOpenMarket_()
            end
        end,
    }
    local hudRenoBtn = UI.Button {
        text = "装修叠楼", height = 30, paddingHorizontal = 10,
        fontSize = 12, borderRadius = 11,
        backgroundColor = SKY, hoverBackgroundColor = SKY_DEEP,
        pressedBackgroundColor = SKY_DEEP, textColor = INK,
        borderWidth = 2, borderColor = INK,
        onClick = function()
            if onOpenRenovation_ ~= nil then
                onOpenRenovation_()
            end
        end,
    }
    hudWeatherBtn_ = UI.Button {
        text = "雨夜中", height = 30, paddingHorizontal = 10,
        fontSize = 12, borderRadius = 11,
        backgroundColor = SKY, hoverBackgroundColor = SKY_DEEP,
        pressedBackgroundColor = SKY_DEEP, textColor = INK,
        borderWidth = 2, borderColor = INK,
        onClick = function()
            RainWeather.CycleMode()
            RefreshStatus()
        end,
    }
    local hudHomeBtn = UI.Button {
        text = "全景首页", height = 30, paddingHorizontal = 10,
        fontSize = 12, borderRadius = 11,
        backgroundColor = PAPER2, hoverBackgroundColor = SKY,
        pressedBackgroundColor = SKY_DEEP, textColor = INK,
        borderWidth = 2, borderColor = INK,
        onClick = function()
            MainHomeUI.ShowHome()
        end,
    }

    hudBar_ = UI.Panel {
        position = "absolute", bottom = 14, left = 0, right = 0,
        alignItems = "center", pointerEvents = "box-none", visible = false,
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 7,
                paddingHorizontal = 10, paddingVertical = 5,
                backgroundColor = PAPER, borderRadius = 16,
                borderWidth = 2.5, borderColor = INK,
                boxShadow = AnimeUI.stickerShadow(3, 4, 125),
                children = {
                    UI.Panel {
                        paddingHorizontal = 8, paddingVertical = 3, borderRadius = 9,
                        backgroundColor = CORAL_DEEP,
                        pointerEvents = "none",
                        children = { hudFloorLabel_ },
                    },
                    hudCoinsLabel_,
                    UI.Panel { width = 2, height = 14, backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 50 } },
                    hudMarketBtn_,
                    hudRenoBtn,
                    hudWeatherBtn_,
                    hudHomeBtn,
                },
            },
        },
    }
    parentRoot:AddChild(hudBar_)

    -- 初始把相机立即摆在全景位，防止首帧闪过室内画面
    if cameraNode_ ~= nil then
        cameraNode_.position = ComputePanoramaPos()
        cameraNode_:LookAt(LOOK_TARGET)
    end

    ShopEconomy.OnChange(RefreshStatus)
    RenovationState.OnChange(function()
        MainHomeUI.SetBuildingFloors(RenovationState.GetBuiltFloors())
        RefreshStatus()
    end)
    RefreshStatus()
    SyncVisibility()
    print("[MainHomeUI] 3D 全景首页与游戏内快捷入口已挂载")
end

--- 每帧驱动全景相机巡航或飞镜入店过渡，并刷新游戏内当前楼层徽章
---@param dt number
function MainHomeUI.Update(dt)
    if cameraNode_ == nil then
        return
    end
    if not homeActive_ and not flying_ and hudFloorLabel_ ~= nil then
        local px, pz = Player.GetPosition()
        local py = Player.GetFeetY()
        local badge = BuildingManager.GetLocationBadge(px, pz, py)
        if badge ~= lastFloorBadge_ then
            lastFloorBadge_ = badge
            hudFloorLabel_:SetText(badge)
        end
    end
    if homeActive_ then
        if not dragging_ then
            orbitClock_ = orbitClock_ + dt
        end
        cameraNode_.position = ComputePanoramaPos()
        cameraNode_:LookAt(LOOK_TARGET)
    elseif flying_ then
        flyT_ = flyT_ + dt
        local u = Clamp(flyT_ / FLY_DURATION, 0.0, 1.0)
        local e = EaseInOutCubic(u)
        -- 目标第一人称眼睛位置与朝向（始终取玩家真实站位眼高）
        local yaw = Player.GetYaw()
        local pitch = Player.GetPitch()
        local targetEye = Player.GetEyePosition()
        local cp = math.cos(pitch)
        local fwd = Vector3(-math.sin(yaw) * cp, math.sin(pitch), -math.cos(yaw) * cp)
        local targetLook = targetEye + fwd * 4.0

        cameraNode_.position = LerpVec(flyFromPos_, targetEye, e)
        cameraNode_:LookAt(LerpVec(flyFromLook_, targetLook, e))

        if u >= 1.0 then
            flying_ = false
            SyncVisibility()
            if onHomeActiveChange_ ~= nil then
                onHomeActiveChange_(false)
            end
            print("[MainHomeUI] 飞镜完成，已切换至店内第一人称营业模式")
        end
    end
end

return MainHomeUI
