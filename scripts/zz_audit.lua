-- 场景碰撞审计：扫描所有 StaticModel 的世界包围盒，找出可走高度上未被阻挡表覆盖的实体
local Collision = require("Game.Collision")

local PASS_HEIGHT = 1.75   -- 玩家视高，低于这个高度的实体原则上会挡人
local RADIUS = Collision.PLAYER_RADIUS

local function overlap2d(a, b)
    return not (a.maxX <= b.minX or a.minX >= b.maxX or a.maxZ <= b.minZ or a.minZ >= b.maxZ)
end

--- 把世界包围盒压成 XZ 矩形
local function toRect(bb)
    return { minX = bb.min.x, maxX = bb.max.x, minZ = bb.min.z, maxZ = bb.max.z }
end

--- 点是否落在某个阻挡矩形（含半径）内
local function coveredByBlockers(rect)
    for _, b in ipairs(Collision.BLOCKERS) do
        local grown = { minX = b.minX - RADIUS, maxX = b.maxX + RADIUS,
                        minZ = b.minZ - RADIUS, maxZ = b.maxZ + RADIUS }
        if overlap2d(rect, grown) then
            return true
        end
    end
    return false
end

V.atFrame(3, function()
    local scene = V.scene()
    local root = scene:GetChild("Restaurant", false)
    if root == nil then
        V.fail("找不到 Restaurant 根节点")
        return
    end

    local missing = {}
    local function scan(node)
        local sm = node:GetComponent("StaticModel")
        if sm ~= nil then
            local bb = sm:GetWorldBoundingBox()
            -- 只关心能否挡脚：盒子底低于膝高、顶高于脚踝
            if bb.min.y < 1.4 and bb.max.y > 0.25 then
                local rect = toRect(bb)
                local w = rect.maxX - rect.minX
                local d = rect.maxZ - rect.minZ
                if w > 0.3 and d > 0.3 and not coveredByBlockers(rect) then
                    missing[#missing + 1] = string.format(
                        "%s  x[%.2f,%.2f] z[%.2f,%.2f] y[%.2f,%.2f]",
                        node.name, rect.minX, rect.maxX, rect.minZ, rect.maxZ, bb.min.y, bb.max.y)
                end
            end
        end
        for i = 0, node.numChildren - 1 do
            scan(node:GetChild(i))
        end
    end
    scan(root)

    print(string.format("[审计] 未覆盖实体 %d 个", #missing))
    for _, line in ipairs(missing) do
        print("[审计] " .. line)
    end
end)
