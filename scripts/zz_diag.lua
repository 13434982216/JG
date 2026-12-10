-- 诊断：打印南玻璃附近的碰撞矩形
local Collision = require("Game.Collision")

V.atFrame(4, function()
    local scene = V.scene()
    local root = scene:GetChild("Restaurant", false)
    Collision.BuildFromScene(root)
    local rects = Collision.GetRects()
    print(string.format("[诊断] rects=%d", #rects))

    -- 找出南侧 z>7 附近的所有矩形
    for _, r in ipairs(rects) do
        if r.maxZ > 7.0 and r.minZ < 9.0 then
            print(string.format("[诊断] 南侧矩形 x[%.2f,%.2f] z[%.2f,%.2f]",
                r.minX, r.maxX, r.minZ, r.maxZ))
        end
    end

    -- 直接看 StoreGlass 节点
    local n = root:GetChild("Restaurant", true)
    local function find(node, name)
        if node.name == name then return node end
        for i = 0, node.numChildren - 1 do
            local f = find(node:GetChild(i), name)
            if f ~= nil then return f end
        end
        return nil
    end
    for _, gname in ipairs({ "StoreGlass1", "StoreGlass2", "StoreGlass11" }) do
        local g = find(root, gname)
        if g ~= nil then
            local sm = g:GetComponent("StaticModel")
            local bb = sm:GetWorldBoundingBox()
            print(string.format("[诊断] %s bb x[%.2f,%.2f] y[%.2f,%.2f] z[%.2f,%.2f]",
                gname, bb.min.x, bb.max.x, bb.min.y, bb.max.y, bb.min.z, bb.max.z))
        else
            print("[诊断] 未找到 " .. gname)
        end
    end
end)
