-- 手打牛肉丸操作台：鲜牛肉用木槌反复捶打成浆 → 手挤出圆丸 → 勺子挖进温水定型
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

-- 木槌摆臂参数
local MALLET_REST = math.rad(44.0)
local MALLET_SWING = 0.26
-- 一颗丸子从砧板飞进温水盆的时长，以及连续出丸子的间隔
local SCOOP_FLY = 0.34
local SCOOP_STEP = 0.38

local DISH_NAME = "牛肉丸"
local DISH_IMAGE = "image/dish_fill_beef_balls.png"
local BEEF_ICON = "image/ingredient_beef_paste_20261214080925.png"

---@type GameMaterials|nil
local mats_
---@type Node|nil
local stationNode_
---@type Node|nil
local beefNode_
---@type StaticModel|nil
local beefModel_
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
---@type Node|nil
local plateNode_ = nil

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

--- 复位肉块：一块完整的鲜牛肉摆在砧板中央
local function ResetBeefBlock()
    local beef = beefNode_
    local model = beefModel_
    local mats = mats_
    if beef == nil or model == nil or mats == nil then
        return
    end
    beef.enabled = true
    beef.scale = Vector3(1, 1, 1)
    model.material = mats.beefRaw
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
    plateNode_ = nil
    if spoonNode_ ~= nil then
        spoonNode_.enabled = false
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
    plateNode_ = nil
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
        if beefModel_ ~= nil and mats_ ~= nil then
            beefModel_.material = mats_.beefPaste
        end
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
    local material = mats_ and mats_.beefPaste
    if material == nil then
        return false
    end
    ballsMade_ = ballsMade_ + 1
    bulge_ = 1.0
    local node = SpawnBoardBall(ballsMade_, material)
    if node == nil then
        return false
    end
    boardBalls_[#boardBalls_ + 1] = { node = node, index = ballsMade_ }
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
        spoonNode_.enabled = true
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

---@return string
function BeefBalls.GetPhase()
    return phase_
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

--- 操作台食材图标（UI 面板用）
---@return string
function BeefBalls.IconPath()
    return BEEF_ICON
end

---@return string
function BeefBalls.DishName()
    return DISH_NAME
end

---@return string
function BeefBalls.DishImage()
    return DISH_IMAGE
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
    plateNode_ = trayNode
    phase_ = PHASE_DONE
    print("[清馨] 手打牛肉丸已装盘，点「离开」端走")
end

--- 推进木槌摆臂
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
        mallet.angle = MALLET_REST * (1.0 - Smooth(u / 0.32))
    else
        mallet.angle = MALLET_REST * Smooth((u - 0.32) / 0.68)
    end
    if u >= 1.0 then
        mallet.swinging = false
        mallet.angle = MALLET_REST
    end
    mallet.node.rotation = Quaternion(math.deg(mallet.angle), Vector3.FORWARD)
end

--- 推进肉块的形变与丸子下锅动画
---@param dt number
local function UpdateCooking(dt)
    if beefNode_ ~= nil then
        if phase_ == PHASE_BEAT then
            local p = beats_ / BEAT_TOTAL
            local sx = (1.0 + 0.16 * p) * (1.0 + 0.10 * squash_)
            local sy = (1.0 - 0.42 * p) * (1.0 - 0.32 * squash_)
            local sz = (1.0 + 0.12 * p) * (1.0 + 0.08 * squash_)
            beefNode_.scale = Vector3(sx, sy, sz)
        elseif phase_ == PHASE_SQUEEZE then
            local s = math.max(0.22, 1.0 - 0.14 * ballsMade_)
            beefNode_.scale = Vector3(1.16 * s * (1.0 + 0.12 * bulge_),
                0.58 * s * (1.0 - 0.22 * bulge_),
                1.12 * s * (1.0 + 0.10 * bulge_))
        elseif phase_ == PHASE_SCOOP or phase_ == PHASE_DONE then
            beefNode_.enabled = ballsMade_ < BALL_TOTAL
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
                spoonNode_.enabled = true
                spoonNode_.position = activeSpoon
            else
                spoonNode_.enabled = false
            end
        end
        if scoop_.t >= scoop_.duration + 0.12 then
            -- 丸子已经全部飞进温水盆，节点仍归水盆动画管理，不能 Remove
            boardBalls_ = {}
            scoop_ = nil
            if spoonNode_ ~= nil then
                spoonNode_.enabled = false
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
        local comp = node:GetComponent("StaticModel") --[[@as StaticModel]]
        if comp ~= nil then
            -- 越往上越淡：直接改材质透明度会污染共享材质，这里用缩放近似
            comp.castShadows = false
        end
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

    -- 鲜牛肉块
    local beef = station:CreateChild("BeefBlock")
    beef:AddTag("NoStaticMerge")
    beef.position = Vector3(STATION_X + 0.08, BOARD_TOP_Y + 0.085, BOARD_Z)
    beefNode_ = beef
    beefModel_ = AddModel(beef, ChamferBoxGeometry(0.32, 0.17, 0.26, 0.03):ToModel(),
        mats.beefRaw, true)

    -- 两根木槌：木柄 + 横置槌头，绕 Z 轴向下摆
    mallets_ = {}
    for i, dz in ipairs({ -0.19, 0.19 }) do
        local pivot = station:CreateChild("BeefMallet" .. i)
        pivot:AddTag("NoStaticMerge")
        pivot.position = Vector3(STATION_X + 0.08, 1.60, BOARD_Z + dz)
        pivot.rotation = Quaternion(math.deg(MALLET_REST), Vector3.FORWARD)
        local handle = pivot:CreateChild("MalletHandle")
        handle.position = Vector3(0, -0.17, 0)
        AddModel(handle, CylinderGeometry(0.013, 0.013, 0.34, 10):ToModel(), mats.woodLight, true)
        local head = pivot:CreateChild("MalletHead")
        head.position = Vector3(0, -0.35, 0)
        head.rotation = Quaternion(90.0, Vector3.RIGHT)
        AddModel(head, CylinderGeometry(0.05, 0.05, 0.16, 14):ToModel(), mats.woodDark, true)
        mallets_[i] = { node = pivot, angle = MALLET_REST, swinging = false, t = 0.0 }
    end
    nextMallet_ = 1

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
    spoon.enabled = false
    spoonNode_ = spoon
    local spoonHandle = spoon:CreateChild("SpoonHandle")
    spoonHandle.position = Vector3(0.0, 0.02, 0.0)
    AddModel(spoonHandle, ChamferBoxGeometry(0.012, 0.012, 0.16, 0.003):ToModel(), mats.stainless, false)
    local spoonBowl = spoon:CreateChild("SpoonBowl")
    spoonBowl.position = Vector3(0.0, -0.006, -0.09)
    spoonBowl.scale = Vector3(1.0, 0.35, 1.0)
    AddModel(spoonBowl, SphereGeometry(0.045, 12, 8):ToModel(), mats.stainless, false)

    -- 操作台的食材说明牌
    U.Box(station, "BeefSign", Vector3(0.02, 0.18, 0.30), mats.accentRed,
        Vector3(STATION_X - 0.36, 1.13, BOARD_Z + 0.02))

    EnsureAudio()
    BeefBalls.Cancel()
end

return BeefBalls
