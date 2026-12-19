-- Game/Player.lua
-- 不可见玩家控制器:虚拟摇杆/键盘移动 + 可旋转第三人称跟随相机 + AABB 软碰撞。
-- 场景是 PropBuilder 静态网格(无物理碰撞体),家具按真实轮廓用包围盒禁入区表示,
-- 玩家圆被平滑推出,不引入物理。
-- 视角:手机右半屏拖动(VirtualControls TouchLookArea),桌面按住左键拖动;
-- 相机绕玩家球坐标环绕(yaw 水平角 + pitch 俯角),移动方向跟随相机朝向。

require "urhox-libs.UI.VirtualControls" -- 设置全局 VirtualControls

local Player = {}

-- 与 HouseScene 的布局常量保持一致(不反向 require,避免循环依赖)。
local FLOOR_Y = 0.57
local REAR_Z = -9.80

-- 玩家体型:肩宽约 0.5 m,行走速度按现实步速;出生在吧凳前的客人区。
local RADIUS = 0.25
local WALK_SPEED = 2.6
local SPAWN_X = 0.0
local SPAWN_Z = -4.90

-- 相机:绕玩家球坐标环绕。距玩家 3.4 m,默认俯角 26°(相机绝对高约 2.9 m,
-- 与吧台 1.0 m、吊灯罩底 3.1 m 对比符合真人比例),pitch 可在 12°–60° 间拖动。
local CAM_DIST = 3.4
local CAM_LOOK_Y = 0.9
local PITCH_MIN = 0.20
local PITCH_MAX = 1.05
local CAM_LERP = 12.0
local MOUSE_SENSITIVITY = 0.15 -- 度/物理像素,桌面左键拖动

local camYaw_ = 0.0   -- 弧度,0 = 相机在玩家南侧(+z),朝店内看
local camPitch_ = 0.46

--- 安全读环境变量:真机 WASM 沙箱里 os.getenv 不存在,不能直接调用。
local function HasEnv(name)
    if os == nil or os.getenv == nil then
        return false
    end
    local ok, value = pcall(os.getenv, name)
    return ok and value ~= nil
end

-- 碰撞块调试模式:启动时探测一次,运行时只读缓存(每帧调 os.getenv 也太浪费)。
local debugBlocks_ = HasEnv("VALIDATE_BLOCKS")

-- 店内可活动范围:贴墙留出玩家半径,不留多余空气墙
local BOUNDS = {
    minX = -5.60, maxX = 5.60,
    minZ = REAR_Z + 0.35, maxZ = 2.40,
}

local playerX_ = SPAWN_X
local playerZ_ = SPAWN_Z
---@type Node
local cameraNode_
local joystick_

--- 家具禁入区列表(真实轮廓,块外缘=家具外缘,无额外留白)
---@type {minX: number, minZ: number, maxX: number, maxZ: number}[]
local blocks_ = {}

local function AddBlock(minX, minZ, maxX, maxZ)
    blocks_[#blocks_ + 1] = { minX = minX, minZ = minZ, maxX = maxX, maxZ = maxZ }
end

--- 把玩家圆从 AABB 推出;圆心在盒内时沿穿透最小的轴推出。
---@param px number
---@param pz number
---@param b {minX: number, minZ: number, maxX: number, maxZ: number}
---@return number, number
local function ResolveBlock(px, pz, b)
    local cx = math.min(math.max(px, b.minX), b.maxX)
    local cz = math.min(math.max(pz, b.minZ), b.maxZ)
    local dx = px - cx
    local dz = pz - cz
    local d2 = dx * dx + dz * dz
    if d2 > RADIUS * RADIUS then
        return px, pz
    end
    if d2 > 1e-8 then
        local d = math.sqrt(d2)
        local push = RADIUS - d
        return px + dx / d * push, pz + dz / d * push
    end
    local left = px - b.minX + RADIUS
    local right = b.maxX - px + RADIUS
    local near = pz - b.minZ + RADIUS
    local far = b.maxZ - pz + RADIUS
    local m = math.min(left, right, near, far)
    if m == left then
        return b.minX - RADIUS, pz
    elseif m == right then
        return b.maxX + RADIUS, pz
    elseif m == near then
        return px, b.minZ - RADIUS
    end
    return px, b.maxZ + RADIUS
end

--- 视角回调:TouchLookArea/鼠标拖动统一入口,delta 单位是度。
local function OnLook(deltaYaw, deltaPitch)
    camYaw_ = camYaw_ + math.rad(deltaYaw)
    camPitch_ = math.min(math.max(camPitch_ + math.rad(deltaPitch), PITCH_MIN), PITCH_MAX)
end

---@param camNode Node 场景相机节点(由 HouseScene 创建)
function Player.Start(camNode)
    cameraNode_ = camNode
    playerX_ = SPAWN_X
    playerZ_ = SPAWN_Z

    -- 吧台 + 内侧矮台阶 + 烤炉:整体一块,块边=台阶后缘与吧台台面外飘前缘,两端留真实通道。
    AddBlock(-4.44, REAR_Z + 1.95, 4.44, REAR_Z + 2.88 + 0.47)
    -- 后部工作台(水池台)。
    AddBlock(-4.50, REAR_Z + 0.34 - 0.14, 4.50, REAR_Z + 0.34 + 0.14)
    -- 四张圆桌(含四把椅子,椅背外缘距桌心约 1.35 m;桌心 ±3.55 与场景同步)。
    for _, z in ipairs({ REAR_Z + 6.20, REAR_Z + 9.60 }) do
        for _, x in ipairs({ -3.55, 3.55 }) do
            AddBlock(x - 1.35, z - 1.35, x + 1.35, z + 1.35)
        end
    end
    -- 八只吧凳(底盘半径 0.30;凳心 z = REAR_Z+3.98,凳间缝 0.4 m 不可穿行,可贴凳绕行)。
    for i = 0, 7 do
        local x = -3.50 + i * 1.0
        AddBlock(x - 0.30, REAR_Z + 3.98 - 0.30, x + 0.30, REAR_Z + 3.98 + 0.30)
    end

    -- 调试:碰撞块调试模式画红色半透明盒,核对块与家具对齐。
    if debugBlocks_ then
        local mat = Material:new()
        mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTextureAlpha.xml"))
        mat:SetShaderParameter("MatDiffColor", Variant(Color(1.0, 0.05, 0.05, 0.45)))
        mat:SetShaderParameter("Roughness", Variant(0.5))
        for i, b in ipairs(blocks_) do
            local node = cameraNode_.scene:CreateChild("DebugBlock" .. i)
            node.position = Vector3((b.minX + b.maxX) * 0.5,
                FLOOR_Y + 0.6, (b.minZ + b.maxZ) * 0.5)
            local sm = node:CreateComponent("StaticModel")
            sm.model = BoxGeometry(b.maxX - b.minX, 1.2, b.maxZ - b.minZ):ToModel()
            sm.material = mat
        end
    end

    -- 虚拟摇杆:手机上显示,桌面端隐藏但 WASD 键盘绑定照常生效。
    VirtualControls.Initialize(1920, 1080)
    joystick_ = VirtualControls.CreateJoystick({
        position = Vector2(220, -220),
        alignment = { HA_LEFT, VA_BOTTOM },
        keyBinding = "WASD",
    })
    -- 视角:手机右半屏拖动。
    VirtualControls.CreateTouchLookArea({
        regionPreset = "right_half",
        sensitivity = 0.30, -- 度/设计像素
        on_look = OnLook,
    })
    -- 桌面:按住左键拖动旋转视角(见 Update 里读 MouseMove 的 Buttons 位)。
    SubscribeToEvent("MouseMove", "PlayerHandleMouseMove")

    -- 相机直接摆到位,首帧不滑动。
    local horizontal = CAM_DIST * math.cos(camPitch_)
    cameraNode_.position = Vector3(
        playerX_ + math.sin(camYaw_) * horizontal,
        FLOOR_Y + CAM_LOOK_Y + CAM_DIST * math.sin(camPitch_),
        playerZ_ + math.cos(camYaw_) * horizontal)
    cameraNode_:LookAt(Vector3(playerX_, FLOOR_Y + CAM_LOOK_Y, playerZ_))
end

--- 桌面鼠标拖拽(全局回调,由 Player.Start 订阅):按住左键拖动旋转视角。
---@param eventType string
---@param eventData MouseMoveEventData
function PlayerHandleMouseMove(eventType, eventData)
    if eventData["Buttons"]:GetInt() % 2 >= 1 then -- 左键按住
        OnLook(eventData["DX"]:GetInt() * MOUSE_SENSITIVITY,
            eventData["DY"]:GetInt() * MOUSE_SENSITIVITY)
    end
end

---@param dt number
function Player.Update(dt)
    if cameraNode_ == nil then
        return
    end
    -- 碰撞块调试模式下冻结相机跟随,由 HouseScene 的验证钩子控制机位。
    if debugBlocks_ then
        return
    end

    -- 先驱动 VirtualControls 的按键/触摸队列,再读摇杆值。
    VirtualControls.Update()

    -- 摇杆/键盘输入:屏幕上推 my < 0 = 向相机前方走。
    local mx, my = joystick_:getMovement(false)
    -- 相机前向/右向的水平投影:相机在玩家 offset=(sin(yaw), cos(yaw)) 方向,朝玩家看,
    -- 前向 = -(sin, cos),右向 = (-cos, -sin)。推右即向屏幕右走。
    local fx, fz = -math.sin(camYaw_), -math.cos(camYaw_)
    local rx, rz = -math.cos(camYaw_), -math.sin(camYaw_)
    local vx = fx * (-my) + rx * mx
    local vz = fz * (-my) + rz * mx
    local len = math.sqrt(vx * vx + vz * vz)
    if len > 1.0 then
        vx = vx / len
        vz = vz / len
    end
    if len > 0.05 then
        playerX_ = playerX_ + vx * WALK_SPEED * dt
        playerZ_ = playerZ_ + vz * WALK_SPEED * dt

        -- 店内边界
        playerX_ = math.min(math.max(playerX_, BOUNDS.minX), BOUNDS.maxX)
        playerZ_ = math.min(math.max(playerZ_, BOUNDS.minZ), BOUNDS.maxZ)
        -- 家具推出
        for i = 1, #blocks_ do
            playerX_, playerZ_ = ResolveBlock(playerX_, playerZ_, blocks_[i])
        end
    end

    -- 相机绕玩家球坐标环绕,平滑跟随,LookAt 玩家胸口高度。
    local horizontal = CAM_DIST * math.cos(camPitch_)
    local desired = Vector3(
        playerX_ + math.sin(camYaw_) * horizontal,
        FLOOR_Y + CAM_LOOK_Y + CAM_DIST * math.sin(camPitch_),
        playerZ_ + math.cos(camYaw_) * horizontal)
    local pos = cameraNode_.position
    local k = math.min(1.0, CAM_LERP * dt)
    cameraNode_.position = Vector3(
        pos.x + (desired.x - pos.x) * k,
        pos.y + (desired.y - pos.y) * k,
        pos.z + (desired.z - pos.z) * k)
    cameraNode_:LookAt(Vector3(playerX_, FLOOR_Y + CAM_LOOK_Y, playerZ_))
end

return Player
