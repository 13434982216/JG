-- 店外 C 方案：雨夜门前外摆区（高精度几何）
-- 沿用 HouseScene 的 PropBuilder 管线：所有零件按材质合并成少数 draw call，
-- 曲面统一用高分段参数化几何（24~32 段），硬表面件用倒角盒收棱边高光。
-- 坐标：店面在 -z，门前街面 y≈0（沥青地面顶面 -0.02），+z 是街道方向。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")

local Patio = {}

-- 街面基准（HouseScene 的 bkAsphalt 顶面 = -0.02）
local GY = -0.02
local FACADE_Z = 3.05
local FRONT = FACADE_Z + 0.64       -- 雨棚安装面
local AWNING_EAVE = FACADE_Z + 1.73 -- 雨棚前檐
local AWNING_Y = 3.62              -- 前檐下沿

-- ===== 通用几何工具 =====

---@param b PropBuilder
---@param mat string
---@param x number
---@param y number
---@param z number
---@param w number
---@param h number
---@param d number
---@param chamfer? number
local function Box(b, mat, x, y, z, w, h, d, chamfer)
    b:Add(mat, ChamferBoxGeometry(w, h, d, chamfer or 0.008):Translate(x, y, z))
end

---@param b PropBuilder
---@param mat string
---@param from Vector3
---@param to Vector3
---@param radius number
---@param sides? integer
local function Tube(b, mat, from, to, radius, sides)
    local dir = to - from
    local len = dir:Length()
    if len < 1e-4 then
        return
    end
    local mid = (from + to) * 0.5
    local rot = Quaternion(Vector3.UP, dir / len)
    b:Add(mat, CylinderGeometry(radius, radius, len, sides or 12)
        :ApplyQuaternion(rot):Translate(mid.x, mid.y, mid.z))
end

---@param b PropBuilder
---@param mat string
---@param geo ProceduralGeometry
---@param shadow? boolean
local function Geo(b, mat, geo, shadow)
    b:Add(mat, geo, { castShadows = shadow ~= false })
end

-- ===== 路灯：弯臂 + 六角锥灯罩 + 玻璃罩 + 灯泡 =====
---@param b PropBuilder
local function StreetLamp(b, x, z, yaw, mats)
    b:Push(Vector3(x, GY, z), Quaternion(yaw, Vector3.UP))
    -- 底座：三层退台 + 竖向凹槽柱身 + 法兰
    Geo(b, "iron", CylinderGeometry(0.20, 0.26, 0.12, 24):Translate(0, 0.06, 0))
    Geo(b, "iron", CylinderGeometry(0.135, 0.18, 0.28, 24):Translate(0, 0.26, 0))
    Geo(b, "iron", CylinderGeometry(0.075, 0.105, 3.55, 20):Translate(0, 2.15, 0))
    Geo(b, "brass", TorusGeometry(0.088, 0.012, 8, 24)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.44, 0))
    -- 弯臂：立柱顶到灯头的弧线（TubeGeometry 沿 Catmull-Rom 路径）
    Geo(b, "iron", TubeGeometry({
        Vector3(0, 3.90, 0), Vector3(0.16, 4.14, 0), Vector3(0.55, 4.26, 0),
        Vector3(0.96, 4.20, 0), Vector3(1.12, 3.98, 0),
    }, 32, 0.048, 12, false))
    -- 灯头：六角锥罩 + 环箍 + 半透玻璃锥 + 灯泡
    Geo(b, "iron", CylinderGeometry(0.06, 0.30, 0.26, 6):Translate(1.12, 3.84, 0))
    Geo(b, "brass", TorusGeometry(0.30, 0.014, 8, 6)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(1.12, 3.71, 0))
    Geo(b, "glassWarm", ConeGeometry(0.27, 0.34, 6):Translate(1.12, 3.52, 0), false)
    Geo(b, "bulbHot", SphereGeometry(0.085, 16, 12):Translate(1.12, 3.50, 0), false)
    Geo(b, "iron", ConeGeometry(0.075, 0.09, 12):Translate(1.12, 4.02, 0))
    b:Pop()
    -- 独立点光源（冷蓝街灯 / 暖黄复古灯由调用方决定）
    return mats
end

-- ===== 木栏杆花箱：围出外摆区 =====
---@param b PropBuilder
---@param x number
---@param z number
---@param w number  沿 x 长度
---@param alongX boolean true=沿 x，false=沿 z
local function PlanterRailing(b, x, z, w, alongX)
    b:Push(Vector3(x, GY, z), alongX and Quaternion.IDENTITY or Quaternion(90, Vector3.UP))
    local half = w * 0.5
    -- 木质箱体：底板 + 四壁 + 顶沿 + 竖板缝
    Box(b, "woodDark", 0, 0.035, 0, w, 0.07, 0.62, 0.006)
    for _, sz in ipairs({ -0.29, 0.29 }) do
        Box(b, "woodPlank", 0, 0.34, sz, w, 0.56, 0.055, 0.006)
        Box(b, "woodEdge", 0, 0.64, sz, w + 0.04, 0.045, 0.075, 0.008)
    end
    for _, sx in ipairs({ -half + 0.03, half - 0.03 }) do
        Box(b, "woodPlank", sx, 0.34, 0, 0.055, 0.56, 0.62, 0.006)
    end
    local n = math.max(1, math.floor(w / 0.28))
    for i = 1, n - 1 do
        local px = -half + i * w / n
        for _, sz in ipairs({ -0.316, 0.316 }) do
            Box(b, "woodEdge", px, 0.34, sz, 0.02, 0.52, 0.012, 0.003)
        end
    end
    -- 立柱 + 交叉 X 斜撑（栏杆主体）
    for _, sx in ipairs({ -half, half }) do
        Box(b, "woodPost", sx, 0.66, 0, 0.11, 0.98, 0.11, 0.01)
        Geo(b, "woodPost", SphereGeometry(0.072, 16, 12):Translate(sx, 1.18, 0))
    end
    Box(b, "woodRail", 0, 1.06, 0, w, 0.085, 0.085, 0.01)
    Box(b, "woodRail", 0, 0.80, 0, w, 0.055, 0.055, 0.006)
    for i = 0, math.max(0, math.floor(w / 1.1) - 1) do
        local seg = math.min(w / math.max(1, math.floor(w / 1.1)), 1.15)
        local cx = -half + seg * (i + 0.5)
        Tube(b, "woodRail", Vector3(cx - seg * 0.42, 0.84, 0),
            Vector3(cx + seg * 0.42, 1.02, 0), 0.018, 8)
        Tube(b, "woodRail", Vector3(cx - seg * 0.42, 1.02, 0),
            Vector3(cx + seg * 0.42, 0.84, 0), 0.018, 8)
    end
    -- 箱内泥土 + 灌木叶团（高分段球体 + 顶点色区分深浅）
    Box(b, "soil", 0, 0.60, 0, w - 0.10, 0.05, 0.50, 0.004)
    local rng = 20261221
    local function Rand()
        rng = rng * 48271 % 2147483647
        return rng / 2147483647
    end
    local count = math.floor(w / 0.19)
    for i = 0, count - 1 do
        local px = -half + 0.12 + i * (w - 0.24) / math.max(1, count - 1)
        local h = 0.18 + Rand() * 0.16
        local r = 0.13 + Rand() * 0.07
        local tint = 0.72 + Rand() * 0.28
        local leaf = (i % 3 == 0) and "foliageLight" or "foliage"
        b:Add(leaf, SphereGeometry(r, 14, 10)
            :Scale(1.0, 0.78, 0.86)
            :Translate(px, 0.66 + h, (Rand() - 0.5) * 0.22),
            { color = Color(tint, tint, tint, 1.0), castShadows = false })
        if i % 2 == 0 then
            b:Add("foliageLight", SphereGeometry(r * 0.62, 12, 8)
                :Translate(px + 0.07, 0.70 + h + 0.10, -0.08),
                { castShadows = false })
        end
    end
    b:Pop()
end

-- ===== 圆桌：木质桌面 + 独柱 + 四脚 + 桌上酒杯/小灯 =====
---@param b PropBuilder
local function RoundTable(b, x, z, withSetting)
    local topY = 0.75
    b:Push(Vector3(x, GY, z))
    Geo(b, "woodTable", CylinderGeometry(0.50, 0.50, 0.055, 32):Translate(0, topY, 0))
    Geo(b, "woodEdge", TorusGeometry(0.497, 0.012, 10, 32)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, topY + 0.02, 0))
    Geo(b, "woodDark", CylinderGeometry(0.44, 0.40, 0.09, 32):Translate(0, topY - 0.07, 0))
    Geo(b, "woodTable", CylinderGeometry(0.055, 0.075, 0.62, 20):Translate(0, 0.35, 0), false)
    for i = 0, 3 do
        local a = i * math.pi / 2
        local dx, dz = math.cos(a), math.sin(a)
        Tube(b, "woodDark", Vector3(0, 0.10, 0), Vector3(dx * 0.34, 0.045, dz * 0.34), 0.028, 10)
    end
    if withSetting then
        -- 啤酒杯：杯壁 + 琥珀酒液 + 泡沫顶（高分段圆柱/球）
        Geo(b, "glassClear", CylinderGeometry(0.038, 0.033, 0.15, 20)
            :Translate(0.17, topY + 0.105, -0.12), false)
        Geo(b, "beer", CylinderGeometry(0.034, 0.032, 0.10, 20)
            :Translate(0.17, topY + 0.085, -0.12), false)
        Geo(b, "foam", SphereGeometry(0.037, 14, 10):Scale(1.0, 0.35, 1.0)
            :Translate(0.17, topY + 0.155, -0.12), false)
        -- 桌上小灯：铜座 + 玻璃风罩 + 火苗
        Geo(b, "brass", CylinderGeometry(0.065, 0.075, 0.028, 20)
            :Translate(-0.16, topY + 0.042, 0.10))
        Geo(b, "glassWarm", CylinderGeometry(0.048, 0.055, 0.17, 20)
            :Translate(-0.16, topY + 0.14, 0.10), false)
        Geo(b, "bulbHot", SphereGeometry(0.024, 12, 10)
            :Translate(-0.16, topY + 0.13, 0.10), false)
        Geo(b, "brass", TorusGeometry(0.052, 0.008, 8, 20)
            :ApplyQuaternion(Quaternion(90, Vector3.RIGHT))
            :Translate(-0.16, topY + 0.225, 0.10), false)
    end
    b:Pop()
end

-- ===== 木椅：曲面椅背横档 + 四条腿 + 座板 =====
---@param b PropBuilder
local function Chair(b, x, z, yaw)
    b:Push(Vector3(x, GY, z), Quaternion(yaw, Vector3.UP))
    -- 座面
    Box(b, "woodChair", 0, 0.45, 0, 0.44, 0.045, 0.42, 0.012)
    for i = -1, 1 do
        Box(b, "woodEdge", 0, 0.475, i * 0.13, 0.42, 0.006, 0.012, 0.002)
    end
    -- 前后腿（微外撇）
    for _, sx in ipairs({ -0.18, 0.18 }) do
        for _, sz in ipairs({ -0.16, 0.16 }) do
            Tube(b, "woodDark", Vector3(sx, 0.44, sz),
                Vector3(sx * 1.18, 0.02, sz * 1.20), 0.022, 10)
        end
    end
    -- 椅背立柱 + 三条弧形横档
    for _, sx in ipairs({ -0.18, 0.18 }) do
        Tube(b, "woodChair", Vector3(sx, 0.46, -0.17), Vector3(sx, 0.94, -0.24), 0.024, 10)
    end
    for i = 0, 2 do
        local y = 0.62 + i * 0.13
        Geo(b, "woodChair", TubeGeometry({
            Vector3(-0.18, y, -0.19 - i * 0.025),
            Vector3(0, y + 0.012, -0.225 - i * 0.025),
            Vector3(0.18, y, -0.19 - i * 0.025),
        }, 12, 0.017, 10, false))
    end
    b:Pop()
end

-- ===== 立式取暖炉：不锈钢柱 + 圆盘底 + 蘑菇形反射罩 + 发热网 =====
---@param b PropBuilder
local function PatioHeater(b, x, z)
    b:Push(Vector3(x, GY, z))
    Geo(b, "steel", CylinderGeometry(0.27, 0.30, 0.055, 28):Translate(0, 0.028, 0))
    Geo(b, "steel", CylinderGeometry(0.20, 0.24, 0.09, 28):Translate(0, 0.10, 0))
    Geo(b, "steel", CylinderGeometry(0.062, 0.075, 1.72, 24):Translate(0, 0.99, 0))
    Geo(b, "brass", TorusGeometry(0.068, 0.008, 8, 24)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 1.70, 0))
    -- 发热头：柱形燃烧网 + 上下环
    Geo(b, "heaterGlow", CylinderGeometry(0.115, 0.115, 0.22, 24)
        :Translate(0, 1.94, 0), false)
    Geo(b, "steel", CylinderGeometry(0.125, 0.125, 0.025, 24):Translate(0, 2.06, 0))
    Geo(b, "steel", CylinderGeometry(0.125, 0.125, 0.025, 24):Translate(0, 1.82, 0))
    for i = 0, 11 do
        local a = i * math.pi / 6
        Geo(b, "steel", CylinderGeometry(0.007, 0.007, 0.24, 6)
            :Translate(math.cos(a) * 0.119, 1.94, math.sin(a) * 0.119), false)
    end
    -- 蘑菇反射罩（车削剖面，32 段）
    Geo(b, "steel", LatheGeometry({
        Vector2(0.075, 0.0), Vector2(0.16, 0.045), Vector2(0.34, 0.135),
        Vector2(0.52, 0.20), Vector2(0.53, 0.225), Vector2(0.50, 0.225),
        Vector2(0.32, 0.155), Vector2(0.14, 0.065), Vector2(0.075, 0.03),
    }, 32):Translate(0, 2.14, 0))
    Geo(b, "steel", CylinderGeometry(0.032, 0.032, 0.12, 16):Translate(0, 2.40, 0))
    Geo(b, "brass", SphereGeometry(0.045, 16, 12):Translate(0, 2.47, 0))
    b:Pop()
end

-- ===== 复古落地弯灯：圆盘底 + 细杆 + 弯钩 + 锥形灯罩 =====
---@param b PropBuilder
local function FloorLamp(b, x, z)
    b:Push(Vector3(x, GY, z))
    Geo(b, "iron", CylinderGeometry(0.19, 0.22, 0.045, 24):Translate(0, 0.025, 0))
    Geo(b, "iron", CylinderGeometry(0.025, 0.032, 2.12, 16):Translate(0, 1.09, 0))
    Geo(b, "brass", TorusGeometry(0.033, 0.008, 8, 16)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.16, 0))
    Geo(b, "iron", TubeGeometry({
        Vector3(0, 2.14, 0), Vector3(0.05, 2.36, 0), Vector3(0.20, 2.46, 0),
        Vector3(0.42, 2.40, 0), Vector3(0.46, 2.20, 0),
    }, 24, 0.021, 10, false))
    Geo(b, "iron", ConeGeometry(0.28, 0.24, 24):Translate(0.46, 2.06, 0))
    Geo(b, "brass", TorusGeometry(0.275, 0.012, 8, 24)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0.46, 1.945, 0))
    Geo(b, "bulbHot", SphereGeometry(0.065, 16, 12):Translate(0.46, 1.94, 0), false)
    b:Pop()
end

-- ===== A 字菜单立牌：木框 + 黑板 + 后撑 =====
---@param b PropBuilder
---@param x number
---@param z number
---@param yaw number
---@param atlas DecalAtlas
---@param glowMat Material
local function MenuBoard(b, x, z, yaw, atlas, glowMat)
    b:Push(Vector3(x, GY, z), Quaternion(yaw, Vector3.UP))
    -- 板体略微后仰
    b:Push(Vector3(0, 0, 0), Quaternion(8, Vector3.RIGHT))
    Box(b, "woodFrame", 0, 0.63, 0, 0.78, 1.14, 0.045, 0.008)
    Box(b, "chalk", 0, 0.63, 0.026, 0.70, 1.06, 0.008, 0.002)
    for _, sx in ipairs({ -0.375, 0.375 }) do
        Box(b, "woodEdge", sx, 0.63, 0.035, 0.055, 1.16, 0.055, 0.008)
    end
    for _, sy in ipairs({ 0.09, 1.17 }) do
        Box(b, "woodEdge", 0, sy, 0.035, 0.80, 0.055, 0.055, 0.008)
    end
    -- 黑板贴花（发光材质，UV 由 atlas 映射到 ext_board）；PlaneGeometry 默认朝 -Z，转到朝街面 +Z
    Geo(b, "neonBoard", atlas:MapUV(atlas:Plane("ext_board", 0.98), "ext_board")
        :ApplyQuaternion(Quaternion(180, Vector3.UP))
        :Translate(0, 0.63, 0.037), false)
    b:Pop()
    b:Pop()
    -- 后撑与横档
    Tube(b, "woodFrame", Vector3(x, GY + 1.08, z - 0.06),
        Vector3(x, GY + 0.02, z - 0.55), 0.026, 10)
    return glowMat
end

-- ===== 雨棚下暖光串灯：横拉电缆 + 灯泡 + 灯座 =====
---@param b PropBuilder
local function StringLights(b)
    ---@param x1 number
    ---@param z1 number
    ---@param x2 number
    ---@param z2 number
    ---@param count integer
    ---@param sag number
    local function Strand(x1, z1, x2, z2, count, sag)
        local points = {}
        for i = 0, count do
            local t = i / count
            local x = x1 + (x2 - x1) * t
            local z = z1 + (z2 - z1) * t
            local y = AWNING_Y + 0.10 - sag * 4 * t * (1 - t)
            points[#points + 1] = Vector3(x, y, z)
        end
        Geo(b, "cable", TubeGeometry(points, count * 6, 0.006, 6, false), false)
        for i = 0, count do
            local t = i / count
            local x = x1 + (x2 - x1) * t
            local z = z1 + (z2 - z1) * t
            local y = AWNING_Y + 0.10 - sag * 4 * t * (1 - t)
            Geo(b, "brass", CylinderGeometry(0.019, 0.019, 0.045, 10)
                :Translate(x, y - 0.035, z), false)
            Geo(b, "bulbWarm", SphereGeometry(0.032, 12, 10)
                :Scale(1.0, 1.20, 1.0):Translate(x, y - 0.095, z), false)
        end
    end
    -- 雨棚前檐横向两道 + 沿店面纵深三道
    Strand(-6.5, AWNING_EAVE - 0.06, 6.5, AWNING_EAVE - 0.06, 16, 0.10)
    Strand(-6.5, FRONT + 0.55, 6.5, FRONT + 0.55, 16, 0.10)
    for _, x in ipairs({ -4.4, 0.0, 4.4 }) do
        Strand(x, FRONT + 0.55, x, AWNING_EAVE - 0.06, 5, 0.07)
    end
end

-- ===== 地面：湿石板人行道 + 路沿 + 沥青马路 + 水洼 =====
---@param b PropBuilder
local function WetPavement(b)
    -- 门前人行道（比现有沥青略高，压掉原有水洼的边界感）
    Box(b, "paving", 0, GY + 0.035, 8.55, 22.0, 0.07, 8.1, 0.004)
    -- 石板缝：细窄深色条（横纵交错，避免大面平铺感）
    for i = -8, 8 do
        Box(b, "grout", i * 1.3, GY + 0.072, 8.55, 0.016, 0.006, 8.05, 0.002)
    end
    for j = 0, 6 do
        local z = 4.65 + j * 1.3
        Box(b, "grout", (j % 2 == 0) and 0 or 0.65, GY + 0.072, z,
            21.9, 0.006, 0.016, 0.002)
    end
    -- 路沿石：一整条 + 分段缝
    Box(b, "curb", 0, GY + 0.10, 12.62, 23.0, 0.20, 0.22, 0.012)
    for i = -10, 10 do
        Box(b, "grout", i * 1.1, GY + 0.20, 12.62, 0.012, 0.006, 0.22, 0.002)
    end
    -- 水洼：极薄的镜面感椭圆（低粗糙度），沿灯光方向拉长
    for i, p in ipairs({
        { -3.2, 6.6, 1.15, 0.42 }, { 2.6, 7.0, 0.95, 0.38 },
        { -6.4, 9.7, 1.35, 0.50 }, { 5.4, 9.4, 1.20, 0.44 },
        { 0.4, 10.9, 1.60, 0.52 }, { -1.9, 13.4, 1.30, 0.46 },
        { 7.8, 12.8, 1.45, 0.48 }, { -8.6, 12.1, 1.10, 0.40 },
    }) do
        Geo(b, "puddle", SphereGeometry(1.0, 32, 16)
            :Scale(p[3], 0.006, p[4])
            :Translate(p[1], GY + 0.075, p[2]), false)
    end
end

-- ===== 雨棚支架 + 侧墙装饰（壁灯、落水管、招牌灯箱）=====
---@param b PropBuilder
local function AwningAndFacade(b)
    -- 雨棚下斜撑（两侧各一组）
    for _, sx in ipairs({ -6.35, 6.35 }) do
        Tube(b, "iron", Vector3(sx, 3.86, FRONT + 0.10),
            Vector3(sx, AWNING_Y - 0.14, AWNING_EAVE - 0.10), 0.024, 10)
    end
    -- 正立面两盏壁灯：底板 + 弯臂 + 六角灯罩 + 暖玻璃
    for _, sx in ipairs({ -5.95, 5.95 }) do
        Box(b, "iron", sx, 2.62, FACADE_Z + 0.42, 0.16, 0.34, 0.06, 0.01)
        Tube(b, "iron", Vector3(sx, 2.62, FACADE_Z + 0.45),
            Vector3(sx, 2.62, FACADE_Z + 0.78), 0.018, 8)
        Geo(b, "iron", CylinderGeometry(0.065, 0.13, 0.20, 6)
            :Translate(sx, 2.72, FACADE_Z + 0.78))
        Geo(b, "glassWarm", CylinderGeometry(0.10, 0.12, 0.22, 6)
            :Translate(sx, 2.60, FACADE_Z + 0.78), false)
        Geo(b, "bulbHot", SphereGeometry(0.045, 12, 10)
            :Translate(sx, 2.60, FACADE_Z + 0.78), false)
        Geo(b, "brass", TorusGeometry(0.125, 0.01, 8, 6)
            :ApplyQuaternion(Quaternion(90, Vector3.RIGHT))
            :Translate(sx, 2.49, FACADE_Z + 0.78), false)
    end
end

-- ===== 组装 =====
---@param scene Scene
---@param extAtlas DecalAtlas 外部灯箱/菜单贴花图集（由调用方创建）
function Patio.Build(scene, extAtlas)
    local materials = {
        -- 程序化 PBR 贴图材质（按米平铺，倒角盒 UV 本来就是米制）
        paving = TextureBaker.CreateMaterial("concrete_dirty",
            { color = Color(0.30, 0.31, 0.36, 1.0), roughnessScale = 0.52, detile = true }),
        woodPlank = TextureBaker.CreateMaterial("wood_dark",
            { color = Color(0.44, 0.29, 0.17, 1.0) }),
        woodDark = TextureBaker.CreateMaterial("wood_dark",
            { color = Color(0.30, 0.20, 0.12, 1.0) }),
        woodTable = TextureBaker.CreateMaterial("wood_dark",
            { color = Color(0.40, 0.26, 0.15, 1.0), roughnessScale = 0.72 }),
        woodChair = TextureBaker.CreateMaterial("wood_dark",
            { color = Color(0.36, 0.23, 0.14, 1.0) }),
        woodFrame = TextureBaker.CreateMaterial("wood_pallet",
            { color = Color(0.52, 0.34, 0.19, 1.0) }),
        steel = TextureBaker.CreateMaterial("steel_bare", { roughnessScale = 0.72 }),
        iron = TextureBaker.CreateMaterial("gunmetal", {}),
        brass = TextureBaker.CreateMaterial("brass", {}),
    }

    ---@param name string
    ---@param color Color
    ---@param roughness number
    ---@param metallic? number
    ---@param emissive? Color
    ---@param transparent? boolean
    local function Solid(name, color, roughness, metallic, emissive, transparent)
        local m = Material:new()
        m:SetTechnique(0, cache:GetResource("Technique", transparent
            and "Techniques/PBR/PBRNoTextureAlpha.xml" or "Techniques/PBR/PBRNoTexture.xml"))
        m:SetShaderParameter("MatDiffColor", Variant(color))
        m:SetShaderParameter("MatSpecColor", Variant(Color(0.42, 0.42, 0.48, 1.0)))
        m:SetShaderParameter("Metallic", Variant(metallic or 0.0))
        m:SetShaderParameter("Roughness", Variant(roughness))
        if emissive ~= nil then
            m:SetShaderParameter("MatEmissiveColor", Variant(emissive))
        end
        materials[name] = m
    end

    Solid("woodEdge", Color(0.20, 0.13, 0.075, 1.0), 0.62)
    Solid("woodPost", Color(0.16, 0.10, 0.06, 1.0), 0.68)
    Solid("woodRail", Color(0.26, 0.16, 0.09, 1.0), 0.60)
    Solid("soil", Color(0.055, 0.040, 0.028, 1.0), 0.95)
    Solid("foliage", Color(0.075, 0.20, 0.075, 1.0), 0.88)
    Solid("foliageLight", Color(0.17, 0.30, 0.09, 1.0), 0.86)
    Solid("grout", Color(0.045, 0.048, 0.058, 1.0), 0.92)
    Solid("curb", Color(0.26, 0.26, 0.29, 1.0), 0.78)
    Solid("puddle", Color(0.035, 0.055, 0.085, 1.0), 0.055, 0.18)
    Solid("bulbWarm", Color(1.0, 0.72, 0.32, 1.0), 0.30, 0.0,
        Color(3.4, 1.75, 0.42, 1.0))
    Solid("bulbHot", Color(1.0, 0.64, 0.26, 1.0), 0.28, 0.0,
        Color(5.0, 2.2, 0.55, 1.0))
    Solid("heaterGlow", Color(1.0, 0.30, 0.06, 1.0), 0.50, 0.0,
        Color(2.8, 0.55, 0.08, 1.0))
    Solid("glassWarm", Color(1.0, 0.62, 0.28, 0.32), 0.16, 0.0,
        Color(0.9, 0.40, 0.10, 1.0), true)
    Solid("glassClear", Color(0.70, 0.78, 0.80, 0.22), 0.06, 0.0, nil, true)
    Solid("beer", Color(0.85, 0.42, 0.06, 0.90), 0.18, 0.0, nil, true)
    Solid("foam", Color(0.96, 0.95, 0.88, 1.0), 0.80)
    Solid("chalk", Color(0.045, 0.055, 0.058, 1.0), 0.92)
    Solid("cable", Color(0.025, 0.025, 0.030, 1.0), 0.80)

    -- 发光贴花材质：与 DecalAtlas 共享图集与条目表，字/图案直接进 EMISSION
    local neon = Material:new()
    if neon:SetSurfaceShader("Shaders/BLGL/NeonDecal.shader") then
        local shared = extAtlas:CreateSharedMaterial()
        neon:SetSurfaceTexture("atlas", shared:GetSurfaceTexture("atlas"))
        neon:SetSurfaceTexture("entry_table", shared:GetSurfaceTexture("entry_table"))
        neon:SetShaderParameter("atlas_size", Variant(Vector2(2048, 2048)))
        neon:SetShaderParameter("glow", Variant(2.2))
        neon:SetDepthBias(BiasParameters(-0.00001, -1.0))
        materials["neonBoard"] = neon
    else
        materials["neonBoard"] = extAtlas:CreateMaterial("ext_board")
    end

    local b = PropBuilder.new()
    WetPavement(b)
    StringLights(b)
    AwningAndFacade(b)

    -- 外摆区围合：正面三段栏杆花箱（中间留 1.6 m 出入口）
    PlanterRailing(b, -3.95, 8.35, 4.5, true)
    PlanterRailing(b, 3.95, 8.35, 4.5, true)
    -- 两侧短边（沿 z）
    PlanterRailing(b, -6.25, 6.75, 2.9, false)
    PlanterRailing(b, 6.25, 6.75, 2.9, false)

    -- 两张圆桌 + 六把木椅（朝向桌心）
    RoundTable(b, -3.20, 5.95, true)
    for i = 0, 3 do
        local a = i * math.pi / 2 + math.pi / 4
        Chair(b, -3.20 + math.cos(a) * 0.82, 5.95 + math.sin(a) * 0.82,
            math.deg(a) + 180)
    end
    RoundTable(b, 3.25, 6.05, true)
    for i = 0, 3 do
        local a = i * math.pi / 2 + math.pi / 4
        Chair(b, 3.25 + math.cos(a) * 0.82, 6.05 + math.sin(a) * 0.82,
            math.deg(a) + 180)
    end

    -- 取暖炉、落地弯灯、门口菜单牌与灯笼
    PatioHeater(b, 0.0, 6.30)
    FloorLamp(b, -5.05, 6.05)
    MenuBoard(b, 2.10, 4.55, -18, extAtlas, materials["neonBoard"])
    -- 复古路灯（街面左右各一）
    StreetLamp(b, -9.6, 12.9, 20, materials)
    StreetLamp(b, 9.8, 12.9, -20, materials)

    local root = scene:CreateChild("PatioExterior")
    PropBuilder.Attach(root, b:Build({ grime = { seed = 21 } }), materials)

    -- 少量叙事性点光源（不开阴影，避免视角切换闪烁）
    ---@param name string
    ---@param pos Vector3
    ---@param color Color
    ---@param brightness number
    ---@param range number
    local function Light(name, pos, color, brightness, range)
        local n = root:CreateChild(name)
        n.position = pos
        local l = n:CreateComponent("Light")
        l.lightType = LIGHT_POINT
        l.color = color
        l.brightness = brightness
        l.range = range
        l.castShadows = false
    end
    Light("PatioHeaterGlow", Vector3(0.0, 1.90, 6.30),
        Color(1.0, 0.42, 0.14, 1.0), 7.0, 5.5)
    Light("PatioFloorLamp", Vector3(-4.60, 2.00, 6.05),
        Color(1.0, 0.60, 0.28, 1.0), 5.0, 5.0)
    Light("PatioLampWest", Vector3(-8.65, 3.50, 12.9),
        Color(1.0, 0.66, 0.32, 1.0), 7.5, 11.0)
    Light("PatioLampEast", Vector3(8.85, 3.50, 12.9),
        Color(0.48, 0.66, 1.0, 1.0), 6.0, 11.0)
    Light("PatioTableWarm", Vector3(-3.20, 1.05, 5.95),
        Color(1.0, 0.56, 0.22, 1.0), 2.6, 3.2)
    Light("PatioTableWarm2", Vector3(3.25, 1.05, 6.05),
        Color(1.0, 0.56, 0.22, 1.0), 2.6, 3.2)

    print("[Patio] 店外 C 方案高精度外摆区已搭建")
    return root
end

return Patio
