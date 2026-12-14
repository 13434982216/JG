-- 手打牛肉丸操作台：鲜牛肉用木棍反复捶打成浆 → 手挤出圆丸 → 勺子挖进温水定型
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
local BEAT_TOTAL = 10
local BALL_TOTAL = 6

local PHASE_IDLE = "idle"
local PHASE_BEAT = "beat"
local PHASE_SQUEEZE = "squeeze"
local PHASE_SCOOP = "scoop"
local PHASE_DONE = "done"

-- 木棍：握把在玩家这一侧，棍头向前下方落到肉上
local STICK_PIVOT_X = STATION_X - 0.25
local STICK_PIVOT_Y = 1.62
local MALLET_REST = math.rad(36.0)
local MALLET_STRIKE = math.rad(22.0)
local MALLET_SWING = 0.26
-- 一颗丸子从砧板飞进温水盆的时长，以及连续出丸子的间隔
local SCOOP_FLY = 0.34
local SCOOP_STEP = 0.38

-- 挤丸的手：从玩家方向伸过来，按到肉浆上再收回
local HAND_REST_X, HAND_REST_Y, HAND_REST_Z = 11.40, 1.30, -2.32
local HAND_PRESS_X, HAND_PRESS_Y, HAND_PRESS_Z = 11.56, 1.16, -2.36
local HAND_PRESS_TIME = 0.34

local TEX_BEEF_MINCE = "image/tex_beef_mince_20261214090452.png"
local TEX_BEEF_PASTE = "image/tex_beef_paste_20261214090446.png"

local DISH_NAME = "牛肉丸"
local DISH_IMAGE = "image/dish_fill_beef_balls.png"

---@type GameMaterials|nil
local mats_
---@type Node|nil
local stationNode_
---@type Node|nil
local beefNode_
---@type StaticModel|nil
local beefModel_
-- 肉块 → 半碎肉团 → 肉泥，三段模型随捶打次数切换
---@type Model[]
local beefModels_ = {}
local beefStage_ = 0
-- 鲜牛肉和肉泥各用一张真实肉纹理
---@type Material|nil
local beefRawMat_
---@type Material|nil
local beefPasteMat_
---@type Node[]
local juiceDrops_ = {}
-- 握棍的手，只在捶打阶段出现
---@type Node[]
local beatHands_ = {}
local sticksShown_ = false
---@type Node|nil
local handNode_
---@type Node[]
local fingerNodes_ = {}
local handPressT_ = 1.0
local handShown_ = false
---@type Node|nil
local spoonNode_
---@type Model|nil
local ballModel_

---@class BeefMallet
---@field node Node
---@field angle number
---@field swinging boolean
---@field t number
---@type BeefMallet[]
local mallets_ = {}
local nextMallet_ = 1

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

local phase_ = PHASE_IDLE
local beats_ = 0
local ballsMade_ = 0
local squash_ = 0.0
local bulge_ = 0.0
local time_ = 0.0

-- 音效
local BEAT_SOUND = "audio/sfx/beat_beef.mp3"
local SQUEEZE_SOUND = "audio/sfx/squeeze_beef_ball.mp3"
local SPLASH_SOUND = "audio/sfx/beef_ball_water.mp3"
---@type Sound|nil
local beatSound_
---@type Sound|nil
local squeezeSound_
---@type Sound|nil
local splashSound_
---@type SoundSource[]
local beatSources_ = {}
local beatSourceIndex_ = 0
---@type SoundSource|nil
local squeezeSource_
---@type SoundSource|nil
local splashSource_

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
        if beatSound_ == nil or squeezeSound_ == nil or splashSound_ == nil then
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

--- 当前捶打进度对应的肉块形态（1 块 / 2 碎肉团 / 3 肉泥）
---@param beats integer
---@return integer
local function BeefStageFor(beats)
    if beats >= 6 then
        return 3
    end
    if beats >= 3 then
        return 2
    end
    return 1
end

--- 切换肉块模型与纹理（前两段是粗绞鲜牛肉，最后一段是肉泥）
---@param stage integer
local function ApplyBeefStage(stage)
    local model = beefModel_
    if model == nil or beefModels_[stage] == nil or beefStage_ == stage then
        return
    end
    beefStage_ = stage
    model.model = beefModels_[stage]
    local mat = beefRawMat_
    if stage >= 3 then
        mat = beefPasteMat_
    end
    if mat ~= nil then
        model.material = mat
    end
end

--- 复位肉块：一块完整的鲜牛肉摆在砧板中央
local function ResetBeefBlock()
    local beef = beefNode_
    local model = beefModel_
    if beef == nil or model == nil then
        return
    end
    beefStage_ = 0
    beef.enabled = true
    beef.scale = Vector3(1, 1, 1)
    beef.position = Vector3(STATION_X + 0.08, BOARD_TOP_Y, BOARD_Z)
    ApplyBeefStage(1)
    for _, drop in ipairs(juiceDrops_) do
        drop.enabled = false
    end
end

--- 取消/收尾：清掉场内所有半成品，回到待机状态
function BeefBalls.Cancel()
    ClearBoardBalls()
    ClearWaterBalls()
    scoop_ = nil
    phase_ = PHASE_IDLE
    beats_ = 0
    ballsMade_ = 0
    squash_ = 0.0
    bulge_ = 0.0
    if spoonNode_ ~= nil then
        spoonNode_:SetDeepEnabled(false)
    end
    ResetBeefBlock()
end

--- 开始一板新的牛肉丸
---@return boolean
function BeefBalls.Start()
    if not BeefBalls.CanStart() then
        return false
    end
    ClearBoardBalls()
    ClearWaterBalls()
    scoop_ = nil
    phase_ = PHASE_BEAT
    beats_ = 0
    ballsMade_ = 0
    squash_ = 0.0
    bulge_ = 0.0
    ResetBeefBlock()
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
    if phase_ ~= PHASE_BEAT or beefNode_ == nil then
        return false
    end
    if beats_ >= BEAT_TOTAL then
        return false
    end
    beats_ = beats_ + 1
    squash_ = 1.0
    local mallet = mallets_[nextMallet_]
    if mallet ~= nil then
        mallet.swinging = true
        mallet.t = 0.0
        nextMallet_ = nextMallet_ % #mallets_ + 1
    end
    PlayBeatSound()
    if beats_ >= BEAT_TOTAL then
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
    bulge_ = 1.0
    handPressT_ = 0.0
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
    local floorY = Tray.FloorTop() + 0.034
    for i = 1, BALL_TOTAL do
        local col = (i - 1) % 3
        local row = (i - 1) // 3
        local node = trayNode:CreateChild("BeefBall" .. i)
        node:AddTag("NoStaticMerge")
        node:AddTag("NoCollision")
        node.position = Vector3((col - 1) * 0.076, floorY, (row - 0.5) * 0.086)
        AddModel(node, ballModel, mats.beefBall, false)
    end
    phase_ = PHASE_DONE
    print("[清馨] 手打牛肉丸已装盘，点「离开」端走")
end

--- 推进木棍摆臂
---@param mallet BeefMallet
---@param dt number
local function UpdateMallet(mallet, dt)
    if not mallet.swinging then
        mallet.angle = MALLET_REST
        return
    end
    mallet.t = mallet.t + dt
    local u = Clamp(mallet.t / MALLET_SWING, 0.0, 1.0)
    if u < 0.32 then
        mallet.angle = Lerp(MALLET_REST, MALLET_STRIKE, Smooth(u / 0.32))
    else
        mallet.angle = Lerp(MALLET_STRIKE, MALLET_REST, Smooth((u - 0.32) / 0.68))
    end
    if u >= 1.0 then
        mallet.swinging = false
        mallet.angle = MALLET_REST
    end
    mallet.node.rotation = Quaternion(math.deg(mallet.angle), Vector3.FORWARD)
end

--- 推进肉块形态：捶打中逐段变扁，挤丸时整体缩小
local function UpdateBeefVisual()
    local beef = beefNode_
    local model = beefModel_
    if beef == nil or model == nil then
        return
    end
    local stage = 3
    if phase_ == PHASE_BEAT then
        stage = BeefStageFor(beats_)
    elseif phase_ == PHASE_IDLE then
        stage = 1
    end
    ApplyBeefStage(stage)
    beef.enabled = phase_ ~= PHASE_SCOOP and phase_ ~= PHASE_DONE
    if not beef.enabled then
        return
    end
    local sx = 1.0
    local sy = 1.0
    local sz = 1.0
    if phase_ == PHASE_BEAT then
        local p = beats_ / BEAT_TOTAL
        sx = (1.0 + 0.10 * p) * (1.0 + 0.10 * squash_)
        sy = (1.0 - 0.22 * p) * (1.0 - 0.26 * squash_)
        sz = (1.0 + 0.08 * p) * (1.0 + 0.08 * squash_)
    elseif phase_ == PHASE_SQUEEZE then
        local s = math.max(0.22, 1.0 - 0.14 * ballsMade_)
        sx = s * (1.0 + 0.10 * bulge_)
        sy = s * (1.0 - 0.18 * bulge_)
        sz = s * (1.0 + 0.08 * bulge_)
    end
    beef.scale = Vector3(sx, sy, sz)
    beef.position = Vector3(STATION_X + 0.08, BOARD_TOP_Y, BOARD_Z)
    -- 汁水点随捶打逐渐溅到砧板上
    for i, drop in ipairs(juiceDrops_) do
        drop.enabled = phase_ == PHASE_BEAT and beats_ >= i * 2
    end
end

--- 木棍和握棍的手只在捶打阶段出现
local function UpdateSticks()
    local show = phase_ == PHASE_BEAT
    if show == sticksShown_ then
        return
    end
    sticksShown_ = show
    for _, mallet in ipairs(mallets_) do
        mallet.node:SetDeepEnabled(show)
    end
    for _, hand in ipairs(beatHands_) do
        hand:SetDeepEnabled(show)
    end
end

--- 挤丸的手：下压时手指收拢，松手后回到砧板前待命
---@param dt number
local function UpdateHand(dt)
    local hand = handNode_
    if hand == nil then
        return
    end
    local show = phase_ == PHASE_SQUEEZE
    if show ~= handShown_ then
        handShown_ = show
        hand:SetDeepEnabled(show)
    end
    if not show then
        handPressT_ = 1.0
        return
    end
    handPressT_ = math.min(1.0, handPressT_ + dt / HAND_PRESS_TIME)
    local w = math.sin(math.pi * handPressT_)
    local hover = math.sin(time_ * 3.2) * 0.004
    hand.position = Vector3(
        Lerp(HAND_REST_X, HAND_PRESS_X, w),
        Lerp(HAND_REST_Y, HAND_PRESS_Y, w) + hover,
        Lerp(HAND_REST_Z, HAND_PRESS_Z, w))
    hand.rotation = Quaternion(-18.0, Vector3.UP)
        * Quaternion(math.deg(-16.0 - 26.0 * w), Vector3.FORWARD)
    for _, finger in ipairs(fingerNodes_) do
        finger.rotation = Quaternion(math.deg(-32.0 - 30.0 * w), Vector3.FORWARD)
    end
end

--- 推进肉块的形变与丸子下锅动画
---@param dt number
local function UpdateCooking(dt)
    UpdateBeefVisual()
    UpdateSticks()
    UpdateHand(dt)

    -- 挤出的丸子先小后大，跟着手下压弹到砧板上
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
            -- 丸子已经全部飞进温水盆，节点仍归水盆动画管理，不能 Remove
            boardBalls_ = {}
            scoop_ = nil
            if spoonNode_ ~= nil then
                spoonNode_:SetDeepEnabled(false)
            end
            PlateBalls()
        end
    end
end

--- 每帧推进操作台动画
---@param dt number
function BeefBalls.Update(dt)
    time_ = time_ + dt
    for _, mallet in ipairs(mallets_) do
        UpdateMallet(mallet, dt)
    end
    squash_ = math.max(0.0, squash_ - dt * 7.0)
    bulge_ = math.max(0.0, bulge_ - dt * 5.0)
    UpdateCooking(dt)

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

    ---@param parts ProceduralGeometry[]
    ---@return Model
    local function MergeMeat(parts)
        local merged = MergeGeometries(parts, false)
        if merged == nil then
            -- 合并失败时退回一个简单的肉团，别让操作台消失
            return SphereGeometry(0.16, 16, 12):Scale(1.1, 0.45, 1.0):Translate(0, 0.072, 0):ToModel()
        end
        return merged:ToModel()
    end

    -- 三段肉都由多个不规则肉块拼成，轮廓毛糙，不像一个光滑的球
    -- 每段模型底面都在 y=0，节点贴板缩放时不会离开砧板
    local stage1 = MergeMeat({
        ChamferBoxGeometry(0.30, 0.15, 0.25, 0.022):Translate(0, 0.075, 0),
        SphereGeometry(0.055, 12, 9):Scale(1.15, 0.70, 0.95):Translate(0.10, 0.135, 0.06),
        SphereGeometry(0.050, 12, 9):Scale(1.00, 0.65, 1.10):Translate(-0.09, 0.130, -0.07),
        SphereGeometry(0.045, 12, 9):Scale(1.20, 0.60, 1.00):Translate(0.02, 0.150, 0.10),
        SphereGeometry(0.042, 12, 9):Scale(1.00, 0.70, 1.20):Translate(-0.05, 0.140, 0.09),
        SphereGeometry(0.048, 12, 9):Scale(1.10, 0.65, 1.00):Translate(0.08, 0.120, -0.09),
    })
    local stage2 = MergeMeat({
        SphereGeometry(0.155, 20, 14):Scale(1.15, 0.52, 0.95):Translate(0, 0.0806, 0),
        SphereGeometry(0.055, 12, 10):Scale(1.25, 0.65, 1.05):Translate(0.14, 0.050, -0.05),
        SphereGeometry(0.050, 12, 10):Scale(1.20, 0.70, 1.15):Translate(-0.13, 0.045, 0.06),
        SphereGeometry(0.048, 12, 10):Scale(1.30, 0.60, 1.00):Translate(0.02, 0.055, 0.14),
        SphereGeometry(0.045, 12, 10):Scale(1.10, 0.70, 1.25):Translate(-0.03, 0.055, -0.14),
        SphereGeometry(0.050, 12, 10):Scale(1.20, 0.62, 1.10):Translate(0.10, 0.050, 0.11),
        -- 顶面再叠几块碎肉，别让轮廓是个光溜溜的半球
        SphereGeometry(0.040, 10, 8):Scale(1.20, 0.80, 1.00):Translate(0.06, 0.140, 0.03),
        SphereGeometry(0.038, 10, 8):Scale(1.10, 0.85, 1.15):Translate(-0.05, 0.145, -0.04),
        SphereGeometry(0.036, 10, 8):Scale(1.25, 0.75, 1.05):Translate(0.00, 0.135, 0.09),
    })
    local stage3 = MergeMeat({
        SphereGeometry(0.170, 22, 16):Scale(1.10, 0.46, 0.95):Translate(0, 0.0782, 0),
        SphereGeometry(0.060, 12, 10):Scale(1.30, 0.60, 1.10):Translate(0.15, 0.040, 0.04),
        SphereGeometry(0.055, 12, 10):Scale(1.20, 0.65, 1.20):Translate(-0.14, 0.038, -0.05),
        SphereGeometry(0.050, 12, 10):Scale(1.35, 0.60, 1.05):Translate(0.0, 0.040, 0.14),
        SphereGeometry(0.050, 12, 10):Scale(1.15, 0.65, 1.30):Translate(-0.02, 0.038, -0.14),
        -- 肉泥表面几团鼓起，保留手打的黏稠起伏
        SphereGeometry(0.045, 10, 8):Scale(1.30, 0.75, 1.10):Translate(0.07, 0.135, 0.04),
        SphereGeometry(0.042, 10, 8):Scale(1.15, 0.80, 1.25):Translate(-0.06, 0.140, -0.03),
        SphereGeometry(0.040, 10, 8):Scale(1.25, 0.70, 1.05):Translate(0.00, 0.130, 0.10),
    })
    beefModels_ = { stage1, stage2, stage3 }

    local beef = station:CreateChild("BeefBlock")
    beef:AddTag("NoStaticMerge")
    beefNode_ = beef
    local rawMat = beefRawMat_ or mats.beefRaw
    beefModel_ = AddModel(beef, beefModels_[1], rawMat, true)
    beefStage_ = 1

    -- 握棍的手：固定握把处，手臂朝玩家方向伸出
    ---@param parent Node
    ---@param name string
    ---@param pos Vector3
    ---@return Node
    local function BuildGripHand(parent, name, pos)
        local fist = parent:CreateChild(name)
        fist.position = pos
        local palm = fist:CreateChild("Palm")
        AddModel(palm, ChamferBoxGeometry(0.075, 0.072, 0.075, 0.02):ToModel(), mats.handSkin, true)
        for k = 1, 3 do
            local finger = fist:CreateChild("Finger" .. k)
            finger.position = Vector3(0.016, -0.024 + k * 0.022, 0.005)
            finger.rotation = Quaternion(90.0, Vector3.RIGHT)
            AddModel(finger, CylinderGeometry(0.011, 0.011, 0.078, 8):ToModel(), mats.handSkin, true)
        end
        local thumb = fist:CreateChild("Thumb")
        thumb.position = Vector3(0.018, 0.030, -0.032)
        thumb.rotation = Quaternion(32.0, Vector3.UP) * Quaternion(90.0, Vector3.RIGHT)
        AddModel(thumb, CylinderGeometry(0.012, 0.010, 0.060, 8):ToModel(), mats.handSkin, true)
        local wrist = fist:CreateChild("Wrist")
        wrist.position = Vector3(-0.062, -0.004, 0.0)
        wrist.rotation = Quaternion(-90.0, Vector3.FORWARD)
        AddModel(wrist, CylinderGeometry(0.026, 0.030, 0.11, 12):ToModel(), mats.handSkin, true)
        local sleeve = fist:CreateChild("Sleeve")
        sleeve.position = Vector3(-0.19, -0.004, 0.0)
        sleeve.rotation = Quaternion(-90.0, Vector3.FORWARD)
        AddModel(sleeve, CylinderGeometry(0.030, 0.034, 0.16, 12):ToModel(), mats.chefSleeve, true)
        return fist
    end

    -- 两根长木棍：握把在玩家一侧，棍头向前下方落到肉上
    mallets_ = {}
    beatHands_ = {}
    sticksShown_ = false
    for i, dz in ipairs({ -0.11, 0.11 }) do
        local stickZ = BOARD_Z + dz
        local pivot = station:CreateChild("BeefStick" .. i)
        pivot:AddTag("NoStaticMerge")
        pivot.position = Vector3(STICK_PIVOT_X, STICK_PIVOT_Y, stickZ)
        pivot.rotation = Quaternion(math.deg(MALLET_REST), Vector3.FORWARD)
        local grip = pivot:CreateChild("StickGrip")
        grip.position = Vector3(0, -0.07, 0)
        AddModel(grip, CylinderGeometry(0.021, 0.023, 0.11, 10):ToModel(), mats.clothDark, true)
        local shaft = pivot:CreateChild("StickShaft")
        shaft.position = Vector3(0, -0.285, 0)
        AddModel(shaft, CylinderGeometry(0.015, 0.020, 0.34, 10):ToModel(), mats.woodLight, true)
        local tip = pivot:CreateChild("StickTip")
        tip.position = Vector3(0, -0.465, 0)
        tip.scale = Vector3(1.0, 0.85, 1.0)
        AddModel(tip, SphereGeometry(0.024, 10, 8):ToModel(), mats.woodDark, true)
        pivot:SetDeepEnabled(false)
        mallets_[i] = { node = pivot, angle = MALLET_REST, swinging = false, t = 0.0 }

        local gripPos = Vector3(
            STICK_PIVOT_X + 0.07 * math.sin(MALLET_REST),
            STICK_PIVOT_Y - 0.07 * math.cos(MALLET_REST),
            stickZ)
        local gripHand = BuildGripHand(station, "BeefGripHand" .. i, gripPos)
        gripHand:SetDeepEnabled(false)
        beatHands_[i] = gripHand
    end
    nextMallet_ = 1

    -- 捶打时溅到砧板上的肉汁点
    juiceDrops_ = {}
    ---@type number[][]
    local dropSpots = {
        { 11.36, -2.50 }, { 11.70, -2.52 }, { 11.31, -2.29 },
        { 11.74, -2.19 }, { 11.44, -2.55 }, { 11.62, -2.12 },
    }
    for i, spot in ipairs(dropSpots) do
        local node = station:CreateChild("BeefJuice" .. i)
        node.position = Vector3(spot[1], BOARD_TOP_Y + 0.004, spot[2])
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

    -- 挤丸的手：手掌 + 四指 + 拇指 + 白色厨师袖口，从玩家方向伸过来
    local hand = station:CreateChild("BeefHand")
    hand:AddTag("NoStaticMerge")
    hand:SetDeepEnabled(false)
    hand.position = Vector3(HAND_REST_X, HAND_REST_Y, HAND_REST_Z)
    handNode_ = hand
    fingerNodes_ = {}

    local palm = hand:CreateChild("HandPalm")
    AddModel(palm, ChamferBoxGeometry(0.095, 0.030, 0.086, 0.012):ToModel(), mats.handSkin, true)

    local wrist = hand:CreateChild("HandWrist")
    wrist.position = Vector3(-0.075, 0.0, 0.0)
    wrist.rotation = Quaternion(-90.0, Vector3.FORWARD)
    AddModel(wrist, CylinderGeometry(0.024, 0.028, 0.10, 12):ToModel(), mats.handSkin, true)

    local sleeve = hand:CreateChild("HandSleeve")
    sleeve.position = Vector3(-0.20, 0.0, 0.0)
    sleeve.rotation = Quaternion(-90.0, Vector3.FORWARD)
    AddModel(sleeve, CylinderGeometry(0.028, 0.032, 0.17, 12):ToModel(), mats.chefSleeve, true)

    -- 四根手指指向前方（+X），按压时向下收拢；指根加指节，看清是手背
    for i, dz in ipairs({ -0.032, -0.011, 0.011, 0.032 }) do
        local knuckle = hand:CreateChild("Knuckle" .. i)
        knuckle.position = Vector3(0.046, 0.014, dz)
        AddModel(knuckle, SphereGeometry(0.013, 8, 6):ToModel(), mats.handSkin, true)
        local finger = hand:CreateChild("Finger" .. i)
        finger.position = Vector3(0.052, -0.006, dz)
        finger.rotation = Quaternion(-26.0, Vector3.FORWARD)
        local seg = finger:CreateChild("FingerSeg")
        seg.position = Vector3(0.030, 0.0, 0.0)
        seg.rotation = Quaternion(-90.0, Vector3.FORWARD)
        AddModel(seg, CylinderGeometry(0.0095, 0.0085, 0.060, 8):ToModel(), mats.handSkin, true)
        local tip = finger:CreateChild("FingerTip")
        tip.position = Vector3(0.060, 0.0, 0.0)
        AddModel(tip, SphereGeometry(0.0095, 8, 6):ToModel(), mats.handSkin, true)
        fingerNodes_[i] = finger
    end

    -- 拇指在侧边，微微朝向肉浆
    local thumb = hand:CreateChild("Thumb")
    thumb.position = Vector3(0.012, -0.004, 0.044)
    thumb.rotation = Quaternion(-38.0, Vector3.UP)
    local thumbSeg = thumb:CreateChild("ThumbSeg")
    thumbSeg.position = Vector3(0.026, 0.0, 0.0)
    thumbSeg.rotation = Quaternion(-90.0, Vector3.FORWARD)
    AddModel(thumbSeg, CylinderGeometry(0.0105, 0.0095, 0.048, 8):ToModel(), mats.handSkin, true)
    local thumbTip = thumb:CreateChild("ThumbTip")
    thumbTip.position = Vector3(0.050, 0.0, 0.0)
    AddModel(thumbTip, SphereGeometry(0.0105, 8, 6):ToModel(), mats.handSkin, true)

    EnsureAudio()
    BeefBalls.Cancel()
end

return BeefBalls
