-- Game/RainWeather.lua
-- 雨夜天气与立体声学系统：
--   视觉：CascadeParticle 3D 近中远斜雨丝（带世界空间室内/后厨/雨棚/庭院伞遮挡 + 街灯暖冷染色）
--         + 室外地面落雨微溅水花 + 路面积水三层雨滴涟漪联动 + 夜空雨云/雨雾 + 远空偶发微闪。
--   声学：基于 urhox-libs/Audio/SoundSynth + SoundPlayer + AudioBiquadEffect 总线低通滤镜，
--         零外部文件依赖实现无缝双声道立体声室外雨声（rain_loop）、瓦楞屋顶/伞面雨声（rain_roof_loop）、
--         微风（wind_loop）与先闪后雷的远处滚雷（thunder_far），并随玩家进出店门与自动门开合度实时平滑闷声过渡。
local SoundSynth = require("urhox-libs/Audio/SoundSynth")
local SoundPlayer = require("urhox-libs/Audio/SoundPlayer")

local RainWeather = {}

---@class RainWeatherOpts
---@field zone Zone|nil
---@field skyMaterial Material|nil
---@field moonLight Light|nil
---@field puddleMaterial Material|nil
---@field cameraNode Node|nil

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

-- 音频总线与循环句柄
local audioReady_ = false
---@type AudioBiquadEffect|nil
local muffleFilter_
---@type SoundPlayerLoop|nil
local outdoorLoop_
---@type SoundPlayerLoop|nil
local roofLoop_
---@type SoundPlayerLoop|nil
local windLoop_

-- 平滑后的声学状态
local smoothOutdoor_ = 0.10
local smoothRoof_ = 0.90
local smoothFreq_ = 1000.0

-- 远空微闪与声速延迟滚雷
local lightningTimer_ = 18.0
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

--- 根据玩家位置与自动门开合度，返回目标声学参数：
--- outdoorMix（室外雨声占比）、roofMix（屋顶/伞面敲雨声占比）、muffleFreq（低通截止 Hz）。
---@param px number
---@param pz number
---@param doorOpen number
---@return number outdoorMix
---@return number roofMix
---@return number muffleFreq
local function EvalAcoustics(px, pz, doorOpen)
    local inMainShop = (px > -6.32 and px < 6.32 and pz > -10.10 and pz <= 3.76)
    local inKitchen  = (px >= 6.10 and px < 12.15 and pz > -10.24 and pz < -4.08)

    if inMainShop or inKitchen then
        -- 室内：默认温暖隔音（屋顶雨声 + 低通闷声），靠近正在开启的玻璃大门时室外雨声迎面涌入
        local dx = px
        local dz = pz - 3.74
        local doorDist = math.sqrt(dx * dx + dz * dz)
        local nearDoor = 1.0 - Clamp(doorDist / 5.8, 0.0, 1.0)
        local doorLeak = Clamp(doorOpen, 0.0, 1.0) * nearDoor * nearDoor
        -- 靠大落地窗（z 接近 3.0）也会略微透进一点窗外雨声
        local nearWindow = inMainShop and (1.0 - Clamp((3.4 - pz) / 4.2, 0.0, 1.0)) * 0.14 or 0.0
        local outdoorMix = Clamp(0.10 + nearWindow + 0.56 * doorLeak, 0.08, 0.72)
        local roofMix = Clamp(0.96 - 0.34 * doorLeak, 0.55, 1.0)
        local freq = 940.0 + nearWindow * 1800.0 + 7200.0 * doorLeak
        return outdoorMix, roofMix, freq
    end

    -- 室外：判断是否站在正门大红雨棚下或两把庭院八角伞下
    local underAwning = (px > -6.85 and px < 6.85 and pz > 3.65 and pz < 4.86)
    local dLeftUmb = math.sqrt((px + 3.20) * (px + 3.20) + (pz - 5.95) * (pz - 5.95))
    local dRightUmb = math.sqrt((px - 3.25) * (px - 3.25) + (pz - 6.05) * (pz - 6.05))
    if underAwning or dLeftUmb < 1.18 or dRightUmb < 1.18 then
        return 0.80, 0.54, 11200.0
    end

    -- 室外完全露天街道
    return 1.00, 0.08, 19500.0
end

--- 搭建程序化雨夜音频总线与无缝循环声轨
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

    -- 混音总线：RainOutdoor & RainThunder 经低通闷声总线 RainMuffle 进 Master；RainRoof 直出 Master
    audio:SetBusOutput("RainOutdoor", "RainMuffle")
    audio:SetBusOutput("RainThunder", "RainMuffle")
    local biquad = AudioBiquadEffect()
    biquad:SetFrequency(1000.0)
    biquad:SetQ(0.707)
    audio:AddBusEffect("RainMuffle", biquad)
    muffleFilter_ = biquad

    -- 分帧后台合成雨夜四组高品质预设（32kHz 立体声无缝循环 + 远雷），零卡顿、零外链资源
    SoundSynth.Prepare({ "rain_loop", "rain_roof_loop", "wind_loop", "thunder_far" })

    SoundPlayer.Init({
        scene = scene,
        voices = { RainThunder = 3 },
        seed = 20261225,
    })

    SoundPlayer.Register("rain_loop",      { bus = "RainOutdoor", gain = 1.0 })
    SoundPlayer.Register("wind_loop",      { bus = "RainOutdoor", gain = 1.0 })
    SoundPlayer.Register("rain_roof_loop", { bus = "RainRoof",    gain = 1.0 })
    SoundPlayer.Register("thunder_far", {
        bus = "RainThunder",
        max = 2,
        priority = 2,
        gain = 0.85,
        pitchJitter = 0.06,
        gainJitter = 0.12,
        wait = 4.0,
    })

    outdoorLoop_ = SoundPlayer.Loop("rain_loop",      { gain = 0.05, smoothing = 2.4 })
    roofLoop_    = SoundPlayer.Loop("rain_roof_loop", { gain = 0.28, smoothing = 2.4 })
    windLoop_    = SoundPlayer.Loop("wind_loop",      { gain = 0.02, smoothing = 1.8 })
    audioReady_ = true
    print("[RainWeather] 程序化立体声雨夜音效系统已就绪（室外雨 / 瓦楞屋顶雨 / 夜风 / 远处滚雷 + 室内外低通闷声过渡）")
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
    lightningTimer_ = 16.0 + NextRand() * 14.0

    SetupParticles(scene)
    SetupAudio(scene)
end

--- 开关下雨天气（平滑淡入淡出）
---@param on boolean
function RainWeather.SetEnabled(on)
    enabled_ = on and true or false
    targetWeather_ = enabled_ and 0.84 or 0.0
    print(enabled_ and "[RainWeather] 已切换为：雨夜模式（中雨 + 立体雨声）"
        or "[RainWeather] 已切换为：雨后晴夜模式（微风静谧）")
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

--- 每帧推进天气视觉、水洼涟漪、天空雨雾、远空微闪与室内外立体雨声过渡
---@param dt number
---@param px number
---@param pz number
---@param doorOpen number
function RainWeather.Update(dt, px, pz, doorOpen)
    clock_ = clock_ + dt

    -- 1. 自然阵雨呼吸起伏（中雨在 0.68 ~ 0.96 间缓慢变化；关雨时约 5 秒平滑收止）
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

    -- 2. 远空偶发柔和云闪 + 声速延迟 1.5~2.4 秒的远处闷雷
    flashAge_ = flashAge_ + dt
    if w > 0.55 then
        lightningTimer_ = lightningTimer_ - dt
        if lightningTimer_ <= 0.0 then
            flashAge_ = 0.0
            pendingThunder_ = 1.4 + NextRand() * 1.1
            lightningTimer_ = 28.0 + NextRand() * 22.0
        end
    end
    if flashAge_ < 0.42 then
        -- 温柔的双脉冲远云闪光，不刺眼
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
                local thunderGain = Lerp(0.24, 0.52, smoothOutdoor_) * w
                SoundPlayer.Play("thunder_far", {
                    gain = thunderGain,
                    pitch = 0.88 + NextRand() * 0.18,
                })
            end
        end
    end

    -- 3. 跟随玩家/相机更新 3D 雨丝与地面溅花位置与密度
    local followX = px
    local followZ = pz
    if cameraNode_ ~= nil then
        local camPos = cameraNode_.worldPosition
        followX = camPos.x
        followZ = camPos.z
    end
    if rainInstance_ ~= nil and rainNode_ ~= nil then
        -- 略向上风向 (-X, -Z) 偏移 1.2m，让斜落雨丝正好落满镜头前方并穿透至地面
        rainNode_.position = Vector3(followX - 1.2, 10.0, followZ - 0.4)
        rainInstance_:SetFloatParameter("Rain", w > 0.02 and w or 0.0)
    end
    if rainMaterial_ ~= nil then
        rainMaterial_:SetShaderParameter("rain_level", Variant(w * 0.96))
        rainMaterial_:SetShaderParameter("flash_level", Variant(flashLevel_))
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

    -- 5. 室内外立体雨声与低通闷声实时平滑过渡
    local targetOutdoor, targetRoof, targetFreq = EvalAcoustics(px, pz, doorOpen or 0.0)
    local k = 1.0 - math.exp(-dt * 3.8)
    smoothOutdoor_ = smoothOutdoor_ + (targetOutdoor - smoothOutdoor_) * k
    smoothRoof_    = smoothRoof_    + (targetRoof    - smoothRoof_)    * k
    smoothFreq_    = smoothFreq_    + (targetFreq    - smoothFreq_)    * k

    if audioReady_ then
        if muffleFilter_ ~= nil then
            muffleFilter_:SetFrequency(smoothFreq_)
        end
        -- 音量精心克制，既有身临其境的治愈雨夜感，又绝不盖过烧烤滋滋声、按铃声、炒菜与洗盘音效
        if outdoorLoop_ ~= nil then
            outdoorLoop_:SetGain(w * (0.04 + 0.50 * smoothOutdoor_))
        end
        if roofLoop_ ~= nil then
            roofLoop_:SetGain(w * (0.03 + 0.31 * smoothRoof_))
        end
        if windLoop_ ~= nil then
            windLoop_:SetGain((0.03 + 0.11 * w) * smoothOutdoor_)
        end
    end
end

return RainWeather
