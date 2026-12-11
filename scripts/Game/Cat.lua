-- 会巡逻、看人、睡觉的蓝猫：短腿圆身模型 + 程序化骨骼动画
local Cat = {}

local MEOW_PATH = "audio/sfx/cat_meow.mp3"
local MODEL_PATH = "model/e10ba9bbfc7f427f9e5482ec3ca3c465/Meshes/rig-1-9eb4a631-c169-4a18-8702-a987cb7c1e62.mdl"
local MATERIAL_PATH = "model/e10ba9bbfc7f427f9e5482ec3ca3c465/Materials/rig-1-9eb4a631-c169-4a18-8702-a987cb7c1e62_00_tripo_material_909e9403-b0ad-4751-9158-db9e29e82cc0.xml"

-- 绑定姿势下模型身体朝向比 +Z 偏约 41°（头偏向 -X），节点朝向与摆腿轴都要按这个补偿
local MODEL_YAW_OFFSET = math.rad(41)
local BODY_LATERAL = Quaternion(-math.deg(MODEL_YAW_OFFSET), Vector3.UP) * Vector3(1, 0, 0)

local TARGET_LENGTH = 0.62
local MOVE_SPEED = 0.30
local BED_SPEED = 0.24
local TURN_RATE = 2.4
local NEAR_DISTANCE = 3.6
local MEOW_DISTANCE = 6.0
-- 头部可转到的角度；超出后身体才慢慢跟着转，避免整只猫死板地拧过去
local LOOK_BODY_LIMIT = 0.95
local LOOK_BODY_TURN_SCALE = 0.25
local WAYPOINT_REACH = 0.26
local SLEEP_DISTANCE = 7.0
local SLEEP_AFTER = 12.0
local WAKE_DISTANCE = 3.8

-- 猫窝（Kitchen.BuildPantryCorner 里的 CatBed/CatCushion）
local BED_X, BED_Z = 10.0, 7.52
local BED_TOP = 0.10
local SLEEP_DROP = 0.13
local SLEEP_HEADING = math.pi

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
---@field bindScale Vector3
---@field axisX Vector3
---@field axisUp Vector3

---@class CatRuntime
---@field node Node
---@field animatedModel AnimatedModel
---@field baseY number
---@field bones table<string, CatBone>
---@field state string
---@field target integer
---@field heading number
---@field walkPhase number
---@field animTime number
---@field idleTimer number
---@field awayTimer number
---@field meowTimer number
---@field wakeTimer number
---@field lookTimer number
---@field lookCooldown number
---@field napTimer number
---@field bedVisitCooldown number
---@field bedVisit boolean
---@field moveBlend number
---@field shuffleBlend number
---@field lookBlend number
---@field sleepBlend number
---@field idleBlend number
---@field sound Sound|nil
---@field source SoundSource|nil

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
    local startWp = WAYPOINTS[1] --[[@as CatWaypoint]]
    node.position = Vector3(startWp.x, baseY, startWp.z)
    node.rotation = Quaternion()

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

    local heading = -math.pi * 0.5
    node.rotation = Quaternion(math.deg(heading + MODEL_YAW_OFFSET), Vector3.UP)

    ---@type Sound
    local sound = cache:GetResource("Sound", MEOW_PATH)
    local source = node:CreateComponent("SoundSource")
    source.soundType = SOUND_EFFECT
    source.gain = 1.0

    runtime_ = {
        node = node,
        animatedModel = animated,
        baseY = baseY,
        bones = bones,
        state = "patrol",
        target = 2,
        heading = heading,
        walkPhase = 0.0,
        animTime = 0.0,
        idleTimer = 0.0,
        awayTimer = 0.0,
        meowTimer = 2.0,
        wakeTimer = 0.0,
        lookTimer = 0.0,
        lookCooldown = 0.0,
        napTimer = 0.0,
        bedVisitCooldown = 10.0,
        bedVisit = false,
        moveBlend = 0.0,
        shuffleBlend = 0.0,
        lookBlend = 0.0,
        sleepBlend = 0.0,
        idleBlend = 0.0,
        sound = sound,
        source = source,
    }

    print(string.format("[清馨] 蓝猫骨骼已就绪：%d 根 / %d 根已接管", skel.numBones, #names))
    if sound == nil then
        print("[清馨] 喵叫音效加载失败")
    end
end

---@param c CatRuntime
---@param dt number
---@param dx number
---@param dz number
---@param dist number
---@return boolean, number|nil, number|nil
local function UpdateBehaviour(c, dt, dx, dz, dist)
    local near = dist <= NEAR_DISTANCE
    local far = dist >= SLEEP_DISTANCE
    local moving = false
    local desiredHeading = nil
    local targetDist = nil
    local yawToPlayer = YawTo(dx, dz)

    c.lookCooldown = math.max(0.0, c.lookCooldown - dt)
    c.bedVisitCooldown = math.max(0.0, c.bedVisitCooldown - dt)

    if c.state == "sleep" then
        if dist <= WAKE_DISTANCE then
            c.state = "wake"
            c.wakeTimer = 0.0
            c.awayTimer = 0.0
            print(string.format("[清馨] 蓝猫被吵醒：距离 %.2f", dist))
            Meow(c)
        end
    elseif c.state == "nap" then
        c.napTimer = c.napTimer - dt
        if dist <= WAKE_DISTANCE or c.napTimer <= 0.0 then
            c.state = "wake"
            c.wakeTimer = 0.0
            if dist <= WAKE_DISTANCE then
                print(string.format("[清馨] 蓝猫午睡被打断：距离 %.2f", dist))
                Meow(c)
            else
                print("[清馨] 蓝猫睡醒了")
            end
        end
    elseif c.state == "wake" then
        c.wakeTimer = c.wakeTimer + dt
        if math.abs(ShortestAngle(c.heading, yawToPlayer)) > LOOK_BODY_LIMIT then
            c.heading = TurnToward(c.heading, yawToPlayer, TURN_RATE * 0.5 * dt)
            desiredHeading = yawToPlayer
        end
        targetDist = dist
        if c.wakeTimer >= 0.9 then
            if near and c.lookCooldown <= 0.0 then
                c.state = "look"
                c.lookTimer = 2.5 + math.random() * 2.0
                c.meowTimer = 0.0
            else
                c.state = "patrol"
            end
        end
    else
        -- 看人只持续一小会儿，看够了就继续逛；冷却结束前不会一直盯着
        if c.state == "look" then
            c.lookTimer = c.lookTimer - dt
            if not near then
                c.state = "patrol"
                c.lookCooldown = 3.0 + math.random() * 2.0
            elseif c.lookTimer <= 0.0 then
                c.state = "patrol"
                c.lookCooldown = 7.0 + math.random() * 6.0
            else
                -- 身子停住，主要用头颈看玩家；玩家转到头够不着时才慢慢转身
                if math.abs(ShortestAngle(c.heading, yawToPlayer)) > LOOK_BODY_LIMIT then
                    c.heading = TurnToward(c.heading, yawToPlayer, TURN_RATE * LOOK_BODY_TURN_SCALE * dt)
                    desiredHeading = yawToPlayer
                end
                targetDist = dist
            end
        elseif c.state ~= "goto_bed" and near and c.lookCooldown <= 0.0 then
            c.state = "look"
            c.lookTimer = 2.5 + math.random() * 2.0
            c.meowTimer = 0.0
            c.awayTimer = 0.0
        end

        if c.state == "patrol" or c.state == "idle" then
            if near then
                c.awayTimer = 0.0
            elseif far then
                c.awayTimer = c.awayTimer + dt
                if c.awayTimer >= SLEEP_AFTER then
                    c.state = "goto_bed"
                    c.bedVisit = false
                    print("[清馨] 蓝猫困了，回猫窝")
                end
            else
                c.awayTimer = 0.0
            end
        end

        if c.state == "goto_bed" then
            local bx = BED_X - c.node.position.x
            local bz = BED_Z - c.node.position.z
            local bd = math.sqrt(bx * bx + bz * bz)
            local toBed = YawTo(bx, bz)
            targetDist = bd
            if bd <= 0.20 then
                c.heading = SLEEP_HEADING
                if c.bedVisit then
                    c.state = "nap"
                    c.napTimer = 5.0 + math.random() * 4.0
                    print(string.format("[清馨] 蓝猫到猫窝趴一会儿：%.2f, %.2f", c.node.position.x, c.node.position.z))
                else
                    c.state = "sleep"
                    print(string.format("[清馨] 蓝猫趴下睡觉：%.2f, %.2f", c.node.position.x, c.node.position.z))
                end
            else
                -- 最后 0.6m 一边靠近窝一边转到睡觉朝向，远的时候仍朝窝走，避免在窝外绕圈
                local faceTarget = bd < 0.6 and SLEEP_HEADING or toBed
                c.heading = TurnToward(c.heading, faceTarget, TURN_RATE * dt)
                desiredHeading = toBed
                moving = true
            end
        elseif c.state == "patrol" then
            local wp = WAYPOINTS[c.target] --[[@as CatWaypoint]]
            local wx = wp.x - c.node.position.x
            local wz = wp.z - c.node.position.z
            local wd = math.sqrt(wx * wx + wz * wz)
            if wd <= WAYPOINT_REACH then
                c.target = (c.target % #WAYPOINTS) + 1
                c.idleTimer = 1.0 + math.random() * 1.6
                c.state = "idle"
                -- 走着走着偶尔拐回猫窝趴一会儿
                if c.bedVisitCooldown <= 0.0 and math.random() < 0.28 then
                    c.bedVisitCooldown = 25.0 + math.random() * 20.0
                    c.bedVisit = true
                    c.state = "goto_bed"
                    print("[清馨] 蓝猫溜达回猫窝")
                end
            else
                c.heading = TurnToward(c.heading, YawTo(wx, wz), TURN_RATE * dt)
                desiredHeading = YawTo(wx, wz)
                targetDist = wd
                moving = true
            end
        elseif c.state == "idle" then
            c.idleTimer = c.idleTimer - dt
            if c.idleTimer <= 0.0 then
                c.state = "patrol"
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
        c.walkPhase = c.walkPhase + dt * 7.5 * (0.55 + 0.45 * turnSlow)
    end

    -- 行为权重
    c.moveBlend = Approach(c.moveBlend, moving and 1.0 or 0.0, 6.0, dt)
    c.lookBlend = Approach(c.lookBlend, c.state == "look" and 1.0 or 0.0, 4.0, dt)
    local resting = c.state == "sleep" or c.state == "nap"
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
    local headPitch = -upAngle * 0.78 * c.lookBlend + 0.42 * c.sleepBlend
        + math.sin(phase) * 0.02 * walk
    -- 看人主要靠转头：头多转一些，脖子补一点
    local headYaw = bearing * 0.85 * c.lookBlend + idleSway + 0.72 * c.sleepBlend
    local neckYaw = bearing * 0.35 * c.lookBlend
    local neckPitch = -upAngle * 0.28 * c.lookBlend + 0.34 * c.sleepBlend
    SetBoneAngle2(c, "Head", headPitch, headYaw)
    SetBoneAngle2(c, "NeckTwist01", neckPitch, neckYaw)

    local breathe = math.sin(c.animTime * 2.1) * 0.010 * (1.0 - c.sleepBlend)
    SetBoneAngle(c, "Spine01", breathe * c.idleBlend)
    SetBoneAngle(c, "Spine02", breathe * 0.5)

    -- 走路时身体保持平稳，只让四肢摆动；睡觉/午睡时下沉到垫子上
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
