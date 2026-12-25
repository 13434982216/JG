-- Game/BuildingFurniture.lua
-- 2F~4F 叠建楼层软装家具与雨夜观景阳台 3D 建模器（全部走 PropBuilder 合批）：
--   1. booths       — 观景卡座与餐桌组（4 组临窗实木圆桌 + 12 把软包木椅 + 桌灯酒杯绿植 + 4 盏暖光吊灯）
--   2. lounge_bar   — 高空威士忌水吧（靠后墙弧角休闲吧台 + 三层发光陈列酒架 + 4 把高脚吧凳 + 咖啡/调酒器具）
--   3. lantern_wall — 和风灯笼打卡墙（天花两列 10 盏红白发光灯笼 + 东墙 3 幅艺术画框 + 霓虹光条 + 四角大型绿植）
--   4. balcony      — 雨夜观景露台（正立面悬挑实木地板 + 玻璃木扶手栏杆 + 倾斜红钢防雨檐串灯 + 露天双人观景高脚桌椅）
local BuildingFurniture = {}

---@class FloorBox
---@field minX number
---@field minZ number
---@field maxX number
---@field maxZ number

---@param b PropBuilder
---@param mat string
---@param x number
---@param y number
---@param z number
---@param w number
---@param h number
---@param d number
---@param castShadows? boolean
local function Box(b, mat, x, y, z, w, h, d, castShadows)
    b:Add(mat, BoxGeometry(w, h, d):Translate(x, y, z), {
        color = Color.WHITE, castShadows = castShadows ~= false,
    })
end

---@param b PropBuilder
---@param mat string
---@param x number
---@param y number
---@param z number
---@param w number
---@param h number
---@param d number
---@param chamfer? number
---@param castShadows? boolean
local function CBox(b, mat, x, y, z, w, h, d, chamfer, castShadows)
    b:Add(mat, ChamferBoxGeometry(w, h, d, chamfer or 0.012):Translate(x, y, z), {
        color = Color.WHITE, castShadows = castShadows ~= false,
    })
end

---@param b PropBuilder
---@param mat string
---@param geo ProceduralGeometry
---@param castShadows? boolean
local function Geo(b, mat, geo, castShadows)
    b:Add(mat, geo, { color = Color.WHITE, castShadows = castShadows ~= false })
end

---@param b PropBuilder
---@param mat string
---@param rt number
---@param rb number
---@param h number
---@param seg integer
---@param x number
---@param y number
---@param z number
---@param castShadows? boolean
local function Cyl(b, mat, rt, rb, h, seg, x, y, z, castShadows)
    Geo(b, mat, CylinderGeometry(rt, rb, h, seg):Translate(x, y, z), castShadows)
end

---@param b PropBuilder
---@param mat string
---@param radius number
---@param tube number
---@param x number
---@param y number
---@param z number
local function FlatTorus(b, mat, radius, tube, x, y, z)
    Geo(b, mat, TorusGeometry(radius, tube, 8, 24)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
        :Translate(x, y, z))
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
    Geo(b, mat, CylinderGeometry(radius, radius, len, sides or 10)
        :ApplyQuaternion(rot):Translate(mid.x, mid.y, mid.z))
end

-- ===== 公共小摆件 =====

--- 桌上暖光小台灯
---@param b PropBuilder
---@param x number
---@param baseY number
---@param z number
local function AddTableLamp(b, x, baseY, z)
    Cyl(b, "brass", 0.055, 0.068, 0.025, 16, x, baseY + 0.012, z)
    Cyl(b, "brass", 0.014, 0.016, 0.14, 12, x, baseY + 0.09, z)
    Geo(b, "glassWarm", CylinderGeometry(0.055, 0.075, 0.14, 16):Translate(x, baseY + 0.18, z), false)
    Geo(b, "warmGlow", SphereGeometry(0.026, 10, 8):Translate(x, baseY + 0.16, z), false)
    FlatTorus(b, "brass", 0.056, 0.007, x, baseY + 0.25, z)
end

--- 大型陶瓷落地琴叶榕/龟背竹盆栽
---@param b PropBuilder
---@param x number
---@param baseY number
---@param z number
local function AddFloorPlant(b, x, baseY, z)
    Cyl(b, "porcelain", 0.20, 0.15, 0.42, 16, x, baseY + 0.21, z)
    FlatTorus(b, "brass", 0.20, 0.012, x, baseY + 0.41, z)
    Cyl(b, "woodDark", 0.030, 0.042, 0.65, 10, x, baseY + 0.68, z)
    local leaves = {
        { 0.00, 1.05, 0.00, 0.30, 0.24, 0.30, "leaf" },
        { 0.20, 0.90, 0.12, 0.22, 0.19, 0.22, "leafLight" },
        { -0.22, 0.95, -0.10, 0.24, 0.20, 0.24, "leaf" },
        { 0.08, 1.24, -0.14, 0.20, 0.18, 0.20, "leafLight" },
        { -0.14, 1.20, 0.16, 0.21, 0.17, 0.21, "leafLight" },
    }
    for _, lf in ipairs(leaves) do
        Geo(b, lf[7], SphereGeometry(1.0, 12, 8)
            :Scale(lf[4], lf[5], lf[6])
            :Translate(x + lf[1], baseY + lf[2], z + lf[3]), false)
    end
end

--- 软包实木餐椅
---@param b PropBuilder
---@param x number
---@param baseY number
---@param z number
---@param dirX number 面向桌心 X
---@param dirZ number 面向桌心 Z
local function AddLoungeChair(b, x, baseY, z, dirX, dirZ)
    CBox(b, "woodLight", x, baseY + 0.45, z, 0.46, 0.05, 0.44, 0.012)
    CBox(b, "cushion", x, baseY + 0.495, z, 0.42, 0.05, 0.40, 0.016)
    for _, lx in ipairs({ -0.19, 0.19 }) do
        for _, lz in ipairs({ -0.18, 0.18 }) do
            CBox(b, "woodDark", x + lx, baseY + 0.22, z + lz, 0.048, 0.42, 0.048, 0.008)
        end
    end
    local cx = x - dirX * 0.20
    local cz = z - dirZ * 0.20
    if dirZ == 0 then
        CBox(b, "woodDark", cx, baseY + 0.68, cz - 0.18, 0.045, 0.46, 0.045, 0.008)
        CBox(b, "woodDark", cx, baseY + 0.68, cz + 0.18, 0.045, 0.46, 0.045, 0.008)
        CBox(b, "cushion", cx + dirX * 0.02, baseY + 0.78, cz, 0.06, 0.22, 0.42, 0.016)
    else
        CBox(b, "woodDark", cx - 0.18, baseY + 0.68, cz, 0.045, 0.46, 0.045, 0.008)
        CBox(b, "woodDark", cx + 0.18, baseY + 0.68, cz, 0.045, 0.46, 0.045, 0.008)
        CBox(b, "cushion", cx, baseY + 0.78, cz + dirZ * 0.02, 0.42, 0.22, 0.06, 0.016)
    end
end

-- ===== 1. 观景卡座与餐桌组（booths）=====
---@param b PropBuilder
---@param floorY number
---@param ceilY number
---@param blocks FloorBox[]
function BuildingFurniture.AddBooths(b, floorY, ceilY, blocks)
    local positions = {
        { x = -3.40, z = -1.70 },
        { x =  3.40, z = -1.70 },
        { x = -3.40, z =  1.05 },
        { x =  3.40, z =  1.05 },
    }
    for _, p in ipairs(positions) do
        local tx, tz = p.x, p.z
        -- 实木圆桌 + 黄铜桌沿 + 独柱十字脚
        Cyl(b, "woodLight", 0.72, 0.72, 0.065, 28, tx, floorY + 0.75, tz)
        FlatTorus(b, "brass", 0.71, 0.016, tx, floorY + 0.78, tz)
        Cyl(b, "woodDark", 0.12, 0.18, 0.68, 16, tx, floorY + 0.37, tz)
        CBox(b, "woodDark", tx, floorY + 0.03, tz, 0.62, 0.055, 0.10, 0.008)
        CBox(b, "woodDark", tx, floorY + 0.03, tz, 0.10, 0.055, 0.62, 0.008)

        -- 每桌 3 把软包餐椅（面向桌心）
        local d = 1.04
        local innerDir = (tx > 0) and 1.0 or -1.0
        AddLoungeChair(b, tx - innerDir * d, floorY, tz, innerDir, 0.0)
        AddLoungeChair(b, tx, floorY, tz - d, 0.0, 1.0)
        AddLoungeChair(b, tx, floorY, tz + d, 0.0, -1.0)

        -- 桌上暖光小台灯 + 2 瓶绿玻璃酒 + 玻璃杯
        AddTableLamp(b, tx, floorY + 0.785, tz)
        Cyl(b, "bottleGreen", 0.032, 0.035, 0.24, 12, tx + 0.26, floorY + 0.905, tz + 0.12)
        Cyl(b, "brass", 0.018, 0.018, 0.025, 10, tx + 0.26, floorY + 1.035, tz + 0.12)
        Cyl(b, "glassClear", 0.038, 0.032, 0.13, 12, tx - 0.24, floorY + 0.85, tz - 0.14, false)

        -- 顶部悬垂暖光锥形吊灯（吊杆顶到天花）
        local lampY = floorY + 2.58
        local rodLen = math.max(0.25, ceilY - lampY - 0.12)
        Box(b, "frame", tx, lampY + 0.12 + rodLen * 0.5, tz, 0.028, rodLen, 0.028)
        Geo(b, "woodLight", ConeGeometry(0.32, 0.24, 18):Translate(tx, lampY, tz))
        FlatTorus(b, "brass", 0.31, 0.015, tx, lampY - 0.11, tz)
        Geo(b, "warmGlow", SphereGeometry(0.065, 10, 8):Translate(tx, lampY - 0.16, tz), false)

        -- 桌子核心碰撞（椅子可轻松绕过，桌子实体不穿模）
        blocks[#blocks + 1] = {
            minX = tx - 0.74, maxX = tx + 0.74,
            minZ = tz - 0.74, maxZ = tz + 0.74,
        }
    end
end

-- ===== 2. 高空威士忌吧台（lounge_bar）=====
---@param b PropBuilder
---@param floorY number
---@param ceilY number
---@param blocks FloorBox[]
function BuildingFurniture.AddLoungeBar(b, floorY, ceilY, blocks)
    local barZ = -7.25
    -- 吧台柜身 + 大理石质感顶面 + 黄铜脚踏横杆 + 柜底暖光氛围条
    CBox(b, "woodDark", 0.0, floorY + 0.48, barZ, 5.80, 0.94, 0.62, 0.018)
    CBox(b, "marbleTop", 0.0, floorY + 0.99, barZ, 6.08, 0.09, 0.86, 0.014)
    Box(b, "themeGlow", 0.0, floorY + 0.06, barZ + 0.34, 5.50, 0.04, 0.03, false)
    Geo(b, "brass", CylinderGeometry(0.024, 0.024, 5.70, 12)
        :ApplyQuaternion(Quaternion(90.0, Vector3.FORWARD))
        :Translate(0.0, floorY + 0.22, barZ + 0.40))
    -- 吧台台面装饰：调酒冰桶 + 摇酒器 + 两杯鸡尾酒
    Cyl(b, "steel", 0.095, 0.082, 0.20, 16, -1.60, floorY + 1.135, barZ)
    Cyl(b, "brass", 0.042, 0.052, 0.22, 14, -1.28, floorY + 1.145, barZ - 0.05)
    AddTableLamp(b, 1.80, floorY + 1.035, barZ)
    AddTableLamp(b, -2.20, floorY + 1.035, barZ)

    -- 4 把高脚吧凳
    local stoolZ = barZ + 0.96
    for _, sx in ipairs({ -1.95, -0.65, 0.65, 1.95 }) do
        Cyl(b, "frame", 0.24, 0.26, 0.04, 16, sx, floorY + 0.02, stoolZ)
        Cyl(b, "frame", 0.042, 0.042, 0.66, 12, sx, floorY + 0.36, stoolZ)
        FlatTorus(b, "brass", 0.17, 0.014, sx, floorY + 0.24, stoolZ)
        Cyl(b, "cushion", 0.23, 0.23, 0.075, 18, sx, floorY + 0.72, stoolZ)
        CBox(b, "woodLight", sx, floorY + 1.02, stoolZ + 0.18, 0.38, 0.11, 0.045, 0.012)
        Box(b, "frame", sx - 0.12, floorY + 0.86, stoolZ + 0.18, 0.03, 0.28, 0.03)
        Box(b, "frame", sx + 0.12, floorY + 0.86, stoolZ + 0.18, 0.03, 0.28, 0.03)
    end

    -- 后墙发光三层威士忌藏酒柜（贴在 z = -9.40 处）
    local backZ = -9.36
    CBox(b, "woodDark", 0.0, floorY + 0.44, backZ + 0.08, 6.20, 0.88, 0.42, 0.014)
    CBox(b, "marbleTop", 0.0, floorY + 0.91, backZ + 0.08, 6.32, 0.06, 0.48, 0.010)
    local shelfYs = { floorY + 1.48, floorY + 2.02, floorY + 2.56 }
    ---@type string[]
    local bottleMats = { "bottleGreen", "bottleAmber", "bottleRed", "bottleBlue" }
    for idx, sy in ipairs(shelfYs) do
        CBox(b, "woodLight", 0.0, sy, backZ + 0.08, 6.00, 0.055, 0.28, 0.008)
        Box(b, "themeGlow", 0.0, sy - 0.045, backZ + 0.16, 5.75, 0.025, 0.025, false)
        for bi = -8, 8 do
            local bx = bi * 0.32 + (idx % 2) * 0.08
            local bMat = bottleMats[((bi + idx + 12) % #bottleMats) + 1] or "bottleGreen"
            local bh = 0.24 + ((bi + idx) % 3) * 0.035
            Cyl(b, bMat, 0.034, 0.038, bh, 12, bx, sy + 0.03 + bh * 0.5, backZ + 0.08)
            Cyl(b, "brass", 0.016, 0.018, 0.03, 10, bx, sy + 0.03 + bh + 0.015, backZ + 0.08)
        end
    end
    -- 顶部吧台吊灯 3 盏
    for _, lx in ipairs({ -1.80, 0.0, 1.80 }) do
        local ly = floorY + 2.66
        local rl = math.max(0.20, ceilY - ly - 0.10)
        Box(b, "frame", lx, ly + 0.10 + rl * 0.5, barZ, 0.025, rl, 0.025)
        Geo(b, "brass", ConeGeometry(0.22, 0.18, 16):Translate(lx, ly, barZ))
        Geo(b, "warmGlow", SphereGeometry(0.055, 10, 8):Translate(lx, ly - 0.12, barZ), false)
    end

    -- 碰撞块：前吧台主体 + 后酒柜底柜
    blocks[#blocks + 1] = { minX = -3.05, maxX = 3.05, minZ = barZ - 0.44, maxZ = barZ + 0.44 }
    blocks[#blocks + 1] = { minX = -3.20, maxX = 3.20, minZ = -9.65, maxZ = -9.05 }
end

-- ===== 3. 和风灯笼打卡墙（lantern_wall）=====
---@param b PropBuilder
---@param floorY number
---@param ceilY number
---@param blocks FloorBox[]
function BuildingFurniture.AddLanternWall(b, floorY, ceilY, blocks)
    -- 天花两列共 10 盏红白相间发光日式灯笼
    local lanternZs = { -7.60, -5.20, -2.80, -0.40, 1.65 }
    for colIdx, lx in ipairs({ -1.55, 1.55 }) do
        -- 纵贯悬线
        Tube(b, "frame", Vector3(lx, ceilY - 0.20, -8.20),
            Vector3(lx, ceilY - 0.20, 2.05), 0.010, 6)
        for rowIdx, lz in ipairs(lanternZs) do
            local ly = ceilY - 0.66
            local isRed = ((colIdx + rowIdx) % 2 == 0)
            local lMat = isRed and "lanternRed" or "lanternCream"
            Box(b, "frame", lx, ceilY - 0.34, lz, 0.014, 0.26, 0.014)
            Cyl(b, "frame", 0.075, 0.075, 0.035, 14, lx, ly + 0.21, lz)
            Cyl(b, "frame", 0.075, 0.075, 0.035, 14, lx, ly - 0.21, lz)
            Geo(b, lMat, SphereGeometry(1.0, 14, 10)
                :Scale(0.19, 0.22, 0.19):Translate(lx, ly, lz), false)
            -- 底部金穗
            Cyl(b, "brass", 0.015, 0.025, 0.11, 8, lx, ly - 0.28, lz, false)
        end
    end

    -- 实墙艺术画框（严格落在实墙区，绝不遮挡落地观景窗！黄铜深框 + 奶油白卡纸画垫 + 高清画芯 + 极简画灯）：
    -- 1) 东墙两窗之间的实墙宽柱（z = -3.60, 宽 2.0 m）挂主画框
    local wallX = 5.71
    local fy = floorY + 1.84
    CBox(b, "brass", wallX, fy + 0.675, -3.60, 0.056, 0.05, 1.00, 0.006)
    CBox(b, "brass", wallX, fy - 0.675, -3.60, 0.056, 0.05, 1.00, 0.006)
    CBox(b, "brass", wallX, fy, -4.075, 0.056, 1.30, 0.05, 0.006)
    CBox(b, "brass", wallX, fy, -3.125, 0.056, 1.30, 0.05, 0.006)
    Box(b, "porcelain", wallX + 0.014, fy, -3.60, 0.018, 1.30, 0.90, false)
    Geo(b, "posterArt1", BoxGeometry(0.004, 1.14, 0.76):Translate(wallX - 0.002, fy, -3.60), false)
    CBox(b, "brass", wallX + 0.015, fy + 0.78, -3.60, 0.030, 0.042, 0.12, 0.004, false)
    Box(b, "brass", wallX - 0.055, fy + 0.79, -3.60, 0.12, 0.014, 0.016, false)
    CBox(b, "brass", wallX - 0.11, fy + 0.78, -3.60, 0.036, 0.026, 0.42, 0.006, false)
    Box(b, "warmGlow", wallX - 0.11, fy + 0.765, -3.60, 0.016, 0.008, 0.36, false)

    -- 2) 后墙左右两侧实墙（x = ±4.35，避开中央威士忌酒柜 [-3.1..+3.1]）对称双画框
    local backWallZ = -9.56
    for idx, bx in ipairs({ -4.35, 4.35 }) do
        local artMat = (idx == 1) and "posterArt2" or "posterArt1"
        CBox(b, "brass", bx, fy + 0.675, backWallZ, 1.00, 0.05, 0.056, 0.006)
        CBox(b, "brass", bx, fy - 0.675, backWallZ, 1.00, 0.05, 0.056, 0.006)
        CBox(b, "brass", bx - 0.475, fy, backWallZ, 0.05, 1.30, 0.056, 0.006)
        CBox(b, "brass", bx + 0.475, fy, backWallZ, 0.05, 1.30, 0.056, 0.006)
        Box(b, "porcelain", bx, fy, backWallZ - 0.014, 0.90, 1.30, 0.018, false)
        Geo(b, artMat, BoxGeometry(0.76, 1.14, 0.004):Translate(bx, fy, backWallZ + 0.002), false)
        CBox(b, "brass", bx, fy + 0.78, backWallZ - 0.015, 0.12, 0.042, 0.030, 0.004, false)
        Box(b, "brass", bx, fy + 0.79, backWallZ + 0.055, 0.016, 0.014, 0.12, false)
        CBox(b, "brass", bx, fy + 0.78, backWallZ + 0.11, 0.42, 0.026, 0.036, 0.006, false)
        Box(b, "warmGlow", bx, fy + 0.765, backWallZ + 0.11, 0.36, 0.008, 0.016, false)
    end

    -- 四角大型落地琴叶榕绿植（留出西墙楼梯口通道）
    local plants = {
        { x = -5.15, z =  2.15 },
        { x =  5.15, z =  2.15 },
        { x =  5.15, z = -8.90 },
        { x = -5.15, z = -8.90 },
    }
    for _, pp in ipairs(plants) do
        AddFloorPlant(b, pp.x, floorY, pp.z)
        blocks[#blocks + 1] = {
            minX = pp.x - 0.28, maxX = pp.x + 0.28,
            minZ = pp.z - 0.28, maxZ = pp.z + 0.28,
        }
    end
end

-- ===== 4. 雨夜观景露台（balcony，玩家可直接推门走出到建筑正前方高空赏雨看烟花！）=====
---@param b PropBuilder
---@param floorY number
---@param blocks FloorBox[]
function BuildingFurniture.AddBalcony(b, floorY, blocks)
    -- 露台底板：x ∈ [-5.30, 5.30], z ∈ [3.68, 5.20]，底托与面层严格上下分层无重叠
    local bw = 10.60
    local bd = 1.52
    local bz = 4.44
    CBox(b, "woodDark", 0.0, floorY - 0.11, bz, bw + 0.12, 0.16, bd + 0.06, 0.010)
    CBox(b, "stairTread", 0.0, floorY - 0.015, bz, bw, 0.03, bd, 0.005)
    -- 下方 4 根斜向承重托臂（紧凑撑在楼板下方，不遮挡 1F 门头主招牌与圆形 Logo）
    for _, sx in ipairs({ -4.60, -1.75, 1.75, 4.60 }) do
        Tube(b, "frame", Vector3(sx, floorY - 0.34, 3.68),
            Vector3(sx, floorY - 0.14, 4.95), 0.036, 10)
    end

    -- 三面通透玻璃 + 黑钢立柱 + 实木扶手护栏（高 1.08 m，安全且完全不挡雨夜视野）
    local railH = 1.08
    local railTopY = floorY + railH
    local frontZ = 5.18
    -- 前栏杆立柱与玻璃
    local postXs = { -5.26, -3.50, -1.75, 0.0, 1.75, 3.50, 5.26 }
    for _, px in ipairs(postXs) do
        CBox(b, "frame", px, floorY + railH * 0.5, frontZ, 0.075, railH, 0.075, 0.008)
    end
    CBox(b, "woodLight", 0.0, railTopY, frontZ, bw + 0.06, 0.07, 0.11, 0.012)
    Box(b, "frame", 0.0, floorY + 0.12, frontZ, bw, 0.05, 0.05)
    Box(b, "glassClear", 0.0, floorY + 0.58, frontZ, bw - 0.16, 0.86, 0.026, false)
    -- 左右侧护栏
    for _, sideX in ipairs({ -5.26, 5.26 }) do
        CBox(b, "frame", sideX, floorY + railH * 0.5, 3.74, 0.075, railH, 0.075, 0.008)
        CBox(b, "woodLight", sideX, railTopY, bz, 0.11, 0.07, bd, 0.012)
        Box(b, "glassClear", sideX, floorY + 0.58, bz, 0.026, 0.86, bd - 0.14, false)
    end

    -- 上方倾斜红钢防雨檐 + 檐下暖光串灯（站露台吹夜风淋不着雨，抬头看雨丝斜落）
    local eaveY = floorY + 2.98
    b:Push(Vector3(0.0, eaveY, 4.46), Quaternion(10.0, Vector3.RIGHT))
    CBox(b, "red", 0.0, 0.0, 0.0, bw + 0.24, 0.10, 1.62, 0.012)
    CBox(b, "frame", 0.0, -0.06, 0.78, bw + 0.24, 0.08, 0.06, 0.008)
    b:Pop()
    -- 串灯 11 颗
    for i = -5, 5 do
        local lx = i * 0.96
        Geo(b, "warmGlow", SphereGeometry(0.036, 10, 8):Translate(lx, eaveY - 0.24, 5.06), false)
    end

    -- 露台左右各一组观景高脚小圆桌 + 两把吧椅 + 暖光桌灯
    for _, side in ipairs({ -1, 1 }) do
        local tx = side * 3.35
        local tz = 4.48
        Cyl(b, "woodLight", 0.36, 0.36, 0.045, 22, tx, floorY + 0.94, tz)
        FlatTorus(b, "brass", 0.35, 0.012, tx, floorY + 0.96, tz)
        Cyl(b, "frame", 0.042, 0.055, 0.90, 14, tx, floorY + 0.47, tz)
        Cyl(b, "frame", 0.22, 0.24, 0.035, 16, tx, floorY + 0.018, tz)
        AddTableLamp(b, tx, floorY + 0.965, tz)
        for _, ox in ipairs({ -0.68, 0.68 }) do
            Cyl(b, "frame", 0.18, 0.20, 0.035, 14, tx + ox, floorY + 0.018, tz)
            Cyl(b, "frame", 0.035, 0.035, 0.62, 10, tx + ox, floorY + 0.33, tz)
            Cyl(b, "cushion", 0.18, 0.18, 0.06, 14, tx + ox, floorY + 0.66, tz)
        end
        blocks[#blocks + 1] = {
            minX = tx - 0.40, maxX = tx + 0.40,
            minZ = tz - 0.40, maxZ = tz + 0.40,
        }
    end
end

return BuildingFurniture
