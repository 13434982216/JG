-- 店前烟花：CascadeParticle 实例（升空尾迹 → 球形主花 → 金色闪烁余烬）。
-- 同一 .effect 内 Rocket 先爬升 1.15 s，Bloom / Glitter 按延迟炸开；
-- Lua 按发射节奏错峰生成，并在"发射 → 绽放"两个时点分别播放对应音效。
-- 音效走 SoundSource3D：近处花在爆点发声，远处炮声压低高频、延迟到达。
local Fireworks = {}

---@class FireworkShow
---@field scene Scene
---@field system CascadeParticleSystem
---@field tints Color[]
---@field spots { x: number, z: number }[]
---@field timer number
---@field next number
---@field index integer
---@field flashNode Node
---@field flashLight Light
---@field flashTimer number
---@field launchSound Sound
---@field crackSound Sound
---@field boomSound Sound
---@field distantSound Sound
---@field nearSource SoundSource3D
---@field crackSource SoundSource3D
---@field distantSource SoundSource3D
---@field pending { x: number, z: number, tint: Color, t: number }[]
---@field distantPending { t: number, delay: number }[]

---@type FireworkShow|nil
local show_ = nil

local INTERVAL = 1.30
local RISE_TIME = 1.15  -- 与 .effect 内 Rocket 时长 / Bloom 延迟一致
local LAUNCH_SOUND = "audio/sfx/firework_launch.wav"   -- "咻"：出膛 + 气流啸叫
local CRACK_SOUND = "audio/sfx/firework_crackle.wav"   -- "啪"：炸开瞬间的尖锐爆裂
local BOOM_SOUND = "audio/sfx/firework_boom.wav"      -- "轰 + 噼里啪啦 + 回声"
local DISTANT_SOUND = "audio/sfx/firework_distant.wav" -- 闷响：远处传来的炮声

local TINTS = {
    Color(1.0, 0.62, 0.22, 1.0),   -- 琥珀金
    Color(1.0, 0.32, 0.30, 1.0),   -- 暖红
    Color(0.38, 0.80, 1.0, 1.0),   -- 冷蓝
    Color(0.72, 0.48, 1.0, 1.0),   -- 紫罗兰
    Color(0.42, 1.0, 0.62, 1.0),   -- 青绿
    Color(1.0, 0.86, 0.46, 1.0),   -- 香槟
}
-- 店正前方低空发射点：平视即可看全，不用抬头
local SPOTS = {
    { x = -3.8, z = 11.6 },
    { x = 0.0, z = 12.6 },
    { x = 3.8, z = 11.4 },
}

---@param src SoundSource3D
---@param s Sound
---@param x number
---@param z number
---@param y number
---@param gain number
---@param pitch number
local function PlayAt(src, s, x, z, y, gain, pitch)
    src:GetNode().position = Vector3(x, y, z)
    src:Play(s, s:GetFrequency() * pitch, gain)
end

--- 发射一枚：起播粒子实例，登记"绽放时"的音效/闪光回调
---@param show FireworkShow
---@param x number
---@param z number
---@param tint Color
local function Launch(show, x, z, tint)
    local inst = CascadeParticle.SpawnEmitterAtLocation(show.scene, show.system,
        Vector3(x, 0.05, z), Quaternion(), Vector3.ONE,
        true, CASCADE_POOL_AUTO_RELEASE, true)
    if inst == nil then
        print("[Fireworks] 生成实例失败")
        return
    end
    inst:SetColorParameter("Tint", tint)
    -- 发射"咚 + 咻"：在地面爆点发声
    if show.launchSound ~= nil then
        local pitch = 0.93 + 0.14 * ((show.index % 3) / 2)
        PlayAt(show.nearSource, show.launchSound, x, z, 0.6, 0.72, pitch)
    end
    -- 绽放音效稍后由 Update 触发（声、光、远炮声各自带传播延迟）
    show.pending[#show.pending + 1] = {
        x = x, z = z, tint = tint, t = 0.0, crinkle = 0.0,
    }
end

--- 绽放：短促"啪" + 低频"轰" + 噼啪余烬，随后远处回声
---@param show FireworkShow
---@param p { x: number, z: number, tint: Color }
local function Burst(show, p)
    if show.crackSound ~= nil then
        PlayAt(show.crackSource, show.crackSound, p.x, p.z, 6.8, 0.85,
            0.94 + 0.14 * ((show.index % 4) / 3))
    end
    if show.boomSound ~= nil then
        PlayAt(show.nearSource, show.boomSound, p.x, p.z, 6.8, 0.80,
            0.96 + 0.10 * ((show.index % 3) / 2))
    end
    show.flashNode.position = Vector3(0, 5.6, 6.5)
    show.flashLight.color = p.tint
    show.flashTimer = 0.95
    -- 远处传来的闷响：约 0.35 s 后从街巷远端到达，声音低沉无高频
    show.distantPending = show.distantPending or {}
    show.distantPending[#show.distantPending + 1] = { t = 0.0, delay = 0.35 }
end

--- 构建店前烟花表演。由 HouseScene.Start 调用一次。
---@param scene Scene
---@param cameraNode Node
function Fireworks.Build(scene, cameraNode)
    local system = cache:GetResource("CascadeParticleSystem", "Effects/Fireworks/Firework.effect")
    if system == nil then
        print("[Fireworks] 未找到 Firework.effect，跳过烟花")
        return
    end
    ---@type FireworkShow
    local show = {
        scene = scene, system = system, tints = TINTS, spots = SPOTS,
        timer = 0.0, next = 0.60, index = 0, flashTimer = 0.0, pending = {},
        distantPending = {},
    }
    show.launchSound = cache:GetResource("Sound", LAUNCH_SOUND)
    show.crackSound = cache:GetResource("Sound", CRACK_SOUND)
    show.boomSound = cache:GetResource("Sound", BOOM_SOUND)
    show.distantSound = cache:GetResource("Sound", DISTANT_SOUND)

    -- 听者挂在相机上；3 个 3D 声源分别负责近处发射/爆响、尖锐炸裂、远处闷响
    audio:SetListener(cameraNode:CreateComponent("SoundListener"))
    local nearNode = scene:CreateChild("FireworkNearAudio")
    local crackNode = scene:CreateChild("FireworkCrackAudio")
    local distNode = scene:CreateChild("FireworkDistantAudio")
    show.nearSource = nearNode:CreateComponent("SoundSource3D") --[[@as SoundSource3D]]
    show.crackSource = crackNode:CreateComponent("SoundSource3D") --[[@as SoundSource3D]]
    show.distantSource = distNode:CreateComponent("SoundSource3D") --[[@as SoundSource3D]]
    show.nearSource:SetDistanceAttenuation(8, 80, 1.4)
    show.crackSource:SetDistanceAttenuation(6, 60, 1.6)
    show.distantSource:SetDistanceAttenuation(20, 160, 1.0)
    -- 远处炮声固定在街巷远端，声音闷、音量小
    show.distantSource:GetNode().position = Vector3(-22, 3.0, -18)

    show.flashNode = scene:CreateChild("FireworkFlash")
    show.flashNode.position = Vector3(0, 5.6, 6.5)
    local light = show.flashNode:CreateComponent("Light")
    light.lightType = LIGHT_POINT
    light.color = Color(1.0, 0.62, 0.22, 1.0)
    light.brightness = 0.0
    light.range = 22.0
    light.castShadows = false
    show.flashLight = light
    show_ = show
    print("[Fireworks] 店前烟花已布置：升空→绽放→余烬、近处爆响 + 远处传来的炮声")
end

--- 每帧推进发射节奏、绽放音效延迟与闪光亮度。
---@param dt number
function Fireworks.Update(dt)
    local show = show_
    if show == nil then
        return
    end
    show.timer = show.timer + dt
    if show.timer >= show.next then
        show.timer = show.timer - show.next
        show.next = INTERVAL
        show.index = show.index + 1
        local spot = show.spots[(show.index - 1) % #show.spots + 1]
        local tint = show.tints[(show.index - 1) % #show.tints + 1]
        Launch(show, spot.x, spot.z, tint)
    end

    -- 升空到顶后触发绽放音（与 Bloom 的 emitterDelay 对齐）
    for i = #show.pending, 1, -1 do
        local p = show.pending[i]
        p.t = p.t + dt
        if p.t >= RISE_TIME then
            Burst(show, p)
            table.remove(show.pending, i)
        end
    end
    -- 远处炮声延迟到达
    for i = #show.distantPending, 1, -1 do
        local q = show.distantPending[i]
        q.t = q.t + dt
        if q.t >= q.delay and show.distantSound ~= nil then
            show.distantSource:Play(show.distantSound, 0, 0.55)
            table.remove(show.distantPending, i)
        end
    end

    if show.flashTimer > 0.0 then
        show.flashTimer = math.max(0.0, show.flashTimer - dt)
        local k = 1.0 - show.flashTimer / 0.95
        show.flashLight.brightness = math.max(0.0, 1.0 - k * 2.2) * 6.0
    else
        show.flashLight.brightness = 0.0
    end
end

return Fireworks
