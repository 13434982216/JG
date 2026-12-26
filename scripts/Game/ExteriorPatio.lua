-- 店外 C 方案：雨夜门前外摆区（高精度几何）
-- 沿用 HouseScene 的 PropBuilder 管线：所有零件按材质合并成少数 draw call，
-- 曲面统一用高分段参数化几何（24~32 段），硬表面件用倒角盒收棱边高光。
-- 坐标：店面在 -z，门前街面 y≈0（沥青地面顶面 -0.02），+z 是街道方向。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")

local Patio = {}

---@type Material|nil
local puddleMat_
---@type table<string, Material>|nil
local patioMats_
---@type Node|nil
local umbrellaWestNode_
---@type Node|nil
local umbrellaEastNode_
---@type Node|nil
local umbrellaWestSlotNode_
---@type Node|nil
local umbrellaEastSlotNode_
---@type Node|nil
local awningStringsNode_
---@type Node|nil
local menuBoardNode_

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

-- ===== 穿桌式八角庭院雨伞（方案 A：复古酒红 × 暖米白 8 片相间双层透气伞） =====
-- 含八角铸铁压重底座、桌心黄铜护圈、木伞杆与手摇盒、8 根内伞骨与撑杆、
-- 伞骨暖光小灯串、双层防风透气帽与黄铜葫芦顶饰；主伞半径 1.14 m，伞檐底高 2.08 m。
---@param b PropBuilder
---@param x number
---@param z number
---@param yawDeg? number 轻微旋转错开两把伞的条纹相位
local function PatioUmbrella(b, x, z, yawDeg)
    local R = 1.14
    local EAVE_Y = 2.22        -- 主伞外角高度
    local VALANCE_H = 0.135    -- 伞沿垂边高度（底沿离地 2.085 m，成人站立不碰头）
    local VENT_Y = 2.60        -- 主伞顶部透气口高度
    local CAP_TOP_Y = 2.75     -- 顶部双层透气小伞帽顶点

    b:Push(Vector3(x, GY, z), Quaternion(yawDeg or 0, Vector3.UP))

    -- 1. 桌下八角铸铁压重底座 + 锁紧立套 + 黄铜旋钮
    Geo(b, "iron", CylinderGeometry(0.22, 0.26, 0.05, 8):Translate(0, 0.025, 0))
    Geo(b, "iron", CylinderGeometry(0.16, 0.20, 0.035, 8):Translate(0, 0.065, 0))
    Geo(b, "iron", CylinderGeometry(0.044, 0.050, 0.16, 16):Translate(0, 0.15, 0))
    Geo(b, "brass", TorusGeometry(0.046, 0.006, 8, 20)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.225, 0))
    Tube(b, "brass", Vector3(0.04, 0.17, 0), Vector3(0.088, 0.17, 0), 0.009, 8)
    Geo(b, "brass", SphereGeometry(0.014, 10, 8):Translate(0.092, 0.17, 0))

    -- 2. 穿桌木伞杆 + 桌心黄铜护圈 + 中段手摇收伞盒
    Geo(b, "woodDark", CylinderGeometry(0.024, 0.026, 2.58, 16):Translate(0, 1.44, 0))
    -- 桌心黄铜防磨护圈（贴在圆桌顶面 y=0.778 处）
    Geo(b, "brass", CylinderGeometry(0.040, 0.044, 0.016, 20):Translate(0, 0.780, 0))
    Geo(b, "brass", TorusGeometry(0.036, 0.007, 8, 20)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.788, 0))
    -- 中段黄铜接箍
    Geo(b, "brass", CylinderGeometry(0.029, 0.029, 0.065, 16):Translate(0, 1.56, 0))
    -- 复古手摇收伞齿轮盒与小摇把
    Box(b, "iron", 0.034, 1.34, 0, 0.055, 0.11, 0.052, 0.008)
    Tube(b, "brass", Vector3(0.055, 1.34, 0), Vector3(0.115, 1.34, 0.02), 0.007, 8)
    Tube(b, "woodChair", Vector3(0.115, 1.34, 0.02), Vector3(0.115, 1.26, 0.02), 0.011, 10)

    -- 3. 伞内结构：顶盘 + 下滑套环 + 8 根木伞骨 + 8 根斜撑 + 伞骨暖光微灯串
    Geo(b, "woodDark", CylinderGeometry(0.060, 0.055, 0.045, 16):Translate(0, 2.66, 0))
    Geo(b, "woodDark", CylinderGeometry(0.052, 0.052, 0.065, 16):Translate(0, 2.04, 0))
    Geo(b, "brass", TorusGeometry(0.054, 0.007, 8, 16)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 2.04, 0))

    -- 4. 八角双层透气伞面（8 片复古酒红 × 暖米白相间，闭合双面剖面，内外皆实体）
    -- 主伞面剖面：外表面（透气口→中拱→外檐→13.5cm 垂边）→ 内表面回折（厚 1.0cm），无单面背面穿帮
    local mainProfile = {
        Vector2(0.28, VENT_Y - 0.008),
        Vector2(0.28, VENT_Y),
        Vector2(0.56, 2.52),
        Vector2(0.88, 2.39),
        Vector2(R,    EAVE_Y),
        Vector2(R + 0.005, EAVE_Y - VALANCE_H),
        Vector2(R - 0.006, EAVE_Y - VALANCE_H),
        Vector2(R - 0.010, EAVE_Y - 0.008),
        Vector2(0.87, 2.380),
        Vector2(0.55, 2.510),
        Vector2(0.28, VENT_Y - 0.008),
    }
    -- 伞沿底部滚边条（高 1.6 cm，复古反色精致收边）
    local trimProfile = {
        Vector2(R - 0.008, EAVE_Y - VALANCE_H - 0.016),
        Vector2(R + 0.007, EAVE_Y - VALANCE_H - 0.016),
        Vector2(R + 0.007, EAVE_Y - VALANCE_H + 0.002),
        Vector2(R - 0.008, EAVE_Y - VALANCE_H + 0.002),
        Vector2(R - 0.008, EAVE_Y - VALANCE_H - 0.016),
    }
    -- 顶部双层防风透气小伞帽（覆盖半径 0.42 m，高出主伞透气口 5 cm 形成真实通风缝）
    local capProfile = {
        Vector2(0.020, CAP_TOP_Y - 0.010),
        Vector2(0.020, CAP_TOP_Y),
        Vector2(0.22,  2.705),
        Vector2(0.42,  2.625),
        Vector2(0.425, 2.585),
        Vector2(0.414, 2.585),
        Vector2(0.410, 2.617),
        Vector2(0.215, 2.695),
        Vector2(0.020, CAP_TOP_Y - 0.010),
    }

    local stepRad = math.pi / 4.0
    for i = 0, 7 do
        local isRed = (i % 2 == 0)
        local goreMat = isRed and "umbrellaRed" or "umbrellaCream"
        local trimMat = isRed and "umbrellaCream" or "umbrellaRed"
        local q = Quaternion(i * 45.0, Vector3.UP)

        -- 主八角伞楔片 + 垂边滚条 + 顶部透气小帽楔片
        Geo(b, goreMat, LatheGeometry(mainProfile, 1, 0.0, stepRad):ApplyQuaternion(q))
        Geo(b, trimMat, LatheGeometry(trimProfile, 1, 0.0, stepRad):ApplyQuaternion(q), false)
        Geo(b, goreMat, LatheGeometry(capProfile, 1, 0.0, stepRad):ApplyQuaternion(q))

        -- 内伞骨与斜撑（沿每片楔片接缝棱角布置：LatheGeometry phi=0 落在 +Z 棱上）
        b:Push(Vector3(0, 0, 0), q)
        -- 上段主伞骨（顶盘 → 中拱 → 外檐）
        Tube(b, "woodChair", Vector3(0, 2.65, 0.04), Vector3(0, 2.50, 0.54), 0.011, 8)
        Tube(b, "woodChair", Vector3(0, 2.50, 0.54), Vector3(0, EAVE_Y - 0.015, R - 0.03), 0.010, 8)
        -- 下段斜撑（下滑套 → 主伞骨中段）
        Tube(b, "woodChair", Vector3(0, 2.05, 0.04), Vector3(0, 2.49, 0.53), 0.009, 8)
        -- 伞骨底部 3 颗暖光小灯珠（每伞 24 颗，雨夜里伞下像温暖灯笼）
        for _, lp in ipairs({
            { 0.36, 2.535 }, { 0.68, 2.415 }, { 0.96, 2.275 },
        }) do
            Geo(b, "bulbWarm", SphereGeometry(0.014, 10, 8)
                :Translate(0, lp[2], lp[1]), false)
        end
        b:Pop()
    end

    -- 5. 伞顶车削黄铜葫芦顶饰
    Geo(b, "brass", CylinderGeometry(0.038, 0.052, 0.025, 16):Translate(0, CAP_TOP_Y + 0.010, 0))
    Geo(b, "brass", CylinderGeometry(0.018, 0.032, 0.055, 16):Translate(0, CAP_TOP_Y + 0.048, 0))
    Geo(b, "brass", SphereGeometry(0.030, 16, 12):Translate(0, CAP_TOP_Y + 0.095, 0))
    Geo(b, "brass", ConeGeometry(0.016, 0.035, 14):Translate(0, CAP_TOP_Y + 0.135, 0))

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

-- ===== 地面：环屋人行道 + 日式窄马路（围绕房子一圈）+ 路面标线 + 水洼 =====
-- 建材：人行道 concrete_dirty 提亮 + 浅灰路缘石；马路用深色湿沥青（低粗糙度吃 SSR 倒影）。
-- 尺寸：建筑外沿 x∈[-6.6,6.6]、z∈[-10.3,3.7]；人行道外沿 x∈[-8.6,8.6]、z∈[-11.4,10.6]；
-- 马路右/左/后三侧宽 5 m，正面（门前）在 z∈[10.6,12.7] 为机动车道，对面人行道 z∈[12.7,13.9]。
---@param b PropBuilder
---@param atlas DecalAtlas
local function WetPavement(b, atlas)
    local SW_MID_X = 3.9
    local SW_MID_Z = 3.9
    -- 人行道板：正面 + 背面 + 左右两侧，拼成完整环（每块 0.14 厚，顶面 0.05）
    Box(b, "paving", 0, 0.05 - 0.07, 7.30, 17.2, 0.14, 6.6, 0.006)    -- 正面 z 4.0..10.6
    Box(b, "paving", 0, 0.05 - 0.07, -7.70, 17.2, 0.14, 7.4, 0.006)   -- 背面 z -11.4..-4.0
    Box(b, "paving", -7.60, 0.05 - 0.07, -0.10, 2.0, 0.14, 8.0, 0.006) -- 左侧 x -8.6..-6.6
    Box(b, "paving", 7.60, 0.05 - 0.07, -0.10, 2.0, 0.14, 8.0, 0.006)  -- 右侧 x 6.6..8.6
    -- 地面找平填充（建筑下方及人行道内侧，避免拼接处漏底）
    Box(b, "paving", 0, 0.05 - 0.075, 0.0, 13.2, 0.14, 8.0, 0.004)
    -- 路缘石：沿人行道外缘一圈（每段比人行道外扩 0.12，顶面高 0.09）
    local CURB_Y = 0.045
    Box(b, "curb", 0, CURB_Y, 10.66, 17.4, 0.11, 0.16, 0.012)
    Box(b, "curb", 0, CURB_Y, -11.46, 17.4, 0.11, 0.16, 0.012)
    Box(b, "curb", -8.66, CURB_Y, 0.0, 0.16, 0.11, 11.2, 0.012)
    Box(b, "curb", 8.66, CURB_Y, 0.0, 0.16, 0.11, 11.2, 0.012)
    -- 路缘分段缝
    for i = -8, 8 do
        Box(b, "grout", i * 1.05, CURB_Y + 0.058, 10.66, 0.014, 0.006, 0.16, 0.002)
        Box(b, "grout", i * 1.05, CURB_Y + 0.058, -11.46, 0.014, 0.006, 0.16, 0.002)
    end
    for j = -5, 5 do
        Box(b, "grout", -8.66, CURB_Y + 0.058, j * 1.05, 0.16, 0.006, 0.014, 0.002)
        Box(b, "grout", 8.66, CURB_Y + 0.058, j * 1.05, 0.16, 0.006, 0.014, 0.002)
    end
    -- 人行道石板缝
    for i = -6, 6 do
        Box(b, "grout", i * 1.35, 0.054, 7.30, 0.014, 0.004, 6.4, 0.002)
        Box(b, "grout", i * 1.35, 0.054, -7.70, 0.014, 0.004, 6.8, 0.002)
    end
    for j = 0, 4 do
        Box(b, "grout", 0, 0.054, 4.6 + j * 1.3, 16.8, 0.004, 0.014, 0.002)
        Box(b, "grout", 0, 0.054, -10.0 + j * 1.3, 16.8, 0.004, 0.014, 0.002)
    end

    -- 沥青路面：环绕建筑一周（正面/背面/左右两侧贯通接角，略高于原地基防 z-fighting）
    local ROAD_TOP = GY + 0.006
    -- 正面主路 z 10.7..16.1、背面 z -17.5..-11.4、左右两侧贯通 z -11.4..10.7
    Box(b, "road", 0, ROAD_TOP - 0.015, 13.40, 30.0, 0.03, 5.4, 0.004)
    Box(b, "road", 0, ROAD_TOP - 0.015, -14.45, 30.0, 0.03, 6.1, 0.004)
    Box(b, "road", -11.65, ROAD_TOP - 0.015, -0.35, 6.7, 0.03, 22.1, 0.004)
    Box(b, "road", 11.65, ROAD_TOP - 0.015, -0.35, 6.7, 0.03, 22.1, 0.004)
    -- 对面人行道（正面路南侧，远景缓冲）
    Box(b, "paving", 0, 0.05 - 0.07, 17.15, 30.0, 0.14, 2.3, 0.006)
    Box(b, "curb", 0, CURB_Y, 16.02, 30.0, 0.11, 0.16, 0.012)

    -- 路面标线（白色薄片，略高于路面防 z-fighting）
    local MARK_Y = ROAD_TOP + 0.004
    -- 路肩白实线：沿四段马路的内侧与外侧
    Box(b, "roadPaint", 0, MARK_Y, 11.66, 29.6, 0.004, 0.14, 0.001)
    Box(b, "roadPaint", 0, MARK_Y, 15.10, 29.6, 0.004, 0.14, 0.001)
    Box(b, "roadPaint", 0, MARK_Y, -12.30, 29.6, 0.004, 0.14, 0.001)
    Box(b, "roadPaint", 0, MARK_Y, -16.00, 29.6, 0.004, 0.14, 0.001)
    for _, sx in ipairs({ -9.02, -14.10, 14.10 }) do
        Box(b, "roadPaint", sx, MARK_Y, -0.25, 0.14, 0.004, 11.8, 0.001)
    end
    -- 右侧内路肩线在厨房附楼（z<-4.1）一段被附楼台基占掉，只画到附楼前缘
    Box(b, "roadPaint", 9.02, MARK_Y, 0.925, 0.14, 0.004, 9.45, 0.001)
    -- 正面主路中央虚线
    for i = -9, 9 do
        Box(b, "roadPaint", i * 1.55, MARK_Y, 13.38, 0.85, 0.004, 0.13, 0.001)
    end
    -- 侧面与背面中央虚线（右侧靠厨房附楼一段从 z=-3.75 起画）
    for j = -5, 5 do
        Box(b, "roadPaint", -11.56, MARK_Y, j * 1.25, 0.13, 0.004, 0.70, 0.001)
    end
    for j = -3, 5 do
        Box(b, "roadPaint", 11.56, MARK_Y, j * 1.25, 0.13, 0.004, 0.70, 0.001)
    end
    for i = -7, 7 do
        Box(b, "roadPaint", i * 1.65, MARK_Y, -14.15, 0.80, 0.004, 0.13, 0.001)
    end

    -- 斑马线：门前横向过街（x∈[-1.6,1.6]）+ 左右支路路口
    for _, zc in ipairs({ 11.55, 12.35, 13.15, 13.95, 14.75 }) do
        Box(b, "roadPaint", 0.0, MARK_Y + 0.001, zc, 3.2, 0.004, 0.50, 0.001)
    end
    for _, xc in ipairs({ -10.2, -11.0, -11.8, -12.6, -13.4 }) do
        Box(b, "roadPaint", xc, MARK_Y + 0.001, 11.45, 0.50, 0.004, 1.6, 0.001)
        Box(b, "roadPaint", xc, MARK_Y + 0.001, -12.35, 0.50, 0.004, 1.6, 0.001)
    end
    for _, xc in ipairs({ 10.2, 11.0, 11.8, 12.6, 13.4 }) do
        Box(b, "roadPaint", xc, MARK_Y + 0.001, 11.45, 0.50, 0.004, 1.6, 0.001)
        Box(b, "roadPaint", xc, MARK_Y + 0.001, -12.35, 0.50, 0.004, 1.6, 0.001)
    end

    -- 菱形人行横道预告标线（日语“◇”样式，斜放的长条叠成空心菱形）
    ---@param cx number
    ---@param cz number
    local function Diamond(cx, cz)
        for _, a in ipairs({ 35, -35 }) do
            for _, off in ipairs({ -0.42, 0.42 }) do
                local rad = math.rad(a)
                local ox = -math.sin(rad) * off
                local oz = math.cos(rad) * off
                Box(b, "roadPaint", cx + ox, MARK_Y + 0.001, cz + oz,
                    0.10, 0.004, 0.95, 0.001)
            end
        end
    end
    Diamond(5.2, 12.0)
    Diamond(-5.2, 12.0)
    Diamond(5.2, 14.75)
    Diamond(-5.2, 14.75)

    -- “止まれ”(Tomare) 路面字：门前右侧车道（日本左侧通行，车头朝 -z 读到）
    -- PlaneGeometry 默认朝 -Z：绕 X 转 +90° 朝上后文字顶端朝 +z，再绕 Y 转 180° 让字顶朝 -z
    -- （站在街对面 +z 往店看时能正向读到「止まれ」）
    local function RoadText(cx, cz, height, yaw)
        return atlas:MapUV(atlas:Plane("tomare", height), "tomare")
            :ApplyQuaternion(Quaternion(90, Vector3.RIGHT))
            :ApplyQuaternion(Quaternion(180 + (yaw or 0), Vector3.UP))
            :Translate(cx, MARK_Y + 0.002, cz)
    end
    b:Add("roadText", RoadText(2.75, 12.55, 1.42, 0), { castShadows = false })
    b:Add("roadText", RoadText(-11.56, 8.2, 1.10, 90), { castShadows = false })
    -- 直行/转向箭头禁区白线（门前）
    Box(b, "roadPaint", 0, MARK_Y, 15.35, 29.4, 0.004, 0.16, 0.001)
end

-- ===== 雨夜写实路面积水：独立读屏透明批次，按人行道/马路精确贴地，零硬边有机岸线 + 湿边暗化 + SSR 倒影 + 微波涟漪 =====
---@param root Node
local function BuildPuddles(root)
    local puddleMat = Material:new()
    if puddleMat:SetSurfaceShader("Shaders/BLGL/RainPuddle.shader") then
        local apiName = ""
        if graphics ~= nil and graphics.GetApiName ~= nil then
            apiName = tostring(graphics:GetApiName() or "")
        end
        local isGL = string.find(string.upper(apiName), "GL") ~= nil
        local yFlip = isGL and 0.0 or 1.0
        puddleMat:SetShaderParameter("ssr_y_flip", Variant(yFlip))
        puddleMat:SetShaderParameter("ssr_strength", Variant(1.08))
        puddleMat:SetShaderParameter("ripple_strength", Variant(1.0))
        puddleMat:SetShaderParameter("rain_intensity", Variant(0.85))
        puddleMat:SetShaderParameter("wetness_darken", Variant(0.56))
        puddleMat:SetShaderParameter("water_clarity", Variant(0.56))
        puddleMat:SetDepthBias(BiasParameters(-0.000015, -1.0))
        print(string.format("[Patio] RainPuddle.shader 已加载 (api=%s, ssr_y_flip=%.1f)", apiName, yFlip))
    else
        print("[Patio] WARNING: RainPuddle.shader 加载失败，回退半透明暗水材质")
        puddleMat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTextureAlpha.xml"))
        puddleMat:SetShaderParameter("MatDiffColor", Variant(Color(0.02, 0.03, 0.045, 0.52)))
        puddleMat:SetShaderParameter("Roughness", Variant(0.04))
        puddleMat:SetShaderParameter("Metallic", Variant(0.05))
    end
    puddleMat_ = puddleMat

    -- 人行道石板缝顶面 = 0.056 → 水面贴 0.0575；马路白漆顶面 = -0.008 → 水面贴 -0.0055
    local SIDEWALK_Y = 0.0575
    local ROAD_Y = -0.0055

    ---@type { x: number, z: number, w: number, d: number, yaw: number, y: number }[]
    local specs = {
        -- 人行道水洼（严格避开台阶、花箱、桌椅与路缘石）
        { x =  0.35, z =  9.46, w = 2.85, d = 1.62, yaw =  -8, y = SIDEWALK_Y }, -- 店门主通道
        { x = -4.55, z =  9.62, w = 2.95, d = 1.48, yaw =   6, y = SIDEWALK_Y }, -- 左侧花箱前靠路缘
        { x =  4.95, z =  9.58, w = 2.70, d = 1.48, yaw =  -5, y = SIDEWALK_Y }, -- 右侧花箱前靠路缘
        { x = -1.55, z =  7.22, w = 1.55, d = 1.08, yaw =  14, y = SIDEWALK_Y }, -- 左桌与暖炉间小水渍
        { x =  1.60, z =  7.18, w = 1.45, d = 1.05, yaw = -12, y = SIDEWALK_Y }, -- 右桌与暖炉间小水渍
        -- 马路沥青水洼（漫过斑马线与车辙，保留水底白漆与沥青质感）
        { x =  1.45, z = 11.90, w = 3.75, d = 2.02, yaw =  -4, y = ROAD_Y },     -- 门前斑马线旁 C 位大水洼
        { x = -2.45, z = 13.45, w = 3.55, d = 1.98, yaw =   7, y = ROAD_Y },     -- 门前左车道大水洼
        { x =  6.75, z = 12.75, w = 3.30, d = 1.85, yaw =  -9, y = ROAD_Y },     -- 东侧冷蓝街灯下大水洼
        { x = -7.85, z = 12.45, w = 3.00, d = 1.75, yaw =  11, y = ROAD_Y },     -- 西侧售货机前路口积水
        { x =  4.35, z = 14.55, w = 2.85, d = 1.58, yaw =   5, y = ROAD_Y },     -- 南侧远车道浅水洼
        { x = -11.45, z =  2.20, w = 2.35, d = 3.05, yaw =  82, y = ROAD_Y },    -- 西侧支路积水
        { x =  11.80, z = -4.60, w = 2.30, d = 2.85, yaw = -78, y = ROAD_Y },    -- 东侧支路积水
        { x =  4.20, z = -13.60, w = 3.10, d = 1.85, yaw =  -6, y = ROAD_Y },    -- 后街东积水
        { x = -3.90, z = -13.90, w = 2.75, d = 1.65, yaw =   8, y = ROAD_Y },    -- 后街西积水
    }

    local pb = PropBuilder.new()
    for _, s in ipairs(specs) do
        -- PlaneGeometry 默认朝 -Z，绕 X 旋 +90° 后法线严格朝 +Y（正面朝上）
        local quad = PlaneGeometry(s.w, s.d, 1, 1)
            :ApplyQuaternion(Quaternion(90, Vector3.RIGHT))
            :ApplyQuaternion(Quaternion(s.yaw, Vector3.UP))
            :Translate(s.x, s.y, s.z)
        pb:Add("rainPuddle", quad, { castShadows = false })
    end

    local puddleRoot = root:CreateChild("PatioPuddles")
    PropBuilder.Attach(puddleRoot, pb:Build(), { rainPuddle = puddleMat })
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

-- ===== 日式街道元素：白色管护栏 / 木电线杆 + 变压器 + 架空线 / 圆形反光镜 / 自动售货机 / 街道标牌 =====

--- 日本常见白色管式护栏（ガードパイプ）：立柱 + 两道横管 + 中竖条
---@param b PropBuilder
---@param x1 number
---@param z1 number
---@param x2 number
---@param z2 number
---@param posts? integer
local function GuardPipe(b, x1, z1, x2, z2, posts)
    local dx, dz = x2 - x1, z2 - z1
    local len = math.sqrt(dx * dx + dz * dz)
    if len < 0.2 then
        return
    end
    local ux, uz = dx / len, dz / len
    local n = posts or (math.max(1, math.floor(len / 1.6)) + 1)
    local h = 0.86
    for i = 0, n - 1 do
        local t = i / math.max(1, n - 1)
        local px, pz = x1 + dx * t, z1 + dz * t
        Geo(b, "pipeWhite", CylinderGeometry(0.035, 0.035, h, 14)
            :Translate(px, GY + h * 0.5, pz))
        Geo(b, "pipeWhite", SphereGeometry(0.048, 14, 10)
            :Translate(px, GY + h + 0.02, pz))
    end
    -- 上下两道横管
    for _, ry in ipairs({ 0.80, 0.48 }) do
        Tube(b, "pipeWhite", Vector3(x1, GY + ry, z1), Vector3(x2, GY + ry, z2), 0.028, 12)
    end
    -- 反射片（淡黄小圆片，间隔立柱）
    for i = 0, n - 1 do
        local t = (i + 0.5) / n
        local px, pz = x1 + dx * t, z1 + dz * t
        Geo(b, "reflector", CylinderGeometry(0.036, 0.036, 0.02, 12)
            :ApplyQuaternion(Quaternion(90, Vector3.FORWARD))
            :Translate(px, GY + 0.66, pz), false)
    end
end

--- 木质电线杆：锥形杆身 + 横担 + 瓷瓶 + 变压器 + 脚钉
---@param b PropBuilder
local function UtilityPole(b, x, z, yaw, withTransformer)
    b:Push(Vector3(x, GY, z), Quaternion(yaw, Vector3.UP))
    -- 混凝土/木杆身（下粗上细）
    Geo(b, "poleWood", CylinderGeometry(0.10, 0.16, 8.4, 20):Translate(0, 4.2, 0))
    Geo(b, "poleWood", CylinderGeometry(0.17, 0.17, 0.10, 20):Translate(0, 0.05, 0))
    -- 顶部横担（两层）
    for _, cy in ipairs({ 7.75, 8.10 }) do
        Box(b, "iron", 0, cy, 0, 0.08, 0.08, 1.65, 0.008)
        for _, sz in ipairs({ -0.70, -0.35, 0.0, 0.35, 0.70 }) do
            Geo(b, "porcelainW", CylinderGeometry(0.035, 0.045, 0.10, 12)
                :Translate(0, cy + 0.10, sz))
            Geo(b, "iron", CylinderGeometry(0.015, 0.015, 0.08, 8)
                :Translate(0, cy + 0.19, sz))
        end
    end
    -- 杆身脚钉（攀杆用）
    for i = 0, 7 do
        local y = 2.0 + i * 0.42
        local side = (i % 2 == 0) and 1 or -1
        Geo(b, "iron", CylinderGeometry(0.012, 0.012, 0.16, 8)
            :ApplyQuaternion(Quaternion(90, Vector3.FORWARD))
            :Translate(side * 0.17, y, 0))
    end
    -- 柱上变压器（灰色圆桶 + 散热片 + 支架）
    if withTransformer then
        local tx, ty, tz = 0.34, 6.0, 0.0
        Box(b, "iron", 0, ty, 0, 0.06, 0.06, 0.50, 0.006)
        Box(b, "iron", 0.20, ty - 0.35, 0, 0.05, 0.90, 0.05, 0.006)
        Geo(b, "steel", CylinderGeometry(0.22, 0.22, 0.72, 20)
            :Translate(tx, ty, tz))
        Geo(b, "steel", CylinderGeometry(0.24, 0.24, 0.06, 20)
            :Translate(tx, ty + 0.38, tz))
        for i = 0, 1 do
            Geo(b, "steel", CylinderGeometry(0.235, 0.235, 0.035, 20)
                :Translate(tx, ty - 0.18 + i * 0.20, tz))
        end
        Geo(b, "iron", CylinderGeometry(0.05, 0.05, 0.10, 12)
            :Translate(tx, ty + 0.46, tz))
    end
    -- 杆上广告牌（白底竖牌）
    Box(b, "signWhite", -0.16, 2.25, 0.0, 0.02, 0.78, 0.26, 0.004)
    Box(b, "signRed", -0.172, 2.48, 0.0, 0.012, 0.26, 0.22, 0.002)
    b:Pop()
end

--- 架空电线：两点之间带垂度的细线
---@param b PropBuilder
---@param x1 number
---@param y1 number
---@param z1 number
---@param x2 number
---@param y2 number
---@param z2 number
---@param sag number
---@param radius? number
local function OverheadWire(b, x1, y1, z1, x2, y2, z2, sag, radius)
    local pts = {}
    local n = 10
    for i = 0, n do
        local t = i / n
        pts[#pts + 1] = Vector3(
            x1 + (x2 - x1) * t,
            y1 + (y2 - y1) * t - sag * 4 * t * (1 - t),
            z1 + (z2 - z1) * t)
    end
    Geo(b, "cable", TubeGeometry(pts, n * 5, radius or 0.014, 6, false), false)
end

--- 道路圆形反光镜（カーブミラー）：橙柱 + 橙色圆框 + 镜面
---@param b PropBuilder
local function ConvexMirror(b, x, z, yaw)
    b:Push(Vector3(x, GY, z), Quaternion(yaw, Vector3.UP))
    Geo(b, "mirrorOrange", CylinderGeometry(0.045, 0.055, 2.75, 16):Translate(0, 1.375, 0))
    Geo(b, "mirrorOrange", CylinderGeometry(0.075, 0.075, 0.04, 16):Translate(0, 2.78, 0))
    -- 圆镜框 + 镜面（朝 yaw 方向）
    b:Push(Vector3(0, 2.78, 0), Quaternion(90, Vector3.RIGHT))
    Geo(b, "mirrorOrange", CylinderGeometry(0.42, 0.42, 0.045, 28))
    Geo(b, "mirrorBack", CylinderGeometry(0.36, 0.36, 0.02, 28):Translate(0, 0.03, 0), false)
    Geo(b, "mirrorGlass", SphereGeometry(1.0, 24, 12):Scale(0.36, 0.36, 0.05)
        :Translate(0, 0.045, 0), false)
    b:Pop()
    -- 背面斜撑
    Tube(b, "mirrorOrange", Vector3(0, 2.35, -0.02), Vector3(0, 2.72, -0.18), 0.022, 8)
    b:Pop()
end

--- 自动售货机：红白机身 + 饮料展示窗 + 投币口 + 取物口 + 顶部灯箱
---@param b PropBuilder
local function VendingMachine(b, x, z, yaw)
    b:Push(Vector3(x, GY, z), Quaternion(yaw, Vector3.UP))
    -- 底座 + 机身
    Box(b, "iron", 0, 0.06, 0, 1.02, 0.12, 0.72, 0.01)
    Box(b, "vendBody", 0, 0.98, 0, 0.98, 1.76, 0.70, 0.018)
    -- 顶部灯箱（白色发光）
    Box(b, "vendGlow", 0, 1.74, 0.355, 0.86, 0.22, 0.02, 0.004, false)
    -- 展示窗（正面）：深色底 + 三排饮料罐（彩色小圆柱）
    Box(b, "vendWindow", 0, 1.12, 0.356, 0.84, 0.86, 0.02, 0.004, false)
    for row = 0, 2 do
        local ry = 0.80 + row * 0.27
        for col = 0, 5 do
            local cx = -0.34 + col * 0.136
            local mat = (row + col) % 4 == 0 and "vendDrinkRed"
                or ((row + col) % 4 == 1 and "vendDrinkBlue"
                    or ((row + col) % 4 == 2 and "vendDrinkGreen" or "vendDrinkYellow"))
            Geo(b, mat, CylinderGeometry(0.042, 0.042, 0.16, 12):Translate(cx, ry, 0.372), false)
            Geo(b, "porcelainW", CylinderGeometry(0.03, 0.03, 0.02, 10):Translate(cx, ry + 0.09, 0.372), false)
        end
        Box(b, "vendWindow", 0, 0.685 + row * 0.27, 0.36, 0.84, 0.02, 0.03, 0.002, false)
    end
    -- 价格按钮条
    for col = 0, 5 do
        Box(b, "vendGlow", -0.34 + col * 0.136, 0.61 + 0.02, 0.36, 0.075, 0.022, 0.02, 0.002, false)
    end
    -- 投币/纸币面板（右侧）
    Box(b, "iron", 0.30, 0.42, 0.36, 0.20, 0.36, 0.03, 0.006)
    Box(b, "vendGlow", 0.30, 0.50, 0.376, 0.12, 0.05, 0.01, 0.002, false)
    Box(b, "vendGlow", 0.30, 0.36, 0.376, 0.12, 0.07, 0.01, 0.002, false)
    -- 取物口
    Box(b, "iron", -0.14, 0.24, 0.36, 0.46, 0.20, 0.04, 0.008)
    Box(b, "vendBody", -0.14, 0.24, 0.382, 0.38, 0.13, 0.01, 0.002, false)
    -- 侧面蓝色品牌条
    Box(b, "vendDrinkBlue", 0.496, 1.30, 0, 0.012, 0.9, 0.42, 0.002)
    Box(b, "vendDrinkBlue", -0.496, 1.30, 0, 0.012, 0.9, 0.42, 0.002)
    b:Pop()
end

--- 街道限速/地址标牌（立柱 + 细牌 + 文字贴花）
---@param b PropBuilder
---@param x number
---@param z number
---@param yaw number
---@param atlas DecalAtlas
local function StreetSign(b, x, z, yaw, atlas)
    b:Push(Vector3(x, GY, z), Quaternion(yaw, Vector3.UP))
    Geo(b, "pipeWhite", CylinderGeometry(0.035, 0.035, 2.9, 14):Translate(0, 1.45, 0))
    Box(b, "signBlue", 0, 2.55, 0.045, 0.78, 0.52, 0.03, 0.008)
    b:Add("signText", atlas:MapUV(atlas:Plane("streetSign", 0.36), "streetSign")
        :Translate(0, 2.55, 0.062), { castShadows = false })
    b:Pop()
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
        road = TextureBaker.CreateMaterial("asphalt",
            { color = Color(0.42, 0.44, 0.52, 1.0), roughnessScale = 0.36, detile = true }),
        roadPaint = TextureBaker.CreateMaterial("paint_white",
            { color = Color(0.86, 0.87, 0.84, 1.0), roughnessScale = 0.55 }),
        tactile = TextureBaker.CreateMaterial("plastic_red",
            { color = Color(0.72, 0.52, 0.12, 1.0), roughnessScale = 0.80 }),
        steel = TextureBaker.CreateMaterial("steel_bare", { roughnessScale = 0.72 }),
        iron = TextureBaker.CreateMaterial("gunmetal", {}),
        brass = TextureBaker.CreateMaterial("brass", {}),
        poleWood = TextureBaker.CreateMaterial("concrete_dirty",
            { color = Color(0.26, 0.25, 0.24, 1.0), roughnessScale = 0.85 }),
        pipeWhite = TextureBaker.CreateMaterial("paint_white",
            { color = Color(0.82, 0.84, 0.86, 1.0), roughnessScale = 0.50 }),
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
    Solid("reflector", Color(0.95, 0.72, 0.12, 1.0), 0.30, 0.0, Color(0.35, 0.22, 0.02, 1.0))
    Solid("mirrorOrange", Color(0.86, 0.34, 0.06, 1.0), 0.42)
    Solid("mirrorBack", Color(0.10, 0.10, 0.11, 1.0), 0.60)
    Solid("mirrorGlass", Color(0.62, 0.70, 0.78, 1.0), 0.04, 0.95)
    Solid("vendBody", Color(0.80, 0.10, 0.09, 1.0), 0.38, 0.0, Color(0.10, 0.012, 0.01, 1.0))
    Solid("vendGlow", Color(0.96, 0.97, 1.0, 1.0), 0.25, 0.0, Color(1.6, 1.65, 1.75, 1.0))
    Solid("vendWindow", Color(0.024, 0.034, 0.050, 1.0), 0.12, 0.2)
    Solid("vendDrinkRed", Color(0.85, 0.16, 0.12, 1.0), 0.35, 0.0, Color(0.25, 0.03, 0.02, 1.0))
    Solid("vendDrinkBlue", Color(0.10, 0.36, 0.78, 1.0), 0.35, 0.0, Color(0.03, 0.08, 0.22, 1.0))
    Solid("vendDrinkGreen", Color(0.14, 0.62, 0.30, 1.0), 0.35, 0.0, Color(0.03, 0.15, 0.06, 1.0))
    Solid("vendDrinkYellow", Color(0.90, 0.68, 0.14, 1.0), 0.35, 0.0, Color(0.22, 0.15, 0.02, 1.0))
    Solid("signWhite", Color(0.86, 0.86, 0.84, 1.0), 0.55, 0.0, Color(0.12, 0.12, 0.12, 1.0))
    Solid("signRed", Color(0.76, 0.12, 0.10, 1.0), 0.50, 0.0, Color(0.22, 0.02, 0.02, 1.0))
    Solid("signBlue", Color(0.08, 0.26, 0.62, 1.0), 0.45, 0.0, Color(0.02, 0.05, 0.14, 1.0))
    Solid("porcelainW", Color(0.86, 0.87, 0.84, 1.0), 0.38)
    -- 方案 A 户外雨伞微湿防水帆布：复古酒红 × 暖米白（带柔和伞下透暖光）
    Solid("umbrellaRed", Color(0.56, 0.085, 0.095, 1.0), 0.44, 0.0, Color(0.075, 0.012, 0.010, 1.0))
    Solid("umbrellaCream", Color(0.90, 0.83, 0.69, 1.0), 0.46, 0.0, Color(0.13, 0.095, 0.052, 1.0))
    patioMats_ = materials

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
    materials["roadText"] = extAtlas:CreateSharedMaterial()
    materials["signText"] = materials["roadText"]

    local b = PropBuilder.new()
    WetPavement(b, extAtlas)
    AwningAndFacade(b)

    -- 外摆区围合：正面三段栏杆花箱（中间留 1.6 m 出入口）
    PlanterRailing(b, -3.95, 8.35, 4.5, true)
    PlanterRailing(b, 3.95, 8.35, 4.5, true)
    -- 两侧短边（沿 z）
    PlanterRailing(b, -6.25, 6.75, 2.9, false)
    PlanterRailing(b, 6.25, 6.75, 2.9, false)

    -- 取暖炉（移至右侧外摆区花箱内角，清空正门通道并与左侧落地弯灯呼应）、落地弯灯
    PatioHeater(b, 5.20, 7.20)
    FloorLamp(b, -5.25, 6.05)
    -- 白色管式护栏：正面路缘（留出人行横道口与店门口视线）、左右支路外侧
    GuardPipe(b, -8.4, 10.70, -3.0, 10.70, 4)
    GuardPipe(b, 3.0, 10.70, 8.4, 10.70, 4)
    -- 左侧护栏在西侧观景楼梯塔（z -10.90..-4.08）范围内断开，与右侧后厨附楼保持对称
    GuardPipe(b, -8.70, -3.70, -8.70, 10.2, 9)
    -- 右侧护栏在厨房附楼（z -10.24..-4.10）范围内断开，从附楼前缘外重新起栏
    GuardPipe(b, 8.70, -3.80, 8.70, 10.2)
    -- 正面街道对面人行道护栏
    GuardPipe(b, -14.5, 16.05, -3.2, 16.05, 8)
    GuardPipe(b, 3.2, 16.05, 14.5, 16.05, 8)

    -- 木质电线杆（带变压器）+ 架空电线
    UtilityPole(b, -9.3, 11.8, 0, true)
    UtilityPole(b, 9.5, 11.8, 180, true)
    UtilityPole(b, -9.3, -11.9, 90, false)
    UtilityPole(b, 9.5, -11.9, 0, false)
    UtilityPole(b, -12.2, 16.0, 0, false)
    UtilityPole(b, 12.2, 16.0, 0, false)
    -- 横跨的架空电线（多根，带垂度）
    for _, wy in ipairs({ 7.95, 8.25, 8.55 }) do
        OverheadWire(b, -9.3, wy, 11.8, 9.5, wy, 11.8, 0.45)
        OverheadWire(b, -9.3, wy, 11.8, -9.3, wy, -11.9, 0.55)
        OverheadWire(b, 9.5, wy, 11.8, 9.5, wy, -11.9, 0.55)
        OverheadWire(b, -9.3, wy, -11.9, 9.5, wy, -11.9, 0.45)
        OverheadWire(b, -9.3, wy, 11.8, -12.2, wy, 16.0, 0.20)
        OverheadWire(b, 9.5, wy, 11.8, 12.2, wy, 16.0, 0.20)
    end
    -- 引入店面的入户线
    OverheadWire(b, -9.3, 7.2, 11.8, -6.5, 6.05, 3.6, 0.35, 0.010)
    OverheadWire(b, 9.5, 7.2, 11.8, 6.5, 6.05, 3.6, 0.35, 0.010)

    -- 道路圆形反光镜（カーブミラー）
    ConvexMirror(b, -9.9, 10.95, 25)
    ConvexMirror(b, 9.9, 10.95, -25)

    -- 自动售货机（正面人行道左侧，蓝白冷光）
    VendingMachine(b, -10.15, 11.55, 0)

    -- 街道标牌
    StreetSign(b, 13.1, 16.1, 180, extAtlas)
    StreetSign(b, -13.1, -12.0, 0, extAtlas)

    -- 复古路灯（街面左右各一 + 对面人行道两盏）
    StreetLamp(b, -9.6, 12.9, 20, materials)
    StreetLamp(b, 9.8, 12.9, -20, materials)
    StreetLamp(b, -13.4, 16.35, 20, materials)
    StreetLamp(b, 13.6, 16.35, -20, materials)

    local root = scene:CreateChild("PatioExterior")
    PropBuilder.Attach(root, b:Build({ grime = { seed = 21 } }), materials)
    BuildPuddles(root)

    -- 少量叙事性点光源（不开阴影，避免视角切换闪烁）
    ---@param parent Node
    ---@param name string
    ---@param pos Vector3
    ---@param color Color
    ---@param brightness number
    ---@param range number
    local function LightOn(parent, name, pos, color, brightness, range)
        local n = parent:CreateChild(name)
        n.position = pos
        local l = n:CreateComponent("Light")
        l.lightType = LIGHT_POINT
        l.color = color
        l.brightness = brightness
        l.range = range
        l.castShadows = false
    end

    -- ===== 可装修独立店外模块 1 & 2：西侧 / 东侧庭院雨伞雅座（圆桌 + 四椅 + 八角双层透气大伞 + 伞下暖光）=====
    ---@param parent Node
    ---@param nodeName string
    ---@param slotName string
    ---@param lightName string
    ---@param ux number
    ---@param uz number
    ---@param yawDeg number
    ---@return Node, Node
    local function BuildUmbrellaSet(parent, nodeName, slotName, lightName, ux, uz, yawDeg)
        local ub = PropBuilder.new()
        RoundTable(ub, ux, uz, true)
        PatioUmbrella(ub, ux, uz, yawDeg)
        for i = 0, 3 do
            local a = i * math.pi / 2 + math.pi / 4
            Chair(ub, ux + math.cos(a) * 0.82, uz + math.sin(a) * 0.82,
                math.deg(math.atan2(-math.cos(a), -math.sin(a))))
        end
        local uNode = parent:CreateChild(nodeName)
        PropBuilder.Attach(uNode, ub:Build(), materials)
        -- 伞下暖光挂在对应伞座子节点下，随装修显隐同步开关
        LightOn(uNode, lightName, Vector3(ux, 1.68, uz), Color(1.0, 0.64, 0.28, 1.0), 7.5, 5.8)

        -- 未装修时的地面精致古铜八角预留位嵌环（贴人行道石板 y=0.054，装上雨伞后自动隐藏）
        local sb = PropBuilder.new()
        Geo(sb, "brass", TorusGeometry(0.62, 0.014, 8, 8)
            :ApplyQuaternion(Quaternion(90, Vector3.RIGHT))
            :Translate(ux, 0.058, uz), false)
        Geo(sb, "iron", CylinderGeometry(0.085, 0.095, 0.014, 16)
            :Translate(ux, 0.055, uz), false)
        Geo(sb, "brass", TorusGeometry(0.092, 0.008, 8, 16)
            :ApplyQuaternion(Quaternion(90, Vector3.RIGHT))
            :Translate(ux, 0.062, uz), false)
        local sNode = parent:CreateChild(slotName)
        PropBuilder.Attach(sNode, sb:Build(), materials)
        return uNode, sNode
    end

    umbrellaWestNode_, umbrellaWestSlotNode_ = BuildUmbrellaSet(
        root, "PatioUmbrellaWest", "PatioUmbrellaWestSlot", "PatioTableWarm", -3.20, 5.95, 12)
    umbrellaEastNode_, umbrellaEastSlotNode_ = BuildUmbrellaSet(
        root, "PatioUmbrellaEast", "PatioUmbrellaEastSlot", "PatioTableWarm2", 3.25, 6.05, -10)

    -- ===== 可装修独立店外模块 3：1F 雨棚檐下 5 道暖光串灯（与跨街星空灯绳同步解锁显隐）=====
    do
        local lb = PropBuilder.new()
        StringLights(lb)
        awningStringsNode_ = root:CreateChild("PatioAwningStrings")
        PropBuilder.Attach(awningStringsNode_, lb:Build(), materials)
    end

    -- ===== 可装修独立店外模块 4：门前 A 字发光菜单广告牌（立在贯通台阶外侧迎客位人行道上）=====
    do
        local mb = PropBuilder.new()
        MenuBoard(mb, 1.88, 6.58, -18, extAtlas, materials["neonBoard"])
        menuBoardNode_ = root:CreateChild("PatioMenuBoard")
        PropBuilder.Attach(menuBoardNode_, mb:Build(), materials)
    end

    LightOn(root, "PatioHeaterGlow", Vector3(5.20, 1.90, 7.20),
        Color(1.0, 0.46, 0.16, 1.0), 10.5, 7.5)
    LightOn(root, "PatioFloorLamp", Vector3(-4.80, 2.00, 6.05),
        Color(1.0, 0.64, 0.30, 1.0), 8.5, 7.2)
    -- 四盏复古路灯大幅提亮：在漆黑黑夜与积雪街道上打出一片片迷人的电影级温暖圆形光池！
    LightOn(root, "PatioLampWest", Vector3(-8.65, 3.50, 12.9),
        Color(1.0, 0.70, 0.34, 1.0), 17.5, 17.0)
    LightOn(root, "PatioLampEast", Vector3(8.85, 3.50, 12.9),
        Color(1.0, 0.74, 0.42, 1.0), 15.5, 17.0)
    LightOn(root, "StreetLampFarW", Vector3(-12.45, 3.50, 16.35),
        Color(1.0, 0.70, 0.34, 1.0), 16.0, 16.0)
    LightOn(root, "StreetLampFarE", Vector3(12.65, 3.50, 16.35),
        Color(1.0, 0.74, 0.42, 1.0), 15.0, 16.0)
    LightOn(root, "VendingGlow", Vector3(-10.15, 1.45, 12.15),
        Color(0.72, 0.85, 1.0, 1.0), 5.2, 6.2)

    print("[Patio] 店外 C 方案高精度外摆区已搭建（双伞位与雨棚灯绳支持独立装修落成）")
    return root
end

--- 同步店外庭院可装修位置的 3D 显隐（西侧雨伞雅座 / 东侧雨伞雅座 / 雨棚下串灯 / 门前菜单立牌）
---@param hasWestUmbrella boolean
---@param hasEastUmbrella boolean
---@param hasLightStrings boolean
---@param hasMenuBoard? boolean
function Patio.SyncOutdoorDecor(hasWestUmbrella, hasEastUmbrella, hasLightStrings, hasMenuBoard)
    local wOn = (hasWestUmbrella == true)
    local eOn = (hasEastUmbrella == true)
    local lOn = (hasLightStrings == true)
    local mOn = (hasMenuBoard == true)
    if umbrellaWestNode_ ~= nil then
        umbrellaWestNode_:SetDeepEnabled(wOn)
    end
    if umbrellaWestSlotNode_ ~= nil then
        umbrellaWestSlotNode_:SetDeepEnabled(not wOn)
    end
    if umbrellaEastNode_ ~= nil then
        umbrellaEastNode_:SetDeepEnabled(eOn)
    end
    if umbrellaEastSlotNode_ ~= nil then
        umbrellaEastSlotNode_:SetDeepEnabled(not eOn)
    end
    if awningStringsNode_ ~= nil then
        awningStringsNode_:SetDeepEnabled(lOn)
    end
    if menuBoardNode_ ~= nil then
        menuBoardNode_:SetDeepEnabled(mOn)
    end
end

--- 返回路面积水材质供天气系统实时驱动雨滴涟漪强度
--- 切换门前庭院雨伞与串灯氛围（随整栋主题：classic_red / sakura_pink / christmas_wonder）
---@param styleKey string
function Patio.ApplyWholeStyle(styleKey)
    if patioMats_ == nil then
        return
    end
    local isPink = (styleKey == "sakura_pink")
    local isXmas = (styleKey == "christmas_wonder")
    local uRed = patioMats_["umbrellaRed"]
    local uCream = patioMats_["umbrellaCream"]
    local bulb = patioMats_["bulbWarm"]
    if isPink then
        if uRed ~= nil then
            uRed:SetShaderParameter("MatDiffColor", Variant(Color(1.00, 0.36, 0.64, 1.0)))
            uRed:SetShaderParameter("MatEmissiveColor", Variant(Color(0.28, 0.05, 0.15, 1.0)))
        end
        if uCream ~= nil then
            uCream:SetShaderParameter("MatDiffColor", Variant(Color(1.00, 1.00, 1.00, 1.0)))
            uCream:SetShaderParameter("MatEmissiveColor", Variant(Color(0.22, 0.26, 0.32, 1.0)))
        end
        if bulb ~= nil then
            bulb:SetShaderParameter("MatDiffColor", Variant(Color(1.0, 0.90, 0.95, 1.0)))
            bulb:SetShaderParameter("MatEmissiveColor", Variant(Color(3.5, 2.75, 3.15, 1.0)))
        end
    elseif isXmas then
        -- 醇正丝绒圣诞红 × 初雪纯白拐杖糖条纹大伞 + 璀璨圣诞暖金串灯
        if uRed ~= nil then
            uRed:SetShaderParameter("MatDiffColor", Variant(Color(0.80, 0.068, 0.082, 1.0)))
            uRed:SetShaderParameter("MatEmissiveColor", Variant(Color(0.11, 0.008, 0.010, 1.0)))
        end
        if uCream ~= nil then
            uCream:SetShaderParameter("MatDiffColor", Variant(Color(1.00, 1.00, 1.00, 1.0)))
            uCream:SetShaderParameter("MatEmissiveColor", Variant(Color(0.22, 0.26, 0.32, 1.0)))
        end
        if bulb ~= nil then
            bulb:SetShaderParameter("MatDiffColor", Variant(Color(1.00, 0.86, 0.38, 1.0)))
            bulb:SetShaderParameter("MatEmissiveColor", Variant(Color(3.6, 2.55, 0.72, 1.0)))
        end
    else
        if uRed ~= nil then
            uRed:SetShaderParameter("MatDiffColor", Variant(Color(0.56, 0.085, 0.095, 1.0)))
            uRed:SetShaderParameter("MatEmissiveColor", Variant(Color(0.075, 0.012, 0.010, 1.0)))
        end
        if uCream ~= nil then
            uCream:SetShaderParameter("MatDiffColor", Variant(Color(0.90, 0.83, 0.69, 1.0)))
            uCream:SetShaderParameter("MatEmissiveColor", Variant(Color(0.13, 0.095, 0.052, 1.0)))
        end
        if bulb ~= nil then
            bulb:SetShaderParameter("MatDiffColor", Variant(Color(1.0, 0.72, 0.32, 1.0)))
            bulb:SetShaderParameter("MatEmissiveColor", Variant(Color(3.4, 1.75, 0.42, 1.0)))
        end
    end
end

---@return Material|nil
function Patio.GetPuddleMaterial()
    return puddleMat_
end

return Patio
