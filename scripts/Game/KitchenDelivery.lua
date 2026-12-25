-- Game/KitchenDelivery.lua
-- 后厨出餐端盘送餐闭环系统：
--   1. 做好的菜放到中央岛台的 3D 胡桃木餐盘上（带双侧金属/木质把手与防滑底面，最多同时摆 3 份）；
--   2. 玩家靠近岛台按【端起餐盘】，整只餐盘 + 热腾腾 3D 成品菜稳稳托在第一人称视野前下方（带步态轻晃与热气）；
--   3. 穿过厨房门帘走进 1F 大堂，屏幕箭头与地面发光光圈指引玩家走向等菜顾客的餐桌/吧台；
--   4. 走近顾客按【上菜】，餐盘与热菜稳稳落桌，结算菜品售价 + 亲手送餐小费，顾客开心享用 16 秒后自动回流脏盘到洗碗区！
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local Player = require("Game.Player")
local FrontBBQProps = require("Game.FrontBBQProps")

local KitchenDelivery = {}

local FLOOR_Y = 0.57
local TABLE_TOP_Y = FLOOR_Y + 0.78          -- 1F 圆桌顶面 1.35 m
local BAR_TOP_Y = FLOOR_Y + 0.955 + 0.05    -- 1F 吧台外侧木台面 1.575 m
local EAT_DURATION = 16.0                   -- 顾客享用热菜时长（秒）
local DELIVER_TIP = 4                       -- 亲手端盘送达顾客桌前的贴心服务小费（元）
local DELIVER_RADIUS = 2.25                 -- 走到顾客桌前允许按「上菜」的舒适半径（米）

---@class KitchenDishInfo
---@field recipeId string
---@field recipeName string
---@field rating string
---@field reward integer        基础售价 + 火候奖（不含送餐小费）

---@class IslandTrayItem
---@field spotIdx integer
---@field spotPos Vector3
---@field info KitchenDishInfo
---@field node Node             木托盘 + 成品菜整体节点
---@field puffs table[]
---@field pop number

---@class DeliveryTarget
---@field key string
---@field label string
---@field seatIdx integer
---@field custX number
---@field custZ number
---@field platePos Vector3      餐盘最终落在桌面/吧台的精确坐标
---@field standPos Vector3      玩家上菜发光站位光圈
---@field wayPos Vector3        目标顾客头顶 3D 悬浮路标坐标
---@field isTable boolean
---@field isAmbient boolean     true = 后厨堂食等菜顾客；false = 前台营业真实在座顾客

---@class TableServedItem
---@field targetKey string
---@field node Node
---@field puffs table[]
---@field remain number
---@field pop number

---@class AmbientDiner
---@field seatIdx integer
---@field key string
---@field label string
---@field variant integer
---@field node Node
---@field custX number
---@field custZ number
---@field platePos Vector3
---@field standPos Vector3
---@field wayPos Vector3
---@field eating boolean
---@field hiddenByBBQ boolean

---@type Scene
local scene_
---@type Node
local root_
---@type table<string, Material>
local materials_
---@type (fun(parent: Node, name: string, base: Vector3, count: integer, spread: number, rise: number): table[])|nil
local buildSteamFn_
---@type (fun(list: table[], on: boolean))|nil
local setSteamFn_
---@type (fun(recipeId: string, parent: Node, localPos: Vector3): Node, table[])|nil
local attachDishFn_

---@type PropBuilderProp|nil
local trayProp_
---@type IslandTrayItem[]
local islandTrays_ = {}

-- 第一人称手持托盘（挂在相机节点下）
---@type Node|nil
local handRoot_
---@type Node|nil
local handTrayNode_
---@type KitchenDishInfo|nil
local carryingInfo_
---@type table[]
local handPuffs_ = {}
local handBobT_ = 0.0
local lastPlayerX_ = 0.0
local lastPlayerZ_ = 0.0

-- 堂食专属等菜顾客（仅 2 位，安静坐在靠近厨房门的靠窗圆桌，不拥挤、自动避让前台营业顾客）
---@type AmbientDiner[]
local ambientDiners_ = {}
local ambientBuilt_ = false
-- 当前已端到顾客桌上的热菜（享用完自动变脏盘回流洗碗区）
---@type TableServedItem[]
local tableServed_ = {}
-- 本帧有效送餐候选目标列表
---@type DeliveryTarget[]
local activeTargets_ = {}

---@type (fun(info: KitchenDishInfo, totalReward: integer, tip: integer, targetLabel: string))|nil
local onDeliveredCb_
---@type (fun())|nil
local onDishFinishedCb_

-- ===== 托盘材质与 3D 胡桃木双把餐盘构建 =====

local function EnsureTrayMaterials()
    if materials_["kdTrayWood"] == nil then
        local m = Material()
        local tex = cache:GetResource("Texture2D", "image/tex_basket_wood.png")
        if tex ~= nil then
            m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
            m:SetTexture(TU_DIFFUSE, tex)
            m:SetShaderParameter("MatDiffColor", Variant(Color(0.56, 0.36, 0.22, 1.0)))
        else
            m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
            m:SetShaderParameter("MatDiffColor", Variant(Color(0.42, 0.24, 0.14, 1.0)))
        end
        m:SetShaderParameter("MatSpecColor", Variant(Color(0.28, 0.28, 0.28, 16.0)))
        m:SetShaderParameter("Roughness", Variant(0.44))
        m:SetShaderParameter("Metallic", Variant(0.05))
        materials_["kdTrayWood"] = m
    end
    if materials_["kdTrayPad"] == nil then
        local m = Material()
        m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
        m:SetShaderParameter("MatDiffColor", Variant(Color(0.22, 0.16, 0.13, 1.0)))
        m:SetShaderParameter("Roughness", Variant(0.72))
        m:SetShaderParameter("Metallic", Variant(0.0))
        materials_["kdTrayPad"] = m
    end
    if materials_["kdTrayBrass"] == nil then
        local m = Material()
        m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
        m:SetShaderParameter("MatDiffColor", Variant(Color(0.84, 0.66, 0.30, 1.0)))
        m:SetShaderParameter("Roughness", Variant(0.28))
        m:SetShaderParameter("Metallic", Variant(0.82))
        materials_["kdTrayBrass"] = m
    end
end

local function BuildTrayProp()
    local pb = PropBuilder.new()
    local w, d = 0.42, 0.32
    -- 胡桃木托盘底板 + 防滑深棕硅胶垫
    pb:Add("kdTrayWood", ChamferBoxGeometry(w, 0.014, d, 0.004):Translate(0, 0.007, 0))
    pb:Add("kdTrayPad",  ChamferBoxGeometry(w - 0.044, 0.004, d - 0.044, 0.002):Translate(0, 0.015, 0))
    -- 四周微翘护沿
    pb:Add("kdTrayWood", ChamferBoxGeometry(w, 0.024, 0.016, 0.003):Translate(0, 0.018, -d * 0.5 + 0.008))
    pb:Add("kdTrayWood", ChamferBoxGeometry(w, 0.024, 0.016, 0.003):Translate(0, 0.018,  d * 0.5 - 0.008))
    pb:Add("kdTrayWood", ChamferBoxGeometry(0.016, 0.024, d, 0.003):Translate(-w * 0.5 + 0.008, 0.018, 0))
    pb:Add("kdTrayWood", ChamferBoxGeometry(0.016, 0.024, d, 0.003):Translate( w * 0.5 - 0.008, 0.018, 0))
    -- 左右黄铜拱形端盘把手
    for _, sx in ipairs({ -w * 0.5 - 0.012, w * 0.5 + 0.012 }) do
        pb:Add("kdTrayBrass", ChamferBoxGeometry(0.016, 0.010, 0.11, 0.003):Translate(sx, 0.028, 0))
        pb:Add("kdTrayBrass", ChamferBoxGeometry(0.016, 0.016, 0.014, 0.002):Translate(sx, 0.020, -0.046))
        pb:Add("kdTrayBrass", ChamferBoxGeometry(0.016, 0.016, 0.014, 0.002):Translate(sx, 0.020,  0.046))
    end
    trayProp_ = pb:Build()
end

--- 生成一只带热腾腾 3D 成品菜的完整胡桃木餐盘节点
---@param parent Node
---@param name string
---@param pos Vector3
---@param recipeId string
---@return Node, table[]
local function CreateTrayWithDish(parent, name, pos, recipeId)
    local node = parent:CreateChild(name)
    node.position = pos
    if trayProp_ ~= nil then
        PropBuilder.Attach(node, trayProp_, materials_)
    end
    local puffs = {}
    if attachDishFn_ ~= nil then
        local _, dishPuffs = attachDishFn_(recipeId, node, Vector3(0.0, 0.018, 0.0))
        puffs = dishPuffs or {}
    end
    return node, puffs
end

-- ===== 计算任意 1F 座位对应的桌面摆盘位、玩家站位光圈和悬浮箭头 =====

---@param seatIdx integer
---@param seat CustomerSeat
---@return Vector3 platePos, Vector3 standPos, Vector3 wayPos, string label
local function ComputeSeatGeometry(seatIdx, seat)
    if seat.isTable then
        local tx = (seat.x > 0) and 3.55 or -3.55
        local tz = (seat.z < -1.9) and -3.60 or -0.20
        local dx = seat.x - tx
        local dz = seat.z - tz
        local len = math.sqrt(dx * dx + dz * dz)
        local ux = (len > 1e-4) and (dx / len) or 0.0
        local uz = (len > 1e-4) and (dz / len) or 1.0
        -- 摆盘在顾客面前桌沿内侧（距桌心 0.40 m，避开桌心绿植与酒瓶）
        local platePos = Vector3(tx + ux * 0.40, TABLE_TOP_Y, tz + uz * 0.40)
        -- 玩家送餐光圈落在宽敞中央过道一侧，不撞圆桌与椅子
        local standX = (tx > 0) and (tx - 1.58) or (tx + 1.58)
        local standPos = Vector3(standX, FLOOR_Y + 0.015, tz)
        local wayPos = Vector3(seat.x, FLOOR_Y + 2.02, seat.z)
        local side = (tx > 0) and "东" or "西"
        local row = (tz < -1.9) and "前" or "后"
        return platePos, standPos, wayPos, string.format("%s%s圆桌顾客", side, row)
    else
        local platePos = Vector3(seat.x, BAR_TOP_Y, -6.58)
        local standPos = Vector3(seat.x, FLOOR_Y + 0.015, -4.85)
        local wayPos = Vector3(seat.x, FLOOR_Y + 2.12, seat.z)
        return platePos, standPos, wayPos, string.format("吧台 %d 号客", seatIdx)
    end
end

-- ===== 2 位安静坐在东排靠窗圆桌的堂食等菜顾客（紧邻厨房门，自由练菜也能送！） =====

local function BuildAmbientDiners()
    if ambientBuilt_ then
        return
    end
    ambientDiners_ = {}
    local seats = FrontBBQProps.SEATS
    -- 挑选 SEATS 中东前桌过道椅 (2.43, -3.60) 与东后桌过道椅 (2.43, -0.20)
    ---@type { tx: number, tz: number, variant: integer }[]
    local picks = {
        { tx = 3.55, tz = -3.60, variant = 2 },
        { tx = 3.55, tz = -0.20, variant = 5 },
    }
    for idx, pk in ipairs(picks) do
        local bestSeatIdx = nil ---@type integer|nil
        local bestDist = 999.0
        for sIdx, s in ipairs(seats) do
            if s.isTable then
                local stx = (s.x > 0) and 3.55 or -3.55
                local stz = (s.z < -1.9) and -3.60 or -0.20
                if math.abs(stx - pk.tx) < 0.2 and math.abs(stz - pk.tz) < 0.2 then
                    local d = math.abs(s.x)
                    if d < bestDist then
                        bestDist = d
                        bestSeatIdx = sIdx
                    end
                end
            end
        end
        if bestSeatIdx ~= nil then
            local seat = seats[bestSeatIdx]
            if seat ~= nil then
                local platePos, standPos, wayPos, label = ComputeSeatGeometry(bestSeatIdx, seat)
                local node = FrontBBQProps.AttachSeatedCustomer(
                    root_, "KitchenAmbientDiner" .. idx, pk.variant,
                    seat.x, seat.z, seat.yaw, seat.seatTop, 0.25)
                if node ~= nil then
                    ambientDiners_[#ambientDiners_ + 1] = {
                        seatIdx = bestSeatIdx,
                        key = "ambient:" .. tostring(bestSeatIdx),
                        label = label,
                        variant = pk.variant,
                        node = node,
                        custX = seat.x,
                        custZ = seat.z,
                        platePos = platePos,
                        standPos = standPos,
                        wayPos = wayPos,
                        eating = false,
                        hiddenByBBQ = false,
                    }
                end
            end
        end
    end
    if #ambientDiners_ > 0 then
        ambientBuilt_ = true
    end
end

---@param targetKey string
---@return boolean
local function HasDishOnTable(targetKey)
    for _, ts in ipairs(tableServed_) do
        if ts.targetKey == targetKey then
            return true
        end
    end
    return false
end

--- 同步本帧所有可上菜的目标顾客列表（优先前台营业真实在座顾客 + 自动避让的 2 位堂食等菜顾客）
---@param bbqDiners? { seatIdx: integer, x: number, z: number, yaw: number, seatTop: number, isTable: boolean, label: string }[]
local function RebuildActiveTargets(bbqDiners)
    activeTargets_ = {}
    local occupiedSeats = {} ---@type table<integer, boolean>

    -- 1. 前台营业真实在座顾客（吧凳或圆桌）优先接收上菜！
    if bbqDiners ~= nil then
        for _, bd in ipairs(bbqDiners) do
            occupiedSeats[bd.seatIdx] = true
            local seat = FrontBBQProps.SEATS[bd.seatIdx]
            if seat ~= nil then
                local platePos, standPos, wayPos, label = ComputeSeatGeometry(bd.seatIdx, seat)
                local key = "bbq:" .. tostring(bd.seatIdx)
                if not HasDishOnTable(key) then
                    activeTargets_[#activeTargets_ + 1] = {
                        key = key,
                        label = (bd.label ~= nil and bd.label ~= "") and bd.label or label,
                        seatIdx = bd.seatIdx,
                        custX = bd.x,
                        custZ = bd.z,
                        platePos = platePos,
                        standPos = standPos,
                        wayPos = wayPos,
                        isTable = bd.isTable,
                        isAmbient = false,
                    }
                end
            end
        end
    end

    -- 2. 后厨堂食等菜顾客：若座位被前台营业顾客占了则自动隐藏让座，否则随时恭候上菜！
    for _, ad in ipairs(ambientDiners_) do
        local hide = occupiedSeats[ad.seatIdx] == true
        if ad.hiddenByBBQ ~= hide then
            ad.hiddenByBBQ = hide
            ad.node:SetDeepEnabled(not hide)
        end
        if not hide and not HasDishOnTable(ad.key) then
            activeTargets_[#activeTargets_ + 1] = {
                key = ad.key,
                label = ad.label,
                seatIdx = ad.seatIdx,
                custX = ad.custX,
                custZ = ad.custZ,
                platePos = ad.platePos,
                standPos = ad.standPos,
                wayPos = ad.wayPos,
                isTable = true,
                isAmbient = true,
            }
        end
    end
end

-- ===== 对外业务接口 =====

--- 把刚做好的热菜放上中央岛台的胡桃木餐盘，等待玩家亲手端出去给顾客
---@param spotIdx integer
---@param spotPos Vector3
---@param info KitchenDishInfo
function KitchenDelivery.PlaceOnIslandTray(spotIdx, spotPos, info)
    -- 若该出餐位已有旧餐盘，先移除替换
    for i = #islandTrays_, 1, -1 do
        if islandTrays_[i].spotIdx == spotIdx then
            islandTrays_[i].node:Remove()
            table.remove(islandTrays_, i)
        end
    end
    local node, puffs = CreateTrayWithDish(root_, "IslandTray_" .. info.recipeId .. "_" .. tostring(spotIdx),
        spotPos, info.recipeId)
    node.scale = Vector3(0.65, 0.65, 0.65)
    islandTrays_[#islandTrays_ + 1] = {
        spotIdx = spotIdx,
        spotPos = spotPos,
        info = info,
        node = node,
        puffs = puffs,
        pop = 0.0,
    }
end

---@return boolean
function KitchenDelivery.HasPendingTray()
    return #islandTrays_ > 0
end

---@return integer
function KitchenDelivery.GetPendingCount()
    return #islandTrays_
end

---@return boolean
function KitchenDelivery.IsCarrying()
    return carryingInfo_ ~= nil
end

---@return KitchenDishInfo|nil
function KitchenDelivery.GetCarryDish()
    return carryingInfo_
end

--- 端起岛台上最新/最近的一份热菜餐盘到第一人称双手中
---@param px number
---@param pz number
---@return KitchenDishInfo|nil
function KitchenDelivery.PickupTray(px, pz)
    if carryingInfo_ ~= nil or #islandTrays_ == 0 then
        return nil
    end
    local bestIdx = #islandTrays_
    local bestD2 = 9999.0
    for i, tr in ipairs(islandTrays_) do
        local dx = tr.spotPos.x - px
        local dz = tr.spotPos.z - pz
        local d2 = dx * dx + dz * dz
        if d2 < bestD2 then
            bestD2 = d2
            bestIdx = i
        end
    end
    local picked = table.remove(islandTrays_, bestIdx)
    if picked == nil then
        return nil
    end
    picked.node:Remove()

    carryingInfo_ = picked.info
    handBobT_ = 0.0
    if handTrayNode_ ~= nil then
        handTrayNode_:Remove()
        handTrayNode_ = nil
    end
    handPuffs_ = {}
    if handRoot_ ~= nil then
        handRoot_:SetDeepEnabled(true)
        local n, puffs = CreateTrayWithDish(handRoot_, "HandCarryTray_" .. picked.info.recipeId,
            Vector3(0.0, 0.0, 0.0), picked.info.recipeId)
        n.scale = Vector3(0.76, 0.76, 0.76)
        -- 手持离镜头较近，关闭近景蒸汽球避免贴脸挡视野；落桌/放回岛台后正常冒热气
        if setSteamFn_ ~= nil then
            setSteamFn_(puffs, false)
        end
        handTrayNode_ = n
        handPuffs_ = {}
    end
    return carryingInfo_
end

--- 把手中端着的餐盘放回岛台空位（方便玩家先回后厨再炒一道）
---@param spotIdx integer
---@param spotPos Vector3
---@return boolean
function KitchenDelivery.PutBackTray(spotIdx, spotPos)
    if carryingInfo_ == nil then
        return false
    end
    local info = carryingInfo_
    carryingInfo_ = nil
    if handTrayNode_ ~= nil then
        handTrayNode_:Remove()
        handTrayNode_ = nil
    end
    handPuffs_ = {}
    if handRoot_ ~= nil then
        handRoot_:SetDeepEnabled(false)
    end
    KitchenDelivery.PlaceOnIslandTray(spotIdx, spotPos, info)
    return true
end

--- 找到距离玩家最近的等待上菜顾客目标
---@param px number
---@param pz number
---@return DeliveryTarget|nil target
---@return number dist
function KitchenDelivery.FindNearestTarget(px, pz)
    local best = nil ---@type DeliveryTarget|nil
    local bestD = 9999.0
    for _, tg in ipairs(activeTargets_) do
        -- 同时衡量到顾客本人与到桌旁站位光圈的较近距离，手感更舒适
        local d1 = math.sqrt((tg.custX - px) * (tg.custX - px) + (tg.custZ - pz) * (tg.custZ - pz))
        local d2 = math.sqrt((tg.standPos.x - px) * (tg.standPos.x - px) + (tg.standPos.z - pz) * (tg.standPos.z - pz))
        local d = math.min(d1, d2)
        if d < bestD then
            bestD = d
            best = tg
        end
    end
    return best, bestD
end

--- 返回当前应该引导玩家前往的顾客目标（未在任何桌旁时优先推荐最近的真实营业顾客或东前圆桌）
---@param px number
---@param pz number
---@return DeliveryTarget|nil
function KitchenDelivery.GetRecommendedTarget(px, pz)
    local nearest = KitchenDelivery.FindNearestTarget(px, pz)
    return nearest
end

--- 把手里的热菜餐盘端上最近顾客的桌面并结算收钱！
---@param px number
---@param pz number
---@return boolean ok
---@return string|nil targetLabel
---@return integer totalReward
function KitchenDelivery.DeliverToCustomer(px, pz)
    if carryingInfo_ == nil then
        return false, nil, 0
    end
    local tg, dist = KitchenDelivery.FindNearestTarget(px, pz)
    if tg == nil or dist > DELIVER_RADIUS then
        return false, nil, 0
    end

    local info = carryingInfo_
    carryingInfo_ = nil
    if handTrayNode_ ~= nil then
        handTrayNode_:Remove()
        handTrayNode_ = nil
    end
    handPuffs_ = {}
    if handRoot_ ~= nil then
        handRoot_:SetDeepEnabled(false)
    end

    -- 在顾客面前桌面/吧台稳稳摆上热腾腾的胡桃木餐盘 + 3D 成品菜
    local node, puffs = CreateTrayWithDish(root_, "TableServed_" .. info.recipeId .. "_" .. tg.key,
        tg.platePos, info.recipeId)
    node.scale = Vector3(0.62, 0.62, 0.62)
    tableServed_[#tableServed_ + 1] = {
        targetKey = tg.key,
        node = node,
        puffs = puffs,
        remain = EAT_DURATION,
        pop = 0.0,
    }

    local totalReward = info.reward + DELIVER_TIP
    if onDeliveredCb_ ~= nil then
        onDeliveredCb_(info, totalReward, DELIVER_TIP, tg.label)
    end
    return true, tg.label, totalReward
end

--- 判定玩家当前位置可以执行的端盘/送餐动作
---@param px number
---@param pz number
---@param inPassStation boolean
---@return string|nil action   "pickupTray" | "deliverDish" | "putBackTray"
---@return string|nil label
---@return Vector3|nil focusPoint
function KitchenDelivery.EvaluateAction(px, pz, inPassStation)
    if carryingInfo_ ~= nil then
        local tg, dist = KitchenDelivery.FindNearestTarget(px, pz)
        if tg ~= nil and dist <= DELIVER_RADIUS then
            return "deliverDish", "端给顾客", tg.platePos
        end
        if inPassStation then
            return "putBackTray", "放回岛台", nil
        end
        return nil, nil, nil
    end
    if #islandTrays_ > 0 and inPassStation then
        return "pickupTray", "端起餐盘", nil
    end
    return nil, nil, nil
end

---@param cb fun(info: KitchenDishInfo, totalReward: integer, tip: integer, targetLabel: string)|nil
function KitchenDelivery.SetOnDelivered(cb)
    onDeliveredCb_ = cb
end

---@param cb fun()|nil
function KitchenDelivery.SetOnDishFinished(cb)
    onDishFinishedCb_ = cb
end

--- 每帧更新手持步态摇晃、热气蒸汽、桌上享用倒计时与脏盘回流
---@param dt number
---@param px number
---@param pz number
---@param steamTime number
---@param updateSteamFn fun(list: table[], t: number)
---@param bbqDiners? { seatIdx: integer, x: number, z: number, yaw: number, seatTop: number, isTable: boolean, label: string }[]
function KitchenDelivery.Update(dt, px, pz, steamTime, updateSteamFn, bbqDiners)
    if root_ == nil then
        return
    end
    if not ambientBuilt_ then
        BuildAmbientDiners()
    end
    RebuildActiveTargets(bbqDiners)

    -- 1. 岛台待端餐盘弹性弹出 + 热气
    for _, tr in ipairs(islandTrays_) do
        if tr.pop < 1.0 then
            tr.pop = math.min(1.0, tr.pop + dt / 0.22)
            local s = 0.65 + 0.35 * math.sin(tr.pop * math.pi * 0.5)
            tr.node.scale = Vector3(s, s, s)
        end
        updateSteamFn(tr.puffs, steamTime)
    end

    -- 2. 第一人称手持餐盘随步态自然轻晃 + 热气
    local moveSpeed = math.sqrt((px - lastPlayerX_) * (px - lastPlayerX_) + (pz - lastPlayerZ_) * (pz - lastPlayerZ_))
    lastPlayerX_, lastPlayerZ_ = px, pz
    if carryingInfo_ ~= nil and handRoot_ ~= nil then
        local walking = moveSpeed > 0.002
        handBobT_ = handBobT_ + dt * (walking and 8.5 or 2.2)
        local ampY = walking and 0.012 or 0.004
        local ampX = walking and 0.010 or 0.003
        -- 抬高至画面中下方偏右黄金端盘位（位于底部快捷条之上、右下操作钮之左，完整呈现木托盘与热菜）
        handRoot_.position = Vector3(
            0.08 + math.sin(handBobT_ * 0.5) * ampX,
            -0.21 + math.abs(math.sin(handBobT_)) * ampY,
            0.60)
        handRoot_.rotation = Quaternion(-18.0 + math.sin(handBobT_) * (walking and 2.0 or 0.5), Vector3.RIGHT)
            * Quaternion(math.cos(handBobT_ * 0.5) * (walking and 2.2 or 0.4), Vector3.FORWARD)
    end

    -- 3. 顾客桌面已上菜品的弹出、热气与享用倒计时（吃完自动回流 1 只脏盘到洗碗区！）
    for i = #tableServed_, 1, -1 do
        local ts = tableServed_[i]
        if ts.pop < 1.0 then
            ts.pop = math.min(1.0, ts.pop + dt / 0.24)
            local s = 0.62 + 0.38 * math.sin(ts.pop * math.pi * 0.5)
            ts.node.scale = Vector3(s, s, s)
        end
        updateSteamFn(ts.puffs, steamTime)
        ts.remain = ts.remain - dt
        if ts.remain <= 0.0 then
            ts.node:Remove()
            table.remove(tableServed_, i)
            if onDishFinishedCb_ ~= nil then
                onDishFinishedCb_()
            end
        end
    end
end

---@return { carrying: boolean, carryRecipe: string|nil, pendingTrays: integer, tableServed: integer, targets: integer }
function KitchenDelivery.GetState()
    return {
        carrying = carryingInfo_ ~= nil,
        carryRecipe = carryingInfo_ ~= nil and carryingInfo_.recipeId or nil,
        pendingTrays = #islandTrays_,
        tableServed = #tableServed_,
        targets = #activeTargets_,
    }
end

-- ===== 构建入口 =====

---@param scene Scene
---@param materials table<string, Material>
---@param buildSteamFn fun(parent: Node, name: string, base: Vector3, count: integer, spread: number, rise: number): table[]
---@param setSteamFn fun(list: table[], on: boolean)
---@param attachDishFn fun(recipeId: string, parent: Node, localPos: Vector3): Node, table[]
function KitchenDelivery.Build(scene, materials, buildSteamFn, setSteamFn, attachDishFn)
    scene_ = scene
    materials_ = materials
    buildSteamFn_ = buildSteamFn
    setSteamFn_ = setSteamFn
    attachDishFn_ = attachDishFn
    islandTrays_ = {}
    tableServed_ = {}
    activeTargets_ = {}
    ambientDiners_ = {}
    ambientBuilt_ = false
    carryingInfo_ = nil
    handTrayNode_ = nil
    handPuffs_ = {}
    handBobT_ = 0.0

    root_ = scene_:CreateChild("KitchenDeliveryDynamics")
    EnsureTrayMaterials()
    BuildTrayProp()
    BuildAmbientDiners()

    local cam = Player.GetCameraNode()
    if cam ~= nil then
        handRoot_ = cam:CreateChild("KitchenHandTrayRoot")
        handRoot_.position = Vector3(0.08, -0.21, 0.60)
        handRoot_.rotation = Quaternion(-18.0, Vector3.RIGHT)
        handRoot_:SetDeepEnabled(false)
    end
    print("[KitchenDelivery] 后厨端盘送餐闭环已就绪：岛台胡桃木餐盘 → 第一人称手持端菜 → 1F 顾客桌前上菜收钱 → 吃完回流洗碗")
end

return KitchenDelivery
