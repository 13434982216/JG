-- Game/MainHomeUI.lua
-- 3D 实时店铺全景首页 + 游戏内底部迷你快捷入口栏：
--   · 加载完成后默认展示门店 3D 实时全景（含雨夜斜雨、水洼倒影、烟花、两把庭院大伞与后厨附楼），
--     支持鼠标/触屏在画面空白处自由拖拽环顾全景，松手后缓慢优雅摇移；
--   · 点击「开始营业」后相机平滑飞镜切入店内第一人称视角；点击「食材采购」直接呼出采购中心；
--   · 进入店内后底部居中保留两枚轻巧动漫画风胶囊按钮（采购 / 全景首页），与所有 HUD/摇杆零重叠。
local UI = require("urhox-libs/UI")
local AnimeUI = require("Game.AnimeUI")
local ShopEconomy = require("Game.ShopEconomy")
local RainWeather = require("Game.RainWeather")
local Player = require("Game.Player")
local C = AnimeUI.C

local MainHomeUI = {}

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

-- 3D 全景镜头基准：俯瞰整栋烧烤店（招牌/红雨棚/两把庭院大伞/门前水洼倒影/街灯/厨房附楼）
local LOOK_TARGET = Vector3(0.5, 2.05, 2.6)
local ORBIT_RADIUS = 16.6
local BASE_HEIGHT = 5.65
local FLY_DURATION = 0.68

local built_ = false
local homeActive_ = true
local hasEnteredOnce_ = false
local marketBlocked_ = false

-- 相机巡航与拖拽状态
local orbitClock_ = 0.0
local userYaw_ = -0.18       -- 初始略偏西侧 10° 构图，整间店 + 右侧附楼 + 门前水洼层次感最好
local userHeight_ = 0.0
local dragging_ = false
local lastDragX_ = 0.0
local lastDragY_ = 0.0

-- 飞镜入店过渡状态
local flying_ = false
local flyT_ = 0.0
local flyFromPos_ = Vector3(0, 6, 18)
local flyFromLook_ = Vector3(0, 2, 2)

---@type Node|nil
local cameraNode_
---@type (fun())|nil
local onOpenMarket_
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
---@type Panel|nil
local alertBadge_
---@type Label|nil
local alertText_
---@type Button|nil
local weatherBtn_
---@type Button|nil
local marketBtn_
---@type Button|nil
local hudMarketBtn_
---@type Label|nil
local hudCoinsLabel_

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

--- 计算当前全景相机位置（自动缓动巡航 + 玩家自由拖拽偏移）
---@return Vector3
local function ComputePanoramaPos()
    local autoSway = math.sin(orbitClock_ * 0.14) * 0.28
    local angle = userYaw_ + autoSway
    local h = Clamp(BASE_HEIGHT + userHeight_, 2.8, 10.5)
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

    if dayLabel_ ~= nil then
        dayLabel_:SetText(string.format("第 %d 天", day))
    end
    if coinsLabel_ ~= nil then
        coinsLabel_:SetText(string.format("资金 ¥%d", coins))
    end
    if stockLabel_ ~= nil then
        stockLabel_:SetText(string.format("总库存 %d 份", totalStock))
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
    if weatherBtn_ ~= nil then
        local raining = RainWeather.IsRaining()
        weatherBtn_:SetText(raining and "雨夜中 · 切换晴夜" or "晴夜 · 切换雨夜")
        weatherBtn_:SetStyle({
            backgroundColor = raining and SKY or SUNNY,
        })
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
        homeRoot_:SetVisible(homeActive_ and not marketBlocked_)
    end
    if hudBar_ ~= nil then
        hudBar_:SetVisible((not homeActive_) and (not flying_) and (not marketBlocked_))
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
    marketBlocked_ = open and true or false
    if marketBlocked_ then
        dragging_ = false
    end
    SyncVisibility()
    RefreshStatus()
end

---@return boolean
function MainHomeUI.IsHomeActive()
    return homeActive_ or flying_
end

---@param parentRoot Panel
---@param opts { cameraNode: Node, onOpenMarket?: fun(), onHomeActiveChange?: fun(active: boolean) }
function MainHomeUI.Build(parentRoot, opts)
    if built_ then
        return
    end
    built_ = true
    cameraNode_ = opts.cameraNode
    onOpenMarket_ = opts.onOpenMarket
    onHomeActiveChange_ = opts.onHomeActiveChange

    -- ===== 1. 首页顶部左侧：店名招牌 + 紧凑经营状态胶囊 =====
    dayLabel_ = UI.Label {
        text = "第 1 天", fontSize = 13, fontWeight = "bold", fontColor = WHITE,
    }
    coinsLabel_ = UI.Label {
        text = "资金 ¥180", fontSize = 14, fontWeight = "bold", fontColor = SUNNY_DEEP,
    }
    stockLabel_ = UI.Label {
        text = "总库存 150 份", fontSize = 13, fontWeight = "bold", fontColor = INK2,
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
            -- 漫画风招牌徽章（高对比度，在雨夜天空背景下极醒目又不挡店面中景）
            UI.Panel {
                flexDirection = "column", alignItems = "flex-start", gap = 2,
                paddingHorizontal = 18, paddingVertical = 10,
                backgroundColor = PAPER, borderRadius = 20,
                borderWidth = 3.5, borderColor = INK,
                boxShadow = AnimeUI.stickerShadow(5, 6, 145),
                children = {
                    UI.Label {
                        text = "雨夜烧烤酒吧",
                        fontSize = 30, fontWeight = "bold", fontColor = CORAL_DEEP,
                        textStroke = { width = 2.0, color = WHITE },
                        textShadow = { offsetX = 2, offsetY = 3, blur = 0, color = { C.ink[1], C.ink[2], C.ink[3], 100 } },
                    },
                    UI.Label {
                        text = "炭火烧烤 · 铁锅炒饭 · 雨夜全景小馆",
                        fontSize = 12, fontWeight = "bold", fontColor = INK2,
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
                    alertBadge_,
                },
            },
        },
    }

    -- ===== 2. 首页顶部右侧：天气切换 + 视角复位小按钮 =====
    weatherBtn_ = UI.Button {
        text = "雨夜中 · 切换晴夜", height = 36, paddingHorizontal = 14,
        fontSize = 13, borderRadius = 14,
        backgroundColor = SKY, hoverBackgroundColor = SKY_DEEP,
        pressedBackgroundColor = SKY_DEEP, textColor = INK,
        borderWidth = 3, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(3, 4, 120),
        onClick = function()
            RainWeather.Toggle()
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
            userYaw_ = -0.18
            userHeight_ = 0.0
            orbitClock_ = 0.0
        end,
    }
    local topRight = UI.Panel {
        position = "absolute", top = 16, right = 18,
        flexDirection = "row", alignItems = "center", gap = 8,
        children = { weatherBtn_, resetCamBtn },
    }

    -- ===== 3. 首页底部居中主行动区（尽量下沉贴底，完全让出中央 3D 烧烤店全景） =====
    startBtn_ = UI.Button {
        text = "开始营业", width = 196, height = 54,
        fontSize = 20, borderRadius = 18,
        backgroundColor = CORAL, hoverBackgroundColor = CORAL_DEEP,
        pressedBackgroundColor = CORAL_DEEP, textColor = WHITE,
        borderWidth = 3.5, borderColor = INK,
        boxShadow = AnimeUI.stickerShadow(5, 6, 150),
        onClick = function()
            MainHomeUI.EnterGameplay()
        end,
    }
    marketBtn_ = UI.Button {
        text = "食材采购", width = 184, height = 54,
        fontSize = 19, borderRadius = 18,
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

    local bottomDock = UI.Panel {
        position = "absolute", bottom = 18, left = 0, right = 0,
        flexDirection = "column", alignItems = "center", gap = 8,
        pointerEvents = "box-none",
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 16,
                children = { startBtn_, marketBtn_ },
            },
            UI.Panel {
                paddingHorizontal = 14, paddingVertical = 4, borderRadius = 12,
                backgroundColor = { 24, 18, 46, 165 },
                borderWidth = 1.5, borderColor = { 255, 251, 240, 90 },
                pointerEvents = "none",
                children = {
                    UI.Label {
                        text = "拖动空白画面可自由环顾烧烤店全景 · 进店后按 B 采购食材 · 按 H 返回首页",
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

    -- ===== 4. 进入店内后的底部居中迷你快捷栏（零重叠） =====
    hudCoinsLabel_ = UI.Label {
        text = "钱包 ¥180", fontSize = 13, fontWeight = "bold", fontColor = GREEN_DEEP,
        pointerEvents = "none",
    }
    hudMarketBtn_ = UI.Button {
        text = "食材采购", height = 30, paddingHorizontal = 11,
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
    local hudHomeBtn = UI.Button {
        text = "全景首页", height = 30, paddingHorizontal = 11,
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
                flexDirection = "row", alignItems = "center", gap = 8,
                paddingHorizontal = 11, paddingVertical = 5,
                backgroundColor = PAPER, borderRadius = 16,
                borderWidth = 2.5, borderColor = INK,
                boxShadow = AnimeUI.stickerShadow(3, 4, 125),
                children = {
                    hudCoinsLabel_,
                    UI.Panel { width = 2, height = 14, backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 50 } },
                    hudMarketBtn_,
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
    RefreshStatus()
    SyncVisibility()
    print("[MainHomeUI] 3D 全景首页与游戏内快捷入口已挂载")
end

--- 每帧驱动全景相机巡航或飞镜入店过渡
---@param dt number
function MainHomeUI.Update(dt)
    if cameraNode_ == nil then
        return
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
