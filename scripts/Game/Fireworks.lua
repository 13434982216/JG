-- 店前烟花：CascadeParticle 实例（升空尾迹 → 球形主花 → 金色闪烁余烬）。
-- 三个发射器在同一个 .effect 内按延迟依次触发；Lua 只负责定时错峰生成与颜色参数。
-- 烟花在店前马路上空绽放，配合一瞬的点光源闪光，不投影避免视角切换闪烁。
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
---@field boomSound Sound
---@field launchSource SoundSource
---@field boomSource SoundSource

---@type FireworkShow|nil
local show_ = nil

-- 每次绽放的间隔（秒），三个发射点轮转，形成连续但不拥挤的节奏
local INTERVAL = 1.30
-- 音效：升空啸叫与炸开爆响 + 噼啪余烬
local LAUNCH_SOUND = "audio/sfx/firework_launch.wav"
local BOOM_SOUND = "audio/sfx/firework_boom.wav"
local TINTS = {
    Color(1.0, 0.62, 0.22, 1.0),   -- 琥珀金
    Color(1.0, 0.32, 0.30, 1.0),   -- 暖红
    Color(0.38, 0.80, 1.0, 1.0),   -- 冷蓝
    Color(0.72, 0.48, 1.0, 1.0),   -- 紫罗兰
    Color(0.42, 1.0, 0.62, 1.0),   -- 青绿
    Color(1.0, 0.86, 0.46, 1.0),   -- 香槟
}
-- 烟花落点：店前马路对面上空，避开雨棚、电线杆与外摆区
local SPOTS = {
    { x = -3.8, z = 11.6 },
    { x = 0.0, z = 12.6 },
    { x = 3.8, z = 11.4 },
}

--- 生成一朵烟花（带实例颜色参数；对象池自动回收播完的实例）
---@param show FireworkShow
---@param x number
---@param z number
---@param tint Color
local function Launch(show, x, z, tint)
    local inst = CascadeParticle.SpawnEmitterAtLocation(show.scene, show.system,
        Vector3(x, 0.05, z), Quaternion(), Vector3.ONE,
        true, CASCADE_POOL_AUTO_RELEASE, false)
    if inst == nil then
        print("[Fireworks] 生成实例失败")
        return
    end
    -- 升空啸叫，音高按花朵略有变化
    if show.launchSound ~= nil then
        local pitch = 0.92 + 0.16 * ((show.index % 3) / 2)
        show.launchSource:Play(show.launchSound, show.launchSound:GetFrequency() * pitch, 0.42)
    end
    inst:SetColorParameter("Tint", tint)
    inst:Activate(true)
    -- 炸开瞬间播放爆响（尾音自带噼啪余烬）
    if show.boomSound ~= nil then
        local pitch = 0.94 + 0.12 * ((show.index % 4) / 3)
        show.boomSource:Play(show.boomSound, show.boomSound:GetFrequency() * pitch, 0.72)
    end
    -- 绽放瞬间在店前上空给一次柔和补光
    -- 不移动闪光节点：固定在店前上空作为柔和的环境补光，避免把刚绽放的花烧成白团
    show.flashNode.position = Vector3(0, 5.6, 6.5)
    show.flashLight.color = tint
    show.flashTimer = 0.95
end

--- 构建店前烟花表演。由 HouseScene.Start 调用一次。
---@param scene Scene
function Fireworks.Build(scene)
    local system = cache:GetResource("CascadeParticleSystem", "Effects/Fireworks/Firework.effect")
    if system == nil then
        print("[Fireworks] 未找到 Firework.effect，跳过烟花")
        return
    end
    ---@type FireworkShow
    local show = {
        scene = scene, system = system, tints = TINTS, spots = SPOTS,
        timer = 0.0, next = 0.60, index = 0, flashTimer = 0.0,
    }
    -- 用两个常驻 SoundSource 轮换播放（非定位音效，不需要 SoundListener）
    show.launchSound = cache:GetResource("Sound", LAUNCH_SOUND)
    show.boomSound = cache:GetResource("Sound", BOOM_SOUND)
    local launchNode = scene:CreateChild("FireworkLaunchAudio")
    local boomNode = scene:CreateChild("FireworkBoomAudio")
    show.launchSource = launchNode:CreateComponent("SoundSource")
    show.boomSource = boomNode:CreateComponent("SoundSource")
    -- 用强引用挂在场景模块变量里，避免实例节点与闪光节点被 GC
    show.flashNode = scene:CreateChild("FireworkFlash")
    show.flashNode.position = Vector3(0, 8.7, 14.4)
    local light = show.flashNode:CreateComponent("Light")
    light.lightType = LIGHT_POINT
    light.color = Color(1.0, 0.62, 0.22, 1.0)
    light.brightness = 0.0
    light.range = 22.0
    light.castShadows = false
    show.flashLight = light
    show_ = show
    print("[Fireworks] 店前烟花已布置：3 个发射点、6 色轮转、升空与爆响音效")
end

--- 每帧推进绽放节奏与闪光亮度。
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
    if show.flashTimer > 0.0 then
        show.flashTimer = math.max(0.0, show.flashTimer - dt)
        -- 0 → 1.2 s 是闪光窗口，亮度做短促脉冲
        local k = 1.0 - show.flashTimer / 0.95
        local pulse = math.max(0.0, 1.0 - k * 2.2)
        show.flashLight.brightness = pulse * 6.0
    else
        show.flashLight.brightness = 0.0
    end
end

return Fireworks
