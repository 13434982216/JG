-- 漫游碰撞：XZ 平面轴对齐矩形阻挡 + 分轴扫掠（低帧率下也不会穿墙）
local Collision = {}

Collision.PLAYER_RADIUS = 0.28

---@class CollisionBlocker
---@field minX number
---@field maxX number
---@field minZ number
---@field maxZ number

--- 步行阻挡体，按建筑与厨房的实际尺寸整理
---@type CollisionBlocker[]
Collision.BLOCKERS = {
    -- 西墙
    { minX = -12.30, maxX = -11.95, minZ = -8.12, maxZ = 8.12 },
    -- 北墙
    { minX = -12.30, maxX = 12.30, minZ = -8.20, maxZ = -7.95 },
    -- 东墙（厨房后墙）
    { minX = 11.95, maxX = 12.30, minZ = -8.12, maxZ = 8.12 },

    -- 南立面玻璃幕墙（中间 -2 ~ 2 是自动门洞口）
    { minX = -12.00, maxX = -2.00, minZ = 7.90, maxZ = 8.20 },
    { minX = 2.00, maxX = 12.00, minZ = 7.90, maxZ = 8.20 },

    -- 厨房玻璃隔断 + 操作台（两端 |z| > 6 为挡板门洞）
    { minX = 5.95, maxX = 6.90, minZ = -6.00, maxZ = 6.00 },
    -- 点餐 / 取餐台
    { minX = 5.30, maxX = 6.00, minZ = -0.05, maxZ = 4.05 },
    -- 厨房后墙操作台（含冰箱一角）
    { minX = 11.05, maxX = 11.95, minZ = -7.45, maxZ = 7.00 },
    -- 备餐岛台
    { minX = 9.90, maxX = 10.80, minZ = 4.20, maxZ = 6.80 },
}

--- 分轴扫掠：沿单轴从 from 走到 to，遇到阻挡体停在表面（可沿墙滑动）
---@param from number
---@param to number
---@param other number 另一轴当前坐标
---@param isX boolean 本次扫掠的是否为 X 轴
---@param radius number
---@return number
local function SweepAxis(from, to, other, isX, radius)
    if to == from then
        return to
    end
    local limit = to
    local positive = to > from
    for _, b in ipairs(Collision.BLOCKERS) do
        local oMin, oMax, aMin, aMax
        if isX then
            oMin, oMax = b.minZ - radius, b.maxZ + radius
            aMin, aMax = b.minX - radius, b.maxX + radius
        else
            oMin, oMax = b.minX - radius, b.maxX + radius
            aMin, aMax = b.minZ - radius, b.maxZ + radius
        end
        if other > oMin and other < oMax then
            if positive then
                if from <= aMin and limit > aMin then
                    limit = aMin
                end
            else
                if from >= aMax and limit < aMax then
                    limit = aMax
                end
            end
        end
    end
    return limit
end

--- 平面移动：先扫 X 再扫 Z，撞墙时沿墙滑动，单帧位移多大都不会穿墙
---@param from Vector3 上一帧位置
---@param to Vector3 本帧目标位置（Y 不参与）
---@param radius? number
---@return Vector3
function Collision.SweepMove(from, to, radius)
    local r = radius or Collision.PLAYER_RADIUS
    local x = SweepAxis(from.x, to.x, from.z, true, r)
    local z = SweepAxis(from.z, to.z, x, false, r)
    return Vector3(x, from.y, z)
end

return Collision
