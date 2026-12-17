-- 清馨快餐店 —— 3D 场景漫游
local UI = require("urhox-libs/UI")
local VirtualControls = require("urhox-libs/UI/VirtualControls")
local PlatformUtils = require("urhox-libs/Platform/PlatformUtils")
local Restaurant = require("Game.Restaurant")
local Customer = require("Game.Customer")
local WaitHUD = require("Game.WaitHUD")
local Collision = require("Game.Collision")
local Tray = require("Game.Tray")
local Ledger = require("Game.Ledger")
local HomePage = require("Game.HomePage")
local Trees = require("Game.Trees")
local TreeGarden = require("Game.TreeGarden")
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

-- 像素风 UI：深蓝灰实色面板 + 单一琥珀强调色
local PixelUI = require("Game.PixelUI")
local P = PixelUI.COL
-- 米饭团素材（透明背景），放进出餐单的饭格
local UI_RICE_SCOOP = "image/rice_bowl.png"
-- 兼容旧刷新代码里的颜色名：全部落到像素色板
local C_PAPER = P.panel
local C_PAPER_HOVER = P.panelHi
local C_PAPER_DOWN = P.panelDark
local C_INK = P.text
local C_INK_SOFT = P.dim
local C_INK_LINE = P.border
local C_SEAL = P.amber
local C_SEAL_HOVER = P.amberHi
local C_SEAL_DOWN = P.amberLo
local C_ENAMEL_RIM = P.amberHi
local SHADOW_PAPER = PixelUI.BEVEL
local SHADOW_BUTTON = PixelUI.BEVEL

local EYE_HEIGHT = 1.7
---@type Widget[]
local chopPips_ = {}
local chopFilled_ = -1
---@type Panel|nil
local chopPanel_
---@type Label|nil
local chopProgressLabel_
---@type Button|nil
local leaveButton_
local leaveLabel_ = ""
local wasPlaced_ = false
local chopPanelVisible_ = true
local chopLabelFilled_ = -1

-- ===== 底部菜品选择列表（点「炒菜」弹出，可上下滑动）+ 圆形 Q 版按钮 =====
---@class DishOptionRef
---@field root Panel
---@field name string
local dishOptions_ = {}
---@type Panel|nil
local dishListPanel_
local dishListOpen_ = false
---@type Button|nil
local cookButtonWidget_
---@type Button|nil
local leaveButtonWidget_
---@type Button|nil
local actionButtonWidget_
---@type Label|nil
local actionLabel_
---@type Label|nil
local mainLabel_
---@type Label|nil
local leaveLabel_
local actionLabelText_ = ""
local mainLabelText_ = ""
local mainActionMode_ = nil
local actionButtonDisabled_ = false
local actionButtonShown_ = false
local cookButtonShown_ = false
local leaveButtonShown_ = false
local leaveText_ = ""
local dishListBuilt_ = false
-- 主按钮 / 动作按钮的动态回调（CreateUI 里赋值）
---@type fun()|nil
local mainActionHandler_ = nil
---@type fun()|nil
local actionButtonHandler_ = nil
local OpenDishList
local CloseDishList
-- 底部菜品列表可选菜（名称 + 图标，和操作台对应）
---@type { name: string, icon: string }[]
local DISH_LIST = {
    { name = "手打牛肉丸", icon = "image/dish_fill_beef_balls.png" },
    { name = "番茄炒鸡蛋", icon = "image/dish_fill_tomato_egg.png" },
    { name = "卤猪脚", icon = "image/ingredient_trotter_20261211111422.png" },
}

-- ===== 手打牛肉丸操作台 =====
local BEEF_ICON = "image/ingredient_beef_paste_20261214080925.png"
local BEEF_PIP_COUNT = 16
---@type Widget[]
local beefPips_ = {}
local beefFilled_ = -1
---@type Panel|nil
local beefPanel_
---@type Label|nil
local beefStageLabel_
---@type Label|nil
local beefHintLabel_
---@type Label|nil
local beefProgressLabel_
local beefPanelVisible_ = false
local beefLabelFilled_ = -1
local beefLabelPhase_ = ""

-- ===== 番茄炒鸡蛋操作台 =====
local TOMATO_ICON = "image/dish_fill_tomato_egg.png"
local TOMATO_PIP_COUNT = 12
---@type Widget[]
local tomatoPips_ = {}
local tomatoFilled_ = -1
---@type Panel|nil
local tomatoPanel_
---@type Label|nil
local tomatoStageLabel_
---@type Label|nil
local tomatoHintLabel_
---@type Label|nil
local tomatoProgressLabel_
local tomatoPanelVisible_ = false
local tomatoLabelFilled_ = -1
local tomatoLabelPhase_ = ""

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
-- 开局给一笔启动资金，用来在老板账本里进货 / 装修
local coins_ = Ledger.START_COINS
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
---@type Panel[]
local dayProgressSegs_ = {}

---@class DishChipRef
---@field root Panel
---@field photo Panel
---@field count Label
---@type DishChipRef[]
local dishChips_ = {}
local dishChipSignature_ = ""

-- 售卖/出餐：靠近前台时显示售卖按钮，点开居中出餐单
-- 顾客点单：3 道菜 + 一碗饭
local CUSTOMER_ORDER = { Tray.PLAYER_DISH_NAME, "青椒炒肉", "番茄滑蛋" }
-- 顾客开口点单的一句话，出餐单里展示
local CUSTOMER_LINE = "老板，" .. table.concat(CUSTOMER_ORDER, "、") .. "，再来碗米饭！"
-- 出餐价格（单位：元）：荤菜 5 元、素菜 2 元、米饭 1 元
local MEAT_PRICE = 5
local VEG_PRICE = 2
local RICE_PRICE = 1
-- 素菜只有番茄滑蛋；青椒炒肉按荤菜算
---@type table<string, boolean>
local VEG_DISHES = { ["番茄滑蛋"] = true }
-- 玩家自己做的、每天不自动补份数的菜
---@type table<string, boolean>
local COOKED_DISHES = { ["牛肉丸"] = true, ["番茄滑蛋"] = true }

--- 按菜名取单价
---@param name string
---@return integer
local function DishPrice(name)
    if VEG_DISHES[name] == true then
        return VEG_PRICE
    end
    return MEAT_PRICE
end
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
-- 每个餐槽当前的可出餐份数
---@type table<integer, integer>
local sellSlotPortions_ = {}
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
local sellServeButton_
---@type Panel|nil
local sellPanel_
---@type Label|nil
local sellNoDishLabel_
---@type Label|nil
local sellTotalLabel_
---@type Label|nil
local sellRiceTag_
---@type Button|nil
local sellRiceLessBtn_
---@type Button|nil
local sellRiceMoreBtn_
local sellPanelOpen_ = false
---@type string|nil
local sellRice_ = nil -- nil | "less" | "more"
-- 顾客是否要求饭上淋卤汁 / 玩家是否已淋
local sellSauceWanted_ = false
local sellSauce_ = false
---@type Label|nil
local sellCustomerLine_
---@type Button|nil
local sellSauceBtn_
---@type Panel[]
local sellRiceSauces_ = {}
-- 出餐单校验失败的浮动提示条
---@type Panel|nil
local sellHintBar_
---@type Label|nil
local sellHintLabel_
local sellHintTimer_ = 0.0
-- 顶部中央的顾客等待头像（圆环 = 剩余耐心）
---@type WaitHUDRefs|nil
local waitHud_
local OpenSellPanel
local CloseSellPanel
local RefreshSellPanel
local ServeOrder

-- 剁猪脚时的自动镜头：贴近菜板并锁定，剁完返回原位
local FOCUS_POS = Vector3(10.95, 1.40, 3.86)
local FOCUS_YAW = 90.0
local FOCUS_PITCH = 30.0
-- 手打牛肉丸操作台的自动镜头：统一在最左侧共用菜板（z=3.9）上做，温水盆在菜板旁
local BEEF_FOCUS_POS = Vector3(10.95, 1.48, 3.53)
local BEEF_FOCUS_YAW = 90.0
local BEEF_FOCUS_PITCH = 32.0
-- 捶打阶段：正俯视对准共用菜板，留出握把和下砸空间
local BEEF_TOP_POS = Vector3(11.35, 2.70, 3.90)
local BEEF_TOP_YAW = 90.0
local BEEF_TOP_PITCH = 90.0
-- 颠锅阶段：镜头挪到旁边那口炒锅
local BEEF_TOSS_POS = Vector3(10.42, 1.72, -0.66)
local BEEF_TOSS_YAW = 90.0
local BEEF_TOSS_PITCH = 22.0
-- 番茄炒鸡蛋：切番茄阶段贴近最左侧共用菜板俯看番茄（z=3.9）
local TOMATO_CUT_POS = Vector3(11.22, 1.30, 3.9)
local TOMATO_CUT_YAW = 90.0
local TOMATO_CUT_PITCH = 45.0
-- 下锅/颠锅阶段：镜头挪到旁边 z=0.7 的炒锅
local TOMATO_TOSS_POS = Vector3(10.42, 1.72, 0.74)
local TOMATO_TOSS_YAW = 90.0
local TOMATO_TOSS_PITCH = 22.0
-- 离开菜板后自动转向店内（-X，朝前台/玻璃隔断），端着盘子不用再手动转身
local LEAVE_YAW = 270.0
local LEAVE_PITCH = -3.0
---@type string|nil
local focusMode_ = nil -- "chop" | "beef" | "tomato"
local chopWasActive_ = false
local focusSavedPos_ = Vector3(0, 0, 0)
---@type Widget|nil
local sceneUiRoot_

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
        and (not sellSauceWanted_ or sellSauce_)
end

--- 当前订单应收金额
---@return integer
local function OrderTotal()
    local total = 0
    for _, plated in ipairs(sellPlated_) do
        total = total + DishPrice(plated.name)
    end
    if sellRice_ ~= nil then
        total = total + RICE_PRICE
    end
    return total
end

--- 出餐单校验提示：短暂显示一条原因，2.4 秒后自动收起
---@param text string
local function ShowSellHint(text)
    if sellHintBar_ == nil or sellHintLabel_ == nil then
        return
    end
    sellHintLabel_:SetText(text)
    sellHintBar_:SetVisible(true)
    sellHintTimer_ = 2.4
end

--- 根据订单与顾客状态刷新收银按钮
local function RefreshServeButton()
    if sellTotalLabel_ ~= nil then
        sellTotalLabel_:SetText("¥" .. tostring(OrderTotal()))
    end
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
    -- 始终可点击：缺菜/上错时点击给出具体提示，而不是灰按钮毫无反馈
    sellServeButton_:SetDisabled(false)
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
    if #dayProgressSegs_ > 0 then
        local pct = 0
        if target > 0 then
            pct = math.min(100, math.floor(todayRevenue_ * 100 / target + 0.5))
        end
        local filled = math.floor(pct * #dayProgressSegs_ / 100 + 0.5)
        for i, seg in ipairs(dayProgressSegs_) do
            seg:SetStyle({ backgroundColor = (i <= filled) and P.amber or { 60, 68, 84, 255 } })
        end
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
            group.count = group.count + (dish.portions or 1)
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
                ref.photo:SetStyle({ backgroundImage = group.image })
                ref.count:SetText(tostring(group.count))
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
        -- 新的一天：自己不能做的展示菜补满份数，能做的菜（牛肉丸、番茄滑蛋）保留库存
        Tray.RestockDisplayDishes(COOKED_DISHES)
        RefreshDayHUD()
        if sellPanelOpen_ then
            RefreshSellPanel()
        end
        print(string.format("[清馨] 进入第 %d 天，目标收益 ¥%d", dayNumber_, DailyTarget(dayNumber_)))
    end

    if dayTimerLabel_ ~= nil then
        local remain = math.max(1, math.ceil(dayTimeLeft_))
        local text = string.format("%02d:%02d", remain // 60, remain % 60)
        if text ~= dayTimerText_ then
            dayTimerText_ = text
            dayTimerLabel_:SetText(text)
            dayTimerLabel_:SetStyle({
                fontColor = (remain <= 10) and P.amberHi or P.amber,
            })
        end
    end

    RefreshDishChips()
end

--- 离开聚焦镜头；把手头做好的菜一起装盘端起来
function ExitFocusCamera()
    local mode = focusMode_
    if mode == nil then
        return
    end
    if mode == "chop" then
        -- 只带走在点击时已经落刀的切块，正在下落的这一刀作废
        Restaurant.CancelChop()
        -- 案板上没剁过的猪脚放回锅里；剁了一半的把剩余补成切块
        Restaurant.ResetBoardTrotters()
        if Restaurant.PlateTrotter() then
            print("[清馨] 剁好的猪脚已装盘")
        end
    elseif mode == "beef" then
        -- 没做完的半成品直接清掉；做完的丸子已经装盘
        Restaurant.CancelBeefBalls()
    elseif mode == "tomato" then
        -- 没做完的半成品直接清掉；做完的番茄炒鸡蛋已经装盘
        Restaurant.CancelTomatoEgg()
    end
    if TrayReady() then
        if Tray.Grab() then
            print("[清馨] 端起了做好的快餐盘")
        end
    end
    -- 直接回到操作前的位置并转向店内，不做过渡插值：
    -- 过渡期间视角被接管，玩家会感觉移动发滞
    cameraNode_.position = focusSavedPos_
    yaw_ = LEAVE_YAW
    pitch_ = LEAVE_PITCH
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)
    lastPos_ = focusSavedPos_
    focusMode_ = nil
    -- 离开操作镜头后把虚拟摇杆还给玩家
    if PlatformUtils.NeedsVirtualJoystick() then
        VirtualControls.SetVisible(not sellPanelOpen_)
    end
end

---@type CascadeParticleSystemInstance|nil
local rainInstance_
---@type Material|nil
local rainMaterial_

function Start()
    graphics.windowTitle = CONFIG.Title

    PixelUI.Init()

    CreateScene()
    SetupCamera()
    Restaurant.Build(scene_)
    Trees.Init(scene_)
    CreateRain()
    CreateUI()
    RefreshDayHUD()
    CreateTouchControls()

    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("MouseButtonDown", "HandleTreeMouseDown")
    SubscribeToEvent("MouseButtonUp", "HandleTreeMouseUp")
    SubscribeToEvent("MouseMove", "HandleTreeMouseMove")
    -- 手机触屏：单独订阅了 TouchBegin 后触屏只走触摸处理函数，种树摆位要同时接上
    SubscribeToEvent("TouchBegin", "HandleTreeTouchBegin")
    SubscribeToEvent("TouchMove", "HandleTreeTouchMove")
    SubscribeToEvent("TouchEnd", "HandleTreeTouchEnd")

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

-- ===== 首页店铺全景 =====
-- 开局首页把相机摆到店外高处，斜俯视整间店（含门头、屋顶、广场）
local HOME_CAM_POS = Vector3(15.5, 14.5, 22.0)
local HOME_CAM_PITCH = 24.0
local HOME_CAM_YAW = 200.0
---@type Vector3|nil
local homeSavedPos_
---@type Node|nil
local homeLightNode_
local homeViewOn_ = false

function EnterHomeView()
    if cameraNode_ == nil or homeViewOn_ then
        return
    end
    homeSavedPos_ = cameraNode_.position
    cameraNode_.position = HOME_CAM_POS
    cameraNode_.rotation = Quaternion(HOME_CAM_PITCH, HOME_CAM_YAW, 0)
    -- 店外夜景偏暗，首页加一盏不投影的暖色补光，照亮门头与招牌
    homeLightNode_ = scene_:CreateChild("HomeViewLights")
    local homeLight = homeLightNode_:CreateComponent("Light")
    homeLight.lightType = LIGHT_DIRECTIONAL
    homeLight.direction = Vector3(-0.3, -1.0, -0.55)
    homeLight.color = Color(1.0, 0.93, 0.82)
    homeLight.brightness = 5.5
    homeLight.castShadows = false
    -- 门头两盏暖光，把招牌、雨棚和门口绿植照亮
    for _, x in ipairs({ -6.0, 6.0 }) do
        local lampNode = homeLightNode_:CreateChild("HomeViewLamp")
        lampNode.position = Vector3(x, 4.2, 10.0)
        local lamp = lampNode:CreateComponent("Light")
        lamp.lightType = LIGHT_POINT
        lamp.color = Color(1.0, 0.87, 0.68)
        lamp.brightness = 14.0
        lamp.range = 18.0
        lamp.castShadows = false
    end
    homeViewOn_ = true
    print("[清馨] 首页店铺全景")
end

function ExitHomeView()
    if not homeViewOn_ then
        return
    end
    if homeLightNode_ ~= nil then
        homeLightNode_:Remove()
        homeLightNode_ = nil
    end
    local pos = homeSavedPos_ or Vector3(0, EYE_HEIGHT, 6.3)
    cameraNode_.position = pos
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)
    lastPos_ = pos
    homeViewOn_ = false
end

-- ===== 圆形 Q 版按钮 / 底部菜品列表 =====
--- 按可用宽度把字号缩小到不溢出（pt 单位；留 4px 边距给描边）
---@param text string
---@param baseFontSize number 期望字号（pt）
---@param maxWidth number 可用宽度（base px）
---@param minFontSize? number 最小字号（pt）
---@return number 实际可用字号（pt）
local function FitFontSize(text, baseFontSize, maxWidth, minFontSize)
    if text == "" or baseFontSize <= 0 or maxWidth <= 0 then
        return baseFontSize
    end
    local face = UI.Theme.FontFace("pixel", "normal")
    local pxSize = UI.Theme.FontSize(baseFontSize)
    local w = UI.MeasureTextWidth(text, pxSize, face, nil)
    local usable = math.max(1, maxWidth - 4)
    if w <= usable or w <= 0 then
        return baseFontSize
    end
    -- FontSize(pt) 对 pt 线性：按宽度比例反推字号
    local scale = UI.Theme.FontSize(10) / 10
    if scale <= 0 then
        scale = 1
    end
    local fittedPx = pxSize * usable / w
    local fittedPt = fittedPx / scale
    local minSize = minFontSize or 8
    return math.max(minSize, math.min(baseFontSize, math.floor(fittedPt * 10 + 0.5) / 10))
end

-- 每个标签记住自己的基础字号 / 可用宽度，切换文案时重新适配
---@class FitLabelCfg
---@field baseFontSize number
---@field maxWidth number
---@field minFontSize number
---@type table<Label, FitLabelCfg>
local fitLabelCfg_ = setmetatable({}, { __mode = "k" })

---@param label Label|nil
---@param cfg FitLabelCfg
local function RememberLabelFit(label, cfg)
    if label ~= nil then
        fitLabelCfg_[label] = cfg
    end
end

--- 设置文字并按宽度自动缩字号，保证按钮文字不溢出
---@param label Label|nil
---@param text string
local function SetLabelFit(label, text)
    if label == nil then
        return
    end
    local cfg = fitLabelCfg_[label]
    if cfg ~= nil then
        label:SetFontSize(FitFontSize(text, cfg.baseFontSize, cfg.maxWidth, cfg.minFontSize))
    end
    label:SetText(text)
end

-- 圆形按钮：正圆（半径 = 边长/2）、粗深色描边、上下渐变高光、底部硬阴影、白色粗描边文字
---@param opts table { size, from, to, border, top, bottom, text, fontSize, textColor, disabledFrom, disabledTo, onClick }
---@return Button, Label
local function MakeRoundButton(opts)
    local size = opts.size
    local from = opts.from
    local to = opts.to
    local textColor = opts.textColor or { 255, 250, 240, 255 }
    local baseFontSize = opts.fontSize or math.floor(size * 0.26)
    -- 圆内文字可用宽度（按圆内接矩形估：直径的 ~72%，留出描边）
    local textMaxW = opts.textMaxWidth or math.floor(size * 0.72)
    local label = UI.Label {
        text = opts.text or "",
        fontSize = FitFontSize(opts.text or "", baseFontSize, textMaxW, opts.minFontSize or 8),
        fontColor = textColor,
        fontFamily = "pixel",
        textAlign = "center",
        verticalAlign = "middle",
        width = textMaxW,
        maxLines = 1,
        whiteSpace = "nowrap",
        textStroke = { width = 2, color = opts.strokeColor or { 70, 34, 12, 255 } },
        textShadow = { offsetX = 0, offsetY = 2, blur = 0, color = { 0, 0, 0, 110 } },
        pointerEvents = "none",
    }
    RememberLabelFit(label, {
        baseFontSize = baseFontSize,
        maxWidth = textMaxW,
        minFontSize = opts.minFontSize or 8,
    })
    local highlight = UI.Panel {
        position = "absolute",
        top = math.floor(size * 0.10),
        left = math.floor(size * 0.20),
        width = math.floor(size * 0.60),
        height = math.floor(size * 0.26),
        borderRadius = math.floor(size * 0.30),
        backgroundColor = { 255, 255, 255, 70 },
        pointerEvents = "none",
    }
    local btn = UI.Button {
        id = opts.id,
        width = size,
        height = size,
        borderRadius = math.floor(size * 0.5),
        backgroundGradient = { type = "linear", direction = "to-bottom", from = from, to = to },
        hoverBackgroundGradient = {
            type = "linear", direction = "to-bottom",
            from = { math.min(255, from[1] + 18), math.min(255, from[2] + 18), math.min(255, from[3] + 18), from[4] },
            to = { math.min(255, to[1] + 18), math.min(255, to[2] + 18), math.min(255, to[3] + 18), to[4] },
        },
        pressedBackgroundGradient = {
            type = "linear", direction = "to-bottom",
            from = { math.max(0, from[1] - 22), math.max(0, from[2] - 22), math.max(0, from[3] - 22), from[4] },
            to = { math.max(0, to[1] - 22), math.max(0, to[2] - 22), math.max(0, to[3] - 22), to[4] },
        },
        borderWidth = 3,
        borderColor = opts.border or { 64, 32, 12, 255 },
        boxShadow = {
            { x = 0, y = 5, blur = 0, spread = 0, color = { 0, 0, 0, 120 } },
            { x = 0, y = -3, blur = 6, spread = 0, color = { 255, 255, 255, 40 }, inset = true },
        },
        padding = 0,
        justifyContent = "center",
        alignItems = "center",
        children = { highlight, label },
        onClick = opts.onClick,
    }
    return btn, label
end

--- 底部菜品列表（屏幕底部居中的横向菜品卡条，可左右滑动）；点某道菜开始对应操作流程
---@param parent Widget
local function BuildDishListUI(parent)
    if dishListBuilt_ then
        return
    end
    dishListBuilt_ = true
    local compact = PixelUI.Compact == true
    local sa = UI.GetSafeAreaInsets() or { left = 0, top = 0, right = 0, bottom = 0 }
    local saBottom = sa.bottom or 0
    local cardW = compact and 128 or 156
    local cardH = compact and 60 or 80
    local iconSize = compact and 40 or 54
    local nameSize = compact and 11 or 13

    local cards = {}
    dishOptions_ = {}
    for dishIndex, dish in ipairs(DISH_LIST) do
        local nameMaxW = compact and (cardW - iconSize - 20) or (cardW - 16)
        local nameLabel = UI.Label {
            text = dish.name,
            fontSize = FitFontSize(dish.name, nameSize, nameMaxW, 9),
            fontColor = P.text,
            fontFamily = "pixel",
            textAlign = "center",
            whiteSpace = "nowrap",
            maxLines = 1,
            flexShrink = 0,
            pointerEvents = "none",
        }
        RememberLabelFit(nameLabel, {
            baseFontSize = nameSize,
            maxWidth = compact and (cardW - iconSize - 20) or (cardW - 16),
            minFontSize = 9,
        })
        local icon = UI.Panel {
            width = iconSize,
            height = iconSize,
            borderRadius = math.floor(iconSize * 0.5),
            backgroundImage = dish.icon,
            backgroundFit = "cover",
            borderWidth = 2,
            borderColor = P.amber,
            pointerEvents = "none",
        }
        local card = UI.Button {
            id = "dishCard_" .. tostring(dishIndex),
            width = cardW,
            height = cardH,
            borderRadius = compact and 14 or 18,
            flexDirection = compact and "row" or "column",
            alignItems = "center",
            justifyContent = "center",
            gap = compact and 6 or 4,
            padding = 4,
            backgroundColor = P.panel,
            hoverBackgroundColor = P.panelHi,
            pressedBackgroundColor = P.panelDark,
            borderWidth = 2,
            borderColor = P.border,
            boxShadow = PixelUI.BEVEL,
            children = { icon, nameLabel },
            onClick = function()
                -- 选中这道菜：按菜名开始对应操作，然后收起列表
                local started = false
                if dish.name == "手打牛肉丸" then
                    if focusMode_ == nil and Restaurant.CanStartBeefBalls() then
                        focusSavedPos_ = cameraNode_.position
                        Restaurant.StartBeefBalls()
                        focusMode_ = "beef"
                        started = true
                    end
                elseif dish.name == "番茄炒鸡蛋" then
                    if focusMode_ == nil and Restaurant.CanStartTomatoEgg() then
                        focusSavedPos_ = cameraNode_.position
                        Restaurant.StartTomatoEgg()
                        focusMode_ = "tomato"
                        started = true
                    end
                elseif dish.name == "卤猪脚" then
                    if focusMode_ == nil and not Tray.IsBusy() then
                        Restaurant.HookTrotter()
                        started = true
                    end
                end
                if started then
                    CloseDishList()
                end
            end,
        }
        cards[#cards + 1] = card
        dishOptions_[#dishOptions_ + 1] = { root = card, name = dish.name }
    end

    -- 可左右滑动的菜品卡条（底部居中）
    local scroll = UI.ScrollView {
        width = compact and math.min(540, 620) or math.min(760, 900),
        height = cardH + (compact and 16 or 20),
        scrollX = true,
        scrollY = false,
        showScrollbar = false,
        bounces = true,
        children = {
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                gap = compact and 8 or 12,
                paddingHorizontal = compact and 10 or 14,
                height = "100%",
                children = cards,
            },
        },
    }
    -- 包一层：底部居中 + 不挡游戏点击（空白区域穿透）
    local panel = UI.Panel {
        id = "dishListPanel",
        position = "absolute",
        left = 0,
        right = 0,
        bottom = (compact and 18 or 26) + saBottom,
        alignItems = "center",
        pointerEvents = "box-none",
        children = { scroll },
    }
    panel:SetVisible(false)
    dishListBuilt_ = true
    dishListPanel_ = panel
    parent:AddChild(panel)
end

--- 打开/关闭底部菜品列表（只允许在烹饪区展开）
OpenDishList = function()
    if dishListPanel_ == nil then
        return
    end
    dishListOpen_ = true
    dishListPanel_:SetVisible(true)
    -- 打开列表时收起摇杆，避免误触
    if PlatformUtils.NeedsVirtualJoystick() then
        touchMoveX_ = 0.0
        touchMoveY_ = 0.0
        VirtualControls.SetVisible(false)
    end
    print("[清馨] 打开菜品列表")
end

CloseDishList = function()
    if dishListPanel_ == nil then
        return
    end
    dishListOpen_ = false
    dishListPanel_:SetVisible(false)
    if PlatformUtils.NeedsVirtualJoystick() and focusMode_ == nil and not sellPanelOpen_ then
        VirtualControls.SetVisible(true)
    end
end

--- 首页俯视状态下收起游戏内 HUD / 场景入口按钮（账本等浮层由各自 zIndex 控制）
---@param active boolean
function SyncHomeViewUI(active)
    local uiRoot = sceneUiRoot_
    if uiRoot == nil then
        return
    end
    local dayHudWidget = uiRoot:FindById("dayHud")
    if dayHudWidget ~= nil then
        dayHudWidget:SetVisible(not active)
    end
    if waitHud_ ~= nil then
        waitHud_.root:SetVisible(not active)
    end
    local ledgerBtnWidget = uiRoot:FindById("openLedgerBtn")
    if ledgerBtnWidget ~= nil then
        ledgerBtnWidget:SetVisible(not active)
    end
    local treeBtnWidget = uiRoot:FindById("treeGardenBtn")
    if treeBtnWidget ~= nil then
        treeBtnWidget:SetVisible(not active)
    end
    local browseBtnWidget = uiRoot:FindById("browseViewBtn")
    if browseBtnWidget ~= nil then
        browseBtnWidget:SetVisible(not active)
    end
end

function CreateUI()
    ---@param children Widget[]
    ---@param gap? number
    ---@return Panel
    local function Row(children, gap)
        return UI.Panel {
            width = "100%",
            flexDirection = "row",
            alignItems = "center",
            gap = gap or 0,
            children = children,
        }
    end

    ---@return Panel
    local function Spacer()
        return UI.Panel { flexGrow = 1 }
    end

    ---@param text string
    ---@param size number
    ---@param color table
    ---@param extra? table
    ---@return Label
    local function Txt(text, size, color, extra)
        return PixelUI.Label(text, size, color, extra)
    end

    -- 手机刘海/圆角安全区：四角 UI 往里让出
    local sa = UI.GetSafeAreaInsets() or { left = 0, top = 0, right = 0, bottom = 0 }
    local saLeft, saTop = sa.left or 0, sa.top or 0
    local saRight, saBottom = sa.right or 0, sa.bottom or 0

    -- 手机紧凑尺寸：所有面板/字号按同一套参数收紧，保证 844x390 这类横屏手机放得下
    local compact = PixelUI.Compact == true
    local edge = compact and 16 or 24
    -- 左上角 HUD 单独收紧：面板与文字更小，菜品图标保持原尺寸，位置更贴角落
    local hudEdge = compact and 12 or 16
    local hudW = compact and 226 or 292
    local hudPad = compact and 7 or 10
    local hudGap = compact and 3 or 5
    local hudSmall = compact and 10 or 11
    local chipSize = compact and 26 or 34
    local chipIcon = compact and 20 or 28
    local chipGap = compact and 3 or 4
    local hudTitle = compact and 13 or 14
    local hudCoin = compact and 15 or 16
    local hudRevenue = compact and 16 or 18
    local chopW = compact and 250 or 360
    local chopPhoto = compact and 48 or 68
    local chopPad = compact and 10 or 12
    local chopGap = compact and 8 or 10

    -- ===== 剁猪脚进度：一节一个像素格 =====
    local _, chopTotal = Restaurant.GetChopProgress()
    local chopPipChildren = {}
    chopPips_ = {}
    for i = 1, math.max(3, chopTotal) do
        local pip = UI.Panel {
            flexGrow = 1,
            height = compact and 8 or 12,
            backgroundColor = P.panelDark,
            borderWidth = 2,
            borderColor = P.border,
        }
        chopPipChildren[i] = pip
        chopPips_[i] = pip
    end
    chopFilled_ = -1

    chopProgressLabel_ = Txt(string.format("0/%d 节", chopTotal), compact and 11 or 12, P.text)

    local chopPanel = UI.Panel {
        id = "chopPanel",
        position = "absolute",
        left = edge + saLeft,
        bottom = edge + saBottom,
        width = chopW,
        padding = chopPad,
        flexDirection = "column",
        gap = chopGap,
        backgroundColor = P.panel,
        borderWidth = 2,
        borderColor = P.border,
        boxShadow = PixelUI.BEVEL,
        opacity = 0,
        translateX = -16,
        children = {
            Row({
                UI.Panel {
                    width = chopPhoto,
                    height = chopPhoto,
                    backgroundImage = "image/ingredient_trotter_20261211111422.png",
                    backgroundFit = "cover",
                    backgroundColor = P.panelDark,
                    borderWidth = 2,
                    borderColor = P.border,
                    boxShadow = PixelUI.BEVEL_RECESS,
                },
                UI.Panel {
                    flexGrow = 1,
                    flexShrink = 1,
                    flexDirection = "column",
                    gap = 3,
                    children = {
                        Txt("卤猪脚", compact and 15 or 20, P.text),
                        Txt("猪前蹄，老卤浸透", compact and 10 or 12, P.dim),
                        Txt("上案板，一节节剁开", compact and 10 or 12, P.dim),
                    },
                },
            }, 12),
            Row({
                UI.Panel {
                    flexGrow = 1,
                    flexShrink = 1,
                    height = compact and 14 or 20,
                    padding = 3,
                    flexDirection = "row",
                    gap = 3,
                    backgroundColor = P.recess,
                    borderWidth = 2,
                    borderColor = P.border,
                    boxShadow = PixelUI.BEVEL_RECESS,
                    children = chopPipChildren,
                },
                chopProgressLabel_,
            }, 10),
        },
    }
    chopPanel_ = chopPanel
    chopPanel:SetVisible(false)
    chopPanelVisible_ = false
    chopLabelFilled_ = -1

    -- ===== 手打牛肉丸：捶打 → 挤丸 → 下温水 → 炒锅颠锅 =====
    local beefPipChildren = {}
    beefPips_ = {}
    for i = 1, BEEF_PIP_COUNT do
        local pip = UI.Panel {
            flexGrow = 1,
            height = compact and 8 or 12,
            backgroundColor = P.panelDark,
            borderWidth = 2,
            borderColor = P.border,
        }
        beefPipChildren[i] = pip
        beefPips_[i] = pip
    end
    beefFilled_ = -1

    beefStageLabel_ = Txt("手打牛肉丸", compact and 15 or 20, P.text)
    beefHintLabel_ = Txt("鲜牛肉，木棍反复捶打", compact and 10 or 12, P.dim)
    beefProgressLabel_ = Txt("0/10", compact and 11 or 12, P.text)

    local beefPanel = UI.Panel {
        id = "beefPanel",
        position = "absolute",
        left = edge + saLeft,
        bottom = edge + saBottom,
        width = chopW,
        padding = chopPad,
        flexDirection = "column",
        gap = chopGap,
        backgroundColor = P.panel,
        borderWidth = 2,
        borderColor = P.border,
        boxShadow = PixelUI.BEVEL,
        opacity = 0,
        translateX = -16,
        children = {
            Row({
                UI.Panel {
                    width = chopPhoto,
                    height = chopPhoto,
                    backgroundImage = BEEF_ICON,
                    backgroundFit = "cover",
                    backgroundColor = P.panelDark,
                    borderWidth = 2,
                    borderColor = P.border,
                    boxShadow = PixelUI.BEVEL_RECESS,
                },
                UI.Panel {
                    flexGrow = 1,
                    flexShrink = 1,
                    flexDirection = "column",
                    gap = 3,
                    children = {
                        beefStageLabel_,
                        beefHintLabel_,
                        Txt("温水定型，热锅颠锅出锅", compact and 10 or 12, P.dim),
                    },
                },
            }, 12),
            Row({
                UI.Panel {
                    flexGrow = 1,
                    flexShrink = 1,
                    height = compact and 14 or 20,
                    padding = 3,
                    flexDirection = "row",
                    gap = 3,
                    backgroundColor = P.recess,
                    borderWidth = 2,
                    borderColor = P.border,
                    boxShadow = PixelUI.BEVEL_RECESS,
                    children = beefPipChildren,
                },
                beefProgressLabel_,
            }, 10),
        },
    }
    beefPanel_ = beefPanel
    beefPanel:SetVisible(false)
    beefPanelVisible_ = false
    beefLabelFilled_ = -1
    beefLabelPhase_ = ""

    -- ===== 番茄炒鸡蛋：切番茄 → 下锅 → 颠锅 =====
    local tomatoPipChildren = {}
    tomatoPips_ = {}
    for i = 1, TOMATO_PIP_COUNT do
        local pip = UI.Panel {
            flexGrow = 1,
            height = compact and 8 or 12,
            backgroundColor = P.panelDark,
            borderWidth = 2,
            borderColor = P.border,
        }
        tomatoPipChildren[i] = pip
        tomatoPips_[i] = pip
    end
    tomatoFilled_ = -1

    tomatoStageLabel_ = Txt("番茄炒鸡蛋", compact and 15 or 20, P.text)
    tomatoHintLabel_ = Txt("先切番茄，再下锅颠炒", compact and 10 or 12, P.dim)
    tomatoProgressLabel_ = Txt("0/6", compact and 11 or 12, P.text)

    local tomatoPanel = UI.Panel {
        id = "tomatoPanel",
        position = "absolute",
        left = edge + saLeft,
        bottom = edge + saBottom,
        width = chopW,
        padding = chopPad,
        flexDirection = "column",
        gap = chopGap,
        backgroundColor = P.panel,
        borderWidth = 2,
        borderColor = P.border,
        boxShadow = PixelUI.BEVEL,
        opacity = 0,
        translateX = -16,
        children = {
            Row({
                UI.Panel {
                    width = chopPhoto,
                    height = chopPhoto,
                    backgroundImage = TOMATO_ICON,
                    backgroundFit = "cover",
                    backgroundColor = P.panelDark,
                    borderWidth = 2,
                    borderColor = P.border,
                    boxShadow = PixelUI.BEVEL_RECESS,
                },
                UI.Panel {
                    flexGrow = 1,
                    flexShrink = 1,
                    flexDirection = "column",
                    gap = 3,
                    children = {
                        tomatoStageLabel_,
                        tomatoHintLabel_,
                        Txt("番茄切块，热锅颠炒出锅", compact and 10 or 12, P.dim),
                    },
                },
            }, 12),
            Row({
                UI.Panel {
                    flexGrow = 1,
                    flexShrink = 1,
                    height = compact and 14 or 20,
                    padding = 3,
                    flexDirection = "row",
                    gap = 3,
                    backgroundColor = P.recess,
                    borderWidth = 2,
                    borderColor = P.border,
                    boxShadow = PixelUI.BEVEL_RECESS,
                    children = tomatoPipChildren,
                },
                tomatoProgressLabel_,
            }, 10),
        },
    }
    tomatoPanel_ = tomatoPanel
    tomatoPanel:SetVisible(false)
    tomatoPanelVisible_ = false
    tomatoLabelFilled_ = -1
    tomatoLabelPhase_ = ""

    -- ===== 左上角经营 HUD =====
    dayLabel_ = Txt("第 " .. tostring(dayNumber_) .. " 天", hudTitle, P.text)
    dayTimerLabel_ = Txt("01:00", hudTitle, P.amber)
    coinLabel_ = Txt("¥" .. tostring(coins_), hudCoin, P.amber)
    dayRevenueLabel_ = Txt("¥" .. tostring(todayRevenue_), hudRevenue, P.amber)
    dayTargetLabel_ = Txt("/ ¥" .. tostring(DailyTarget(dayNumber_)), compact and 9 or 10, P.dim)

    -- 分段进度条：12 个像素格
    local daySegChildren = {}
    dayProgressSegs_ = {}
    for i = 1, 12 do
        local seg = UI.Panel {
            flexGrow = 1,
            height = "100%",
            backgroundColor = { 60, 68, 84, 255 },
        }
        daySegChildren[i] = seg
        dayProgressSegs_[i] = seg
    end
    local dayBar = UI.Panel {
        width = "100%",
        height = compact and 12 or 14,
        flexDirection = "row",
        gap = 2,
        padding = compact and 2 or 3,
        backgroundColor = P.recess,
        borderWidth = 2,
        borderColor = P.border,
        boxShadow = PixelUI.BEVEL_RECESS,
        children = daySegChildren,
    }

    local dishChipChildren = {}
    dishChips_ = {}
    for i = 1, MAX_DISH_CHIPS do
        local photo = UI.Panel {
            width = chipIcon,
            height = chipIcon,
            backgroundFit = "cover",
        }
        local count = UI.Label {
            text = "",
            fontSize = compact and 8 or 9,
            fontColor = P.text,
            backgroundColor = P.border,
            paddingHorizontal = 2,
            position = "absolute",
            right = 0,
            bottom = 0,
        }
        local chip = UI.Panel {
            width = chipSize,
            height = chipSize,
            backgroundColor = P.panelDark,
            borderWidth = 2,
            borderColor = P.border,
            boxShadow = PixelUI.BEVEL_RECESS,
            justifyContent = "center",
            alignItems = "center",
            children = { photo, count },
        }
        chip:SetVisible(false)
        dishChipChildren[i] = chip
        dishChips_[i] = { root = chip, photo = photo, count = count }
    end
    -- 菜多时自动换行，避免 8 道菜挤在同一行超出面板
    local chipRow = UI.Panel {
        id = "dishChipRow",
        width = "100%",
        flexDirection = "row",
        flexWrap = "wrap",
        alignItems = "center",
        gap = chipGap,
        children = dishChipChildren,
    }

    local dayHud = UI.Panel {
        id = "dayHud",
        position = "absolute",
        left = hudEdge + saLeft,
        top = hudEdge + saTop,
        width = hudW,
        padding = hudPad,
        flexDirection = "column",
        gap = hudGap,
        backgroundColor = { 29, 34, 44, 205 },
        borderWidth = 2,
        borderColor = P.border,
        boxShadow = PixelUI.BEVEL,
        children = {
            Row({ dayLabel_, Spacer(), dayTimerLabel_ }),
            PixelUI.Divider(),
            Row({ Txt("金币", hudSmall, P.dim), Spacer(), coinLabel_ }),
            Row({ Txt("今日收入", hudSmall, P.dim), Spacer(), dayRevenueLabel_, dayTargetLabel_ }, 5),
            dayBar,
            Row({
                Txt("现有菜量", hudSmall, P.dim),
                UI.Panel { flexGrow = 1, height = 2, backgroundColor = P.border },
            }, 8),
            chipRow,
        },
    }

    -- ===== 居中出餐单（售卖弹窗） =====
    local viewW, viewH = UI.GetViewportSize()

    local sellNoDishLabel = Txt("台面上还没有菜", 12, P.dim)
    sellNoDishLabel_ = sellNoDishLabel

    -- 台面上的菜：8 个餐槽各一张像素卡，菜品图用写实照片
    for i = 1, SELL_SLOT_COUNT do
        local image = UI.Panel {
            width = compact and 32 or "100%",
            height = compact and 32 or 78,
            backgroundFit = "cover",
            backgroundColor = P.recess,
            borderWidth = 2,
            borderColor = P.border,
        }
        local nameLabel = UI.Label {
            id = "sellDishName" .. i,
            text = "",
            fontSize = compact and 10 or 13,
            fontColor = P.text,
            textAlign = compact and "left" or "center",
            whiteSpace = "normal",
            width = (not compact) and "100%" or nil,
            flexShrink = 1,
        }
        local priceProps = {
            text = "",
            fontSize = compact and 9 or 12,
            fontColor = P.amber,
        }
        if not compact then
            priceProps.position = "absolute"
            priceProps.left = 6
            priceProps.bottom = 4
        end
        local priceLabel = UI.Label(priceProps)
        local badge = UI.Label {
            text = "点",
            fontSize = compact and 9 or 10,
            fontColor = P.ink,
            backgroundColor = P.amber,
            paddingHorizontal = 3,
            position = "absolute",
            top = 4,
            right = 4,
        }
        local dim = UI.Panel {
            position = "absolute",
            width = "100%",
            height = "100%",
            backgroundColor = { 0, 0, 0, 150 },
            pointerEvents = "none",
        }
        local platedLabelProps = {
            text = "已装盘",
            fontSize = compact and 9 or 12,
            fontColor = P.ink,
            backgroundColor = P.amber,
            paddingHorizontal = compact and 3 or 8,
            paddingVertical = compact and 1 or 2,
        }
        if compact then
            platedLabelProps.text = "已装"
            platedLabelProps.position = "absolute"
            platedLabelProps.right = 2
            platedLabelProps.bottom = 2
        end
        local platedMark = UI.Panel {
            position = "absolute",
            width = "100%",
            height = "100%",
            justifyContent = "center",
            alignItems = "center",
            children = { UI.Label(platedLabelProps) },
        }
        ---@type Widget[]
        local cardChildren
        if compact then
            -- 手机紧凑卡：左边小图，右边菜名 + 价格两行
            cardChildren = {
                image,
                UI.Panel {
                    flexGrow = 1,
                    flexShrink = 1,
                    flexDirection = "column",
                    gap = 1,
                    children = { nameLabel, priceLabel },
                },
                badge,
                dim,
                platedMark,
            }
        else
            cardChildren = { image, nameLabel, badge, priceLabel, dim, platedMark }
        end
        local card = UI.Panel {
            id = "sellDish" .. i,
            flexGrow = 1,
            flexBasis = 0,
            flexShrink = 1,
            maxWidth = compact and 112 or 152,
            height = compact and 56 or 150,
            flexDirection = compact and "row" or "column",
            alignItems = "center",
            justifyContent = "center",
            gap = compact and 4 or 6,
            paddingVertical = compact and 4 or 6,
            paddingHorizontal = compact and 4 or 6,
            backgroundColor = P.panelDark,
            borderWidth = 2,
            borderColor = P.border,
            onClick = function()
                local name = sellSlotNames_[i]
                if name == nil then
                    return
                end
                -- 已装盘：再点一次取下，方便纠正上错的菜
                for idx, plated in ipairs(sellPlated_) do
                    if plated.name == name then
                        table.remove(sellPlated_, idx)
                        RefreshSellPanel()
                        return
                    end
                end
                if (sellSlotPortions_[i] or 0) <= 0 then
                    ShowSellHint("这道菜已经卖完了，先补菜")
                    return
                end
                if #sellPlated_ >= SELL_ORDER_COUNT then
                    ShowSellHint("托盘已放满，点已装的菜可以取下")
                    return
                end
                sellPlated_[#sellPlated_ + 1] = { name = name, image = sellSlotImages_[i] or "" }
                RefreshSellPanel()
            end,
            children = cardChildren,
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
            gap = compact and 4 or 8,
            children = rowCards,
        }
    end
    local sellDishGrid = UI.Panel {
        width = "100%",
        flexDirection = "column",
        gap = compact and 4 or 8,
        children = sellDishRows,
    }

    -- 顾客餐托盘：直接用游戏里的 3D 托盘顶视图，菜图叠进托盘格位
    local TRAY_ASPECT = 1.5
    local trayW = compact and 240 or 340
    local trayH = math.floor(trayW / TRAY_ASPECT + 0.5)
    local slotSize = math.floor(trayW * 0.25 + 0.5)
    ---@type number[]
    local slotXs = { 0.2218, 0.5, 0.7782 }
    local dishY = 0.2789 * trayH
    local riceY = 0.7211 * trayH

    ---@type Panel[]
    local trayChildren = {}
    for i = 1, SELL_ORDER_COUNT do
        local empty = UI.Panel { width = "100%", height = "100%" }
        local filled = UI.Panel {
            width = slotSize,
            height = slotSize,
            borderRadius = math.floor(slotSize * 0.5),
            backgroundFit = "cover",
            borderWidth = 2,
            borderColor = P.amber,
        }
        filled:SetVisible(false)
        local node = UI.Panel {
            position = "absolute",
            width = slotSize,
            height = slotSize,
            left = math.floor(trayW * slotXs[i] - slotSize * 0.5 + 0.5),
            top = math.floor(dishY - slotSize * 0.5 + 0.5),
            children = { empty, filled },
        }
        sellPlateSlots_[i] = { empty = empty, filled = filled, image = filled }
        trayChildren[#trayChildren + 1] = node
    end

    -- 米饭：少量一碗居中；多加两碗并排，各占一个位置，不缩小不叠放
    local bowlOne = math.floor(trayW * 0.30 + 0.5)
    local bowlTwo = math.floor(trayW * 0.23 + 0.5)
    local bowlGap = compact and 6 or 9
    local riceSize = math.floor(trayW * 0.27 + 0.5)
    local riceBoxW = math.floor(trayW * 0.52 + 0.5)
    local riceBoxH = math.floor(trayW * 0.32 + 0.5)

    ---@type Panel[]
    local riceSauces = {}
    ---@param size number
    ---@return Panel
    local function MakeRiceBowl(size)
        local sauce = UI.Panel {
            position = "absolute",
            width = math.floor(size * 0.66 + 0.5),
            height = math.floor(size * 0.66 + 0.5),
            backgroundImage = "image/braise_sauce.png",
            backgroundFit = "contain",
        }
        sauce:SetVisible(false)
        riceSauces[#riceSauces + 1] = sauce
        return UI.Panel {
            width = size,
            height = size,
            backgroundImage = UI_RICE_SCOOP,
            backgroundFit = "contain",
            justifyContent = "center",
            alignItems = "center",
            children = { sauce },
        }
    end
    local bowlSmall = MakeRiceBowl(bowlOne)
    local bowlLargeA = MakeRiceBowl(bowlTwo)
    local bowlLargeB = MakeRiceBowl(bowlTwo)
    local riceSlotSmall = bowlSmall
    local riceSlotLarge = UI.Panel {
        flexDirection = "row",
        justifyContent = "center",
        alignItems = "center",
        gap = bowlGap,
        children = { bowlLargeA, bowlLargeB },
    }
    riceSlotSmall:SetVisible(false)
    riceSlotLarge:SetVisible(false)
    sellRiceSauces_ = riceSauces

    local riceLeft = math.floor(trayW * 0.5 - riceSize * 0.5 + 0.5)
    local riceTop = math.floor(riceY - riceSize * 0.5 + 0.5)
    local riceEmpty = UI.Panel {
        position = "absolute",
        width = riceSize,
        height = riceSize,
        left = riceLeft,
        top = riceTop,
    }
    local riceBoxLeft = math.floor(trayW * 0.5 - riceBoxW * 0.5 + 0.5)
    local riceBoxTop = math.floor(riceY - riceBoxH * 0.5 + 0.5)
    local riceFilled = UI.Panel {
        position = "absolute",
        width = riceBoxW,
        height = riceBoxH,
        left = riceBoxLeft,
        top = riceBoxTop,
        justifyContent = "center",
        alignItems = "center",
        children = { riceSlotSmall, riceSlotLarge },
    }
    riceFilled:SetVisible(false)
    sellRiceSlotEmpty_ = riceEmpty
    sellRiceSlotFilled_ = riceFilled
    sellRiceSlotSmall_ = riceSlotSmall
    sellRiceSlotLarge_ = riceSlotLarge
    trayChildren[#trayChildren + 1] = riceEmpty
    trayChildren[#trayChildren + 1] = riceFilled

    local sellTray = UI.Panel {
        width = trayW,
        height = trayH,
        alignSelf = "center",
        backgroundImage = "image/ui_serve_tray.png",
        backgroundFit = "fill",
        children = trayChildren,
    }

    local sellRiceTag = Txt("米饭：未选", compact and 12 or 13, P.text)
    sellRiceTag_ = sellRiceTag

    local sellRiceLessBtn = PixelUI.Button {
        text = "少量",
        width = compact and 76 or 92,
        height = compact and 32 or 44,
        fontSize = compact and 12 or 13,
        primary = false,
        onClick = function()
            sellRice_ = "less"
            RefreshSellPanel()
        end,
    }
    sellRiceLessBtn_ = sellRiceLessBtn
    local sellRiceMoreBtn = PixelUI.Button {
        text = "多加",
        width = compact and 76 or 92,
        height = compact and 32 or 44,
        fontSize = compact and 12 or 13,
        primary = false,
        onClick = function()
            sellRice_ = "more"
            RefreshSellPanel()
        end,
    }
    sellRiceMoreBtn_ = sellRiceMoreBtn

    sellSauceBtn_ = PixelUI.Button {
        text = "淋上卤汁",
        width = "100%",
        height = compact and 30 or 38,
        fontSize = compact and 12 or 14,
        primary = false,
        onClick = function()
            if not sellSauceWanted_ or sellRice_ == nil then
                return
            end
            sellSauce_ = not sellSauce_
            RefreshSellPanel()
        end,
    }
    sellSauceBtn_:SetVisible(false)

    local serveButton = PixelUI.Button {
        id = "serveBtn",
        text = "收银",
        fontSize = compact and 14 or 16,
        width = compact and 132 or 170,
        height = compact and 36 or 48,
        primary = true,
        onClick = function()
            ServeOrder()
        end,
    }
    sellServeButton_ = serveButton

    sellTotalLabel_ = Txt("¥0", compact and 18 or 22, P.amber)

    sellCustomerLine_ = UI.Label {
        text = CUSTOMER_LINE,
        fontSize = compact and 12 or 14,
        fontColor = P.text,
        whiteSpace = "normal",
        lineHeight = 1.4,
        flexGrow = 1,
        flexShrink = 1,
    }
    local customerRow = UI.Panel {
        width = "100%",
        flexDirection = "row",
        alignItems = "center",
        gap = compact and 8 or 12,
        padding = compact and 4 or 10,
        backgroundColor = P.panelDark,
        borderWidth = 2,
        borderColor = P.border,
        children = {
            UI.Panel {
                width = compact and 30 or 64,
                height = compact and 30 or 64,
                backgroundColor = P.panelDark,
                borderWidth = 2,
                borderColor = P.border,
                boxShadow = PixelUI.BEVEL_RECESS,
                justifyContent = "center",
                alignItems = "center",
                children = {
                    UI.Panel {
                        width = compact and 24 or 52,
                        height = compact and 24 or 52,
                        backgroundImage = "image/px_customer_72.png",
                        backgroundFit = "contain",
                    },
                },
            },
            sellCustomerLine_,
        },
    }

    local sellBody = UI.Panel {
        width = "100%",
        flexGrow = 1,
        flexDirection = "row",
        gap = compact and 8 or 14,
        children = {
            UI.Panel {
                flexGrow = 3,
                flexBasis = 0,
                flexDirection = "column",
                gap = compact and 6 or 8,
                children = {
                    Txt("台面上的菜", compact and 12 or 13, P.dim),
                    sellNoDishLabel,
                    UI.Panel { flexGrow = 1 },
                    sellDishGrid,
                    UI.Panel { flexGrow = 1 },
                },
            },
            UI.Panel {
                width = 2,
                alignSelf = "stretch",
                backgroundColor = P.border,
            },
            UI.Panel {
                flexGrow = 2,
                flexBasis = 0,
                flexDirection = "column",
                gap = compact and 6 or 10,
                children = {
                    Txt("顾客的餐托盘", compact and 12 or 13, P.dim),
                    sellTray,
                    UI.Panel { flexGrow = 1 },
                    sellSauceBtn_,
                    Row({ sellRiceTag, Spacer(), sellRiceLessBtn, sellRiceMoreBtn }, compact and 6 or 10),
                },
            },
        },
    }

    local sellPanel = UI.Panel {
        id = "sellPanel",
        position = "absolute",
        left = 0,
        right = 0,
        top = 0,
        bottom = 0,
        justifyContent = "center",
        alignItems = "center",
        backgroundColor = P.overlay,
        pointerEvents = "box-none",
        children = {
            UI.Panel {
                width = compact and math.min(828, viewW - 16) or math.min(1140, viewW - 48),
                maxHeight = viewH - (compact and 16 or 48),
                flexDirection = "column",
                padding = compact and 8 or 18,
                gap = compact and 6 or 10,
                backgroundColor = P.panel,
                borderWidth = 2,
                borderColor = P.border,
                boxShadow = PixelUI.BEVEL,
                children = {
                    Row({
                        Txt("出餐单", compact and 22 or 26, P.text),
                        UI.Panel {
                            width = compact and 30 or 40,
                            height = compact and 30 or 40,
                            borderWidth = 2,
                            borderColor = P.amber,
                            backgroundColor = P.panelDark,
                            justifyContent = "center",
                            alignItems = "center",
                            children = { Txt("卤", compact and 14 or 18, P.amber) },
                        },
                        Spacer(),
                        PixelUI.Button {
                            text = "X",
                            width = compact and 36 or 44,
                            height = compact and 36 or 44,
                            fontSize = compact and 14 or 16,
                            primary = false,
                            onClick = function()
                                CloseSellPanel()
                            end,
                        },
                    }, 12),
                    PixelUI.Divider(),
                    customerRow,
                    PixelUI.Divider(),
                    sellBody,
                    PixelUI.Divider(),
                    Row({
                        Txt("合计", compact and 12 or 13, P.dim),
                        sellTotalLabel_,
                        Spacer(),
                        PixelUI.Button {
                            text = "收起",
                            width = compact and 100 or 132,
                            height = compact and 36 or 48,
                            fontSize = compact and 13 or 16,
                            primary = false,
                            onClick = function()
                                CloseSellPanel()
                            end,
                        },
                        serveButton,
                    }, 12),
                },
            },
        },
    }
    sellPanel_ = sellPanel
    sellPanel:SetVisible(false)

    -- 校验提示条：屏幕顶部居中浮层，不参与布局也不拦截点击
    sellHintLabel_ = UI.Label {
        id = "sellHint",
        text = "",
        fontSize = compact and 13 or 15,
        fontColor = P.text,
        backgroundColor = { 196, 44, 58, 240 },
        paddingHorizontal = compact and 12 or 16,
        paddingVertical = compact and 7 or 9,
        borderWidth = 2,
        borderColor = P.border,
        boxShadow = PixelUI.BEVEL,
    }
    local sellHintBar = UI.Panel {
        position = "absolute",
        left = 0,
        right = 0,
        -- 压在顶部一排顾客头像下方，避免盖住耐心环
        top = compact and 108 or 138,
        alignItems = "center",
        pointerEvents = "none",
        children = { sellHintLabel_ },
    }
    sellHintBar:SetVisible(false)
    sellHintBar_ = sellHintBar

    -- 顶部中央：队列里每位顾客一组头像 + 外圈耐心进度，并排显示
    waitHud_ = WaitHUD.Build(compact, (compact and 10 or 16) + saTop, Customer.GetQueueSize())

    local uiRoot = UI.Panel {
        id = "sceneUI",
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        children = {
            dayHud,
            waitHud_.root,
            -- 右上角：随时打开老板账本
            PixelUI.Button {
                id = "openLedgerBtn",
                text = "账本",
                fontSize = compact and 12 or 14,
                width = compact and 58 or 76,
                height = compact and 30 or 36,
                primary = false,
                position = "absolute",
                right = (compact and 12 or 16) + saRight,
                top = (compact and 12 or 16) + saTop,
                onClick = function()
                    HomePage.OpenLedger("ingredient")
                end,
            },
            chopPanel,
            beefPanel,
            tomatoPanel,
            sellPanel,
            sellHintBar,
            -- 右下角圆形 Q 版主操作按钮（靠近锅/灶台/前台时显示：炒菜 / 上柜 / 售卖）
            (function()
                local btn, label = MakeRoundButton {
                    id = "cookActionBtn",
                    size = compact and 92 or 112,
                    from = { 255, 190, 66, 255 },
                    to = { 232, 128, 28, 255 },
                    border = { 96, 46, 10, 255 },
                    text = "炒菜",
                    fontSize = compact and 17 or 21,
                    onClick = function()
                        if mainActionHandler_ ~= nil then
                            mainActionHandler_()
                        end
                    end,
                }
                btn:SetVisible(false)
                btn:SetStyle({ position = "absolute", right = edge + saRight, bottom = edge + saBottom })
                cookButtonWidget_ = btn
                mainLabel_ = label
                mainLabelText_ = "炒菜"
                mainActionHandler_ = function()
                    if mainActionMode_ == "place" then
                        local index = Tray.FindSlotNear(cameraNode_.position)
                        if index ~= nil and Tray.Place(index) then
                            print(string.format("[清馨] 快餐盘放入第 %d 个餐槽", index))
                        end
                    elseif mainActionMode_ == "sell" then
                        OpenSellPanel()
                    elseif mainActionMode_ == "cook" then
                        if dishListOpen_ then
                            CloseDishList()
                        else
                            OpenDishList()
                        end
                    elseif mainActionMode_ == "hook" then
                        if not Tray.IsBusy() then
                            Restaurant.HookTrotter()
                        end
                    end
                end
                return btn
            end)(),
            -- 操作流程中的圆形 Q 版动作按钮（捶打 / 挤丸子 / 剁一节 / 切番茄 / 颠锅）
            (function()
                local btn, label = MakeRoundButton {
                    id = "actionBtn",
                    size = compact and 82 or 98,
                    from = { 255, 150, 86, 255 },
                    to = { 217, 78, 42, 255 },
                    border = { 92, 30, 16, 255 },
                    text = "",
                    fontSize = compact and 15 or 18,
                    onClick = function()
                        if actionButtonHandler_ ~= nil then
                            actionButtonHandler_()
                        end
                    end,
                }
                btn:SetVisible(false)
                btn:SetStyle({
                    position = "absolute",
                    right = (compact and 24 or 34) + saRight,
                    bottom = (compact and 120 or 140) + saBottom,
                })
                actionButtonWidget_ = btn
                actionLabel_ = label
                actionButtonHandler_ = function()
                    if focusMode_ == "chop" then
                        Restaurant.ChopTrotter()
                    elseif focusMode_ == "beef" then
                        local phase = Restaurant.GetBeefProgress()
                        if phase == "beat" then
                            Restaurant.BeatBeef()
                        elseif phase == "squeeze" then
                            Restaurant.SqueezeBeefBall()
                        elseif phase == "scoop" then
                            Restaurant.ScoopBeefBalls()
                        elseif phase == "toss" then
                            Restaurant.TossBeefBalls()
                        end
                    elseif focusMode_ == "tomato" then
                        local phase = Restaurant.GetTomatoEggProgress()
                        if phase == "cut" then
                            Restaurant.CutTomato()
                        elseif phase == "toss" then
                            Restaurant.TossTomatoEgg()
                        end
                    end
                end
                return btn
            end)(),
            -- 聚焦操作时的圆形「回去 / 装盘离开」按钮
            (function()
                local btn, label = MakeRoundButton {
                    size = compact and 64 or 74,
                    from = { 78, 92, 118, 255 },
                    to = { 40, 48, 64, 255 },
                    border = { 14, 18, 26, 255 },
                    text = "回去",
                    fontSize = compact and 12 or 14,
                    strokeColor = { 20, 24, 32, 255 },
                    onClick = function()
                        ExitFocusCamera()
                    end,
                }
                btn:SetVisible(false)
                btn:SetStyle({
                    position = "absolute",
                    right = (compact and 34 or 46) + saRight,
                    bottom = (compact and 204 or 244) + saBottom,
                })
                leaveButton_ = btn
                leaveButtonWidget_ = btn
                leaveLabel_ = label
                return btn
            end)(),
        },
    }

    UI.SetRoot(uiRoot)
    BuildDishListUI(uiRoot)

    -- 像素风首页 + 老板账本：开局盖在 3D 场景之上，点「开始营业」后进入店内
    HomePage.Build(uiRoot, {
        getCoins = function()
            return coins_
        end,
        addCoins = function(delta)
            coins_ = math.max(0, coins_ + delta)
            RefreshDayHUD()
            return coins_
        end,
        getDay = function()
            return dayNumber_
        end,
        getDayTarget = function(day)
            return DailyTarget(day)
        end,
        onStartBusiness = function()
            print("[清馨] 点击开始营业")
        end,
        onDecorChange = function(key, owned)
            if key == "floor2" then
                Restaurant.SetSecondFloor(owned > 0)
                print(string.format("[清馨] 二层加建：%s", owned > 0 and "已启用" or "已隐藏"))
            end
        end,
        onTreeChange = function(key, stock)
            TreeGarden.Refresh()
            print(string.format("[清馨] 树苗库存更新：%s × %d", tostring(key), stock))
        end,
        onHomeView = function(active)
            if active then
                EnterHomeView()
            else
                ExitHomeView()
            end
            -- 俯视首页只留店铺实景：把游戏内 HUD 收起来
            SyncHomeViewUI(active)
        end,
        onBlockChange = function(blocked)
            if PlatformUtils.NeedsVirtualJoystick() then
                VirtualControls.SetVisible(not blocked)
            end
        end,
    })

    -- 店门口种树：右上角入口 + 底部摆位面板
    TreeGarden.Build(uiRoot, scene_, cameraNode_, function(active)
        local PlantView = require("Game.PlantView")
        -- 种树模式打开时，先收起其他操作弹窗/列表，并切到店门口广场俯视
        if active then
            CloseDishList()
            if sellPanelOpen_ then
                CloseSellPanel()
            end
            PlantView.Enter(cameraNode_, scene_, yaw_, pitch_)
            lastPos_ = cameraNode_.position
        else
            local savedPos, savedYaw, savedPitch = PlantView.Exit(cameraNode_)
            if savedPos ~= nil then
                yaw_ = savedYaw
                pitch_ = savedPitch
                lastPos_ = savedPos
            end
        end
        -- 种树时触屏摇杆/视角区禁用，避免拖拽树时镜头跟着转
        if PlatformUtils.NeedsVirtualJoystick() then
            VirtualControls.SetEnabled(not active)
            VirtualControls.SetVisible(not active and not HomePage.IsBlocking())
            if active then
                touchMoveX_ = 0.0
                touchMoveY_ = 0.0
            end
        end
    end)
    -- 店铺自由俯视浏览：右上角「俯视」按钮 + 俯视轨道相机
    local BrowseView = require("Game.BrowseView")
    BrowseView.Build(uiRoot, function(active)
        if active then
            -- 进入俯视：先收起其他操作弹窗 / 列表 / 聚焦镜头 / 种树模式
            CloseDishList()
            if sellPanelOpen_ then
                CloseSellPanel()
            end
            if focusMode_ ~= nil then
                ExitFocusCamera()
            end
            local TreeGarden = require("Game.TreeGarden")
            if TreeGarden.IsActive() then
                TreeGarden.Exit()
            end
            Restaurant.SetRoofHidden(true)
            BrowseView.AttachCamera(cameraNode_, yaw_, pitch_)
            SyncHomeViewUI(true)
            if cookButtonWidget_ ~= nil then
                cookButtonWidget_:SetVisible(false)
                cookButtonShown_ = false
            end
            if actionButtonWidget_ ~= nil then
                actionButtonWidget_:SetVisible(false)
                actionButtonShown_ = false
            end
            if leaveButton_ ~= nil then
                leaveButton_:SetVisible(false)
                leaveButtonShown_ = false
            end
            -- 收起可能还留在屏幕上的烹饪 / 出餐面板；退出俯视后由 Update 循环按状态恢复
            if chopPanel_ ~= nil then
                chopPanel_:SetVisible(false)
                chopPanelVisible_ = false
            end
            if beefPanel_ ~= nil then
                beefPanel_:SetVisible(false)
                beefPanelVisible_ = false
            end
            if tomatoPanel_ ~= nil then
                tomatoPanel_:SetVisible(false)
                tomatoPanelVisible_ = false
            end
            if sellPanel_ ~= nil then
                sellPanel_:SetVisible(false)
            end
            if sellHintBar_ ~= nil then
                sellHintBar_:SetVisible(false)
            end
        else
            Restaurant.SetRoofHidden(false)
            local savedPos, savedYaw, savedPitch = BrowseView.DetachCamera(cameraNode_)
            if savedPos ~= nil then
                yaw_ = savedYaw
                pitch_ = savedPitch
                lastPos_ = savedPos
            end
            SyncHomeViewUI(HomePage.IsHomeVisible())
        end
        if PlatformUtils.NeedsVirtualJoystick() then
            VirtualControls.SetEnabled(not active)
            VirtualControls.SetVisible(not active and not HomePage.IsBlocking())
            if active then
                touchMoveX_ = 0.0
                touchMoveY_ = 0.0
            end
        end
    end)
    -- 记录 uiRoot 供种树模式切换 HUD 显隐
    sceneUiRoot_ = uiRoot
    -- HomePage.Build 早于 TreeGarden.Build，开局同步一次首页/账本对场景 UI 的显隐
    SyncHomeViewUI(HomePage.IsHomeVisible())
end

-- ===== 售卖/出餐 =====

--- 刷新出餐单：台面上的菜、顾客餐盘、米饭选择
RefreshSellPanel = function()
    if sellPanel_ == nil then
        return
    end
    ---@type table<integer, { index: integer, name: string, image: string, portions: integer }>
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
                sellSlotPortions_[i] = 0
                ref.name:SetText("空位")
                ref.name:SetStyle({ fontColor = P.dim })
                ref.image:SetStyle({
                    backgroundImage = nil,
                    backgroundColor = P.recess,
                    imageTint = nil,
                    backgroundImageOpacity = 1,
                })
                ref.card:SetStyle({
                    backgroundColor = P.panelDark,
                    borderColor = P.border,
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
                local portions = dish.portions or 0
                sellSlotPortions_[i] = portions
                local wanted = CUSTOMER_WANTS[dish.name] == true
                local plated = platedNames[dish.name] == true
                ref.name:SetText(dish.name)
                ref.price:SetVisible(true)
                ref.price:SetText(string.format("¥%d · %d份", DishPrice(dish.name), portions))
                ref.platedMark:SetVisible(plated)
                if wanted then
                    -- 顾客要的：菜图原色，卡片提亮 + 金边，右上角「点」标
                    ref.image:SetStyle({
                        backgroundImage = dish.image,
                        backgroundColor = nil,
                        imageTint = nil,
                        backgroundImageOpacity = 1,
                    })
                    ref.name:SetStyle({ fontColor = P.text })
                    ref.card:SetStyle({
                        backgroundColor = P.panelDark,
                        borderColor = P.amber,
                        borderWidth = 2,
                    })
                    ref.badge:SetVisible(not plated and portions > 0)
                    ref.dim:SetVisible(portions <= 0)
                else
                    -- 顾客不要的：菜图抽掉暖色压成灰调，卡片整体压暗，名字变浅
                    ref.image:SetStyle({
                        backgroundImage = dish.image,
                        backgroundColor = nil,
                        imageTint = { 120, 120, 116, 255 },
                        backgroundImageOpacity = 0.42,
                    })
                    ref.name:SetStyle({ fontColor = P.dim })
                    ref.card:SetStyle({
                        backgroundColor = P.panelDark,
                        borderColor = P.border,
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
            backgroundColor = (sellRice_ == "less") and P.panelHi or P.btnDark,
            borderColor = (sellRice_ == "less") and P.amber or P.border,
            borderWidth = 2,
        })
    end
    if sellRiceMoreBtn_ ~= nil then
        sellRiceMoreBtn_:SetStyle({
            backgroundColor = (sellRice_ == "more") and P.panelHi or P.btnDark,
            borderColor = (sellRice_ == "more") and P.amber or P.border,
            borderWidth = 2,
        })
    end
    -- 顾客要卤汁时的对白、淋汁按钮与饭上效果
    if sellCustomerLine_ ~= nil then
        local line = CUSTOMER_LINE
        if sellSauceWanted_ then
            line = line .. "饭上再淋点卤汁！"
        end
        sellCustomerLine_:SetText(line)
    end
    if sellSauceBtn_ ~= nil then
        sellSauceBtn_:SetVisible(sellSauceWanted_)
        sellSauceBtn_:SetText(sellSauce_ and "已淋卤汁" or "淋上卤汁")
        sellSauceBtn_:SetStyle({
            backgroundColor = sellSauce_ and P.amberLo or P.btnDark,
            borderColor = sellSauce_ and P.amber or P.border,
        })
    end
    for _, sauce in ipairs(sellRiceSauces_) do
        sauce:SetVisible(sellSauce_ and sellRice_ ~= nil)
    end
    -- 菜和米饭配齐、且收银台前有顾客时才允许收银
    RefreshServeButton()
end

OpenSellPanel = function()
    if sellPanel_ == nil then
        return
    end
    CloseDishList()
    sellHintTimer_ = 0.0
    if sellHintBar_ ~= nil then
        sellHintBar_:SetVisible(false)
    end
    sellPlated_ = {}
    sellRice_ = nil
    sellSauceWanted_ = math.random() < 0.45
    sellSauce_ = false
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
    sellHintTimer_ = 0.0
    if sellHintBar_ ~= nil then
        sellHintBar_:SetVisible(false)
    end
    if sellPanel_ ~= nil then
        sellPanel_:SetVisible(false)
    end
    if PlatformUtils.NeedsVirtualJoystick() then
        VirtualControls.SetVisible(true)
    end
end

--- 收银：把配好的一单交给顾客，计入今日收入，顾客随后离店
ServeOrder = function()
    if not Restaurant.HasOrderingCustomer() then
        ShowSellHint("收银台前还没有顾客")
        return
    end
    -- 菜没上齐：先提示还差几道
    if #sellPlated_ < SELL_ORDER_COUNT then
        ShowSellHint(string.format("菜还没上齐，还差 %d 道", SELL_ORDER_COUNT - #sellPlated_))
        return
    end
    -- 上错菜/上重：按订单逐道核销，多出来的就是错的
    local need = {}
    for _, name in ipairs(CUSTOMER_ORDER) do
        need[name] = (need[name] or 0) + 1
    end
    local wrongNames = {}
    for _, plated in ipairs(sellPlated_) do
        if (need[plated.name] or 0) > 0 then
            need[plated.name] = need[plated.name] - 1
        else
            wrongNames[#wrongNames + 1] = plated.name
        end
    end
    if #wrongNames > 0 then
        ShowSellHint("上错菜了：" .. table.concat(wrongNames, "、") .. " 不是这单点的")
        return
    end
    if sellRice_ == nil then
        ShowSellHint("还没给顾客盛米饭")
        return
    end
    if sellSauceWanted_ and not sellSauce_ then
        ShowSellHint("顾客要饭上淋卤汁，还差这一勺")
        return
    end
    -- 份数校验：这一单里的每道菜都还要有 1 份可打
    for _, name in ipairs(CUSTOMER_ORDER) do
        if not Tray.HasDishPortion(name) then
            ShowSellHint(name .. " 已经卖完了，先补菜")
            return
        end
    end
    local total = OrderTotal()
    todayRevenue_ = todayRevenue_ + total
    coins_ = coins_ + total
    RefreshDayHUD()
    print(string.format("[清馨] 收银 ¥%d，今日收入 ¥%d / ¥%d，金币 ¥%d",
        total, todayRevenue_, DailyTarget(dayNumber_), coins_))
    -- 卖出一份餐：订单里的每道菜各扣 1 份
    for _, name in ipairs(CUSTOMER_ORDER) do
        Tray.TakeDishPortion(name)
    end
    Restaurant.ServeCustomer(CUSTOMER_ORDER, sellSauce_)
    sellPlated_ = {}
    sellRice_ = nil
    sellSauce_ = false
    sellSauceWanted_ = false
    RefreshSellPanel()
    CloseSellPanel()
end

--- 靠近前台时显示售卖按钮；离开时收起出餐单
---@param dt number
function UpdateSellUI(dt)
    if sellHintTimer_ > 0.0 then
        sellHintTimer_ = sellHintTimer_ - dt
        if sellHintTimer_ <= 0.0 and sellHintBar_ ~= nil then
            sellHintBar_:SetVisible(false)
        end
    end
    -- 能不能卖：在台前、没聚焦、没端盘；出餐单打开时按钮要收起
    local canSell = Restaurant.IsNearCounter(cameraNode_.position) and focusMode_ == nil
        and not Tray.IsCarried() and not Tray.IsPlacing()
    if not canSell and sellPanelOpen_ then
        CloseSellPanel()
    end
    if sellPanelOpen_ then
        RefreshServeButton()
    end
end

--- 刷新顶部所有排队顾客的头像与耐心环
function UpdateWaitHUD()
    if waitHud_ == nil then
        return
    end
    WaitHUD.Refresh(waitHud_, Customer.GetWaitInfos())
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

    -- 肉落到菜板后自动靠近并锁定镜头；回去由右下角「回去」或移动操作触发
    if active and not chopWasActive_ then
        if focusMode_ == nil then
            focusSavedPos_ = cameraNode_.position
            focusMode_ = "chop"
        end
    end
    chopWasActive_ = active

    -- 摇杆只在没聚焦时显示：点了「回去」退出聚焦后才恢复
    if PlatformUtils.NeedsVirtualJoystick() then
        local shouldShow = focusMode_ == nil and not sellPanelOpen_ and not dishListOpen_
        if VirtualControls.IsVisible() ~= shouldShow then
            if not shouldShow then
                touchMoveX_ = 0.0
                touchMoveY_ = 0.0
            end
            VirtualControls.SetVisible(shouldShow)
        end
    end

    if total <= 0 then
        return
    end
    if filled ~= chopFilled_ then
        chopFilled_ = filled
        for i, pip in ipairs(chopPips_) do
            if i <= filled then
                pip:SetStyle({
                    backgroundColor = P.amber,
                    borderColor = P.amberLo,
                    boxShadow = {},
                })
            else
                pip:SetStyle({
                    backgroundColor = P.panelDark,
                    borderColor = P.border,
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

--- 刷新手打牛肉丸面板（开始入口统一收进底部菜品列表，不再有单独开始按钮）
function UpdateBeefUI()
    local phase, filled, total = Restaurant.GetBeefProgress()
    local active = phase ~= "idle"

    if beefPanel_ ~= nil and active ~= beefPanelVisible_ then
        beefPanelVisible_ = active
        if active then
            beefPanel_:SetVisible(true)
            beefPanel_:SetStyle({ opacity = 1, translateX = 0 })
        else
            beefPanel_:SetStyle({ opacity = 0, translateX = -16 })
            beefPanel_:SetVisible(false)
        end
    end

    local visual = 0
    if total > 0 then
        visual = math.floor(filled * BEEF_PIP_COUNT / total + 0.5)
    end
    if visual ~= beefFilled_ then
        beefFilled_ = visual
        for i, pip in ipairs(beefPips_) do
            if i <= visual then
                pip:SetStyle({
                    backgroundColor = P.amber,
                    borderColor = P.amberLo,
                    boxShadow = {},
                })
            else
                pip:SetStyle({
                    backgroundColor = P.panelDark,
                    borderColor = P.border,
                    boxShadow = {},
                })
            end
        end
    end

    if phase ~= beefLabelPhase_ or filled ~= beefLabelFilled_ then
        beefLabelPhase_ = phase
        beefLabelFilled_ = filled
        if beefProgressLabel_ ~= nil then
            if phase == "beat" then
                beefProgressLabel_:SetText(string.format("%d/%d 捶打", filled, total))
            elseif phase == "squeeze" then
                beefProgressLabel_:SetText(string.format("%d/%d 挤丸", filled, total))
            elseif phase == "scoop" then
                beefProgressLabel_:SetText("下温水")
            elseif phase == "toss" then
                beefProgressLabel_:SetText(string.format("%d/%d 颠锅", filled, total))
            elseif phase == "done" then
                beefProgressLabel_:SetText("完成")
            else
                beefProgressLabel_:SetText("")
            end
        end
        if beefHintLabel_ ~= nil then
            if phase == "beat" then
                beefHintLabel_:SetText("正俯视菜板，木棍反复捶打")
            elseif phase == "squeeze" then
                beefHintLabel_:SetText("手伸向肉浆，挤出圆丸")
            elseif phase == "scoop" then
                beefHintLabel_:SetText("勺子挖丸，滑进温水定型")
            elseif phase == "toss" then
                beefHintLabel_:SetText("倒进旁边炒锅，颠锅出锅")
            elseif phase == "done" then
                beefHintLabel_:SetText("手打牛肉丸做好，可以端走")
            else
                beefHintLabel_:SetText("鲜牛肉，木棍反复捶打")
            end
        end
    end
end

--- 刷新番茄炒鸡蛋面板（开始入口统一收进底部菜品列表）
function UpdateTomatoEggUI()
    local phase, filled, total = Restaurant.GetTomatoEggProgress()
    local active = phase ~= "idle"

    if tomatoPanel_ ~= nil and active ~= tomatoPanelVisible_ then
        tomatoPanelVisible_ = active
        if active then
            tomatoPanel_:SetVisible(true)
            tomatoPanel_:SetStyle({ opacity = 1, translateX = 0 })
        else
            tomatoPanel_:SetStyle({ opacity = 0, translateX = -16 })
            tomatoPanel_:SetVisible(false)
        end
    end

    local visual = 0
    if total > 0 then
        visual = math.floor(filled * TOMATO_PIP_COUNT / total + 0.5)
    end
    if visual ~= tomatoFilled_ then
        tomatoFilled_ = visual
        for i, pip in ipairs(tomatoPips_) do
            if i <= visual then
                pip:SetStyle({
                    backgroundColor = P.amber,
                    borderColor = P.amberLo,
                    boxShadow = {},
                })
            else
                pip:SetStyle({
                    backgroundColor = P.panelDark,
                    borderColor = P.border,
                    boxShadow = {},
                })
            end
        end
    end

    if phase ~= tomatoLabelPhase_ or filled ~= tomatoLabelFilled_ then
        tomatoLabelPhase_ = phase
        tomatoLabelFilled_ = filled
        if tomatoProgressLabel_ ~= nil then
            if phase == "cut" then
                tomatoProgressLabel_:SetText(string.format("%d/%d 切块", filled, total))
            elseif phase == "load" then
                tomatoProgressLabel_:SetText("下锅")
            elseif phase == "toss" then
                tomatoProgressLabel_:SetText(string.format("%d/%d 颠锅", filled, total))
            elseif phase == "done" then
                tomatoProgressLabel_:SetText("完成")
            else
                tomatoProgressLabel_:SetText("0/6")
            end
        end
        if tomatoHintLabel_ ~= nil then
            if phase == "cut" then
                tomatoHintLabel_:SetText("番茄下案板，逐刀切块")
            elseif phase == "load" then
                tomatoHintLabel_:SetText("番茄和蛋液一起下锅")
            elseif phase == "toss" then
                tomatoHintLabel_:SetText("颠锅翻炒，出锅装盘")
            elseif phase == "done" then
                tomatoHintLabel_:SetText("番茄炒鸡蛋做好，可以端走")
            else
                tomatoHintLabel_:SetText("先切番茄，再下锅颠炒")
            end
        end
    end
end

--- 统一主操作按钮：靠近灶台/锅显示「炒菜」；端盘显示「上柜」；前台显示「售卖」；炖锅旁显示「钩一只」
function UpdateMainActionButton()
    local pos = cameraNode_.position
    local carrying = Tray.IsCarried()
    local nearCounter = Restaurant.IsNearCounter(pos)
    local nearCook = Restaurant.IsNearCooking(pos)
    local hookable = Restaurant.CanHookTrotter()
        and not Restaurant.IsHookingTrotter()
        and not Restaurant.IsBeefBallsActive() and not Restaurant.IsTomatoEggActive()

    local mode = nil
    if TreeGarden.IsActive() then
        mode = nil
    elseif carrying then
        mode = "place"
    elseif focusMode_ == nil and not sellPanelOpen_ then
        if nearCounter then
            mode = "sell"
        elseif nearCook then
            mode = "cook"   -- 列表展开时保持按钮可点（再点收起）
        elseif hookable and Restaurant.IsNearTrotter(pos) then
            mode = "hook"
        end
    end
    -- 离开烹饪区自动收起菜品列表
    if dishListOpen_ and (mode ~= "cook") then
        CloseDishList()
    end

    local show = mode ~= nil
    if cookButtonWidget_ ~= nil and cookButtonShown_ ~= show then
        cookButtonShown_ = show
        cookButtonWidget_:SetVisible(show)
    end
    if not show then
        mainActionMode_ = nil
        return
    end
    local label = "炒菜"
    local fromC = { 255, 190, 66, 255 }
    local fromT = { 232, 128, 28, 255 }
    if mode == "place" then
        label = "上柜"
        fromC = { 126, 210, 110, 255 }
        fromT = { 58, 160, 62, 255 }
    elseif mode == "sell" then
        label = "售卖"
    elseif mode == "hook" then
        label = "钩一只"
        fromC = { 255, 158, 92, 255 }
        fromT = { 219, 78, 42, 255 }
    end
    local key = mode .. "|" .. label
    if key ~= mainLabelText_ then
        mainLabelText_ = key
        if mainLabel_ ~= nil then
            SetLabelFit(mainLabel_, label)
        end
        if cookButtonWidget_ ~= nil then
            cookButtonWidget_:SetStyle({
                backgroundGradient = { type = "linear", direction = "to-bottom", from = fromC, to = fromT },
                hoverBackgroundGradient = {
                    type = "linear", direction = "to-bottom",
                    from = { math.min(255, fromC[1] + 18), math.min(255, fromC[2] + 18), math.min(255, fromC[3] + 18), 255 },
                    to = { math.min(255, fromT[1] + 18), math.min(255, fromT[2] + 18), math.min(255, fromT[3] + 18), 255 },
                },
                pressedBackgroundGradient = {
                    type = "linear", direction = "to-bottom",
                    from = { math.max(0, fromC[1] - 22), math.max(0, fromC[2] - 22), math.max(0, fromC[3] - 22), 255 },
                    to = { math.max(0, fromT[1] - 22), math.max(0, fromT[2] - 22), math.max(0, fromT[3] - 22), 255 },
                },
            })
        end
    end
    mainActionMode_ = mode
end

--- 聚焦中的操作流程按钮（捶打/挤丸子/下温水/颠锅/剁一节/切番茄）
function UpdateActionButton()
    local pos = cameraNode_.position
    local show = false
    local label = ""
    local disabled = false

    if focusMode_ == "chop" then
        local _, _, chopActive = Restaurant.GetChopProgress()
        if chopActive then
            show = true
            label = "剁一节"
        end
    elseif focusMode_ == "beef" then
        local phase, _, _ = Restaurant.GetBeefProgress()
        if phase == "beat" then
            show, label = true, "捶打"
        elseif phase == "squeeze" then
            show, label = true, "挤丸子"
        elseif phase == "scoop" then
            show = true
            if Restaurant.IsBeefScooping() then
                label, disabled = "下锅…", true
            else
                label = "下温水"
            end
        elseif phase == "toss" then
            show = true
            if Restaurant.IsBeefWokLoading() then
                label, disabled = "入锅…", true
            elseif Restaurant.IsBeefTossBusy() then
                label, disabled = "颠锅…", true
            else
                label = "颠锅"
            end
        end
        -- 底部菜品列表里点「手打牛肉丸」直接进入聚焦；若尚未开始但已选，则不需要动作按钮
    elseif focusMode_ == "tomato" then
        local phase, filled, total = Restaurant.GetTomatoEggProgress()
        if phase == "cut" then
            show = true
            if Restaurant.IsTomatoEggCutting() then
                label, disabled = "切…", true
            elseif total > 0 and filled >= total then
                label, disabled = "下锅…", true
            else
                label = "切番茄"
            end
        elseif phase == "load" then
            show, label, disabled = true, "下锅…", true
        elseif phase == "toss" then
            show = true
            if Restaurant.IsTomatoEggLoading() then
                label, disabled = "入锅…", true
            elseif Restaurant.IsTomatoEggTossBusy() then
                label, disabled = "颠锅中…", true
            else
                label = "颠锅"
            end
        end
    end

    if actionButtonWidget_ ~= nil and actionButtonShown_ ~= show then
        actionButtonShown_ = show
        actionButtonWidget_:SetVisible(show)
    end
    if show then
        if actionLabel_ ~= nil and actionLabel_:GetText() ~= label then
            SetLabelFit(actionLabel_, label)
        end
        if actionButtonDisabled_ ~= disabled then
            actionButtonDisabled_ = disabled
            actionButtonWidget_:SetDisabled(disabled)
        end
    end
end

--- 聚焦中的「回去 / 装盘离开」按钮
function UpdateLeaveButton()
    local focused = focusMode_ ~= nil
    if leaveButton_ == nil then
        return
    end
    if leaveButtonShown_ ~= focused then
        leaveButtonShown_ = focused
        leaveButton_:SetVisible(focused)
    end
    if not focused then
        return
    end
    local label = "回去"
    if focusMode_ == "chop" then
        if Restaurant.ChoppedPieceCount() > 0 then
            label = "离开"
        end
    elseif focusMode_ == "beef" then
        local phase = Restaurant.GetBeefProgress()
        if phase == "done" then
            label = "离开"
        end
    elseif focusMode_ == "tomato" then
        local phase = Restaurant.GetTomatoEggProgress()
        if phase == "done" then
            label = "离开"
        end
    end
    if leaveText_ ~= label then
        leaveText_ = label
        if leaveLabel_ ~= nil then
            SetLabelFit(leaveLabel_, label)
        else
            leaveButton_:SetText(label)
        end
    end
end

--- 餐盘阶段：端起、落槽与按钮显隐
---@param dt number
function UpdateTrayPhase(dt)
    -- 盘子落进槽位后提示上菜完成
    local placedNow = Tray.IsPlaced()
    if placedNow and not wasPlaced_ then
        print("[清馨] 做好的菜已放入前台餐槽")
    end
    wasPlaced_ = placedNow

    -- 剁好的切块一直留在菜板上，玩家点「离开」时才装盘端走；
    -- 只在聚焦已结束（没有「离开」可点）时兜底收进餐盘，避免切块滞留在案板上
    if focusMode_ == nil and Restaurant.ChoppedPieceCount() > 0 then
        Restaurant.PlateTrotter()
    end
    if TrayReady() and focusMode_ == nil and Tray.Grab() then
        print("[清馨] 端起了做好的快餐盘")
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

    -- 开局首页盖在场景上，摇杆先藏起来
    if HomePage.IsBlocking() or TreeGarden.IsActive() then
        VirtualControls.SetVisible(false)
    end
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    -- 首页 / 老板账本打开时暂停店内玩法（镜头、顾客、天数都停住）
    if HomePage.IsBlocking() then
        return
    end
    -- 俯视浏览模式：只推进俯视相机，店内玩法暂停
    local BrowseView = require("Game.BrowseView")
    if BrowseView.IsActive() then
        BrowseView.Update(dt)
        return
    end
    Trees.Update(dt)
    TreeGarden.Update(dt)
    HandleCamera(dt)
    Restaurant.UpdateDoors(cameraNode_.position, dt)
    Restaurant.UpdateKitchenProps(dt)
    Tray.Update(dt, cameraNode_)
    UpdateChopProgress()
    UpdateBeefUI()
    UpdateTomatoEggUI()
    UpdateTrayPhase(dt)
    UpdateMainActionButton()
    UpdateActionButton()
    UpdateLeaveButton()
    UpdateSellUI(dt)
    UpdateDayHUD(dt)
    Restaurant.UpdateCat(cameraNode_, dt)
    Restaurant.UpdateCustomer(cameraNode_, dt)
    UpdateWaitHUD()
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
    local targetPos = FOCUS_POS
    local targetYaw = FOCUS_YAW
    local targetPitch = FOCUS_PITCH
    if focusMode_ == "beef" then
        local phase = Restaurant.GetBeefProgress()
        if phase == "beat" then
            -- 捶打时正俯视菜板，双棍落点看得清楚
            targetPos = BEEF_TOP_POS
            targetYaw = BEEF_TOP_YAW
            targetPitch = BEEF_TOP_PITCH
        elseif phase == "toss" then
            -- 颠锅时看旁边那口炒锅
            targetPos = BEEF_TOSS_POS
            targetYaw = BEEF_TOSS_YAW
            targetPitch = BEEF_TOSS_PITCH
        else
            targetPos = BEEF_FOCUS_POS
            targetYaw = BEEF_FOCUS_YAW
            targetPitch = BEEF_FOCUS_PITCH
        end
    elseif focusMode_ == "tomato" then
        local phase = Restaurant.GetTomatoEggProgress()
        if phase == "load" or phase == "toss" then
            -- 下锅/颠锅阶段看旁边那口炒锅
            targetPos = TOMATO_TOSS_POS
            targetYaw = TOMATO_TOSS_YAW
            targetPitch = TOMATO_TOSS_PITCH
        else
            -- 切番茄与装盘后都对准案板
            targetPos = TOMATO_CUT_POS
            targetYaw = TOMATO_CUT_YAW
            targetPitch = TOMATO_CUT_PITCH
        end
    end
    cameraNode_.position = cameraNode_.position:Lerp(targetPos, k)
    yaw_ = yaw_ + ShortestAngleDelta(yaw_, targetYaw) * k
    pitch_ = pitch_ + (targetPitch - pitch_) * k
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)
    lastPos_ = cameraNode_.position
end

---@param dt number
function HandleCamera(dt)
    if focusMode_ ~= nil then
        UpdateFocusCamera(dt)
        return
    end
    -- 种树模式（选树种 / 摆位）时镜头固定在广场俯视，不响应走动与转向
    if TreeGarden.IsActive() then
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


-- ===== 店门口种树：指针事件 =====
--- 屏幕坐标是否落在 UI 控件上（物理像素）
---@param x number
---@param y number
---@return boolean
local function TreePointerOverUI(x, y)
    local s = UI.GetScale()
    if s == nil or s <= 0 then
        return false
    end
    return UI.FindWidgetAt(x / s, y / s) ~= nil
end

---@param eventType string
---@param eventData MouseButtonDownEventData
function HandleTreeMouseDown(eventType, eventData)
    if HomePage.IsBlocking() then
        return
    end
    local BrowseView = require("Game.BrowseView")
    local bx = eventData["X"]:GetInt()
    local by = eventData["Y"]:GetInt()
    if BrowseView.IsActive() then
        if TreePointerOverUI(bx, by) then
            return
        end
        BrowseView.OnPointerDown(eventData["Button"]:GetInt(), bx, by)
        return
    end
    if focusMode_ ~= nil or sellPanelOpen_ or dishListOpen_ then
        return
    end
    local x = eventData["X"]:GetInt()
    local y = eventData["Y"]:GetInt()
    local button = eventData["Button"]:GetInt()
    if button ~= MOUSEB_LEFT then
        return
    end
    if TreePointerOverUI(x, y) then
        return
    end
    if TreeGarden.OnPointerDown(x, y) then
        return
    end
    -- 选树模式下点中已种的树 → 拿起挪动
    if TreeGarden.IsActive() then
        TreeGarden.OnClickAt(x, y)
    end
end

---@param eventType string
---@param eventData MouseButtonUpEventData
function HandleTreeMouseUp(eventType, eventData)
    if HomePage.IsBlocking() then
        return
    end
    local x = eventData["X"]:GetInt()
    local y = eventData["Y"]:GetInt()
    local BrowseView = require("Game.BrowseView")
    if BrowseView.IsActive() then
        BrowseView.OnPointerUp()
        return
    end
    TreeGarden.OnPointerUp(x, y)
end

---@param eventType string
---@param eventData MouseMoveEventData
function HandleTreeMouseMove(eventType, eventData)
    if HomePage.IsBlocking() then
        return
    end
    local x = eventData["X"]:GetInt()
    local y = eventData["Y"]:GetInt()
    local BrowseView = require("Game.BrowseView")
    if BrowseView.IsActive() then
        BrowseView.OnPointerMove(x, y)
        return
    end
    if not TreeGarden.IsPlacing() then
        return
    end
    local dx = eventData["DX"]:GetInt()
    local dy = eventData["DY"]:GetInt()
    TreeGarden.OnPointerMove(x, y, dx, dy)
end

-- ===== 店门口种树：触屏事件（坐标与鼠标事件同为物理像素） =====
---@param eventType string
---@param eventData TouchBeginEventData
function HandleTreeTouchBegin(eventType, eventData)
    if HomePage.IsBlocking() then
        return
    end
    local BrowseView = require("Game.BrowseView")
    if BrowseView.IsActive() then
        local bx = eventData["X"]:GetInt()
        local by = eventData["Y"]:GetInt()
        if not TreePointerOverUI(bx, by) then
            BrowseView.OnTouchBegin(eventData["TouchID"]:GetInt(), bx, by)
        end
        return
    end
    if focusMode_ ~= nil or sellPanelOpen_ or dishListOpen_ then
        return
    end
    local x = eventData["X"]:GetInt()
    local y = eventData["Y"]:GetInt()
    if TreePointerOverUI(x, y) then
        return
    end
    if TreeGarden.OnPointerDown(x, y) then
        return
    end
    if TreeGarden.IsActive() then
        TreeGarden.OnClickAt(x, y)
    end
end

---@param eventType string
---@param eventData TouchMoveEventData
function HandleTreeTouchMove(eventType, eventData)
    if HomePage.IsBlocking() then
        return
    end
    local BrowseView = require("Game.BrowseView")
    if BrowseView.IsActive() then
        BrowseView.OnTouchMove(eventData["TouchID"]:GetInt(), eventData["X"]:GetInt(), eventData["Y"]:GetInt())
        return
    end
    if not TreeGarden.IsPlacing() then
        return
    end
    local x = eventData["X"]:GetInt()
    local y = eventData["Y"]:GetInt()
    local dx = eventData["DX"]:GetInt()
    local dy = eventData["DY"]:GetInt()
    TreeGarden.OnPointerMove(x, y, dx, dy)
end

---@param eventType string
---@param eventData TouchEndEventData
function HandleTreeTouchEnd(eventType, eventData)
    if HomePage.IsBlocking() then
        return
    end
    local x = eventData["X"]:GetInt()
    local y = eventData["Y"]:GetInt()
    local BrowseView = require("Game.BrowseView")
    if BrowseView.IsActive() then
        BrowseView.OnTouchEnd(eventData["TouchID"]:GetInt())
        return
    end
    TreeGarden.OnPointerUp(x, y)
end
