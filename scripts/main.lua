-- 清馨快餐店 —— 3D 场景漫游
local UI = require("urhox-libs/UI")
local VirtualControls = require("urhox-libs/UI/VirtualControls")
local PlatformUtils = require("urhox-libs/Platform/PlatformUtils")
local Restaurant = require("Game.Restaurant")
local Collision = require("Game.Collision")
local SkyUtils = require("urhox-libs/Rendering/SkyUtils")

---@type Scene
local scene_
---@type Node
local cameraNode_
local yaw_ = 90.0
local pitch_ = 28.0

local touchMoveX_ = 0.0
local touchMoveY_ = 0.0
local debugTimer_ = 0.0
local debugChops_ = 0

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
local chopPanelVisible_ = true
local chopButtonVisible_ = true
local chopLabelFilled_ = -1
---@type Vector3
local lastPos_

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
    Restaurant.HookTrotter() -- 调试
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
    cameraNode_.position = Vector3(10.35, 1.7, 3.9)
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)
    lastPos_ = cameraNode_.position

    local camera = cameraNode_:CreateComponent("Camera")
    camera.fov = 70.0
    -- 近裁剪面从 0.08 提到 0.15：深度缓冲精度约提升一倍，避免近距离面片闪烁
    camera.nearClip = 0.15
    camera.farClip = 300.0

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
            height = 10,
            flexGrow = 1,
            borderRadius = 5,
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

    -- 左侧食材弹窗：食材图 + 说明 + 逐节剁切进度
    chopProgressLabel_ = UI.Label {
        text = "已剁 0 / 5 节",
        fontSize = 12,
        fontColor = { 246, 196, 138, 235 },
    }
    local chopPanel = UI.Panel {
        id = "chopPanel",
        position = "absolute",
        left = 22,
        top = 112,
        width = 268,
        padding = 12,
        flexDirection = "column",
        gap = 7,
        backgroundColor = { 24, 14, 10, 228 },
        borderColor = { 224, 176, 96, 210 },
        borderWidth = 1,
        borderRadius = 14,
        opacity = 0,
        translateX = -18,
        transition = "opacity 0.22s easeOut, translateX 0.22s easeOut",
        boxShadow = { { x = 0, y = 8, blur = 20, spread = 0, color = { 0, 0, 0, 120 } } },
        children = {
            UI.Panel {
                height = 118,
                width = "100%",
                borderRadius = 9,
                borderWidth = 1,
                borderColor = { 150, 100, 58, 170 },
                backgroundImage = "image/ingredient_trotter_20261211111422.png",
                backgroundFit = "cover",
            },
            UI.Panel {
                flexDirection = "column",
                gap = 2,
                children = {
                    UI.Label {
                        text = "卤猪脚",
                        fontSize = 20,
                        fontWeight = "bold",
                        fontColor = { 255, 208, 122, 255 },
                    },
                    UI.Label {
                        text = "食材 · 整只猪前脚",
                        fontSize = 11,
                        fontColor = { 206, 180, 148, 190 },
                    },
                },
            },
            UI.Label {
                text = "卤至软糯，上案板后逐节剁开。",
                fontSize = 12,
                fontColor = { 232, 222, 206, 225 },
                width = "100%",
                whiteSpace = "normal",
            },
            UI.Panel {
                height = 1,
                width = "100%",
                backgroundColor = { 140, 96, 58, 110 },
            },
            UI.Panel {
                height = 18,
                padding = 4,
                flexDirection = "row",
                gap = 4,
                backgroundColor = { 18, 10, 7, 200 },
                borderRadius = 9,
                borderWidth = 1,
                borderColor = { 176, 118, 60, 120 },
                pointerEvents = "none",
                children = chopPipChildren,
            },
            chopProgressLabel_,
        },
    }
    chopPanel_ = chopPanel
    chopPanel:SetVisible(false)
    chopPanelVisible_ = false
    chopLabelFilled_ = -1

    local uiRoot = UI.Panel {
        id = "sceneUI",
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        children = {
            UI.Panel {
                position = "absolute",
                left = 18,
                top = 18,
                padding = 14,
                flexDirection = "column",
                gap = 3,
                backgroundColor = { 32, 19, 13, 185 },
                borderColor = { 214, 168, 88, 210 },
                borderWidth = 1,
                borderRadius = 10,
                children = {
                    UI.Label {
                        text = "清馨快餐店",
                        fontSize = 24,
                        fontWeight = "bold",
                        fontColor = { 255, 213, 120, 255 },
                    },
                    UI.Label {
                        text = "雨夜 · 现代快餐 · 开放式厨房",
                        fontSize = 12,
                        fontColor = { 200, 214, 238, 200 },
                    },
                },
            },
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
                    Restaurant.HookTrotter()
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
            chopPanel_:SetStyle({ opacity = 0, translateX = -18 })
            chopPanel_:SetVisible(false)
        end
    end
    if chopButton_ ~= nil and active ~= chopButtonVisible_ then
        chopButtonVisible_ = active
        chopButton_:SetVisible(active)
    end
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
        chopProgressLabel_:SetText(string.format("已剁 %d / %d 节", filled, total))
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
    debugTimer_ = debugTimer_ + dt
    if debugChops_ < 3 and debugTimer_ > 2.2 + debugChops_ then
        debugChops_ = debugChops_ + 1
        Restaurant.ChopTrotter()
    end
    HandleCamera(dt)
    Restaurant.UpdateDoors(cameraNode_.position, dt)
    Restaurant.UpdateKitchenProps(dt)
    UpdateChopProgress()
    Restaurant.UpdateCat(cameraNode_, dt)

    fpsTimer_ = fpsTimer_ + dt
    if fpsLabel_ ~= nil and fpsTimer_ >= 0.3 and dt > 0 then
        fpsLabel_:SetText(string.format("FPS: %d", math.floor(1.0 / dt)))
        fpsTimer_ = fpsTimer_ - 0.3
    end
end

---@param dt number
function HandleCamera(dt)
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
