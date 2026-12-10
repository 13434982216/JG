-- 诊断：扫描场景中面贴面（z-fighting 候选）的模型对
-- 判据：两个世界 AABB 在某个轴上间隙 < 0.015，另两轴有 > 0.05 的真实重叠
local EPS = 0.015
local MIN_OVERLAP = 0.05

V.atFrame(3, function()
    local scene = V.scene()

    ---@type { name: string, min: Vector3, max: Vector3 }[]
    local items = {}

    local function scan(node)
        local sm = node:GetComponent("StaticModel")
        if sm ~= nil then
            local bb = sm:GetWorldBoundingBox()
            items[#items + 1] = { name = node.name, min = bb.min, max = bb.max }
        end
        for i = 0, node.numChildren - 1 do
            scan(node:GetChild(i))
        end
    end
    scan(scene)

    print(string.format("[共面] 扫描 %d 个 StaticModel", #items))

    local function ov(a1, a2, b1, b2)
        return math.min(a2, b2) - math.max(a1, b1)
    end

    local hits = 0
    for i = 1, #items do
        for j = i + 1, #items do
            local a, b = items[i], items[j]
            local dX = math.abs(a.max.x - b.min.x) < EPS or math.abs(b.max.x - a.min.x) < EPS
            local dY = math.abs(a.max.y - b.min.y) < EPS or math.abs(b.max.y - a.min.y) < EPS
            local dZ = math.abs(a.max.z - b.min.z) < EPS or math.abs(b.max.z - a.min.z) < EPS

            if dX or dY or dZ then
                local oX = ov(a.min.x, a.max.x, b.min.x, b.max.x)
                local oY = ov(a.min.y, a.max.y, b.min.y, b.max.y)
                local oZ = ov(a.min.z, a.max.z, b.min.z, b.max.z)
                local axis = dX and "X" or (dY and "Y" or "Z")
                -- 共面那一轴之外，另两轴都要有真正重叠
                local need = (axis == "X") and (oY > MIN_OVERLAP and oZ > MIN_OVERLAP)
                    or (axis == "Y") and (oX > MIN_OVERLAP and oZ > MIN_OVERLAP)
                    or (oX > MIN_OVERLAP and oY > MIN_OVERLAP)
                if need then
                    hits = hits + 1
                    print(string.format("[共面] %s <-> %s  轴=%s 重叠 X%.2f Y%.2f Z%.2f",
                        a.name, b.name, axis, oX, oY, oZ))
                end
            end
        end
    end
    print(string.format("[共面] 共发现 %d 对", hits))
end)
