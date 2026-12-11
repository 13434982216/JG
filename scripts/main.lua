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
local yaw_ = 150.0
local pitch_ = -3.0

local touchMoveX_ = 0.0
local touchMoveY_ = 0.0

local CONFIG = {
    Title = "清馨快餐店",
    Speed = 4.5,
    FastSpeed = 9.0,
    MouseSensitivity = 0.12,
}

---@type Label
local fpsLabel_
local fpsTimer_ = 0.0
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
---@type Panel|nil
local subtitlePanel_
---@type Label|nil
local subtitleLabel_
---@type string|nil
local subtitleText_
local doneTimer_ = 0.0
local wasPlaced_ = false
local chopPanelVisible_ = true
local chopButtonVisible_ = true
local chopLabelFilled_ = -1

-- 剁猪脚时的自动镜头：贴近菜板并锁定，剁完返回原位
local FOCUS_POS = Vector3(10.95, 1.40, 3.86)
local FOCUS_YAW = 90.0
local FOCUS_PITCH = 30.0
---@type string|nil
local focusMode_ = nil -- "in" | "out"
local chopWasActive_ = false
local focusSavedPos_ = Vector3(0, 0, 0)
local focusSavedYaw_ = 0.0
local focusSavedPitch_ = 0.0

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
    focusMode_ = "out"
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
    local hintText = "WASD 移动  ·  右键拖动视角  ·  Shift 加速"
    if PlatformUtils.NeedsVirtualJoystick() then
        hintText = "左下摇杆移动  ·  右侧拖动转视角"
    end

    fpsLabel_ = UI.Label {
        text = "FPS: --",
        fontSize = 11,
        fontColor = { 255, 240, 200, 160 },
        position = "absolute",
        top = 20,
        right = 20,
    }

    -- 剁猪脚进度：一节一个刻度
    local _, chopTotal = Restaurant.GetChopProgress()
    local chopPipChildren = {}
    chopPips_ = {}
    for i = 1, math.max(3, chopTotal) do
        local pip = UI.Panel {
            height = 8,
            flexGrow = 1,
            borderRadius = 4,
            backgroundColor = { 74, 42, 30, 210 },
            borderWidth = 1,
            borderColor = { 150, 96, 56, 170 },
            pointerEvents = "none",
            transition = "backgroundColor 0.16s easeOut, borderColor 0.16s easeOut",
        }
        chopPipChildren[i] = pip
        chopPips_[i] = pip
    end
    chopFilled_ = -1

    -- 左侧食材详情卡：紧凑卡片（食材图 + 说明 + 逐节进度）
    chopProgressLabel_ = UI.Label {
        text = "0/5 节",
        fontSize = 11,
        fontColor = { 246, 196, 138, 235 },
    }
    local chopPanel = UI.Panel {
        id = "chopPanel",
        position = "absolute",
        left = 24,
        top = 88,
        width = 216,
        padding = 10,
        flexDirection = "column",
        gap = 8,
        backgroundColor = { 24, 14, 10, 228 },
        borderColor = { 224, 176, 96, 210 },
        borderWidth = 1,
        borderRadius = 12,
        opacity = 0,
        translateX = -16,
        transition = "opacity 0.22s easeOut, translateX 0.22s easeOut",
        boxShadow = { { x = 0, y = 8, blur = 18, spread = 0, color = { 0, 0, 0, 110 } } },
        children = {
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                gap = 10,
                children = {
                    UI.Panel {
                        width = 64,
                        height = 64,
                        borderRadius = 8,
                        borderWidth = 1,
                        borderColor = { 150, 100, 58, 170 },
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
                                fontColor = { 255, 208, 122, 255 },
                            },
                            UI.Label {
                                text = "食材 · 猪前脚",
                                fontSize = 10,
                                fontColor = { 206, 180, 148, 190 },
                            },
                            UI.Label {
                                text = "上案板后逐节剁开",
                                fontSize = 10,
                                fontColor = { 232, 222, 206, 205 },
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
                        backgroundColor = { 18, 10, 7, 200 },
                        borderRadius = 7,
                        borderWidth = 1,
                        borderColor = { 176, 118, 60, 120 },
                        pointerEvents = "none",
                        children = chopPipChildren,
                    },
                    chopProgressLabel_,
                },
            },
        },
    }
    chopPanel_ = chopPanel
    chopPanel:SetVisible(false)
    chopPanelVisible_ = false
    chopLabelFilled_ = -1

    -- 屏幕下方字幕：一条深色小横条，居中显示当前操作提示
    subtitleLabel_ = UI.Label {
        text = "",
        fontSize = 15,
        fontColor = { 255, 240, 210, 255 },
        textAlign = "center",
        whiteSpace = "normal",
        width = "100%",
    }
    local subtitleCard = UI.Panel {
        width = "60%",
        paddingHorizontal = 18,
        paddingVertical = 9,
        backgroundColor = { 22, 13, 8, 210 },
        borderWidth = 1,
        borderColor = { 224, 176, 96, 180 },
        borderRadius = 18,
        children = { subtitleLabel_ },
    }
    subtitlePanel_ = UI.Panel {
        position = "absolute",
        left = 0,
        right = 0,
        bottom = 54,
        flexDirection = "row",
        justifyContent = "center",
        pointerEvents = "none",
        opacity = 0,
        transition = "opacity 0.2s easeOut",
        children = { subtitleCard },
    }
    subtitlePanel_:SetVisible(false)
    subtitleText_ = nil

    local uiRoot = UI.Panel {
        id = "sceneUI",
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        children = {
            UI.Label {
                text = hintText,
                fontSize = 13,
                fontColor = { 255, 246, 214, 200 },
                position = "absolute",
                left = 0,
                right = 0,
                bottom = 16,
                textAlign = "center",
            },
            fpsLabel_,
            -- 屏幕下方字幕（画在按钮下层，窄屏也不遮按钮）
            subtitlePanel_,
            -- 右下角大拇指操作位：勾猪脚 / 剁猪脚
            UI.Button {
                id = "hookTrotterBtn",
                text = "勾猪脚",
                fontSize = 17,
                width = 108,
                height = 108,
                borderRadius = 54,
                position = "absolute",
                right = 30,
                bottom = 34,
                backgroundColor = { 172, 110, 44, 235 },
                hoverBackgroundColor = { 200, 136, 60, 245 },
                pressedBackgroundColor = { 140, 86, 30, 245 },
                textColor = { 255, 246, 228, 255 },
                onClick = function()
                    if not Tray.IsBusy() then
                        Restaurant.HookTrotter()
                    end
                end,
            },
            -- 端盘时显示：手动把餐盘放进前台空槽
            UI.Button {
                id = "placeTrayBtn",
                text = "放下",
                fontSize = 20,
                width = 108,
                height = 108,
                borderRadius = 54,
                position = "absolute",
                right = 30,
                bottom = 34,
                backgroundColor = { 70, 112, 74, 240 },
                hoverBackgroundColor = { 92, 140, 94, 248 },
                pressedBackgroundColor = { 50, 86, 56, 248 },
                borderWidth = 1,
                borderColor = { 202, 234, 198, 205 },
                boxShadow = {
                    { x = 0, y = 6, blur = 14, spread = 0, color = { 0, 0, 0, 120 } },
                    { x = 0, y = 1, blur = 0, spread = 0, color = { 236, 255, 230, 60 }, inset = true },
                },
                textColor = { 248, 255, 246, 255 },
                onClick = function()
                    local index = Tray.FindSlotNear(cameraNode_.position)
                    if index ~= nil and Tray.Place(index) then
                        print(string.format("[清馨] 快餐盘放入第 %d 个餐槽", index))
                    end
                end,
            },
            UI.Button {
                id = "chopTrotterBtn",
                text = "剁猪脚",
                fontSize = 15,
                width = 88,
                height = 88,
                borderRadius = 44,
                position = "absolute",
                right = 40,
                bottom = 176,
                backgroundColor = { 150, 54, 38, 235 },
                hoverBackgroundColor = { 176, 70, 50, 245 },
                pressedBackgroundColor = { 120, 40, 28, 245 },
                textColor = { 255, 244, 236, 255 },
                onClick = function()
                    Restaurant.ChopTrotter()
                end,
            },
            -- 右下角拇指区：离开聚焦镜头（剁好后顺手端起餐盘）
            -- 叠在「剁猪脚」上方，右手拇指不用换位置就能按到
            UI.Button {
                id = "leaveFocusBtn",
                text = "← 离开",
                fontSize = 17,
                width = 132,
                height = 52,
                borderRadius = 26,
                position = "absolute",
                right = 30,
                bottom = 284,
                backgroundColor = { 38, 24, 16, 245 },
                backgroundGradient = {
                    direction = "to-bottom",
                    from = { 84, 53, 32, 245 },
                    to = { 38, 24, 16, 245 },
                },
                hoverBackgroundGradient = {
                    direction = "to-bottom",
                    from = { 110, 71, 43, 250 },
                    to = { 52, 33, 21, 250 },
                },
                pressedBackgroundGradient = {
                    direction = "to-bottom",
                    from = { 60, 37, 23, 250 },
                    to = { 26, 16, 11, 250 },
                },
                borderWidth = 1,
                borderColor = { 255, 208, 132, 225 },
                boxShadow = {
                    { x = 0, y = 6, blur = 16, spread = 0, color = { 0, 0, 0, 130 } },
                    { x = 0, y = 1, blur = 0, spread = 0, color = { 255, 226, 170, 70 }, inset = true },
                },
                textColor = { 255, 240, 214, 255 },
                onClick = function()
                    ExitFocusCamera()
                end,
            },
            -- 左侧食材弹窗（默认隐藏，菜板上有整只猪脚时弹出）
            chopPanel,
        },
    }

    UI.SetRoot(uiRoot)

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

    -- 肉落到菜板后自动靠近并锁定镜头；离开由右下角「离开」或移动操作触发
    if active and not chopWasActive_ then
        if focusMode_ == nil then
            focusSavedPos_ = cameraNode_.position
            focusSavedYaw_ = yaw_
            focusSavedPitch_ = pitch_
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
                    backgroundColor = { 236, 126, 56, 255 },
                    borderColor = { 255, 196, 140, 240 },
                    boxShadow = { { x = 0, y = 0, blur = 6, spread = 0, color = { 255, 140, 60, 130 } } },
                })
            else
                pip:SetStyle({
                    backgroundColor = { 74, 42, 30, 210 },
                    borderColor = { 150, 96, 56, 170 },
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

--- 更新屏幕下方字幕；传 nil 隐藏
---@param text string|nil
local function SetSubtitle(text)
    if subtitlePanel_ == nil or text == subtitleText_ then
        return
    end
    subtitleText_ = text
    if text == nil then
        subtitlePanel_:SetStyle({ opacity = 0 })
        subtitlePanel_:SetVisible(false)
        return
    end
    if subtitleLabel_ ~= nil then
        subtitleLabel_:SetText(text)
    end
    subtitlePanel_:SetVisible(true)
    subtitlePanel_:SetStyle({ opacity = 1 })
end

--- 餐盘阶段：端起、落槽、按钮显隐与字幕
---@param dt number
function UpdateTrayPhase(dt)
    -- 盘子落进槽位后提示上菜完成
    local placedNow = Tray.IsPlaced()
    if placedNow and not wasPlaced_ then
        doneTimer_ = 3.0
        print("[清馨] 剁好的猪脚已放入前台餐槽")
    end
    wasPlaced_ = placedNow
    if doneTimer_ > 0.0 then
        doneTimer_ = math.max(0.0, doneTimer_ - dt)
    end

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
        local hookVisible = Restaurant.CanHookTrotter()
            and Restaurant.IsNearTrotter(cameraNode_.position)
        if hookButton_:IsVisible() ~= hookVisible then
            hookButton_:SetVisible(hookVisible)
        end
    end

    local _, _, chopping = Restaurant.GetChopProgress()
    if Tray.IsCarried() or Tray.IsPlacing() then
        SetSubtitle("端到前台空餐槽旁 · 点「放下」摆盘")
    elseif doneTimer_ > 0.0 then
        SetSubtitle("上菜完成！")
    elseif TrayReady() then
        SetSubtitle("猪脚剁好了 · 点「离开」装盘端走")
    elseif focusMode_ == "in" and Restaurant.ChoppedPieceCount() > 0 then
        SetSubtitle("继续剁，或点「离开」装盘端走")
    elseif focusMode_ == "in" and chopping then
        SetSubtitle("按「剁猪脚」逐块剁开")
    else
        SetSubtitle(nil)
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
    Restaurant.UpdateCat(cameraNode_, dt)

    fpsTimer_ = fpsTimer_ + dt
    if fpsLabel_ ~= nil and fpsTimer_ >= 0.3 and dt > 0 then
        fpsLabel_:SetText(string.format("FPS: %d", math.floor(1.0 / dt)))
        fpsTimer_ = fpsTimer_ - 0.3
    end
end

--- 镜头自动靠近菜板 / 返回原位
---@param dt number
function UpdateFocusCamera(dt)
    if focusMode_ == "in" then
        if input:GetKeyDown(KEY_W) or input:GetKeyDown(KEY_A) or input:GetKeyDown(KEY_S)
            or input:GetKeyDown(KEY_D) or input:GetMouseButtonDown(MOUSEB_RIGHT) then
            ExitFocusCamera()
        end
    end

    local targetPos, targetYaw, targetPitch
    if focusMode_ == "in" then
        targetPos = FOCUS_POS
        targetYaw = FOCUS_YAW
        targetPitch = FOCUS_PITCH
    else
        targetPos = focusSavedPos_
        targetYaw = focusSavedYaw_
        targetPitch = focusSavedPitch_
    end

    local k = 1.0 - math.exp(-dt * 7.0)
    local pos = cameraNode_.position:Lerp(targetPos, k)
    cameraNode_.position = pos
    yaw_ = yaw_ + ShortestAngleDelta(yaw_, targetYaw) * k
    pitch_ = pitch_ + (targetPitch - pitch_) * k
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)
    lastPos_ = pos

    if focusMode_ == "out" then
        local dx = pos.x - targetPos.x
        local dy = pos.y - targetPos.y
        local dz = pos.z - targetPos.z
        if math.sqrt(dx * dx + dy * dy + dz * dz) < 0.03
            and math.abs(ShortestAngleDelta(yaw_, targetYaw)) < 0.02 then
            yaw_ = targetYaw
            pitch_ = targetPitch
            cameraNode_.position = targetPos
            cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)
            lastPos_ = targetPos
            focusMode_ = nil
        end
    end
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
