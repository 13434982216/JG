-- 会巡逻、会看人的蓝猫：3D 模型 + 程序化骨骼走路
local Cat = {}

local MEOW_PATH = "audio/sfx/cat_meow.mp3"

local MODEL_PATH = "model/e9b22d01aead42e9894b92749bb717c0/Meshes/rig-1-04a40e5c-d997-4425-a210-12e01fa0868d.mdl"
local MATERIAL_PATH = "model/e9b22d01aead42e9894b92749bb717c0/Materials/rig-1-04a40e5c-d997-4425-a210-12e01fa0868d_00_tripo_material_c4fc782f-33c6-462b-956a-b592cf31faf9.xml"

local TARGET_LENGTH = 0.62
local MOVE_SPEED = 0.30
local TURN_RATE = 3.4
local NEAR_DISTANCE = 1.0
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

---@class CatBone
---@field node Node
---@field bind Quaternion
---@field axis Vector3
---@field sign number

---@class CatRuntime
---@field node Node
---@field animatedModel AnimatedModel
---@field baseY number
---@field bones table<string, CatBone>
---@field target integer
---@field heading number
---@field walkPhase number
---@field pauseTimer number
---@field meowTimer number
---@field wasNear boolean
---@field idleTime number
---@field moveBlend number
---@field lookBlend number
---@field sound Sound|nil
---@field source SoundSource|nil

---@type CatRuntime|nil
local runtime_

-- 临时调试：原地播放走路动画，便于检查步态
local DEBUG_WALK = true
local DEBUG_BIND = false
local DEBUG_PHASE = 1.5707963
local debugTicks_ = 0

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

---@param current number
---@param target number
---@param rate number
---@param dt number
---@return number
local function Approach(current, target, rate, dt)
    local step = rate * dt
    if current < target then
        return math.min(target, current + step)
    end
    return math.max(target, current - step)
end

--- 模型默认朝 +Z，因此 yaw = atan2(x, z)
---@param dx number
---@param dz number
---@return number
local function YawTo(dx, dz)
    return math.atan(dx, dz)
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

--- 在骨骼的局部轴上，选一条最接近模型侧向（世界 X）的轴，用来前后摆腿
---@param boneNode Node
---@return Vector3, number
local function PickSideAxis(boneNode)
    local q = boneNode.worldRotation
    local candidates = { Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1) }
    local best = candidates[1] --[[@as Vector3]]
    local bestDot = 0.0
    local sign = 1.0
    for _, axis in ipairs(candidates) do
        local w = q * axis
        local dot = w.x
        if math.abs(dot) > math.abs(bestDot) then
            bestDot = dot
            best = axis
        end
    end
    sign = bestDot >= 0.0 and 1.0 or -1.0
    return best, sign
end

---@param skel Skeleton
---@param name string
---@param bones table<string, CatBone>
local function CaptureBone(skel, name, bones)
    local bone = skel:GetBone(name)
    if bone == nil or bone.node == nil then
        return
    end
    local axis, sign = PickSideAxis(bone.node)
    bone.animated = false
    bones[name] = {
        node = bone.node,
        bind = bone.initialRotation,
        axis = axis,
        sign = sign,
    }
end

---@param c CatRuntime
---@param name string
---@param angle number
local function SetBoneAngle(c, name, angle)
    local b = c.bones[name]
    if b == nil then
        return
    end
    b.node.rotation = b.bind * Quaternion(math.deg(angle) * b.sign, b.axis)
end

---@param root Node
function Cat.Build(root)
    ---@type Model
    local mesh = cache:GetResource("Model", MODEL_PATH)
    ---@type Material
    local material = cache:GetResource("Material", MATERIAL_PATH)
    if mesh == nil or material == nil then
        print("[清馨] 蓝猫模型加载失败")
        return
    end

    -- 把偏白的毛发往蓝灰方向压，融进夜景
    material:SetShaderParameter("MatDiffColor", Variant(Color(0.64, 0.70, 0.84, 1)))
    material:SetShaderParameter("MatSpecColor", Variant(Color(0.06, 0.06, 0.07, 6)))

    local node = root:CreateChild("BlueCat")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")

    local animated = node:CreateComponent("AnimatedModel")
    animated:SetModel(mesh)
    animated.material = material
    animated.castShadows = true

    local bb = mesh.boundingBox
    local s = TARGET_LENGTH / bb.size.x
    node.scale = Vector3(s, s, s)
    local baseY = -bb.min.y * s

    local start = WAYPOINTS[1] --[[@as CatWaypoint]]
    local heading = math.pi * 0.5
    node.position = Vector3(start.x, baseY, start.z)
    node.rotation = Quaternion(math.deg(heading), Vector3.UP)

    local skel = animated:GetSkeleton()
    ---@type table<string, CatBone>
    local bones = {}
    local names = {
        "L_Thigh", "L_Calf", "L_Foot", "R_Thigh", "R_Calf", "R_Foot",
        "L_Upperarm", "L_Forearm", "L_Hand", "R_Upperarm", "R_Forearm", "R_Hand",
        "Spine01", "Spine02", "NeckTwist01", "Head",
    }
    for _, name in ipairs(names) do
        CaptureBone(skel, name, bones)
    end
    local captured = 0
    for _ in pairs(bones) do
        captured = captured + 1
    end
    print(string.format("[清馨] 蓝猫可控骨骼：%d / %d", captured, #names))

    ---@type Sound
    local sound = cache:GetResource("Sound", MEOW_PATH)
    local source = node:CreateComponent("SoundSource")
    source.soundType = SOUND_EFFECT
    source.gain = 0.75

    runtime_ = {
        node = node,
        animatedModel = animated,
        baseY = baseY,
        bones = bones,
        target = 2,
        heading = heading,
        walkPhase = 0.0,
        pauseTimer = 0.0,
        meowTimer = 2.0,
        wasNear = false,
        idleTime = 0.0,
        moveBlend = 0.0,
        lookBlend = 0.0,
        sound = sound,
        source = source,
    }

    print(string.format("[清馨] 蓝猫骨骼已就绪：%d 根", skel.numBones))
    if sound == nil then
        print("[清馨] 喵叫音效加载失败")
    end
end

---@param cameraNode Node
---@param dt number
function Cat.Update(cameraNode, dt)
    local c = runtime_
    if c == nil then
        return
    end

    local playerPos = cameraNode.position
    local pos = c.node.position
    local dx = playerPos.x - pos.x
    local dz = playerPos.z - pos.z
    local distSq = dx * dx + dz * dz
    local near = distSq <= NEAR_DISTANCE * NEAR_DISTANCE
    local moving = false

    c.lookBlend = Approach(c.lookBlend, near and 1.0 or 0.0, 4.0, dt)

    if near then
        c.heading = TurnToward(c.heading, YawTo(dx, dz), TURN_RATE * dt)
        c.idleTime = c.idleTime + dt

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
                pos.x = pos.x + (wx / d) * step
                pos.z = pos.z + (wz / d) * step
                c.walkPhase = c.walkPhase + dt * 9.0
                moving = true
            end
        end
    end

    if DEBUG_WALK then
        c.walkPhase = DEBUG_PHASE
        c.moveBlend = 1.0
        moving = true
        pos.x, pos.z = 9.9, 6.9
        c.heading = math.pi
    else
        c.moveBlend = Approach(c.moveBlend, moving and 1.0 or 0.0, 6.0, dt)
    end

    -- 猫的横向序列步态：左后 → 左前 → 右后 → 右前，四拍错开
    local walk = DEBUG_BIND and 0.0 or c.moveBlend
    local phase = c.walkPhase
    local quarter = math.pi * 0.5
    local pLH = phase
    local pLF = phase + quarter
    local pRH = phase + math.pi
    local pRF = phase + math.pi * 1.5

    -- 关于模型侧向轴旋转：负角度为向前迈
    -- 后腿骨链略短，摆幅单独配平，避免前后腿一快一慢
    local swingHind = 0.45
    local swingFront = 0.32
    ---@param p number
    ---@param amp number
    ---@return number
    local function LegSwing(p, amp)
        return -math.sin(p) * amp * walk
    end
    ---@param p number
    ---@return number
    local function LegLift(p)
        return math.max(0.0, math.sin(p + quarter))
    end

    -- 绑定姿势本身是一步迈开的：把伸得过远的右侧腿收回身下，再叠加步态
    local baseLH, baseRH = 0.0, -0.32
    local baseLF, baseRF = 0.06, 0.42

    SetBoneAngle(c, "L_Thigh", baseLH + LegSwing(pLH, swingHind))
    SetBoneAngle(c, "R_Thigh", baseRH + LegSwing(pRH, swingHind))
    SetBoneAngle(c, "L_Upperarm", baseLF + LegSwing(pLF, swingFront))
    SetBoneAngle(c, "R_Upperarm", baseRF + LegSwing(pRF, swingFront))

    -- 抬腿相屈膝；爪子回正，落脚时贴地
    local kneeHind = 0.35
    local kneeFront = 0.28
    local liftLH = LegLift(pLH)
    local liftLF = LegLift(pLF)
    local liftRH = LegLift(pRH)
    local liftRF = LegLift(pRF)
    SetBoneAngle(c, "L_Calf", liftLH * kneeHind * walk)
    SetBoneAngle(c, "R_Calf", liftRH * kneeHind * walk)
    SetBoneAngle(c, "L_Forearm", liftLF * kneeFront * walk)
    SetBoneAngle(c, "R_Forearm", liftRF * kneeFront * walk)
    SetBoneAngle(c, "L_Foot", -liftLH * kneeHind * 0.55 * walk)
    SetBoneAngle(c, "R_Foot", -liftRH * kneeHind * 0.55 * walk)
    SetBoneAngle(c, "L_Hand", -liftLF * kneeFront * 0.5 * walk)
    SetBoneAngle(c, "R_Hand", -liftRF * kneeFront * 0.5 * walk)

    -- 身体起伏与头部动作
    local bob = math.abs(math.sin(phase)) * 0.006 * walk
    local breathe = math.sin(c.idleTime * 2.2) * 0.006 * c.lookBlend
    c.node.position = Vector3(pos.x, c.baseY + bob + breathe, pos.z)
    c.node.rotation = Quaternion(math.deg(c.heading), Vector3.UP)

    if DEBUG_WALK then
        debugTicks_ = debugTicks_ + 1
        if debugTicks_ % 40 == 0 then
            local thigh = c.bones["L_Thigh"]
            if thigh ~= nil then
                print(string.format("[清馨][DEBUG] phase=%.2f thighW=%.3f rot=(%.2f,%.2f,%.2f)",
                    phase, thigh.node.rotation.w, thigh.node.rotation.x, thigh.node.rotation.y, thigh.node.rotation.z))
            else
                print("[清馨][DEBUG] L_Thigh 未捕获")
            end
        end
    end

    local headNod = math.sin(phase * 2.0) * 0.04 * walk - 0.22 * c.lookBlend
    SetBoneAngle(c, "Head", headNod)
    SetBoneAngle(c, "NeckTwist01", headNod * 0.5)
    SetBoneAngle(c, "Spine01", math.sin(phase) * 0.03 * walk)

    c.wasNear = near
end

return Cat
