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
local PLAYER_RADIUS = 0.28
---@type Vector3
local lastPos_

---@class Blocker
---@field minX number
---@field maxX number
---@field minZ number
---@field maxZ number

--- 步行阻挡体（XZ 平面轴对齐矩形），由建筑与厨房的实际尺寸整理而来
---@type Blocker[]
local BLOCKERS = {
    -- 西墙
    { minX = -12.30, maxX = -11.95, minZ = -8.12, maxZ = 8.12 },
    -- 北墙
    { minX = -12.30, maxX = 12.30, minZ = -8.20, maxZ = -7.95 },
    -- 东墙（厨房后墙）
    { minX = 11.95, maxX = 12.30, minZ = -8.12, maxZ = 8.12 },

    -- 南立面玻璃幕墙（中间 -2 ~ 2 为大门洞口）
    { minX = -12.00, maxX = -2.00, minZ = 7.90, maxZ = 8.20 },
    { minX = 2.00, maxX = 12.00, minZ = 7.90, maxZ = 8.20 },

    -- 厨房玻璃隔断 + 操作台（两端 z = ±6 ~ ±8 为挡板门洞）
    { minX = 5.95, maxX = 6.90, minZ = -6.00, maxZ = 6.00 },
    -- 点餐 / 取餐台
    { minX = 5.30, maxX = 6.00, minZ = -0.05, maxZ = 4.05 },
    -- 厨房后墙操作台
    { minX = 11.10, maxX = 11.95, minZ = -7.00, maxZ = 7.00 },
    -- 备餐岛台
    { minX = 9.90, maxX = 10.80, minZ = 4.20, maxZ = 6.80 },

    -- 建筑两侧封口：从广场绕不到建筑背面
    { minX = 12.30, maxX = 14.50, minZ = -8.50, maxZ = 8.50 },
    { minX = -14.50, maxX = -12.30, minZ = -8.50, maxZ = 8.50 },
}

--- 分轴扫掠：沿单轴从 from 走到 to，遇到阻挡体停在表面（可沿墙滑动）
---@param from number
---@param to number
---@param other number 另一轴当前坐标
---@param isX boolean 本次扫掠的是否为 X 轴
---@return number
local function SweepAxisMove(from, to, other, isX)
    if to == from then
        return to
    end
    local r = PLAYER_RADIUS
    local limit = to
    local positive = to > from
    for _, b in ipairs(BLOCKERS) do
        local oMin, oMax, aMin, aMax
        if isX then
            oMin, oMax = b.minZ - r, b.maxZ + r
            aMin, aMax = b.minX - r, b.maxX + r
        else
            oMin, oMax = b.minX - r, b.maxX + r
            aMin, aMax = b.minZ - r, b.maxZ + r
        end
        if other > oMin and other < oMax then
            if positive then
                if from <= aMin and limit > aMin then
                    limit = aMin
                end
            else
                if from >= aMax and limit < aMax then
                    limit = aMax
                end
            end
        end
    end
    return limit
end

--- 平面移动：先扫 X 再扫 Z，撞墙时沿墙滑动，高帧距也不会穿墙
---@param from Vector3
---@param to Vector3
---@return Vector3
local function SweepMove(from, to)
    local x = SweepAxisMove(from.x, to.x, from.z, true)
    local z = SweepAxisMove(from.z, to.z, x, false)
    return Vector3(x, from.y, z)
end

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
    cameraNode_.position = Vector3(0, EYE_HEIGHT, 6.3)
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0)
    lastPos_ = cameraNode_.position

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

    -- 平面移动：锁定视高，用扫掠方式处理墙体与家具阻挡
    local prev = lastPos_
    local target = Vector3(cameraNode_.position.x, EYE_HEIGHT, cameraNode_.position.z)
    local pos = SweepMove(prev, target)

    -- 店外广场边界
    if pos.z > 8.2 then
        if pos.x < -14.0 then pos.x = -14.0 end
        if pos.x > 14.0 then pos.x = 14.0 end
        if pos.z > 14.0 then pos.z = 14.0 end
    end

    pos.y = EYE_HEIGHT
    cameraNode_.position = pos
    lastPos_ = pos
end
