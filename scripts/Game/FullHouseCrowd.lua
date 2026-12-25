-- Game/FullHouseCrowd.lua
-- 全店满座高朋测试模块：
--   · 将全店所有楼层与店门前外摆区的每一个真实座位全部坐满 3D 顾客（共享 7 款坐姿材质 + 漫画描边）：
--       - 1F 主厅：5 张吧台高脚凳 + 4 张实木圆桌 × 4 把木椅 = 21 位；
--       - 门前外摆区：左右两把八角大伞下 2 张圆桌 × 4 把木椅 = 8 位；
--       - 2F~4F 已建楼层（随装修/叠楼自动同步）：观景卡座 12 位/层 + 高空威士忌吧台 4 位/层 + 观景露台 4 位/层；
--   · 每位顾客带轻微呼吸与交谈微倾动画，生动热闹不僵硬；
--   · 营业接单时自动礼貌避让 1F 被动态订单顾客占用的单把椅子，杜绝穿模重影。
local FrontBBQProps = require("Game.FrontBBQProps")
local RenovationState = require("Game.RenovationState")
local BuildingManager = require("Game.BuildingManager")

local FullHouseCrowd = {}

---@class SeatedPatron
---@field node Node
---@field x number
---@field z number
---@field baseY number
---@field yawDeg number
---@field phase number
---@field speed number
---@field floor integer    0 = 外摆区，1 = 1F，2..4 = 楼上
---@field visible boolean

local FLOOR_1_Y = BuildingManager.FLOOR_1_Y
local FLOOR_2_Y = BuildingManager.FLOOR_2_Y
local STORY_H   = BuildingManager.STORY_H
local PATIO_GY  = -0.02

---@type Scene|nil
local scene_
---@type Node|nil
local root_
---@type SeatedPatron[]
local patrons_ = {}
local enabled_ = true
local clock_ = 0.0

--- 朝向向量 (dx, dz) → FrontBBQProps 顾客朝向弧度（模型默认朝 +X）
---@param dx number
---@param dz number
---@return number
local function FaceYaw(dx, dz)
    return FrontBBQProps.FaceDir(dx, dz)
end

---@class SeatSpec
---@field x number
---@field z number
---@field yaw number
---@field seatTop number
---@field floor integer

--- 汇总全店当前已建成并摆放的所有真实物理座位
---@return SeatSpec[] seats
---@return integer nFloor1
---@return integer nPatio
---@return integer nUpper
local function CollectAllSeats()
    local seats = {} ---@type SeatSpec[]
    local nFloor1, nPatio, nUpper = 0, 0, 0

    -- ===== 1. 1F 室内主厅：5 张吧台高脚凳 + 4 张圆桌 × 4 把椅子（全部 21 座）=====
    local stoolTop = FLOOR_1_Y + 0.7675
    for _, sx in ipairs({ -2.50, -1.50, -0.50, 0.50, 1.50 }) do
        seats[#seats + 1] = {
            x = sx, z = -5.82,
            yaw = FaceYaw(0.0, -1.0),
            seatTop = stoolTop, floor = 1,
        }
        nFloor1 = nFloor1 + 1
    end

    local chairTop1F = FLOOR_1_Y + 0.4875
    local d1 = 1.12
    for _, tz in ipairs({ -3.60, -0.20 }) do
        for _, tx in ipairs({ -3.55, 3.55 }) do
            local around = {
                { tx - d1, tz,  1.0,  0.0 },
                { tx + d1, tz, -1.0,  0.0 },
                { tx, tz - d1,  0.0,  1.0 },
                { tx, tz + d1,  0.0, -1.0 },
            }
            for _, c in ipairs(around) do
                seats[#seats + 1] = {
                    x = c[1], z = c[2],
                    yaw = FaceYaw(c[3], c[4]),
                    seatTop = chairTop1F, floor = 1,
                }
                nFloor1 = nFloor1 + 1
            end
        end
    end

    -- ===== 2. 门前外摆区双大伞：2 张圆桌 × 4 把木椅（全部 8 座）=====
    local patioChairTop = PATIO_GY + 0.4725
    local patioTables = {
        { x = -3.20, z = 5.95 },
        { x =  3.25, z = 6.05 },
    }
    for _, pt in ipairs(patioTables) do
        for i = 0, 3 do
            local a = i * (math.pi * 0.5) + (math.pi * 0.25)
            local cx = pt.x + math.cos(a) * 0.82
            local cz = pt.z + math.sin(a) * 0.82
            seats[#seats + 1] = {
                x = cx, z = cz,
                yaw = FaceYaw(-math.cos(a), -math.sin(a)),
                seatTop = patioChairTop, floor = 0,
            }
            nPatio = nPatio + 1
        end
    end

    -- ===== 3. 2F ~ 4F 已建楼层所有已安装家具的座椅 =====
    local builtFloors = RenovationState.GetBuiltFloors()
    for f = 2, builtFloors do
        local fy = FLOOR_2_Y + (f - 2) * STORY_H

        -- 3a. 观景卡座餐桌组（4 桌 × 3 把软包椅 = 12 座/层）
        if RenovationState.HasFurniture(f, "booths") then
            local boothSeatTop = fy + 0.520
            local boothPos = {
                { x = -3.40, z = -1.70 },
                { x =  3.40, z = -1.70 },
                { x = -3.40, z =  1.05 },
                { x =  3.40, z =  1.05 },
            }
            local d = 1.04
            for _, p in ipairs(boothPos) do
                local innerDir = (p.x > 0) and 1.0 or -1.0
                local chairs = {
                    { p.x - innerDir * d, p.z, innerDir, 0.0 },
                    { p.x, p.z - d, 0.0,  1.0 },
                    { p.x, p.z + d, 0.0, -1.0 },
                }
                for _, c in ipairs(chairs) do
                    seats[#seats + 1] = {
                        x = c[1], z = c[2],
                        yaw = FaceYaw(c[3], c[4]),
                        seatTop = boothSeatTop, floor = f,
                    }
                    nUpper = nUpper + 1
                end
            end
        end

        -- 3b. 高空威士忌吧台（4 把高脚吧凳 = 4 座/层）
        if RenovationState.HasFurniture(f, "lounge_bar") then
            local barStoolTop = fy + 0.7575
            local stoolZ = -7.25 + 0.96
            for _, sx in ipairs({ -1.95, -0.65, 0.65, 1.95 }) do
                seats[#seats + 1] = {
                    x = sx, z = stoolZ,
                    yaw = FaceYaw(0.0, -1.0),
                    seatTop = barStoolTop, floor = f,
                }
                nUpper = nUpper + 1
            end
        end

        -- 3c. 雨夜观景阳台（左右 2 张高脚桌 × 2 把吧椅 = 4 座/层）
        if RenovationState.HasFurniture(f, "balcony") then
            local balSeatTop = fy + 0.690
            for _, side in ipairs({ -1, 1 }) do
                local tx = side * 3.35
                local tz = 4.48
                seats[#seats + 1] = {
                    x = tx - 0.68, z = tz,
                    yaw = FaceYaw(1.0, 0.0),
                    seatTop = balSeatTop, floor = f,
                }
                seats[#seats + 1] = {
                    x = tx + 0.68, z = tz,
                    yaw = FaceYaw(-1.0, 0.0),
                    seatTop = balSeatTop, floor = f,
                }
                nUpper = nUpper + 2
            end
        end
    end

    return seats, nFloor1, nPatio, nUpper
end

--- 重建全店满座顾客（启动与每次装修/叠楼后自动同步）
---@param scene? Scene
function FullHouseCrowd.Rebuild(scene)
    if scene ~= nil then
        scene_ = scene
    end
    if scene_ == nil then
        return
    end
    if root_ ~= nil then
        root_:Remove()
        root_ = nil
    end
    patrons_ = {}
    if not enabled_ then
        return
    end

    root_ = scene_:CreateChild("FullHouseCrowdRoot")
    local seats, nFloor1, nPatio, nUpper = CollectAllSeats()
    local varCount = FrontBBQProps.CUSTOMER_VARIANT_COUNT or 7

    -- 错峰挑选 7 款不同角色模型 + 3 种自然无撕裂整体坐姿（前倾热聊 0.9 / 端坐 0.0 / 放松后靠 -0.3）+ 侧身交谈微转角
    local pickOrder = { 1, 5, 2, 6, 3, 7, 4 }
    local posePattern = { 0.9, -0.3, 0.0, 0.9, 0.0, -0.3, 0.9, 0.0, -0.3, 0.9 }
    local chatYawOffsets = { -11, 8, 12, -9, 5, -13, 10 }
    for idx, s in ipairs(seats) do
        local variant = pickOrder[((idx - 1) % #pickOrder) + 1] or (((idx - 1) % varCount) + 1)
        local leanTable = posePattern[((idx - 1) % #posePattern) + 1] or 0.0
        local chatDeg = chatYawOffsets[((idx - 1) % #chatYawOffsets) + 1] or 0
        local yawRad = s.yaw + math.rad(chatDeg)
        local fx = math.cos(s.yaw)
        local fz = -math.sin(s.yaw)
        local nudge = math.max(0.0, leanTable) * 0.025
        local px = s.x + fx * nudge
        local pz = s.z + fz * nudge
        local node, baseY = FrontBBQProps.AttachSeatedCustomer(
            root_, string.format("FullPatron_%d", idx),
            variant, px, pz, yawRad, s.seatTop, leanTable
        )
        if node ~= nil then
            patrons_[#patrons_ + 1] = {
                node = node,
                x = px,
                z = pz,
                baseY = baseY,
                yawDeg = math.deg(yawRad),
                phase = idx * 1.17,
                speed = 1.45 + (idx % 5) * 0.22,
                floor = s.floor,
                visible = true,
            }
        end
    end

    print(string.format("[FullHouseCrowd] 全店座位已全部坐满：共 %d 位顾客（1F 主厅 %d 位 / 门前外摆 %d 位 / 2F~4F 楼上 %d 位）",
        #patrons_, nFloor1, nPatio, nUpper))
end

---@param enabled boolean
function FullHouseCrowd.SetEnabled(enabled)
    enabled_ = enabled and true or false
    FullHouseCrowd.Rebuild()
end

---@return boolean
function FullHouseCrowd.IsEnabled()
    return enabled_
end

---@return integer
function FullHouseCrowd.GetCount()
    return #patrons_
end

--- 每帧驱动顾客呼吸聊天气氛，并礼貌避让 1F 被实时订单顾客占用的单把座椅
---@param dt number
---@param occupied1F? { x: number, z: number }[]
function FullHouseCrowd.Update(dt, occupied1F)
    if not enabled_ or #patrons_ == 0 then
        return
    end
    clock_ = clock_ + dt
    local occ = occupied1F
    local hasOcc = occ ~= nil and #occ > 0
    for i = 1, #patrons_ do
        local p = patrons_[i]
        local blocked = false
        if hasOcc and occ ~= nil and p.floor == 1 then
            for j = 1, #occ do
                local o = occ[j]
                local dx = p.x - o.x
                local dz = p.z - o.z
                if dx * dx + dz * dz < 0.30 then
                    blocked = true
                    break
                end
            end
        end
        local wantVis = not blocked
        if p.visible ~= wantVis then
            p.visible = wantVis
            p.node:SetDeepEnabled(wantVis)
        end
        if wantVis then
            local t = clock_ * p.speed + p.phase
            local bob = math.sin(t * 1.6) * 0.006
            local swayYaw = math.sin(t * 0.55) * 4.5
            local lean = math.sin(t * 0.85) * 1.8
            p.node.position = Vector3(p.x, p.baseY + bob, p.z)
            p.node.rotation = Quaternion(p.yawDeg + swayYaw, Vector3.UP) * Quaternion(lean, Vector3.FORWARD)
        end
    end
end

return FullHouseCrowd
