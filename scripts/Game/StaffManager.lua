-- Game/StaffManager.lua
-- 全店 3D 全骨骼关节真行走员工、安全走廊寻路与 3 大岗位自主工作状态机（使用独立设计的 StaffModels）：
--   · 传菜员「小满」(runner)    ：双手真端盘稳托胡桃木托盘 + 桌前鞠躬前送传菜动画（下方圆桌烧烤 + 后厨热菜）
--   · 洗碗工「阿强」(busser)    ：全店巡逻双手捧脏盘回后厨 + 水槽前左手托盘右手海绵高速画圈搓洗动画
--   · 调酒师「小柚」(bartender) ：吧台酒水台双手银亮雪克杯花式摇酒动画 + 堂食圆桌端酒上桌
local FrontBBQProps = require("Game.FrontBBQProps")
local StaffState = require("Game.StaffState")
local StaffModels = require("Game.StaffModels")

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
---@field rig StaffRig|nil
---@field x number
---@field z number
---@field yawDeg number       标准左手系朝向角度（0°=+Z南, 180°=-Z北, 90°=+X东, -90°=-X西）
---@field walkPhase number
---@field walkAmt number
---@field path StaffWaypoint[]
---@field pathIdx integer
---@field state string
---@field animMode "idle"|"walk"|"carry"|"place"|"wash"|"shake"
---@field workT number
---@field workDur number
---@field statusText string
---@field task table|nil
---@field carryKind "none"|"food"|"dirty"|"drink"

---@type Scene|nil
local scene_
---@type Node|nil
local root_
---@type table<string, StaffAgent>
local agents_ = {}
---@type { frontBBQ: table, dishwash: table, getDelivery: fun(): table, toastFn: fun(msg: string, dur?: number) }|nil
local hooks_
local built_ = false
local scanTimer_ = 0.0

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
            if (fz > -6.30 and tz < -7.25) or (fz < -7.25 and tz > -6.30) then
                local sideX = (fx + tx) * 0.5 > 9.35 and 10.60 or 7.38
                PushWP(pts, sideX, fz)
                PushWP(pts, sideX, tz)
            end
        elseif zFrom == "hall" then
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
        if math.abs(curX) > 2.1 and curZ > -4.6 then
            local midX = (curX > 0) and 1.35 or -1.35
            PushWP(pts, midX, curZ)
            curX = midX
        end
    end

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

---@param fromDeg number
---@param toDeg number
---@param maxStepDeg number
---@return number
local function TurnDegToward(fromDeg, toDeg, maxStepDeg)
    local d = ((toDeg - fromDeg + 180.0) % 360.0) - 180.0
    if math.abs(d) <= maxStepDeg then
        return toDeg
    end
    return fromDeg + (d > 0 and maxStepDeg or -maxStepDeg)
end

--- 计算局部 +Z 朝向 (dx, dz) 的标准角度（度）
---@param dx number
---@param dz number
---@return number
local function YawDegFor(dx, dz)
    if dx * dx + dz * dz < 1e-6 then
        return 0.0
    end
    return math.deg(math.atan(dx, dz))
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
    if wp == nil then
        ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
        return true
    end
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
        local wantYaw = YawDegFor(dx, dz)
        ag.yawDeg = TurnDegToward(ag.yawDeg, wantYaw, 480.0 * dt)
    end
    ag.walkPhase = ag.walkPhase + dt * (5.4 * speed)
    ag.walkAmt = math.min(1.0, ag.walkAmt + dt * 9.0)
    return false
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
        ag.carryKind = "none"
        ag.animMode = "idle"
        ag.statusText = ""
        -- 1) 优先认领前台烧烤齐单（前台吧台座 + 下方大厅圆桌全由小满出餐！）
        local bbqList = frontBBQ.GetPendingStaffDeliveries()
        if bbqList ~= nil and #bbqList > 0 then
            local ord = bbqList[1]
            local pickX = (FrontBBQProps.PASS_X[ord.lane] --[[@as number|nil]]) or 2.14
            if ord.trayLoc == "bay" and ord.trayBay ~= nil then
                local bx = FrontBBQProps.BAY_X[ord.trayBay] --[[@as number|nil]]
                if bx ~= nil then
                    pickX = bx
                end
            end
            ag.task = {
                kind = "bbq",
                ticketId = ord.ticketId,
                lane = ord.lane,
                seatIsTable = ord.seatIsTable == true,
                seatLabel = ord.seatLabel,
                seatX = ord.seatX,
                seatZ = ord.seatZ,
                claimed = false,
            }
            ag.state = "to_bbq_pass"
            ag.animMode = "walk"
            ag.statusText = string.format("小满·出餐 %02d号", ord.ticketId)
            StartWalk(ag, pickX, -8.35)
            return
        end
        -- 2) 其次认领后厨中央岛台已装盘好的堂食热菜！
        if kd ~= nil then
            local dishTask = kd.FindStaffDishTask()
            if dishTask ~= nil then
                ag.task = {
                    kind = "kitchen",
                    spotIdx = dishTask.spotIdx,
                    spotPos = dishTask.spotPos,
                    targetKey = dishTask.targetKey,
                    label = dishTask.label,
                    standPos = dishTask.standPos,
                    seatX = dishTask.seatX,
                    seatZ = dishTask.seatZ,
                    recipeName = dishTask.recipeName,
                }
                ag.state = "to_kitchen_pass"
                ag.animMode = "walk"
                ag.statusText = "小满·去岛台端" .. dishTask.recipeName
                StartWalk(ag, 9.30, -5.85)
                return
            end
        end
        -- 空闲回吧台东侧出餐候命位（离装盘位和后厨门洞都近，出餐秒响应！）
        local ix, iz = ag.def.idlePos.x, ag.def.idlePos.z
        if math.abs(ag.x - ix) + math.abs(ag.z - iz) > 0.25 then
            if #ag.path == 0 or ag.pathIdx > #ag.path then
                StartWalk(ag, ix, iz)
            end
            ag.animMode = "walk"
            StepWalk(ag, speed * 0.85, dt)
        else
            ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
            ag.yawDeg = TurnDegToward(ag.yawDeg, ag.def.idlePos.yaw, 280.0 * dt)
            ag.animMode = "idle"
        end

    elseif ag.state == "to_bbq_pass" then
        ag.animMode = "walk"
        if StepWalk(ag, speed, dt) then
            local tk = ag.task
            -- 真实从装盘位/自取窗端走 3D 烧烤盘（原台面餐盘同步消失，杜绝与玩家抢盘）
            if tk == nil or (not frontBBQ.ClaimTrayForStaff(tk.ticketId)) then
                ag.task = nil
                ag.state = "idle"
                return
            end
            tk.claimed = true
            ag.carryKind = "food"
            ag.animMode = "carry"
            ag.state = "deliver_bbq"
            ag.workT = 0.0
            ag.statusText = "小满·端往 " .. tk.seatLabel
            if tk.seatIsTable then
                -- 下方大厅圆桌：安全绕出吧台送到对应圆桌旁
                local standX = (tk.seatX > 0) and 2.00 or -2.00
                local tz = (tk.seatZ < -1.9) and -3.60 or -0.20
                StartWalk(ag, standX, tz)
            else
                -- 前台吧台座：沿吧台内通道直接端到该顾客正对面隔台递餐！
                local barX = math.max(-4.25, math.min(4.25, tk.seatX))
                StartWalk(ag, barX, -8.35)
            end
        end

    elseif ag.state == "deliver_bbq" then
        local arrived = StepWalk(ag, speed, dt)
        if not arrived then
            ag.animMode = "carry"
        else
            -- 走到顾客面前转身正对顾客（圆桌或前台吧台座），执行优雅鞠躬前送递餐动画！
            local tk = ag.task
            if tk ~= nil then
                ag.yawDeg = TurnDegToward(ag.yawDeg, YawDegFor(tk.seatX - ag.x, tk.seatZ - ag.z), 440.0 * dt)
            end
            ag.animMode = "place"
            ag.workT = ag.workT + dt
            if ag.workT >= workDur then
                ag.workT = 0.0
                ag.carryKind = "none"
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
        ag.animMode = "walk"
        if StepWalk(ag, speed, dt) then
            local tk = ag.task
            local info = (tk ~= nil and kd ~= nil) and kd.ClaimIslandTrayForStaff(tk.spotIdx) or nil
            if info == nil or tk == nil then
                ag.task = nil
                ag.state = "idle"
                return
            end
            tk.dishInfo = info
            if kd ~= nil then
                kd.SetStaffDelivering(tk.targetKey, "dish", true)
            end
            ag.carryKind = "food"
            ag.animMode = "carry"
            ag.state = "deliver_kitchen"
            ag.workT = 0.0
            ag.statusText = "小满·端热菜→" .. tk.label
            StartWalk(ag, tk.standPos.x, tk.standPos.z)
        end

    elseif ag.state == "deliver_kitchen" then
        local arrived = StepWalk(ag, speed, dt)
        if not arrived then
            ag.animMode = "carry"
        else
            local tk = ag.task
            if tk ~= nil then
                ag.yawDeg = TurnDegToward(ag.yawDeg, YawDegFor(tk.seatX - ag.x, tk.seatZ - ag.z), 420.0 * dt)
            end
            ag.animMode = "place"
            ag.workT = ag.workT + dt
            if ag.workT >= workDur then
                ag.workT = 0.0
                ag.carryKind = "none"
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
        ag.carryKind = "none"
        ag.animMode = "idle"
        ag.statusText = ""
        local dwSt = dw.GetState()
        if dwSt.cleanCount > 0 and dwSt.step == "idle" then
            dw.StoreRackByStaff()
        end
        if dwSt.dirtyCount > 0 and dwSt.step == "idle" then
            ag.state = "to_sink_wash"
            ag.animMode = "walk"
            ag.statusText = "阿强·去水槽洗盘"
            StartWalk(ag, 10.65, -8.70)
            return
        end
        if kd ~= nil then
            local dirtyTask = kd.FindStaffDirtyTray()
            if dirtyTask ~= nil then
                ag.task = dirtyTask
                ag.state = "to_dirty_table"
                ag.animMode = "walk"
                ag.statusText = "阿强·去收" .. dirtyTask.label
                StartWalk(ag, dirtyTask.standPos.x, dirtyTask.standPos.z)
                return
            end
        end
        if dwSt.returnCount > 0 then
            ag.state = "to_return_bin"
            ag.animMode = "walk"
            ag.statusText = "阿强·去门口收脏盘"
            StartWalk(ag, 1.85, -3.55)
            return
        end
        local ix, iz = ag.def.idlePos.x, ag.def.idlePos.z
        if math.abs(ag.x - ix) + math.abs(ag.z - iz) > 0.25 then
            if #ag.path == 0 or ag.pathIdx > #ag.path then
                StartWalk(ag, ix, iz)
            end
            ag.animMode = "walk"
            StepWalk(ag, speed * 0.85, dt)
        else
            ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
            ag.yawDeg = TurnDegToward(ag.yawDeg, ag.def.idlePos.yaw, 280.0 * dt)
            ag.animMode = "idle"
        end

    elseif ag.state == "to_dirty_table" then
        ag.animMode = "walk"
        if StepWalk(ag, speed, dt) then
            local tk = ag.task
            local ok = (tk ~= nil and kd ~= nil) and kd.ClaimDirtyTrayForStaff(tk.id) or false
            if not ok then
                ag.task = nil
                ag.state = "idle"
                return
            end
            ag.carryKind = "dirty"
            ag.animMode = "carry"
            ag.state = "bring_dirty_to_sink"
            ag.statusText = "阿强·抱脏盘回水槽"
            StartWalk(ag, 10.65, -8.70)
        end

    elseif ag.state == "to_return_bin" then
        ag.animMode = "walk"
        if StepWalk(ag, speed, dt) then
            if not dw.TakeOneReturnPlateForStaff() then
                ag.state = "idle"
                return
            end
            ag.carryKind = "dirty"
            ag.animMode = "carry"
            ag.state = "bring_dirty_to_sink"
            ag.statusText = "阿强·抱脏盘回水槽"
            StartWalk(ag, 10.65, -8.70)
        end

    elseif ag.state == "bring_dirty_to_sink" then
        ag.animMode = "carry"
        if StepWalk(ag, speed, dt) then
            ag.carryKind = "none"
            dw.AddDirtyPlateToSink()
            ag.task = nil
            ag.state = "washing"
            ag.animMode = "wash"
            ag.workT = 0.0
            ag.workDur = workDur
            ag.statusText = "阿强·洗盘中"
        end

    elseif ag.state == "to_sink_wash" then
        ag.animMode = "walk"
        if StepWalk(ag, speed, dt) then
            local dwSt = dw.GetState()
            if dwSt.dirtyCount <= 0 or dwSt.step ~= "idle" then
                ag.state = "idle"
                return
            end
            ag.state = "washing"
            ag.animMode = "wash"
            ag.workT = 0.0
            ag.workDur = workDur
            ag.statusText = "阿强·洗盘中"
        end

    elseif ag.state == "washing" then
        ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
        -- 面向北墙双槽洗碗池（-Z = 180°）做左手托盘右手海绵画圈刷洗动画！
        ag.yawDeg = TurnDegToward(ag.yawDeg, 180.0, 360.0 * dt)
        ag.animMode = "wash"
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
        ag.carryKind = "none"
        ag.animMode = "idle"
        ag.statusText = ""
        local bbqDrink = frontBBQ.PeekStaffDrinkTask()
        if bbqDrink ~= nil then
            ag.task = { kind = "bbq_drink", ticketId = bbqDrink.ticketId, drinkKey = bbqDrink.drinkKey,
                drinkName = bbqDrink.drinkName, stationX = bbqDrink.stationX }
            ag.state = "to_drink_station"
            ag.animMode = "walk"
            ag.statusText = "小柚·调" .. bbqDrink.drinkName
            StartWalk(ag, bbqDrink.stationX, -8.38)
            return
        end
        if kd ~= nil then
            local kdDrink = kd.FindStaffDrinkTask()
            if kdDrink ~= nil then
                ag.task = { kind = "kd_drink", targetKey = kdDrink.targetKey, drinkKey = kdDrink.drinkKey,
                    drinkName = kdDrink.drinkName, stationX = kdDrink.stationX,
                    label = kdDrink.label, standPos = kdDrink.standPos,
                    seatX = kdDrink.seatX, seatZ = kdDrink.seatZ }
                ag.state = "to_drink_station"
                ag.animMode = "walk"
                ag.statusText = "小柚·打" .. kdDrink.drinkName
                StartWalk(ag, kdDrink.stationX, -8.38)
                return
            end
        end
        local ix, iz = ag.def.idlePos.x, ag.def.idlePos.z
        if math.abs(ag.x - ix) + math.abs(ag.z - iz) > 0.25 then
            if #ag.path == 0 or ag.pathIdx > #ag.path then
                StartWalk(ag, ix, iz)
            end
            ag.animMode = "walk"
            StepWalk(ag, speed * 0.85, dt)
        else
            ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
            ag.yawDeg = TurnDegToward(ag.yawDeg, ag.def.idlePos.yaw, 280.0 * dt)
            ag.animMode = "idle"
        end

    elseif ag.state == "to_drink_station" then
        ag.animMode = "walk"
        if StepWalk(ag, speed, dt) then
            ag.state = "pouring"
            ag.animMode = "shake"
            ag.workT = 0.0
            ag.workDur = workDur
        end

    elseif ag.state == "pouring" then
        ag.walkAmt = math.max(0.0, ag.walkAmt - dt * 10.0)
        -- 面向吧台酒水台与大厅（+Z = 0°），双手举不锈钢雪克杯花式摇酒！
        ag.yawDeg = TurnDegToward(ag.yawDeg, 0.0, 360.0 * dt)
        ag.animMode = "shake"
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
                if kd ~= nil then
                    kd.SetStaffDelivering(tk.targetKey, "drink", true)
                end
                ag.carryKind = "drink"
                ag.animMode = "carry"
                ag.state = "deliver_kd_drink"
                ag.workT = 0.0
                ag.statusText = "小柚·端酒→" .. tk.label
                StartWalk(ag, tk.standPos.x, tk.standPos.z)
            end
        end

    elseif ag.state == "deliver_kd_drink" then
        local arrived = StepWalk(ag, speed, dt)
        if not arrived then
            ag.animMode = "carry"
        else
            local tk = ag.task
            if tk ~= nil then
                ag.yawDeg = TurnDegToward(ag.yawDeg, YawDegFor(tk.seatX - ag.x, tk.seatZ - ag.z), 420.0 * dt)
            end
            ag.animMode = "place"
            ag.workT = ag.workT + dt
            if ag.workT >= 0.45 then
                ag.workT = 0.0
                ag.carryKind = "none"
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
    StaffState.Init()
    agents_ = {}
    for _, d in ipairs(StaffState.DEFS) do
        local rig = StaffModels.Create(root_, d.id)
        rig.root:SetDeepEnabled(false)
        agents_[d.id] = {
            id = d.id,
            def = d,
            rig = rig,
            x = d.idlePos.x,
            z = d.idlePos.z,
            yawDeg = d.idlePos.yaw,
            walkPhase = 0.0,
            walkAmt = 0.0,
            path = {},
            pathIdx = 1,
            state = "idle",
            animMode = "idle",
            workT = 0.0,
            workDur = 1.0,
            statusText = "",
            task = nil,
            carryKind = "none",
        }
    end
    built_ = true
    print("[StaffManager] 全新 3D 关节骨骼员工已就绪：传菜员「小满」 / 洗碗工「阿强」 / 调酒师「小柚」")
end

--- 返回所有在岗员工头顶状态浮标（洗盘/摇酒时显示圆形进度环，走动传餐时显示工牌气泡）
---@return table[]
function StaffManager.GetMarkers()
    local list = {}
    for _, d in ipairs(StaffState.DEFS) do
        local ag = agents_[d.id]
        if ag ~= nil and StaffState.IsWorking(d.id) and ag.rig ~= nil then
            local h = (ag.rig.height or 1.66) + 0.24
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

--- 供演示/验收测试强制预览指定员工的动作姿态（如 carry / wash / shake）
---@param id "runner"|"busser"|"bartender"
---@param x number
---@param z number
---@param yawDeg number
---@param mode "idle"|"walk"|"carry"|"place"|"wash"|"shake"
---@param carryKind "none"|"food"|"dirty"|"drink"
function StaffManager.DebugPreviewPose(id, x, z, yawDeg, mode, carryKind)
    local ag = agents_[id]
    if ag == nil or ag.rig == nil then return end
    ag.x, ag.z, ag.yawDeg = x, z, yawDeg
    ag.animMode = mode
    ag.carryKind = carryKind
    ag.walkAmt = (mode == "carry" or mode == "walk") and 0.9 or 0.0
    StaffModels.UpdatePose(ag.rig, {
        visible = true,
        x = ag.x, y = FLOOR_Y, z = ag.z, yawDeg = ag.yawDeg,
        walkPhase = 0.8, walkAmt = ag.walkAmt,
        mode = mode, carryKind = carryKind,
        clock = scanTimer_, dt = 0.05,
    })
end

---@param dt number
function StaffManager.Update(dt)
    if not built_ then
        return
    end
    scanTimer_ = scanTimer_ + dt
    for _, d in ipairs(StaffState.DEFS) do
        local ag = agents_[d.id]
        if ag ~= nil and ag.rig ~= nil then
            local working = StaffState.IsWorking(d.id)
            if working then
                if d.id == "runner" then
                    UpdateRunner(ag, dt)
                elseif d.id == "busser" then
                    UpdateBusser(ag, dt)
                elseif d.id == "bartender" then
                    UpdateBartender(ag, dt)
                end
            else
                -- 下岗/休息时安全归还手上正在端送的烧烤盘、热菜盘或脏盘，严守全店 6 盘守恒与零卡单！
                if hooks_ ~= nil then
                    local kd = hooks_.getDelivery()
                    if ag.carryKind == "dirty" then
                        hooks_.dishwash.AddDirtyPlateToSink()
                    elseif ag.task ~= nil then
                        if ag.task.kind == "bbq" and ag.task.claimed then
                            hooks_.frontBBQ.ReleaseStaffTray(ag.task.ticketId)
                        elseif ag.task.kind == "kitchen" then
                            if kd ~= nil then
                                kd.SetStaffDelivering(ag.task.targetKey, "dish", false)
                                if ag.task.dishInfo ~= nil then
                                    kd.ReturnStaffDishToIsland(ag.task.spotIdx, ag.task.spotPos, ag.task.dishInfo)
                                end
                            end
                        elseif ag.task.kind == "kd_drink" and kd ~= nil then
                            kd.SetStaffDelivering(ag.task.targetKey, "drink", false)
                        end
                    end
                end
                ag.carryKind = "none"
                ag.animMode = "idle"
                ag.task = nil
                ag.state = "idle"
                ag.statusText = ""
                ag.workT = 0.0
            end
            StaffModels.UpdatePose(ag.rig, {
                visible = working,
                x = ag.x,
                y = FLOOR_Y,
                z = ag.z,
                yawDeg = ag.yawDeg,
                walkPhase = ag.walkPhase,
                walkAmt = ag.walkAmt,
                mode = ag.animMode,
                carryKind = ag.carryKind,
                clock = scanTimer_,
                dt = dt,
            })
        end
    end
end

return StaffManager
