-- 快餐盘：装剁好的猪脚，端到前台餐槽并套入槽口
local U = require("Game.Util")

local Tray = {}

-- 盘身外廓：略小于 0.55 x 0.62 的槽口，能顺着槽壁落进去
local TRAY_W = 0.52
local TRAY_L = 0.59
local WALL_T = 0.018
local FLOOR_H = 0.008
local WALL_H = 0.052
-- 盘沿外廓：大过槽口，落在台面上
local LIP_W = 0.60
local LIP_L = 0.67
local LIP_H = 0.014
-- 台面高度：盘沿底面压在这里
local COUNTER_TOP_Y = 1.11

-- 端在手里的姿态（相机局部坐标）：盘面向怀里倾，正好看到盘里的猪脚
local HAND_POS = Vector3(0.0, -0.23, 0.88)
local HAND_TILT = Quaternion(-16, Vector3.RIGHT)
local PLACE_TIME = 0.45

local STATE_NONE = 0
local STATE_BOARD = 1
local STATE_GRABBING = 2
local STATE_CARRIED = 3
local STATE_PLACING = 4
local STATE_PLACED = 5

local state_ = STATE_NONE
---@type Node|nil
local tray_
---@type Node|nil
local root_
---@type GameMaterials|nil
local mats_
---@type { x: number, z: number }[]
local slots_ = {}
---@type table<integer, boolean>
local occupied_ = {}
local generation_ = 0
local animT_ = 0.0
---@type Vector3
local startPos_ = Vector3(0, 0, 0)
---@type Quaternion
local startRot_ = Quaternion()
local placingIndex_ = 0

--- 盘底 + 四壁 + 盘沿
---@param node Node
---@param mats GameMaterials
local function BuildTray(node, mats)
    local mat = mats.accentYellow
    U.Box(node, "TrayFloor", Vector3(TRAY_W, FLOOR_H, TRAY_L), mat,
        Vector3(0, FLOOR_H * 0.5, 0))

    local wx = TRAY_W * 0.5 - WALL_T * 0.5
    local wz = TRAY_L * 0.5 - WALL_T * 0.5
    local wallY = FLOOR_H + WALL_H * 0.5
    U.Box(node, "TrayWallL", Vector3(WALL_T, WALL_H, TRAY_L), mat, Vector3(-wx, wallY, 0))
    U.Box(node, "TrayWallR", Vector3(WALL_T, WALL_H, TRAY_L), mat, Vector3(wx, wallY, 0))
    U.Box(node, "TrayWallF", Vector3(TRAY_W - 2 * WALL_T, WALL_H, WALL_T), mat,
        Vector3(0, wallY, wz))
    U.Box(node, "TrayWallB", Vector3(TRAY_W - 2 * WALL_T, WALL_H, WALL_T), mat,
        Vector3(0, wallY, -wz))

    local openW = TRAY_W - 2 * WALL_T
    local openL = TRAY_L - 2 * WALL_T
    local lipX = (LIP_W - openW) * 0.5
    local lipZ = (LIP_L - openL) * 0.5
    local lipY = FLOOR_H + WALL_H + LIP_H * 0.5
    U.Box(node, "TrayLipF", Vector3(LIP_W, LIP_H, lipZ), mat,
        Vector3(0, lipY, (openL + lipZ) * 0.5))
    U.Box(node, "TrayLipB", Vector3(LIP_W, LIP_H, lipZ), mat,
        Vector3(0, lipY, -(openL + lipZ) * 0.5))
    U.Box(node, "TrayLipL", Vector3(lipX, LIP_H, openL), mat,
        Vector3(-(openW + lipX) * 0.5, lipY, 0))
    U.Box(node, "TrayLipR", Vector3(lipX, LIP_H, openL), mat,
        Vector3((openW + lipX) * 0.5, lipY, 0))
end

--- 盘子放进餐槽后的节点高度（盘沿压在台面上）
---@return number
local function SlotRestY()
    return COUNTER_TOP_Y - (FLOOR_H + WALL_H)
end

--- 初始化：root 为盘子挂载节点（位于原点），slots 为餐槽的 x/z 坐标
---@param root Node
---@param mats GameMaterials
---@param slots { x: number, z: number }[]
function Tray.Init(root, mats, slots)
    root_ = root
    mats_ = mats
    slots_ = slots
    occupied_ = {}
    state_ = STATE_NONE
    tray_ = nil
end

--- 在菜板上准备一只盘子；已有盘子在菜板上时复用
---@param pos Vector3
---@return Node|nil
function Tray.BeginOnBoard(pos)
    if state_ == STATE_BOARD and tray_ ~= nil then
        return tray_
    end
    if root_ == nil or mats_ == nil then
        return nil
    end
    if state_ == STATE_GRABBING or state_ == STATE_CARRIED or state_ == STATE_PLACING then
        return nil
    end
    local node = root_:CreateChild("FastFoodTray")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")
    BuildTray(node, mats_)
    node.position = pos
    node.rotation = Quaternion()
    tray_ = node
    state_ = STATE_BOARD
    generation_ = generation_ + 1
    return node
end

--- 盘子里已经装了几节猪脚
---@return integer
function Tray.PieceCount()
    if tray_ == nil then
        return 0
    end
    local count = 0
    for i = 0, tray_.numChildren - 1 do
        local child = tray_:GetChild(i)
        if child.name:sub(1, 12) == "ChoppedPiece" then
            count = count + 1
        end
    end
    return count
end

--- 端起菜板上的盘子
---@return boolean
function Tray.Grab()
    if state_ ~= STATE_BOARD or tray_ == nil then
        return false
    end
    state_ = STATE_GRABBING
    return true
end

--- 找一个够得着的空槽位
---@param pos Vector3
---@return integer|nil
function Tray.FindSlotNear(pos)
    if state_ ~= STATE_CARRIED then
        return nil
    end
    ---@type integer|nil
    local bestIndex
    local bestDist = 1.75
    for i, slot in ipairs(slots_) do
        if not occupied_[i] then
            local dx = pos.x - slot.x
            local dz = pos.z - slot.z
            local dist = math.sqrt(dx * dx + dz * dz)
            if dist < bestDist then
                bestDist = dist
                bestIndex = i
            end
        end
    end
    return bestIndex
end

--- 把端着的盘子放进指定槽位
---@param index integer
---@return boolean
function Tray.Place(index)
    if state_ ~= STATE_CARRIED or tray_ == nil then
        return false
    end
    if slots_[index] == nil or occupied_[index] then
        return false
    end
    placingIndex_ = index
    animT_ = 0.0
    startPos_ = tray_.position
    startRot_ = tray_.rotation
    state_ = STATE_PLACING
    return true
end

--- 每帧更新：端盘跟随相机 / 落槽动画
---@param dt number
---@param cameraNode Node
function Tray.Update(dt, cameraNode)
    if tray_ == nil then
        return
    end
    if state_ == STATE_GRABBING or state_ == STATE_CARRIED then
        local targetPos = cameraNode.position + cameraNode.rotation * HAND_POS
        local targetRot = cameraNode.rotation * HAND_TILT
        if state_ == STATE_CARRIED then
            tray_.position = targetPos
            tray_.rotation = targetRot
        else
            local k = 1.0 - math.exp(-dt * 12.0)
            local pos = tray_.position:Lerp(targetPos, k)
            tray_.position = pos
            tray_.rotation = tray_.rotation:Slerp(targetRot, k)
            if (pos - targetPos):Length() < 0.02 then
                tray_.position = targetPos
                tray_.rotation = targetRot
                state_ = STATE_CARRIED
            end
        end
    elseif state_ == STATE_PLACING then
        animT_ = animT_ + dt
        local k = math.min(animT_ / PLACE_TIME, 1.0)
        local e = k * k * (3.0 - 2.0 * k)
        local slot = slots_[placingIndex_]
        local target = Vector3(slot.x, SlotRestY(), slot.z)
        tray_.position = startPos_:Lerp(target, e)
        tray_.rotation = startRot_:Slerp(Quaternion(), e)
        if k >= 1.0 then
            tray_.position = target
            tray_.rotation = Quaternion()
            occupied_[placingIndex_] = true
            state_ = STATE_PLACED
        end
    end
end

---@return boolean
function Tray.IsOnBoard()
    return state_ == STATE_BOARD
end

---@return boolean
function Tray.IsCarried()
    return state_ == STATE_GRABBING or state_ == STATE_CARRIED
end

---@return boolean
function Tray.IsPlacing()
    return state_ == STATE_PLACING
end

---@return boolean
function Tray.IsPlaced()
    return state_ == STATE_PLACED
end

--- 端盘 / 落槽途中，不能再去勾猪脚
---@return boolean
function Tray.IsBusy()
    return state_ == STATE_GRABBING or state_ == STATE_CARRIED or state_ == STATE_PLACING
end

--- 当前盘子批次号，用来判断"新一盘"
---@return integer
function Tray.Generation()
    return generation_
end

return Tray
