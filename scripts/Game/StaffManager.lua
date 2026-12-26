-- Game/StaffManager.lua
-- 全店 3D 真行走员工实体、安全走廊寻路、手持 3D 托盘/脏盘/酒杯道具与 3 大岗位自主工作状态机：
--   · 传菜员「小满」(runner)    ：自动传餐（下方圆桌烧烤餐盘 + 后厨岛台热菜），绝不穿墙不撞桌；
--   · 洗碗工「阿强」(busser)    ：全店巡逻收餐桌/吧台/门口脏盘 → 抱进后厨水槽洗净入柜，全店 6 盘 100% 守恒；
--   · 调酒师「小柚」(bartender) ：吧台酒水台自动完美接酒入烧烤单 + 自动为堂食圆桌端酒上桌！
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local FrontBBQProps = require("Game.FrontBBQProps")
local StaffState = require("Game.StaffState")

local StaffManager = {}

local FLOOR_Y = 0.57
local BAR_Y_ZONE_MIN_Z = -9.45
local BAR_Y_ZONE_MAX_Z = -7.75
local BAR_X_MIN = -4.65
local BAR_X_MAX = 4.65

---@class StaffWaypoint
---@field x number
---@field z number

---@class StaffAgent
---@field id "runner"|"busser"|"bartender"
---@field def StaffRoleDef
---@field handle DynamicCustomerHandle|nil
---@field propRoot Node|nil
---@field hatNode Node|nil
---@field carryTrayNode Node|nil
---@field carryDirtyNode Node|nil
---@field carryDrinkNode Node|nil
---@field x number
---@field z number
---@field yaw number
---@field walkPhase number
---@field walkAmt number
---@field path StaffWaypoint[]
---@field pathIdx integer
---@field state string
---@field workT number
---@field workDur number
---@field statusText string
---@field task table|nil
---@field carryKind "none"|"food"|"dirty"|"drink"
---@field spawned boolean

---@type Scene|nil
local scene_
---@type Node|nil
local root_
---@type table<string, Material>
local mats_ = {}
---@type table<string, StaffAgent>
local agents_ = {}
---@type { frontBBQ: table, dishwash: table, getDelivery: fun(): table, toastFn: fun(msg: string, dur?: number) }|nil
local hooks_
local built_ = false
local scanTimer_ = 0.0

-- ===== 简单材质与 3D 员工配饰/手持道具 =====

---@param name string
---@param color Color
---@param rough number
---@param metal? number
---@param transparent? boolean
local function MakeMat(name, color, rough, metal, transparent)
    if mats_[name] ~= nil then
        return mats_[name]
    end
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", transparent
        and "Techniques/PBR/PBRNoTextureAlpha.xml" or "Techniques/PBR/PBRNoTexture.xml"))
    m:SetShaderParameter("MatDiffColor", Variant(color))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.28, 0.28, 0.28, 16.0)))
    m:SetShaderParameter("Roughness", Variant(rough))
    m:SetShaderParameter("Metallic", Variant(metal or 0.0))
    mats_[name] = m
    return m
end

local function EnsureMaterials()
    MakeMat("stWood",      Color(0.46, 0.27, 0.15, 1.0), 0.46, 0.05)
    MakeMat("stPad",       Color(0.22, 0.16, 0.13, 1.0), 0.72, 0.0)
    MakeMat("stPorcelain", Color(0.96, 0.95, 0.91, 1.0), 0.22, 0.04)
    MakeMat("stFoodGold",  Color(0.86, 0.46, 0.14, 1.0), 0.36, 0.0)
    MakeMat("stFoodRed",   Color(0.76, 0.20, 0.12, 1.0), 0.38, 0.0)
    MakeMat("stGreen",     Color(0.22, 0.62, 0.24, 1.0), 0.50, 0.0)
    MakeMat("stDirty",     Color(0.48, 0.24, 0.10, 0.92), 0.40, 0.0, true)
    MakeMat("stGlass",     Color(0.90, 0.96, 1.00, 0.48), 0.10, 0.05, true)
    MakeMat("stAmber",     Color(0.94, 0.64, 0.14, 0.92), 0.14, 0.02, true)
    MakeMat("stWhite",     Color(0.97, 0.96, 0.93, 1.0), 0.45, 0.0)
    MakeMat("stGold",      Color(0.92, 0.74, 0.26, 1.0), 0.28, 0.78)
    for _, d in ipairs(StaffState.DEFS) do
        local hc = d.hatColor
        MakeMat("hat_" .. d.id, Color(hc[1] / 255.0, hc[2] / 255.0, hc[3] / 255.0, 1.0), 0.52, 0.0)
    end
end

---@param parent Node
---@param id string
---@return Node hatNode, Node foodNode, Node dirtyNode, Node drinkNode
local function BuildAgentProps(parent, id)
    local hatMat = "hat_" .. id
    -- 1. 专属店员服务生帽 + 金色徽章（戴在头顶，一眼区分员工与顾客！）
    local hatNode = parent:CreateChild("StaffHat_" .. id)
    local hb = PropBuilder.new()
    hb:Add(hatMat, CylinderGeometry(0.115, 0.125, 0.075, 16):Translate(0, 0.038, 0))
    hb:Add(hatMat, SphereGeometry(0.118, 14, 8):Scale(1.02, 0.42, 1.02):Translate(0, 0.076, 0))
    -- 朝向模型前向 +X 的帽檐与小金徽
    hb:Add(hatMat, CylinderGeometry(0.115, 0.120, 0.016, 14):Scale(1.15, 1.0, 0.92):Translate(0.065, 0.010, 0))
    hb:Add("stGold", SphereGeometry(0.018, 10, 8):Translate(0.118, 0.044, 0))
    PropBuilder.Attach(hatNode, hb:Build(), mats_)

    -- 2. 传菜 3D 胡桃木托盘（含热腾腾烧烤串/招牌热菜碗，胸前双手端举！）
    local foodNode = parent:CreateChild("StaffFoodTray_" .. id)
    local fb = PropBuilder.new()
    fb:Add("stWood", ChamferBoxGeometry(0.32, 0.016, 0.40, 0.004):Translate(0, 0.008, 0))
    fb:Add("stPad", ChamferBoxGeometry(0.28, 0.004, 0.36, 0.002):Translate(0, 0.017, 0))
    fb:Add("stPorcelain", CylinderGeometry(0.110, 0.082, 0.034, 18):Translate(0, 0.036, -0.04))
    fb:Add("stFoodGold", SphereGeometry(0.085, 12, 8):Scale(1.0, 0.42, 1.0):Translate(0, 0.056, -0.04))
    fb:Add("stFoodRed", SphereGeometry(0.026, 8, 6):Translate(-0.025, 0.072, -0.05))
    fb:Add("stFoodRed", SphereGeometry(0.024, 8, 6):Translate(0.028, 0.070, -0.02))
    fb:Add("stGreen", SphereGeometry(0.018, 8, 6):Translate(0.0, 0.076, -0.04))
    fb:Add("stGlass", CylinderGeometry(0.032, 0.028, 0.095, 12):Translate(0.02, 0.066, 0.11))
    fb:Add("stAmber", CylinderGeometry(0.027, 0.024, 0.070, 12):Translate(0.02, 0.058, 0.11))
    PropBuilder.Attach(foodNode, fb:Build(), mats_)
    foodNode:SetDeepEnabled(false)

    -- 3. 洗碗工 3D 手持脏盘摞
    local dirtyNode = parent:CreateChild("StaffDirtyTray_" .. id)
    local db = PropBuilder.new()
    db:Add("stWood", ChamferBoxGeometry(0.30, 0.014, 0.36, 0.004):Translate(0, 0.007, 0))
    for i = 0, 1 do
        local py = 0.024 + i * 0.026
        db:Add("stPorcelain", CylinderGeometry(0.115, 0.085, 0.018, 18):Translate(0, py, 0))
        db:Add("stDirty", CylinderGeometry(0.062, 0.055, 0.005, 12):Translate(0.01, py + 0.010, -0.01))
    end
    PropBuilder.Attach(dirtyNode, db:Build(), mats_)
    dirtyNode:SetDeepEnabled(false)

    -- 4. 调酒师 3D 手持美酒托盘
    local drinkNode = parent:CreateChild("StaffDrinkTray_" .. id)
    local kb = PropBuilder.new()
    kb:Add("stWood", CylinderGeometry(0.135, 0.130, 0.014, 20):Translate(0, 0.007, 0))
    kb:Add("stGlass", CylinderGeometry(0.036, 0.030, 0.120, 14):Translate(0, 0.074, 0))
    kb:Add("stAmber", CylinderGeometry(0.031, 0.026, 0.088, 14):Translate(0, 0.064, 0))
    kb:Add("stWhite", SphereGeometry(0.032, 10, 8):Scale(1.0, 0.42, 1.0):Translate(0, 0.114, 0))
    PropBuilder.Attach(drinkNode, kb:Build(), mats_)
    drinkNode:SetDeepEnabled(false)

    return hatNode, foodNode, dirtyNode, drinkNode
end

-- ===== 1F 智能走廊安全寻路（自动绕开吧台柜体、4 张圆桌、隔墙与厨房门洞）=====

---@param x number
---@param z number
---@return "kitchen"|"bar_behind"|"hall"
local function ZoneOf(x, z)
    if x >= 6.18 then
        return "kitchen"
    end
    if x > BAR_X_MIN and x < BAR_X_MAX and z >= BAR_Y_ZONE_MIN_Z and z <= BAR_Y_ZONE_MAX_Z then
        return "bar_behind"
    end
    return "hall"
end

---@param list StaffWaypoint[]
---@param x number
---@param z number
local function PushWP(list, x, z)
    local last = list[#list]
    if last ~= nil then
        local dx, dz = x - last.x, z - last.z
        if dx * dx + dz * dz < 0.04 then
            return
        end
    end
    list[#list + 1] = { x = x, z = z }
end

---@param fx number
---@param fz number
---@param tx number
---@param tz number
---@return StaffWaypoint[]
local function BuildSafePath(fx, fz, tx, tz)
    local pts = {} ---@type StaffWaypoint[]
    local zFrom = ZoneOf(fx, fz)
    local zTo = ZoneOf(tx, tz)

    if zFrom == zTo then
        if zFrom == "kitchen" then
            -- 后厨内部：若横跨中央岛台（x 7.98..10.22, z -7.22..-6.38），走西侧或北侧走廊绕过岛台
            if (fz > -6.30 and tz < -7.25) or (fz < -7.25 and tz > -6.30) then
                local sideX = (fx + tx) * 0.5 > 9.35 and 10.60 or 7.38
                PushWP(pts, sideX, fz)
                PushWP(pts, sideX, tz)
            end
        elseif zFrom == "hall" then
            -- 大厅内跨越两侧圆桌区时，借中央主通道（x = ±0.85）通行绝不穿圆桌
            if math.abs(fx) > 2.0 and math.abs(tx) > 2.0 and (fx * tx < 0 or math.abs(fz - tz) > 1.8) then
                PushWP(pts, (fx > 0) and 1.35 or -1.35, fz)
                PushWP(pts, (tx > 0) and 1.35 or -1.35, tz)
            elseif math.abs(tx) > 2.2 and tz > -4.6 and math.abs(fx - tx) > 1.2 then
                PushWP(pts, (tx > 0) and 1.35 or -1.35, tz)
            end
        end
        PushWP(pts, tx, tz)
        return pts
    end

    -- 1. 先安全走出起点区域至枢纽点
    local curX, curZ = fx, fz
    if zFrom == "kitchen" then
        if curZ > -7.20 then
            PushWP(pts, 7.35, -5.85)
            PushWP(pts, 7.35, -8.30)
        elseif curX > 8.0 and curZ < -7.20 then
            PushWP(pts, 7.35, -8.30)
        end
        PushWP(pts, 6.15, -8.30)
        PushWP(pts, 5.25, -8.30)
        curX, curZ = 5.25, -8.30
    elseif zFrom == "bar_behind" then
        local exitEast = (zTo == "kitchen") or (tx >= 0.0)
        if exitEast then
            PushWP(pts, 5.25, -8.35)
            curX, curZ = 5.25, -8.35
        else
            PushWP(pts, -5.25, -8.35)
            curX, curZ = -5.25, -8.35
        end
    else
        -- 从大厅出发：先回到避开圆桌的主过道
        if math.abs(curX) > 2.1 and curZ > -4.6 then
            local midX = (curX > 0) and 1.35 or -1.35
            PushWP(pts, midX, curZ)
            curX = midX
        end
    end

    -- 2. 中转走向目标区域入口
    if zTo == "kitchen" then
        if curZ > -5.6 then
            PushWP(pts, 5.25, -5.20)
        end
        PushWP(pts, 5.25, -8.30)
        PushWP(pts, 6.15, -8.30)
        PushWP(pts, 7.35, -8.30)
        if tz > -7.10 then
            PushWP(pts, 7.35, -5.85)
        end
    elseif zTo == "bar_behind" then
        if curX >= 0.0 then
            if curZ > -6.0 then
                PushWP(pts, 5.25, -5.20)
            end
            PushWP(pts, 5.25, -8.35)
        else
            if curZ > -6.0 then
                PushWP(pts, -5.25, -5.20)
            end
            PushWP(pts, -5.25, -8.35)
        end
    else
        -- 目标在大厅：绕过吧台侧翼进入主过道再到圆桌前
        if curZ < -6.2 then
            local gateX = (curX >= 0.0) and 5.25 or -5.25
            PushWP(pts, gateX, -5.15)
            curX, curZ = gateX, -5.15
        end
        if math.abs(tx) > 2.1 and tz > -4.6 then
            local midX = (tx > 0) and 1.35 or -1.35
            PushWP(pts, midX, -4.95)
            PushWP(pts, midX, tz)
        end
    end

    PushWP(pts, tx, tz)
    return pts
end

---@param ag StaffAgent
---@param tx number
---@param tz number
local function StartWalk(ag, tx, tz)
    ag.path = BuildSafePath(ag.x, ag.z, tx, tz)
    ag.pathIdx = 1
end

---@param from number
---@param to number
---@param maxStep number
---@return number
local function TurnToward(from, to, maxStep)
    local d = (to - from + math.pi) % (2.0 * math.pi) - math.pi
    if math.abs(d) <= maxStep then
        return to
    end
    return from + (d > 0 and maxStep or -maxStep)
end

--- 推进寻路移动；到达终点返回 true
---@param ag StaffAgent
---@param speed number
---@param dt number
---@return boolean arrived
local function StepWalk(ag, speed, dt)
    if ag.path == nil or ag.pathIdx > #ag.path then
        ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
        return true
    end
    local wp = ag.path[ag.pathIdx]
    local dx = wp.x - ag.x
    local dz = wp.z - ag.z
    local dist = math.sqrt(dx * dx + dz * dz)
    local step = speed * dt
    if dist <= step + 0.03 then
        ag.x, ag.z = wp.x, wp.z
        ag.pathIdx = ag.pathIdx + 1
        if ag.pathIdx > #ag.path then
            ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 6.0)
            return true
        end
    else
        local inv = 1.0 / dist
        ag.x = ag.x + dx * inv * step
        ag.z = ag.z + dz * inv * step
        local wantYaw = FrontBBQProps.FaceDir(dx, dz)
        ag.yaw = TurnToward(ag.yaw, wantYaw, 8.5 * dt)
    end
    ag.walkPhase = ag.walkPhase + dt * (5.2 * speed)
    ag.walkAmt = math.min(1.0, ag.walkAmt + dt * 8.0)
    return false
end

---@param ag StaffAgent
---@param kind "none"|"food"|"dirty"|"drink"
local function SetCarryVisual(ag, kind)
    ag.carryKind = kind
    if ag.carryTrayNode ~= nil then ag.carryTrayNode:SetDeepEnabled(kind == "food") end
    if ag.carryDirtyNode ~= nil then ag.carryDirtyNode:SetDeepEnabled(kind == "dirty") end
    if ag.carryDrinkNode ~= nil then ag.carryDrinkNode:SetDeepEnabled(kind == "drink") end
end

---@param ag StaffAgent
---@param clock number
local function SyncAgentVisual(ag, clock)
    local working = StaffState.IsWorking(ag.id)
    if not working then
        if ag.handle ~= nil then
            FrontBBQProps.UpdateDynamicCustomer(ag.handle, ag.x, ag.z, ag.yaw, false, 0, 0, 0, 0, FLOOR_Y, 0, FLOOR_Y)
        end
        if ag.propRoot ~= nil then
            ag.propRoot:SetDeepEnabled(false)
        end
        return
    end
    if ag.handle == nil and root_ ~= nil then
        ag.handle = FrontBBQProps.CreateDynamicCustomer(root_, "StaffModel_" .. ag.id, ag.def.variant, 0.0)
    end
    if ag.handle == nil then
        return
    end
    local bob = (ag.walkAmt > 0.1) and (0.012 * math.abs(math.sin(ag.walkPhase)))
        or (0.004 * math.sin(clock * 2.4 + ag.def.variant))
    local lean = 0.028 * math.sin(ag.walkPhase) * ag.walkAmt
    FrontBBQProps.UpdateDynamicCustomer(ag.handle, ag.x, ag.z, ag.yaw, true,
        bob, lean, ag.walkPhase, ag.walkAmt, FLOOR_Y, 0.0, FLOOR_Y)
    if ag.propRoot ~= nil then
        ag.propRoot:SetEnabled(true)
        ag.propRoot.position = Vector3(ag.x, FLOOR_Y + bob, ag.z)
        ag.propRoot.rotation = Quaternion(math.deg(ag.yaw), Vector3.UP)
        local h = ag.handle.height or 1.68
        if ag.hatNode ~= nil then
            ag.hatNode:SetDeepEnabled(true)
            ag.hatNode.position = Vector3(0.0, h - 0.06, 0.0)
        end
        -- 仅按当前 carryKind 精准显示对应 3D 手持道具（绝不在空闲时用 SetDeepEnabled 误显空托盘！）
        SetCarryVisual(ag, ag.carryKind)
        local handY = h * 0.56
        local handX = 0.34
        if ag.carryTrayNode ~= nil then ag.carryTrayNode.position = Vector3(handX, handY, 0.0) end
        if ag.carryDirtyNode ~= nil then ag.carryDirtyNode.position = Vector3(handX, handY, 0.0) end
        if ag.carryDrinkNode ~= nil then ag.carryDrinkNode.position = Vector3(handX, handY, 0.0) end
    end
end

-- ===== 岗位 1：传菜员「小满」(runner) 状态机 =====
---@param ag StaffAgent
---@param dt number
local function UpdateRunner(ag, dt)
    if hooks_ == nil then return end
    local speed, workDur, bonusTip = StaffState.GetStats("runner")
    local frontBBQ = hooks_.frontBBQ
    local kd = hooks_.getDelivery()

    if ag.state == "idle" then
        SetCarryVisual(ag, "none")
        ag.statusText = ""
        -- 1) 优先认领下方大厅圆桌的齐单烧烤餐盘！
        local bbqList = frontBBQ.GetPendingStaffDeliveries()
        if bbqList ~= nil and #bbqList > 0 then
            local ord = bbqList[1]
            ag.task = { kind = "bbq", ticketId = ord.ticketId, lane = ord.lane, seatLabel = ord.seatLabel,
                seatX = ord.seatX, seatZ = ord.seatZ }
            ag.state = "to_bbq_pass"
            ag.statusText = string.format("小满·去端 %02d号烧烤", ord.ticketId)
            StartWalk(ag, FrontBBQProps.PASS_X[ord.lane] or 2.14, -8.35)
            return
        end
        -- 2) 其次认领后厨中央岛台已做好的堂食热菜！
        if kd ~= nil then
            local dishTask = kd.FindStaffDishTask()
            if dishTask ~= nil then
                ag.task = { kind = "kitchen", spotIdx = dishTask.spotIdx, targetKey = dishTask.targetKey,
                    label = dishTask.label, standPos = dishTask.standPos, recipeName = dishTask.recipeName }
                ag.state = "to_kitchen_pass"
                ag.statusText = "小满·去后厨端" .. dishTask.recipeName
                StartWalk(ag, 9.30, -5.85)
                return
            end
        end
        -- 无任务时回到大厅迎宾待命点
        local ix, iz = ag.def.idlePos.x, ag.def.idlePos.z
        if math.abs(ag.x - ix) + math.abs(ag.z - iz) > 0.25 then
            if #ag.path == 0 or ag.pathIdx > #ag.path then
                StartWalk(ag, ix, iz)
            end
            StepWalk(ag, speed * 0.85, dt)
        else
            ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
            ag.yaw = TurnToward(ag.yaw, ag.def.idlePos.yaw, 5.0 * dt)
        end

    elseif ag.state == "to_bbq_pass" then
        if StepWalk(ag, speed, dt) then
            local tk = ag.task
            -- 再次确认这单还在装盘位上（没被老板抢先自己端走）
            local stillPending = false
            local list = frontBBQ.GetPendingStaffDeliveries()
            for _, o in ipairs(list) do
                if tk ~= nil and o.ticketId == tk.ticketId then
                    stillPending = true
                    break
                end
            end
            if not stillPending or tk == nil then
                ag.task = nil
                ag.state = "idle"
                return
            end
            SetCarryVisual(ag, "food")
            ag.state = "deliver_bbq"
            ag.statusText = "小满·传菜→" .. tk.seatLabel
            local standX = (tk.seatX > 0) and 2.00 or -2.00
            local tz = (tk.seatZ < -1.9) and -3.60 or -0.20
            StartWalk(ag, standX, tz)
        end

    elseif ag.state == "deliver_bbq" then
        if StepWalk(ag, speed, dt) then
            ag.workT = ag.workT + dt
            if ag.workT >= workDur then
                ag.workT = 0.0
                local tk = ag.task
                SetCarryVisual(ag, "none")
                if tk ~= nil then
                    if frontBBQ.DeliverTicketByStaff(tk.ticketId, bonusTip) then
                        StaffState.RecordTaskDone("runner")
                    end
                end
                ag.task = nil
                ag.state = "idle"
            end
        end

    elseif ag.state == "to_kitchen_pass" then
        if StepWalk(ag, speed, dt) then
            local tk = ag.task
            local info = (tk ~= nil and kd ~= nil) and kd.ClaimIslandTrayForStaff(tk.spotIdx) or nil
            if info == nil or tk == nil then
                ag.task = nil
                ag.state = "idle"
                return
            end
            tk.dishInfo = info
            SetCarryVisual(ag, "food")
            ag.state = "deliver_kitchen"
            ag.statusText = "小满·端热菜→" .. tk.label
            StartWalk(ag, tk.standPos.x, tk.standPos.z)
        end

    elseif ag.state == "deliver_kitchen" then
        if StepWalk(ag, speed, dt) then
            ag.workT = ag.workT + dt
            if ag.workT >= workDur then
                ag.workT = 0.0
                local tk = ag.task
                SetCarryVisual(ag, "none")
                if tk ~= nil and tk.dishInfo ~= nil and kd ~= nil then
                    local ok = kd.CompleteStaffDishDelivery(tk.targetKey, tk.dishInfo, bonusTip)
                    if ok then
                        StaffState.RecordTaskDone("runner")
                    end
                end
                ag.task = nil
                ag.state = "idle"
            end
        end
    end
end

-- ===== 岗位 2：全能洗碗工「阿强」(busser) 状态机 =====
---@param ag StaffAgent
---@param dt number
local function UpdateBusser(ag, dt)
    if hooks_ == nil then return end
    local speed, workDur, bonusTip = StaffState.GetStats("busser")
    local dw = hooks_.dishwash
    local kd = hooks_.getDelivery()

    if ag.state == "idle" then
        SetCarryVisual(ag, "none")
        ag.statusText = ""
        -- 1) 沥水架有玩家洗好的干净盘 → 顺手整理入柜
        local dwSt = dw.GetState()
        if dwSt.cleanCount > 0 and dwSt.step == "idle" then
            dw.StoreRackByStaff()
        end
        -- 2) 后厨水槽有待洗脏盘（且玩家没正在水槽手动刷洗）→ 直接洗盘！
        if dwSt.dirtyCount > 0 and dwSt.step == "idle" then
            ag.state = "to_sink_wash"
            ag.statusText = "阿强·去水槽洗盘"
            StartWalk(ag, 10.65, -8.70)
            return
        end
        -- 3) 全店餐桌/吧台有吃完留下的脏餐盘 → 巡店收盘翻台！
        if kd ~= nil then
            local dirtyTask = kd.FindStaffDirtyTray()
            if dirtyTask ~= nil then
                ag.task = dirtyTask
                ag.state = "to_dirty_table"
                ag.statusText = "阿强·去收" .. dirtyTask.label
                StartWalk(ag, dirtyTask.standPos.x, dirtyTask.standPos.z)
                return
            end
        end
        -- 4) 门口回收台有脏盘 → 抱回后厨水槽！
        if dwSt.returnCount > 0 then
            ag.state = "to_return_bin"
            ag.statusText = "阿强·去门口收脏盘"
            StartWalk(ag, 1.85, -3.55)
            return
        end
        -- 空闲待命在后厨洗碗池旁
        local ix, iz = ag.def.idlePos.x, ag.def.idlePos.z
        if math.abs(ag.x - ix) + math.abs(ag.z - iz) > 0.25 then
            if #ag.path == 0 or ag.pathIdx > #ag.path then
                StartWalk(ag, ix, iz)
            end
            StepWalk(ag, speed * 0.85, dt)
        else
            ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
            ag.yaw = TurnToward(ag.yaw, ag.def.idlePos.yaw, 5.0 * dt)
        end

    elseif ag.state == "to_dirty_table" then
        if StepWalk(ag, speed, dt) then
            local tk = ag.task
            local ok = (tk ~= nil and kd ~= nil) and kd.ClaimDirtyTrayForStaff(tk.id) or false
            if not ok then
                ag.task = nil
                ag.state = "idle"
                return
            end
            SetCarryVisual(ag, "dirty")
            ag.state = "bring_dirty_to_sink"
            ag.statusText = "阿强·抱脏盘回水槽"
            StartWalk(ag, 10.65, -8.70)
        end

    elseif ag.state == "to_return_bin" then
        if StepWalk(ag, speed, dt) then
            if not dw.TakeOneReturnPlateForStaff() then
                ag.state = "idle"
                return
            end
            SetCarryVisual(ag, "dirty")
            ag.state = "bring_dirty_to_sink"
            ag.statusText = "阿强·抱脏盘回水槽"
            StartWalk(ag, 10.65, -8.70)
        end

    elseif ag.state == "bring_dirty_to_sink" then
        if StepWalk(ag, speed, dt) then
            SetCarryVisual(ag, "none")
            dw.AddDirtyPlateToSink()
            ag.task = nil
            ag.state = "washing"
            ag.workT = 0.0
            ag.workDur = workDur
            ag.statusText = "阿强·洗盘中"
        end

    elseif ag.state == "to_sink_wash" then
        if StepWalk(ag, speed, dt) then
            local dwSt = dw.GetState()
            if dwSt.dirtyCount <= 0 or dwSt.step ~= "idle" then
                ag.state = "idle"
                return
            end
            ag.state = "washing"
            ag.workT = 0.0
            ag.workDur = workDur
            ag.statusText = "阿强·洗盘中"
        end

    elseif ag.state == "washing" then
        ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
        ag.yaw = TurnToward(ag.yaw, -math.pi * 0.5, 6.0 * dt)
        local dwSt = dw.GetState()
        if dwSt.dirtyCount <= 0 or dwSt.step ~= "idle" then
            ag.workT = 0.0
            ag.state = "idle"
            return
        end
        ag.workT = ag.workT + dt
        if ag.workT >= ag.workDur then
            ag.workT = 0.0
            if dw.WashOnePlateByStaff(bonusTip) then
                StaffState.RecordTaskDone("busser")
            end
            ag.state = "idle"
        end
    end
end

-- ===== 岗位 3：吧台调酒师「小柚」(bartender) 状态机 =====
---@param ag StaffAgent
---@param dt number
local function UpdateBartender(ag, dt)
    if hooks_ == nil then return end
    local speed, workDur, bonusTip = StaffState.GetStats("bartender")
    local frontBBQ = hooks_.frontBBQ
    local kd = hooks_.getDelivery()

    if ag.state == "idle" then
        SetCarryVisual(ag, "none")
        ag.statusText = ""
        -- 1) 优先处理前台烧烤活跃单里的酒水需求
        local bbqDrink = frontBBQ.PeekStaffDrinkTask()
        if bbqDrink ~= nil then
            ag.task = { kind = "bbq_drink", ticketId = bbqDrink.ticketId, drinkKey = bbqDrink.drinkKey,
                drinkName = bbqDrink.drinkName, stationX = bbqDrink.stationX }
            ag.state = "to_drink_station"
            ag.statusText = "小柚·调" .. bbqDrink.drinkName
            StartWalk(ag, bbqDrink.stationX, -8.38)
            return
        end
        -- 2) 其次处理堂食圆桌点酒顾客！
        if kd ~= nil then
            local kdDrink = kd.FindStaffDrinkTask()
            if kdDrink ~= nil then
                ag.task = { kind = "kd_drink", targetKey = kdDrink.targetKey, drinkKey = kdDrink.drinkKey,
                    drinkName = kdDrink.drinkName, stationX = kdDrink.stationX,
                    label = kdDrink.label, standPos = kdDrink.standPos }
                ag.state = "to_drink_station"
                ag.statusText = "小柚·打" .. kdDrink.drinkName
                StartWalk(ag, kdDrink.stationX, -8.38)
                return
            end
        end
        -- 空闲待命在吧台酒水区
        local ix, iz = ag.def.idlePos.x, ag.def.idlePos.z
        if math.abs(ag.x - ix) + math.abs(ag.z - iz) > 0.25 then
            if #ag.path == 0 or ag.pathIdx > #ag.path then
                StartWalk(ag, ix, iz)
            end
            StepWalk(ag, speed * 0.85, dt)
        else
            ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
            ag.yaw = TurnToward(ag.yaw, ag.def.idlePos.yaw, 5.0 * dt)
        end

    elseif ag.state == "to_drink_station" then
        if StepWalk(ag, speed, dt) then
            ag.state = "pouring"
            ag.workT = 0.0
            ag.workDur = workDur
        end

    elseif ag.state == "pouring" then
        ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
        ag.yaw = TurnToward(ag.yaw, math.pi * 0.5, 6.0 * dt)
        ag.workT = ag.workT + dt
        if ag.workT >= ag.workDur then
            ag.workT = 0.0
            local tk = ag.task
            if tk == nil then
                ag.state = "idle"
                return
            end
            if tk.kind == "bbq_drink" then
                if frontBBQ.CompleteStaffDrinkPour(tk.ticketId, tk.drinkKey, bonusTip) then
                    StaffState.RecordTaskDone("bartender")
                end
                ag.task = nil
                ag.state = "idle"
            else
                -- 堂食点酒：端着 3D 美酒走出吧台送到圆桌！
                SetCarryVisual(ag, "drink")
                ag.state = "deliver_kd_drink"
                ag.statusText = "小柚·端酒→" .. tk.label
                StartWalk(ag, tk.standPos.x, tk.standPos.z)
            end
        end

    elseif ag.state == "deliver_kd_drink" then
        if StepWalk(ag, speed, dt) then
            local tk = ag.task
            SetCarryVisual(ag, "none")
            if tk ~= nil and kd ~= nil then
                if kd.CompleteStaffDrinkDelivery(tk.targetKey, tk.drinkKey, bonusTip) then
                    StaffState.RecordTaskDone("bartender")
                end
            end
            ag.task = nil
            ag.state = "idle"
        end
    end
end

-- ===== 生命周期与对外接口 =====

---@param scene Scene
---@param hooks { frontBBQ: table, dishwash: table, getDelivery: fun(): table, toastFn: fun(msg: string, dur?: number) }
function StaffManager.Build(scene, hooks)
    scene_ = scene
    hooks_ = hooks
    if root_ ~= nil then
        root_:Remove()
        root_ = nil
    end
    root_ = scene_:CreateChild("StaffSystemRoot")
    EnsureMaterials()
    StaffState.Init()
    agents_ = {}
    for _, d in ipairs(StaffState.DEFS) do
        local propRoot = root_:CreateChild("StaffProps_" .. d.id)
        local hatN, foodN, dirtyN, drinkN = BuildAgentProps(propRoot, d.id)
        propRoot:SetDeepEnabled(false)
        agents_[d.id] = {
            id = d.id,
            def = d,
            handle = nil,
            propRoot = propRoot,
            hatNode = hatN,
            carryTrayNode = foodN,
            carryDirtyNode = dirtyN,
            carryDrinkNode = drinkN,
            x = d.idlePos.x,
            z = d.idlePos.z,
            yaw = d.idlePos.yaw,
            walkPhase = 0.0,
            walkAmt = 0.0,
            path = {},
            pathIdx = 1,
            state = "idle",
            workT = 0.0,
            workDur = 1.0,
            statusText = "",
            task = nil,
            carryKind = "none",
            spawned = false,
        }
    end
    built_ = true
    print("[StaffManager] 员工系统已就绪：传菜员「小满」 / 洗碗工「阿强」 / 调酒师「小柚」")
end

--- 返回所有在岗员工头顶状态浮标（正在洗盘/调酒时显示精致圆形进度环，走动传餐时显示工牌短气泡！）
---@return table[]
function StaffManager.GetMarkers()
    local list = {}
    for _, d in ipairs(StaffState.DEFS) do
        local ag = agents_[d.id]
        if ag ~= nil and StaffState.IsWorking(d.id) and ag.handle ~= nil then
            local h = (ag.handle.height or 1.68) + 0.30
            if ag.state == "washing" or ag.state == "pouring" then
                local prog = math.max(0.0, math.min(1.0, ag.workT / math.max(0.1, ag.workDur)))
                local remain = math.max(1, math.ceil(ag.workDur - ag.workT))
                list[#list + 1] = {
                    kind = "eatRing",
                    x = ag.x,
                    y = FLOOR_Y + h,
                    z = ag.z,
                    progress = prog,
                    remainSec = remain,
                }
            elseif ag.statusText ~= nil and ag.statusText ~= "" then
                local laneCol = (d.id == "runner") and 1 or ((d.id == "busser") and 3 or 2)
                list[#list + 1] = {
                    kind = "bubble",
                    x = ag.x,
                    y = FLOOR_Y + h,
                    z = ag.z,
                    text = ag.statusText,
                    lane = laneCol,
                    style = "cream",
                }
            end
        end
    end
    return list
end

--- 查询是否有员工正在靠近某点（用于穿行厨房布艺门帘与自动门）
---@param x number
---@param z number
---@param radius number
---@return boolean
function StaffManager.IsAnyNearPoint(x, z, radius)
    local r2 = radius * radius
    for _, d in ipairs(StaffState.DEFS) do
        local ag = agents_[d.id]
        if ag ~= nil and StaffState.IsWorking(d.id) then
            local dx, dz = ag.x - x, ag.z - z
            if dx * dx + dz * dz <= r2 then
                return true
            end
        end
    end
    return false
end

--- 返回员工实时状态文本（供 StaffUI 卡片展示当前在干嘛）
---@param id string
---@return string
function StaffManager.GetLiveStatus(id)
    local ag = agents_[id]
    if not StaffState.GetEntry(id).hired then
        return "待招募"
    end
    if not StaffState.IsWorking(id) then
        return "休息中"
    end
    if ag ~= nil and ag.statusText ~= nil and ag.statusText ~= "" then
        return ag.statusText
    end
    return "在岗待命"
end

---@param dt number
function StaffManager.Update(dt)
    if not built_ then
        return
    end
    scanTimer_ = scanTimer_ + dt
    for _, d in ipairs(StaffState.DEFS) do
        local ag = agents_[d.id]
        if ag ~= nil then
            if StaffState.IsWorking(d.id) then
                if d.id == "runner" then
                    UpdateRunner(ag, dt)
                elseif d.id == "busser" then
                    UpdateBusser(ag, dt)
                elseif d.id == "bartender" then
                    UpdateBartender(ag, dt)
                end
            else
                -- 休息时清空进行中的占位，若手里正拿着未送达的脏盘安全放回水槽守恒！
                if ag.carryKind == "dirty" and hooks_ ~= nil then
                    hooks_.dishwash.AddDirtyPlateToSink()
                end
                SetCarryVisual(ag, "none")
                ag.task = nil
                ag.state = "idle"
                ag.statusText = ""
                ag.workT = 0.0
            end
            SyncAgentVisual(ag, scanTimer_)
        end
    end
end

return StaffManager
