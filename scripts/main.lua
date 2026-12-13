-- 清馨快餐店 —— 3D 场景漫游
local UI = require("urhox-libs/UI")
local VirtualControls = require("urhox-libs/UI/VirtualControls")
local PlatformUtils = require("urhox-libs/Platform/PlatformUtils")
local Restaurant = require("Game.Restaurant")
local Collision = require("Game.Collision")
local Tray = require("Game.Tray")
local SkyUtils = require("urhox-libs/Rendering/SkyUtils")

---@type Scene
local scene_
---@type Node
local cameraNode_
local yaw_ = 180.0
local pitch_ = -3.0

local touchMoveX_ = 0.0
local touchMoveY_ = 0.0

local CONFIG = {
    Title = "清馨快餐店",
    Speed = 4.5,
    FastSpeed = 9.0,
    MouseSensitivity = 0.12,
}

-- UI 材料：做旧点菜单纸 + 红搪瓷牌 + 木质小牌，统一成店里的实体道具感
local UI_PAPER = "image/ui_paper_20261211183136.png"
-- 米饭团素材（透明背景），放进出餐单的饭格
local UI_RICE_SCOOP = "image/ui_rice_scoop.png"
local C_PAPER = { 236, 221, 190, 252 }
local C_PAPER_HOVER = { 246, 234, 207, 254 }
local C_PAPER_DOWN = { 214, 196, 162, 254 }
local C_INK = { 44, 29, 16, 255 }
local C_INK_SOFT = { 99, 71, 46, 235 }
local C_INK_LINE = { 122, 87, 52, 240 }
local C_SEAL = { 162, 44, 31, 252 }
local C_SEAL_HOVER = { 184, 58, 41, 252 }
local C_SEAL_DOWN = { 132, 33, 23, 252 }
local C_ENAMEL_RIM = { 245, 229, 197, 240 }
local SHADOW_PAPER = { { x = 0, y = 5, blur = 0, spread = 0, color = { 18, 11, 6, 120 } } }
local SHADOW_BUTTON = { { x = 0, y = 5, blur = 0, spread = 0, color = { 18, 11, 6, 135 } } }

local EYE_HEIGHT = 1.7
---@type Widget[]
local chopPips_ = {}
local chopFilled_ = -1
---@type Panel|nil
local chopPanel_
---@type Label|nil
local chopProgressLabel_
---@type Button|nil
local chopButton_
---@type Button|nil
local hookButton_
---@type Button|nil
local placeButton_
---@type Button|nil
local leaveButton_
local wasPlaced_ = false
local chopPanelVisible_ = true
local chopButtonVisible_ = true
local chopLabelFilled_ = -1

-- ===== 左上角经营 HUD =====
-- 一局 1 分钟 = 一天；每天的收益目标逐日抬一点
local DAY_SECONDS = 60.0
local DAY_TARGET_BASE = 120
local DAY_TARGET_STEP = 30
local MAX_DISH_CHIPS = 8
local dayNumber_ = 1
local dayTimeLeft_ = DAY_SECONDS
local dayTimerText_ = ""
local todayRevenue_ = 0
-- 累计金币：跨天不清零，只有当天目标进度会重置
local coins_ = 0
---@type Label|nil
local dayLabel_
---@type Label|nil
local dayTimerLabel_
---@type Label|nil
local coinLabel_
---@type Label|nil
local dayRevenueLabel_
---@type Label|nil
local dayTargetLabel_
---@type Panel|nil
local dayProgressFill_

---@class DishChipRef
---@field root Panel
---@field count Label
---@type DishChipRef[]
local dishChips_ = {}
local dishChipSignature_ = ""
local tempTest_ = true

-- 售卖/出餐：靠近前台时显示售卖按钮，点开居中出餐单
-- 顾客点单：3 道菜 + 一碗饭
local CUSTOMER_ORDER = { Tray.PLAYER_DISH_NAME, "青椒炒肉", "番茄滑蛋" }
-- 顾客开口点单的一句话，出餐单里展示
local CUSTOMER_LINE = "老板，" .. table.concat(CUSTOMER_ORDER, "、") .. "，再来碗米饭！"
-- 按现实快餐价格收银（单位：元）
---@type table<string, integer>
local DISH_PRICES = {
    ["招牌卤猪脚"] = 28,
    ["青椒炒肉"] = 18,
    ["番茄滑蛋"] = 16,
    ["香辣鱼"] = 22,
    ["白切鸡"] = 24,
    ["酸菜鱼"] = 26,
    ["白灼虾"] = 32,
    ["牛肉丸"] = 20,
}
local DEFAULT_DISH_PRICE = 18
local RICE_PRICE = 2
---@type table<string, boolean>
local CUSTOMER_WANTS = {}
for _, n in ipairs(CUSTOMER_ORDER) do
    CUSTOMER_WANTS[n] = true
end
local SELL_ORDER_COUNT = #CUSTOMER_ORDER
-- 前台餐槽数量（与 Kitchen.SLOT_COUNT 一致）
local SELL_SLOT_COUNT = 8
---@class SellDishCardRef
---@field card Panel
---@field image Panel
---@field name Label
---@field price Label
---@field badge Label
---@field dim Panel
---@field platedMark Panel
---@type SellDishCardRef[]
local sellDishCards_ = {}
---@type table<integer, string>
local sellSlotNames_ = {}
---@type table<integer, string>
local sellSlotImages_ = {}
-- 已经装进顾客托盘的菜（按点击顺序，最多 3 道）
---@type { name: string, image: string }[]
local sellPlated_ = {}
---@class SellPlateSlotRef
---@field empty Panel
---@field filled Panel
---@field image Panel
---@type SellPlateSlotRef[]
local sellPlateSlots_ = {}
---@type Panel|nil
local sellRiceSlotEmpty_
---@type Panel|nil
local sellRiceSlotFilled_
---@type Panel|nil
local sellRiceSlotSmall_
---@type Panel|nil
local sellRiceSlotLarge_
---@type Button|nil
local sellButton_
---@type Button|nil
local sellServeButton_
---@type Panel|nil
local sellPanel_
---@type Label|nil
local sellNoDishLabel_
---@type Label|nil
local sellRiceTag_
---@type Panel|nil
local sellRiceLessBtn_
---@type Panel|nil
local sellRiceMoreBtn_
local sellPanelOpen_ = false
---@type string|nil
local sellRice_ = nil -- nil | "less" | "more"
local OpenSellPanel
local CloseSellPanel
local RefreshSellPanel
local ServeOrder

-- 剁猪脚时的自动镜头：贴近菜板并锁定，剁完返回原位
local FOCUS_POS = Vector3(10.95, 1.40, 3.86)
local FOCUS_YAW = 90.0
local FOCUS_PITCH = 30.0
-- 离开菜板后自动转向店内（-X，朝前台/玻璃隔断），端着盘子不用再手动转身
local LEAVE_YAW = 270.0
local LEAVE_PITCH = -3.0
---@type string|nil
local focusMode_ = nil -- "in"
local chopWasActive_ = false
local focusSavedPos_ = Vector3(0, 0, 0)

---@param from number
---@param to number
---@return number
local function ShortestAngleDelta(from, to)
    return (to - from + 180.0) % 360.0 - 180.0
end
---@type Vector3
local lastPos_

--- 盘里已经有剁好的切块（可以端走）
---@return boolean
local function TrayReady()
    return Tray.IsOnBoard() and Tray.PieceCount() > 0
end

--- 第 day 天的收益目标
---@param day integer
---@return integer
local function DailyTarget(day)
    return DAY_TARGET_BASE + (day - 1) * DAY_TARGET_STEP
end

--- 顾客托盘是否已配齐：三菜 + 米饭
---@return boolean
local function OrderComplete()
    return #sellPlated_ >= SELL_ORDER_COUNT and sellRice_ ~= nil
end

--- 当前订单应收金额
---@return integer
local function OrderTotal()
    local total = 0
    for _, plated in ipairs(sellPlated_) do
        total = total + (DISH_PRICES[plated.name] or DEFAULT_DISH_PRICE)
    end
    if sellRice_ ~= nil then
        total = total + RICE_PRICE
    end
    return total
end

--- 根据订单与顾客状态刷新收银按钮
local function RefreshServeButton()
    if sellServeButton_ == nil then
        return
    end
    local complete = OrderComplete()
    local hasCustomer = Restaurant.HasOrderingCustomer()
    if complete and hasCustomer then
        sellServeButton_:SetText("收银 ¥" .. tostring(OrderTotal()))
    elseif complete then
        sellServeButton_:SetText("等顾客")
    else
        sellServeButton_:SetText("收银")
    end
    sellServeButton_:SetDisabled(not (complete and hasCustomer))
end

--- 刷新 HUD 的天数、金币、收入、目标与进度条
local function RefreshDayHUD()
    local target = DailyTarget(dayNumber_)
    if dayLabel_ ~= nil then
        dayLabel_:SetText("第 " .. tostring(dayNumber_) .. " 天")
    end
    if coinLabel_ ~= nil then
        coinLabel_:SetText("¥" .. tostring(coins_))
    end
    if dayRevenueLabel_ ~= nil then
        dayRevenueLabel_:SetText("¥" .. tostring(todayRevenue_))
    end
    if dayTargetLabel_ ~= nil then
        dayTargetLabel_:SetText("/ ¥" .. tostring(target))
    end
    if dayProgressFill_ ~= nil then
        local pct = 0
        if target > 0 then
            pct = math.min(100, math.floor(todayRevenue_ * 100 / target + 0.5))
        end
        dayProgressFill_:SetStyle({ width = tostring(pct) .. "%" })
    end
end

--- 按台面上现有的菜盘刷新每种菜的份数（同一道菜多盘就累加）
local function RefreshDishChips()
    local dishes = Tray.GetSlotDishes()
    ---@class DishGroup
    ---@field name string
    ---@field image string
    ---@field count integer
    ---@type DishGroup[]
    local groups = {}
    ---@type table<string, DishGroup>
    local byName = {}
    for _, dish in ipairs(dishes) do
        if dish.name ~= "" then
            local group = byName[dish.name]
            if group == nil then
                group = { name = dish.name, image = dish.image, count = 0 }
                byName[dish.name] = group
                groups[#groups + 1] = group
            end
            group.count = group.count + 1
        end
    end

    local signatureParts = {}
    for i, group in ipairs(groups) do
        signatureParts[i] = string.format("%s:%d:%s", group.name, group.count, group.image)
    end
    local signature = table.concat(signatureParts, "|")
    if signature == dishChipSignature_ then
        return
    end
    dishChipSignature_ = signature

    for i = 1, MAX_DISH_CHIPS do
        local ref = dishChips_[i]
        if ref ~= nil then
            local group = groups[i]
            if group == nil then
                ref.root:SetVisible(false)
            else
                ref.root:SetVisible(true)
                ref.root:SetStyle({ backgroundImage = group.image })
                ref.count:SetText("×" .. tostring(group.count))
            end
        end
    end
end

--- 每帧推进天数倒计时、刷新目标与菜量
---@param dt number
local function UpdateDayHUD(dt)
    dayTimeLeft_ = dayTimeLeft_ - dt
    while dayTimeLeft_ <= 0.0 do
        dayTimeLeft_ = dayTimeLeft_ + DAY_SECONDS
        dayNumber_ = dayNumber_ + 1
        todayRevenue_ = 0
        RefreshDayHUD()
        print(string.format("[清馨] 进入第 %d 天，目标收益 ¥%d", dayNumber_, DailyTarget(dayNumber_)))
    end

    if dayTimerLabel_ ~= nil then
        local remain = math.max(1, math.ceil(dayTimeLeft_))
        local text = string.format("%02d:%02d", remain // 60, remain % 60)
        if text ~= dayTimerText_ then
            dayTimerText_ = text
            dayTimerLabel_:SetText(text)
            dayTimerLabel_:SetStyle({
                fontColor = (remain <= 10) and { 190, 46, 30, 255 } or C_INK,
            })
        end
    end

    RefreshDishChips()
end

--- 离开聚焦镜头；把手头剁好的切块一起装盘端起来
function ExitFocusCamera()
    if focusMode_ ~= "in" then
        return
    end
    -- 只带走在点击时已经落刀的切块，正在下落的这一刀作废
    Restaurant.CancelChop()
    if Restaurant.PlateTrotter() then
        print("[清馨] 剁好的猪脚已装盘")
    end
    if TrayReady() then
        if Tray.Grab() then
            print("[清馨] 端起了装满卤猪脚的快餐盘")
        end
    end
    -- 直接回到剁切前的位置并转向店内，不做过渡插值：
    -- 过渡期间视角被接管，玩家会感觉移动发滞
    cameraNode_.position = focusSavedPos_
    yaw_ = LEAVE_YAW
    pitch_ = LEAVE_PITCH
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)
    lastPos_ = focusSavedPos_
    focusMode_ = nil
end

---@type CascadeParticleSystemInstance|nil
local rainInstance_
---@type Material|nil
local rainMaterial_

function Start()
    graphics.windowTitle = CONFIG.Title

    UI.Init({
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
            } },
        },
        scale = UI.Scale.DEFAULT,
    })

    CreateScene()
    SetupCamera()
    Restaurant.Build(scene_)
    CreateRain()
    CreateUI()
    CreateTouchControls()

    SubscribeToEvent("Update", "HandleUpdate")

    print("=== 清馨快餐店（雨夜）场景已加载 ===")
end

function Stop()
    UI.Shutdown()
end

function CreateScene()
    scene_ = Scene()
    scene_:CreateComponent("Octree")
    scene_:CreateComponent("DebugRenderer")

    local lightGroup = scene_:CreateChild("LightGroup")
    lightGroup:LoadXML(cache:GetResource("XMLFile", "LightGroup/Night.xml"):GetRoot())
    local zone = lightGroup:GetComponent("Zone", true)
    if zone ~= nil then
        zone.vignetteEnabled = true
        zone.vignetteIntensity = 1.15
        -- 雨夜能见度低：雾更近、更浓，色偏冷蓝
        zone.fogColor = Color(0.045, 0.055, 0.08)
        zone.depthFogStart = 22.0
        zone.depthFogEnd = 170.0
        zone.depthFogDensity = 1.0
        zone.ambientSource = AMBIENT_COLOR
        zone.ambientColor = Color(0.18, 0.19, 0.22)
        zone.envTextureSpecIntensity = 0.45
    end

    -- 夜雨天空：天顶近黑，地平线带一点城市冷光
    SkyUtils.CreateGradientSky(scene_, {
        zenith  = Color(0.008, 0.012, 0.032),
        horizon = Color(0.06, 0.075, 0.115),
        ground  = Color(0.012, 0.014, 0.02),
        skyExp  = 0.7,
        hdrBoost = 1.2,
    })
end

--- 店前广场的雨幕（只覆盖室外，避免室内穿模）
function CreateRain()
    local rainSystem = cache:GetResource("CascadeParticleSystem", "Effects/Rain/Rain.effect")
    rainMaterial_ = cache:GetResource("Material", "Effects/Rain/Rain.material")
    if rainSystem == nil or rainMaterial_ == nil then
        print("[清馨] 雨效资源加载失败")
        return
    end

    rainInstance_ = CascadeParticle.SpawnEmitterAtLocation(
        scene_, rainSystem, Vector3(0, 14.0, 0), Quaternion(), Vector3.ONE)
    if rainInstance_ == nil then
        print("[清馨] 雨效实例创建失败")
        return
    end
    rainInstance_:SetFloatParameter("Rain", 1.0)
    rainMaterial_:SetShaderParameter("rain_level", Variant(0.65))
    print("[清馨] 夜雨已开启")
end

function SetupCamera()
    cameraNode_ = scene_:CreateChild("Camera")
    cameraNode_.position = Vector3(0, EYE_HEIGHT, 6.3)
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)
    lastPos_ = cameraNode_.position

    local camera = cameraNode_:CreateComponent("Camera")
    camera.fov = 70.0
    -- 近裁剪面从 0.08 提到 0.15：深度缓冲精度约提升一倍，避免近距离面片闪烁
    camera.nearClip = 0.15
    camera.farClip = 300.0

    -- 听者跟随相机，猫叫等 SoundSource3D 才有距离和方位
    audio.listener = cameraNode_:CreateComponent("SoundListener") --[[@as SoundListener]]

    renderer:SetViewport(0, Viewport:new(scene_, camera))
end

function CreateUI()
    -- 剁猪脚进度：一节一个刻度
    local _, chopTotal = Restaurant.GetChopProgress()
    local chopPipChildren = {}
    chopPips_ = {}
    for i = 1, math.max(3, chopTotal) do
        local pip = UI.Panel {
            height = 9,
            flexGrow = 1,
            borderRadius = 1,
            backgroundColor = { 232, 216, 185, 255 },
            borderWidth = 1,
            borderColor = { 150, 112, 70, 210 },
            pointerEvents = "none",
            transition = "backgroundColor 0.16s easeOut, borderColor 0.16s easeOut",
        }
        chopPipChildren[i] = pip
        chopPips_[i] = pip
    end
    chopFilled_ = -1

    -- 左侧食材详情卡：紧凑卡片（食材图 + 说明 + 逐节进度）
    chopProgressLabel_ = UI.Label {
        text = string.format("0/%d 节", chopTotal),
        fontSize = 11,
        fontColor = C_INK,
    }
    local chopPanel = UI.Panel {
        id = "chopPanel",
        position = "absolute",
        left = 24,
        top = 208,
        width = 224,
        padding = 10,
        flexDirection = "column",
        gap = 8,
        backgroundColor = C_PAPER,
        backgroundImage = UI_PAPER,
        backgroundFit = "cover",
        borderColor = C_INK_LINE,
        borderWidth = 2,
        borderRadius = 4,
        rotate = -1.5,
        opacity = 0,
        translateX = -16,
        transition = "opacity 0.22s easeOut, translateX 0.22s easeOut",
        boxShadow = SHADOW_PAPER,
        children = {
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                gap = 10,
                children = {
                    UI.Panel {
                        width = 64,
                        height = 64,
                        borderRadius = 2,
                        borderWidth = 2,
                        borderColor = C_INK_LINE,
                        backgroundImage = "image/ingredient_trotter_20261211111422.png",
                        backgroundFit = "cover",
                    },
                    UI.Panel {
                        flexGrow = 1,
                        flexShrink = 1,
                        flexDirection = "column",
                        gap = 2,
                        children = {
                            UI.Label {
                                text = "卤猪脚",
                                fontSize = 16,
                                fontWeight = "bold",
                                fontColor = C_INK,
                                letterSpacing = 1,
                            },
                            UI.Label {
                                text = "猪前蹄，老卤浸透",
                                fontSize = 10,
                                fontColor = C_INK_SOFT,
                            },
                            UI.Label {
                                text = "上案板，一节节剁开",
                                fontSize = 10,
                                fontColor = C_INK_SOFT,
                                width = "100%",
                                whiteSpace = "normal",
                            },
                        },
                    },
                },
            },
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                gap = 8,
                children = {
                    UI.Panel {
                        flexGrow = 1,
                        flexShrink = 1,
                        height = 14,
                        padding = 3,
                        flexDirection = "row",
                        gap = 3,
                        backgroundColor = { 206, 186, 148, 255 },
                        borderRadius = 1,
                        borderWidth = 1,
                        borderColor = { 132, 96, 58, 220 },
                        pointerEvents = "none",
                        children = chopPipChildren,
                    },
                    chopProgressLabel_,
                },
            },
            -- 红色“卤”字印章，给纸卡一个手盖的落款
            UI.Panel {
                position = "absolute",
                right = 9,
                top = 9,
                width = 26,
                height = 26,
                borderWidth = 2,
                borderColor = C_SEAL,
                borderRadius = 2,
                rotate = 8,
                justifyContent = "center",
                alignItems = "center",
                pointerEvents = "none",
                children = {
                    UI.Label {
                        text = "卤",
                        fontSize = 14,
                        fontColor = C_SEAL,
                    },
                },
            },
        },
    }
    chopPanel_ = chopPanel
    chopPanel:SetVisible(false)
    chopPanelVisible_ = false
    chopLabelFilled_ = -1

    -- ===== 左上角经营 HUD：天数 / 倒计时 / 当日目标 / 现有菜量 =====
    dayLabel_ = UI.Label {
        text = "第 " .. tostring(dayNumber_) .. " 天",
        fontSize = 13,
        fontWeight = "bold",
        fontColor = C_INK,
        letterSpacing = 1,
    }
    dayTimerLabel_ = UI.Label {
        text = "01:00",
        fontSize = 13,
        fontColor = C_INK,
        letterSpacing = 1,
    }
    coinLabel_ = UI.Label {
        text = "¥" .. tostring(coins_),
        fontSize = 14,
        fontWeight = "bold",
        fontColor = { 152, 98, 20, 255 },
        letterSpacing = 1,
    }
    dayRevenueLabel_ = UI.Label {
        text = "¥" .. tostring(todayRevenue_),
        fontSize = 17,
        fontWeight = "bold",
        fontColor = C_SEAL,
        letterSpacing = 1,
    }
    dayTargetLabel_ = UI.Label {
        text = "/ ¥" .. tostring(DailyTarget(dayNumber_)),
        fontSize = 10,
        fontColor = C_INK_SOFT,
        letterSpacing = 0.5,
    }
    dayProgressFill_ = UI.Panel {
        width = "0%",
        height = "100%",
        borderRadius = 3,
        backgroundColor = C_SEAL,
    }
    local dishChipChildren = {}
    dishChips_ = {}
    for i = 1, MAX_DISH_CHIPS do
        local count = UI.Label {
            text = "",
            fontSize = 10,
            fontColor = C_PAPER,
            backgroundColor = { 30, 20, 12, 225 },
            borderRadius = 2,
            paddingHorizontal = 3,
            position = "absolute",
            right = 1,
            bottom = 1,
        }
        local chip = UI.Panel {
            width = 30,
            height = 30,
            borderRadius = 3,
            borderWidth = 1,
            borderColor = C_INK_LINE,
            backgroundColor = { 214, 200, 172, 255 },
            backgroundFit = "cover",
            children = { count },
        }
        chip:SetVisible(false)
        dishChipChildren[i] = chip
        dishChips_[i] = { root = chip, count = count }
    end
    -- 固定 4 × 2 两行，避免 flexWrap 在窄屏上把图标挤成一长串
    local chipRows = {}
    for row = 1, 2 do
        local rowChildren = {}
        for col = 1, 4 do
            local index = (row - 1) * 4 + col
            if dishChipChildren[index] ~= nil then
                rowChildren[#rowChildren + 1] = dishChipChildren[index]
            end
        end
        chipRows[#chipRows + 1] = UI.Panel {
            flexDirection = "row",
            gap = 4,
            children = rowChildren,
        }
    end
    local dayHud = UI.Panel {
        id = "dayHud",
        position = "absolute",
        left = 16,
        top = 16,
        width = 210,
        padding = 10,
        flexDirection = "column",
        gap = 6,
        backgroundColor = C_PAPER,
        backgroundImage = UI_PAPER,
        backgroundFit = "cover",
        borderWidth = 2,
        borderColor = C_INK_LINE,
        borderRadius = 4,
        boxShadow = SHADOW_PAPER,
        children = {
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                children = {
                    dayLabel_,
                    UI.Panel { flexGrow = 1 },
                    dayTimerLabel_,
                },
            },
            -- 累计金币：跨天保留，不会像当日进度那样清零
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                children = {
                    UI.Label {
                        text = "金币",
                        fontSize = 10,
                        fontColor = C_INK_SOFT,
                        letterSpacing = 0.5,
                    },
                    UI.Panel { flexGrow = 1 },
                    coinLabel_,
                },
            },
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                children = {
                    UI.Label {
                        text = "今日收入",
                        fontSize = 10,
                        fontColor = C_INK_SOFT,
                        letterSpacing = 0.5,
                    },
                    UI.Panel { flexGrow = 1 },
                    dayRevenueLabel_,
                    dayTargetLabel_,
                },
            },
            UI.Panel {
                width = "100%",
                height = 6,
                borderRadius = 3,
                backgroundColor = { 206, 186, 148, 255 },
                borderWidth = 1,
                borderColor = { 150, 118, 78, 150 },
                overflow = "hidden",
                children = { dayProgressFill_ },
            },
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                alignItems = "center",
                gap = 6,
                children = {
                    UI.Label {
                        text = "现有菜量",
                        fontSize = 10,
                        fontColor = C_INK_SOFT,
                        letterSpacing = 0.5,
                    },
                    UI.Panel {
                        flexGrow = 1,
                        height = 1,
                        backgroundColor = { 122, 87, 52, 90 },
                    },
                },
            },
            UI.Panel {
                width = "100%",
                flexDirection = "column",
                gap = 4,
                children = chipRows,
            },
        },
    }

    -- ===== 居中出餐单（售卖弹窗） =====
    -- 弹窗按可用高度整体缩放：矮屏（手机横屏）缩字号与卡片，不出现滚动条
    local viewW, viewH = UI.GetViewportSize()
    local uiScale = math.min(math.max(math.min(viewW / 1180.0, viewH / 760.0), 0.62), 1.15)
    ---@param v number
    ---@return number
    local function S(v)
        return math.floor(v * uiScale + 0.5)
    end

    local sellNoDishLabel = UI.Label {
        text = "台面上还没有菜",
        fontSize = S(12),
        fontColor = C_INK_SOFT,
    }
    sellNoDishLabel_ = sellNoDishLabel

    -- 台面上所有的菜：8 个餐槽各一张小卡，4×2 固定网格一次排满，不滚动
    for i = 1, SELL_SLOT_COUNT do
        local image = UI.Panel {
            width = S(80),
            height = S(80),
            maxWidth = "100%",
            borderRadius = S(6),
            borderWidth = 1,
            borderColor = C_INK_LINE,
            backgroundFit = "cover",
        }
        local nameLabel = UI.Label {
            text = "",
            fontSize = S(13),
            fontColor = C_INK,
            textAlign = "center",
            whiteSpace = "normal",
            width = "100%",
        }
        -- 菜价：压在菜品图左上角的小价签
        local priceLabel = UI.Label {
            text = "",
            fontSize = S(10),
            fontColor = C_INK,
            backgroundColor = { 246, 236, 214, 235 },
            borderRadius = 2,
            paddingHorizontal = S(3),
            position = "absolute",
            left = S(6),
            top = S(6),
        }
        local badge = UI.Label {
            text = "点",
            fontSize = S(10),
            fontColor = C_SEAL,
            borderWidth = 1,
            borderColor = C_SEAL,
            borderRadius = 2,
            paddingHorizontal = S(3),
            position = "absolute",
            top = S(4),
            right = S(4),
        }
        -- 置灰遮罩：顾客不要的菜整张压在下面，色相抽掉、压暗压淡
        local dim = UI.Panel {
            position = "absolute",
            width = "100%",
            height = "100%",
            borderRadius = S(5),
            backgroundColor = { 84, 78, 70, 108 },
        }
        -- 已装盘：菜已放进顾客餐盘，卡片盖上印戳（不改菜色，只标状态）
        local platedMark = UI.Panel {
            position = "absolute",
            width = "100%",
            height = "100%",
            borderRadius = S(5),
            justifyContent = "center",
            alignItems = "center",
            children = {
                UI.Label {
                    text = "已装盘",
                    fontSize = S(13),
                    fontWeight = "bold",
                    fontColor = { 248, 250, 242, 255 },
                    letterSpacing = 1,
                    paddingHorizontal = S(9),
                    paddingVertical = S(3),
                    borderRadius = 3,
                    backgroundColor = { 46, 84, 54, 235 },
                    borderWidth = 1,
                    borderColor = { 214, 232, 206, 210 },
                    rotate = -6,
                },
            },
        }
        local card = UI.Panel {
            flexGrow = 1,
            flexBasis = 0,
            maxWidth = S(132),
            height = S(132),
            flexDirection = "column",
            alignItems = "center",
            justifyContent = "center",
            gap = S(8),
            paddingVertical = S(8),
            paddingHorizontal = S(6),
            borderRadius = S(5),
            borderWidth = 2,
            borderColor = { 150, 130, 100, 120 },
            backgroundColor = { 232, 216, 185, 255 },
            onClick = function()
                local name = sellSlotNames_[i]
                if name == nil or not CUSTOMER_WANTS[name] then
                    return
                end
                -- 同一道菜只装一次，顾客要几道就最多装几盘
                for _, plated in ipairs(sellPlated_) do
                    if plated.name == name then
                        return
                    end
                end
                if #sellPlated_ >= SELL_ORDER_COUNT then
                    return
                end
                sellPlated_[#sellPlated_ + 1] = { name = name, image = sellSlotImages_[i] or "" }
                RefreshSellPanel()
            end,
            children = { image, nameLabel, badge, priceLabel, dim, platedMark },
        }
        sellDishCards_[i] = {
            card = card,
            image = image,
            name = nameLabel,
            price = priceLabel,
            badge = badge,
            dim = dim,
            platedMark = platedMark,
        }
    end
    -- 固定 4 列 × 2 行，不依赖 flexWrap 的宽度推演，任何屏幕都是同一张网格
    ---@type Panel[]
    local sellDishRows = {}
    for row = 1, math.ceil(SELL_SLOT_COUNT / 4) do
        local rowCards = {}
        for col = 1, 4 do
            local index = (row - 1) * 4 + col
            if sellDishCards_[index] ~= nil then
                rowCards[#rowCards + 1] = sellDishCards_[index].card
            end
        end
        sellDishRows[#sellDishRows + 1] = UI.Panel {
            flexDirection = "row",
            gap = S(10),
            children = rowCards,
        }
    end
    local sellDishGrid = UI.Panel {
        width = "100%",
        flexDirection = "column",
        gap = S(10),
        children = sellDishRows,
    }

    -- 食堂不锈钢四格餐盘：约 35×26cm 的长方盘，上排三个菜格、下方一条通长饭格，
    -- 四周一圈卷边，分格之间露出金属脊线，格底凹下去
    -- 外圈卷边宽度（真实盘沿就是一圈窄卷边，太宽会变塑料托盘）
    local TRAY_EDGE = S(7)
    -- 井底到格壁的过渡带
    local TRAY_WELL_PAD = S(4)
    -- 分格之间露出的金属脊
    local TRAY_RIDGE = S(6)

    -- 单个方格：凹坑。填充时菜嵌在格底，空态显示提示字
    ---@param hint string
    ---@param extraChildren Panel[]|nil 饭格用：真实米饭团
    ---@return Panel emptyWidget, Panel filledWidget, Panel imageWidget
    local function MakeTraySlot(hint, extraChildren)
        local emptyLabel = UI.Label {
            text = hint,
            fontSize = S(12),
            fontColor = { 132, 130, 125, 225 },
        }

        -- 格底：凹坑深处不受光，整片压暗；靠近前沿的盘底才亮一点
        local empty = UI.Panel {
            width = "100%",
            height = "100%",
            borderRadius = S(4),
            backgroundGradient = {
                type = "linear",
                direction = "to-bottom",
                from = { 148, 147, 144, 255 },
                to = { 210, 208, 203, 255 },
            },
            boxShadow = {
                { x = 0, y = S(4), blur = S(4), spread = 0, color = { 44, 48, 53, 200 }, inset = true },
                { x = 0, y = S(-2), blur = S(2), spread = 0, color = { 255, 255, 255, 230 }, inset = true },
            },
            borderWidth = 1,
            borderColor = { 120, 118, 113, 185 },
            justifyContent = "center",
            alignItems = "center",
            children = { emptyLabel },
        }

        -- 菜盛在格底，四周留一圈窄金属边（filled 的 padding）
        local image = UI.Panel {
            width = "100%",
            height = "100%",
            borderRadius = S(5),
            backgroundFit = "cover",
            -- 菜堆压在盘底上，下缘落一点影子
            boxShadow = {
                { x = 0, y = S(2), blur = S(3), spread = 0, color = { 40, 36, 30, 120 } },
            },
        }
        -- 堆叠光：顶面受光偏亮、底部背光偏暗，平面图才读成一堆菜
        local mound = UI.Panel {
            position = "absolute",
            width = "100%",
            height = "100%",
            borderRadius = S(5),
            backgroundGradient = {
                type = "linear",
                direction = "to-bottom",
                from = { 255, 255, 255, 62 },
                to = { 0, 0, 0, 58 },
            },
        }
        -- 格口压边：菜在凹格里的暗角
        local shade = UI.Panel {
            position = "absolute",
            width = "100%",
            height = "100%",
            borderRadius = S(3),
            boxShadow = {
                { x = 0, y = S(3), blur = S(5), spread = 0, color = { 24, 28, 32, 130 }, inset = true },
                { x = 0, y = S(-2), blur = S(2), spread = 0, color = { 255, 255, 255, 85 }, inset = true },
            },
        }
        ---@type Panel[]
        local filledChildren = {}
        if extraChildren ~= nil then
            for _, child in ipairs(extraChildren) do
                filledChildren[#filledChildren + 1] = child
            end
        else
            filledChildren[1] = image
            filledChildren[2] = mound
        end
        filledChildren[#filledChildren + 1] = shade
        local filled = UI.Panel {
            position = "absolute",
            width = "100%",
            height = "100%",
            borderRadius = S(4),
            backgroundColor = { 209, 207, 202, 255 },
            borderWidth = 1,
            borderColor = { 120, 118, 113, 175 },
            padding = S(4),
            justifyContent = "center",
            alignItems = "center",
            children = filledChildren,
        }
        filled:SetVisible(false)
        return empty, filled, image
    end

    -- 上排 3 个菜格
    ---@type Panel[]
    local sellSlotNodes = {}
    for i = 1, SELL_ORDER_COUNT do
        local empty, filled, image = MakeTraySlot("空位")
        sellPlateSlots_[i] = { empty = empty, filled = filled, image = image }
        sellSlotNodes[#sellSlotNodes + 1] = UI.Panel {
            flexGrow = 1,
            flexBasis = 0,
            alignSelf = "stretch",
            children = { empty, filled },
        }
    end

    -- 饭格：空态显示「饭」，选中后铺一排真实米饭团（少量两团 / 多加三团）
    -- 饭团彼此略微交叠，铺满通长饭格，才像食堂打的那份饭
    ---@param size number
    ---@param count integer
    ---@param overlap number
    ---@return Panel
    local function MakeRiceRow(size, count, overlap)
        ---@type Panel[]
        local scoops = {}
        for i = 1, count do
            -- 大小与高低略微错开，才像随手打的几勺，而不是排队的棋子
            local jitter = ((i * 7) % 5) * 0.02
            local scale = 1.0 - jitter
            local lift = ((i * 3) % 4) * S(2)
            scoops[#scoops + 1] = UI.Panel {
                width = S(math.floor(size * scale + 0.5)),
                height = S(math.floor(size * scale + 0.5)),
                marginLeft = (i == 1) and 0 or -S(overlap),
                marginTop = lift,
                backgroundImage = UI_RICE_SCOOP,
                backgroundFit = "contain",
            }
        end
        return UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            justifyContent = "center",
            children = scoops,
        }
    end
    local riceSlotSmall = MakeRiceRow(60, 2, 26)
    local riceSlotLarge = MakeRiceRow(70, 3, 28)
    riceSlotSmall:SetVisible(false)
    riceSlotLarge:SetVisible(false)
    local riceEmpty, riceFilled = MakeTraySlot("饭", { riceSlotSmall, riceSlotLarge })
    sellRiceSlotEmpty_ = riceEmpty
    sellRiceSlotFilled_ = riceFilled
    sellRiceSlotSmall_ = riceSlotSmall
    sellRiceSlotLarge_ = riceSlotLarge

    -- 盘内凹井：格位之间的 gap 露出压出来的金属脊，四周留出过渡带
    local sellTrayWell = UI.Panel {
        width = "100%",
        height = "100%",
        borderRadius = S(7),
        backgroundGradient = {
            type = "linear",
            direction = "to-bottom-right",
            from = { 170, 168, 163, 255 },
            to = { 201, 199, 193, 255 },
        },
        boxShadow = {
            -- 井壁投影，盘底低于盘沿
            { x = 0, y = S(4), blur = S(6), spread = 0, color = { 40, 44, 49, 145 }, inset = true },
            { x = 0, y = S(-2), blur = S(3), spread = 0, color = { 255, 255, 255, 165 }, inset = true },
        },
        padding = TRAY_WELL_PAD,
        flexDirection = "column",
        gap = TRAY_RIDGE,
        children = {
            -- 上排三菜格
            UI.Panel {
                width = "100%",
                flexGrow = 3,
                flexBasis = 0,
                flexDirection = "row",
                gap = TRAY_RIDGE,
                children = sellSlotNodes,
            },
            -- 下方通长饭格
            UI.Panel {
                width = "100%",
                flexGrow = 2,
                flexBasis = 0,
                children = { riceEmpty, riceFilled },
            },
        },
    }

    -- 盘体：约 35×26cm 的不锈钢四格盘。外圈卷边、四角倒圆，
    -- 上缘受光、下缘背光做出卷边厚度
    local sellTray = UI.Panel {
        width = "100%",
        maxWidth = S(330),
        aspectRatio = 1.32,
        alignSelf = "center",
        borderRadius = S(9),
        backgroundGradient = {
            type = "linear",
            direction = "to-bottom-right",
            from = { 233, 231, 226, 255 },
            to = { 181, 179, 173, 255 },
        },
        borderWidth = S(2),
        borderColor = { 128, 126, 120, 255 },
        boxShadow = {
            -- 落在台面上的投影
            { x = 0, y = S(7), blur = S(5), spread = 0, color = { 16, 20, 24, 120 } },
            -- 卷边顶面受光
            { x = 0, y = S(2), blur = S(2), spread = 0, color = { 255, 255, 255, 230 }, inset = true },
            -- 卷边下缘背光
            { x = 0, y = S(-3), blur = S(4), spread = 0, color = { 96, 104, 112, 175 }, inset = true },
            -- 卷边内侧的窄暗线，盘沿和盘底就此分开
            { x = 0, y = 0, blur = S(3), spread = 0, color = { 70, 78, 86, 120 }, inset = true },
        },
        padding = TRAY_EDGE,
        children = {
            -- 卷边内侧压出来的一圈亮线，盘沿才有鼓起来的厚度
            UI.Panel {
                width = "100%",
                height = "100%",
                borderRadius = S(4),
                borderWidth = S(2),
                borderColor = { 255, 255, 255, 205 },
                children = { sellTrayWell --[[@as Panel]] },
            },
        },
    }

    local sellRiceTag = UI.Label {
        text = "米饭：未选",
        fontSize = S(13),
        fontColor = C_INK,
    }
    sellRiceTag_ = sellRiceTag

    local sellRiceLessBtn = UI.Panel {
        width = S(92),
        height = S(100),
        borderRadius = S(5),
        borderWidth = 1,
        borderColor = C_INK_LINE,
        backgroundColor = { 232, 216, 185, 255 },
        flexDirection = "column",
        justifyContent = "center",
        alignItems = "center",
        gap = S(5),
        onClick = function()
            sellRice_ = "less"
            RefreshSellPanel()
        end,
        children = {
            UI.Panel {
                width = S(46),
                height = S(34),
                backgroundImage = UI_RICE_SCOOP,
                backgroundFit = "contain",
            },
            UI.Label { text = "少量", fontSize = S(13), fontColor = C_INK },
        },
    }
    sellRiceLessBtn_ = sellRiceLessBtn
    local sellRiceMoreBtn = UI.Panel {
        width = S(92),
        height = S(100),
        borderRadius = S(5),
        borderWidth = 1,
        borderColor = C_INK_LINE,
        backgroundColor = { 232, 216, 185, 255 },
        flexDirection = "column",
        justifyContent = "center",
        alignItems = "center",
        gap = S(5),
        onClick = function()
            sellRice_ = "more"
            RefreshSellPanel()
        end,
        children = {
            UI.Panel {
                width = S(58),
                height = S(44),
                backgroundImage = UI_RICE_SCOOP,
                backgroundFit = "contain",
            },
            UI.Label { text = "多加", fontSize = S(13), fontColor = C_INK },
        },
    }
    sellRiceMoreBtn_ = sellRiceMoreBtn

    -- 配齐菜和米饭后按此收银
    local serveButton = UI.Button {
        id = "serveBtn",
        text = "收银",
        fontSize = S(15),
        letterSpacing = 1,
        width = S(168),
        height = S(46),
        borderRadius = S(4),
        borderWidth = 2,
        borderColor = C_ENAMEL_RIM,
        backgroundColor = C_SEAL,
        hoverBackgroundColor = C_SEAL_HOVER,
        pressedBackgroundColor = C_SEAL_DOWN,
        disabledBackgroundColor = { 214, 196, 162, 255 },
        textColor = C_PAPER,
        disabledTextColor = { 128, 106, 80, 255 },
        onClick = function()
            ServeOrder()
        end,
    }
    sellServeButton_ = serveButton

    local sellPanel = UI.Panel {
        id = "sellPanel",
        position = "absolute",
        left = 0,
        right = 0,
        top = 0,
        bottom = 0,
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "box-none",
        children = {
            UI.Panel {
                width = math.min(S(1180), viewW - S(48)),
                maxHeight = viewH - S(48),
                flexDirection = "column",
                paddingHorizontal = S(26),
                paddingVertical = S(20),
                gap = S(14),
                backgroundColor = C_PAPER,
                backgroundImage = UI_PAPER,
                backgroundFit = "cover",
                borderWidth = 3,
                borderColor = C_INK_LINE,
                borderRadius = S(6),
                boxShadow = SHADOW_PAPER,
                children = {
                    -- 抬头：出餐单 + 清馨印章
                    UI.Panel {
                        flexDirection = "row",
                        alignItems = "center",
                        gap = S(12),
                        children = {
                            UI.Label {
                                text = "出餐单",
                                fontSize = S(24),
                                fontWeight = "bold",
                                fontColor = C_INK,
                                letterSpacing = 3,
                            },
                            UI.Panel { flexGrow = 1 },
                            UI.Label {
                                text = "清馨",
                                fontSize = S(15),
                                fontColor = C_SEAL,
                                borderWidth = 2,
                                borderColor = C_SEAL,
                                borderRadius = 3,
                                paddingHorizontal = S(8),
                                paddingVertical = S(2),
                                rotate = 4,
                            },
                        },
                    },
                    -- 顾客点单：头像 + 一句开口的对白，删掉原来重复的订单文字
                    UI.Panel {
                        width = "100%",
                        flexDirection = "row",
                        alignItems = "center",
                        gap = S(10),
                        paddingHorizontal = S(14),
                        paddingVertical = S(8),
                        backgroundColor = { 226, 208, 172, 255 },
                        borderWidth = 1,
                        borderColor = { 150, 118, 78, 160 },
                        borderRadius = S(4),
                        children = {
                            UI.Panel {
                                width = S(42),
                                height = S(42),
                                borderRadius = S(21),
                                borderWidth = 2,
                                borderColor = { 246, 236, 214, 255 },
                                backgroundColor = { 210, 196, 166, 255 },
                                backgroundImage = "image/customer_avatar.png",
                                backgroundFit = "cover",
                            },
                            UI.Label {
                                text = "“" .. CUSTOMER_LINE .. "”",
                                fontSize = S(13),
                                fontColor = C_INK,
                                whiteSpace = "normal",
                                lineHeight = 1.4,
                                letterSpacing = 0.5,
                                flexGrow = 1,
                                flexShrink = 1,
                            },
                        },
                    },
                    UI.Panel {
                        height = 1,
                        backgroundColor = { 122, 87, 52, 90 },
                    },
                    -- 双栏主体：左菜品网格，右顾客托盘与米饭
                    UI.Panel {
                        width = "100%",
                        flexDirection = "row",
                        gap = S(22),
                        children = {
                            -- 左栏：台面上的菜
                            UI.Panel {
                                flexGrow = 3,
                                flexBasis = 0,
                                flexDirection = "column",
                                gap = S(10),
                                children = {
                                    UI.Label {
                                        text = "台面上的菜",
                                        fontSize = S(13),
                                        fontColor = C_INK_SOFT,
                                    },
                                    sellNoDishLabel,
                                    UI.Panel { flexGrow = 1 },
                                    sellDishGrid,
                                    UI.Panel { flexGrow = 1 },
                                },
                            },
                            -- 竖分隔线
                            UI.Panel {
                                width = 1,
                                alignSelf = "stretch",
                                backgroundColor = { 122, 87, 52, 80 },
                            },
                            -- 右栏：顾客餐盘 + 米饭选择
                            UI.Panel {
                                flexGrow = 2,
                                flexBasis = 0,
                                flexDirection = "column",
                                gap = S(12),
                                children = {
                                    UI.Label {
                                        text = "顾客的餐托盘",
                                        fontSize = S(13),
                                        fontColor = C_INK_SOFT,
                                    },
                                    sellTray,
                                    UI.Panel { flexGrow = 1 },
                                    UI.Panel {
                                        width = "100%",
                                        flexDirection = "row",
                                        alignItems = "center",
                                        gap = S(10),
                                        children = {
                                            sellRiceTag,
                                            UI.Panel { flexGrow = 1 },
                                            sellRiceLessBtn,
                                            sellRiceMoreBtn,
                                        },
                                    },
                                },
                            },
                        },
                    },
                    UI.Panel {
                        height = 1,
                        backgroundColor = { 122, 87, 52, 90 },
                    },
                    -- 底部：收起
                    UI.Panel {
                        width = "100%",
                        flexDirection = "row",
                        alignItems = "center",
                        gap = S(14),
                        children = {
                            UI.Panel { flexGrow = 1 },
                            UI.Button {
                                text = "收起",
                                fontSize = S(15),
                                width = S(132),
                                height = S(46),
                                borderRadius = S(4),
                                borderWidth = 2,
                                borderColor = C_INK_LINE,
                                backgroundColor = { 232, 216, 185, 255 },
                                textColor = C_INK,
                                onClick = function()
                                    CloseSellPanel()
                                end,
                            },
                            serveButton,
                        },
                    },
                },
            },
        },
    }
    sellPanel_ = sellPanel
    sellPanel:SetVisible(false)

    local uiRoot = UI.Panel {
        id = "sceneUI",
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        children = {
            -- 左上角经营 HUD
            dayHud,
            -- 右下角大拇指操作位：钩一只 / 剁一节
            UI.Button {
                id = "hookTrotterBtn",
                text = "钩一只",
                fontSize = 17,
                letterSpacing = 1,
                width = 108,
                height = 108,
                borderRadius = 20,
                position = "absolute",
                right = 30,
                bottom = 34,
                backgroundColor = C_SEAL,
                hoverBackgroundColor = C_SEAL_HOVER,
                pressedBackgroundColor = C_SEAL_DOWN,
                borderWidth = 3,
                borderColor = C_ENAMEL_RIM,
                boxShadow = SHADOW_BUTTON,
                textColor = C_PAPER,
                onClick = function()
                    if not Tray.IsBusy() then
                        Restaurant.HookTrotter()
                    end
                end,
            },
            -- 端盘时显示：手动把餐盘放进前台空槽
            UI.Button {
                id = "placeTrayBtn",
                text = "上柜",
                fontSize = 20,
                letterSpacing = 2,
                width = 108,
                height = 108,
                borderRadius = 20,
                position = "absolute",
                right = 30,
                bottom = 34,
                backgroundColor = C_SEAL,
                hoverBackgroundColor = C_SEAL_HOVER,
                pressedBackgroundColor = C_SEAL_DOWN,
                borderWidth = 3,
                borderColor = C_ENAMEL_RIM,
                boxShadow = SHADOW_BUTTON,
                textColor = C_PAPER,
                onClick = function()
                    local index = Tray.FindSlotNear(cameraNode_.position)
                    if index ~= nil and Tray.Place(index) then
                        print(string.format("[清馨] 快餐盘放入第 %d 个餐槽", index))
                    end
                end,
            },
            -- 靠近前台时显示：打开出餐单售卖
            UI.Button {
                id = "sellBtn",
                text = "售卖",
                fontSize = 20,
                letterSpacing = 2,
                width = 108,
                height = 108,
                borderRadius = 20,
                position = "absolute",
                right = 30,
                bottom = 34,
                backgroundColor = C_SEAL,
                hoverBackgroundColor = C_SEAL_HOVER,
                pressedBackgroundColor = C_SEAL_DOWN,
                borderWidth = 3,
                borderColor = C_ENAMEL_RIM,
                boxShadow = SHADOW_BUTTON,
                textColor = C_PAPER,
                onClick = function()
                    OpenSellPanel()
                end,
            },
            UI.Button {
                id = "chopTrotterBtn",
                text = "剁一节",
                fontSize = 15,
                letterSpacing = 1,
                width = 88,
                height = 88,
                borderRadius = 18,
                position = "absolute",
                right = 40,
                bottom = 176,
                backgroundColor = C_SEAL,
                hoverBackgroundColor = C_SEAL_HOVER,
                pressedBackgroundColor = C_SEAL_DOWN,
                borderWidth = 3,
                borderColor = C_ENAMEL_RIM,
                boxShadow = SHADOW_BUTTON,
                textColor = C_PAPER,
                onClick = function()
                    Restaurant.ChopTrotter()
                end,
            },
            -- 右下角拇指区：离开聚焦镜头（剁好后顺手端起餐盘）
            -- 叠在「剁一节」上方，右手拇指不用换位置就能按到
            UI.Button {
                id = "leaveFocusBtn",
                text = "← 回去",
                fontSize = 16,
                letterSpacing = 1,
                width = 132,
                height = 52,
                borderRadius = 4,
                position = "absolute",
                right = 30,
                bottom = 284,
                backgroundColor = C_PAPER,
                hoverBackgroundColor = C_PAPER_HOVER,
                pressedBackgroundColor = C_PAPER_DOWN,
                backgroundImage = UI_PAPER,
                backgroundFit = "cover",
                borderWidth = 2,
                borderColor = C_INK_LINE,
                boxShadow = SHADOW_PAPER,
                textColor = C_INK,
                onClick = function()
                    ExitFocusCamera()
                end,
            },
            -- 居中出餐单（默认隐藏，靠近前台点「售卖」时弹出）
            sellPanel,
            -- 左侧食材弹窗（默认隐藏，菜板上有整只猪脚时弹出）
            chopPanel,
        },
    }

    UI.SetRoot(uiRoot)
    RefreshDishChips()

    -- 剁猪脚按钮只在菜板上有整只猪脚时显示
    chopButton_ = uiRoot:FindById("chopTrotterBtn") --[[@as Button]]
    if chopButton_ ~= nil then
        chopButton_:SetVisible(false)
    end
    chopButtonVisible_ = false
    hookButton_ = uiRoot:FindById("hookTrotterBtn") --[[@as Button]]
    if hookButton_ ~= nil then
        -- 玩家出生在门口，离炖锅很远，先不显示
        hookButton_:SetVisible(false)
    end
    placeButton_ = uiRoot:FindById("placeTrayBtn") --[[@as Button]]
    if placeButton_ ~= nil then
        placeButton_:SetVisible(false)
    end
    leaveButton_ = uiRoot:FindById("leaveFocusBtn") --[[@as Button]]
    if leaveButton_ ~= nil then
        leaveButton_:SetVisible(false)
    end
    sellButton_ = uiRoot:FindById("sellBtn") --[[@as Button]]
    if sellButton_ ~= nil then
        sellButton_:SetVisible(false)
    end
end

-- ===== 售卖/出餐 =====

--- 刷新出餐单：台面上的菜、顾客餐盘、米饭选择
RefreshSellPanel = function()
    if sellPanel_ == nil then
        return
    end
    ---@type table<integer, { index: integer, name: string, image: string }>
    local dishBySlot = {}
    local dishes = Tray.GetSlotDishes()
    for _, dish in ipairs(dishes) do
        dishBySlot[dish.index] = dish
    end
    -- 已装进顾客餐盘的菜名，卡片上要盖「已装盘」
    local platedNames = {}
    for _, plated in ipairs(sellPlated_) do
        platedNames[plated.name] = true
    end
    for i = 1, SELL_SLOT_COUNT do
        local ref = sellDishCards_[i]
        if ref ~= nil then
            local dish = dishBySlot[i]
            if dish == nil then
                -- 空槽也保留一张卡位，网格不会塌陷，玩家能看出这里还能放菜
                ref.card:SetVisible(true)
                sellSlotNames_[i] = nil
                ref.name:SetText("空位")
                ref.name:SetStyle({ fontColor = C_INK })
                ref.image:SetStyle({
                    backgroundImage = nil,
                    backgroundColor = { 214, 200, 172, 120 },
                    imageTint = nil,
                    backgroundImageOpacity = 1,
                })
                ref.card:SetStyle({
                    backgroundColor = { 224, 210, 180, 150 },
                    borderColor = { 150, 130, 100, 80 },
                    borderWidth = 2,
                })
                ref.badge:SetVisible(false)
                ref.price:SetVisible(false)
                ref.dim:SetVisible(false)
                ref.platedMark:SetVisible(false)
            else
                ref.card:SetVisible(true)
                sellSlotNames_[i] = dish.name
                sellSlotImages_[i] = dish.image
                local wanted = CUSTOMER_WANTS[dish.name] == true
                local plated = platedNames[dish.name] == true
                ref.name:SetText(dish.name)
                ref.price:SetVisible(true)
                ref.price:SetText("¥" .. tostring(DISH_PRICES[dish.name] or DEFAULT_DISH_PRICE))
                ref.platedMark:SetVisible(plated)
                if wanted then
                    -- 顾客要的：菜图原色，卡片提亮 + 金边，右上角「点」标
                    ref.image:SetStyle({
                        backgroundImage = dish.image,
                        backgroundColor = nil,
                        imageTint = nil,
                        backgroundImageOpacity = 1,
                    })
                    ref.name:SetStyle({ fontColor = C_INK })
                    ref.card:SetStyle({
                        backgroundColor = { 252, 240, 206, 255 },
                        borderColor = { 196, 146, 46, 255 },
                        borderWidth = 2,
                    })
                    ref.badge:SetVisible(true)
                    ref.dim:SetVisible(false)
                else
                    -- 顾客不要的：菜图抽掉暖色压成灰调，卡片整体压暗，名字变浅
                    ref.image:SetStyle({
                        backgroundImage = dish.image,
                        backgroundColor = nil,
                        imageTint = { 120, 120, 116, 255 },
                        backgroundImageOpacity = 0.42,
                    })
                    ref.name:SetStyle({ fontColor = { 128, 112, 90, 215 } })
                    ref.card:SetStyle({
                        backgroundColor = { 198, 186, 164, 255 },
                        borderColor = { 146, 134, 114, 120 },
                        borderWidth = 2,
                    })
                    ref.badge:SetVisible(false)
                    ref.dim:SetVisible(true)
                end
            end
        end
    end
    if sellNoDishLabel_ ~= nil then
        sellNoDishLabel_:SetVisible(#dishes == 0)
    end
    -- 顾客托盘：按已装盘的顺序填进菜位，饭碗位跟随米饭选择
    for i = 1, SELL_ORDER_COUNT do
        local slot = sellPlateSlots_[i]
        if slot ~= nil then
            local plated = sellPlated_[i]
            slot.empty:SetVisible(plated == nil)
            slot.filled:SetVisible(plated ~= nil)
            if plated ~= nil then
                slot.image:SetStyle({ backgroundImage = plated.image })
            end
        end
    end
    if sellRiceSlotEmpty_ ~= nil then
        sellRiceSlotEmpty_:SetVisible(sellRice_ == nil)
    end
    if sellRiceSlotFilled_ ~= nil then
        sellRiceSlotFilled_:SetVisible(sellRice_ ~= nil)
    end
    if sellRiceSlotSmall_ ~= nil then
        sellRiceSlotSmall_:SetVisible(sellRice_ == "less")
    end
    if sellRiceSlotLarge_ ~= nil then
        sellRiceSlotLarge_:SetVisible(sellRice_ == "more")
    end
    if sellRiceTag_ ~= nil then
        if sellRice_ == "less" then
            sellRiceTag_:SetText("米饭：少量")
        elseif sellRice_ == "more" then
            sellRiceTag_:SetText("米饭：多加")
        else
            sellRiceTag_:SetText("米饭：未选")
        end
    end
    if sellRiceLessBtn_ ~= nil then
        sellRiceLessBtn_:SetStyle({
            backgroundColor = (sellRice_ == "less") and { 246, 231, 196, 255 } or { 232, 216, 185, 255 },
            borderColor = (sellRice_ == "less") and C_SEAL or C_INK_LINE,
            borderWidth = (sellRice_ == "less") and 2 or 1,
        })
    end
    if sellRiceMoreBtn_ ~= nil then
        sellRiceMoreBtn_:SetStyle({
            backgroundColor = (sellRice_ == "more") and { 246, 231, 196, 255 } or { 232, 216, 185, 255 },
            borderColor = (sellRice_ == "more") and C_SEAL or C_INK_LINE,
            borderWidth = (sellRice_ == "more") and 2 or 1,
        })
    end
    -- 菜和米饭配齐、且收银台前有顾客时才允许收银
    RefreshServeButton()
end

OpenSellPanel = function()
    if sellPanel_ == nil then
        return
    end
    sellPlated_ = {}
    sellRice_ = nil
    sellPanelOpen_ = true
    sellPanel_:SetVisible(true)
    RefreshSellPanel()
    -- 看单/装盘时不走路，移动端收起摇杆，避免误触
    if PlatformUtils.NeedsVirtualJoystick() then
        touchMoveX_ = 0.0
        touchMoveY_ = 0.0
        VirtualControls.SetVisible(false)
    end
    print("[清馨] 打开出餐单")
end


CloseSellPanel = function()
    sellPanelOpen_ = false
    if sellPanel_ ~= nil then
        sellPanel_:SetVisible(false)
    end
    if PlatformUtils.NeedsVirtualJoystick() then
        VirtualControls.SetVisible(true)
    end
end

--- 收银：把配好的一单交给顾客，计入今日收入，顾客随后离店
ServeOrder = function()
    if not OrderComplete() or not Restaurant.HasOrderingCustomer() then
        return
    end
    local total = OrderTotal()
    todayRevenue_ = todayRevenue_ + total
    coins_ = coins_ + total
    RefreshDayHUD()
    print(string.format("[清馨] 收银 ¥%d，今日收入 ¥%d / ¥%d，金币 ¥%d",
        total, todayRevenue_, DailyTarget(dayNumber_), coins_))
    Restaurant.ServeCustomer()
    sellPlated_ = {}
    sellRice_ = nil
    RefreshSellPanel()
    CloseSellPanel()
end

--- 靠近前台时显示售卖按钮；离开时收起出餐单
function UpdateSellUI()
    local near = Restaurant.IsNearCounter(cameraNode_.position)
    local show = near and focusMode_ == nil
        and not Tray.IsCarried() and not Tray.IsPlacing()
    if sellButton_ ~= nil and sellButton_:IsVisible() ~= show then
        sellButton_:SetVisible(show)
    end
    if not show and sellPanelOpen_ then
        CloseSellPanel()
    end
    if sellPanelOpen_ then
        RefreshServeButton()
    end
end

--- 刷新左侧食材弹窗：说明与逐节剁切进度
function UpdateChopProgress()
    local filled, total, active = Restaurant.GetChopProgress()
    if chopPanel_ ~= nil and active ~= chopPanelVisible_ then
        chopPanelVisible_ = active
        if active then
            chopPanel_:SetVisible(true)
            chopPanel_:SetStyle({ opacity = 1, translateX = 0 })
        else
            chopPanel_:SetStyle({ opacity = 0, translateX = -16 })
            chopPanel_:SetVisible(false)
        end
    end
    if chopButton_ ~= nil and active ~= chopButtonVisible_ then
        chopButtonVisible_ = active
        chopButton_:SetVisible(active)
    end

    -- 肉落到菜板后自动靠近并锁定镜头；回去由右下角「回去」或移动操作触发
    if active and not chopWasActive_ then
        if focusMode_ == nil then
            focusSavedPos_ = cameraNode_.position
        end
        focusMode_ = "in"
    end
    chopWasActive_ = active
    if total <= 0 then
        return
    end
    if filled ~= chopFilled_ then
        chopFilled_ = filled
        for i, pip in ipairs(chopPips_) do
            if i <= filled then
                pip:SetStyle({
                    backgroundColor = C_SEAL,
                    borderColor = { 120, 32, 22, 255 },
                    boxShadow = {},
                })
            else
                pip:SetStyle({
                    backgroundColor = { 232, 216, 185, 255 },
                    borderColor = { 150, 112, 70, 210 },
                    boxShadow = {},
                })
            end
        end
    end
    if chopProgressLabel_ ~= nil and filled ~= chopLabelFilled_ then
        chopLabelFilled_ = filled
        chopProgressLabel_:SetText(string.format("%d/%d 节", filled, total))
    end
end

--- 餐盘阶段：端起、落槽与按钮显隐
---@param dt number
function UpdateTrayPhase(dt)
    -- 盘子落进槽位后提示上菜完成
    local placedNow = Tray.IsPlaced()
    if placedNow and not wasPlaced_ then
        print("[清馨] 剁好的猪脚已放入前台餐槽")
    end
    wasPlaced_ = placedNow

    -- 已经离开聚焦（没有「离开」可点）时，菜板上的切块自动装盘并端起
    if focusMode_ == nil and Restaurant.ChoppedPieceCount() > 0 then
        Restaurant.PlateTrotter()
    end
    if TrayReady() and focusMode_ == nil and Tray.Grab() then
        print("[清馨] 端起了剁好的猪脚")
    end

    -- 右下角「离开」只在聚焦时出现；端盘时换成「放下」手动落槽
    if leaveButton_ ~= nil then
        leaveButton_:SetVisible(focusMode_ == "in")
    end

    local carrying = Tray.IsCarried()
    if placeButton_ ~= nil and placeButton_:IsVisible() ~= carrying then
        placeButton_:SetVisible(carrying)
    end

    if hookButton_ ~= nil then
        -- 剁切聚焦时不再显示「钩一只」，避免和剁切操作抢按钮
        local hookVisible = focusMode_ == nil
            and Restaurant.CanHookTrotter()
            and Restaurant.IsNearTrotter(cameraNode_.position)
        if hookButton_:IsVisible() ~= hookVisible then
            hookButton_:SetVisible(hookVisible)
        end
    end
end

--- 移动端：左下虚拟摇杆 + 右侧拖动转视角
function CreateTouchControls()
    if not PlatformUtils.NeedsVirtualJoystick() then
        return
    end

    VirtualControls.CreateTouchLookArea({
        regionPreset = "right_half",
        sensitivity = 0.16,
        on_look = function(deltaYaw, deltaPitch)
            yaw_ = yaw_ + deltaYaw
            pitch_ = pitch_ + deltaPitch
            if pitch_ > 85.0 then pitch_ = 85.0 end
            if pitch_ < -85.0 then pitch_ = -85.0 end
        end,
    })

    VirtualControls.CreateJoystick({
        -- 中心离屏幕左下各 260，底座半径 180：既够大，又不贴边
        position = Vector2(260, -260),
        alignment = { HA_LEFT, VA_BOTTOM },
        baseRadius = 180,
        knobRadius = 76,
        -- 满速拖动距离跟底座半径对齐，手感才和视觉一致
        moveRadius = 180,
        pressRegionRadius = 280,
        deadZone = 0.12,
        on_move = function(x, y)
            touchMoveX_ = x
            touchMoveY_ = y
        end,
        on_move_end = function()
            touchMoveX_ = 0.0
            touchMoveY_ = 0.0
        end,
    })

    print("[清馨] 触屏控制已启用")
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    HandleCamera(dt)
    Restaurant.UpdateDoors(cameraNode_.position, dt)
    Restaurant.UpdateKitchenProps(dt)
    Tray.Update(dt, cameraNode_)
    UpdateChopProgress()
    UpdateTrayPhase(dt)
    UpdateSellUI()
    UpdateDayHUD(dt)
    Restaurant.UpdateCat(cameraNode_, dt)
    Restaurant.UpdateCustomer(cameraNode_, dt)

    -- TEMP-TEST: 自动收银一次，验证端盘去座位与坐姿
    if tempTest_ and Restaurant.HasOrderingCustomer() then
        tempTest_ = false
        sellPlated_ = {
            { name = Tray.PLAYER_DISH_NAME, image = Tray.PLAYER_DISH_IMAGE },
            { name = "青椒炒肉", image = "image/dish_fill_pepper_pork.png" },
            { name = "番茄滑蛋", image = "image/dish_fill_tomato_egg.png" },
        }
        sellRice_ = "less"
        ServeOrder()
    end
end

--- 镜头自动靠近菜板并锁定（离开时直接瞬移，不做过渡）
---@param dt number
function UpdateFocusCamera(dt)
    if input:GetKeyDown(KEY_W) or input:GetKeyDown(KEY_A) or input:GetKeyDown(KEY_S)
        or input:GetKeyDown(KEY_D) or input:GetMouseButtonDown(MOUSEB_RIGHT) then
        ExitFocusCamera()
        return
    end

    local k = 1.0 - math.exp(-dt * 7.0)
    cameraNode_.position = cameraNode_.position:Lerp(FOCUS_POS, k)
    yaw_ = yaw_ + ShortestAngleDelta(yaw_, FOCUS_YAW) * k
    pitch_ = pitch_ + (FOCUS_PITCH - pitch_) * k
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)
    lastPos_ = cameraNode_.position
end

---@param dt number
function HandleCamera(dt)
    if focusMode_ ~= nil then
        UpdateFocusCamera(dt)
        return
    end
    if input:GetMouseButtonDown(MOUSEB_RIGHT) then
        yaw_ = yaw_ + input.mouseMoveX * CONFIG.MouseSensitivity
        pitch_ = pitch_ + input.mouseMoveY * CONFIG.MouseSensitivity
        if pitch_ > 85.0 then pitch_ = 85.0 end
        if pitch_ < -85.0 then pitch_ = -85.0 end
    end
    -- 鼠标 / 触屏视角都集中在这里应用
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)

    local speed = CONFIG.Speed
    if input:GetKeyDown(KEY_SHIFT) then
        speed = CONFIG.FastSpeed
    end

    if input:GetKeyDown(KEY_W) then
        cameraNode_:Translate(Vector3(0, 0, 1) * dt * speed)
    end
    if input:GetKeyDown(KEY_S) then
        cameraNode_:Translate(Vector3(0, 0, -1) * dt * speed)
    end
    if input:GetKeyDown(KEY_A) then
        cameraNode_:Translate(Vector3(-1, 0, 0) * dt * speed)
    end
    if input:GetKeyDown(KEY_D) then
        cameraNode_:Translate(Vector3(1, 0, 0) * dt * speed)
    end

    -- 移动端摇杆（y 向下为正，向上推为前进）
    if touchMoveX_ ~= 0.0 or touchMoveY_ ~= 0.0 then
        cameraNode_:Translate(Vector3(touchMoveX_, 0, -touchMoveY_) * dt * speed)
    end

    -- 平面移动：锁定视高，用扫掠方式处理墙体与家具阻挡
    local pos = Collision.SweepMove(lastPos_, Vector3(cameraNode_.position.x, EYE_HEIGHT, cameraNode_.position.z))

    -- 店外广场边界：只允许在门面正前方活动，防止绕过墙垛到建筑背面
    if pos.z > 8.2 then
        if pos.x < -11.3 then pos.x = -11.3 end
        if pos.x > 11.3 then pos.x = 11.3 end
        if pos.z > 13.8 then pos.z = 13.8 end
    end

    pos.y = EYE_HEIGHT
    pos = Collision.Resolve(pos)
    pos.y = EYE_HEIGHT
    cameraNode_.position = pos
    lastPos_ = pos
end
