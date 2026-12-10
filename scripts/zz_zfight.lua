-- 诊断：按深度缓冲精度找会闪的近共面
-- 透视深度误差 ≈ z^2 / (near * 2^bits)。WebGL 常见 16 位深度，near=0.08
local NEAR = 0.08
local BITS = 16

local function depthError(z)
    return (z * z) / (NEAR * 2 ^ BITS)
end

V.atFrame(3, function()
    local scene = V.scene()
    local cam = scene:GetChild("Camera", true)
    local camPos = cam.position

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

    local function ov(a1, a2, b1, b2)
        return math.min(a2, b2) - math.max(a1, b1)
    end

    -- 只看距相机 3~30 米（深度误差显著），且有实质遮挡面积的面
    local hits = {}
    for i = 1, #items do
        for j = i + 1, #items do
            local a, b = items[i], items[j]
            local ac = (a.min + a.max) * 0.5
            local dist = (ac - camPos):Length()
            if dist > 3.0 and dist < 30.0 then
                local oX = ov(a.min.x, a.max.x, b.min.x, b.max.x)
                local oY = ov(a.min.y, a.max.y, b.min.y, b.max.y)
                local oZ = ov(a.min.z, a.max.z, b.min.z, b.max.z)

                -- 三轴都重叠或相切，且某轴重叠很小（近共面）
                local tightX = math.abs(oX) < depthError(dist) * 3 and oY > 0.05 and oZ > 0.05
                local tightY = math.abs(oY) < depthError(dist) * 3 and oX > 0.05 and oZ > 0.05
                local tightZ = math.abs(oZ) < depthError(dist) * 3 and oX > 0.05 and oY > 0.05
                if tightX or tightY or tightZ then
                    local axis = tightX and "X" or (tightY and "Y" or "Z")
                    local gap = tightX and oX or (tightY and oY or oZ)
                    hits[#hits + 1] = string.format(
                        "%s <-> %s 轴=%s 间隙=%.1fmm 距离=%.1fm 误差=%.1fmm",
                        a.name, b.name, axis, gap * 1000, dist, depthError(dist) * 1000)
                end
            end
        end
    end

    print(string.format("[深闪] 命中 %d 对", #hits))
    for _, h in ipairs(hits) do
        print("[深闪] " .. h)
    end
end)
