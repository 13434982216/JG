-- Game/RainWeather.lua
-- 雨夜天气与纯净立体声学系统：
--   视觉：CascadeParticle 3D 近中远斜雨丝（世界空间室内/后厨/雨棚/庭院伞精准遮挡 + 街灯暖冷染色）
--         + 室外地面落雨微溅水花 + 路面积水三层雨滴涟漪联动 + 夜空雨云/雨雾 + 远空偶发微闪。
--   声学：基于 SoundSynth.Define 定制 44.1kHz 双声道 ASMR 级纯净雨夜声景（OnePole + 低 Q 滚降，
--         零单样本脉冲爆豆、零高 Q 金属共振/口哨啸叫、零运行时滤镜改频拉链杂音、首尾无缝循环），
--         并随玩家进出店门与自动门开合度在室内闷雨与室外清雨之间丝滑交叉淡化。
local SoundSynth = require("urhox-libs/Audio/SoundSynth")
local SoundPlayer = require("urhox-libs/Audio/SoundPlayer")

local RainWeather = {}

---@class RainWeatherOpts
---@field zone Zone|nil
---@field skyMaterial Material|nil
---@field moonLight Light|nil
---@field puddleMaterial Material|nil
---@field cameraNode Node|nil

local TWO_PI = math.pi * 2.0
local CUSTOM_DEFINED = false

local enabled_ = true
local weather_ = 0.84          -- 当前雨势（0 晴夜 ~ 1 丰沛夜雨）
local targetWeather_ = 0.84
local clock_ = 0.0

-- 场景联动引用
---@type Zone|nil
local zone_
---@type Material|nil
local skyMaterial_
---@type Light|nil
local moonLight_
---@type Material|nil
local puddleMaterial_
---@type Node|nil
local cameraNode_

-- 粒子系统引用
---@type CascadeParticleSystemInstance|nil
local rainInstance_
---@type Node|nil
local rainNode_
---@type Material|nil
local rainMaterial_
---@type CascadeParticleSystemInstance|nil
local splashInstance_
---@type Node|nil
local splashNode_
---@type Material|nil
local splashMaterial_

-- 音频循环句柄（双轨纯净交叉淡化，无运行时动态滤镜拉链噪）
local audioReady_ = false
---@type SoundPlayerLoop|nil
local outdoorLoop_
---@type SoundPlayerLoop|nil
local indoorLoop_

-- 平滑后的声学空间状态
local smoothOutdoor_ = 0.06
local smoothIndoor_ = 0.94
local mainRoofY_ = 6.08
local stairRoofY_ = 0.0

-- 远空微闪与声速延迟滚雷
local lightningTimer_ = 22.0
local flashAge_ = 99.0
local flashLevel_ = 0.0
local pendingThunder_ = -1.0
local rngSeed_ = 20261225

-- 晴夜与雨夜基础氛围参数
local BASE_MOON_BRIGHT = 0.34
local CLEAR_FOG_COLOR = Color(0.07, 0.09, 0.17, 1.0)
local RAIN_FOG_COLOR  = Color(0.055, 0.078, 0.145, 1.0)

---@return number
local function NextRand()
    rngSeed_ = (rngSeed_ * 48271) % 2147483647
    return rngSeed_ / 2147483647
end

---@param a number
---@param b number
---@param t number
---@return number
local function Lerp(a, b, t)
    return a + (b - a) * t
end

---@param a Color
---@param b Color
---@param t number
---@return Color
local function LerpColor(a, b, t)
    return Color(
        a.r + (b.r - a.r) * t,
        a.g + (b.g - a.g) * t,
        a.b + (b.b - a.b) * t,
        1.0
    )
end

---@param v number
---@param lo number
---@param hi number
---@return number
local function Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

--- 定义定制的 44.1kHz 纯净 ASMR 雨夜声景（零高频白噪刺耳、零爆豆脉冲、零高 Q 共振啸叫）
local function DefineCleanRainSounds()
    if CUSTOM_DEFINED then
        return
    end
    CUSTOM_DEFINED = true

    -- 1. 室外纯净夜雨：温暖粉红雨幕底托 + 柔润中频细雨 + 极克制柔和雨滴，44.1kHz 立体声 8 秒无缝循环
    SoundSynth.Define("cozy_rain_outdoor", {
        sampleRate = 44100,
        peak = 0.42,
        loop = true,
        build = function(ctx)
            local T = ctx.toolbox
            local sr = ctx.sampleRate
            local seconds = 8.0
            local overlap = 0.65

            ---@param rng RandomGenerator
            ---@param phase number
            local function BuildChannel(rng, phase)
                -- 层 A：温暖厚实雨幕底托（一阶平滑滚降，如绸缎般柔和）
                local bed = T.NoiseLoop(sr, seconds, rng, function(buf)
                    buf:OnePole(320):OnePole(620):Biquad(BIQUAD_HIGHPASS, 85, 0.707)
                end, overlap)
                coroutine.yield()

                -- 层 B：中频均匀落雨纱（干净宽带，无共振尖峰）
                local mid = T.NoiseLoop(sr, seconds, rng, function(buf)
                    buf:OnePole(1350)
                        :Biquad(BIQUAD_HIGHPASS, 340, 0.65)
                        :Biquad(BIQUAD_LOWPASS, 2400, 0.65)
                end, overlap)
                coroutine.yield()

                -- 层 C：轻柔室外雨丝空气感（严格切掉 >4.5kHz 刺耳嘶嘶白噪）
                local air = T.NoiseLoop(sr, seconds, rng, function(buf)
                    buf:Biquad(BIQUAD_HIGHPASS, 1500, 0.65)
                        :Biquad(BIQUAD_LOWPASS, 4200, 0.65)
                        :OnePole(3200)
                end, overlap)
                coroutine.yield()

                -- 层 D：柔和自然雨滴水花（6~16ms 长柔颗粒 + 末端等功率无缝淡化，杜绝咔哒爆豆与循环接缝）
                local drops = AudioBuffer(sr, seconds + overlap):AddGrains(rng, 450, {
                    from = 0.02,
                    to = seconds + overlap - 0.04,
                    minLength = 0.006,
                    maxLength = 0.016,
                    minGain = 0.15,
                    maxGain = 0.62,
                    gainCurve = 2.4,
                    decay = 4.2,
                })
                drops:OnePole(1900)
                    :Biquad(BIQUAD_HIGHPASS, 450, 0.65)
                    :Biquad(BIQUAD_LOWPASS, 2400, 0.65)
                drops = drops:LoopCrossfade(seconds, true)
                coroutine.yield()

                local out = AudioBuffer(sr, seconds)
                    :Mix(bed, 0, 0.95)
                    :Mix(mid, 0, 0.62)
                    :Mix(air, 0, 0.15)
                    :Mix(drops, 0, 0.14)

                -- 1 个整数周期的极轻微呼吸起伏，自然不死板且首尾严格连续
                local breath = AudioBuffer(sr, seconds):Time()
                    :Multiply(TWO_PI / seconds):Add(phase):Sin():Multiply(0.06):Add(0.94)
                return out:Multiply(breath):SoftClip(1.05)
            end

            local left = BuildChannel(RandomGenerator(math.floor(ctx.rng:Next() * 1e9)), 0.0)
            local right = BuildChannel(RandomGenerator(math.floor(ctx.rng:Next() * 1e9)), 1.9)
            return { left, right }
        end,
    })

    -- 2. 室内温暖隔音雨声：隔着玻璃窗与木吊顶听到的低沉治愈雨声，44.1kHz 立体声 8 秒无缝循环
    SoundSynth.Define("cozy_rain_indoor", {
        sampleRate = 44100,
        peak = 0.36,
        loop = true,
        build = function(ctx)
            local T = ctx.toolbox
            local sr = ctx.sampleRate
            local seconds = 8.0
            local overlap = 0.65

            ---@param rng RandomGenerator
            ---@param phase number
            local function BuildChannel(rng, phase)
                -- 温暖低频隔音雨幕（>720Hz 平滑滚降，丝滑治愈零杂音）
                local muffle = T.NoiseLoop(sr, seconds, rng, function(buf)
                    buf:OnePole(230):OnePole(460)
                        :Biquad(BIQUAD_HIGHPASS, 65, 0.707)
                        :Biquad(BIQUAD_LOWPASS, 720, 0.65)
                end, overlap)
                coroutine.yield()

                -- 极柔和的隔窗/屋檐雨滴微响（10~22ms 柔颗粒 + 等功率无缝淡化，无金属尖啸与接缝）
                local taps = AudioBuffer(sr, seconds + overlap):AddGrains(rng, 240, {
                    from = 0.02,
                    to = seconds + overlap - 0.04,
                    minLength = 0.010,
                    maxLength = 0.022,
                    minGain = 0.14,
                    maxGain = 0.50,
                    gainCurve = 2.6,
                    decay = 4.5,
                })
                taps:OnePole(640)
                    :Biquad(BIQUAD_HIGHPASS, 160, 0.65)
                    :Biquad(BIQUAD_LOWPASS, 920, 0.65)
                taps = taps:LoopCrossfade(seconds, true)
                coroutine.yield()

                local out = AudioBuffer(sr, seconds)
                    :Mix(muffle, 0, 1.0)
                    :Mix(taps, 0, 0.16)

                local breath = AudioBuffer(sr, seconds):Time()
                    :Multiply(TWO_PI / seconds):Add(phase):Sin():Multiply(0.05):Add(0.95)
                return out:Multiply(breath):SoftClip(1.02)
            end

            local left = BuildChannel(RandomGenerator(math.floor(ctx.rng:Next() * 1e9)), 0.7)
            local right = BuildChannel(RandomGenerator(math.floor(ctx.rng:Next() * 1e9)), 2.8)
            return { left, right }
        end,
    })

    -- 3. 温柔低沉远雷：纯净 40~220Hz 低频滚过，彻底滤净高频沙沙噪，不吓人
    SoundSynth.Define("cozy_thunder", {
        sampleRate = 44100,
        variants = 2,
        peak = 0.52,
        fadeIn = 0.06,
        fadeOut = 0.35,
        build = function(ctx)
            local T = ctx.toolbox
            local sr = ctx.sampleRate
            local seconds = 5.4
            local roar = T.Noise(sr, seconds, ctx.rng)
            coroutine.yield()
            roar:OnePole(190)
                :Biquad(BIQUAD_LOWPASS, 230, 0.65)
                :Biquad(BIQUAD_HIGHPASS, 38, 0.707)
            coroutine.yield()

            local time = AudioBuffer(sr, seconds):Time()
            local swells = AudioBuffer(sr, seconds):Fill(0.18)
            for _ = 1, 6 do
                local at = ctx.rng:Range(0.15, 2.8)
                local width = ctx.rng:Range(0.24, 0.60)
                local gain = ctx.rng:Range(0.42, 0.92)
                swells:Add(time:Clone():Add(-at):Multiply(1.0 / width):Pow(2):Multiply(-1.0):Exp():Multiply(gain))
            end
            roar:Multiply(swells):Decay(1.75, 0.14)
            return roar:SoftClip(1.05)
        end,
    })
end

--- 根据玩家位置（含楼层高度与观景阳台）与自动门开合度，返回室外清雨与室内闷雨的目标权重
---@param px number
---@param pz number
---@param doorOpen number
---@param py? number
---@return number outdoorMix
---@return number indoorMix
local function EvalAcoustics(px, pz, doorOpen, py)
    local fy = py or 0.57
    local inMainShop = (px > -6.32 and px < 6.32 and pz > -10.10 and pz <= 3.76)
    local inKitchen  = (fy < 2.2 and px >= 6.10 and px < 12.15 and pz > -10.24 and pz < -4.08)
    local inStairTower = (stairRoofY_ > 0.5 and px >= -8.98 and px <= -6.40 and pz >= -10.88 and pz <= -4.10)

    if inStairTower then
        -- 全景玻璃楼梯塔内：大面积雨夜观景玻璃窗，隔音温润但带一缕敲窗雨丝清亮感
        return 0.22, 0.88
    end

    if inMainShop or inKitchen then
        if fy > 2.2 then
            -- 2F~4F 楼上包厢：临大落地窗，隔音温柔惬意
            local nearFront = 1.0 - Clamp((3.6 - pz) / 4.2, 0.0, 1.0)
            return Clamp(0.10 + nearFront * 0.16, 0.08, 0.30), 0.94
        end
        -- 1F 室内：温暖隔音雨声主导；靠近正在滑开的自动玻璃门时，室外清雨平滑涌入
        local dx = px
        local dz = pz - 3.74
        local doorDist = math.sqrt(dx * dx + dz * dz)
        local nearDoor = 1.0 - Clamp(doorDist / 5.5, 0.0, 1.0)
        local doorLeak = Clamp(doorOpen, 0.0, 1.0) * nearDoor * nearDoor
        local nearWindow = inMainShop and (1.0 - Clamp((3.4 - pz) / 3.8, 0.0, 1.0)) * 0.12 or 0.0
        local outdoorMix = Clamp(0.05 + nearWindow + 0.58 * doorLeak, 0.04, 0.68)
        local indoorMix  = Clamp(0.96 - 0.38 * doorLeak, 0.45, 1.0)
        return outdoorMix, indoorMix
    end

    -- 2F~4F 室外观景露台（带防雨檐遮蔽，清透高空雨声）
    if fy > 2.2 and px > -5.4 and px < 5.4 and pz > 3.60 and pz < 5.30 then
        return 0.86, 0.32
    end

    -- 室外：雨棚或两把红白庭院伞下，略带遮蔽温润感
    local underAwning = (px > -6.85 and px < 6.85 and pz > 3.65 and pz < 4.86)
    local dLeftUmb = math.sqrt((px + 3.20) * (px + 3.20) + (pz - 5.95) * (pz - 5.95))
    local dRightUmb = math.sqrt((px - 3.25) * (px - 3.25) + (pz - 6.05) * (pz - 6.05))
    if underAwning or dLeftUmb < 1.18 or dRightUmb < 1.18 then
        return 0.78, 0.42
    end

    -- 室外露天街道：清透立体室外夜雨
    return 1.00, 0.08
end

--- 搭建纯净立体雨夜音效（双轨无缝交叉淡化，彻底告别动态滤镜杂音与尖锐金属共振）
---@param scene Scene
local function SetupAudio(scene)
    if audio == nil then
        return
    end
    if cameraNode_ ~= nil then
        local listener = cameraNode_:GetComponent("SoundListener") --[[@as SoundListener|nil]]
        if listener == nil then
            listener = cameraNode_:CreateComponent("SoundListener") --[[@as SoundListener]]
        end
        audio:SetListener(listener)
    end

    DefineCleanRainSounds()

    -- 分帧后台合成 44.1kHz 纯净立体声雨夜音轨，零卡顿、零重采样毛刺
    SoundSynth.Prepare({ "cozy_rain_outdoor", "cozy_rain_indoor", "cozy_thunder" })

    SoundPlayer.Init({
        scene = scene,
        voices = { RainAmbient = 3 },
        seed = 20261225,
    })

    SoundPlayer.Register("cozy_rain_outdoor", { bus = "RainAmbient", gain = 1.0 })
    SoundPlayer.Register("cozy_rain_indoor",  { bus = "RainAmbient", gain = 1.0 })
    SoundPlayer.Register("cozy_thunder", {
        bus = "RainAmbient",
        max = 2,
        priority = 2,
        gain = 0.75,
        pitchJitter = 0.05,
        gainJitter = 0.10,
        wait = 4.0,
    })

    outdoorLoop_ = SoundPlayer.Loop("cozy_rain_outdoor", { gain = 0.02, smoothing = 2.6 })
    indoorLoop_  = SoundPlayer.Loop("cozy_rain_indoor",  { gain = 0.24, smoothing = 2.6 })
    audioReady_ = true
    print("[RainWeather] 纯净 44.1kHz 立体声雨夜音效已就绪（室外柔雨 / 室内隔音闷雨 / 低沉远雷 + 自动门交叉淡化）")
end

--- 生成 3D 雨丝与地面落雨溅水花粒子实例
---@param scene Scene
local function SetupParticles(scene)
    local rainSys = cache:GetResource("CascadeParticleSystem", "Effects/Rain/Rain.effect") --[[@as CascadeParticleSystem|nil]]
    rainMaterial_ = cache:GetResource("Material", "Effects/Rain/Rain.material") --[[@as Material|nil]]
    if rainSys ~= nil then
        rainInstance_ = CascadeParticle.SpawnEmitterAtLocation(scene, rainSys,
            Vector3(0.0, 10.0, 4.0), Quaternion(), Vector3.ONE, false)
        if rainInstance_ ~= nil then
            rainNode_ = rainInstance_:GetNode()
            rainInstance_:SetFloatParameter("Rain", weather_)
        end
    else
        print("[RainWeather] WARNING: Effects/Rain/Rain.effect 加载失败")
    end

    local splashSys = cache:GetResource("CascadeParticleSystem", "Effects/Rain/RainSplash.effect") --[[@as CascadeParticleSystem|nil]]
    splashMaterial_ = cache:GetResource("Material", "Effects/Rain/RainSplash.material") --[[@as Material|nil]]
    if splashSys ~= nil then
        splashInstance_ = CascadeParticle.SpawnEmitterAtLocation(scene, splashSys,
            Vector3(0.0, 0.02, 6.0), Quaternion(), Vector3.ONE, false)
        if splashInstance_ ~= nil then
            splashNode_ = splashInstance_:GetNode()
            splashInstance_:SetFloatParameter("Rain", weather_)
        end
    else
        print("[RainWeather] WARNING: Effects/Rain/RainSplash.effect 加载失败")
    end

    print("[RainWeather] 3D 雨夜粒子系统已就绪（4 发射器斜雨丝 + 室内/雨棚/庭院伞精准遮挡 + 室外落雨溅花）")
end

--- 初始化下雨天气与音效系统
---@param scene Scene
---@param opts RainWeatherOpts
function RainWeather.Build(scene, opts)
    opts = opts or {}
    zone_ = opts.zone
    skyMaterial_ = opts.skyMaterial
    moonLight_ = opts.moonLight
    puddleMaterial_ = opts.puddleMaterial
    cameraNode_ = opts.cameraNode

    enabled_ = true
    weather_ = 0.84
    targetWeather_ = 0.84
    clock_ = 0.0
    flashAge_ = 99.0
    flashLevel_ = 0.0
    pendingThunder_ = -1.0
    lightningTimer_ = 22.0 + NextRand() * 16.0

    SetupParticles(scene)
    SetupAudio(scene)
end

--- 开关下雨天气（平滑淡入淡出）
---@param on boolean
function RainWeather.SetEnabled(on)
    enabled_ = on and true or false
    targetWeather_ = enabled_ and 0.84 or 0.0
    print(enabled_ and "[RainWeather] 已切换为：雨夜模式（中雨 + 纯净雨声）"
        or "[RainWeather] 已切换为：雨后晴夜模式（静谧夜色）")
end

--- 切换下雨 / 晴夜
---@return boolean
function RainWeather.Toggle()
    RainWeather.SetEnabled(not enabled_)
    return enabled_
end

---@return boolean
function RainWeather.IsRaining()
    return enabled_
end

---@return number
function RainWeather.GetIntensity()
    return weather_
end

--- 同步叠建楼层后的主楼与西侧观景楼梯塔挡雨顶高
---@param mainRoofY number
---@param stairRoofY number
function RainWeather.SetBuildingBounds(mainRoofY, stairRoofY)
    mainRoofY_ = mainRoofY or 6.08
    stairRoofY_ = stairRoofY or 0.0
    if rainMaterial_ ~= nil then
        rainMaterial_:SetShaderParameter("main_roof_y", Variant(mainRoofY_))
        rainMaterial_:SetShaderParameter("stair_roof_y", Variant(stairRoofY_))
    end
end

--- 每帧推进天气视觉、水洼涟漪、天空雨雾、远空微闪与室内外纯净雨声过渡
---@param dt number
---@param px number
---@param pz number
---@param doorOpen number
---@param py? number
function RainWeather.Update(dt, px, pz, doorOpen, py)
    clock_ = clock_ + dt

    -- 1. 自然阵雨呼吸起伏（中雨在 0.64 ~ 0.98 间缓慢变化；关雨时约 5 秒平滑收止）
    if enabled_ then
        local gust = 0.82 + 0.10 * math.sin(clock_ * 0.055) + 0.05 * math.sin(clock_ * 0.13 + 1.4)
        targetWeather_ = Clamp(gust, 0.64, 0.98)
    else
        targetWeather_ = 0.0
    end
    local maxStep = dt * 0.22
    local diff = targetWeather_ - weather_
    if math.abs(diff) <= maxStep then
        weather_ = targetWeather_
    else
        weather_ = weather_ + (diff > 0 and maxStep or -maxStep)
    end
    local w = Clamp(weather_, 0.0, 1.0)

    -- 2. 远空偶发柔和云闪 + 声速延迟 1.5~2.5 秒的低沉远雷
    flashAge_ = flashAge_ + dt
    if w > 0.55 then
        lightningTimer_ = lightningTimer_ - dt
        if lightningTimer_ <= 0.0 then
            flashAge_ = 0.0
            pendingThunder_ = 1.5 + NextRand() * 1.0
            lightningTimer_ = 30.0 + NextRand() * 24.0
        end
    end
    if flashAge_ < 0.42 then
        flashLevel_ = math.exp(-flashAge_ * 15.0) * 0.72
            + math.exp(-math.abs(flashAge_ - 0.19) * 28.0) * 0.52
    else
        flashLevel_ = 0.0
    end

    if pendingThunder_ >= 0.0 then
        pendingThunder_ = pendingThunder_ - dt
        if pendingThunder_ <= 0.0 then
            pendingThunder_ = -1.0
            if audioReady_ and w > 0.35 then
                local thunderGain = Lerp(0.18, 0.40, smoothOutdoor_) * w
                SoundPlayer.Play("cozy_thunder", {
                    gain = thunderGain,
                    pitch = 0.90 + NextRand() * 0.14,
                })
            end
        end
    end

    -- 3. 跟随玩家/相机更新 3D 雨丝与地面溅花位置与密度（支持高层楼宇，4F 窗外照样满屏斜雨）
    local followX = px
    local followY = py or 0.57
    local followZ = pz
    if cameraNode_ ~= nil then
        local camPos = cameraNode_.worldPosition
        followX = camPos.x
        followY = camPos.y
        followZ = camPos.z
    end
    if rainInstance_ ~= nil and rainNode_ ~= nil then
        rainNode_.position = Vector3(followX - 1.2, math.max(10.0, followY + 8.5), followZ - 0.4)
        rainInstance_:SetFloatParameter("Rain", w > 0.02 and w or 0.0)
    end
    if rainMaterial_ ~= nil then
        rainMaterial_:SetShaderParameter("rain_level", Variant(w * 0.96))
        rainMaterial_:SetShaderParameter("flash_level", Variant(flashLevel_))
        rainMaterial_:SetShaderParameter("main_roof_y", Variant(mainRoofY_))
        rainMaterial_:SetShaderParameter("stair_roof_y", Variant(stairRoofY_))
    end
    if splashInstance_ ~= nil and splashNode_ ~= nil then
        splashNode_.position = Vector3(followX, 0.03, followZ)
        splashInstance_:SetFloatParameter("Rain", w > 0.05 and w or 0.0)
    end
    if splashMaterial_ ~= nil then
        splashMaterial_:SetShaderParameter("rain_level", Variant(w * 0.92))
    end

    -- 4. 联动路面积水涟漪、夜空雨云、雨雾与月光微闪
    if puddleMaterial_ ~= nil then
        puddleMaterial_:SetShaderParameter("rain_intensity", Variant(w * 1.05))
    end
    if skyMaterial_ ~= nil then
        skyMaterial_:SetShaderParameter("cloud_cover", Variant(Lerp(0.32, 0.82, w)))
        skyMaterial_:SetShaderParameter("star_strength", Variant(Lerp(1.0, 0.24, w)))
        skyMaterial_:SetShaderParameter("flash_level", Variant(flashLevel_))
    end
    if zone_ ~= nil then
        local fogCol = LerpColor(CLEAR_FOG_COLOR, RAIN_FOG_COLOR, w)
        if flashLevel_ > 0.01 then
            fogCol = LerpColor(fogCol, Color(0.28, 0.36, 0.56, 1.0), flashLevel_ * 0.30)
        end
        zone_.fogColor = fogCol
        zone_.depthFogStart = Lerp(40.0, 22.0, w)
        zone_.depthFogEnd = Lerp(100.0, 72.0, w)
    end
    if moonLight_ ~= nil then
        moonLight_.brightness = BASE_MOON_BRIGHT * Lerp(1.0, 0.72, w) + flashLevel_ * 0.65
    end

    -- 5. 纯净双轨交叉淡化（室内温暖隔音闷雨 ↔ 室外清透夜雨），无动态滤波拉链杂音
    local targetOutdoor, targetIndoor = EvalAcoustics(px, pz, doorOpen or 0.0, py)
    local k = 1.0 - math.exp(-dt * 3.5)
    smoothOutdoor_ = smoothOutdoor_ + (targetOutdoor - smoothOutdoor_) * k
    smoothIndoor_  = smoothIndoor_  + (targetIndoor  - smoothIndoor_)  * k

    if audioReady_ then
        if outdoorLoop_ ~= nil then
            outdoorLoop_:SetGain(w * (0.38 * smoothOutdoor_))
        end
        if indoorLoop_ ~= nil then
            indoorLoop_:SetGain(w * (0.28 * smoothIndoor_))
        end
    end
end

return RainWeather
