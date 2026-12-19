-- Game/Player.lua
-- 不可见玩家控制器:虚拟摇杆/键盘移动 + 固定俯视角跟随相机 + AABB 软碰撞。
-- 场景是 PropBuilder 静态网格(无物理碰撞体),家具用包围盒禁入区表示,
-- 玩家圆被平滑推出,不引入物理。相机固定朝 -z 俯视,摇杆方向直接映射世界方向。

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

-- 相机:固定俯角跟随(俯角约 33°,距玩家约 4.5 m),第三人称比例参考脚手架 normal 档。
local CAM_OFFSET = Vector3(0.0, 3.2, 3.5)
local CAM_LOOK_Y = 0.9
local CAM_LERP = 10.0

-- 店内可活动范围(内壁留出墙体厚度与贴墙家具)
local BOUNDS = {
    minX = -5.45, maxX = 5.45,
    minZ = REAR_Z + 0.85, maxZ = 2.0,
}

local playerX_ = SPAWN_X
local playerZ_ = SPAWN_Z
---@type Node
local cameraNode_
local joystick_

--- 家具禁入区列表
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

---@param camNode Node 场景相机节点(由 HouseScene 创建)
function Player.Start(camNode)
    cameraNode_ = camNode
    playerX_ = SPAWN_X
    playerZ_ = SPAWN_Z

    -- 吧台 + 内侧矮台阶 + 烤炉:整体一块,两端各留约 1 m 绕行通道。
    AddBlock(-4.44, REAR_Z + 2.30 - 0.42, 4.44, REAR_Z + 2.88 + 0.47)
    -- 后部工作台(水池台)。
    AddBlock(-4.50, REAR_Z + 0.34 - 0.14, 4.50, REAR_Z + 0.34 + 0.14)
    -- 四张圆桌(含四把椅子)。
    for _, z in ipairs({ REAR_Z + 6.20, REAR_Z + 9.60 }) do
        for _, x in ipairs({ -4.20, 4.20 }) do
            AddBlock(x - 1.10, z - 1.10, x + 1.10, z + 1.10)
        end
    end

    -- 虚拟摇杆:手机上显示,桌面端隐藏但 WASD 键盘绑定照常生效。
    VirtualControls.Initialize(1920, 1080)
    joystick_ = VirtualControls.CreateJoystick({
        position = Vector2(220, -220),
        alignment = { HA_LEFT, VA_BOTTOM },
        keyBinding = "WASD",
    })

    -- 相机直接摆到位,首帧不滑动。
    cameraNode_.position = Vector3(playerX_, FLOOR_Y, playerZ_) + CAM_OFFSET
    cameraNode_:LookAt(Vector3(playerX_, FLOOR_Y + CAM_LOOK_Y, playerZ_))
end

---@param dt number
function Player.Update(dt)
    if cameraNode_ == nil then
        return
    end

    -- 先驱动 VirtualControls 的按键/触摸队列,再读摇杆值。
    VirtualControls.Update()

    -- 摇杆/键盘输入:屏幕上推 my < 0 = 向店内(-z)走。相机朝 -z 看,世界 +x
    -- 在屏幕上是左边,所以 x 分量要取反,推右才向屏幕右走。
    local mx, my = joystick_:getMovement(false)
    local vx = -mx
    local vz = my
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

    -- 相机平滑跟随,LookAt 玩家胸口高度。
    local desired = Vector3(playerX_, FLOOR_Y, playerZ_) + CAM_OFFSET
    local pos = cameraNode_.position
    local k = math.min(1.0, CAM_LERP * dt)
    cameraNode_.position = Vector3(
        pos.x + (desired.x - pos.x) * k,
        pos.y + (desired.y - pos.y) * k,
        pos.z + (desired.z - pos.z) * k)
    cameraNode_:LookAt(Vector3(playerX_, FLOOR_Y + CAM_LOOK_Y, playerZ_))
end

return Player
