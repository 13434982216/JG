-- 店门自动平移玻璃门 + 门顶 3D 复古黄铜迎宾风铃 + 44.1kHz 物理模态「叮当」门铃音效：
--   · 玩家或顾客靠近时，左右玻璃门扇沿外侧轨道平滑滑开，同时拨动门楣上方 3D 黄铜双铃摇晃并响起
--     现实中小店推门时的清脆「叮—当♪」迎宾风铃声；
--   · 亦导出 AutoDoor.RingBell() 供顾客逐位迈入门槛时自然补响（带 0.95s 防叠音冷却与距离柔和衰减）。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local SoundSynth = require("urhox-libs/Audio/SoundSynth")

local AutoDoor = {}

---@class AutoDoorPanel
---@field node Node
---@field closedX number
---@field dir number  -1 左扇（向 -x 滑开）/ 1 右扇（向 +x 滑开）

---@type AutoDoorPanel[]
local panels_ = {}
local open_ = 0.0
local doorX_ = 0.0
local doorZ_ = 3.74
local doorFloorY_ = 0.57
local chimeDefined_ = false

---@type Node|nil
local bellPivotNode_
---@type SoundSource|nil
local chimeSource_
local swingTime_ = 99.0
local swingAmp_ = 0.0
local chimeCooldown_ = 0.0
local lastPx_ = 0.0
local lastPz_ = 0.0
local variantCursor_ = 0

local TRIGGER_DIST = 2.3   -- 触发感应距离（米）
local SLIDE_DIST = 1.06    -- 单扇滑开行程（略大于门扇宽度，门洞全开）
local OPEN_THRESHOLD = 0.55
local CHIME_COOLDOWN = 0.95

--- 定义 44.1kHz 立体声现实黄铜店门风铃「叮—当♪」（物理模态共振 + 金属击锤瞬态 + 温暖室内早期反射）
local function DefineShopDoorChime()
    if chimeDefined_ then
        return
    end
    chimeDefined_ = true

    SoundSynth.Define("shop_door_chime", {
        sampleRate = 44100,
        variants = 3,
        peak = 0.72,
        fadeOut = 0.14,
        build = function(ctx)
            local sr = ctx.sampleRate
            local totalSec = 1.85
            local rng = ctx.rng

            -- 3 套真实铜铃微差变体：经典大三度下行（G6→E6）+ 微妙音高/节奏起伏，每次进门都鲜活自然
            local pitchScale = 0.985 + (ctx.variant - 1) * 0.016
            local fDing = 1567.98 * pitchScale   -- G6：清亮高音铜铃「叮」
            local fDang = 1318.51 * pitchScale   -- E6：温润中音铜铃「当」
            local tDang = 0.145 + (ctx.variant - 1) * 0.014
            local tEcho = tDang + 0.155 + (ctx.variant - 1) * 0.010

            --- 生成单次真实小黄铜铃铛敲击（含真实铜钟非谐泛音 + 轻微双峰微颤 + 3ms 铁珠脆击瞬态）
            ---@param f0 number
            ---@param dur number
            ---@param tailScale number
            ---@param seedOffset integer
            ---@return AudioBuffer
            local function StrikeBrassBell(f0, dur, tailScale, seedOffset)
                local localRng = RandomGenerator(math.floor(rng:Next() * 1e9) + seedOffset)
                local bell = AudioBuffer(sr, dur):AddModes({
                    { f0 * 1.000, 0.70 * tailScale, 1.00 }, -- 主基音
                    { f0 * 1.003, 0.62 * tailScale, 0.42 }, -- 手工铜壁微失谐双峰（温暖自然颤音）
                    { f0 * 2.000, 0.34 * tailScale, 0.36 }, -- 八度明亮度
                    { f0 * 2.756, 0.20 * tailScale, 0.28 }, -- 真实黄铜铃标志性非谐泛音
                    { f0 * 4.070, 0.09 * tailScale, 0.14 }, -- 清脆金属高泛音
                    { f0 * 5.404, 0.045 * tailScale, 0.07 }, -- 空气晶莹感
                }, localRng, 0.0012)
                -- 3ms 极短铜珠击壁脆响（高通金属瞬态，还原真铃铛第一瞬的「嗒叮」颗粒感）
                local clack = AudioBuffer(sr, 0.025):AddNoise(localRng, 1.0)
                    :Biquad(BIQUAD_BANDPASS, math.min(f0 * 3.1, 8800.0), 3.2)
                    :Decay(0.0032, 0.0004)
                bell:Mix(clack, 0.0, 0.42)
                return bell
            end

            -- 第 1 击「叮」、第 2 击「当」、第 3 击门晃回弹轻脆小尾碰「…叮♪」
            local hit1 = StrikeBrassBell(fDing, 1.50, 1.00, 11)
            local hit2 = StrikeBrassBell(fDang, 1.65, 1.22, 29)
            local hit3 = StrikeBrassBell(fDing * 1.002, 1.10, 0.72, 53)

            local left = AudioBuffer(sr, totalSec)
                :Mix(hit1, 0.000, 0.92)
                :Mix(hit2, tDang, 1.00)
                :Mix(hit3, tEcho, 0.34)

            local right = AudioBuffer(sr, totalSec)
                :Mix(hit1, 0.0011, 0.88)
                :Mix(hit2, tDang + 0.0008, 1.00)
                :Mix(hit3, tEcho + 0.0014, 0.36)

            -- 叠加一缕极柔和的小店木墙早期反射（让铃声像真挂在温暖店内门顶荡漾开来）
            local reflL = right:Clone():OnePole(3600)
            local reflR = left:Clone():OnePole(3600)
            left:Mix(reflL, 0.024, 0.16):Mix(reflR, 0.052, 0.08)
            right:Mix(reflR, 0.027, 0.16):Mix(reflL, 0.056, 0.08)

            -- 轻切 220Hz 以下低频，保留晶莹清脆的铜铃本色
            left:Biquad(BIQUAD_HIGHPASS, 220, 0.707):SoftClip(1.04)
            right:Biquad(BIQUAD_HIGHPASS, 220, 0.707):SoftClip(1.04)
            return { left, right }
        end,
    })
end

--- 单扇门几何：深色边框 + 玻璃 + 双侧竖拉手。原点在门扇底边中心，y 向上。
---@param width number
---@param height number
---@return PropBuilderProp
local function BuildPanelProp(width, height)
    local b = PropBuilder.new()
    local hw = width * 0.5
    local stile = 0.07
    local railTop = 0.085
    local railBot = 0.10
    local depth = 0.05
    local glassDepth = 0.02
    -- 四边框
    b:Add("frame", ChamferBoxGeometry(width, railTop, depth, 0.006):Translate(0, height - railTop * 0.5, 0))
    b:Add("frame", ChamferBoxGeometry(width, railBot, depth, 0.006):Translate(0, railBot * 0.5, 0))
    for _, sx in ipairs({ -1, 1 }) do
        b:Add("frame", ChamferBoxGeometry(stile, height - railTop - railBot, depth, 0.006)
            :Translate(sx * (hw - stile * 0.5), railBot + (height - railTop - railBot) * 0.5, 0))
    end
    -- 玻璃：顶到上下横框与左右竖框内缘，不留缝
    local glassW = width - stile * 2
    local glassH = height - railTop - railBot
    b:Add("glass", ChamferBoxGeometry(glassW, glassH, glassDepth, 0.003)
        :Translate(0, railBot + glassH * 0.5, 0), { castShadows = false })
    -- 中横档（略低于视线，增强门窗分格感）
    b:Add("frame", ChamferBoxGeometry(glassW, 0.045, depth * 0.9, 0.006)
        :Translate(0, height * 0.62, 0))
    -- 竖拉手：门缝侧，内外各一根（黄铜色木柄）
    local handleX = (hw - stile * 0.5) * 0.86
    for _, sz in ipairs({ -1, 1 }) do
        b:Add("woodLight", ChamferBoxGeometry(0.045, 0.46, 0.04, 0.01)
            :Translate(handleX, height * 0.46, sz * (depth * 0.5 + 0.025)))
    end
    -- 上下拉手连接座
    for _, sy in ipairs({ height * 0.46 - 0.19, height * 0.46 + 0.19 }) do
        b:Add("frame", ChamferBoxGeometry(0.06, 0.03, 0.03, 0.004):Translate(handleX, sy, 0))
    end
    return b:Build()
end

--- 在自动门上方门楣内侧打造精致可见的 3D 复古黄铜双铃迎宾风铃（随叮当声物理阻尼摇摆！）
---@param root Node
---@param cfg { x: number, floorY: number, z: number, width: number, height: number }
local function BuildDoorBellModel(root, cfg)
    local function MakeBellMat(diff, rough, metal, em)
        local m = Material:new()
        m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
        m:SetShaderParameter("MatDiffColor", Variant(diff))
        m:SetShaderParameter("MatSpecColor", Variant(Color(0.45, 0.45, 0.45, 1.0)))
        m:SetShaderParameter("Roughness", Variant(rough))
        m:SetShaderParameter("Metallic", Variant(metal or 0.0))
        if em ~= nil then
            m:SetShaderParameter("MatEmissiveColor", Variant(em))
        end
        return m
    end

    local bellMats = {
        wood   = MakeBellMat(Color(0.32, 0.18, 0.09, 1.0), 0.72, 0.0, Color(0.04, 0.02, 0.01, 1.0)),
        brass  = MakeBellMat(Color(0.95, 0.76, 0.28, 1.0), 0.22, 0.85, Color(0.24, 0.16, 0.04, 1.0)),
        ribbon = MakeBellMat(Color(0.86, 0.12, 0.16, 1.0), 0.56, 0.0, Color(0.18, 0.02, 0.025, 1.0)),
    }

    -- 门楣固定胡桃木底座 + 弯钩（不随铃铛摇摆）
    local topY = cfg.floorY + cfg.height - 0.02
    local bellZ = cfg.z - 0.10
    local mountNode = root:CreateChild("DoorBellMount")
    mountNode.position = Vector3(cfg.x, topY, bellZ)
    local mb = PropBuilder.new()
    mb:Add("wood", ChamferBoxGeometry(0.20, 0.045, 0.06, 0.006):Translate(0, 0.015, 0.02), { castShadows = false })
    mb:Add("brass", CylinderGeometry(0.009, 0.009, 0.055, 8):Translate(0, -0.028, 0.0), { castShadows = false })
    mb:Add("brass", TorusGeometry(0.018, 0.006, 6, 12):Translate(0, -0.058, 0.0), { castShadows = false })
    PropBuilder.Attach(mountNode, mb:Build(), bellMats)

    -- 活动摇摆枢轴节点：挂双高低黄铜铃铛 + 内藏击锤铜珠 + 绯红小丝带结
    bellPivotNode_ = mountNode:CreateChild("DoorBellPivot")
    bellPivotNode_.position = Vector3(0.0, -0.058, 0.0)

    local pb = PropBuilder.new()
    -- 真实喇叭口小黄铜铃铛旋转剖面（原点在铃顶，向下垂挂 9cm）
    local bellProfile = {
        Vector2(0.000,  0.000),
        Vector2(0.018, -0.004),
        Vector2(0.026, -0.018),
        Vector2(0.032, -0.045),
        Vector2(0.046, -0.078),
        Vector2(0.052, -0.090),
        Vector2(0.044, -0.092),
        Vector2(0.036, -0.072),
        Vector2(0.024, -0.028),
        Vector2(0.000, -0.012),
    }
    -- 左高右低两颗黄铜迎宾铃（对应清脆 G6 叮 + 温润 E6 当！）
    local bells = {
        { x = -0.044, drop = 0.075, scale = 0.88 },
        { x =  0.042, drop = 0.115, scale = 1.02 },
    }
    for _, bl in ipairs(bells) do
        pb:Add("brass", TubeGeometry({ Vector3(0, 0, 0), Vector3(bl.x, -bl.drop, 0) }, 6, 0.0045, 6, false),
            { castShadows = false })
        pb:Add("brass", LatheGeometry(bellProfile, 16)
            :Scale(bl.scale, bl.scale, bl.scale)
            :Translate(bl.x, -bl.drop, 0), { castShadows = false })
        -- 铃口下方垂露的圆润小铜珠击锤
        pb:Add("brass", SphereGeometry(0.012 * bl.scale, 8, 6)
            :Translate(bl.x, -bl.drop - 0.096 * bl.scale, 0), { castShadows = false })
    end
    -- 枢轴处喜庆绯红小丝带结
    pb:Add("ribbon", SphereGeometry(0.016, 8, 6):Translate(0, -0.010, 0.008), { castShadows = false })
    pb:Add("ribbon", BoxGeometry(0.052, 0.018, 0.010):Translate(0, -0.010, 0.006), { castShadows = false })

    PropBuilder.Attach(bellPivotNode_, pb:Build(), bellMats)
end

--- 拨响店门黄铜迎宾风铃「叮—当♪」并启动 3D 铃铛物理阻尼摇摆
---@param gainScale? number 音量系数（默认 1.0）
function AutoDoor.RingBell(gainScale)
    if chimeCooldown_ > 0.0 then
        return
    end
    chimeCooldown_ = CHIME_COOLDOWN

    -- 无论音频是否可用，先触发 3D 门顶小黄铜铃铛清脆摇摆动画！
    swingTime_ = 0.0
    swingAmp_ = 28.0

    if chimeSource_ == nil or audio == nil then
        return
    end
    variantCursor_ = (variantCursor_ % 3) + 1
    local snd = SoundSynth.Get("shop_door_chime", variantCursor_)
    if snd == nil then
        return
    end

    -- 柔和空间距离衰减：1F 室内与门口近处清脆清晰，2F~4F 楼上或远街时温柔减弱不突兀
    local dx = lastPx_ - doorX_
    local dz = lastPz_ - doorZ_
    local dist = math.sqrt(dx * dx + dz * dz)
    local atten = 1.0 / (1.0 + dist * dist * 0.0085)
    local finalGain = math.max(0.14, math.min(0.68, 0.56 * atten * (gainScale or 1.0)))

    chimeSource_:SetSoundType(SOUND_EFFECT)
    chimeSource_:SetGain(finalGain)
    chimeSource_:Play(snd)
end

--- 创建两扇自动门、门顶 3D 黄铜迎宾风铃与物理合成叮当声源。
---@param scene Scene
---@param materials table<string, Material>
---@param cfg { x: number, floorY: number, z: number, width: number, height: number }
---@return Node 门组节点
function AutoDoor.Build(scene, materials, cfg)
    panels_ = {}
    open_ = 0.0
    doorX_ = cfg.x
    doorZ_ = cfg.z
    doorFloorY_ = cfg.floorY
    swingTime_ = 99.0
    swingAmp_ = 0.0
    chimeCooldown_ = 0.0
    bellPivotNode_ = nil
    chimeSource_ = nil

    local root = scene:CreateChild("AutoDoors")
    local prop = BuildPanelProp(cfg.width, cfg.height)
    ---@type number[]
    local dirs = { -1, 1 }
    for _, dir in ipairs(dirs) do
        local node = root:CreateChild(dir < 0 and "AutoDoorLeft" or "AutoDoorRight")
        local closedX = cfg.x + dir * cfg.width * 0.5
        node.position = Vector3(closedX, cfg.floorY, cfg.z)
        PropBuilder.Attach(node, prop, materials)
        local panel = { node = node, closedX = closedX, dir = dir } --[[@as AutoDoorPanel]]
        panels_[#panels_ + 1] = panel
    end

    -- 搭建门楣内侧 3D 复古黄铜双铃迎宾风铃模型
    BuildDoorBellModel(root, cfg)

    -- 预备 44.1kHz 立体声现实黄铜门铃「叮当」音效（3 套自然变体）
    DefineShopDoorChime()
    SoundSynth.Prepare({ "shop_door_chime" })
    local audioNode = root:CreateChild("DoorChimeAudio")
    audioNode.position = Vector3(cfg.x, cfg.floorY + cfg.height, cfg.z)
    chimeSource_ = audioNode:CreateComponent("SoundSource") --[[@as SoundSource]]
    chimeSource_:SetSoundType(SOUND_EFFECT)

    print("[AutoDoor] 自动玻璃门 + 门顶 3D 复古黄铜迎宾风铃「叮当」门铃已就绪")
    return root
end

--- 门洞中心位置（供顾客自动感应判断）
---@return number x
---@return number z
function AutoDoor.GetDoorPos()
    return doorX_, doorZ_
end

--- 每帧由主循环调用：按玩家位置（或顾客靠近）驱动开门/关门，并联动黄铜风铃叮当声与物理摇摆。
---@param dt number
---@param px number
---@param pz number
---@param extraTrigger? boolean 除玩家外是否还有顾客需要进门/出门
---@param allowChime? boolean 是否允许自动播放迎宾门铃（首页待机时可传 false）
function AutoDoor.Update(dt, px, pz, extraTrigger, allowChime)
    if #panels_ == 0 then
        return
    end
    lastPx_ = px
    lastPz_ = pz
    if chimeCooldown_ > 0.0 then
        chimeCooldown_ = math.max(0.0, chimeCooldown_ - dt)
    end

    local prevOpen = open_
    local dx = px - doorX_
    local dz = pz - doorZ_
    local near = (dx * dx + dz * dz < TRIGGER_DIST * TRIGGER_DIST) or (extraTrigger == true)
    local target = near and 1.0 or 0.0
    local k = math.min(1.0, dt * 4.5)
    open_ = open_ + (target - open_) * k
    if math.abs(target - open_) < 0.002 then
        open_ = target
    end

    -- 自动门由关闭状态开始滑开的一瞬间，清脆拨响门顶黄铜迎宾风铃「叮—当♪」！
    if allowChime ~= false and target >= 0.99 and prevOpen < 0.12 and open_ >= 0.12 then
        AutoDoor.RingBell(1.0)
    end

    for _, p in ipairs(panels_) do
        p.node.position = Vector3(p.closedX + p.dir * SLIDE_DIST * open_, doorFloorY_, doorZ_)
    end

    -- 推进 3D 门顶小黄铜铃铛的真实阻尼摇摆动画
    if bellPivotNode_ ~= nil then
        if swingTime_ < 2.6 then
            swingTime_ = swingTime_ + dt
            local angle = math.sin(swingTime_ * 19.0) * math.exp(-swingTime_ * 2.3) * swingAmp_
            bellPivotNode_.rotation = Quaternion(angle, Vector3.FORWARD)
        elseif swingAmp_ > 0.0 then
            swingAmp_ = 0.0
            bellPivotNode_.rotation = Quaternion.IDENTITY
        end
    end
end

--- 门洞是否已经足够打开、可供玩家通过。
---@return boolean
function AutoDoor.IsPassable()
    return open_ >= OPEN_THRESHOLD
end

--- 当前开门程度（0 关 ~ 1 全开），调试/测试用。
---@return number
function AutoDoor.GetOpen()
    return open_
end

return AutoDoor
