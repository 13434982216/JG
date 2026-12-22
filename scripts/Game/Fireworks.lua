-- 店前烟花：CascadeParticle 实例（升空尾迹 → 球形主花 → 金色闪烁余烬）。
-- 同一 .effect 内 Rocket 先爬升 1.15 s，Bloom / Glitter 按延迟炸开；
-- Lua 按发射节奏错峰生成，并在绽放时点亮闪光灯。无音效。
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
---@field pending { x: number, z: number, tint: Color, t: number }[]

---@type FireworkShow|nil
local show_ = nil

local INTERVAL = 1.30
local RISE_TIME = 1.15  -- 与 .effect 内 Rocket 时长 / Bloom 延迟一致

local TINTS = {
    Color(1.0, 0.62, 0.22, 1.0),   -- 琥珀金
    Color(1.0, 0.32, 0.30, 1.0),   -- 暖红
    Color(0.38, 0.80, 1.0, 1.0),   -- 冷蓝
    Color(0.72, 0.48, 1.0, 1.0),   -- 紫罗兰
    Color(0.42, 1.0, 0.62, 1.0),   -- 青绿
    Color(1.0, 0.86, 0.46, 1.0),   -- 香槟
}
-- 店前无地面区域（对面人行道到 z≈18.3 结束），从下方升起
local SPOTS = {
    { x = -6.0, z = 22.0 },
    { x = 0.0, z = 23.0 },
    { x = 6.0, z = 22.0 },
}
local LAUNCH_Y = -2.0  -- 发射器起点在地面以下，粒子从地平线下方升上来

--- 发射一枚：起播粒子实例，登记"绽放时"的闪光回调
---@param show FireworkShow
---@param x number
---@param z number
---@param tint Color
local function Launch(show, x, z, tint)
    local inst = CascadeParticle.SpawnEmitterAtLocation(show.scene, show.system,
        Vector3(x, LAUNCH_Y, z), Quaternion(), Vector3.ONE,
        true, CASCADE_POOL_AUTO_RELEASE, true)
    if inst == nil then
        print("[Fireworks] 生成实例失败")
        return
    end
    inst:SetColorParameter("Tint", tint)
    -- 绽放闪光稍后由 Update 触发
    show.pending[#show.pending + 1] = {
        x = x, z = z, tint = tint, t = 0.0,
    }
end

--- 绽放：点亮闪光灯
---@param show FireworkShow
---@param p { x: number, z: number, tint: Color }
local function Burst(show, p)
    show.flashNode.position = Vector3(0, 5.6, 6.5)
    show.flashLight.color = p.tint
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
        timer = 0.0, next = 0.60, index = 0, flashTimer = 0.0, pending = {},
    }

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
    print("[Fireworks] 店前烟花已布置：人行道发射，升空→绽放→余烬")
end

--- 每帧推进发射节奏与闪光亮度。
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

    -- 升空到顶后触发绽放闪光（与 Bloom 的 emitterDelay 对齐）
    for i = #show.pending, 1, -1 do
        local p = show.pending[i]
        p.t = p.t + dt
        if p.t >= RISE_TIME then
            Burst(show, p)
            table.remove(show.pending, i)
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
