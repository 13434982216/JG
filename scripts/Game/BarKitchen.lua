-- 吧台左侧（+X）外接的后厨附楼：
-- 在主楼左墙靠酒柜一端开一道门洞（z∈[DOOR_Z0, DOOR_Z1]），门外沿主楼外墙接出一间
-- 3.75 m 高的砖面厨房附楼（内部净高 3.4 m）：后墙整排不锈钢操作台 + 双眼燃气灶、
-- 中式铁炒锅、汤锅、水槽、抽油烟机，中央备餐岛台（烤串托盘 / 切配 / 盘子），
-- 东墙冰箱，西墙储物货架，屋顶排烟管。所有零件走 PropBuilder 合批。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")

local BarKitchen = {}

-- 与 HouseScene / Player 共享的几何常量（改动时三处自动跟随）
BarKitchen.FLOOR_Y = 0.57
BarKitchen.DOOR_Z0 = -9.10
BarKitchen.DOOR_Z1 = -7.50
BarKitchen.DOOR_TOP = 0.57 + 2.15
BarKitchen.Z0 = -10.24   -- 附楼后外墙外皮（与主楼后墙齐平）
BarKitchen.Z1 = -4.10    -- 附楼前外墙外皮
BarKitchen.X1 = 12.20    -- 附楼东外墙外皮
BarKitchen.WALL_TOP = 3.75
BarKitchen.ROOF_TOP = 4.05

local FLOOR_Y = BarKitchen.FLOOR_Y
local DOOR_Z0 = BarKitchen.DOOR_Z0
local DOOR_Z1 = BarKitchen.DOOR_Z1
local DOOR_TOP = BarKitchen.DOOR_TOP
local KZ0 = BarKitchen.Z0
local KZ1 = BarKitchen.Z1
local KX1 = BarKitchen.X1
local WALL_TOP = BarKitchen.WALL_TOP

-- 附楼内部净空
local KX0 = 6.58            -- 主楼左墙外皮
local WALL_T = 0.28
local CEIL_Y = 3.40
local IX0 = 6.62            -- 西侧内衬完成面
local IX1 = KX1 - WALL_T    -- 11.92 东墙内表面
local IZ0 = KZ0 + WALL_T    -- -9.96 后墙内表面
local IZ1 = KZ1 - WALL_T    -- -4.38 前墙内表面
local CT = FLOOR_Y + 0.90   -- 操作台面高度 1.47

-- L 型洗碗区共享几何常量（供 Game/Dishwash.lua 对齐，避免写两份魔法数字）
BarKitchen.CT = CT
BarKitchen.SINK_BOTTOM_Y = CT - 0.18  -- 下沉槽底顶面 1.29
BarKitchen.LEFT_SINK_X = 10.72        -- 左槽（浸泡/刷洗）中心 X
BarKitchen.RIGHT_SINK_X = 11.38       -- 右槽（高压冲洗）中心 X
BarKitchen.SINK_Z = -9.635            -- 双槽中心 Z
BarKitchen.DIRTY_X = 9.95             -- 水槽左侧脏盘暂存区中心 X
BarKitchen.DIRTY_Z = -9.58            -- 脏盘暂存区中心 Z
BarKitchen.RACK_X = 11.56             -- 东墙 L 型台面沥水架中心 X
BarKitchen.RACK_Z0 = -9.00            -- 第 1 个干净盘插槽 Z
BarKitchen.RACK_STEP = 0.14           -- 沥水架盘槽间距
BarKitchen.RACK_SLOTS = 8             -- 沥水架总插槽数
BarKitchen.STERILIZER_X = 11.58       -- 东墙商用消毒碗柜中心 X
BarKitchen.STERILIZER_Z = -6.57       -- 东墙商用消毒碗柜中心 Z

-- ===== 通用几何工具（与 HouseScene 同一套 PropBuilder 管线） =====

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
    b:Add(mat, ChamferBoxGeometry(w, h, d, chamfer or 0.008):Translate(x, y, z), {
        color = Color.WHITE, castShadows = castShadows ~= false,
    })
end

---@param b PropBuilder
---@param mat string
---@param geometry ProceduralGeometry
---@param castShadows? boolean
local function Geo(b, mat, geometry, castShadows)
    b:Add(mat, geometry, {
        color = Color.WHITE, castShadows = castShadows ~= false,
    })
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

--- 水平圆环（锅沿等）
---@param b PropBuilder
---@param mat string
---@param radius number
---@param tube number
---@param x number
---@param y number
---@param z number
local function RingFlat(b, mat, radius, tube, x, y, z)
    Geo(b, mat, TorusGeometry(radius, tube, 8, 28)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT)):Translate(x, y, z))
end

--- 两点间圆管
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

-- ===== 厨房专用材质 =====

---@param materials table<string, Material>
local function CreateKitchenMaterials(materials)
    ---@param name string
    ---@param preset string
    ---@param opts table
    local function Bake(name, preset, opts)
        opts.vertexColor = true
        materials[name] = TextureBaker.CreateMaterial(preset, opts)
    end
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

    -- 厨房地坪：环氧地坪（耐磨工业厨房地面）
    Bake("ktFloor", "floor_epoxy",
        { color = Color(0.92, 0.86, 0.74, 1.0), uvMeters = Vector2(5.6, 5.8),
          roughnessScale = 0.90, macro = false })
    -- 内墙：干净的奶油色刷漆墙面
    Solid("ktWall", Color(0.80, 0.74, 0.60, 1.0), 0.88)
    -- 不锈钢台面/设备：拉丝钢
    Bake("ktSteel", "steel_bare",
        { color = Color(0.66, 0.69, 0.72, 1.0), roughnessScale = 1.0 })
    -- 深色设备/踢脚/把手
    Bake("ktDark", "steel_dark", { color = Color(0.36, 0.38, 0.41, 1.0) })
    -- 纸箱（货架备货）
    Bake("ktCardboard", "cardboard", { color = Color(0.78, 0.66, 0.48, 1.0) })

    -- 吸顶灯/灯带：暖白自发光
    Solid("ktLight", Color(0.98, 0.95, 0.88, 1.0), 0.30, 0.0, Color(2.5, 2.35, 1.95, 1.0))
    -- 铸铁锅具/烤盘
    Solid("ktIron", Color(0.055, 0.055, 0.06, 1.0), 0.46, 0.55)
    Solid("ktCharcoal", Color(0.022, 0.022, 0.025, 1.0), 0.82)
    -- 珐琅红锅（色彩点缀）
    Solid("ktRedEnamel", Color(0.58, 0.10, 0.08, 1.0), 0.30, 0.0, Color(0.07, 0.012, 0.01, 1.0))
    -- 食材
    Solid("ktTomato", Color(0.76, 0.12, 0.08, 1.0), 0.44)
    Solid("ktEgg", Color(0.93, 0.89, 0.79, 1.0), 0.55)
    Solid("ktScallion", Color(0.19, 0.46, 0.15, 1.0), 0.66)
    -- L 型洗碗区专用材质（洗洁精瓶 / 防滑胶垫 / 冷热阀 / 消毒柜玻璃与 UV 灯 / 干抹布）
    Solid("ktSoapBottle", Color(0.20, 0.72, 0.55, 0.86), 0.14, 0.0, nil, true)
    Solid("ktRubberMat", Color(0.15, 0.20, 0.25, 1.0), 0.84)
    Solid("ktRedValve", Color(0.82, 0.16, 0.14, 1.0), 0.36)
    Solid("ktBlueValve", Color(0.14, 0.46, 0.86, 1.0), 0.36)
    Solid("ktUvGlass", Color(0.22, 0.36, 0.50, 0.38), 0.08, 0.12, nil, true)
    Solid("ktUvGlow", Color(0.56, 0.84, 1.0, 1.0), 0.28, 0.0, Color(0.55, 1.15, 1.90, 1.0))
    Solid("ktTowel", Color(0.90, 0.86, 0.76, 1.0), 0.90)
end

-- ===== 砖面外立面 =====

--- 沿 X 方向铺砖的立面（前/后外墙），砖长 0.48、层高 0.265，与主楼一致
---@param b PropBuilder
---@param faceZ number
---@param x0 number
---@param x1 number
---@param y0 number
---@param yTop number
local function BrickRowsX(b, faceZ, x0, x1, y0, yTop)
    local y = y0
    local row = 0
    while y < yTop do
        local x = x0 - (row % 2) * 0.27
        while x < x1 do
            local left = math.max(x, x0)
            local right = math.min(x + 0.48, x1)
            if right - left > 0.16 then
                local choice = (row + math.floor((x + 12.0) * 2.0)) % 3
                local mat = choice == 0 and "brickA" or (choice == 1 and "brickB" or "brickC")
                Box(b, mat, (left + right) * 0.5, y, faceZ, right - left, 0.19, 0.07)
            end
            x = x + 0.54
        end
        row = row + 1
        y = y + 0.265
    end
end

--- 沿 Z 方向铺砖的立面（东外墙）
---@param b PropBuilder
---@param faceX number
---@param z0 number
---@param z1 number
---@param y0 number
---@param yTop number
local function BrickRowsZ(b, faceX, z0, z1, y0, yTop)
    local y = y0
    local row = 0
    while y < yTop do
        local z = z0 - (row % 2) * 0.27
        while z < z1 do
            local back = math.max(z, z0)
            local front = math.min(z + 0.48, z1)
            if front - back > 0.16 then
                local choice = (row + math.floor((z + 12.0) * 2.0)) % 3
                local mat = choice == 0 and "brickA" or (choice == 1 and "brickB" or "brickC")
                Box(b, mat, faceX, y, (back + front) * 0.5, 0.07, 0.19, front - back)
            end
            z = z + 0.54
        end
        row = row + 1
        y = y + 0.265
    end
end

-- ===== 附楼壳体：台基、地坪、外墙、内衬、吊顶、屋面、砖面 =====

---@param b PropBuilder
local function BuildShell(b)
    local midX = (KX0 + KX1) * 0.5          -- 9.39
    local midZ = (KZ0 + KZ1) * 0.5          -- -7.17
    local depth = KZ1 - KZ0                 -- 6.14
    local width = KX1 - KX0                 -- 5.62

    -- 台基（压在原右侧人行道/马路边角上）+ 厨房地坪
    Box(b, "bkConcrete", midX, 0.265, midZ, width + 0.28, 0.57, depth + 0.28)
    Box(b, "ktFloor", midX, FLOOR_Y - 0.035, midZ, width + 0.12, 0.07, depth + 0.12)
    -- 门洞不锈钢门槛压条（吧台木地板 → 厨房地坪）
    Box(b, "bkSteel", 6.20, FLOOR_Y + 0.003, (DOOR_Z0 + DOOR_Z1) * 0.5,
        0.84, 0.006, DOOR_Z1 - DOOR_Z0)

    -- 三面外墙（贴主楼左墙的西面由主楼墙体和内衬封闭）
    Box(b, "mortar", KX1 - WALL_T * 0.5, WALL_TOP * 0.5, midZ,
        WALL_T, WALL_TOP, depth)
    Box(b, "mortar", midX, WALL_TOP * 0.5, KZ0 + WALL_T * 0.5,
        width, WALL_TOP, WALL_T)
    Box(b, "mortar", midX, WALL_TOP * 0.5, KZ1 - WALL_T * 0.5,
        width, WALL_TOP, WALL_T)

    -- 室内墙面内衬（ktWall 0.04 厚，净高 FLOOR_Y..CEIL_Y）
    local wallH = CEIL_Y - FLOOR_Y
    local wallY = (FLOOR_Y + CEIL_Y) * 0.5
    local innerD = IZ1 - IZ0               -- 5.58
    local innerW = IX1 - IX0               -- 5.30
    local innerCX = (IX0 + IX1) * 0.5      -- 9.27
    local innerCZ = (IZ0 + IZ1) * 0.5      -- -7.17
    Box(b, "ktWall", IX1 - 0.02, wallY, innerCZ, 0.04, wallH, innerD)
    Box(b, "ktWall", innerCX, wallY, IZ0 + 0.02, innerW, wallH, 0.04)
    Box(b, "ktWall", innerCX, wallY, IZ1 - 0.02, innerW, wallH, 0.04)
    -- 西侧内衬（主楼左墙厨房面）在门洞处断开：门后段、门前段、门楣上段
    local westX = KX0 + 0.02
    local backLen = DOOR_Z0 - IZ0
    Box(b, "ktWall", westX, wallY, (IZ0 + DOOR_Z0) * 0.5, 0.04, wallH, backLen)
    local frontLen = IZ1 - DOOR_Z1
    Box(b, "ktWall", westX, wallY, (DOOR_Z1 + IZ1) * 0.5, 0.04, wallH, frontLen)
    local lintelH = CEIL_Y - DOOR_TOP
    Box(b, "ktWall", westX, (DOOR_TOP + CEIL_Y) * 0.5, (DOOR_Z0 + DOOR_Z1) * 0.5,
        0.04, lintelH, DOOR_Z1 - DOOR_Z0)

    -- 不锈钢踢脚线（贴墙 8 cm 高，收住墙地接缝）
    local skY = FLOOR_Y + 0.04
    Box(b, "ktSteel", IX1 - 0.015, skY, innerCZ, 0.03, 0.08, innerD)
    Box(b, "ktSteel", innerCX, skY, IZ0 + 0.015, innerW, 0.08, 0.03)
    Box(b, "ktSteel", innerCX, skY, IZ1 - 0.015, innerW, 0.08, 0.03)
    Box(b, "ktSteel", IX0 + 0.015, skY, (IZ0 + DOOR_Z0) * 0.5, 0.03, 0.08, DOOR_Z0 - IZ0)
    Box(b, "ktSteel", IX0 + 0.015, skY, (DOOR_Z1 + IZ1) * 0.5, 0.03, 0.08, IZ1 - DOOR_Z1)

    -- 吊顶 + 木梁
    Box(b, "ktWall", innerCX, CEIL_Y + 0.10, innerCZ, innerW, 0.20, innerD)
    for _, bz in ipairs({ -8.50, -7.17, -5.84 }) do
        CBox(b, "bkWoodFurn", innerCX, CEIL_Y - 0.06, bz, innerW, 0.12, 0.12, 0.01)
    end

    -- 平屋面 + 压顶（共享 base 材质便于整栋换装同步纯白）
    Box(b, "kitchenRoof", midX, WALL_TOP + 0.15, midZ, width + 0.32, 0.30, depth + 0.40)
    Box(b, "base", midX, WALL_TOP + 0.33, midZ, width + 0.36, 0.06, depth + 0.44)

    -- 屋顶排烟管（接抽油烟机位置）
    Cyl(b, "ktSteel", 0.16, 0.16, 0.95, 18, 8.70, 4.50, -9.78)
    Cyl(b, "ktSteel", 0.24, 0.20, 0.10, 18, 8.70, 5.02, -9.78)
    Geo(b, "ktSteel", ConeGeometry(0.24, 0.14, 18):Translate(8.70, 5.14, -9.78))

    -- 砖面外立面（与主楼同款砖色与错缝）
    BrickRowsZ(b, KX1 + 0.035, KZ0 + 0.08, KZ1 - 0.08, FLOOR_Y + 0.10, WALL_TOP - 0.05)
    BrickRowsX(b, KZ0 - 0.035, KX0 + 0.08, KX1 - 0.08, FLOOR_Y + 0.10, WALL_TOP - 0.05)
    BrickRowsX(b, KZ1 + 0.035, KX0 + 0.08, KX1 - 0.08, FLOOR_Y + 0.10, WALL_TOP - 0.05)

    -- 东外墙通风百叶（不锈钢外框 + 深色叶片）
    CBox(b, "ktSteel", KX1 + 0.10, 2.75, -6.40, 0.06, 0.44, 0.70, 0.008)
    for i = 0, 3 do
        Box(b, "ktDark", KX1 + 0.135, 2.61 + i * 0.095, -6.40, 0.02, 0.045, 0.58)
    end
end

-- ===== 门洞：木门框 + 吧台侧「厨房」门牌 =====

---@param b PropBuilder
---@param atlas any
local function BuildDoorway(b, atlas)
    local doorMidZ = (DOOR_Z0 + DOOR_Z1) * 0.5
    local doorH = DOOR_TOP - FLOOR_Y
    local doorY = (FLOOR_Y + DOOR_TOP) * 0.5
    -- 门框（贯穿主楼左墙厚度 5.75..6.58，两侧各出 3~6 cm 收口）
    CBox(b, "bkWoodFurn", 6.18, doorY, DOOR_Z0 + 0.05, 0.92, doorH, 0.10, 0.01)
    CBox(b, "bkWoodFurn", 6.18, doorY, DOOR_Z1 - 0.05, 0.92, doorH, 0.10, 0.01)
    CBox(b, "bkWoodFurn", 6.18, DOOR_TOP + 0.06, doorMidZ, 0.92, 0.12, DOOR_Z1 - DOOR_Z0, 0.01)
    -- 吧台侧门头压条
    CBox(b, "bkWoodFurn", 5.735, DOOR_TOP + 0.18, doorMidZ, 0.03, 0.10, 1.78, 0.006)

    -- 门牌背板 + 贴花（面向吧台内 -X）
    CBox(b, "bkWoodFurn", 5.735, 3.30, doorMidZ, 0.03, 0.44, 1.32, 0.006)
    if atlas ~= nil then
        local decalAtlas = atlas --[[@as any]]
        Geo(b, "decal",
            decalAtlas:MapUV(decalAtlas:Plane("kitchenSign", 0.34), "kitchenSign")
                :ApplyQuaternion(Quaternion(Vector3(0, 0, -1), Vector3(-1, 0, 0)))
                :Translate(5.712, 3.30, doorMidZ),
            false)
    end
end

-- ===== 厨房设备与陈设 =====

---@param b PropBuilder
---@param bGlass PropBuilder 半透明装饰件（洗洁精瓶 / 消毒柜玻璃门），独立合批防深度排序穿帮
---@param atlas any
local function BuildKitchenInterior(b, bGlass, atlas)
    -- ===== 后墙整排操作台（z -9.96..-9.29，台面顶 CT=1.47） =====
    local BACK_Z = -9.66
    -- 踢脚 + 深色柜体（顶面收到 1.25，给右端下沉双槽水槽留出完整槽腔）
    Box(b, "ktDark", 9.40, FLOOR_Y + 0.05, -9.62, 4.62, 0.10, 0.54)
    CBox(b, "ktDark", 9.40, (FLOOR_Y + 0.10 + 1.25) * 0.5, BACK_Z, 4.70, 0.58, 0.60, 0.008)
    -- 前脸上沿不锈钢水槽围裙板（y 1.25..1.40，视觉连贯又不遮挡槽腔内部）
    CBox(b, "ktSteel", 9.40, 1.325, -9.355, 4.76, 0.15, 0.05, 0.006)
    local doorW = 0.62
    local doorStep = 0.64
    local firstDoorX = 7.05 + 0.12 + doorW * 0.5 -- 7.48
    for i = 0, 6 do
        local dx = firstDoorX + i * doorStep
        CBox(b, "ktSteel", dx, 0.955, -9.345, doorW, 0.57, 0.03, 0.008)
        Box(b, "ktDark", dx, 1.18, -9.322, 0.30, 0.025, 0.025)
        for _, sx in ipairs({ -0.13, 0.13 }) do
            Box(b, "ktDark", dx + sx, 1.18, -9.330, 0.02, 0.02, 0.02)
        end
    end

    -- 围绕真正下沉双槽水槽的不锈钢台面（无盖板遮洞、无共面冲突）
    local STOVE_Z = -9.64
    local SINK_Z = BarKitchen.SINK_Z
    local SINK_BTM = BarKitchen.SINK_BOTTOM_Y
    local LEFT_SX = BarKitchen.LEFT_SINK_X
    local RIGHT_SX = BarKitchen.RIGHT_SINK_X
    -- 左侧主台面（x 6.97..10.42，覆盖案板 + 灶台 + 脏盘暂存区）
    CBox(b, "ktSteel", 8.695, CT - 0.035, -9.64, 3.45, 0.07, 0.70, 0.010)
    -- 水槽东侧收边（x 11.68..11.88）
    CBox(b, "ktSteel", 11.78, CT - 0.035, -9.64, 0.20, 0.07, 0.70, 0.008)
    -- 水槽后缘（z -9.99..-9.85）与前缘（z -9.42..-9.29）
    CBox(b, "ktSteel", 11.05, CT - 0.035, -9.92, 1.26, 0.07, 0.14, 0.008)
    CBox(b, "ktSteel", 11.05, CT - 0.035, -9.355, 1.26, 0.07, 0.13, 0.008)
    -- 双槽中间隔梁（x 11.02..11.08）
    CBox(b, "ktSteel", 11.05, CT - 0.035, SINK_Z, 0.06, 0.07, 0.43, 0.006)

    -- 后墙瓷砖挡水板（台面到吊柜下沿）+ 勾缝
    Box(b, "porcelainW", 9.42, CT + 0.45, -9.90, 4.86, 0.90, 0.02)
    Box(b, "ktDark", 9.42, CT + 0.915, -9.895, 4.90, 0.03, 0.03)
    for i = 0, 9 do
        local gx = 7.15 + i * 0.50
        if gx < 11.80 then
            Box(b, "ktDark", gx, CT + 0.45, -9.888, 0.008, 0.90, 0.006, false)
        end
    end

    -- 燃气灶（x 7.95..9.45）：黑色面板 + 两个炉头 + 十字锅架 + 前脸旋钮
    Box(b, "ktCharcoal", 8.70, CT + 0.008, STOVE_Z, 1.50, 0.016, 0.56)
    for _, bx in ipairs({ 8.34, 9.06 }) do
        Cyl(b, "ktIron", 0.135, 0.145, 0.022, 20, bx, CT + 0.025, STOVE_Z)
        Cyl(b, "ktSteel", 0.068, 0.075, 0.014, 18, bx, CT + 0.042, STOVE_Z)
        for _, ang in ipairs({ 45, 135 }) do
            b:Push(Vector3(bx, CT + 0.05, STOVE_Z), Quaternion(ang, Vector3.UP))
            Box(b, "ktDark", 0, 0, 0, 0.40, 0.014, 0.028)
            b:Pop()
        end
        -- 灶前旋钮（朝 +Z 面向厨师）
        b:Push(Vector3(bx, 1.325, -9.322), Quaternion(90.0, Vector3.RIGHT))
        Cyl(b, "ktDark", 0.036, 0.038, 0.03, 16, 0, 0, 0)
        b:Pop()
        Box(b, "ktSteel", bx, 1.325, -9.303, 0.010, 0.032, 0.008)
    end

    -- 左灶眼的中式铁炒锅由 Game/FriedRice.lua 创建（锅体、火苗、食材与颠锅动画），
    -- 右灶眼汤锅是后厨陈设，同样由 FriedRice.lua 创建。

    -- ===== 下沉式商用双槽洗碗池（左槽浸泡刷洗 x=10.72 / 右槽高压冲洗 x=11.38） =====
    -- 槽底与四面内壁（下沉至 SINK_BTM=1.29）
    local basinH = (CT - 0.04) - SINK_BTM
    local basinMidY = SINK_BTM + basinH * 0.5
    Box(b, "ktSteel", 11.05, SINK_BTM - 0.012, SINK_Z, 1.30, 0.024, 0.46)
    -- 外周槽壁（后/前/左/右）与中央分隔壁
    Box(b, "ktSteel", 11.05, basinMidY, -9.855, 1.28, basinH, 0.016)
    Box(b, "ktSteel", 11.05, basinMidY, -9.415, 1.28, basinH, 0.016)
    Box(b, "ktSteel", 10.415, basinMidY, SINK_Z, 0.016, basinH, 0.44)
    Box(b, "ktSteel", 11.685, basinMidY, SINK_Z, 0.016, basinH, 0.44)
    Box(b, "ktSteel", 11.05, basinMidY, SINK_Z, 0.044, basinH, 0.44)
    -- 双槽下水口滤网
    for _, sx in ipairs({ LEFT_SX, RIGHT_SX }) do
        Cyl(b, "ktDark", 0.044, 0.044, 0.008, 18, sx, SINK_BTM + 0.004, SINK_Z)
        RingFlat(b, "ktSteel", 0.044, 0.006, sx, SINK_BTM + 0.007, SINK_Z)
        Cyl(b, "ktSteel", 0.024, 0.024, 0.010, 14, sx, SINK_BTM + 0.006, SINK_Z)
    end
    -- 水槽上方不锈钢挡水护沿
    Box(b, "ktSteel", 11.05, CT + 0.035, -9.89, 1.32, 0.07, 0.025)

    -- 商业高压预冲洗鹅颈花洒 + 左槽常规鹅颈龙头（基座立在两槽中间后沿 x=11.05, z=-9.88）
    local fx, fz = 11.05, -9.88
    Cyl(b, "ktSteel", 0.036, 0.042, 0.03, 16, fx, CT + 0.015, fz)
    Box(b, "ktSteel", fx, CT + 0.06, fz, 0.24, 0.045, 0.045)
    -- 红热/蓝冷双水阀拨片
    Cyl(b, "ktRedValve", 0.020, 0.020, 0.026, 12, fx - 0.11, CT + 0.095, fz)
    Box(b, "ktRedValve", fx - 0.11, CT + 0.11, fz + 0.028, 0.014, 0.014, 0.056)
    Cyl(b, "ktBlueValve", 0.020, 0.020, 0.026, 12, fx + 0.11, CT + 0.095, fz)
    Box(b, "ktBlueValve", fx + 0.11, CT + 0.11, fz + 0.028, 0.014, 0.014, 0.056)
    -- 左槽注水龙头（弯向 LEFT_SX=10.72, SINK_Z=-9.635）
    Geo(b, "ktSteel", TubeGeometry({
        Vector3(fx - 0.05, CT + 0.07, fz),
        Vector3(fx - 0.10, CT + 0.30, fz + 0.02),
        Vector3(LEFT_SX + 0.04, CT + 0.34, SINK_Z - 0.05),
        Vector3(LEFT_SX, CT + 0.26, SINK_Z),
    }, 18, 0.014, 10, false))
    Cyl(b, "ktDark", 0.016, 0.019, 0.024, 12, LEFT_SX, CT + 0.25, SINK_Z)
    -- 右槽高压预冲洗弹簧花洒（高挑主立管 + 弹簧环 + 喷淋握柄，悬在 RIGHT_SX=11.38 上方）
    Tube(b, "ktSteel", Vector3(fx + 0.03, CT + 0.07, fz), Vector3(fx + 0.03, CT + 0.50, fz), 0.018, 12)
    -- 靠墙加固短支架
    Tube(b, "ktDark", Vector3(fx + 0.03, CT + 0.34, -9.90), Vector3(fx + 0.03, CT + 0.34, fz), 0.012, 8)
    for ci = 0, 6 do
        RingFlat(b, "ktSteel", 0.027, 0.005, fx + 0.03, CT + 0.18 + ci * 0.042, fz)
    end
    Geo(b, "ktSteel", TubeGeometry({
        Vector3(fx + 0.03, CT + 0.50, fz),
        Vector3(fx + 0.12, CT + 0.61, fz + 0.06),
        Vector3(RIGHT_SX - 0.03, CT + 0.58, SINK_Z - 0.04),
        Vector3(RIGHT_SX, CT + 0.42, SINK_Z),
    }, 20, 0.014, 10, false))
    -- 高压花洒黑色防烫握把 + 不锈钢宽幅喷盘
    Cyl(b, "ktDark", 0.020, 0.022, 0.08, 12, RIGHT_SX, CT + 0.39, SINK_Z)
    Cyl(b, "ktSteel", 0.024, 0.042, 0.045, 16, RIGHT_SX, CT + 0.34, SINK_Z)
    Cyl(b, "ktDark", 0.038, 0.038, 0.008, 16, RIGHT_SX, CT + 0.315, SINK_Z)

    -- 脏盘暂存区（水槽左侧台面 x=9.95, z=-9.58）：防滑硅胶垫 + 洗洁精瓶 + 清洁篮
    CBox(b, "ktRubberMat", BarKitchen.DIRTY_X, CT + 0.006, BarKitchen.DIRTY_Z, 0.56, 0.012, 0.44, 0.004)
    -- 洗洁精瓶（半透明瓶身进 bGlass，白泵头进 b）
    Cyl(bGlass, "ktSoapBottle", 0.038, 0.042, 0.16, 16, 10.28, CT + 0.08, -9.83)
    Cyl(b, "porcelainW", 0.018, 0.022, 0.032, 12, 10.28, CT + 0.175, -9.83)
    Box(b, "porcelainW", 10.28, CT + 0.195, -9.805, 0.014, 0.014, 0.055)
    -- 洁具小篮（放钢丝球/小刷）
    CBox(b, "ktSteel", 9.96, CT + 0.035, -9.84, 0.24, 0.07, 0.10, 0.006)
    Geo(b, "ktSteel", SphereGeometry(0.032, 10, 8):Scale(1.1, 0.75, 1.0)
        :Translate(9.90, CT + 0.068, -9.84))

    -- ===== 东墙 L 型洗碗延伸区：不锈钢沥水台 + 厨余残渣桶 + 商用消毒碗柜 =====
    -- 1. L 型沥水台（x 11.24..11.88, z -9.29..-7.84，与后墙台面无缝转角）
    local EX = 11.56
    local EZ0, EZ1 = -9.29, -7.84
    local EZC = (EZ0 + EZ1) * 0.5
    local ELEN = EZ1 - EZ0
    Box(b, "ktDark", EX + 0.02, FLOOR_Y + 0.05, EZC, 0.54, 0.10, ELEN - 0.06)
    CBox(b, "ktDark", EX, (FLOOR_Y + 0.10 + 1.40) * 0.5, EZC, 0.60, 0.73, ELEN - 0.04, 0.008)
    for i = 0, 1 do
        local dz = EZ0 + 0.38 + i * 0.68
        CBox(b, "ktSteel", 11.255, 1.02, dz, 0.03, 0.70, 0.64, 0.008)
        Box(b, "ktDark", 11.232, 1.28, dz, 0.025, 0.025, 0.28)
    end
    CBox(b, "ktSteel", EX, CT - 0.035, EZC, 0.64, 0.07, ELEN, 0.010)
    -- 沥水台面：深灰排水胶垫 + 8 格不锈钢立式沥水盘架
    CBox(b, "ktRubberMat", BarKitchen.RACK_X, CT + 0.007, -8.51, 0.48, 0.014, 1.22, 0.004)
    local rackMinZ = BarKitchen.RACK_Z0 - BarKitchen.RACK_STEP * 0.5
    local rackMaxZ = BarKitchen.RACK_Z0 + (BarKitchen.RACK_SLOTS - 0.5) * BarKitchen.RACK_STEP
    local rackMidZ = (rackMinZ + rackMaxZ) * 0.5
    local rackLen = rackMaxZ - rackMinZ
    -- 沥水架外框（两侧底栏 + 两侧上护栏）
    for _, rx in ipairs({ BarKitchen.RACK_X - 0.19, BarKitchen.RACK_X + 0.19 }) do
        Box(b, "ktSteel", rx, CT + 0.030, rackMidZ, 0.016, 0.018, rackLen + 0.02)
        Box(b, "ktSteel", rx, CT + 0.135, rackMidZ, 0.014, 0.014, rackLen + 0.02)
        for _, rz in ipairs({ rackMinZ, rackMaxZ }) do
            Box(b, "ktSteel", rx, CT + 0.082, rz, 0.016, 0.115, 0.016)
        end
    end
    -- 9 根分隔细钢条，清晰划出 8 个餐盘卡槽
    for si = 0, BarKitchen.RACK_SLOTS do
        local sz = rackMinZ + si * BarKitchen.RACK_STEP
        Box(b, "ktSteel", BarKitchen.RACK_X, CT + 0.030, sz, 0.38, 0.012, 0.012)
        Box(b, "ktSteel", BarKitchen.RACK_X, CT + 0.092, sz, 0.38, 0.010, 0.010)
    end
    -- 东墙瓷砖挡水板（与后墙挡水板无缝转角，覆盖 z -9.90..-7.84）
    Box(b, "porcelainW", 11.87, CT + 0.45, -8.87, 0.02, 0.90, 2.06)
    Box(b, "ktDark", 11.865, CT + 0.915, -8.87, 0.03, 0.03, 2.08)
    for j = 0, 3 do
        local gz = -9.60 + j * 0.50
        Box(b, "ktDark", 11.858, CT + 0.45, gz, 0.006, 0.90, 0.008, false)
    end
    -- 东墙上方「洗碗区 · DISHWASH」门牌（贴在瓷砖压条上方，平视清晰入画）
    CBox(b, "ktDark", 11.875, 2.55, -8.56, 0.03, 0.34, 1.00, 0.006)
    if atlas ~= nil then
        local decalAtlas = atlas --[[@as any]]
        Geo(b, "decal",
            decalAtlas:MapUV(decalAtlas:Plane("dishwashSign", 0.28), "dishwashSign")
                :ApplyQuaternion(Quaternion(Vector3(0, 0, -1), Vector3(-1, 0, 0)))
                :Translate(11.855, 2.55, -8.56),
            false)
    end

    -- 2. 厨余残渣滤水桶（紧靠沥水台南侧，x=11.56, z=-7.52）
    local TR_X, TR_Z = 11.56, -7.52
    Cyl(b, "ktSteel", 0.18, 0.16, 0.58, 22, TR_X, FLOOR_Y + 0.29, TR_Z)
    RingFlat(b, "ktDark", 0.18, 0.014, TR_X, FLOOR_Y + 0.58, TR_Z)
    Cyl(b, "ktDark", 0.165, 0.165, 0.02, 20, TR_X, FLOOR_Y + 0.57, TR_Z)
    Box(b, "ktDark", TR_X - 0.17, FLOOR_Y + 0.035, TR_Z, 0.07, 0.024, 0.10) -- 脚踏板

    -- 3. 商用立式不锈钢消毒碗柜（x 11.28..11.88, z -7.12..-6.02，与冰箱间留 0.46m 间距）
    local ST_X = BarKitchen.STERILIZER_X
    local ST_Z = BarKitchen.STERILIZER_Z
    local ST_H = 1.44
    local ST_MID_Y = FLOOR_Y + ST_H * 0.5
    -- 机身外框（背板 + 顶底板 + 两侧板，留出内部空腔透出柔和 UV 消毒光）
    Box(b, "ktSteel", 11.85, ST_MID_Y, ST_Z, 0.06, ST_H, 1.10)
    CBox(b, "ktSteel", ST_X, FLOOR_Y + 0.05, ST_Z, 0.60, 0.10, 1.10, 0.008)
    CBox(b, "ktSteel", ST_X, FLOOR_Y + ST_H - 0.06, ST_Z, 0.60, 0.12, 1.10, 0.008)
    Box(b, "ktSteel", ST_X, ST_MID_Y, ST_Z - 0.52, 0.60, ST_H, 0.06)
    Box(b, "ktSteel", ST_X, ST_MID_Y, ST_Z + 0.52, 0.60, ST_H, 0.06)
    -- 顶部深色控制面板 + UV 工作指示灯
    Box(b, "ktDark", 11.275, FLOOR_Y + ST_H - 0.06, ST_Z, 0.02, 0.07, 0.94)
    Box(b, "ktUvGlow", 11.262, FLOOR_Y + ST_H - 0.06, ST_Z - 0.28, 0.012, 0.024, 0.12, false)
    -- 内部双层不锈钢隔板 + 紫外杀菌柔光条 + 备用餐碟
    for _, sy in ipairs({ FLOOR_Y + 0.50, FLOOR_Y + 0.94 }) do
        Box(b, "ktSteel", ST_X + 0.04, sy, ST_Z, 0.48, 0.024, 0.96)
        Box(b, "ktUvGlow", 11.79, sy + 0.36, ST_Z, 0.02, 0.022, 0.82, false)
        for k = 0, 3 do
            Cyl(b, "porcelainW", 0.11, 0.11, 0.016, 18, ST_X + 0.02, sy + 0.022 + k * 0.018, ST_Z - 0.24)
            Cyl(b, "porcelainW", 0.11, 0.11, 0.016, 18, ST_X + 0.02, sy + 0.022 + k * 0.018, ST_Z + 0.22)
        end
    end
    -- 前门金属边框 + 拉手 + 半透茶蓝玻璃门（玻璃进 bGlass）
    for _, sz in ipairs({ -0.26, 0.26 }) do
        Box(b, "ktDark", 11.285, FLOOR_Y + 0.72, ST_Z + sz, 0.025, 1.18, 0.035) -- 中竖框
        Box(b, "ktDark", 11.258, FLOOR_Y + 0.72, ST_Z + sz * 0.22, 0.022, 0.42, 0.022) -- 门把手
        Box(bGlass, "ktUvGlass", 11.295, FLOOR_Y + 0.72, ST_Z + sz, 0.016, 1.16, 0.47, false)
    end
    -- 消毒柜顶面：叠放两块浅米干擦盘抹布
    CBox(b, "ktTowel", ST_X - 0.04, FLOOR_Y + ST_H + 0.018, ST_Z - 0.22, 0.28, 0.028, 0.24, 0.006)
    CBox(b, "ktTowel", ST_X - 0.02, FLOOR_Y + ST_H + 0.046, ST_Z - 0.21, 0.26, 0.024, 0.22, 0.006)

    -- 左段台面：案板（案板上的蛋碗、鸡蛋、生米碗、葱花小碟是动态做菜道具，由 Game/FriedRice.lua 创建，用于铁锅蛋炒饭）
    CBox(b, "bkWoodLight", 7.50, CT + 0.025, -9.58, 0.66, 0.045, 0.44, 0.01)

    -- 左段墙面：不锈钢置物架 + 调料瓶罐 + 挂杆厨具
    Box(b, "ktSteel", 7.48, 2.22, -9.79, 0.92, 0.04, 0.24)
    for _, sx in ipairs({ 7.10, 7.86 }) do
        Box(b, "ktDark", sx, 2.14, -9.88, 0.03, 0.12, 0.14)
    end
    Cyl(b, "bottleGreen", 0.045, 0.045, 0.20, 14, 7.22, 2.34, -9.79)
    Cyl(b, "ktDark", 0.018, 0.022, 0.06, 10, 7.22, 2.47, -9.79)
    Cyl(b, "bottleAmber", 0.05, 0.05, 0.22, 14, 7.38, 2.35, -9.78)
    Cyl(b, "ktDark", 0.018, 0.022, 0.06, 10, 7.38, 2.49, -9.78)
    Cyl(b, "porcelainW", 0.06, 0.055, 0.14, 14, 7.58, 2.31, -9.79)
    Cyl(b, "porcelainW", 0.05, 0.045, 0.12, 14, 7.74, 2.30, -9.78)
    Cyl(b, "ktSteel", 0.055, 0.055, 0.16, 14, 7.88, 2.32, -9.79)
    Tube(b, "ktSteel", Vector3(7.06, 1.98, -9.88), Vector3(7.92, 1.98, -9.88), 0.012, 10)
    for i, ux in ipairs({ 7.18, 7.46, 7.74 }) do
        Tube(b, "ktSteel", Vector3(ux, 1.98, -9.88), Vector3(ux, 1.66, -9.88), 0.008, 8)
        if i == 1 then
            CBox(b, "ktSteel", ux, 1.58, -9.88, 0.10, 0.14, 0.012, 0.004)
        elseif i == 2 then
            Geo(b, "ktSteel", SphereGeometry(0.06, 12, 10):Scale(1.0, 0.6, 0.5)
                :Translate(ux, 1.62, -9.88))
        else
            CBox(b, "ktDark", ux, 1.60, -9.88, 0.08, 0.10, 0.016, 0.004)
        end
    end

    -- 右段墙面：不锈钢置物架（上移到 2.40，给高挑预冲洗花洒留足空间）+ 盘子/碗/罐
    Box(b, "ktSteel", 10.95, 2.40, -9.79, 1.40, 0.04, 0.24)
    for _, sx in ipairs({ 10.35, 11.55 }) do
        Box(b, "ktDark", sx, 2.32, -9.88, 0.03, 0.12, 0.14)
    end
    for i = 0, 4 do
        Cyl(b, "porcelainW", 0.14, 0.14, 0.016, 20, 10.68, 2.428 + i * 0.018, -9.78)
    end
    Cyl(b, "porcelainW", 0.10, 0.07, 0.08, 18, 10.68, 2.52, -9.78)
    Cyl(b, "porcelainW", 0.10, 0.07, 0.08, 18, 10.68, 2.61, -9.78)
    Cyl(b, "ktSteel", 0.09, 0.09, 0.20, 16, 11.18, 2.52, -9.79)
    Cyl(b, "porcelainW", 0.07, 0.07, 0.16, 16, 11.42, 2.50, -9.79)

    -- 抽油烟机（灶台正上方）：大罩 + 上箱 + 到顶风管 + 底面灯带
    CBox(b, "ktSteel", 8.70, 2.50, -9.70, 1.50, 0.30, 0.54, 0.02)
    CBox(b, "ktSteel", 8.70, 2.92, -9.80, 0.86, 0.54, 0.34, 0.015)
    Box(b, "ktSteel", 8.70, 3.30, -9.80, 0.34, 0.22, 0.26)
    Box(b, "ktLight", 8.70, 2.342, -9.68, 1.10, 0.016, 0.20, false)

    -- ===== 中央备餐岛台（x 7.98..10.22，z -7.22..-6.38） =====
    local IX = 9.10
    local IZ = -6.80
    CBox(b, "ktSteel", IX, CT - 0.03, IZ, 2.24, 0.06, 0.84, 0.012)
    for _, sx in ipairs({ -1.02, 1.02 }) do
        for _, sz in ipairs({ -0.34, 0.34 }) do
            CBox(b, "ktSteel", IX + sx, 0.99, IZ + sz, 0.07, 0.84, 0.07, 0.008)
        end
    end
    Box(b, "ktSteel", IX, 0.86, IZ, 1.96, 0.04, 0.68)
    -- 下层：木箱 + 汤锅
    CBox(b, "bkWoodLight", IX - 0.62, 1.05, IZ, 0.56, 0.34, 0.44, 0.01)
    Cyl(b, "ktSteel", 0.17, 0.16, 0.26, 20, IX + 0.45, 1.01, IZ)
    -- 台面左：不锈钢托盘 + 5 根烤串（本店招牌备料）
    CBox(b, "ktSteel", IX - 0.55, CT + 0.015, IZ, 0.64, 0.03, 0.52, 0.008)
    for i = 0, 4 do
        local sz = IZ - 0.16 + i * 0.08
        Box(b, "bkWoodLight", IX - 0.55, CT + 0.04, sz, 0.42, 0.008, 0.012)
        for k = -1, 1 do
            CBox(b, "foodMeat", IX - 0.55 + k * 0.12, CT + 0.055, sz, 0.07, 0.034, 0.045, 0.006)
        end
    end
    -- 台面右：番茄鸡蛋备料碗 + 一摞盘子
    Cyl(b, "porcelainW", 0.18, 0.11, 0.11, 20, IX + 0.45, CT + 0.055, IZ + 0.08)
    Geo(b, "ktTomato", SphereGeometry(0.05, 14, 10):Scale(1.0, 0.85, 1.0)
        :Translate(IX + 0.40, CT + 0.13, IZ + 0.05))
    Geo(b, "ktTomato", SphereGeometry(0.046, 14, 10):Scale(1.0, 0.85, 1.0)
        :Translate(IX + 0.52, CT + 0.125, IZ + 0.12))
    Geo(b, "ktEgg", SphereGeometry(0.036, 12, 10):Scale(1.0, 0.85, 1.0)
        :Translate(IX + 0.46, CT + 0.13, IZ + 0.17))
    Geo(b, "ktScallion", SphereGeometry(0.03, 10, 8):Scale(1.4, 0.5, 0.8)
        :Translate(IX + 0.36, CT + 0.13, IZ + 0.15))
    for i = 0, 4 do
        Cyl(b, "porcelainW", 0.135, 0.135, 0.014, 22, IX + 0.92, CT + 0.008 + i * 0.016, IZ - 0.15)
    end
    Cyl(b, "porcelainW", 0.10, 0.08, 0.07, 18, IX + 0.92, CT + 0.12, IZ - 0.15)

    -- 岛台上方吊顶挂锅架（高于视线，不挡第一人称视角）
    for _, sx in ipairs({ 8.30, 9.90 }) do
        Tube(b, "ktDark", Vector3(sx, CEIL_Y, IZ), Vector3(sx, 2.85, IZ), 0.012, 8)
    end
    Tube(b, "ktDark", Vector3(8.24, 2.85, IZ), Vector3(9.96, 2.85, IZ), 0.014, 10)
    local pans = { { x = 8.55, r = 0.17 }, { x = 9.10, r = 0.14 }, { x = 9.65, r = 0.115 } }
    for _, p in ipairs(pans) do
        Tube(b, "ktDark", Vector3(p.x, 2.85, IZ), Vector3(p.x, 2.62, IZ), 0.008, 8)
        b:Push(Vector3(p.x, 2.50, IZ), Quaternion(90.0, Vector3.RIGHT))
        Cyl(b, "ktIron", p.r, p.r * 0.82, 0.06, 22, 0, 0, 0)
        b:Pop()
    end

    -- ===== 冰箱（东墙靠前：x 11.22..11.90，z -5.56..-4.44） =====
    local FR_X = 11.56
    local FR_Z = -5.00
    CBox(b, "ktSteel", FR_X, 1.57, FR_Z, 0.68, 2.00, 1.12, 0.015)
    Box(b, "ktDark", 11.21, FLOOR_Y + 0.05, FR_Z, 0.03, 0.10, 1.04)
    for _, sz in ipairs({ -0.28, 0.28 }) do
        CBox(b, "ktSteel", 11.195, 1.57, FR_Z + sz, 0.05, 1.88, 0.52, 0.012)
        Box(b, "ktDark", 11.165, 1.55, FR_Z + sz * 0.30, 0.03, 0.80, 0.03)
    end
    -- 冰箱顶：纸箱 + 汤桶
    CBox(b, "ktCardboard", 11.55, 2.72, -5.22, 0.42, 0.28, 0.36, 0.008)
    CBox(b, "ktCardboard", 11.58, 2.70, -4.82, 0.36, 0.24, 0.30, 0.008)
    Cyl(b, "ktSteel", 0.14, 0.14, 0.22, 18, 11.55, 2.68, -4.55)

    -- ===== 西墙（吧台隔墙）储物货架（z -7.30..-4.70，x 6.63..7.05） =====
    local SH_X = 6.84
    local SH_Z0 = -7.30
    local SH_Z1 = -4.70
    local SH_ZC = (SH_Z0 + SH_Z1) * 0.5
    local SH_LEN = SH_Z1 - SH_Z0
    for _, px in ipairs({ 6.66, 7.02 }) do
        for _, pz in ipairs({ SH_Z0 + 0.04, SH_Z1 - 0.04 }) do
            Box(b, "ktSteel", px, 1.50, pz, 0.05, 1.90, 0.05)
        end
    end
    for _, sy in ipairs({ 0.70, 1.35, 2.00, 2.42 }) do
        Box(b, "ktSteel", SH_X, sy, SH_ZC, 0.42, 0.04, SH_LEN)
    end
    -- 底层：米袋 + 木箱
    Geo(b, "ktWall", SphereGeometry(1.0, 16, 12):Scale(0.16, 0.21, 0.22)
        :Translate(SH_X, 0.93, -6.86))
    CBox(b, "bkWoodLight", SH_X, 0.86, -6.30, 0.34, 0.28, 0.46, 0.008)
    -- 中层：汤锅、油瓶、碗摞、储物罐
    Cyl(b, "ktSteel", 0.13, 0.12, 0.20, 20, SH_X, 1.47, -7.00)
    Cyl(b, "ktSteel", 0.10, 0.09, 0.16, 18, SH_X, 1.45, -6.68)
    Cyl(b, "bottleGreen", 0.045, 0.045, 0.26, 14, SH_X, 1.50, -6.30)
    Cyl(b, "bottleAmber", 0.048, 0.048, 0.24, 14, SH_X, 1.49, -6.16)
    Cyl(b, "bottleDark", 0.042, 0.042, 0.22, 14, SH_X, 1.48, -6.02)
    for i = 0, 3 do
        Cyl(b, "porcelainW", 0.11, 0.085, 0.055, 18, SH_X, 1.40 + i * 0.05, -5.62)
    end
    Cyl(b, "porcelainW", 0.07, 0.07, 0.16, 16, SH_X, 1.45, -5.25)
    Cyl(b, "porcelainW", 0.065, 0.065, 0.14, 16, SH_X, 1.44, -5.06)
    Cyl(b, "ktSteel", 0.07, 0.07, 0.18, 16, SH_X, 1.46, -4.88)
    -- 顶层：纸箱 + 锅
    CBox(b, "ktCardboard", SH_X, 2.17, -6.90, 0.36, 0.30, 0.50, 0.008)
    CBox(b, "ktCardboard", SH_X, 2.15, -6.30, 0.36, 0.26, 0.42, 0.008)
    CBox(b, "ktCardboard", SH_X, 2.13, -5.74, 0.34, 0.22, 0.36, 0.008)
    Cyl(b, "ktSteel", 0.11, 0.10, 0.20, 18, SH_X, 2.12, -5.16)

    -- 垃圾桶（前左角）
    Cyl(b, "ktSteel", 0.17, 0.15, 0.52, 20, 7.38, FLOOR_Y + 0.26, -4.62)
    RingFlat(b, "ktDark", 0.17, 0.012, 7.38, FLOOR_Y + 0.52, -4.62)
    Cyl(b, "ktDark", 0.16, 0.17, 0.03, 20, 7.38, FLOOR_Y + 0.535, -4.62)

    -- 吸顶灯两盏（深色边框 + 暖白发光面板）
    for _, p in ipairs({ { 8.40, -6.20 }, { 10.20, -8.30 } }) do
        Box(b, "ktDark", p[1], 3.385, p[2], 0.98, 0.025, 0.42)
        Box(b, "ktLight", p[1], 3.368, p[2], 0.90, 0.02, 0.34, false)
    end
end

-- ===== 厨房灯光 =====

---@param scene Scene
---@param name string
---@param pos Vector3
---@param color Color
---@param brightness number
---@param range number
local function AddPointLight(scene, name, pos, color, brightness, range)
    local node = scene:CreateChild(name)
    node.position = pos
    local light = node:CreateComponent("Light")
    light.lightType = LIGHT_POINT
    light.color = color
    light.brightness = brightness
    light.range = range
    light.castShadows = false
end

---@param scene Scene
local function BuildLights(scene)
    AddPointLight(scene, "KitchenCeilingA", Vector3(8.50, 3.05, -6.20),
        Color(1.0, 0.86, 0.68, 1.0), 4.2, 6.2)
    AddPointLight(scene, "KitchenCeilingB", Vector3(10.10, 3.05, -8.20),
        Color(1.0, 0.86, 0.68, 1.0), 4.0, 6.0)
    AddPointLight(scene, "KitchenHood", Vector3(8.70, 2.15, -9.55),
        Color(1.0, 0.62, 0.32, 1.0), 2.4, 3.2)
    -- 洗碗区清爽暖白顶灯：照亮双槽水面、泡泡与东墙沥水架高光
    AddPointLight(scene, "KitchenSinkLight", Vector3(11.05, 2.55, -8.85),
        Color(0.95, 0.96, 1.0, 1.0), 3.2, 4.4)
end

--- 搭建后厨附楼与门洞。由 HouseScene.Start 调用一次。
---@param scene Scene
---@param materials table<string, Material>
---@param atlas any 酒标/门牌贴花图集（DecalAtlas）
function BarKitchen.Build(scene, materials, atlas)
    CreateKitchenMaterials(materials)
    local shell = PropBuilder.new()
    local interior = PropBuilder.new()
    local interiorGlass = PropBuilder.new()
    local doorway = PropBuilder.new()

    BuildShell(shell)
    BuildDoorway(doorway, atlas)
    BuildKitchenInterior(interior, interiorGlass, atlas)
    BuildLights(scene)

    local root = scene:CreateChild("BarKitchenAnnex")
    PropBuilder.Attach(root, shell:Build(), materials)
    PropBuilder.Attach(root, interior:Build(), materials)
    PropBuilder.Attach(root, interiorGlass:Build(), materials)
    PropBuilder.Attach(root, doorway:Build(), materials)
    print("[BarKitchen] 左侧墙厨房门洞与后厨附楼已搭建（含下沉双槽洗碗池 + 东墙 L 型沥水台与商用消毒柜）")
end

return BarKitchen
