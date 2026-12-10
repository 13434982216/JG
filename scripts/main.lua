-- 清馨快餐店 —— 3D 场景漫游
local UI = require("urhox-libs/UI")
local VirtualControls = require("urhox-libs/UI/VirtualControls")
local PlatformUtils = require("urhox-libs/Platform/PlatformUtils")
local Restaurant = require("Game.Restaurant")
local SkyUtils = require("urhox-libs/Rendering/SkyUtils")

---@type Scene
local scene_
---@type Node
local cameraNode_
local yaw_ = 180.0
local pitch_ = -8.0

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
local lastZ_ = 10.5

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
    CreateUI()
    CreateTouchControls()

    SubscribeToEvent("Update", "HandleUpdate")
    print("=== 清馨快餐店 场景已加载 ===")
end

function Stop()
    UI.Shutdown()
end

function CreateScene()
    scene_ = Scene()
    scene_:CreateComponent("Octree")
    scene_:CreateComponent("DebugRenderer")

    local lightGroup = scene_:CreateChild("LightGroup")
    lightGroup:LoadXML(cache:GetResource("XMLFile", "LightGroup/Daytime.xml"):GetRoot())
    local zone = lightGroup:GetComponent("Zone", true)
    if zone ~= nil then
        zone.vignetteEnabled = true
        zone.vignetteIntensity = 0.8
        zone.depthFogStart = 80.0
        zone.depthFogEnd = 300.0
        zone.ambientSource = AMBIENT_COLOR
        zone.ambientColor = Color(0.22, 0.22, 0.24)
        zone.envTextureSpecIntensity = 0.18
    end

    SkyUtils.CreateGradientSky(scene_, SkyUtils.Presets.Day)
end

function SetupCamera()
    cameraNode_ = scene_:CreateChild("Camera")
    cameraNode_.position = Vector3(0, EYE_HEIGHT, 10.5)
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)

    local camera = cameraNode_:CreateComponent("Camera")
    camera.fov = 70.0
    camera.nearClip = 0.08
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
                        text = "现代快餐 · 开放式厨房",
                        fontSize = 12,
                        fontColor = { 234, 212, 178, 200 },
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
        },
    }

    UI.SetRoot(uiRoot)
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
        position = Vector2(132, -132),
        alignment = { HA_LEFT, VA_BOTTOM },
        baseRadius = 76,
        knobRadius = 30,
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

    -- 平面移动：锁定视高，处理墙体、厨房和点餐台边界
    local pos = cameraNode_.position

    if pos.z < 8.3 then
        if pos.x < -11.3 then pos.x = -11.3 end
        if pos.z < -7.4 then pos.z = -7.4 end

        if math.abs(pos.z) > 6.0 and pos.x > 5.75 then
            -- 厨房两端门洞：可以穿过小挡板，但不能越过外墙
            if pos.x > 11.05 then pos.x = 11.05 end
            if pos.z > 7.5 then pos.z = 7.5 end
            if pos.z < -7.5 then pos.z = -7.5 end
        elseif pos.x > 6.0 then
            -- 厨房操作通道（避开操作台和备餐岛台）
            if pos.x < 6.95 then pos.x = 6.95 end
            if pos.x > 11.05 then pos.x = 11.05 end
            if pos.z < -6.0 then pos.z = -6.0 end
            if pos.z > 6.0 then pos.z = 6.0 end
            if pos.x > 9.8 and pos.x < 10.9 and pos.z > 4.1 and pos.z < 6.9 then
                pos.z = 6.9
            end
        else
            if pos.x > 5.75 then pos.x = 5.75 end
        end
    end

    -- 收银/取餐台（只限制餐厅侧）
    if pos.x < 6.0 and pos.z > -0.3 and pos.z < 4.3 and pos.x > 5.15 then
        pos.x = 5.15
    end

    -- 南侧玻璃幕墙：只允许从中间大门进出
    if pos.z > 7.55 and pos.z < 8.35 and math.abs(pos.x) > 1.95 and pos.x < 5.75 then
        if lastZ_ <= 7.55 then
            pos.z = 7.55
        else
            pos.z = 8.35
        end
    end

    if pos.z >= 8.3 then
        if pos.x < -14.0 then pos.x = -14.0 end
        if pos.x > 14.0 then pos.x = 14.0 end
        if pos.z > 14.0 then pos.z = 14.0 end
    end

    pos.y = EYE_HEIGHT
    cameraNode_.position = pos
    lastZ_ = pos.z
end
