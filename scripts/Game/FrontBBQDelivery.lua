-- Game/FrontBBQDelivery.lua
-- 前台烧烤「前台直递 + 下面圆桌亲手端送」配送逻辑与未来「员工传餐系统」标准接口：
--   1. 顾客坐前台吧台（seatIsTable == false）：玩家在吧台内靠近顾客即可直接按 E【递给顾客】上台开吃；
--   2. 顾客坐下面大厅圆桌（seatIsTable == true）：玩家端起 3D 烧烤餐盘走出吧台，亲自送到该圆桌前按 E【端给顾客】；
--   3. 预留员工传餐钩子（RegisterStaffHook / ListPendingStaffOrders）：后续上线员工系统后，传菜员可直接认领
--      已齐单的下方圆桌烤串餐盘并调用 FrontBBQ.DeliverTicketByStaff(ticketId) 自动传餐，无需重构烧烤主模块。
local FrontBBQDelivery = {}

local FLOOR_Y = 0.57
local BAR_TOP = 1.575
local BAR_Z = -6.92
local TABLE_TOP_Y = FLOOR_Y + 0.784

FrontBBQDelivery.TABLE_DELIVER_TIP = 3      -- 亲手端下吧台送到圆桌的服务小费
FrontBBQDelivery.BAR_HANDOFF_DIST = 2.25    -- 前台吧台直接递给顾客的舒适半径
FrontBBQDelivery.TABLE_DELIVER_DIST = 2.45  -- 走到下方圆桌前递餐的舒适半径

---@type (fun(order: { ticketId: integer, lane: integer, seatIdx: integer|nil, seatLabel: string, seatX: number, seatZ: number }))|nil
local staffReadyHook_ = nil
local bobTime_ = 0.0
local lastBobX_ = 0.0
local lastBobZ_ = 0.0

---@param ax number
---@param az number
---@param bx number
---@param bz number
---@return number
local function Dist2D(ax, az, bx, bz)
    local dx, dz = ax - bx, az - bz
    return math.sqrt(dx * dx + dz * dz)
end

---@param px number
---@param pz number
---@return boolean
function FrontBBQDelivery.IsBehindBar(px, pz)
    return px > -4.85 and px < 5.9 and pz < -7.78 and pz > -9.45
end

--- 返回座位的清晰中文位置名（区分「前台吧台」与下方 4 张「东/西 · 前/后圆桌」）
---@param isTable boolean
---@param x number
---@param z number
---@param seatIdx? integer
---@return string fullLabel
---@return string shortTag
function FrontBBQDelivery.SeatLabels(isTable, x, z, seatIdx)
    if not isTable then
        if seatIdx ~= nil and seatIdx > 0 then
            return string.format("前台 %d 号位", seatIdx), "前台座"
        end
        return "前台吧台", "前台座"
    end
    local side = (x > 0) and "东" or "西"
    local row = (z < -1.9) and "前" or "后"
    return string.format("%s%s圆桌", side, row), string.format("%s%s桌", side, row)
end

--- 计算圆桌中心坐标（供判断玩家站在桌子另一侧时也能顺手端过去）
---@param x number
---@param z number
---@return number tx
---@return number tz
function FrontBBQDelivery.TableCenterOf(x, z)
    local tx = (x > 0) and 3.55 or -3.55
    local tz = (z < -1.9) and -3.60 or -0.20
    return tx, tz
end

--- 第一人称端举烧烤餐盘时的自然姿态（位于相机正前方 +Z，带真实步态轻晃，绝不躲在相机背后！）
---@param trayNode Node|nil
---@param camNode Node|nil
---@param px number
---@param pz number
---@param dt number
function FrontBBQDelivery.UpdateHandPose(trayNode, camNode, px, pz, dt)
    if trayNode == nil or camNode == nil then
        return
    end
    if trayNode.parent ~= camNode then
        trayNode:SetParent(camNode)
    end
    local speed = Dist2D(px, pz, lastBobX_, lastBobZ_)
    lastBobX_, lastBobZ_ = px, pz
    local walking = speed > 0.002
    bobTime_ = bobTime_ + dt * (walking and 8.5 or 2.2)
    local ampY = walking and 0.011 or 0.0035
    local ampX = walking and 0.009 or 0.0025
    trayNode.position = Vector3(
        0.09 + math.sin(bobTime_ * 0.5) * ampX,
        -0.22 + math.abs(math.sin(bobTime_)) * ampY,
        0.58)
    trayNode.rotation = Quaternion(-16.0 + math.sin(bobTime_) * (walking and 1.8 or 0.4), Vector3.RIGHT)
        * Quaternion(8.0 + math.cos(bobTime_ * 0.5) * (walking and 2.0 or 0.4), Vector3.UP)
    trayNode.scale = Vector3(0.76, 0.76, 0.76)
end

--- 评估玩家手里正端着烧烤餐盘时的当前交互目标：
---   · 坐前台吧台：走近顾客对面（吧台内/外皆可）即可直接【递给顾客】；
---   · 坐下面大厅圆桌：走出吧台靠近顾客所在圆桌即可【端给顾客】；
---   · 位于装盘位旁：允许暂时【放回餐盘】腾手去翻炉上的串！
---@param px number
---@param pz number
---@param t table BBQTicket
---@param passX number
---@param passY number
---@param passZ number
---@return BBQTarget target
function FrontBBQDelivery.EvaluateCarryTarget(px, pz, t, passX, passY, passZ)
    local behind = FrontBBQDelivery.IsBehindBar(px, pz)
    local fullLbl, shortTag = FrontBBQDelivery.SeatLabels(t.seatIsTable, t.seatX, t.seatZ, t.seat)

    if not t.seatIsTable then
        -- 坐前台吧台的顾客：玩家在吧台内靠近顾客正对面（或吧台外贴近顾客）都能直接递餐！
        local dSeat = Dist2D(px, pz, t.seatX, t.seatZ)
        local dCur = Dist2D(px, pz, t.cx, t.cz)
        local alignedBehind = behind and (math.abs(px - t.seatX) <= 1.38)
        if alignedBehind or dSeat <= FrontBBQDelivery.BAR_HANDOFF_DIST or dCur <= FrontBBQDelivery.BAR_HANDOFF_DIST then
            return {
                kind = "deliver",
                index = t.id,
                action = "deliverDirect",
                label = "递给顾客",
                enabled = true,
                warning = false,
                ticket = t,
                x = t.seatX,
                y = BAR_TOP + 0.015,
                z = BAR_Z,
                w = 0.44,
                d = 0.44,
            }
        end
        -- 还在装盘位附近且离前排吧台客稍远时，允许先放回装盘位或往前走两步递给顾客
        if behind and math.abs(px - passX) <= 0.65 and pz >= -9.45 and pz <= -7.78 then
            return {
                kind = "pass",
                index = t.lane,
                action = "putBackTray",
                label = "放回餐盘",
                enabled = true,
                warning = false,
                ticket = t,
                x = passX,
                y = passY,
                z = passZ,
                w = 0.34,
                d = 0.48,
            }
        end
        return {
            kind = "deliver",
            index = t.id,
            action = nil,
            label = "走向前台递餐",
            enabled = false,
            warning = false,
            ticket = t,
            x = t.seatX,
            y = BAR_TOP + 0.015,
            z = BAR_Z,
            w = 0.44,
            d = 0.44,
        }
    else
        -- 坐下面大厅圆桌的顾客：必须走出吧台端过去放到顾客桌前！
        local tx, tz = FrontBBQDelivery.TableCenterOf(t.seatX, t.seatZ)
        local dSeat = Dist2D(px, pz, t.seatX, t.seatZ)
        local dTable = Dist2D(px, pz, tx, tz)
        local dCur = Dist2D(px, pz, t.cx, t.cz)
        if (not behind) and (math.min(dSeat, dTable, dCur) <= FrontBBQDelivery.TABLE_DELIVER_DIST) then
            return {
                kind = "deliver",
                index = t.id,
                action = "deliverTable",
                label = "端给顾客",
                enabled = true,
                warning = false,
                ticket = t,
                x = t.seatX,
                y = TABLE_TOP_Y + 0.01,
                z = t.seatZ,
                w = 0.48,
                d = 0.48,
            }
        end
        -- 还在吧台内装盘位旁时允许暂时放回装盘位
        if behind and math.abs(px - passX) <= 0.65 then
            return {
                kind = "pass",
                index = t.lane,
                action = "putBackTray",
                label = "放回餐盘",
                enabled = true,
                warning = false,
                ticket = t,
                x = passX,
                y = passY,
                z = passZ,
                w = 0.34,
                d = 0.48,
            }
        end
        return {
            kind = "deliver",
            index = t.id,
            action = nil,
            label = "端去" .. shortTag,
            enabled = false,
            warning = false,
            ticket = t,
            x = t.seatX,
            y = TABLE_TOP_Y + 0.01,
            z = t.seatZ,
            w = 0.48,
            d = 0.48,
            hint = "请走出吧台端到 " .. fullLbl .. " 给顾客",
        }
    end
end

-- ===== 「员工传餐系统」标准接口（有传菜员在岗时，前台吧台座 + 下方圆桌烧烤全由员工出餐！）=====

--- 注册传菜员系统回调：当烧烤餐盘在装盘位齐单就绪时自动通知员工认领传餐
---@param fn (fun(order: { ticketId: integer, lane: integer, seatIdx: integer|nil, seatIsTable: boolean, seatLabel: string, seatX: number, seatZ: number, trayLoc: string, trayBay: integer|nil }))|nil
function FrontBBQDelivery.RegisterStaffHook(fn)
    staffReadyHook_ = fn
end

--- 通知已注册的员工系统有新的烧烤订单待出餐（前台吧台座 + 下方圆桌全支持）
---@param t table BBQTicket
function FrontBBQDelivery.NotifyOrderReady(t)
    if staffReadyHook_ == nil or t == nil then
        return
    end
    local fullLbl = FrontBBQDelivery.SeatLabels(t.seatIsTable, t.seatX, t.seatZ, t.seat)
    staffReadyHook_({
        ticketId = t.id,
        lane = t.lane,
        seatIdx = t.seat,
        seatIsTable = t.seatIsTable == true,
        seatLabel = fullLbl,
        seatX = t.seatX,
        seatZ = t.seatZ,
        trayLoc = t.trayLoc,
        trayBay = t.trayBay,
    })
end

--- 查询当前所有已齐单、停在装盘位或自取窗等待员工出餐的烧烤订单（前台吧台 + 下方圆桌全接管）
---@param laneTickets table<integer, any>
---@return { ticketId: integer, lane: integer, seatIdx: integer|nil, seatIsTable: boolean, seatLabel: string, seatX: number, seatZ: number, trayLoc: string, trayBay: integer|nil }[]
function FrontBBQDelivery.ListPendingStaffOrders(laneTickets)
    local out = {}
    for l = 1, 3 do
        local t = laneTickets[l]
        if t ~= nil and t.complete and (t.trayLoc == "pass" or (t.trayLoc == "bay" and not t.called)) then
            local fullLbl = FrontBBQDelivery.SeatLabels(t.seatIsTable, t.seatX, t.seatZ, t.seat)
            out[#out + 1] = {
                ticketId = t.id,
                lane = l,
                seatIdx = t.seat,
                seatIsTable = t.seatIsTable == true,
                seatLabel = fullLbl,
                seatX = t.seatX,
                seatZ = t.seatZ,
                trayLoc = t.trayLoc,
                trayBay = t.trayBay,
            }
        end
    end
    return out
end

return FrontBBQDelivery
