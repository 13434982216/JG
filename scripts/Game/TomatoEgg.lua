-- 番茄炒鸡蛋操作台：案板上先把番茄切块 → 和蛋液一起下锅 → 旁边炒锅颠锅 → 装盘出餐
-- 成品对应前台餐槽 / 出餐单里的「番茄滑蛋」
local U = require("Game.Util")
local Tray = require("Game.Tray")
local Dishes = require("Game.Dishes")
local BeefBalls = require("Game.BeefBalls")

local TomatoEgg = {}

-- 操作台贴在后墙台面：番茄案板在两口炒锅与炖锅之间，蛋液碗靠炖锅一侧
local STATION_X = 11.5
local BOARD_Z = 1.62
local BOARD_TOP_Y = 1.010
local BOARD_TRAY_Y = 1.012
local COUNTER_TOP_Y = 0.960
local EGG_BOWL_X = 11.5
local EGG_BOWL_Z = 1.99
-- 玩家站多近可以开始操作
local NEAR_DIST = 1.85
local NEAR_CENTER_Z = (BOARD_Z + 0.7) * 0.5

-- 后墙台面右侧那口炒锅（z = 0.7，由本模块自建，颠锅时整体起伏）
local WOK_X = 11.5
local WOK_Z = 0.7
local WOK_NODE_Y = 1.13
local WOK_RIM_Y = 1.222
local WOK_OIL_Y = 1.165

local PHASE_IDLE = "idle"
local PHASE_CUT = "cut"
local PHASE_LOAD = "load"
local PHASE_TOSS = "toss"
local PHASE_DONE = "done"

-- 3 个番茄，每个切 2 刀
local TOMATO_COUNT = 3
local CUT_PER_TOMATO = 2
local CUT_TOTAL = TOMATO_COUNT * CUT_PER_TOMATO
-- 颠几下算熟
local TOSS_TOTAL = 8
local TOSS_TIME = 0.55
local CUT_DOWN_TIME = 0.15
local CUT_HOLD_TIME = 0.05
local CUT_UP_TIME = 0.16
-- 最后一刀切完稍停一下再下锅，让切好的番茄露个脸
local CUT_LINGER = 0.30
local LOAD_FLY = 0.40
local LOAD_STEP = 0.026
local EGG_PIECE_COUNT = 10

local DISH_NAME = "番茄滑蛋"
local DISH_IMAGE = "image/dish_fill_tomato_egg.png"
local TEX_TOMATO_SKIN = "image/tex_tomato_skin.png"
local CUT_SOUND_PATH = "audio/sfx/chop_trotter.mp3"
local STIR_SOUND_PATH = "audio/sfx/stir_fry_beef.mp3"

---@type GameMaterials|nil
local mats_
---@type Node|nil
local stationNode_
---@type Material|nil
local tomatoSkinMat_
---@type Material|nil
local tomatoRawMat_
---@type Material|nil
local tomatoCookedMat_
---@type Material|nil
local eggRawMat_
---@type Material|nil
local eggCookedMat_
---@type Material|nil
local eggLiquidMat_
---@type Model|nil
local tomatoModel_
---@type Model|nil
local calyxModel_
---@type Model|nil
local wedgeModel_
---@type Node|nil
local knifeNode_
---@type Node|nil
local bowlLiquidNode_
---@type Node|nil
local wokNode_
---@type Node|nil
local wokOilNode_
---@type Node|nil
local wokGarnishRoot_
---@type Node|nil
local wokSteamRoot_

---@class TomatoPiece
---@field node Node
---@field comp StaticModel
---@field kind string
---@field home Vector3
---@field homeRot Quaternion
---@field baseScale number
---@field wokBase Vector3
---@field angle number
---@field radius number
---@field phase number
---@field spin number
---@field baseRot Quaternion

---@class TomatoEntry
---@field x number
---@field z number
---@field radius number
---@field wholeNode Node
---@field wedges TomatoPiece[]
---@field stage integer
---@field pop number
---@type TomatoEntry[]
local tomatoes_ = {}
---@type TomatoPiece[]
local eggPieces_ = {}
---@type TomatoPiece[]
local wokPieces_ = {}
---@type { node: Node, base: Vector3, angle: number, radius: number }[]
local wokGarnish_ = {}
---@type { node: Node, baseY: number, phase: number, speed: number }[]
local wokSteams_ = {}
---@type Node[]
local juiceDrops_ = {}

---@class TomatoLoadItem
---@field piece TomatoPiece
---@field from Vector3
---@field fromRot Quaternion
---@field fromScale number
---@field to Vector3
---@field toRot Quaternion
---@field targetScale number
---@field start number
---@field done boolean
---@field arcHeight number
---@type { t: number, items: TomatoLoadItem[], duration: number }|nil
local load_ = nil
local loadSizzleDone_ = false

---@class TomatoCutAnim
---@field t number
---@field impact boolean
---@field tomatoIndex integer
---@field x number
---@field z number
---@field startY number
---@field endY number
---@type TomatoCutAnim|nil
local cut_ = nil
local cutLinger_ = 0.0

local phase_ = PHASE_IDLE
local cuts_ = 0
local tossCount_ = 0
local tossAnimT_ = 1.0
local cookedVisual_ = false
local time_ = 0.0
-- 案板上有暂存的餐盘时藏起待机番茄，避免穿进盘子里
local boardHiddenForTray_ = false

---@type Sound|nil
local cutSound_
---@type Sound|nil
local stirSound_
---@type SoundSource|nil
local cutSource_
---@type SoundSource|nil
local stirSource_

-- 三个番茄在案板上的落点与大小
---@type { x: number, z: number, r: number }[]
local TOMATO_SPOTS = {
    { x = STATION_X - 0.065, z = BOARD_Z - 0.085, r = 0.054 },
    { x = STATION_X + 0.070, z = BOARD_Z - 0.025, r = 0.058 },
    { x = STATION_X - 0.015, z = BOARD_Z + 0.095, r = 0.055 },
}

-- 每个番茄切成 4 瓣后，番茄瓣散开的位置
---@type { x: number, z: number, yaw: number, lift: number, scale: number }[]
local WEDGE_OFFSETS = {
    { x = -0.032, z = -0.014, yaw = 20.0, lift = 0.000, scale = 1.00 },
    { x = 0.030, z = -0.026, yaw = -55.0, lift = 0.002, scale = 0.95 },
    { x = -0.022, z = 0.030, yaw = 70.0, lift = 0.001, scale = 1.02 },
    { x = 0.032, z = 0.028, yaw = 150.0, lift = 0.000, scale = 0.98 },
}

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

---@param color Color
---@param metallic number
---@param roughness number
---@param spec? Color
---@return Material
local function Solid(color, metallic, roughness, spec)
    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    material:SetShaderParameter("MatDiffColor", Variant(color))
    material:SetShaderParameter("MatSpecColor", Variant(spec or Color(0.35, 0.35, 0.35, 1.0)))
    material:SetShaderParameter("Metallic", Variant(metallic))
    material:SetShaderParameter("Roughness", Variant(roughness))
    return material
end

---@param texturePath string
---@param roughness number
---@return Material
local function TexturedMaterial(texturePath, roughness)
    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    local texture = cache:GetResource("Texture2D", texturePath)
    if texture ~= nil then
        material:SetTexture(TU_DIFFUSE, texture)
    end
    material:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    material:SetShaderParameter("MatSpecColor", Variant(Color(0.30, 0.30, 0.30, 1.0)))
    material:SetShaderParameter("Metallic", Variant(0.0))
    material:SetShaderParameter("Roughness", Variant(roughness))
    return material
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

---@param sound Sound|nil
---@param source SoundSource|nil
---@param rate number
---@param volume? number
local function PlayOneShot(sound, source, rate, volume)
    if sound == nil or source == nil then
        return
    end
    source:Play(sound, sound:GetFrequency() * (rate or 1.0), volume or 1.0)
end

---@param parent Node
local function EnsureAudio(parent)
    if cutSource_ ~= nil then
        return
    end
    cutSound_ = cache:GetResource("Sound", CUT_SOUND_PATH)
    stirSound_ = cache:GetResource("Sound", STIR_SOUND_PATH)
    if cutSound_ == nil or stirSound_ == nil then
        print("[清馨] 番茄炒鸡蛋音效加载失败")
    end
    local cutNode = parent:CreateChild("TomatoCutAudio")
    cutNode:AddTag("NoStaticMerge")
    cutSource_ = cutNode:CreateComponent("SoundSource")
    if cutSource_ ~= nil then cutSource_.soundType = SOUND_EFFECT end
    local stirNode = parent:CreateChild("TomatoStirAudio")
    stirNode:AddTag("NoStaticMerge")
    stirSource_ = stirNode:CreateComponent("SoundSource")
    if stirSource_ ~= nil then stirSource_.soundType = SOUND_EFFECT end
end

--- 炒锅里第 index 件食材的基准落点（黄金角均匀摊开）
---@param index integer
---@param count integer
---@param y number
---@param seed number
---@return Vector3
---@return number
---@return number
local function WokSpot(index, count, y, seed)
    local a = (index - 1) * 2.399963 + seed
    local r = 0.045 + math.sqrt((index - 0.5) / count) * 0.165
    return Vector3(WOK_X + math.cos(a) * r, y, WOK_Z + math.sin(a) * r), a, r
end

--- 把案板和碗里的食材恢复成待机状态
---@param showWhole boolean 是否显示整颗番茄和碗里的蛋液
local function ResetBoard(showWhole)
    for _, entry in ipairs(tomatoes_) do
        entry.stage = 0
        entry.pop = 1.0
        entry.wholeNode:SetDeepEnabled(showWhole)
        for _, w in ipairs(entry.wedges) do
            w.node:SetDeepEnabled(false)
            w.node.position = w.home
            w.node.rotation = w.homeRot
            w.node.scale = Vector3(w.baseScale, w.baseScale, w.baseScale)
            if tomatoRawMat_ ~= nil then
                w.comp.material = tomatoRawMat_
            end
        end
    end
    for _, drop in ipairs(juiceDrops_) do
        drop.enabled = false
    end
    for _, e in ipairs(eggPieces_) do
        e.node:SetDeepEnabled(false)
        e.node.position = e.home
        e.node.rotation = Quaternion()
        e.node.scale = Vector3(e.baseScale, e.baseScale, e.baseScale)
        if eggRawMat_ ~= nil then
            e.comp.material = eggRawMat_
        end
    end
    if bowlLiquidNode_ ~= nil then
        bowlLiquidNode_:SetDeepEnabled(showWhole)
    end
end

--- 隐藏并复位炒锅、锅内食材、油面、葱花和热气
local function ClearWok()
    load_ = nil
    loadSizzleDone_ = false
    wokPieces_ = {}
    tossCount_ = 0
    tossAnimT_ = 1.0
    cookedVisual_ = false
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
    for _, g in ipairs(wokGarnish_) do
        g.node.position = g.base
    end
end

--- 切下一刀后更新这颗番茄的案板造型
---@param entry TomatoEntry
local function ApplyCutVisual(entry)
    entry.stage = entry.stage + 1
    entry.pop = 0.0
    entry.wholeNode:SetDeepEnabled(false)
    local visible = (entry.stage == 1) and 2 or #entry.wedges
    local stageFactor = (entry.stage == 1) and 1.16 or 1.0
    for i, w in ipairs(entry.wedges) do
        local show = i <= visible
        w.node:SetDeepEnabled(show)
        if show then
            w.node.position = w.home
            w.node.rotation = w.homeRot
            local s = w.baseScale * stageFactor * 0.55
            w.node.scale = Vector3(s, s, s)
        end
    end
end

--- 切块后的轻微弹出动画（只是视觉，不推进进度）
---@param dt number
local function UpdateBoardVisuals(dt)
    for _, entry in ipairs(tomatoes_) do
        if entry.stage > 0 and entry.pop < 1.0 then
            entry.pop = math.min(1.0, entry.pop + dt / 0.16)
            local k = Smooth(entry.pop)
            local visible = (entry.stage == 1) and 2 or #entry.wedges
            local stageFactor = (entry.stage == 1) and 1.16 or 1.0
            for i, w in ipairs(entry.wedges) do
                if i <= visible then
                    local s = w.baseScale * stageFactor * (0.55 + 0.45 * k)
                    w.node.scale = Vector3(s, s, s)
                end
            end
        end
    end
end

--- 切番茄动画（落刀瞬间才真正切下）
---@param dt number
local function UpdateCut(dt)
    if cut_ == nil then
        return
    end
    local c = cut_
    local knife = knifeNode_
    c.t = c.t + dt
    if not c.impact then
        local k = Clamp(c.t / CUT_DOWN_TIME, 0.0, 1.0)
        local e = k * k
        if knife ~= nil then
            knife.position = Vector3(c.x, Lerp(c.startY, c.endY, e), c.z)
        end
        if k >= 1.0 then
            c.impact = true
            c.t = 0.0
            PlayOneShot(cutSound_, cutSource_, 1.12 + math.random() * 0.10, 0.75)
            local entry = tomatoes_[c.tomatoIndex]
            if entry ~= nil then
                ApplyCutVisual(entry)
            end
            cuts_ = cuts_ + 1
            for i, drop in ipairs(juiceDrops_) do
                drop.enabled = cuts_ >= i
            end
        end
    elseif c.t >= CUT_HOLD_TIME then
        local k = Clamp((c.t - CUT_HOLD_TIME) / CUT_UP_TIME, 0.0, 1.0)
        if knife ~= nil then
            knife.position = Vector3(c.x, Lerp(c.endY, c.startY, Smooth(k)), c.z)
        end
        if k >= 1.0 then
            if knife ~= nil then
                knife:SetDeepEnabled(false)
            end
            cut_ = nil
            if cuts_ >= CUT_TOTAL then
                cutLinger_ = CUT_LINGER
            end
        end
    end
end

--- 完成后装盘（成品直接摆成前台同款菜面）
local function PlateDish()
    if mats_ == nil or stationNode_ == nil then
        return
    end
    local trayNode = Tray.BeginOnBoard(Vector3(STATION_X, BOARD_TRAY_Y, BOARD_Z), DISH_NAME, DISH_IMAGE, false)
    if trayNode == nil then
        print("[清馨] 番茄炒鸡蛋装盘失败：餐盘被占用")
        return
    end
    local dishNode = trayNode:CreateChild("TomatoEggDish")
    dishNode:AddTag("NoStaticMerge")
    dishNode:AddTag("NoCollision")
    Dishes.BuildMound(dishNode, DISH_IMAGE)
    ClearWok()
    ResetBoard(false)
    phase_ = PHASE_DONE
    print("[清馨] 番茄炒鸡蛋已装盘，点「离开」端走")
end

--- 切完番茄后，番茄瓣和蛋液一起飞进炒锅
local function StartWokLoad()
    phase_ = PHASE_LOAD
    loadSizzleDone_ = false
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
    if wokSteamRoot_ ~= nil then
        wokSteamRoot_:SetDeepEnabled(true)
    end
    if bowlLiquidNode_ ~= nil then
        bowlLiquidNode_:SetDeepEnabled(false)
    end

    local wedgeTotal = 0
    for _, entry in ipairs(tomatoes_) do
        wedgeTotal = wedgeTotal + #entry.wedges
    end
    local totalCount = wedgeTotal + #eggPieces_
    ---@type TomatoLoadItem[]
    local items = {}
    local wedgeIndex = 0
    for _, entry in ipairs(tomatoes_) do
        for _, w in ipairs(entry.wedges) do
            wedgeIndex = wedgeIndex + 1
            local spot, ang, r = WokSpot(wedgeIndex, totalCount,
                WOK_OIL_Y + 0.016 + (wedgeIndex % 3) * 0.004, 0.4)
            w.wokBase = spot
            w.angle = ang
            w.radius = r
            w.baseRot = Quaternion(math.random() * 360.0, Vector3.UP)
            items[#items + 1] = {
                piece = w,
                from = w.node.position,
                fromRot = w.node.rotation,
                fromScale = w.node.scale.x,
                to = spot,
                toRot = w.baseRot,
                targetScale = w.baseScale * 1.08,
                start = (wedgeIndex - 1) * LOAD_STEP,
                done = false,
                arcHeight = 0.15 + (wedgeIndex % 3) * 0.025,
            }
        end
    end
    local eggStart = wedgeTotal * LOAD_STEP + 0.10
    for j, e in ipairs(eggPieces_) do
        local idx = wedgeTotal + j
        local spot, ang, r = WokSpot(idx, totalCount, WOK_OIL_Y + 0.012 + (j % 3) * 0.004, 0.9)
        e.wokBase = spot
        e.angle = ang
        e.radius = r
        e.baseRot = Quaternion(math.random() * 360.0, Vector3.UP)
        e.node:SetDeepEnabled(true)
        e.node.position = e.home
        e.node.rotation = Quaternion()
        e.node.scale = Vector3(e.baseScale, e.baseScale, e.baseScale)
        if eggRawMat_ ~= nil then
            e.comp.material = eggRawMat_
        end
        items[#items + 1] = {
            piece = e,
            from = e.home,
            fromRot = Quaternion(),
            fromScale = e.baseScale,
            to = spot,
            toRot = e.baseRot,
            targetScale = e.baseScale,
            start = eggStart + (j - 1) * LOAD_STEP,
            done = false,
            arcHeight = 0.13 + (j % 3) * 0.02,
        }
    end
    local lastStart = 0.0
    for _, item in ipairs(items) do
        if item.start > lastStart then
            lastStart = item.start
        end
    end
    load_ = { t = 0.0, items = items, duration = lastStart + LOAD_FLY }
    print("[清馨] 番茄炒鸡蛋：番茄切好了，和蛋液一起下锅")
end

--- 推进食材飞进炒锅的动画
---@param dt number
local function UpdateLoad(dt)
    if load_ == nil then
        return
    end
    load_.t = load_.t + dt
    local allDone = true
    for _, item in ipairs(load_.items) do
        local node = item.piece.node
        local u = (load_.t - item.start) / LOAD_FLY
        if u >= 0.0 and u <= 1.0 then
            local e = Smooth(u)
            local pos = item.from:Lerp(item.to, e)
            pos = Vector3(pos.x, pos.y + math.sin(u * math.pi) * item.arcHeight, pos.z)
            node.position = pos
            node.rotation = item.fromRot:Slerp(item.toRot, e)
            local s = Lerp(item.fromScale, item.targetScale, e)
            node.scale = Vector3(s, s, s)
            allDone = false
        elseif u > 1.0 and not item.done then
            item.done = true
            node.position = item.to
            node.rotation = item.toRot
            local s = item.targetScale
            node.scale = Vector3(s, s, s)
            if item.piece.kind == "egg" and eggRawMat_ ~= nil then
                item.piece.comp.material = eggRawMat_
            end
            wokPieces_[#wokPieces_ + 1] = item.piece
            if not loadSizzleDone_ then
                loadSizzleDone_ = true
                PlayOneShot(stirSound_, stirSource_, 0.85)
            end
        elseif not item.done then
            allDone = false
        end
    end
    if allDone and load_.t >= load_.duration then
        load_ = nil
        phase_ = PHASE_TOSS
        print("[清馨] 番茄炒鸡蛋：已下锅，可以颠锅")
    end
end

--- 颠到一定次数后，食材由生转熟（颜色变化）
local function SetCookedVisuals()
    if cookedVisual_ then
        return
    end
    cookedVisual_ = true
    for _, p in ipairs(wokPieces_) do
        if p.kind == "tomato" then
            if tomatoCookedMat_ ~= nil then
                p.comp.material = tomatoCookedMat_
            end
        else
            if eggCookedMat_ ~= nil then
                p.comp.material = eggCookedMat_
            end
        end
    end
end

--- 推进颠锅动画、锅里热气和自动出锅装盘
---@param dt number
local function UpdateWok(dt)
    local inWokPhase = (phase_ == PHASE_LOAD or phase_ == PHASE_TOSS)
    if not inWokPhase then
        return
    end
    if tossAnimT_ < 1.0 then
        tossAnimT_ = math.min(1.0, tossAnimT_ + dt / TOSS_TIME)
        local u = tossAnimT_
        local s = math.sin(u * math.pi)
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
        local hop = s * 0.17
        for _, p in ipairs(wokPieces_) do
            local r = p.radius + s * 0.022
            local y = p.wokBase.y + lift + hop * (0.72 + 0.28 * math.sin(p.phase))
            p.node.position = Vector3(WOK_X + pushX + math.cos(p.angle) * r, y, WOK_Z + math.sin(p.angle) * r)
            p.node.rotation = Quaternion(u * 240.0 * p.spin, Vector3.UP) * p.baseRot
        end
        if tossAnimT_ >= 1.0 then
            if wokNode_ ~= nil then
                wokNode_.position = Vector3(WOK_X, WOK_NODE_Y, WOK_Z)
            end
            if wokOilNode_ ~= nil then
                wokOilNode_.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
            end
            for _, g in ipairs(wokGarnish_) do
                g.node.position = g.base
            end
            for _, p in ipairs(wokPieces_) do
                p.node.position = p.wokBase
                p.node.rotation = p.baseRot
            end
        end
    else
        if wokNode_ ~= nil then
            wokNode_.position = Vector3(WOK_X, WOK_NODE_Y, WOK_Z)
        end
        if wokOilNode_ ~= nil then
            wokOilNode_.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
        end
        for _, g in ipairs(wokGarnish_) do
            g.node.position = g.base
        end
        for _, p in ipairs(wokPieces_) do
            p.node.position = Vector3(p.wokBase.x,
                p.wokBase.y + math.sin(time_ * 2.4 + p.phase) * 0.002, p.wokBase.z)
        end
    end

    if wokSteamRoot_ ~= nil then
        for _, steam in ipairs(wokSteams_) do
            local p = (time_ * steam.speed + steam.phase) % 1.0
            steam.node.position = Vector3(steam.node.position.x, steam.baseY + p * 0.14, steam.node.position.z)
            local sc = 0.6 + p * 0.8
            steam.node.scale = Vector3(sc, sc * 0.7, sc)
        end
    end

    -- 颠够了、食材落回锅里后自动出锅装盘
    if phase_ == PHASE_TOSS and load_ == nil
        and tossCount_ >= TOSS_TOTAL and tossAnimT_ >= 1.0 then
        PlateDish()
    end
end

--- 取消/收尾：清掉没做完的半成品，回到待机状态
function TomatoEgg.Cancel()
    local keepDish = (phase_ == PHASE_DONE)
    ClearWok()
    cut_ = nil
    cutLinger_ = 0.0
    cuts_ = 0
    if knifeNode_ ~= nil then
        knifeNode_:SetDeepEnabled(false)
    end
    ResetBoard(not keepDish)
    phase_ = PHASE_IDLE
end

--- 开始做一份番茄炒鸡蛋
---@return boolean
function TomatoEgg.Start()
    if not TomatoEgg.CanStart() then
        return false
    end
    ClearWok()
    cut_ = nil
    cutLinger_ = 0.0
    cuts_ = 0
    if knifeNode_ ~= nil then
        knifeNode_:SetDeepEnabled(false)
    end
    ResetBoard(true)
    phase_ = PHASE_CUT
    print("[清馨] 番茄炒鸡蛋：开始切番茄")
    return true
end

--- 当前是否可以开始（没有端盘、案板上没有残留餐盘）
---@return boolean
function TomatoEgg.CanStart()
    if phase_ ~= PHASE_IDLE and phase_ ~= PHASE_DONE then
        return false
    end
    if Tray.IsBusy() or Tray.IsOnBoard() then
        return false
    end
    return true
end

--- 切下一刀番茄
---@return boolean
function TomatoEgg.Cut()
    if phase_ ~= PHASE_CUT or cut_ ~= nil or cuts_ >= CUT_TOTAL then
        return false
    end
    local knife = knifeNode_
    if knife == nil then
        return false
    end
    if cutLinger_ > 0.0 then
        return false
    end
    local tIndex = cuts_ // CUT_PER_TOMATO + 1
    local entry = tomatoes_[tIndex]
    if entry == nil then
        return false
    end
    local startY = BOARD_TOP_Y + 0.30
    local endY = BOARD_TOP_Y + 0.004
    knife:SetDeepEnabled(true)
    knife.position = Vector3(entry.x, startY, entry.z)
    knife.rotation = Quaternion(-35.0, Vector3.UP)
    cut_ = {
        t = 0.0,
        impact = false,
        tomatoIndex = tIndex,
        x = entry.x,
        z = entry.z,
        startY = startY,
        endY = endY,
    }
    return true
end

--- 在炒锅里颠一次锅
---@return boolean
function TomatoEgg.Toss()
    if phase_ ~= PHASE_TOSS or load_ ~= nil or tossCount_ >= TOSS_TOTAL then
        return false
    end
    tossCount_ = tossCount_ + 1
    tossAnimT_ = 0.0
    PlayOneShot(stirSound_, stirSource_, 0.95 + math.random() * 0.1)
    if tossCount_ >= 3 then
        SetCookedVisuals()
    end
    if tossCount_ >= TOSS_TOTAL then
        print("[清馨] 番茄炒鸡蛋：颠锅出锅")
    end
    return true
end

--- 当前阶段与进度（主界面据此刷新左侧面板/按钮）
---@return string phase
---@return integer filled
---@return integer total
function TomatoEgg.GetProgress()
    if phase_ == PHASE_CUT then
        return phase_, cuts_, CUT_TOTAL
    elseif phase_ == PHASE_LOAD then
        return phase_, CUT_TOTAL, CUT_TOTAL
    elseif phase_ == PHASE_TOSS then
        return phase_, tossCount_, TOSS_TOTAL
    elseif phase_ == PHASE_DONE then
        return phase_, TOSS_TOTAL, TOSS_TOTAL
    end
    return PHASE_IDLE, 0, CUT_TOTAL
end

--- 切番茄动画是否正在进行
---@return boolean
function TomatoEgg.IsCutting()
    return cut_ ~= nil
end

--- 食材是否正在飞进炒锅
---@return boolean
function TomatoEgg.IsWokLoading()
    return phase_ == PHASE_LOAD or load_ ~= nil
end

--- 进锅/颠锅动画是否正在进行
---@return boolean
function TomatoEgg.IsTossBusy()
    return load_ ~= nil or tossAnimT_ < 1.0
end

--- 炒锅是否正在使用（下锅或颠锅阶段，灶眼要点火）
---@return boolean
function TomatoEgg.IsWokCooking()
    return phase_ == PHASE_LOAD or phase_ == PHASE_TOSS
end

--- 玩家离操作台有多远（平方距离）
---@param pos Vector3
---@return number
function TomatoEgg.SqrDistance(pos)
    local dx = pos.x - STATION_X
    local dz = pos.z - NEAR_CENTER_Z
    return dx * dx + dz * dz
end

--- 玩家是否站在番茄炒鸡蛋操作台旁
---@param pos Vector3
---@return boolean
function TomatoEgg.IsNear(pos)
    return TomatoEgg.SqrDistance(pos) <= NEAR_DIST * NEAR_DIST
end

--- 每帧推进操作台动画
---@param dt number
function TomatoEgg.Update(dt)
    time_ = time_ + dt
    if phase_ == PHASE_IDLE then
        local blocked = Tray.IsOnBoard()
        if blocked ~= boardHiddenForTray_ then
            boardHiddenForTray_ = blocked
            ResetBoard(not blocked)
        end
    end
    UpdateBoardVisuals(dt)
    UpdateCut(dt)
    if phase_ == PHASE_CUT and cut_ == nil and cuts_ >= CUT_TOTAL and cutLinger_ > 0.0 then
        cutLinger_ = cutLinger_ - dt
        if cutLinger_ <= 0.0 then
            cutLinger_ = 0.0
            StartWokLoad()
        end
    end
    UpdateLoad(dt)
    UpdateWok(dt)
end

--- 在厨房里搭好番茄炒鸡蛋操作台
---@param root Node
---@param mats GameMaterials
function TomatoEgg.Build(root, mats)
    mats_ = mats
    tomatoes_ = {}
    eggPieces_ = {}
    wokPieces_ = {}
    wokGarnish_ = {}
    wokSteams_ = {}
    juiceDrops_ = {}
    cut_ = nil
    load_ = nil
    cuts_ = 0
    tossCount_ = 0
    tossAnimT_ = 1.0
    cookedVisual_ = false
    cutLinger_ = 0.0
    time_ = 0.0
    boardHiddenForTray_ = false

    local station = root:CreateChild("TomatoEggStation")
    station:AddTag("NoStaticMerge")
    stationNode_ = station

    -- 厚木砧板
    U.Box(station, "TomatoBoard", Vector3(0.50, 0.05, 0.46), mats.woodLight,
        Vector3(STATION_X, BOARD_TOP_Y - 0.025, BOARD_Z))

    -- 材质
    tomatoSkinMat_ = TexturedMaterial(TEX_TOMATO_SKIN, 0.35)
    tomatoRawMat_ = Solid(Color(0.86, 0.17, 0.08), 0.0, 0.36, Color(0.55, 0.45, 0.40, 1.0))
    tomatoCookedMat_ = Solid(Color(0.77, 0.12, 0.05), 0.0, 0.28, Color(0.65, 0.50, 0.40, 1.0))
    eggRawMat_ = Solid(Color(0.98, 0.76, 0.14), 0.0, 0.28, Color(0.75, 0.68, 0.45, 1.0))
    eggCookedMat_ = Solid(Color(0.96, 0.62, 0.06), 0.0, 0.52, Color(0.55, 0.42, 0.22, 1.0))
    eggLiquidMat_ = Solid(Color(0.98, 0.74, 0.10), 0.0, 0.12, Color(0.90, 0.85, 0.60, 1.0))
    local bowlRimMat = Solid(Color(0.16, 0.28, 0.45), 0.0, 0.32, Color(0.55, 0.62, 0.75, 1.0))

    -- 模型
    tomatoModel_ = SphereGeometry(1, 18, 14):ToModel()
    calyxModel_ = ConeGeometry(0.018, 0.010, 8):ToModel()
    local wedgeAngle = math.rad(78.0)
    wedgeModel_ = CylinderGeometry(0.034, 0.034, 0.030, 6, 1, false,
        -wedgeAngle * 0.5, wedgeAngle):ToModel()

    -- 案板上的番茄与切好的番茄瓣
    for i, spot in ipairs(TOMATO_SPOTS) do
        local entry = {
            x = spot.x,
            z = spot.z,
            radius = spot.r,
            stage = 0,
            pop = 1.0,
            wedges = {},
        }
        local whole = station:CreateChild("TomatoWhole" .. i)
        whole:AddTag("NoStaticMerge")
        whole.position = Vector3(spot.x, BOARD_TOP_Y + spot.r * 0.88, spot.z)
        local body = whole:CreateChild("Body")
        body.scale = Vector3(spot.r, spot.r * 0.88, spot.r)
        AddModel(body, tomatoModel_, tomatoSkinMat_, true)
        local calyx = whole:CreateChild("Calyx")
        calyx.position = Vector3(0.0, spot.r * 0.88 * 0.86, 0.0)
        AddModel(calyx, calyxModel_, mats.leaf, true)
        entry.wholeNode = whole

        for k, off in ipairs(WEDGE_OFFSETS) do
            local wn = station:CreateChild("TomatoWedge" .. i .. "_" .. k)
            wn:AddTag("NoStaticMerge")
            local home = Vector3(spot.x + off.x, BOARD_TOP_Y + 0.016 + off.lift, spot.z + off.z)
            local homeRot = Quaternion(off.yaw, Vector3.UP)
            wn.position = home
            wn.rotation = homeRot
            wn.scale = Vector3(off.scale, off.scale, off.scale)
            local comp = AddModel(wn, wedgeModel_, tomatoRawMat_, true)
            wn:SetDeepEnabled(false)
            entry.wedges[k] = {
                node = wn,
                comp = comp,
                kind = "tomato",
                home = home,
                homeRot = homeRot,
                baseScale = off.scale,
                wokBase = Vector3(WOK_X, WOK_OIL_Y, WOK_Z),
                angle = 0.0,
                radius = 0.0,
                phase = math.random() * math.pi * 2.0,
                spin = 0.8 + math.random() * 0.6,
                baseRot = homeRot,
            }
        end
        tomatoes_[i] = entry
    end

    -- 切番茄时案板上溅出的番茄汁点
    local dropModel = SphereGeometry(0.016, 8, 6):Scale(1.0, 0.10, 0.8):ToModel()
    ---@type { x: number, z: number }[]
    local dropSpots = {
        { x = -0.095, z = -0.105 }, { x = 0.100, z = -0.085 },
        { x = 0.015, z = 0.125 }, { x = -0.100, z = 0.070 }, { x = 0.110, z = 0.085 },
    }
    for i, sp in ipairs(dropSpots) do
        local node = U.Model(station, "TomatoJuice" .. i, dropModel, mats.foodRed,
            Vector3(STATION_X + sp.x, BOARD_TOP_Y + 0.004, BOARD_Z + sp.z))
        node:AddTag("NoStaticMerge")
        node.enabled = false
        juiceDrops_[i] = node
    end

    -- 蛋液碗：瓷碗 + 碗里的蛋液
    local bowl = station:CreateChild("EggBowl")
    bowl:AddTag("NoStaticMerge")
    bowl.position = Vector3(EGG_BOWL_X, COUNTER_TOP_Y, EGG_BOWL_Z)
    local wall = bowl:CreateChild("BowlWall")
    wall.position = Vector3(0.0, 0.035, 0.0)
    AddModel(wall, CylinderGeometry(0.085, 0.060, 0.070, 22, 1, true):ToModel(), mats.porcelain, true)
    local bottom = bowl:CreateChild("BowlBottom")
    bottom.position = Vector3(0.0, 0.006, 0.0)
    AddModel(bottom, CylinderGeometry(0.060, 0.060, 0.012, 22):ToModel(), mats.porcelain, true)
    local rim = bowl:CreateChild("BowlRim")
    rim.position = Vector3(0.0, 0.070, 0.0)
    rim.rotation = Quaternion(90.0, Vector3.RIGHT)
    AddModel(rim, TorusGeometry(0.086, 0.007, 8, 26):ToModel(), bowlRimMat, true)
    local liquid = bowl:CreateChild("EggLiquid")
    liquid.position = Vector3(0.0, 0.060, 0.0)
    AddModel(liquid, CylinderGeometry(0.075, 0.070, 0.008, 22):ToModel(), eggLiquidMat_, false)
    bowlLiquidNode_ = liquid

    -- 蛋液下锅后变成的蛋块（预建，下锅动画开始时再出现）
    ---@type Model[]
    local eggModels = {
        SphereGeometry(0.042, 10, 8):Scale(1.05, 0.55, 0.95):ToModel(),
        SphereGeometry(0.036, 10, 8):Scale(1.20, 0.50, 0.90):ToModel(),
        SphereGeometry(0.046, 10, 8):Scale(0.95, 0.52, 1.10):ToModel(),
    }
    for j = 1, EGG_PIECE_COUNT do
        local node = station:CreateChild("EggPiece" .. j)
        node:AddTag("NoStaticMerge")
        local a = (j * 2.399963) % (math.pi * 2.0)
        local rr = 0.015 + (j % 4) * 0.012
        local from = Vector3(EGG_BOWL_X + math.cos(a) * rr,
            COUNTER_TOP_Y + 0.064, EGG_BOWL_Z + math.sin(a) * rr)
        local baseScale = 0.90 + (j % 3) * 0.10
        node.position = from
        node.scale = Vector3(baseScale, baseScale, baseScale)
        local eggModel = SphereGeometry(0.042, 10, 8):Scale(1.05, 0.55, 0.95):ToModel()
        local candidate = eggModels[(j - 1) % #eggModels + 1]
        if candidate ~= nil then
            eggModel = candidate
        end
        local comp = AddModel(node, eggModel, eggRawMat_, true)
        node:SetDeepEnabled(false)
        eggPieces_[j] = {
            node = node,
            comp = comp,
            kind = "egg",
            home = from,
            homeRot = Quaternion(),
            baseScale = baseScale,
            wokBase = Vector3(WOK_X, WOK_OIL_Y, WOK_Z),
            angle = 0.0,
            radius = 0.0,
            phase = math.random() * math.pi * 2.0,
            spin = 0.7 + math.random() * 0.6,
            baseRot = Quaternion(),
        }
    end

    -- 旁边的炒锅（与牛肉丸炒锅同款，自建以便颠锅时整体起伏）
    local wok = BeefBalls.BuildWok(station, WOK_X, WOK_NODE_Y, WOK_Z, mats)
    wok:AddTag("NoStaticMerge")
    wok:SetDeepEnabled(false)
    wokNode_ = wok

    local stirOilMat = Solid(Color(0.36, 0.14, 0.035), 0.0, 0.14, Color(0.95, 0.80, 0.55, 1.0))
    local oilNode = station:CreateChild("TomatoWokOil")
    oilNode:AddTag("NoStaticMerge")
    oilNode.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
    AddModel(oilNode, CylinderGeometry(0.270, 0.270, 0.010, 28):ToModel(), stirOilMat, false)
    oilNode:SetDeepEnabled(false)
    wokOilNode_ = oilNode

    -- 锅面上的葱花，颠锅时跟着锅一起起伏
    local garnishRoot = station:CreateChild("TomatoWokGarnish")
    garnishRoot:AddTag("NoStaticMerge")
    garnishRoot:SetDeepEnabled(false)
    wokGarnishRoot_ = garnishRoot
    local scallionModel = ChamferBoxGeometry(0.018, 0.005, 0.010, 0.002):ToModel()
    for i = 1, 10 do
        local a = math.random() * math.pi * 2.0
        local r = 0.04 + math.sqrt(math.random()) * 0.20
        local base = Vector3(WOK_X + math.cos(a) * r, WOK_OIL_Y + 0.008, WOK_Z + math.sin(a) * r)
        local node = garnishRoot:CreateChild("TomatoScallion" .. i)
        node:AddTag("NoStaticMerge")
        node.position = base
        node.rotation = Quaternion(math.random() * 360.0, Vector3.UP)
        AddModel(node, scallionModel, mats.foodGreen, false)
        wokGarnish_[i] = { node = node, base = base, angle = a, radius = r }
    end

    -- 锅里热气
    local steamRoot = station:CreateChild("TomatoWokSteamRoot")
    steamRoot:AddTag("NoStaticMerge")
    steamRoot:SetDeepEnabled(false)
    wokSteamRoot_ = steamRoot
    for i = 1, 3 do
        local a = (i - 1) * math.pi * 2.0 / 3.0
        local node = steamRoot:CreateChild("TomatoWokSteam" .. i)
        node:AddTag("NoStaticMerge")
        node.position = Vector3(WOK_X + math.cos(a) * 0.08, WOK_RIM_Y + 0.04, WOK_Z + math.sin(a) * 0.08)
        local comp = node:CreateComponent("StaticModel")
        comp.model = SphereGeometry(0.05, 10, 8):ToModel()
        comp.material = mats.steam
        comp.castShadows = false
        wokSteams_[i] = {
            node = node,
            baseY = WOK_RIM_Y + 0.03,
            phase = (i - 1) * 0.30,
            speed = 0.30 + i * 0.04,
        }
    end

    -- 菜刀：刀刃下沿在节点原点，切番茄时上下起落
    local knife = station:CreateChild("TomatoKnife")
    knife:AddTag("NoStaticMerge")
    knife.position = Vector3(STATION_X, BOARD_TOP_Y + 0.30, BOARD_Z)
    knife.rotation = Quaternion(-35.0, Vector3.UP)
    local blade = knife:CreateChild("KnifeBlade")
    blade.position = Vector3(0.0, 0.0725, 0.0)
    AddModel(blade, ChamferBoxGeometry(0.20, 0.145, 0.006, 0.001):ToModel(), mats.steel, true)
    local spine = knife:CreateChild("KnifeSpine")
    spine.position = Vector3(0.0, 0.147, 0.0)
    AddModel(spine, ChamferBoxGeometry(0.21, 0.02, 0.010, 0.002):ToModel(), mats.steelDark, true)
    local handle = knife:CreateChild("KnifeHandle")
    handle.position = Vector3(-0.155, 0.135, 0.0)
    handle.rotation = Quaternion(90.0, Vector3.FORWARD)
    AddModel(handle, CylinderGeometry(0.013, 0.016, 0.14, 12):ToModel(), mats.woodDark, true)
    knife:SetDeepEnabled(false)
    knifeNode_ = knife

    EnsureAudio(station)
    ClearWok()
    ResetBoard(true)
    phase_ = PHASE_IDLE
end

return TomatoEgg
