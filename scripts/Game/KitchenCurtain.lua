-- 厨房布艺门帘（三片式暖帘「烟·火·味」）：实时 Verlet/PBD 布料物理模拟 + 双面动态网格。
-- 挂在主楼与后厨附楼之间的木门洞内侧，带核桃木挂杆、黄铜固定环与布艺挂袢：
--   • 实时布料物理：重力、下摆配重、结构/剪切/弯曲约束、厨房气流微风拂动；
--   • 玩家穿行交互：身体胶囊碰撞自动拨开左右门帘，传递行进动量与尾流阵风，随后自然回摆收敛。
local BarKitchen = require("Game.BarKitchen")
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")

local KitchenCurtain = {}

-- ===== 几何与布局常量（与 BarKitchen 门洞自动对齐）=====
local FLOOR_Y = BarKitchen.FLOOR_Y      -- 0.57
local DOOR_Z0 = BarKitchen.DOOR_Z0      -- -9.10（门洞右侧/-Z）
local DOOR_Z1 = BarKitchen.DOOR_Z1      -- -7.50（门洞左侧/+Z）
local DOOR_TOP = BarKitchen.DOOR_TOP    -- 2.72

-- 挂在门框靠吧台一侧内沿（门框 x ∈ [5.72, 6.64]），从吧台与厨房两侧都能清晰看到
local ROD_X = 5.79
local ROD_Y = DOOR_TOP - 0.065          -- 2.655
local ROD_RADIUS = 0.015
local CLOTH_TOP_Y = ROD_Y - 0.036       -- 2.619（挂袢下方布帘顶边）
local CLOTH_HEIGHT = 1.42               -- 下摆落至 y ≈ 1.20（离地 0.63m，垂在视线与胸腰间，穿行手感明显）
local PANEL_COUNT = 3
local PANEL_GAP = 0.026                 -- 三片门帘之间 2.6cm 缝隙
local CLEAR_Z0 = DOOR_Z0 + 0.12         -- -8.98（避开 0.10m 门框立柱）
local CLEAR_Z1 = DOOR_Z1 - 0.12         -- -7.62
local PANEL_WIDTH = ((CLEAR_Z1 - CLEAR_Z0) - PANEL_GAP * (PANEL_COUNT - 1)) / PANEL_COUNT

-- 每片布料的网格细分（8×14 = 112 质点 / 片，共 336 质点，1092 双面三角形）
local COLS = 8
local ROWS = 14
local VERTS_PER_PANEL = COLS * ROWS

-- 布料贴图路径（正面三字暖帘「烟·火·味」 / 背面纯靛蓝粗麻云纹）
local FRONT_TEX = "image/kitchen_curtain/noren_front_20261225024124.png"
local BACK_TEX = "image/kitchen_curtain/noren_back_20261225024120.png"

-- 正面贴图三列精确 UV 区间（避开原图三列间 2px 分隔线；从吧台看向 +X 时，+Z 在屏幕左、-Z 在屏幕右）
---@type { u0: number, u1: number }[]
local PANEL_UVS = {
    { u0 = 0.004, u1 = 0.331 },  -- 屏幕左（+Z）：烟
    { u0 = 0.340, u1 = 0.662 },  -- 屏幕中：火
    { u0 = 0.672, u1 = 0.996 },  -- 屏幕右（-Z）：味
}

-- ===== 布料物理参数 =====
local FIXED_DT = 1.0 / 90.0
local MAX_SUBSTEPS = 3
local SOLVER_ITERS = 6
local GRAVITY = -9.8
local DAMPING = 0.984                   -- 空气阻尼（穿行后约 2–3s 自然摆停）
local STIFF_H = 0.96                    -- 水平结构约束
local STIFF_V = 0.99                    -- 垂直结构约束（麻布纵向不易拉伸）
local STIFF_SHEAR = 0.80                -- 对角剪切约束（形成自然斜向布褶）
local STIFF_BEND_H = 0.34               -- 水平弯曲刚度
local STIFF_BEND_V = 0.44               -- 垂直弯曲刚度（重磅棉麻垂坠感）

-- 玩家碰撞参数（身体胶囊 + 动量传递 + 尾流微风）
local PLAYER_RADIUS = 0.35
local PLAYER_SHOULDER_R = 0.38
local PLAYER_HEAD_Y = FLOOR_Y + 1.80    -- 2.37 m
local JAMB_Z_MIN = DOOR_Z0 + 0.105
local JAMB_Z_MAX = DOOR_Z1 - 0.105
local LINTEL_Y_MAX = DOOR_TOP - 0.025
local FLOOR_Y_MIN = FLOOR_Y + 0.04

---@class CurtainConstraint
---@field a integer
---@field b integer
---@field rest number
---@field stiff number

---@class CurtainPanel
---@field index integer
---@field zLeft number   -- 屏幕左侧（较大 Z）
---@field zRight number  -- 屏幕右侧（较小 Z）
---@field zCenter number
---@field u0 number
---@field u1 number
---@field x number[]
---@field y number[]
---@field z number[]
---@field ox number[]
---@field oy number[]
---@field oz number[]
---@field invM number[]
---@field nx number[]
---@field ny number[]
---@field nz number[]
---@field u number[]
---@field v number[]
---@field ao number[]
---@field constraints CurtainConstraint[]

-- ===== 模块状态 =====
---@type Node|nil
local root_
---@type CustomGeometry|nil
local clothGeom_
---@type CurtainPanel[]
local panels_ = {}
local time_ = 0.0
local accum_ = 0.0
local prevPx_ = 0.0
local prevPz_ = 0.0
local hasPrevPlayer_ = false
local playerVx_ = 0.0
local playerVz_ = 0.0
local lastMaxDisp_ = 0.0

-- 复用临时值对象，逐帧更新 CustomGeometry 零额外 GC 分配
local tmpPos_ = Vector3(0.0, 0.0, 0.0)
local tmpNorm_ = Vector3(0.0, 0.0, 0.0)
local tmpUV_ = Vector2(0.0, 0.0)
local tmpCol_ = Color(1.0, 1.0, 1.0, 1.0)

---@param c integer 1..COLS
---@param r integer 1..ROWS
---@return integer
local function Idx(c, r)
    return (r - 1) * COLS + c
end

---@param texPath string
---@param backlight number
---@return Material
local function CreateClothMaterial(texPath, backlight)
    local m = Material:new()
    if m:SetSurfaceShader("Shaders/BLGL/KitchenCurtain.shader") then
        local tex = cache:GetResource("Texture2D", texPath)
        if tex ~= nil then
            m:SetSurfaceTexture("albedo_map", tex)
        end
        m:SetShaderParameter("tint", Variant(Vector3(1.0, 1.0, 1.0)))
        m:SetShaderParameter("roughness_value", Variant(0.88))
        m:SetShaderParameter("backlight_strength", Variant(backlight))
        m:SetShaderParameter("sheen_strength", Variant(0.14))
        m:SetShaderParameter("ambient_lift", Variant(0.055))
        return m
    end
    -- 兜底材质
    m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    m:SetTexture(TU_DIFFUSE, cache:GetResource("Texture2D", texPath))
    m:SetShaderParameter("MatDiffColor", Variant(Color(1.0, 1.0, 1.0, 1.0)))
    m:SetShaderParameter("Roughness", Variant(0.88))
    return m
end

---@param panelIndex integer
---@param zLeft number
---@param zRight number
---@param u0 number
---@param u1 number
---@return CurtainPanel
local function CreatePanel(panelIndex, zLeft, zRight, u0, u1)
    local x, y, z = {}, {}, {} ---@type number[], number[], number[]
    local ox, oy, oz = {}, {}, {} ---@type number[], number[], number[]
    local invM = {} ---@type number[]
    local nx, ny, nz = {}, {}, {} ---@type number[], number[], number[]
    local uArr, vArr, aoArr = {}, {}, {} ---@type number[], number[], number[]

    local dz = (zRight - zLeft) / (COLS - 1)
    local dy = -CLOTH_HEIGHT / (ROWS - 1)

    for r = 1, ROWS do
        local vr = (r - 1) / (ROWS - 1)
        local py = CLOTH_TOP_Y + (r - 1) * dy
        -- 顶部靠近木门楣与挂杆处加柔和接触阴影（AO），向下快速恢复亮洁
        local ao = 0.74 + 0.26 * math.min(1.0, vr * 4.5)
        for c = 1, COLS do
            local uc = (c - 1) / (COLS - 1)
            local k = Idx(c, r)
            -- 顶部挂袢附近带轻微自然褶皱（±7mm），避免布料初始完全死平
            local pleat = 0.007 * math.sin(uc * math.pi * 3.0 + panelIndex * 1.1) * (1.0 - vr * 0.4)
            local px = ROD_X + pleat
            local pz = zLeft + (c - 1) * dz
            x[k], y[k], z[k] = px, py, pz
            ox[k], oy[k], oz[k] = px, py, pz
            if r == 1 then
                invM[k] = 0.0        -- 顶边固定在挂杆挂袢上
            elseif r == ROWS then
                invM[k] = 0.72       -- 下摆加厚缝边配重，自然垂坠更有惯性
            else
                invM[k] = 1.0
            end
            nx[k], ny[k], nz[k] = -1.0, 0.0, 0.0
            uArr[k] = u0 + (u1 - u0) * uc
            vArr[k] = vr
            aoArr[k] = ao
        end
    end

    local constraints = {} ---@type CurtainConstraint[]
    ---@param a integer
    ---@param b integer
    ---@param stiff number
    local function AddConstraint(a, b, stiff)
        local dx = x[b] - x[a]
        local ddy = y[b] - y[a]
        local ddz = z[b] - z[a]
        constraints[#constraints + 1] = {
            a = a, b = b,
            rest = math.sqrt(dx * dx + ddy * ddy + ddz * ddz),
            stiff = stiff,
        }
    end

    -- 1. 水平 / 垂直结构约束
    for r = 1, ROWS do
        for c = 1, COLS do
            local a = Idx(c, r)
            if c < COLS then AddConstraint(a, Idx(c + 1, r), STIFF_H) end
            if r < ROWS then AddConstraint(a, Idx(c, r + 1), STIFF_V) end
        end
    end
    -- 2. 对角剪切约束
    for r = 1, ROWS - 1 do
        for c = 1, COLS - 1 do
            AddConstraint(Idx(c, r), Idx(c + 1, r + 1), STIFF_SHEAR)
            AddConstraint(Idx(c + 1, r), Idx(c, r + 1), STIFF_SHEAR)
        end
    end
    -- 3. 跨格弯曲约束（保持厚麻布的圆润折弯弧度）
    for r = 1, ROWS do
        for c = 1, COLS do
            local a = Idx(c, r)
            if c + 2 <= COLS then AddConstraint(a, Idx(c + 2, r), STIFF_BEND_H) end
            if r + 2 <= ROWS then AddConstraint(a, Idx(c, r + 2), STIFF_BEND_V) end
        end
    end

    return {
        index = panelIndex,
        zLeft = zLeft,
        zRight = zRight,
        zCenter = (zLeft + zRight) * 0.5,
        u0 = u0,
        u1 = u1,
        x = x, y = y, z = z,
        ox = ox, oy = oy, oz = oz,
        invM = invM,
        nx = nx, ny = ny, nz = nz,
        u = uArr, v = vArr, ao = aoArr,
        constraints = constraints,
    }
end

--- 计算单块布料的平滑顶点法线（正面朝 -X 吧台侧）
---@param p CurtainPanel
local function ComputeNormals(p)
    local x, y, z = p.x, p.y, p.z
    local nx, ny, nz = p.nx, p.ny, p.nz
    for k = 1, VERTS_PER_PANEL do
        nx[k], ny[k], nz[k] = 0.0, 0.0, 0.0
    end
    for r = 1, ROWS - 1 do
        for c = 1, COLS - 1 do
            local i00 = Idx(c, r)
            local i10 = Idx(c + 1, r)
            local i01 = Idx(c, r + 1)
            local i11 = Idx(c + 1, r + 1)

            -- 三角形 1：i00 → i10 → i11（正面朝 -X）
            local e1x, e1y, e1z = x[i10] - x[i00], y[i10] - y[i00], z[i10] - z[i00]
            local e2x, e2y, e2z = x[i11] - x[i00], y[i11] - y[i00], z[i11] - z[i00]
            local fx = e1y * e2z - e1z * e2y
            local fy = e1z * e2x - e1x * e2z
            local fz = e1x * e2y - e1y * e2x
            nx[i00] = nx[i00] + fx; ny[i00] = ny[i00] + fy; nz[i00] = nz[i00] + fz
            nx[i10] = nx[i10] + fx; ny[i10] = ny[i10] + fy; nz[i10] = nz[i10] + fz
            nx[i11] = nx[i11] + fx; ny[i11] = ny[i11] + fy; nz[i11] = nz[i11] + fz

            -- 三角形 2：i00 → i11 → i01（正面朝 -X）
            local g1x, g1y, g1z = x[i11] - x[i00], y[i11] - y[i00], z[i11] - z[i00]
            local g2x, g2y, g2z = x[i01] - x[i00], y[i01] - y[i00], z[i01] - z[i00]
            local hx = g1y * g2z - g1z * g2y
            local hy = g1z * g2x - g1x * g2z
            local hz = g1x * g2y - g1y * g2x
            nx[i00] = nx[i00] + hx; ny[i00] = ny[i00] + hy; nz[i00] = nz[i00] + hz
            nx[i11] = nx[i11] + hx; ny[i11] = ny[i11] + hy; nz[i11] = nz[i11] + hz
            nx[i01] = nx[i01] + hx; ny[i01] = ny[i01] + hy; nz[i01] = nz[i01] + hz
        end
    end
    for k = 1, VERTS_PER_PANEL do
        local len = math.sqrt(nx[k] * nx[k] + ny[k] * ny[k] + nz[k] * nz[k])
        if len > 1e-6 then
            local inv = 1.0 / len
            nx[k], ny[k], nz[k] = nx[k] * inv, ny[k] * inv, nz[k] * inv
        else
            nx[k], ny[k], nz[k] = -1.0, 0.0, 0.0
        end
    end
end

--- 对单块布料施加一次胶囊体碰撞（身体拨开 + 动量注入）
---@param p CurtainPanel
---@param cx number
---@param cz number
---@param vx number
---@param vz number
---@param dt number
local function ResolveCapsuleCollision(p, cx, cz, vx, vz, dt)
    -- 快速包围盒剔除：玩家远离门洞时不遍历质点
    if math.abs(cx - ROD_X) > 1.35 or cz < CLEAR_Z0 - 0.85 or cz > CLEAR_Z1 + 0.85 then
        return
    end
    local x, y, z = p.x, p.y, p.z
    local ox, oz = p.ox, p.oz
    local invM = p.invM
    -- 若玩家几乎正对某片门帘中线走来，给微小侧向偏置让门帘顺滑向两侧分流
    local naturalBias = (p.index == 1) and 0.04 or ((p.index == 3) and -0.04 or 0.0)
    local kickScale = 0.42 * dt

    for k = 1, VERTS_PER_PANEL do
        if invM[k] > 0.0 then
            local py = y[k]
            if py >= FLOOR_Y and py <= PLAYER_HEAD_Y then
                -- 肩胸高度半径略宽，腰下与头顶略收
                local r = (py >= FLOOR_Y + 0.90 and py <= FLOOR_Y + 1.50) and PLAYER_SHOULDER_R or PLAYER_RADIUS
                if py > PLAYER_HEAD_Y - 0.22 then
                    local t = (PLAYER_HEAD_Y - py) / 0.22
                    r = r * math.max(0.35, math.sqrt(math.max(0.0, t * (2.0 - t))))
                end
                local dx = x[k] - cx
                local dz = z[k] - cz
                local dist2 = dx * dx + dz * dz
                if dist2 < r * r then
                    local dist = math.sqrt(dist2)
                    local dirX, dirZ
                    if dist > 1e-4 then
                        dirX = dx / dist
                        dirZ = dz / dist
                    else
                        dirX = (vx >= 0.0) and 1.0 or -1.0
                        dirZ = (naturalBias ~= 0.0) and (naturalBias > 0.0 and 0.35 or -0.35) or 0.25
                        local dl = math.sqrt(dirX * dirX + dirZ * dirZ)
                        dirX, dirZ = dirX / dl, dirZ / dl
                    end
                    -- 轻微侧向分流偏置，让穿行时三片布帘向左右优雅分开
                    if math.abs(dz) < 0.08 and naturalBias ~= 0.0 then
                        dirZ = dirZ + naturalBias
                        local dl = math.sqrt(dirX * dirX + dirZ * dirZ)
                        dirX, dirZ = dirX / dl, dirZ / dl
                    end
                    local push = (r - dist) + 0.008
                    x[k] = x[k] + dirX * push
                    z[k] = z[k] + dirZ * push
                    -- 传递玩家行走动量到布料速度（Verlet 中减小旧位置 = 增大速度）
                    ox[k] = ox[k] - vx * kickScale
                    oz[k] = oz[k] - vz * kickScale
                end
            end
        end
    end
end

--- 执行一次固定步长布料物理积分与约束求解
---@param dt number
---@param px number
---@param pz number
---@param midX number
---@param midZ number
---@param vx number
---@param vz number
---@param hasPlayer boolean
local function StepPhysics(dt, px, pz, midX, midZ, vx, vz, hasPlayer)
    time_ = time_ + dt
    local dt2 = dt * dt
    local speed = math.sqrt(vx * vx + vz * vz)
    local nearDoor = hasPlayer and math.abs(px - ROD_X) < 1.15 and pz > CLEAR_Z0 - 0.65 and pz < CLEAR_Z1 + 0.65
    local maxDisp = 0.0

    for _, p in ipairs(panels_) do
        local x, y, z = p.x, p.y, p.z
        local ox, oy, oz = p.ox, p.oy, p.oz
        local invM = p.invM
        local nx, ny, nz = p.nx, p.ny, p.nz
        local ph = p.index * 1.47

        -- 1. 外力 + Verlet 积分（重力 + 厨房排风微风 + 玩家尾流）
        for k = 1, VERTS_PER_PANEL do
            local im = invM[k]
            if im > 0.0 then
                local curX, curY, curZ = x[k], y[k], z[k]
                -- 厨房内部较暖、轻微向外流动的气流 + 多谐波自然微风扰动（避开 1.4m 帘身共振频率 ~3.2 rad/s）
                local waveA = math.sin(time_ * 1.15 + curZ * 2.6 + curY * 2.1 + ph)
                local waveB = math.sin(time_ * 1.95 - curZ * 4.2 + curY * 3.4 + ph * 1.7)
                local gust = 0.55 + 0.45 * math.sin(time_ * 0.62 + ph)
                local windX = (-0.28 + 0.36 * waveA + 0.18 * waveB) * gust
                local windY = 0.08 * math.cos(time_ * 1.7 + curZ * 3.0)
                local windZ = (0.16 * math.cos(time_ * 1.25 + curY * 2.5 + ph)) * gust

                -- 玩家从门洞穿行时带动的空气尾流（让相邻门帘也跟着飘动）
                if nearDoor and speed > 0.25 then
                    local ddx = curX - px
                    local ddz = curZ - pz
                    local d2 = ddx * ddx + ddz * ddz
                    if d2 < 0.85 then
                        local w = (1.0 - d2 / 0.85)
                        windX = windX + vx * 1.9 * w
                        windZ = windZ + vz * 1.3 * w
                        windY = windY + 0.45 * speed * w
                    end
                end

                -- 真实气动受力：沿布面法线方向受风压（垂直到布面风压最强，切向带轻微摩擦）
                local dotN = windX * nx[k] + windY * ny[k] + windZ * nz[k]
                local ax = (nx[k] * dotN * 1.15 + windX * 0.28) * im
                local ay = GRAVITY + (ny[k] * dotN * 1.15 + windY * 0.28) * im
                local az = (nz[k] * dotN * 1.15 + windZ * 0.28) * im

                local velX = (curX - ox[k]) * DAMPING
                local velY = (curY - oy[k]) * DAMPING
                local velZ = (curZ - oz[k]) * DAMPING

                ox[k], oy[k], oz[k] = curX, curY, curZ
                x[k] = curX + velX + ax * dt2
                y[k] = curY + velY + ay * dt2
                z[k] = curZ + velZ + az * dt2
            end
        end

        -- 2. PBD 距离与弯曲约束迭代 + 碰撞投影
        local cons = p.constraints
        local consCount = #cons
        for iter = 1, SOLVER_ITERS do
            for ci = 1, consCount do
                local c = cons[ci]
                local a, b = c.a, c.b
                local wa, wb = invM[a], invM[b]
                local wsum = wa + wb
                if wsum > 0.0 then
                    local dx = x[b] - x[a]
                    local dy = y[b] - y[a]
                    local dz = z[b] - z[a]
                    local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
                    if dist > 1e-6 then
                        local corr = ((dist - c.rest) / dist) * (c.stiff / wsum)
                        if wa > 0.0 then
                            local fa = corr * wa
                            x[a] = x[a] + dx * fa
                            y[a] = y[a] + dy * fa
                            z[a] = z[a] + dz * fa
                        end
                        if wb > 0.0 then
                            local fb = corr * wb
                            x[b] = x[b] - dx * fb
                            y[b] = y[b] - dy * fb
                            z[b] = z[b] - dz * fb
                        end
                    end
                end
            end

            -- 玩家身体胶囊碰撞（最后两轮同时检测中点与当前位置防高速穿模）
            if hasPlayer and iter >= SOLVER_ITERS - 1 then
                if speed > 1.2 then
                    ResolveCapsuleCollision(p, midX, midZ, vx, vz, dt * 0.5)
                end
                ResolveCapsuleCollision(p, px, pz, vx, vz, dt)
            end

            -- 门框边界约束（不穿进两侧木门柱、门楣与地面）
            for k = 1, VERTS_PER_PANEL do
                if invM[k] > 0.0 then
                    if z[k] < JAMB_Z_MIN then z[k] = JAMB_Z_MIN
                    elseif z[k] > JAMB_Z_MAX then z[k] = JAMB_Z_MAX end
                    if y[k] > LINTEL_Y_MAX then y[k] = LINTEL_Y_MAX
                    elseif y[k] < FLOOR_Y_MIN then y[k] = FLOOR_Y_MIN end
                end
            end
        end

        ComputeNormals(p)
        for k = 1, VERTS_PER_PANEL do
            local d = math.abs(x[k] - ROD_X)
            if d > maxDisp then maxDisp = d end
        end
    end
    lastMaxDisp_ = maxDisp
end

--- 把三片布料的变形后顶点与平滑法线写入动态 CustomGeometry（0=正面「烟火味」，1=背面纯粗麻）
local function UploadMesh()
    if clothGeom_ == nil then
        return
    end
    local cg = clothGeom_

    ---@param p CurtainPanel
    ---@param k integer
    ---@param flipNormal boolean
    ---@param uCoord number
    local function EmitVert(p, k, flipNormal, uCoord)
        tmpPos_.x = p.x[k]
        tmpPos_.y = p.y[k]
        tmpPos_.z = p.z[k]
        cg:DefineVertex(tmpPos_)
        if flipNormal then
            tmpNorm_.x = -p.nx[k]
            tmpNorm_.y = -p.ny[k]
            tmpNorm_.z = -p.nz[k]
        else
            tmpNorm_.x = p.nx[k]
            tmpNorm_.y = p.ny[k]
            tmpNorm_.z = p.nz[k]
        end
        cg:DefineNormal(tmpNorm_)
        local ao = p.ao[k]
        tmpCol_.r, tmpCol_.g, tmpCol_.b, tmpCol_.a = ao, ao, ao, 1.0
        cg:DefineColor(tmpCol_)
        tmpUV_.x = uCoord
        tmpUV_.y = p.v[k]
        cg:DefineTexCoord(tmpUV_)
    end

    -- 几何 0：吧台侧正面（法线朝 -X，显示「烟·火·味」粗麻暖帘）
    cg:BeginGeometry(0, TRIANGLE_LIST)
    for _, p in ipairs(panels_) do
        local u = p.u
        for r = 1, ROWS - 1 do
            for c = 1, COLS - 1 do
                local i00 = Idx(c, r)
                local i10 = Idx(c + 1, r)
                local i01 = Idx(c, r + 1)
                local i11 = Idx(c + 1, r + 1)
                EmitVert(p, i00, false, u[i00])
                EmitVert(p, i10, false, u[i10])
                EmitVert(p, i11, false, u[i11])
                EmitVert(p, i00, false, u[i00])
                EmitVert(p, i11, false, u[i11])
                EmitVert(p, i01, false, u[i01])
            end
        end
    end

    -- 几何 1：厨房侧背面（绕序反转、法线朝 +X，显示纯靛蓝粗麻云纹背面，无镜像反字）
    cg:BeginGeometry(1, TRIANGLE_LIST)
    for _, p in ipairs(panels_) do
        local u = p.u
        for r = 1, ROWS - 1 do
            for c = 1, COLS - 1 do
                local i00 = Idx(c, r)
                local i10 = Idx(c + 1, r)
                local i01 = Idx(c, r + 1)
                local i11 = Idx(c + 1, r + 1)
                EmitVert(p, i00, true, 1.0 - u[i00])
                EmitVert(p, i11, true, 1.0 - u[i11])
                EmitVert(p, i10, true, 1.0 - u[i10])
                EmitVert(p, i00, true, 1.0 - u[i00])
                EmitVert(p, i01, true, 1.0 - u[i01])
                EmitVert(p, i11, true, 1.0 - u[i11])
            end
        end
    end

    cg:Commit()
end

--- 搭建挂杆、黄铜底座、两端木头装饰头与布艺挂袢（静态 PropBuilder 合批）
---@param root Node
local function BuildRodHardware(root)
    local mats = {
        rodWood = TextureBaker.CreateMaterial("wood_dark", { color = Color(0.36, 0.20, 0.10, 1.0), vertexColor = true }),
        rodBrass = TextureBaker.CreateMaterial("brass", { color = Color(0.92, 0.72, 0.34, 1.0), vertexColor = true }),
        loopCloth = (function()
            local m = Material:new()
            m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
            m:SetShaderParameter("MatDiffColor", Variant(Color(0.08, 0.15, 0.27, 1.0)))
            m:SetShaderParameter("Roughness", Variant(0.90))
            m:SetShaderParameter("Metallic", Variant(0.0))
            return m
        end)(),
    }

    local b = PropBuilder.new()
    local rodLen = (DOOR_Z1 - DOOR_Z0) - 0.18  -- 1.42 m，横跨木门洞两侧立柱
    local doorMidZ = (DOOR_Z0 + DOOR_Z1) * 0.5
    local qRod = Quaternion(90.0, Vector3.RIGHT)

    -- 主挂杆（沿 Z 轴横穿门洞）
    b:Add("rodWood", CylinderGeometry(ROD_RADIUS, ROD_RADIUS, rodLen, 16)
        :ApplyQuaternion(qRod):Translate(ROD_X, ROD_Y, doorMidZ), { color = Color.WHITE, castShadows = true })

    -- 左右两侧黄铜挂座 + 装饰铜圈
    for _, sideZ in ipairs({ DOOR_Z0 + 0.105, DOOR_Z1 - 0.105 }) do
        b:Add("rodBrass", CylinderGeometry(0.028, 0.032, 0.018, 16)
            :ApplyQuaternion(qRod):Translate(ROD_X, ROD_Y, sideZ), { color = Color.WHITE, castShadows = true })
        local collarZ = (sideZ < doorMidZ) and (sideZ + 0.025) or (sideZ - 0.025)
        b:Add("rodBrass", TorusGeometry(ROD_RADIUS + 0.004, 0.005, 8, 16)
            :Translate(ROD_X, ROD_Y, collarZ), { color = Color.WHITE, castShadows = true })
    end

    -- 三片门帘顶部布艺挂袢（每片 4 个穿杆耳环，把布帘顶边与木挂杆自然连接）
    local loopsPerPanel = 4
    for _, p in ipairs(panels_) do
        for li = 1, loopsPerPanel do
            local t = (li - 0.5) / loopsPerPanel
            local lz = p.zLeft + (p.zRight - p.zLeft) * t
            -- 环绕挂杆的布圈 + 向下缝接布帘顶边的小布带
            b:Add("loopCloth", TorusGeometry(ROD_RADIUS + 0.005, 0.0055, 8, 14)
                :Translate(ROD_X, ROD_Y, lz), { color = Color.WHITE, castShadows = true })
            b:Add("loopCloth", BoxGeometry(0.012, 0.032, 0.034)
                :Translate(ROD_X, ROD_Y - 0.024, lz), { color = Color.WHITE, castShadows = true })
        end
    end

    local rodNode = root:CreateChild("KitchenCurtainRod")
    PropBuilder.Attach(rodNode, b:Build(), mats)
end

-- ===== 对外接口 =====

--- 搭建厨房布艺门帘与物理布料系统（由 HouseScene.Start 在 BarKitchen.Build 之后调用）
---@param scene Scene
function KitchenCurtain.Build(scene)
    root_ = scene:CreateChild("KitchenCurtain")
    panels_ = {}
    time_ = 0.0
    accum_ = 0.0
    hasPrevPlayer_ = false
    playerVx_, playerVz_ = 0.0, 0.0
    lastMaxDisp_ = 0.0

    -- 从屏幕左（+Z）到屏幕右（-Z）创建 3 片独立门帘
    for i = 1, PANEL_COUNT do
        local zLeft = CLEAR_Z1 - (i - 1) * (PANEL_WIDTH + PANEL_GAP)
        local zRight = zLeft - PANEL_WIDTH
        local uv = PANEL_UVS[i]
        panels_[i] = CreatePanel(i, zLeft, zRight, uv.u0, uv.u1)
    end

    BuildRodHardware(root_)

    local meshNode = root_:CreateChild("KitchenCurtainCloth")
    local cg = meshNode:CreateComponent("CustomGeometry") --[[@as CustomGeometry]]
    cg:SetNumGeometries(2)
    cg:SetDynamic(true)
    cg.castShadows = true

    local frontMat = CreateClothMaterial(FRONT_TEX, 0.32)
    local backMat = CreateClothMaterial(BACK_TEX, 0.24)
    cg:SetMaterial(0, frontMat)
    cg:SetMaterial(1, backMat)
    clothGeom_ = cg

    -- 预热 50 步让布料首帧即呈现自然垂坠与轻柔微风波纹
    for _ = 1, 50 do
        StepPhysics(FIXED_DT, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false)
    end
    UploadMesh()

    print(string.format("[KitchenCurtain] 厨房布艺门帘已搭建：3 片式「烟·火·味」粗麻暖帘（%d 质点，实时 Verlet/PBD 布料物理 + 穿行碰撞）",
        PANEL_COUNT * VERTS_PER_PANEL))
end

--- 逐帧推进布料物理模拟与玩家穿行交互
---@param dt number
---@param px number 玩家世界 X
---@param pz number 玩家世界 Z
function KitchenCurtain.Update(dt, px, pz)
    if clothGeom_ == nil or #panels_ == 0 then
        return
    end
    local safeDt = math.min(0.05, math.max(0.0, dt))
    if safeDt <= 1e-6 then
        return
    end

    -- 计算玩家水平速度（检测瞬移：单帧位移超过 0.6m 时清零速度避免误踢飞门帘）
    local midX, midZ = px, pz
    if hasPrevPlayer_ then
        local dx = px - prevPx_
        local dz = pz - prevPz_
        local dist = math.sqrt(dx * dx + dz * dz)
        if dist > 0.60 then
            playerVx_, playerVz_ = 0.0, 0.0
        else
            local invDt = 1.0 / safeDt
            local vx = dx * invDt
            local vz = dz * invDt
            local spd = math.sqrt(vx * vx + vz * vz)
            if spd > 5.0 then
                local s = 5.0 / spd
                vx, vz = vx * s, vz * s
            end
            playerVx_ = playerVx_ * 0.4 + vx * 0.6
            playerVz_ = playerVz_ * 0.4 + vz * 0.6
            midX = (prevPx_ + px) * 0.5
            midZ = (prevPz_ + pz) * 0.5
        end
    else
        hasPrevPlayer_ = true
    end
    prevPx_, prevPz_ = px, pz

    accum_ = accum_ + safeDt
    local steps = 0
    while accum_ >= FIXED_DT and steps < MAX_SUBSTEPS do
        StepPhysics(FIXED_DT, px, pz, midX, midZ, playerVx_, playerVz_, true)
        accum_ = accum_ - FIXED_DT
        steps = steps + 1
    end
    if steps == 0 then
        StepPhysics(safeDt, px, pz, midX, midZ, playerVx_, playerVz_, true)
        accum_ = 0.0
    end
    UploadMesh()
end

--- 调试与自动化验证统计：返回质点总数、当前最大水平偏移量（米）及三片门帘下摆中心 X 偏移
---@return { panelCount: integer, totalParticles: integer, maxDisp: number, hemOffsetX: number[] }
function KitchenCurtain.GetDebugStats()
    local hemOffsetX = {} ---@type number[]
    for i, p in ipairs(panels_) do
        local sum = 0.0
        for c = 1, COLS do
            sum = sum + (p.x[Idx(c, ROWS)] - ROD_X)
        end
        hemOffsetX[i] = sum / COLS
    end
    return {
        panelCount = #panels_,
        totalParticles = #panels_ * VERTS_PER_PANEL,
        maxDisp = lastMaxDisp_,
        hemOffsetX = hemOffsetX,
    }
end

return KitchenCurtain
