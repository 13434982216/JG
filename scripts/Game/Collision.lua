-- 漫游碰撞：XZ 平面矩形阻挡 + 分轴扫掠（低帧率下也不会穿墙）
-- 阻挡体在场景搭建后从实际几何自动生成，布局改动后无需手工维护坐标
local Collision = {}

-- 略大于近裁剪面对角范围，贴墙转动视角时也不会切进墙面
Collision.PLAYER_RADIUS = 0.34

--- 顶面低于此高度的贴地装饰不挡人
local KNEE_HEIGHT = 0.30
--- 底面高于此高度的东西（吊灯、灯带、菜单灯箱、屋檐）不挡人
local CLEARANCE = 1.55
--- 高度小于此值的薄片（桌面、台面、标牌）不单独作为障碍，其支撑体已覆盖
local MIN_HEIGHT = 0.28

---@class CollisionRect
---@field minX number
---@field maxX number
---@field minZ number
---@field maxZ number

---@type CollisionRect[]
local rects_ = {}

-- 会移动的阻挡（如走动的顾客）按 key 复用同一块矩形
---@type table<string, CollisionRect>
local dynamicBlocks_ = {}

--- 会移动的门不参与静态碰撞（自动门滑开、挡板门摆动时玩家可以直接通过）
local MOVING_PREFIX = { "AutoDoor", "FlapLeft", "FlapRight" }

---@param name string
---@return boolean
local function IsMoving(name)
    for _, p in ipairs(MOVING_PREFIX) do
        if name:sub(1, #p) == p then
            return true
        end
    end
    return false
end

--- 薄板的最小碰撞厚度：玻璃只有 0.02m 厚，直接用它做扫掠会漏判
local MIN_THICKNESS = 0.14

--- 把世界包围盒压成 XZ 矩形，薄板按最小厚度膨胀
---@param bb BoundingBox
---@return CollisionRect|nil
local function ToRect(bb)
    local minX, maxX = bb.min.x, bb.max.x
    local minZ, maxZ = bb.min.z, bb.max.z
    if maxX - minX < MIN_THICKNESS then
        local c = (minX + maxX) * 0.5
        minX, maxX = c - MIN_THICKNESS * 0.5, c + MIN_THICKNESS * 0.5
    end
    if maxZ - minZ < MIN_THICKNESS then
        local c = (minZ + maxZ) * 0.5
        minZ, maxZ = c - MIN_THICKNESS * 0.5, c + MIN_THICKNESS * 0.5
    end
    return { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ }
end

--- 去掉被其他矩形完全包含的重复项，减少判定次数
---@param list CollisionRect[]
---@return CollisionRect[]
local function Dedupe(list)
    local out = {}
    for _, r in ipairs(list) do
        local dup = false
        for _, o in ipairs(out) do
            if r.minX >= o.minX - 0.02 and r.maxX <= o.maxX + 0.02
                and r.minZ >= o.minZ - 0.02 and r.maxZ <= o.maxZ + 0.02 then
                dup = true
                break
            end
        end
        if not dup then
            out[#out + 1] = r
        end
    end
    return out
end

--- 扫描场景实际几何生成碰撞矩形。必须在静态合批前调用
---@param root Node
function Collision.BuildFromScene(root)
    local list = {}

    ---@param node Node
    local function scan(node)
        -- 会移动的门连同整棵子树都要跳过，否则开启状态的门口会被虚碰撞堵死
        if IsMoving(node.name) then
            return
        end
        -- 会移动的活物（如猫）不生成静态阻挡
        if node:HasTag("NoCollision") then
            return
        end
        local sm = node:GetComponent("StaticModel")
        if sm ~= nil then
            local bb = sm:GetWorldBoundingBox()
            local height = bb.max.y - bb.min.y
            if bb.min.y < CLEARANCE and bb.max.y > KNEE_HEIGHT and height >= MIN_HEIGHT then
                local rect = ToRect(bb)
                if rect ~= nil then
                    list[#list + 1] = rect
                end
            end
        end
        for i = 0, node.numChildren - 1 do
            scan(node:GetChild(i))
        end
    end
    scan(root)

    rects_ = Dedupe(list)
    dynamicBlocks_ = {}
    print(string.format("[碰撞] 自动生成 %d 个阻挡体", #rects_))
end

---@return CollisionRect[]
function Collision.GetRects()
    return rects_
end

--- 追加一块不可见阻挡（用于封住广场两侧这类没有实体几何的边界）
---@param minX number
---@param maxX number
---@param minZ number
---@param maxZ number
function Collision.AddBlock(minX, maxX, minZ, maxZ)
    rects_[#rects_ + 1] = { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ }
end

--- 新增或更新一块会移动的阻挡（同一 key 复用同一个矩形）
---@param key string
---@param minX number
---@param maxX number
---@param minZ number
---@param maxZ number
function Collision.UpsertBlock(key, minX, maxX, minZ, maxZ)
    local rect = dynamicBlocks_[key]
    if rect == nil then
        rect = { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ }
        dynamicBlocks_[key] = rect
        rects_[#rects_ + 1] = rect
        return
    end
    rect.minX = minX
    rect.maxX = maxX
    rect.minZ = minZ
    rect.maxZ = maxZ
end

--- 移除一块会移动的阻挡
---@param key string
function Collision.RemoveBlock(key)
    local rect = dynamicBlocks_[key]
    if rect == nil then
        return
    end
    dynamicBlocks_[key] = nil
    for i, b in ipairs(rects_) do
        if b == rect then
            table.remove(rects_, i)
            break
        end
    end
end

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
    for _, b in ipairs(rects_) do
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

--- 兜底：如果相机已经落在某个阻挡体内（窗口尺寸变化、门开合等极端情况），
--- 沿穿透最浅的一侧推到表面上，保证任何一帧都不会停在几何体里面
---@param pos Vector3
---@param radius? number
---@return Vector3
function Collision.Resolve(pos, radius)
    local r = radius or Collision.PLAYER_RADIUS
    local x, z = pos.x, pos.z
    for _, b in ipairs(rects_) do
        local minX, maxX = b.minX - r, b.maxX + r
        local minZ, maxZ = b.minZ - r, b.maxZ + r
        if x > minX and x < maxX and z > minZ and z < maxZ then
            local pushLeft = x - minX
            local pushRight = maxX - x
            local pushBack = z - minZ
            local pushFront = maxZ - z
            local minPush = math.min(pushLeft, pushRight, pushBack, pushFront)
            if minPush == pushLeft then
                x = minX
            elseif minPush == pushRight then
                x = maxX
            elseif minPush == pushBack then
                z = minZ
            else
                z = maxZ
            end
        end
    end
    return Vector3(x, pos.y, z)
end

return Collision
