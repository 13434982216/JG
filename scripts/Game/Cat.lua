-- 会巡逻、会看人的蓝猫
local Cat = {}

local MODEL_PATH = "model/d984d513aef247688a2b201c2ce4b722/Meshes/d984d513aef247688a2b201c2ce4b722.mdl"
local MATERIAL_PATH = "model/d984d513aef247688a2b201c2ce4b722/Materials/d984d513aef247688a2b201c2ce4b722_00_tripo_material_b6161fec-e1d0-4765-a8f4-18aafc7df241.xml"
local MEOW_PATH = "audio/sfx/cat_meow.mp3"

local MOVE_SPEED = 0.32
local TURN_RATE = 3.4
local NEAR_DISTANCE = 3.6
local MEOW_DISTANCE = 6.0
local WAYPOINT_REACH = 0.28

---@class CatWaypoint
---@field x number
---@field z number

---@type CatWaypoint[]
local WAYPOINTS = {
    { x = 9.9, z = 6.9 },
    { x = 8.4, z = 6.0 },
    { x = 7.8, z = 3.8 },
    { x = 8.4, z = 1.4 },
    { x = 9.6, z = -0.8 },
    { x = 10.4, z = -3.4 },
    { x = 9.4, z = -5.6 },
    { x = 8.2, z = -4.6 },
    { x = 7.8, z = -1.8 },
    { x = 8.6, z = 1.0 },
    { x = 9.6, z = 4.0 },
    { x = 10.4, z = 5.8 },
}

---@class CatRuntime
---@field node Node
---@field baseY number
---@field target integer
---@field heading number
---@field walkPhase number
---@field pauseTimer number
---@field meowTimer number
---@field wasNear boolean
---@field idleTime number
---@field sound Sound|nil
---@field source SoundSource|nil

---@type CatRuntime|nil
local runtime_

--- 最短角度差
---@param from number
---@param to number
---@return number
local function ShortestAngle(from, to)
    return (to - from + math.pi) % (2.0 * math.pi) - math.pi
end

---@param from number
---@param to number
---@param maxStep number
---@return number
local function TurnToward(from, to, maxStep)
    local diff = ShortestAngle(from, to)
    if math.abs(diff) <= maxStep then
        return to
    end
    return from + (diff > 0 and maxStep or -maxStep)
end

--- 模型在 yaw=90° 时面朝 -Z（朝向餐厅）
---@param dx number
---@param dz number
---@return number
local function YawTo(dx, dz)
    return math.atan(-dz, dx)
end

---@param c CatRuntime
local function Meow(c)
    if c.sound == nil or c.source == nil then
        return
    end
    local pitch = 0.94 + math.random() * 0.16
    c.source:Play(c.sound, c.sound:GetFrequency() * pitch, 0.75)
    print("[清馨] 蓝猫：喵~")
end

---@param root Node
function Cat.Build(root)
    ---@type Model
    local mesh = cache:GetResource("Model", MODEL_PATH)
    ---@type Material
    local material = cache:GetResource("Material", MATERIAL_PATH)
    if mesh == nil or material == nil then
        print("[清馨] 蓝猫资源加载失败")
        return
    end

    local node = root:CreateChild("BlueCat")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")

    local model = node:CreateComponent("StaticModel")
    model.model = mesh
    model.material = material
    model.castShadows = true

    local bb = mesh.boundingBox
    local s = 0.5 / math.max(bb.size.x, bb.size.z)
    node.scale = Vector3(s, s, s)
    local baseY = -bb.min.y * s

    local start = WAYPOINTS[1] --[[@as CatWaypoint]]
    local heading = math.pi * 0.5
    node.position = Vector3(start.x, baseY, start.z)
    node.rotation = Quaternion(heading, Vector3.UP)

    ---@type Sound
    local sound = cache:GetResource("Sound", MEOW_PATH)
    local source = node:CreateComponent("SoundSource")
    source.soundType = SOUND_EFFECT
    source.gain = 0.75

    runtime_ = {
        node = node,
        baseY = baseY,
        target = 2,
        heading = heading,
        walkPhase = 0.0,
        pauseTimer = 0.0,
        meowTimer = 2.0,
        wasNear = false,
        idleTime = 0.0,
        sound = sound,
        source = source,
    }

    if sound == nil then
        print("[清馨] 喵叫音效加载失败")
    end
end

---@param playerPos Vector3
---@param dt number
function Cat.Update(playerPos, dt)
    local c = runtime_
    if c == nil then
        return
    end

    local pos = c.node.position
    local dx = playerPos.x - pos.x
    local dz = playerPos.z - pos.z
    local distSq = dx * dx + dz * dz
    local near = distSq <= NEAR_DISTANCE * NEAR_DISTANCE
    local bob = 0.0

    if near then
        -- 停步，转头看着人，隔几秒喵一声
        c.heading = TurnToward(c.heading, YawTo(dx, dz), TURN_RATE * dt)
        c.idleTime = c.idleTime + dt
        bob = math.sin(c.idleTime * 2.2) * 0.003

        c.meowTimer = c.meowTimer - dt
        if not c.wasNear or c.meowTimer <= 0.0 then
            if distSq <= MEOW_DISTANCE * MEOW_DISTANCE then
                Meow(c)
            end
            c.meowTimer = 5.0 + math.random() * 3.5
        end
    else
        c.idleTime = 0.0

        if c.pauseTimer > 0.0 then
            c.pauseTimer = c.pauseTimer - dt
        else
            local wp = WAYPOINTS[c.target] --[[@as CatWaypoint]]
            local wx = wp.x - pos.x
            local wz = wp.z - pos.z
            local d = math.sqrt(wx * wx + wz * wz)
            if d <= WAYPOINT_REACH then
                c.target = (c.target % #WAYPOINTS) + 1
                c.pauseTimer = 0.8 + math.random() * 1.2
            else
                c.heading = TurnToward(c.heading, YawTo(wx, wz), TURN_RATE * dt)
                local step = math.min(MOVE_SPEED * dt, d)
                pos.x = pos.x + math.cos(c.heading) * step
                pos.z = pos.z - math.sin(c.heading) * step
                c.walkPhase = c.walkPhase + dt * 11.0
                bob = math.abs(math.sin(c.walkPhase)) * 0.012
            end
        end
    end

    c.wasNear = near
    c.node.position = Vector3(pos.x, c.baseY + bob, pos.z)
    c.node.rotation = Quaternion(c.heading, Vector3.UP)
end

return Cat
