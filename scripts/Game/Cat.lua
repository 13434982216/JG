-- 会巡逻、看人、睡觉的蓝猫：短腿圆身模型 + 程序化骨骼动画
local Cat = {}

local MEOW_PATH = "audio/sfx/cat_meow.mp3"
local MODEL_PATH = "model/e10ba9bbfc7f427f9e5482ec3ca3c465/Meshes/rig-1-9eb4a631-c169-4a18-8702-a987cb7c1e62.mdl"
local MATERIAL_PATH = "model/e10ba9bbfc7f427f9e5482ec3ca3c465/Materials/rig-1-9eb4a631-c169-4a18-8702-a987cb7c1e62_00_tripo_material_909e9403-b0ad-4751-9158-db9e29e82cc0.xml"
-- 骨骼猫没有尾巴骨，站姿绑定无法蜷睡；睡觉时单独换上一只蜷成一团的静态猫
local SLEEP_MODEL_PATH = "model/705fb17ffe304228b313101b940c990d/Meshes/705fb17ffe304228b313101b940c990d.mdl"
local SLEEP_MATERIAL_PATH = "model/705fb17ffe304228b313101b940c990d/Materials/705fb17ffe304228b313101b940c990d_00_tripo_material_cd0bc5bb-784b-4e6c-be13-e0e9c588eb03.xml"

-- 绑定姿势下模型身体朝向比 +Z 偏约 41°（头偏向 -X），节点朝向与摆腿轴都要按这个补偿
local MODEL_YAW_OFFSET = math.rad(41)
local BODY_LATERAL = Quaternion(-math.deg(MODEL_YAW_OFFSET), Vector3.UP) * Vector3(1, 0, 0)

local TARGET_LENGTH = 0.62
local MOVE_SPEED = 0.42
local BED_SPEED = 0.34
local TURN_RATE = 2.4
local NEAR_DISTANCE = 3.0
local MEOW_DISTANCE = 6.0
-- 头部可转到的角度；超出后身体才慢慢跟着转，避免整只猫死板地拧过去
local LOOK_BODY_LIMIT = 0.95
local LOOK_BODY_TURN_SCALE = 0.25
local WAYPOINT_REACH = 0.24
local WAKE_DISTANCE = 3.0
local WAKE_TIME = 0.9
-- 平时团在窝里，隔一阵子才出去走一小圈
local REST_MIN, REST_MAX = 80.0, 130.0
local FIRST_REST_MIN, FIRST_REST_MAX = 22.0, 40.0

-- 猫窝（厨房货架底层，对应 Kitchen.BuildPantryCorner 里的钢丝网盆）
local BED_X, BED_Z = 9.0, 7.60
local BED_TOP = 0.10
local SLEEP_DROP = 0.13
local SLEEP_HEADING = math.pi
-- 蜷睡模型在窝里的最大外径、朝向和垫面高度
local SLEEP_MODEL_SIZE = 0.54
local SLEEP_MODEL_YAW = -90.0
local SLEEP_MODEL_BOTTOM = 0.10

---@class CatWaypoint
---@field x number
---@field z number

-- 出窝溜达的路线：从厨房挡板门下穿到餐厅，再原路返回猫窝
---@type CatWaypoint[]
local STROLL_POINTS = {
    { x = 7.2, z = 7.05 },  -- 厨房侧，挡板门前
    { x = 4.9, z = 6.5 },   -- 穿过挡板门进入餐厅
    { x = -1.6, z = 5.4 },  -- 餐厅南侧过道
    { x = -5.35, z = 2.1 }, -- 桌子之间的过道
}

---@class CatBone
---@field node Node
---@field bind Quaternion
---@field bindScale Vector3
---@field axisX Vector3
---@field axisUp Vector3

---@class CatRuntime
---@field node Node
---@field animatedModel AnimatedModel
---@field baseY number
---@field bones table<string, CatBone>
---@field state string
---@field heading number
---@field walkPhase number
---@field animTime number
---@field idleTimer number
---@field restTimer number
---@field meowTimer number
---@field wakeTimer number
---@field wakeNext string
---@field lookTimer number
---@field lookCooldown number
---@field lookFrom string
---@field strollPath CatWaypoint[]
---@field strollIndex integer
---@field moveBlend number
---@field shuffleBlend number
---@field lookBlend number
---@field sleepBlend number
---@field idleBlend number
---@field sound Sound|nil
---@field source SoundSource3D|nil
---@field sleepNode Node|nil
---@field sleepScale number

---@type CatRuntime|nil
local runtime_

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
    c.source:Play(c.sound, c.sound:GetFrequency() * pitch, 1.0)
    print("[清馨] 蓝猫：喵~")
end

--- 绑定姿势下捕获骨骼：local 轴取身体侧向 / 竖直 Y
---@param skel Skeleton
---@param name string
---@param bones table<string, CatBone>
local function CaptureBone(skel, name, bones)
    local bone = skel:GetBone(name)
    if bone == nil or bone.node == nil then
        return
    end
    local wr = bone.node.worldRotation
    bones[name] = {
        node = bone.node,
        bind = bone.initialRotation,
        bindScale = bone.node.scale,
        axisX = (wr:Inverse() * BODY_LATERAL):Normalized(),
        axisUp = (wr:Inverse() * Vector3(0, 1, 0)):Normalized(),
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
    b.node.rotation = b.bind * Quaternion(math.deg(angle), b.axisX)
end

---@param c CatRuntime
---@param name string
---@param pitch number
---@param yaw number
local function SetBoneAngle2(c, name, pitch, yaw)
    local b = c.bones[name]
    if b == nil then
        return
    end
    b.node.rotation = b.bind * Quaternion(math.deg(pitch), b.axisX) * Quaternion(math.deg(yaw), b.axisUp)
end

--- 缩放骨骼长度轴（local Y），把腿收进身体
---@param c CatRuntime
---@param name string
---@param along number
local function SetBoneLength(c, name, along)
    local b = c.bones[name]
    if b == nil then
        return
    end
    b.node.scale = Vector3(b.bindScale.x, b.bindScale.y * along, b.bindScale.z)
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

    -- 偏冷蓝灰，融进夜景
    material:SetShaderParameter("MatDiffColor", Variant(Color(0.74, 0.80, 0.95, 1)))
    material:SetShaderParameter("MatSpecColor", Variant(Color(0.06, 0.06, 0.07, 6)))

    local node = root:CreateChild("BlueCat")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")

    local bb = mesh.boundingBox
    local s = TARGET_LENGTH / bb.size.z
    node.scale = Vector3(s, s, s)
    local baseY = -bb.min.y * s

    local animated = node:CreateComponent("AnimatedModel")
    animated:SetModel(mesh)
    animated.material = material
    animated.castShadows = true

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

    -- 一开始就团在窝里睡觉
    local heading = SLEEP_HEADING
    node.position = Vector3(BED_X, baseY + BED_TOP - SLEEP_DROP, BED_Z)
    node.rotation = Quaternion(math.deg(heading + MODEL_YAW_OFFSET), Vector3.UP)

    ---@type Sound
    local sound = cache:GetResource("Sound", MEOW_PATH)
    local source = node:CreateComponent("SoundSource3D") --[[@as SoundSource3D]]
    if source ~= nil then
        source.soundType = SOUND_EFFECT
        source.gain = 1.0
        -- 近处不衰减、超过 16m 听不见，猫叫从猫所在的位置传出
        source:SetDistanceAttenuation(1.2, 16.0, 1.0)
    end

    -- 蜷睡模型：睡觉时替换站姿骨骼猫，避免尾巴和身体被拧变形
    ---@type Node|nil
    local sleepNode = nil
    local sleepScale = 1.0
    ---@type Model|nil
    local sleepModel = cache:GetResource("Model", SLEEP_MODEL_PATH)
    ---@type Material|nil
    local sleepMaterial = cache:GetResource("Material", SLEEP_MATERIAL_PATH)
    if sleepModel ~= nil and sleepMaterial ~= nil then
        sleepMaterial:SetShaderParameter("Metallic", Variant(0.0))
        sleepMaterial:SetShaderParameter("Roughness", Variant(0.82))
        sleepMaterial:SetShaderParameter("MatDiffColor", Variant(Color(0.92, 0.95, 1.0, 1.0)))
        local sbb = sleepModel.boundingBox
        local widest = math.max(sbb.size.x, sbb.size.z)
        sleepScale = SLEEP_MODEL_SIZE / widest
        sleepNode = root:CreateChild("BlueCatSleep")
        sleepNode:AddTag("NoStaticMerge")
        sleepNode:AddTag("NoCollision")
        sleepNode.scale = Vector3(sleepScale, sleepScale, sleepScale)
        sleepNode.position = Vector3(BED_X, SLEEP_MODEL_BOTTOM - sbb.min.y * sleepScale, BED_Z)
        sleepNode.rotation = Quaternion(SLEEP_MODEL_YAW, Vector3.UP)
        local sleepModelComp = sleepNode:CreateComponent("StaticModel")
        sleepModelComp.model = sleepModel
        sleepModelComp.material = sleepMaterial
        sleepModelComp.castShadows = true
        sleepNode.enabled = false
    else
        print("[清馨] 蜷睡猫模型加载失败")
    end

    runtime_ = {
        node = node,
        animatedModel = animated,
        baseY = baseY,
        bones = bones,
        state = "rest",
        heading = heading,
        walkPhase = 0.0,
        animTime = 0.0,
        idleTimer = 0.0,
        restTimer = FIRST_REST_MIN + math.random() * (FIRST_REST_MAX - FIRST_REST_MIN),
        meowTimer = 0.0,
        wakeTimer = 0.0,
        wakeNext = "look",
        lookTimer = 0.0,
        lookCooldown = 0.0,
        lookFrom = "rest",
        strollPath = {},
        strollIndex = 1,
        moveBlend = 0.0,
        shuffleBlend = 0.0,
        lookBlend = 0.0,
        sleepBlend = 1.0,
        idleBlend = 0.0,
        sound = sound,
        source = source,
        sleepNode = sleepNode,
        sleepScale = sleepScale,
    }

    print(string.format("[清馨] 蓝猫骨骼已就绪：%d 根 / %d 根已接管", skel.numBones, #names))
    if sound == nil then
        print("[清馨] 喵叫音效加载失败")
    end
end

--- 出窝路线：走到第 2 或第 3 个点，再原路返回
---@return CatWaypoint[]
local function BuildStrollPath()
    local count = 2 + math.random(0, 1)
    local path = {}
    for i = 1, count do
        path[#path + 1] = STROLL_POINTS[i]
    end
    for i = count - 1, 1, -1 do
        path[#path + 1] = STROLL_POINTS[i]
    end
    return path
end

---@param c CatRuntime
---@param dt number
---@param dx number
---@param dz number
---@param dist number
---@return boolean, number|nil, number|nil
local function UpdateBehaviour(c, dt, dx, dz, dist)
    local near = dist <= NEAR_DISTANCE
    local moving = false
    local desiredHeading = nil
    local targetDist = nil
    local yawToPlayer = YawTo(dx, dz)

    c.lookCooldown = math.max(0.0, c.lookCooldown - dt)

    if c.state == "rest" then
        targetDist = dist
        if dist <= WAKE_DISTANCE and c.lookCooldown <= 0.0 then
            c.state = "wake"
            c.wakeTimer = 0.0
            c.wakeNext = "look"
            print(string.format("[清馨] 蓝猫被走近的玩家弄醒：距离 %.2f", dist))
            Meow(c)
        elseif c.restTimer > 0.0 then
            c.restTimer = c.restTimer - dt
            if c.restTimer <= 0.0 then
                c.state = "wake"
                c.wakeTimer = 0.0
                c.wakeNext = "stroll"
                print("[清馨] 蓝猫伸个懒腰，出去走走")
            end
        end
    elseif c.state == "wake" then
        c.wakeTimer = c.wakeTimer + dt
        if math.abs(ShortestAngle(c.heading, yawToPlayer)) > LOOK_BODY_LIMIT then
            c.heading = TurnToward(c.heading, yawToPlayer, TURN_RATE * 0.5 * dt)
            desiredHeading = yawToPlayer
        end
        targetDist = dist
        if c.wakeTimer >= WAKE_TIME then
            if c.wakeNext == "look" then
                c.state = "look"
                c.lookTimer = 2.5 + math.random() * 1.5
                c.meowTimer = 0.8 + math.random()
                c.lookFrom = "rest"
            else
                c.state = "stroll"
                c.strollPath = BuildStrollPath()
                c.strollIndex = 1
                c.lookCooldown = 4.0 + math.random() * 3.0
            end
        end
    elseif c.state == "look" then
        c.lookTimer = c.lookTimer - dt
        if dist > NEAR_DISTANCE + 1.2 or c.lookTimer <= 0.0 then
            c.lookCooldown = 8.0 + math.random() * 6.0
            if c.lookFrom == "rest" then
                c.state = "rest"
            elseif c.strollIndex <= #c.strollPath then
                c.state = "stroll"
            else
                c.state = "goto_bed"
            end
        else
            -- 身子停住，主要用头颈看玩家；玩家转到头够不着时才慢慢转身
            if math.abs(ShortestAngle(c.heading, yawToPlayer)) > LOOK_BODY_LIMIT then
                c.heading = TurnToward(c.heading, yawToPlayer, TURN_RATE * LOOK_BODY_TURN_SCALE * dt)
                desiredHeading = yawToPlayer
            end
            targetDist = dist
        end
    else
        -- 溜达途中被玩家吸引，停下来看一看
        if (c.state == "stroll" or c.state == "idle") and near and c.lookCooldown <= 0.0 then
            c.state = "look"
            c.lookTimer = 2.5 + math.random() * 2.0
            c.meowTimer = 0.0
            c.lookFrom = "stroll"
            c.idleTimer = 0.0
        elseif c.state == "stroll" then
            local wp = c.strollPath[c.strollIndex]
            if wp == nil then
                c.state = "goto_bed"
            else
                local wx = wp.x - c.node.position.x
                local wz = wp.z - c.node.position.z
                local wd = math.sqrt(wx * wx + wz * wz)
                if wd <= WAYPOINT_REACH then
                    c.strollIndex = c.strollIndex + 1
                    c.state = "idle"
                    c.idleTimer = 0.7 + math.random() * 0.9
                    if c.strollIndex > #c.strollPath then
                        c.state = "goto_bed"
                    end
                else
                    c.heading = TurnToward(c.heading, YawTo(wx, wz), TURN_RATE * dt)
                    desiredHeading = YawTo(wx, wz)
                    targetDist = wd
                    moving = true
                end
            end
        elseif c.state == "idle" then
            c.idleTimer = c.idleTimer - dt
            if c.idleTimer <= 0.0 then
                c.state = "stroll"
            end
        end

        if c.state == "goto_bed" then
            local bx = BED_X - c.node.position.x
            local bz = BED_Z - c.node.position.z
            local bd = math.sqrt(bx * bx + bz * bz)
            local toBed = YawTo(bx, bz)
            targetDist = bd
            if bd <= 0.16 then
                c.heading = SLEEP_HEADING
                c.state = "rest"
                c.restTimer = REST_MIN + math.random() * (REST_MAX - REST_MIN)
                c.lookCooldown = 4.0
                print(string.format("[清馨] 蓝猫回窝趴下：%.2f, %.2f", c.node.position.x, c.node.position.z))
            else
                -- 最后 0.6m 一边靠近窝一边转到睡觉朝向，远的时候仍朝窝走，避免在窝外绕圈
                local faceTarget = bd < 0.6 and SLEEP_HEADING or toBed
                c.heading = TurnToward(c.heading, faceTarget, TURN_RATE * dt)
                desiredHeading = toBed
                moving = true
            end
        end
    end

    return moving, desiredHeading, targetDist
end

---@param cameraNode Node
---@param dt number
function Cat.Update(cameraNode, dt)
    local c = runtime_
    if c == nil then
        return
    end

    local pos = c.node.position
    local playerPos = cameraNode.position
    local dx = playerPos.x - pos.x
    local dz = playerPos.z - pos.z
    local dist = math.sqrt(dx * dx + dz * dz)
    local near = dist <= NEAR_DISTANCE

    c.animTime = c.animTime + dt

    local moving, desiredHeading, targetDist = UpdateBehaviour(c, dt, dx, dz, dist)

    local x, z = pos.x, pos.z
    local speed = c.state == "goto_bed" and BED_SPEED or MOVE_SPEED
    if moving then
        local turnSlow = 1.0
        if desiredHeading ~= nil then
            turnSlow = math.max(0.30, math.cos(ShortestAngle(c.heading, desiredHeading)))
        end
        if c.state == "goto_bed" and targetDist ~= nil then
            -- 接近猫窝时稍微减速，趴下更自然
            speed = speed * math.min(1.0, targetDist / 0.15)
        end
        local step = speed * dt * turnSlow
        if targetDist ~= nil then
            step = math.min(step, targetDist)
        end
        -- 沿当前朝向迈步，转身时走出弧线，而不是原地平移；
        -- 回窝最后一段朝窝点移动，身体可以同时转成睡觉朝向
        local moveHeading = c.heading
        if c.state == "goto_bed" and desiredHeading ~= nil and targetDist ~= nil and targetDist < 0.6 then
            moveHeading = desiredHeading
        end
        x = x + math.sin(moveHeading) * step
        z = z + math.cos(moveHeading) * step
        c.walkPhase = c.walkPhase + dt * 7.5 * (0.55 + 0.45 * turnSlow) * (speed / MOVE_SPEED)
    end

    -- 行为权重
    c.moveBlend = Approach(c.moveBlend, moving and 1.0 or 0.0, 6.0, dt)
    c.lookBlend = Approach(c.lookBlend, c.state == "look" and 1.0 or 0.0, 4.0, dt)
    local resting = c.state == "rest"
    -- 睡觉时换成蜷睡模型，醒来换回站姿骨骼猫
    if c.sleepNode ~= nil then
        c.animatedModel.enabled = not resting
        c.sleepNode.enabled = resting
        if resting then
            local breathe = 1.0 + math.sin(c.animTime * 1.5) * 0.006
            local s = c.sleepScale
            c.sleepNode.scale = Vector3(s * breathe, s * (1.0 + (breathe - 1.0) * 0.5), s * breathe)
        end
    end
    c.sleepBlend = Approach(c.sleepBlend, resting and 1.0 or 0.0, 1.2, dt)
    local idleTarget = (not moving and not resting and c.state ~= "look") and 1.0 or 0.0
    c.idleBlend = Approach(c.idleBlend, idleTarget, 3.0, dt)

    -- 只有身体真的要转（玩家超出头部活动范围）时才迈碎步
    local turnErr = math.abs(ShortestAngle(c.heading, YawTo(dx, dz)))
    local shuffling = (c.state == "look" or c.state == "wake") and desiredHeading ~= nil
        and not moving and turnErr > 0.18 and dist > 0.7
    c.shuffleBlend = Approach(c.shuffleBlend, shuffling and 1.0 or 0.0, 5.0, dt)
    if shuffling then
        c.walkPhase = c.walkPhase + dt * 7.5
    end

    -- 靠近时定期喵一声
    if c.state == "look" and near then
        c.meowTimer = c.meowTimer - dt
        if c.meowTimer <= 0.0 then
            if dist <= MEOW_DISTANCE then
                Meow(c)
            end
            c.meowTimer = 5.0 + math.random() * 3.5
        end
    end

    -- 步态：猫的横向序列，左后 → 左前 → 右后 → 右前
    local walk = math.max(c.moveBlend, c.shuffleBlend * 0.55)
    local phase = c.walkPhase
    local quarter = math.pi * 0.5
    local pLH = phase
    local pLF = phase + quarter
    local pRH = phase + math.pi
    local pRF = phase + math.pi * 1.5

    ---@param p number
    ---@param amp number
    ---@return number
    local function Swing(p, amp)
        return -math.sin(p) * amp * walk
    end

    local liftLH = math.max(0.0, math.sin(pLH))
    local liftLF = math.max(0.0, math.sin(pLF))
    local liftRH = math.max(0.0, math.sin(pRH))
    local liftRF = math.max(0.0, math.sin(pRF))

    -- 后腿的 Thigh 骨骼错位且带着一大块臀部蒙皮权重，摆大腿会把整个后半身带起来；
    -- 改用 Calf 做前后摆动，既能看见迈腿，后半身也能保持平稳。
    local swingHind = 0.30
    local hindFoot = 0.14
    local swingFront = 0.23
    SetBoneAngle(c, "L_Thigh", 0)
    SetBoneAngle(c, "R_Thigh", 0)
    SetBoneAngle(c, "L_Calf", Swing(pLH, swingHind))
    SetBoneAngle(c, "R_Calf", Swing(pRH, swingHind))
    SetBoneAngle(c, "L_Foot", -Swing(pLH, hindFoot) - liftLH * 0.10 * walk)
    SetBoneAngle(c, "R_Foot", -Swing(pRH, hindFoot) - liftRH * 0.10 * walk)
    SetBoneAngle(c, "L_Upperarm", Swing(pLF, swingFront))
    SetBoneAngle(c, "R_Upperarm", Swing(pRF, swingFront))

    -- 前腿屈膝，爪子回正保持贴地
    local kneeFront = 0.33
    SetBoneAngle(c, "L_Forearm", liftLF * kneeFront * walk)
    SetBoneAngle(c, "R_Forearm", liftRF * kneeFront * walk)
    SetBoneAngle(c, "L_Hand", -liftLF * kneeFront * 0.40 * walk)
    SetBoneAngle(c, "R_Hand", -liftRF * kneeFront * 0.40 * walk)

    -- 睡觉时把四条腿收进身体
    local legScale = 1.0 - 0.84 * c.sleepBlend
    SetBoneLength(c, "L_Thigh", legScale)
    SetBoneLength(c, "R_Thigh", legScale)
    SetBoneLength(c, "L_Upperarm", legScale)
    SetBoneLength(c, "R_Upperarm", legScale)

    -- 抬头看玩家
    local upAngle = 0.0
    if c.lookBlend > 0.001 then
        local headY = pos.y + 0.36
        upAngle = math.atan2(playerPos.y - headY, math.max(0.7, dist))
        upAngle = math.min(math.max(upAngle, 0.0), 1.0)
    end
    local bearing = ShortestAngle(c.heading, YawTo(dx, dz))
    bearing = math.min(math.max(bearing, -1.0), 1.0)
    local idleSway = math.sin(c.animTime * 0.9) * 0.07 * c.idleBlend
    local headPitch = -upAngle * 0.78 * c.lookBlend + 0.50 * c.sleepBlend
        + math.sin(phase) * 0.02 * walk
    -- 看人主要靠转头；睡着时把头埋向身侧，团成一团
    local headYaw = bearing * 0.85 * c.lookBlend + idleSway + 0.98 * c.sleepBlend
    local neckYaw = bearing * 0.35 * c.lookBlend + 0.22 * c.sleepBlend
    local neckPitch = -upAngle * 0.28 * c.lookBlend + 0.36 * c.sleepBlend
    SetBoneAngle2(c, "Head", headPitch, headYaw)
    SetBoneAngle2(c, "NeckTwist01", neckPitch, neckYaw)

    local breathe = math.sin(c.animTime * 2.1) * 0.010 * (1.0 - c.sleepBlend)
    -- 睡着时脊柱微微侧弯，配合收起的四肢把身体团起来
    SetBoneAngle2(c, "Spine01", breathe * c.idleBlend, 0.10 * c.sleepBlend)
    SetBoneAngle2(c, "Spine02", breathe * 0.5, 0.15 * c.sleepBlend)

    -- 走路时身体保持平稳，只让四肢摆动；睡觉时下沉到垫子上
    if resting then
        x, z = BED_X, BED_Z
    end
    local slowBreath = math.sin(c.animTime * 1.1) * 0.004 * c.sleepBlend
    local y = c.baseY + slowBreath
        - SLEEP_DROP * c.sleepBlend + BED_TOP * c.sleepBlend

    c.node.position = Vector3(x, y, z)
    c.node.rotation = Quaternion(math.deg(c.heading + MODEL_YAW_OFFSET), Vector3.UP)
end

return Cat
