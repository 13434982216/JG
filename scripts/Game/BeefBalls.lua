-- 手打牛肉丸操作台：一根木棍上下捶打，碎肉块在落点被砸散、压扁，逐渐打成肉泥 → 挤丸 → 下温水 → 旁边炒锅颠锅出锅
local U = require("Game.Util")
local Tray = require("Game.Tray")

local BeefBalls = {}

-- 操作台贴在后墙台面空闲段（米饭锅与炒锅之间），菜板在 z=-2.35，温水盆在 z=-1.50
local STATION_X = 11.5
local BOARD_Z = -2.35
local BOARD_TOP_Y = 1.030
local BASIN_Z = -1.50
local WATER_Y = 1.072
-- 玩家站多近可以开始操作
local NEAR_DIST = 2.2

-- 捶打次数与挤出的丸子数
local BEAT_TOTAL = 16
-- 打到六成左右开始变成肉泥
local PASTE_START = math.floor(BEAT_TOTAL * 0.6)
local BALL_TOTAL = 6

local PHASE_IDLE = "idle"
local PHASE_BEAT = "beat"
local PHASE_SQUEEZE = "squeeze"
local PHASE_SCOOP = "scoop"
local PHASE_TOSS = "toss"
local PHASE_DONE = "done"

-- 肉堆中心（相对操作台世界坐标）与碎肉活动范围
local MEAT_X = STATION_X + 0.08
local MEAT_Z = BOARD_Z
local BOARD_HALF_X = 0.235
local BOARD_HALF_Z = 0.265
local MEAT_GRAVITY = 5.5
local MEAT_DAMP = 4.0
local IMPACT_RADIUS = 0.18
local IMPACT_STRENGTH = 1.6

-- 一根木棍：握把在玩家一侧，棍身斜向上举起，靠手腕抡下来砸肉（像挥警棍）
local STICK_PIVOT_X = 11.22
local STICK_PIVOT_Y = 1.45
local STICK_LENGTH = 0.48
local STICK_REST_ANGLE = -55.0
local STICK_STRIKE_ANGLE = -120.0
local STICK_SWING = 0.36
local STICK_STRIKE_END = 0.13
-- 落点在小范围内轮换，打得更像在“剁肉”
---@type number[][]
local IMPACT_SPOTS = {
    { 0.0, 0.0 }, { -0.055, 0.045 }, { 0.055, -0.035 }, { -0.045, -0.055 }, { 0.04, 0.05 },
}

-- 一颗丸子从砧板飞进温水盆的时长，以及连续出丸子的间隔
local SCOOP_FLY = 0.34
local SCOOP_STEP = 0.38

-- 旁边那口炒锅（温水盆靠前台一侧，z=-0.7）：温水定型后倒进来颠锅出锅
local WOK_X = 11.5
local WOK_Z = -0.7
-- 炒锅节点基准高度：锅沿在 +9cm、锅底在 -9cm
local WOK_NODE_Y = 1.13
local WOK_RIM_Y = 1.222
-- 凹锅里浅浅一层油面的高度
local WOK_OIL_Y = 1.165
-- 颠几下算熟
local TOSS_TOTAL = 8
-- 一次颠锅（锅和丸子起落）的时长
local TOSS_TIME = 0.55
-- 温水里的丸子飞进炒锅的时长与间隔
local WOK_FLY = 0.44
local WOK_STEP = 0.07

-- 炒锅的 2D 剖面（半径, 高度），绕 Y 轴旋转成有壁厚的凹锅；锅沿在 +9cm、锅底在 -9cm
---@type Vector2[]
local WOK_PROFILE = {
    Vector2(0.000, -0.090),
    Vector2(0.080, -0.082),
    Vector2(0.160, -0.058),
    Vector2(0.240, -0.020),
    Vector2(0.310, 0.036),
    Vector2(0.360, 0.090),
    Vector2(0.348, 0.090),
    Vector2(0.298, 0.034),
    Vector2(0.232, -0.016),
    Vector2(0.154, -0.050),
    Vector2(0.076, -0.070),
    Vector2(0.000, -0.075),
}

local TEX_BEEF_MINCE = "image/tex_beef_mince_20261214090452.png"
local TEX_BEEF_PASTE = "image/tex_beef_paste_20261214090446.png"
local TEX_BEEF_COOKED = "image/tex_beef_ball_cooked_20261214110420.png"

local DISH_NAME = "牛肉丸"
local DISH_IMAGE = "image/dish_fill_beef_balls.png"

---@type GameMaterials|nil
local mats_
---@type Node|nil
local stationNode_
---@type Node|nil
local meatNode_
-- 捶打后期从碎肉下面长出来的肉泥底，把散开的肉粒黏成一滩
---@type Node|nil
local pasteBaseNode_
---@type Material|nil
local beefRawMat_
---@type Material|nil
local beefPasteMat_
---@type Material|nil
local beefCookedMat_
---@type Material|nil
local wokMat_
local pasteApplied_ = false
---@type Node[]
local juiceDrops_ = {}
---@type Node|nil
local spoonNode_
---@type Model|nil
local ballModel_

---@class BeefChunk
---@field node Node
---@field comp StaticModel
---@field home Vector3
---@field pos Vector3
---@field vel Vector3
---@field radius number
---@field halfH number
---@field squash number
---@field active boolean
---@field scale number
---@type BeefChunk[]
local chunks_ = {}

---@type Node|nil
local stickNode_
local stickSwingT_ = 1.0
local stickImpactApplied_ = false
local stickShown_ = false
local stickTargetX_ = STICK_PIVOT_X
local stickTargetZ_ = BOARD_Z
local impactIndex_ = 0
local pasteBaseShown_ = false

---@class BeefBoardBall
---@field node Node
---@field index integer
---@field pop number
---@type BeefBoardBall[]
local boardBalls_ = {}

---@class BeefWaterBall
---@field node Node
---@field x number
---@field z number
---@field y number
---@field phase number
---@type BeefWaterBall[]
local waterBalls_ = {}

---@class BeefSteam
---@field node Node
---@field baseY number
---@field phase number
---@field speed number
---@type BeefSteam[]
local steams_ = {}

---@class BeefScoopItem
---@field node Node
---@field fromPos Vector3
---@field toPos Vector3
---@field start number
---@field done boolean
---@field index integer
---@type { t: number, items: BeefScoopItem[], duration: number }|nil
local scoop_ = nil

--- 炒锅里的一颗丸子和它的锅面基准位置
---@class BeefWokBall
---@field node Node
---@field base Vector3
---@field angle number
---@field radius number
---@field phase number
---@type BeefWokBall[]
local wokBalls_ = {}

--- 锅面上的葱花
---@class BeefWokGarnish
---@field node Node
---@field base Vector3
---@field angle number
---@field radius number
---@type BeefWokGarnish[]
local wokGarnish_ = {}

--- 温水丸子飞进炒锅的过渡
---@class BeefWokLoadItem
---@field node Node
---@field from Vector3
---@field to Vector3
---@field start number
---@field done boolean
---@type { t: number, items: BeefWokLoadItem[], duration: number }|nil
local wokLoad_ = nil

---@type Node|nil
local wokNode_
---@type Node|nil
local wokOilNode_
---@type Node|nil
local wokGarnishRoot_
---@type Node|nil
local wokSteamRoot_
---@type BeefSteam[]
local wokSteams_ = {}

local tossCount_ = 0
local tossAnimT_ = 1.0
local wokSizzleDone_ = false

local phase_ = PHASE_IDLE
local beats_ = 0
local ballsMade_ = 0
local time_ = 0.0

-- 音效
local BEAT_SOUND = "audio/sfx/beat_beef.mp3"
local SQUEEZE_SOUND = "audio/sfx/squeeze_beef_ball.mp3"
local SPLASH_SOUND = "audio/sfx/beef_ball_water.mp3"
local STIR_SOUND = "audio/sfx/stir_fry_beef.mp3"
---@type Sound|nil
local beatSound_
---@type Sound|nil
local squeezeSound_
---@type Sound|nil
local splashSound_
---@type Sound|nil
local stirSound_
---@type SoundSource[]
local beatSources_ = {}
local beatSourceIndex_ = 0
---@type SoundSource|nil
local squeezeSource_
---@type SoundSource|nil
local splashSource_
---@type SoundSource|nil
local stirSource_

---@param a number
---@param b number
---@param t number
---@return number
local function Lerp(a, b, t)
    return a + (b - a) * t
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

---@param t number
---@return number
local function Smooth(t)
    local x = Clamp(t, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)
end

---@param node Node
---@param model Model
---@param material Material
---@param castShadows boolean
---@return StaticModel
local function AddModel(node, model, material, castShadows)
    local comp = node:CreateComponent("StaticModel")
    comp.model = model
    comp.material = material
    comp.castShadows = castShadows
    return comp
end

--- 一颗生丸在砧板上的落点（2 列 x 3 行，避开中间的肉浆）
---@param index integer
---@return Vector3
local function BoardBallPos(index)
    local col = (index - 1) % 2
    local row = (index - 1) // 2
    return Vector3(STATION_X - 0.19 + col * 0.10,
        BOARD_TOP_Y + 0.036,
        BOARD_Z - 0.14 + row * 0.14)
end

--- 温水盆里一颗丸子的位置
---@param index integer
---@return Vector3
local function BasinBallPos(index)
    local a = (index - 1) * math.pi * 2.0 / BALL_TOTAL
    return Vector3(STATION_X - 0.02 + math.cos(a) * 0.09,
        WATER_Y + 0.028,
        BASIN_Z + math.sin(a) * 0.09)
end

--- 炒锅油面上一颗丸子的基准位置（内外两圈，堆成一小堆）
---@param index integer
---@return Vector3
local function WokBallBase(index)
    local a = (index - 1) * math.pi * 2.0 / BALL_TOTAL + 0.35
    local r = (index % 2 == 0) and 0.108 or 0.168
    return Vector3(WOK_X + math.cos(a) * r,
        WOK_OIL_Y + 0.045,
        WOK_Z + math.sin(a) * r)
end

--- 播放一条一次性音效
---@param sound Sound|nil
---@param source SoundSource|nil
---@param rate number
local function PlayOneShot(sound, source, rate)
    if sound == nil or source == nil then
        return
    end
    source:Play(sound, sound:GetFrequency() * (rate or 1.0), 1.0)
end

local function EnsureAudio()
    local parent = stationNode_
    if parent == nil then
        return
    end
    if beatSound_ == nil then
        beatSound_ = cache:GetResource("Sound", BEAT_SOUND)
        squeezeSound_ = cache:GetResource("Sound", SQUEEZE_SOUND)
        splashSound_ = cache:GetResource("Sound", SPLASH_SOUND)
        stirSound_ = cache:GetResource("Sound", STIR_SOUND)
        if beatSound_ == nil or squeezeSound_ == nil or splashSound_ == nil or stirSound_ == nil then
            print("[清馨] 手打牛肉丸音效加载失败")
        end
        for i = 1, 3 do
            local node = parent:CreateChild("BeefBeatAudio" .. i)
            node:AddTag("NoStaticMerge")
            local source = node:CreateComponent("SoundSource")
            if source ~= nil then
                source.soundType = SOUND_EFFECT
                beatSources_[i] = source
            end
        end
        local squeezeNode = parent:CreateChild("BeefSqueezeAudio")
        squeezeNode:AddTag("NoStaticMerge")
        squeezeSource_ = squeezeNode:CreateComponent("SoundSource")
        if squeezeSource_ ~= nil then squeezeSource_.soundType = SOUND_EFFECT end
        local splashNode = parent:CreateChild("BeefSplashAudio")
        splashNode:AddTag("NoStaticMerge")
        splashSource_ = splashNode:CreateComponent("SoundSource")
        if splashSource_ ~= nil then splashSource_.soundType = SOUND_EFFECT end
        local stirNode = parent:CreateChild("BeefStirAudio")
        stirNode:AddTag("NoStaticMerge")
        stirSource_ = stirNode:CreateComponent("SoundSource")
        if stirSource_ ~= nil then stirSource_.soundType = SOUND_EFFECT end
    end
end

local function PlayBeatSound()
    if #beatSources_ == 0 then
        return
    end
    beatSourceIndex_ = beatSourceIndex_ % #beatSources_ + 1
    PlayOneShot(beatSound_, beatSources_[beatSourceIndex_], 0.94 + math.random() * 0.12)
end

--- 把一颗生丸放回砧板上
---@param index integer
---@param material Material
---@return Node|nil
local function SpawnBoardBall(index, material)
    local parent = stationNode_
    local model = ballModel_
    if parent == nil or model == nil then
        return nil
    end
    local node = parent:CreateChild("RawBeefBall" .. index)
    node:AddTag("NoStaticMerge")
    node.position = BoardBallPos(index)
    node.scale = Vector3(0.2, 0.2, 0.2)
    AddModel(node, model, material, true)
    return node
end

--- 清空砧板上的生丸
local function ClearBoardBalls()
    for _, entry in ipairs(boardBalls_) do
        entry.node:Remove()
    end
    boardBalls_ = {}
end

--- 清空温水盆里的丸子
local function ClearWaterBalls()
    for _, entry in ipairs(waterBalls_) do
        entry.node:Remove()
    end
    waterBalls_ = {}
end

--- 清空炒锅：进锅动画、锅里的丸子、油面、锅铲、葱花和热气
local function ClearWok()
    if wokLoad_ ~= nil then
        -- 已落锅的丸子已经同时记进 wokBalls_，这里只删还在飞的
        for _, item in ipairs(wokLoad_.items) do
            if not item.done then
                item.node:Remove()
            end
        end
        wokLoad_ = nil
    end
    for _, entry in ipairs(wokBalls_) do
        entry.node:Remove()
    end
    wokBalls_ = {}
    if wokNode_ ~= nil then
        wokNode_:SetDeepEnabled(false)
        wokNode_.position = Vector3(WOK_X, WOK_NODE_Y, WOK_Z)
    end
    if wokOilNode_ ~= nil then
        wokOilNode_:SetDeepEnabled(false)
        wokOilNode_.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
    end
    if wokGarnishRoot_ ~= nil then
        wokGarnishRoot_:SetDeepEnabled(false)
    end
    if wokSteamRoot_ ~= nil then
        wokSteamRoot_:SetDeepEnabled(false)
    end
    tossCount_ = 0
    tossAnimT_ = 1.0
    wokSizzleDone_ = false
end

--- 复位肉堆：碎肉块回到整块鲜牛肉的位置，全部静止、鲜红
local function ResetMeat()
    local meat = meatNode_
    if meat == nil then
        return
    end
    meat:SetDeepEnabled(true)
    meat.scale = Vector3(1, 1, 1)
    local rawMat = beefRawMat_
    if rawMat == nil and mats_ ~= nil then
        rawMat = mats_.beefRaw
    end
    for _, c in ipairs(chunks_) do
        c.pos = Vector3(c.home.x, c.home.y, c.home.z)
        c.vel = Vector3(0, 0, 0)
        c.squash = 0.0
        c.active = false
        c.node.position = c.pos
        c.node.scale = Vector3(c.scale, c.scale, c.scale)
        if rawMat ~= nil then
            c.comp.material = rawMat
        end
    end
    pasteApplied_ = false
    if pasteBaseNode_ ~= nil then
        pasteBaseNode_:SetDeepEnabled(false)
        pasteBaseNode_.scale = Vector3(0.55, 0.45, 0.55)
    end
    pasteBaseShown_ = false
    for _, drop in ipairs(juiceDrops_) do
        drop.enabled = false
    end
end

--- 把整堆肉换成肉泥纹理
local function SetMeatPaste()
    if pasteApplied_ then
        return
    end
    pasteApplied_ = true
    local mat = beefPasteMat_
    if mat == nil then
        return
    end
    for _, c in ipairs(chunks_) do
        c.comp.material = mat
    end
end

--- 木棍落在 (worldX, worldZ)：激活落点附近的碎肉，给它们向外向下的冲量
---@param worldX number
---@param worldZ number
local function ApplyImpact(worldX, worldZ)
    local lx = worldX - MEAT_X
    local lz = worldZ - MEAT_Z
    -- 越打到后面越像在揉，冲击力逐渐收小
    local strength = IMPACT_STRENGTH * (1.0 - 0.5 * (beats_ / BEAT_TOTAL))
    for _, c in ipairs(chunks_) do
        local dx = c.pos.x - lx
        local dz = c.pos.z - lz
        local d2 = dx * dx + dz * dz
        if d2 <= IMPACT_RADIUS * IMPACT_RADIUS then
            c.active = true
            local d = math.sqrt(d2)
            local falloff = 1.0 - d / IMPACT_RADIUS
            if d < 1e-4 then
                local a = math.random() * math.pi * 2.0
                dx = math.cos(a)
                dz = math.sin(a)
                d = 1.0
            end
            local nx = dx / d
            local nz = dz / d
            local imp = strength * falloff
            c.vel = Vector3(c.vel.x + nx * imp, c.vel.y - (0.5 + 0.6 * falloff), c.vel.z + nz * imp)
            c.squash = 1.0
            c.pos = Vector3(c.pos.x, math.max(0.0, c.pos.y - 0.010 * falloff), c.pos.z)
        end
    end
    -- 打过大半后整堆开始塌成泥
    if beats_ >= PASTE_START then
        for _, c in ipairs(chunks_) do
            c.active = true
        end
    end
end

--- 木头物理：重力、阻尼、砧板边界、碎肉之间的挤压，以及随捶打逐渐压扁摊开
---@param dt number
local function UpdateMeat(dt)
    local meat = meatNode_
    if meat == nil then
        return
    end
    if phase_ == PHASE_SCOOP or phase_ == PHASE_TOSS or phase_ == PHASE_DONE then
        meat:SetDeepEnabled(false)
        return
    end
    meat:SetDeepEnabled(true)
    if phase_ == PHASE_SQUEEZE then
        -- 肉泥整体越挤越少
        local s = math.max(0.55, 1.0 - 0.09 * ballsMade_)
        meat.scale = Vector3(s, s, s)
        return
    end
    if phase_ ~= PHASE_BEAT then
        return
    end
    meat.scale = Vector3(1, 1, 1)

    local baseShow = beats_ >= 2
    if baseShow ~= pasteBaseShown_ then
        pasteBaseShown_ = baseShow
        if pasteBaseNode_ ~= nil then
            pasteBaseNode_:SetDeepEnabled(baseShow)
        end
    end
    if baseShow and pasteBaseNode_ ~= nil then
        local q = Clamp((beats_ - 1.0) / (BEAT_TOTAL - 1.0), 0.0, 1.0)
        local bs = 0.55 + 0.45 * q
        pasteBaseNode_.scale = Vector3(bs, 0.45 + 0.20 * q, bs)
    end

    local p = beats_ / BEAT_TOTAL
    local baseSy = 1.0 - 0.50 * p
    local baseSxz = 1.0 + 0.10 * p
    -- 后半程碎肉一边缩小一边被吸进肉泥底，最终融成一整团
    local merge = Clamp((beats_ - PASTE_START) / (BEAT_TOTAL - PASTE_START), 0.0, 1.0)
    local chunkScale = 1.0 - 0.65 * merge
    local pull = 10.0 * p + 30.0 * merge
    local damp = math.exp(-MEAT_DAMP * dt)

    for _, c in ipairs(chunks_) do
        local sy = baseSy
        local sxz = baseSxz
        if c.active then
            local vx = (c.vel.x - c.pos.x * pull * dt) * damp
            local vz = (c.vel.z - c.pos.z * pull * dt) * damp
            local vy = (c.vel.y - MEAT_GRAVITY * dt) * damp
            c.pos = Vector3(c.pos.x + vx * dt, c.pos.y + vy * dt, c.pos.z + vz * dt)
            c.vel = Vector3(vx, vy, vz)
        else
            -- 没被砸到的部分跟着整体一起压扁、下沉
            c.pos = Vector3(c.pos.x, c.home.y * baseSy, c.pos.z)
        end

        c.squash = math.max(0.0, c.squash - dt * 6.0)
        sy = baseSy * (1.0 - 0.22 * c.squash)
        sxz = baseSxz * (1.0 + 0.10 * c.squash)

        local halfH = c.halfH * c.scale * chunkScale * sy
        local px = c.pos.x
        local py = c.pos.y
        local pz = c.pos.z
        if py < halfH then
            py = halfH
            if c.vel.y < 0 then
                c.vel = Vector3(c.vel.x, -c.vel.y * 0.10, c.vel.z)
            end
            c.vel = Vector3(c.vel.x * 0.80, c.vel.y, c.vel.z * 0.80)
        end
        local bx = BOARD_HALF_X - c.radius * c.scale * chunkScale * sxz
        local bz = BOARD_HALF_Z - c.radius * c.scale * chunkScale * sxz
        if bx < 0.0 then bx = 0.0 end
        if bz < 0.0 then bz = 0.0 end
        if px < -bx then px = -bx end
        if px > bx then px = bx end
        if pz < -bz then pz = -bz end
        if pz > bz then pz = bz end
        c.pos = Vector3(px, py, pz)
        c.node.position = c.pos
        c.node.scale = Vector3(sxz * c.scale * chunkScale, sy * c.scale * chunkScale, sxz * c.scale * chunkScale)
    end

    -- 活动碎肉之间轻轻挤开，避免全叠在一点
    for i = 1, #chunks_ - 1 do
        local a = chunks_[i]
        if a.active then
            for j = i + 1, #chunks_ do
                local b = chunks_[j]
                if b.active then
                    local dx = a.pos.x - b.pos.x
                    local dz = a.pos.z - b.pos.z
                    local minD = (a.radius * a.scale + b.radius * b.scale) * chunkScale * 0.80 * baseSxz
                    local d2 = dx * dx + dz * dz
                    if d2 < minD * minD and d2 > 1e-8 then
                        local d = math.sqrt(d2)
                        local push = (minD - d) * 0.15
                        local nx = dx / d
                        local nz = dz / d
                        a.pos = Vector3(a.pos.x + nx * push, a.pos.y, a.pos.z + nz * push)
                        b.pos = Vector3(b.pos.x - nx * push, b.pos.y, b.pos.z - nz * push)
                        a.node.position = a.pos
                        b.node.position = b.pos
                    end
                end
            end
        end
    end

    for i, drop in ipairs(juiceDrops_) do
        drop.enabled = beats_ >= i * 2
    end
end

--- 棍头在世界里的落点 x（按挥下的角度算）
---@return number
local function StickImpactX()
    return stickTargetX_ + STICK_LENGTH * math.sin(math.rad(-STICK_STRIKE_ANGLE))
end

--- 木棍像挥警棍：棍身从玩家一侧斜向上举起，抡下来砸在肉上再抬回去
---@param dt number
local function UpdateStick(dt)
    local stick = stickNode_
    if stick == nil then
        return
    end
    local show = phase_ == PHASE_BEAT or stickSwingT_ < 1.0
    if show ~= stickShown_ then
        stickShown_ = show
        stick:SetDeepEnabled(show)
    end
    if not show then
        return
    end

    local angle = STICK_REST_ANGLE
    if stickSwingT_ < 1.0 then
        stickSwingT_ = math.min(1.0, stickSwingT_ + dt / STICK_SWING)
        local t = stickSwingT_ * STICK_SWING
        if t < STICK_STRIKE_END then
            angle = Lerp(STICK_REST_ANGLE, STICK_STRIKE_ANGLE, Smooth(t / STICK_STRIKE_END))
        else
            angle = Lerp(STICK_STRIKE_ANGLE, STICK_REST_ANGLE,
                Smooth((t - STICK_STRIKE_END) / (STICK_SWING - STICK_STRIKE_END)))
            if not stickImpactApplied_ then
                stickImpactApplied_ = true
                ApplyImpact(StickImpactX(), stickTargetZ_)
                PlayBeatSound()
            end
        end
    end
    stick.position = Vector3(stickTargetX_, STICK_PIVOT_Y, stickTargetZ_)
    stick.rotation = Quaternion(angle, Vector3.FORWARD)
end

--- 取消/收尾：清掉场内所有半成品，回到待机状态
function BeefBalls.Cancel()
    ClearBoardBalls()
    ClearWaterBalls()
    ClearWok()
    scoop_ = nil
    phase_ = PHASE_IDLE
    beats_ = 0
    ballsMade_ = 0
    stickSwingT_ = 1.0
    stickImpactApplied_ = false
    impactIndex_ = 0
    stickTargetX_ = STICK_PIVOT_X
    stickTargetZ_ = BOARD_Z
    if spoonNode_ ~= nil then
        spoonNode_:SetDeepEnabled(false)
    end
    ResetMeat()
end

--- 开始一板新的牛肉丸
---@return boolean
function BeefBalls.Start()
    if not BeefBalls.CanStart() then
        return false
    end
    ClearBoardBalls()
    ClearWaterBalls()
    ClearWok()
    scoop_ = nil
    phase_ = PHASE_BEAT
    beats_ = 0
    ballsMade_ = 0
    stickSwingT_ = 1.0
    stickImpactApplied_ = false
    impactIndex_ = 0
    stickTargetX_ = STICK_PIVOT_X
    stickTargetZ_ = BOARD_Z
    ResetMeat()
    print("[清馨] 手打牛肉丸：开始捶打")
    return true
end

--- 当前是否可以开始（没有端盘、案板上没有残留餐盘）
---@return boolean
function BeefBalls.CanStart()
    if phase_ ~= PHASE_IDLE and phase_ ~= PHASE_DONE then
        return false
    end
    if Tray.IsBusy() or Tray.IsOnBoard() then
        return false
    end
    return true
end

--- 捶打一次
---@return boolean
function BeefBalls.Beat()
    if phase_ ~= PHASE_BEAT or #chunks_ == 0 then
        return false
    end
    if beats_ >= BEAT_TOTAL then
        return false
    end

    -- 上一棍还没落下就再次敲：先把上一击结算，保证每次都砸到肉
    if stickSwingT_ < (STICK_STRIKE_END / STICK_SWING) and not stickImpactApplied_ then
        stickImpactApplied_ = true
        ApplyImpact(StickImpactX(), stickTargetZ_)
        PlayBeatSound()
    end

    beats_ = beats_ + 1
    impactIndex_ = impactIndex_ + 1
    local spot = IMPACT_SPOTS[(impactIndex_ - 1) % #IMPACT_SPOTS + 1]
    stickTargetX_ = STICK_PIVOT_X + spot[1]
    stickTargetZ_ = BOARD_Z + spot[2]
    stickSwingT_ = 0.0
    stickImpactApplied_ = false

    if beats_ >= PASTE_START then
        SetMeatPaste()
    end

    if beats_ >= BEAT_TOTAL then
        -- 最后一棍立刻结算，随后进入挤丸
        if not stickImpactApplied_ then
            stickImpactApplied_ = true
            ApplyImpact(StickImpactX(), stickTargetZ_)
            PlayBeatSound()
        end
        phase_ = PHASE_SQUEEZE
        print("[清馨] 手打牛肉丸：肉浆打好了，开始挤丸子")
    end
    return true
end

--- 从肉浆里挤出一颗生丸
---@return boolean
function BeefBalls.Squeeze()
    if phase_ ~= PHASE_SQUEEZE then
        return false
    end
    if ballsMade_ >= BALL_TOTAL then
        return false
    end
    local material = beefRawMat_
    if material == nil and mats_ ~= nil then
        material = mats_.beefPaste
    end
    if material == nil then
        return false
    end
    ballsMade_ = ballsMade_ + 1
    local node = SpawnBoardBall(ballsMade_, material)
    if node == nil then
        return false
    end
    boardBalls_[#boardBalls_ + 1] = { node = node, index = ballsMade_, pop = 0.0 }
    PlayOneShot(squeezeSound_, squeezeSource_, 0.95 + math.random() * 0.1)
    if ballsMade_ >= BALL_TOTAL then
        phase_ = PHASE_SCOOP
        print("[清馨] 手打牛肉丸：丸子挤好了，可以下温水")
    end
    return true
end

--- 勺子把砧板上的丸子依次挖进温水盆
---@return boolean
function BeefBalls.Scoop()
    if phase_ ~= PHASE_SCOOP or scoop_ ~= nil then
        return false
    end
    if #boardBalls_ == 0 then
        return false
    end
    ---@type BeefScoopItem[]
    local items = {}
    for i, entry in ipairs(boardBalls_) do
        items[i] = {
            node = entry.node,
            fromPos = entry.node.position,
            toPos = BasinBallPos(entry.index),
            start = (i - 1) * SCOOP_STEP,
            done = false,
            index = entry.index,
        }
    end
    scoop_ = {
        t = 0.0,
        items = items,
        duration = (#items - 1) * SCOOP_STEP + SCOOP_FLY,
    }
    if spoonNode_ ~= nil then
        spoonNode_:SetDeepEnabled(true)
    end
    print("[清馨] 手打牛肉丸：下温水")
    return true
end

--- 阶段与进度（主界面据此刷新左侧面板/按钮）
---@return string phase
---@return integer filled
---@return integer total
function BeefBalls.GetProgress()
    if phase_ == PHASE_BEAT then
        return phase_, beats_, BEAT_TOTAL
    elseif phase_ == PHASE_SQUEEZE then
        return phase_, ballsMade_, BALL_TOTAL
    elseif phase_ == PHASE_SCOOP then
        return phase_, ballsMade_, BALL_TOTAL
    elseif phase_ == PHASE_TOSS then
        return phase_, tossCount_, TOSS_TOTAL
    elseif phase_ == PHASE_DONE then
        return phase_, BALL_TOTAL, BALL_TOTAL
    end
    return PHASE_IDLE, 0, BEAT_TOTAL
end

--- 勺子下温水动画是否正在进行
---@return boolean
function BeefBalls.IsScooping()
    return scoop_ ~= nil
end

--- 玩家是否站在牛肉丸操作台旁
---@param pos Vector3
---@return boolean
function BeefBalls.IsNear(pos)
    local dx = pos.x - STATION_X
    local dz = pos.z - (BOARD_Z + BASIN_Z) * 0.5
    return dx * dx + dz * dz <= NEAR_DIST * NEAR_DIST
end

--- 完成后把温水里的丸子装进快餐盘
local function PlateBalls()
    local mats = mats_
    local ballModel = ballModel_
    if mats == nil or stationNode_ == nil or ballModel == nil then
        return
    end
    -- 温水盆里的丸子还在冒热气，盘中另起一份干净的熟丸
    local trayNode = Tray.BeginOnBoard(Vector3(STATION_X, BOARD_TOP_Y, BOARD_Z), DISH_NAME, DISH_IMAGE, false)
    if trayNode == nil then
        print("[清馨] 手打牛肉丸装盘失败：餐盘被占用")
        return
    end
    -- 炒好的丸子表面焦香油亮，和菜品贴图同一套熟丸材质
    local ballMat = beefCookedMat_ or mats.beefBall
    local floorTop = Tray.FloorTop()
    local ballScale = 1.5
    local ballR = 0.036 * ballScale
    local bottomY = floorTop + ballR
    -- 底层 6 颗铺满盘底，上层再压 3 颗，堆成一小山
    for i = 1, BALL_TOTAL do
        local col = (i - 1) % 3
        local row = (i - 1) // 3
        local node = trayNode:CreateChild("BeefBall" .. i)
        node:AddTag("NoStaticMerge")
        node:AddTag("NoCollision")
        node.position = Vector3((col - 1) * 0.118, bottomY, (row - 0.5) * 0.115)
        node.scale = Vector3(ballScale, ballScale, ballScale)
        node.rotation = Quaternion((i * 61) % 360, Vector3.UP)
        AddModel(node, ballModel, ballMat, false)
    end
    for i = 1, 3 do
        local node = trayNode:CreateChild("BeefBallTop" .. i)
        node:AddTag("NoStaticMerge")
        node:AddTag("NoCollision")
        node.position = Vector3((i - 2) * 0.112, bottomY + 0.078, (i % 2 == 0) and 0.030 or -0.028)
        node.scale = Vector3(1.38, 1.38, 1.38)
        node.rotation = Quaternion((i * 83) % 360, Vector3.UP)
        AddModel(node, ballModel, ballMat, false)
    end
    -- 面上撒一把葱花，和成品菜图一致
    ---@type { x: number, y: number, z: number }[]
    local garnishSpots = {
        { x = -0.08, y = 0.155, z = -0.03 }, { x = 0.03, y = 0.185, z = 0.02 },
        { x = 0.13, y = 0.115, z = -0.04 }, { x = -0.03, y = 0.125, z = 0.08 },
        { x = 0.07, y = 0.195, z = -0.02 }, { x = -0.13, y = 0.110, z = 0.03 },
    }
    local garnishModel = ChamferBoxGeometry(0.024, 0.005, 0.013, 0.002):ToModel()
    for i, spot in ipairs(garnishSpots) do
        local node = trayNode:CreateChild("BeefGarnish" .. i)
        node:AddTag("NoStaticMerge")
        node:AddTag("NoCollision")
        node.position = Vector3(spot.x, floorTop + spot.y, spot.z)
        node.rotation = Quaternion((i * 47) % 360, Vector3.UP)
        AddModel(node, garnishModel, mats.foodGreen, false)
    end
    -- 丸子已经出锅，清掉锅里的展示
    ClearWok()
    phase_ = PHASE_DONE
    print("[清馨] 手打牛肉丸已装盘，点「离开」端走")
end

--- 温水里的丸子定型后倒进旁边炒锅，进入颠锅阶段
local function StartWokLoad()
    ---@type BeefWokLoadItem[]
    local items = {}
    for i, entry in ipairs(waterBalls_) do
        items[i] = {
            node = entry.node,
            from = entry.node.position,
            to = WokBallBase(i),
            start = (i - 1) * WOK_STEP,
            done = false,
        }
    end
    waterBalls_ = {}
    wokBalls_ = {}
    wokLoad_ = {
        t = 0.0,
        items = items,
        duration = (#items > 0) and ((#items - 1) * WOK_STEP + WOK_FLY) or 0.0,
    }
    tossCount_ = 0
    tossAnimT_ = 1.0
    wokSizzleDone_ = false
    phase_ = PHASE_TOSS
    if wokNode_ ~= nil then
        wokNode_:SetDeepEnabled(true)
        wokNode_.position = Vector3(WOK_X, WOK_NODE_Y, WOK_Z)
    end
    if wokOilNode_ ~= nil then
        wokOilNode_:SetDeepEnabled(true)
        wokOilNode_.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
    end
    if wokGarnishRoot_ ~= nil then
        wokGarnishRoot_:SetDeepEnabled(true)
    end
    print("[清馨] 手打牛肉丸：温水定型完成，倒进旁边炒锅")
end

--- 一次颠锅：锅往上一送，丸子抛起来再落回锅里
---@return boolean
function BeefBalls.Toss()
    if phase_ ~= PHASE_TOSS or wokLoad_ ~= nil then
        return false
    end
    if tossCount_ >= TOSS_TOTAL then
        return false
    end
    tossCount_ = tossCount_ + 1
    tossAnimT_ = 0.0
    PlayOneShot(stirSound_, stirSource_, 0.95 + math.random() * 0.1)
    if tossCount_ >= TOSS_TOTAL then
        print("[清馨] 手打牛肉丸：颠锅出锅")
    end
    return true
end

--- 丸子是否正在飞进炒锅
---@return boolean
function BeefBalls.IsWokLoading()
    return wokLoad_ ~= nil
end

--- 颠锅过程是否正忙（进锅飞行或丸子还在空中）
---@return boolean
function BeefBalls.IsTossBusy()
    return wokLoad_ ~= nil or tossAnimT_ < 1.0
end

--- 推进进锅、颠锅与锅里热气的动画
---@param dt number
local function UpdateWok(dt)
    if wokLoad_ ~= nil then
        wokLoad_.t = wokLoad_.t + dt
        local allDone = true
        for _, item in ipairs(wokLoad_.items) do
            local u = (wokLoad_.t - item.start) / WOK_FLY
            if u >= 0.0 and u <= 1.0 then
                local pos = item.from:Lerp(item.to, Smooth(u))
                pos = Vector3(pos.x, pos.y + math.sin(u * math.pi) * 0.20, pos.z)
                item.node.position = pos
                allDone = false
            elseif u > 1.0 and not item.done then
                item.done = true
                item.node.position = item.to
                -- 锅里展示的丸子放大一点，和菜品图的丸子比例接近
                item.node.scale = Vector3(1.35, 1.35, 1.35)
                local comp = item.node:GetComponent("StaticModel") --[[@as StaticModel]]
                if comp ~= nil and beefCookedMat_ ~= nil then
                    comp.material = beefCookedMat_
                end
                local dx = item.to.x - WOK_X
                local dz = item.to.z - WOK_Z
                wokBalls_[#wokBalls_ + 1] = {
                    node = item.node,
                    base = item.to,
                    angle = math.atan(dz, dx),
                    radius = math.sqrt(dx * dx + dz * dz),
                    phase = math.random() * math.pi * 2.0,
                }
                if not wokSizzleDone_ then
                    wokSizzleDone_ = true
                    PlayOneShot(stirSound_, stirSource_, 0.88)
                end
            elseif not item.done then
                allDone = false
            end
        end
        if allDone and wokLoad_.t >= wokLoad_.duration then
            wokLoad_ = nil
            print("[清馨] 手打牛肉丸：丸子已入锅，可以颠锅")
        end
    end

    -- 颠锅：锅往上一送，丸子被抛起来再落回锅心
    if tossAnimT_ < 1.0 then
        tossAnimT_ = math.min(1.0, tossAnimT_ + dt / TOSS_TIME)
        local u = tossAnimT_
        local s = math.sin(u * math.pi)
        -- 锅体和油面、葱花跟着锅一起起伏
        local lift = s * 0.052
        local pushX = -s * 0.030
        if wokNode_ ~= nil then
            wokNode_.position = Vector3(WOK_X + pushX, WOK_NODE_Y + lift, WOK_Z)
        end
        if wokOilNode_ ~= nil then
            wokOilNode_.position = Vector3(WOK_X + pushX, WOK_OIL_Y + lift, WOK_Z)
        end
        for _, g in ipairs(wokGarnish_) do
            g.node.position = Vector3(g.base.x + pushX, g.base.y + lift, g.base.z)
        end
        -- 丸子抛得更高，向外散开，落下时回到原位
        local hop = s * 0.19
        for _, b in ipairs(wokBalls_) do
            local r = b.radius + s * 0.028
            b.node.position = Vector3(WOK_X + pushX + math.cos(b.angle) * r,
                b.base.y + lift + hop * (0.75 + 0.25 * math.sin(b.phase)),
                WOK_Z + math.sin(b.angle) * r)
            b.node.rotation = Quaternion(u * 300.0, Vector3.UP)
        end
        if tossAnimT_ >= 1.0 then
            if wokNode_ ~= nil then
                wokNode_.position = Vector3(WOK_X, WOK_NODE_Y, WOK_Z)
            end
            if wokOilNode_ ~= nil then
                wokOilNode_.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
            end
            for _, b in ipairs(wokBalls_) do
                b.node.position = b.base
                b.node.rotation = Quaternion()
            end
            for _, g in ipairs(wokGarnish_) do
                g.node.position = g.base
            end
        end
    else
        if wokNode_ ~= nil then
            wokNode_.position = Vector3(WOK_X, WOK_NODE_Y, WOK_Z)
        end
        for _, b in ipairs(wokBalls_) do
            b.node.position = Vector3(b.base.x, b.base.y + math.sin(time_ * 2.4 + b.phase) * 0.002, b.base.z)
        end
    end

    -- 颠够了、丸子落回锅里后出锅装盘
    if phase_ == PHASE_TOSS and wokLoad_ == nil
        and tossCount_ >= TOSS_TOTAL and tossAnimT_ >= 1.0 then
        PlateBalls()
    end

    -- 锅里热气
    if wokSteamRoot_ ~= nil then
        local show = phase_ == PHASE_TOSS
        if wokSteamRoot_.enabled ~= show then
            wokSteamRoot_:SetDeepEnabled(show)
        end
        for _, steam in ipairs(wokSteams_) do
            local p = (time_ * steam.speed + steam.phase) % 1.0
            steam.node.position = Vector3(steam.node.position.x, steam.baseY + p * 0.14, steam.node.position.z)
            local sc = 0.6 + p * 0.8
            steam.node.scale = Vector3(sc, sc * 0.7, sc)
        end
    end
end

--- 推进挤丸、下温水动画
---@param dt number
local function UpdateCooking(dt)
    -- 挤出的丸子先小后大，弹到砧板上
    for _, entry in ipairs(boardBalls_) do
        if entry.pop < 1.0 then
            entry.pop = math.min(1.0, entry.pop + dt / 0.15)
            local s = 0.2 + 0.8 * Smooth(entry.pop)
            entry.node.scale = Vector3(s, s, s)
        end
    end

    if scoop_ ~= nil then
        scoop_.t = scoop_.t + dt
        ---@type Vector3|nil
        local activeSpoon = nil
        for _, item in ipairs(scoop_.items) do
            local u = (scoop_.t - item.start) / SCOOP_FLY
            if u >= 0.0 and u <= 1.0 then
                local e = Smooth(u)
                local pos = item.fromPos:Lerp(item.toPos, e)
                pos = Vector3(pos.x, pos.y + math.sin(u * math.pi) * 0.13, pos.z)
                item.node.position = pos
                activeSpoon = Vector3(pos.x, pos.y + 0.055, pos.z)
            elseif u > 1.0 and not item.done then
                item.done = true
                item.node.position = item.toPos
                local m = mats_
                if m ~= nil then
                    local comp = item.node:GetComponent("StaticModel") --[[@as StaticModel]]
                    if comp ~= nil then
                        comp.material = m.beefBall
                    end
                end
                waterBalls_[#waterBalls_ + 1] = {
                    node = item.node,
                    x = item.toPos.x,
                    z = item.toPos.z,
                    y = item.toPos.y,
                    phase = math.random() * math.pi * 2.0,
                }
                PlayOneShot(splashSound_, splashSource_, 0.95 + math.random() * 0.1)
            end
        end
        if spoonNode_ ~= nil then
            if activeSpoon ~= nil then
                spoonNode_:SetDeepEnabled(true)
                spoonNode_.position = activeSpoon
            else
                spoonNode_:SetDeepEnabled(false)
            end
        end
        if scoop_.t >= scoop_.duration + 0.12 then
            -- 丸子已经全部飞进温水盆，接下来倒进旁边炒锅颠锅
            boardBalls_ = {}
            scoop_ = nil
            if spoonNode_ ~= nil then
                spoonNode_:SetDeepEnabled(false)
            end
            StartWokLoad()
        end
    end
end

--- 每帧推进操作台动画
---@param dt number
function BeefBalls.Update(dt)
    time_ = time_ + dt
    UpdateMeat(dt)
    UpdateStick(dt)
    UpdateCooking(dt)
    UpdateWok(dt)

    -- 温水里的丸子轻轻起伏
    for _, ball in ipairs(waterBalls_) do
        local y = ball.y + math.sin(time_ * 2.2 + ball.phase) * 0.006
        ball.node.position = Vector3(ball.x, y, ball.z)
    end

    -- 热气向上飘并循环
    for _, steam in ipairs(steams_) do
        local p = (time_ * steam.speed + steam.phase) % 1.0
        local node = steam.node
        node.position = Vector3(node.position.x, steam.baseY + p * 0.16, node.position.z)
        local s = 0.6 + p * 0.8
        node.scale = Vector3(s, s * 0.7, s)
    end
end

--- 生成一口凹面炒锅（含锅把），厨房和牛肉丸操作台共用
---@param parent Node
---@param x number
---@param y number
---@param z number
---@param mats GameMaterials
---@return Node
function BeefBalls.BuildWok(parent, x, y, z, mats)
    if wokMat_ == nil then
        local material = Material:new()
        material:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
        material:SetShaderParameter("MatDiffColor", Variant(Color(0.14, 0.14, 0.15)))
        material:SetShaderParameter("MatSpecColor", Variant(Color(0.40, 0.38, 0.35, 1.0)))
        material:SetShaderParameter("Metallic", Variant(0.65))
        material:SetShaderParameter("Roughness", Variant(0.38))
        -- 锅体内壁也要看得见，双面渲染
        material.cullMode = CULL_NONE
        material.shadowCullMode = CULL_CCW
        wokMat_ = material
    end
    local wok = parent:CreateChild("WokPot")
    wok.position = Vector3(x, y, z)
    AddModel(wok, LatheGeometry(WOK_PROFILE, 40):ToModel(), wokMat_, true)
    local handle = wok:CreateChild("WokPotHandle")
    handle.position = Vector3(-0.43, 0.06, 0.0)
    AddModel(handle, ChamferBoxGeometry(0.50, 0.04, 0.04, 0.006):ToModel(), mats.clothDark, true)
    return wok
end

--- 在厨房里搭好牛肉丸操作台
---@param root Node
---@param mats GameMaterials
function BeefBalls.Build(root, mats)
    mats_ = mats
    local station = root:CreateChild("BeefBallStation")
    station:AddTag("NoStaticMerge")
    stationNode_ = station

    -- 厚木砧板
    U.Box(station, "BeefBoard", Vector3(0.52, 0.07, 0.58), mats.woodLight,
        Vector3(STATION_X, BOARD_TOP_Y - 0.035, BOARD_Z))
    U.Box(station, "BeefBoardFoot", Vector3(0.46, 0.02, 0.52), mats.woodDark,
        Vector3(STATION_X, BOARD_TOP_Y - 0.075, BOARD_Z))

    -- 真实肉纹理：粗绞鲜牛肉 / 细腻肉浆
    ---@param path string
    ---@param roughness number
    ---@return Material
    local function BeefTexturedMaterial(path, roughness)
        local material = Material:new()
        material:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
        local texture = cache:GetResource("Texture2D", path)
        if texture ~= nil then
            material:SetTexture(TU_DIFFUSE, texture)
        end
        material:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
        material:SetShaderParameter("MatSpecColor", Variant(Color(0.30, 0.30, 0.30, 1.0)))
        material:SetShaderParameter("Metallic", Variant(0.0))
        material:SetShaderParameter("Roughness", Variant(roughness))
        return material
    end
    beefRawMat_ = BeefTexturedMaterial(TEX_BEEF_MINCE, 0.46)
    beefPasteMat_ = BeefTexturedMaterial(TEX_BEEF_PASTE, 0.34)
    if beefPasteMat_ ~= nil then
        -- 肉浆偏粉红一点，别像白面团
        beefPasteMat_:SetShaderParameter("MatDiffColor", Variant(Color(1.0, 0.80, 0.78)))
    end
    -- 熟丸：颠锅后焦香油亮的表面
    beefCookedMat_ = BeefTexturedMaterial(TEX_BEEF_COOKED, 0.38)
    if beefCookedMat_ ~= nil then
        beefCookedMat_:SetShaderParameter("MatSpecColor", Variant(Color(0.55, 0.48, 0.42, 1.0)))
    end

    -- 碎肉块：三种不规则肉粒模型，拼成一整块鲜牛肉
    ---@class BeefChunkModel
    ---@field model Model
    ---@field halfH number
    ---@field radius number
    ---@type BeefChunkModel[]
    local chunkModels = {
        {
            model = SphereGeometry(0.050, 10, 8):Scale(1.15, 0.85, 0.95):ToModel(),
            halfH = 0.0425,
            radius = 0.054,
        },
        {
            model = SphereGeometry(0.045, 10, 8):Scale(1.00, 0.95, 1.20):ToModel(),
            halfH = 0.0428,
            radius = 0.053,
        },
        {
            model = SphereGeometry(0.054, 10, 8):Scale(1.10, 0.75, 0.90):ToModel(),
            halfH = 0.0405,
            radius = 0.056,
        },
    }

    local meat = station:CreateChild("BeefMeat")
    meat:AddTag("NoStaticMerge")
    meat.position = Vector3(MEAT_X, BOARD_TOP_Y, MEAT_Z)
    meatNode_ = meat
    chunks_ = {}
    local rawMat = beefRawMat_ or mats.beefRaw
    -- 三层不规则的肉粒堆成一块：底层铺得宽、上层收拢，位置随机，避免像整齐网格
    ---@class BeefLayer
    ---@field count integer
    ---@field y number
    ---@field spread number
    ---@field rmin number
    ---@type BeefLayer[]
    local layers = {
        { count = 18, y = 0.045, spread = 0.105, rmin = 0.015 },
        { count = 14, y = 0.108, spread = 0.082, rmin = 0.008 },
        { count = 10, y = 0.168, spread = 0.055, rmin = 0.000 },
    }
    local chunkIndex = 0
    for _, layer in ipairs(layers) do
        for _ = 1, layer.count do
            local ang = math.random() * math.pi * 2.0
            local rr = layer.rmin + math.sqrt(math.random()) * (layer.spread - layer.rmin)
            local px = math.cos(ang) * rr
            local pz = math.sin(ang) * rr
            local py = layer.y + (math.random() - 0.5) * 0.014
            local cm = chunkModels[math.random(1, 3)]
            local scale = 0.85 + math.random() * 0.30
            chunkIndex = chunkIndex + 1
            local node = meat:CreateChild("BeefChunk" .. chunkIndex)
            node.position = Vector3(px, py, pz)
            node.rotation = Quaternion(math.random() * 360.0, Vector3.UP)
            node.scale = Vector3(scale, scale, scale)
            local comp = AddModel(node, cm.model, rawMat, true)
            chunks_[#chunks_ + 1] = {
                node = node,
                comp = comp,
                home = Vector3(px, py, pz),
                pos = Vector3(px, py, pz),
                vel = Vector3(0, 0, 0),
                radius = cm.radius,
                halfH = cm.halfH,
                squash = 0.0,
                active = false,
                scale = scale,
            }
        end
    end

    -- 肉泥底：几团扁肉泥合并成一块，随捶打进度从碎肉下面长出来填补缝隙
    ---@type ProceduralGeometry[]
    local baseParts = {
        SphereGeometry(0.165, 20, 14):Scale(1.15, 0.28, 1.0):Translate(0, 0.0462, 0),
        SphereGeometry(0.060, 12, 10):Scale(1.20, 0.40, 1.10):Translate(0.14, 0.024, 0.03),
        SphereGeometry(0.055, 12, 10):Scale(1.20, 0.45, 1.20):Translate(-0.13, 0.023, -0.04),
        SphereGeometry(0.050, 12, 10):Scale(1.30, 0.40, 1.05):Translate(0.0, 0.023, 0.14),
        SphereGeometry(0.050, 12, 10):Scale(1.15, 0.45, 1.30):Translate(-0.02, 0.023, -0.14),
        SphereGeometry(0.045, 10, 8):Scale(1.20, 0.50, 1.00):Translate(0.06, 0.075, 0.03),
        SphereGeometry(0.042, 10, 8):Scale(1.10, 0.55, 1.20):Translate(-0.05, 0.078, -0.03),
    }
    local baseMerged = MergeGeometries(baseParts, false)
    local baseModel
    if baseMerged ~= nil then
        baseModel = baseMerged:ToModel()
    else
        baseModel = SphereGeometry(0.16, 16, 10):Scale(1.15, 0.3, 1.0):Translate(0, 0.048, 0):ToModel()
    end
    local baseNode = meat:CreateChild("BeefPasteBase")
    baseNode:SetDeepEnabled(false)
    baseNode.scale = Vector3(0.55, 0.45, 0.55)
    AddModel(baseNode, baseModel, beefPasteMat_ or rawMat, true)
    pasteBaseNode_ = baseNode

    -- 一根木棍：握把在玩家一侧，棍身斜向上举起，靠手腕抡下砸肉
    local stick = station:CreateChild("BeefStick")
    stick:AddTag("NoStaticMerge")
    stick.position = Vector3(STICK_PIVOT_X, STICK_PIVOT_Y, BOARD_Z)
    stick.rotation = Quaternion(STICK_REST_ANGLE, Vector3.FORWARD)
    stick:SetDeepEnabled(false)
    stickNode_ = stick
    local grip = stick:CreateChild("StickGrip")
    grip.position = Vector3(0, 0.06, 0)
    AddModel(grip, CylinderGeometry(0.028, 0.030, 0.12, 12):ToModel(), mats.clothDark, true)
    local shaft = stick:CreateChild("StickShaft")
    shaft.position = Vector3(0, 0.30, 0)
    AddModel(shaft, CylinderGeometry(0.022, 0.026, 0.36, 12):ToModel(), mats.woodLight, true)
    local tip = stick:CreateChild("StickTip")
    tip.position = Vector3(0, 0.48, 0)
    tip.scale = Vector3(1.0, 0.8, 1.0)
    AddModel(tip, SphereGeometry(0.036, 12, 10):ToModel(), mats.woodDark, true)

    -- 捶打时溅到砧板上的肉汁点
    juiceDrops_ = {}
    ---@type { x: number, z: number }[]
    local dropSpots = {
        { x = 11.36, z = -2.50 }, { x = 11.70, z = -2.52 }, { x = 11.31, z = -2.29 },
        { x = 11.74, z = -2.19 }, { x = 11.44, z = -2.55 }, { x = 11.62, z = -2.12 },
    }
    for i, spot in ipairs(dropSpots) do
        local node = station:CreateChild("BeefJuice" .. i)
        node.position = Vector3(spot.x, BOARD_TOP_Y + 0.004, spot.z)
        node.scale = Vector3(1, 0.18, 1)
        AddModel(node, SphereGeometry(0.022, 10, 8):ToModel(), beefRawMat_ or mats.beefRaw, false)
        node.enabled = false
        juiceDrops_[i] = node
    end

    -- 温水盆：外壁 + 盆底 + 盆沿 + 水面
    local wallNode = station:CreateChild("WarmBasinWall")
    wallNode.position = Vector3(STATION_X - 0.02, 0.96 + 0.065, BASIN_Z)
    AddModel(wallNode, CylinderGeometry(0.20, 0.185, 0.13, 28, 1, true):ToModel(), mats.stainless, true)
    local bottomNode = station:CreateChild("WarmBasinBottom")
    bottomNode.position = Vector3(STATION_X - 0.02, 0.966, BASIN_Z)
    AddModel(bottomNode, CylinderGeometry(0.185, 0.185, 0.012, 28):ToModel(), mats.stainless, true)
    local rimNode = station:CreateChild("WarmBasinRim")
    rimNode.position = Vector3(STATION_X - 0.02, 0.96 + 0.13, BASIN_Z)
    rimNode.rotation = Quaternion(90.0, Vector3.RIGHT)
    AddModel(rimNode, TorusGeometry(0.196, 0.011, 8, 28):ToModel(), mats.stainless, true)
    local waterNode = station:CreateChild("WarmWater")
    waterNode.position = Vector3(STATION_X - 0.02, WATER_Y, BASIN_Z)
    AddModel(waterNode, CylinderGeometry(0.183, 0.183, 0.008, 28):ToModel(), mats.waterWarm, false)

    -- 热气
    steams_ = {}
    ballModel_ = SphereGeometry(0.036, 14, 10):ToModel()
    for i = 1, 3 do
        local node = station:CreateChild("BeefSteam" .. i)
        node:AddTag("NoStaticMerge")
        local a = (i - 1) * math.pi * 2.0 / 3.0
        node.position = Vector3(STATION_X - 0.02 + math.cos(a) * 0.06, 1.10, BASIN_Z + math.sin(a) * 0.06)
        local comp = node:CreateComponent("StaticModel")
        comp.model = SphereGeometry(0.055, 10, 8):ToModel()
        comp.material = mats.steam
        comp.castShadows = false
        steams_[#steams_ + 1] = {
            node = node,
            baseY = 1.10,
            phase = (i - 1) * 0.33,
            speed = 0.22 + i * 0.03,
        }
    end

    -- 旁边的炒锅：凹面锅体 + 锅把 + 油面，温水定型后把丸子倒进来颠锅
    local wok = BeefBalls.BuildWok(station, WOK_X, WOK_NODE_Y, WOK_Z, mats)
    wok:AddTag("NoStaticMerge")
    wok:SetDeepEnabled(false)
    wokNode_ = wok

    local stirOilMat = Material:new()
    stirOilMat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    stirOilMat:SetShaderParameter("MatDiffColor", Variant(Color(0.24, 0.10, 0.04)))
    stirOilMat:SetShaderParameter("MatSpecColor", Variant(Color(0.90, 0.75, 0.50, 1.0)))
    stirOilMat:SetShaderParameter("Metallic", Variant(0.0))
    stirOilMat:SetShaderParameter("Roughness", Variant(0.16))
    local oilNode = station:CreateChild("WokOil")
    oilNode:AddTag("NoStaticMerge")
    oilNode.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
    AddModel(oilNode, CylinderGeometry(0.270, 0.270, 0.010, 28):ToModel(), stirOilMat, false)
    oilNode:SetDeepEnabled(false)
    wokOilNode_ = oilNode

    -- 锅面上的葱花，颠锅时跟着锅一起起伏
    local garnishRoot = station:CreateChild("WokGarnish")
    garnishRoot:AddTag("NoStaticMerge")
    garnishRoot:SetDeepEnabled(false)
    wokGarnishRoot_ = garnishRoot
    wokGarnish_ = {}
    local scallionModel = ChamferBoxGeometry(0.020, 0.005, 0.011, 0.002):ToModel()
    for i = 1, 12 do
        local a = math.random() * math.pi * 2.0
        local r = 0.05 + math.sqrt(math.random()) * 0.20
        local base = Vector3(WOK_X + math.cos(a) * r, WOK_OIL_Y + 0.007, WOK_Z + math.sin(a) * r)
        local node = garnishRoot:CreateChild("WokScallion" .. i)
        node:AddTag("NoStaticMerge")
        node.position = base
        node.rotation = Quaternion(math.random() * 360.0, Vector3.UP)
        AddModel(node, scallionModel, mats.foodGreen, false)
        wokGarnish_[i] = { node = node, base = base, angle = a, radius = r }
    end

    -- 锅里热气
    local steamRoot = station:CreateChild("WokSteamRoot")
    steamRoot:AddTag("NoStaticMerge")
    steamRoot:SetDeepEnabled(false)
    wokSteamRoot_ = steamRoot
    wokSteams_ = {}
    for i = 1, 3 do
        local a = (i - 1) * math.pi * 2.0 / 3.0
        local node = steamRoot:CreateChild("WokSteam" .. i)
        node:AddTag("NoStaticMerge")
        node.position = Vector3(WOK_X + math.cos(a) * 0.08, WOK_RIM_Y + 0.04, WOK_Z + math.sin(a) * 0.08)
        local comp = node:CreateComponent("StaticModel")
        comp.model = SphereGeometry(0.05, 10, 8):ToModel()
        comp.material = mats.steam
        comp.castShadows = false
        wokSteams_[#wokSteams_ + 1] = {
            node = node,
            baseY = WOK_RIM_Y + 0.03,
            phase = (i - 1) * 0.30,
            speed = 0.30 + i * 0.04,
        }
    end

    -- 勺子：平时收在盆边，挖丸子时出现
    local spoon = station:CreateChild("BeefSpoon")
    spoon:AddTag("NoStaticMerge")
    spoon:SetDeepEnabled(false)
    spoonNode_ = spoon
    local spoonHandle = spoon:CreateChild("SpoonHandle")
    spoonHandle.position = Vector3(0.0, 0.02, 0.0)
    AddModel(spoonHandle, ChamferBoxGeometry(0.012, 0.012, 0.16, 0.003):ToModel(), mats.stainless, false)
    local spoonBowl = spoon:CreateChild("SpoonBowl")
    spoonBowl.position = Vector3(0.0, -0.006, -0.09)
    spoonBowl.scale = Vector3(1.0, 0.35, 1.0)
    AddModel(spoonBowl, SphereGeometry(0.045, 12, 8):ToModel(), mats.stainless, false)

    EnsureAudio()
    BeefBalls.Cancel()
end

return BeefBalls
