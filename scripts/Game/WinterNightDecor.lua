-- Game/WinterNightDecor.lua
-- 全场景 3D 梦幻灯线装饰（常驻黑夜点亮）+ 3D 立体冬夜积雪覆盖系统（飘雪天气自动显现）：
--   1. 灯线装饰（RebuildLightStrings）：
--        · 跨街高空悬垂暖金小灯串网（电线杆 ↔ 建筑外立面 ↔ 街道上空）
--        · 建筑 1F~4F 外立面两侧垂直星光灯线 + 每层檐口参差垂坠冰柱灯串（Icicle Fairy Lights）
--        · 顶层女儿墙环绕轮廓星点灯线 + 门前庭院花箱护栏波浪微灯线
--        · 2 盏跨街灯线柔和照地暖金点光源（真实照亮夜街与积雪！）
--   2. 立体积雪系统（RebuildSnowCover）：
--        · 人行道四周厚实有机雪毯（店门正中与台阶留出自然清扫通道）+ 对面街人行道厚雪
--        · 路肩、电线杆脚、路灯底座、护栏底与自动售货机旁自然起伏雪丘
--        · 花箱灌木蓬松雪帽、木护栏顶厚雪条、庭院两把八角大伞雪盖、四盏路灯灯罩雪帽
--        · 1F 雨棚 15° 坡面积雪与波浪雪檐、后厨平顶厚雪、玻璃楼梯塔顶雪盖、2F~4F 窗台雪帽与顶层厚雪
--        · 积雪采用低自发光真实 PBR 材质，在黑夜暗处呈月光银蓝、在路灯与暖窗下泛出温暖金黄光池！
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local WinterNightDecor = {}

---@type Node|nil
local stringsRoot_
---@type Node|nil
local snowRoot_
---@type table<string, Material>|nil
local mats_

---@param diff Color
---@param rough number
---@param metal? number
---@param em? Color
---@return Material
local function MakeMat(diff, rough, metal, em)
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    m:SetShaderParameter("MatDiffColor", Variant(diff))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.30, 0.30, 0.30, 1.0)))
    m:SetShaderParameter("Roughness", Variant(rough))
    m:SetShaderParameter("Metallic", Variant(metal or 0.0))
    if em ~= nil then
        m:SetShaderParameter("MatEmissiveColor", Variant(em))
    end
    return m
end

local function EnsureMaterials()
    if mats_ ~= nil then
        return mats_
    end
    mats_ = {
        -- 真实吃黑夜光影的蓬松积雪（极克制冷蓝月光底色，暗处呈月光银蓝、暖灯下被照成迷人暖金雪池！）
        snow      = MakeMat(Color(0.95, 0.97, 1.00, 1.0), 0.72, 0.0, Color(0.055, 0.075, 0.125, 1.0)),
        snowSoft  = MakeMat(Color(0.90, 0.94, 1.00, 1.0), 0.78, 0.0, Color(0.045, 0.065, 0.115, 1.0)),
        -- 灯串黑色细缆绳与复古黄铜小灯座
        wire      = MakeMat(Color(0.04, 0.045, 0.06, 1.0), 0.60, 0.25),
        socket    = MakeMat(Color(0.45, 0.36, 0.20, 1.0), 0.35, 0.65),
        -- 梦幻发光小灯泡（精准触发电影级 Bloom 柔晕，不糊屏）
        bulbGold  = MakeMat(Color(1.00, 0.88, 0.56, 1.0), 0.15, 0.0, Color(3.60, 2.35, 0.82, 1.0)),
        bulbWarmW = MakeMat(Color(1.00, 0.96, 0.86, 1.0), 0.15, 0.0, Color(3.10, 2.75, 2.05, 1.0)),
        bulbPink  = MakeMat(Color(1.00, 0.72, 0.88, 1.0), 0.15, 0.0, Color(3.30, 1.40, 2.25, 1.0)),
        bulbRed   = MakeMat(Color(1.00, 0.30, 0.24, 1.0), 0.15, 0.0, Color(3.20, 0.55, 0.38, 1.0)),
        bulbIce   = MakeMat(Color(0.76, 0.92, 1.00, 1.0), 0.15, 0.0, Color(1.65, 2.45, 3.30, 1.0)),
    }
    return mats_
end

---@param b PropBuilder
---@param mat string
---@param geo ProceduralGeometry
---@param shadow? boolean
local function Geo(b, mat, geo, shadow)
    b:Add(mat, geo, { castShadows = shadow ~= false })
end

--- 绘制一条优雅悬垂的 3D 灯串线（黑缆绳 + 垂弧小灯座 + 交替发光小灯泡）
---@param b PropBuilder
---@param p0 Vector3
---@param p1 Vector3
---@param sag number 垂弧深度（米）
---@param spacing number 灯泡间距（米）
---@param bulbRadius number 灯泡半径（米）
---@param palette string[] 灯泡材质轮换表
local function AddLightStrand(b, p0, p1, sag, spacing, bulbRadius, palette)
    local dist = (p1 - p0):Length()
    if dist < 0.25 then
        return
    end
    local bulbCount = math.max(2, math.floor(dist / spacing))
    local segs = math.max(8, bulbCount * 2)
    ---@type Vector3[]
    local pts = {}
    for i = 0, segs do
        local t = i / segs
        local x = p0.x + (p1.x - p0.x) * t
        local y = p0.y + (p1.y - p0.y) * t - sag * 4.0 * t * (1.0 - t)
        local z = p0.z + (p1.z - p0.z) * t
        pts[#pts + 1] = Vector3(x, y, z)
    end
    Geo(b, "wire", TubeGeometry(pts, segs, 0.010, 6, false), false)

    for i = 1, bulbCount - 1 do
        local t = i / bulbCount
        local x = p0.x + (p1.x - p0.x) * t
        local y = p0.y + (p1.y - p0.y) * t - sag * 4.0 * t * (1.0 - t)
        local z = p0.z + (p1.z - p0.z) * t
        local mat = palette[((i - 1) % #palette) + 1] or "bulbGold"
        Geo(b, "socket", CylinderGeometry(0.013, 0.015, 0.032, 6):Translate(x, y - 0.022, z), false)
        Geo(b, mat, SphereGeometry(bulbRadius, 8, 6)
            :Scale(1.0, 1.22, 1.0)
            :Translate(x, y - 0.032 - bulbRadius * 0.9, z), false)
    end
end

--- 沿屋檐/窗楣绘制一排参差错落的垂坠冰柱灯线（Icicle Fairy Lights）
---@param b PropBuilder
---@param x0 number
---@param x1 number
---@param y number
---@param z number
---@param step number 水平间隔
---@param palette string[]
local function AddIcicleLights(b, x0, x1, y, z, step, palette)
    -- 顶部横线
    Geo(b, "wire", BoxGeometry(x1 - x0, 0.014, 0.014):Translate((x0 + x1) * 0.5, y, z), false)
    local idx = 0
    local x = x0 + step * 0.4
    while x <= x1 - step * 0.3 do
        idx = idx + 1
        local dropCount = (idx % 3 == 0) and 3 or ((idx % 2 == 0) and 2 or 1)
        local dropLen = 0.16 + dropCount * 0.15
        Geo(b, "wire", BoxGeometry(0.008, dropLen, 0.008):Translate(x, y - dropLen * 0.5, z), false)
        for d = 1, dropCount do
            local by = y - d * 0.16
            local mat = palette[((idx + d) % #palette) + 1] or "bulbWarmW"
            Geo(b, mat, SphereGeometry(0.026, 6, 5):Translate(x, by, z + 0.012), false)
        end
        x = x + step
    end
end

--- 沿建筑外立面垂直立柱拉起一条璀璨垂直光瀑灯线
---@param b PropBuilder
---@param x number
---@param z number
---@param y0 number
---@param y1 number
---@param palette string[]
local function AddVerticalFairyLine(b, x, z, y0, y1, palette)
    Geo(b, "wire", BoxGeometry(0.014, y1 - y0, 0.014):Translate(x, (y0 + y1) * 0.5, z), false)
    local idx = 0
    local y = y0 + 0.28
    while y <= y1 - 0.18 do
        idx = idx + 1
        local mat = palette[(idx % #palette) + 1] or "bulbGold"
        Geo(b, mat, SphereGeometry(0.032, 7, 5):Translate(x, y, z + 0.018), false)
        y = y + 0.46
    end
end

--- 生成柔和起伏的有机积雪丘（若干微扁重叠球体 + 倒角圆底）
---@param b PropBuilder
---@param cx number
---@param baseY number
---@param cz number
---@param rx number
---@param ry number
---@param rz number
---@param mat? string
local function AddSnowMound(b, cx, baseY, cz, rx, ry, rz, mat)
    Geo(b, mat or "snow", SphereGeometry(1.0, 12, 8)
        :Scale(rx, ry, rz)
        :Translate(cx, baseY + ry * 0.32, cz), false)
end

-- =========================================================================
-- 对外 API 1：全场 3D 梦幻灯线装饰（黑夜常驻点亮，随楼层与整栋主题动态更新）
-- =========================================================================
---@param scene Scene
---@param builtFloors integer
---@param styleKey string
function WinterNightDecor.RebuildLightStrings(scene, builtFloors, styleKey)
    if stringsRoot_ ~= nil then
        stringsRoot_:Remove()
        stringsRoot_ = nil
    end
    if scene == nil then
        return
    end

    local mats = EnsureMaterials()
    stringsRoot_ = scene:CreateChild("NightLightStringsRoot")
    local b = PropBuilder.new()

    ---@type string[]
    local pal
    if styleKey == "sakura_pink" then
        pal = { "bulbWarmW", "bulbPink", "bulbGold", "bulbWarmW" }
    elseif styleKey == "christmas_wonder" then
        pal = { "bulbGold", "bulbWarmW", "bulbRed", "bulbGold", "bulbIce" }
    else
        pal = { "bulbGold", "bulbWarmW", "bulbGold" }
    end

    local floors = math.max(1, math.min(4, builtFloors or 2))
    local topRoofY = (floors <= 1) and 6.20 or (6.40 + (floors - 1) * 4.00)

    -- 1. 跨街高空悬垂暖金灯串网（电线杆 ↔ 建筑 1F/2F 外角 ↔ 门前夜街上空）
    -- 横跨正面主街的双弧灯线（东/西主电线杆之间）
    AddLightStrand(b, Vector3(-9.3, 6.45, 11.8), Vector3( 9.5, 6.45, 11.8), 0.72, 0.78, 0.044, pal)
    AddLightStrand(b, Vector3(-9.3, 5.75, 11.8), Vector3( 9.5, 5.75, 11.8), 1.05, 0.85, 0.040, pal)
    -- 门前斜拉星空灯幕（电线杆 → 大楼西南/东南外角，形成优雅拱廊！）
    AddLightStrand(b, Vector3(-9.3, 6.15, 11.8), Vector3(-6.48, 5.90, 3.74), 0.58, 0.68, 0.040, pal)
    AddLightStrand(b, Vector3( 9.5, 6.15, 11.8), Vector3( 6.48, 5.90, 3.74), 0.58, 0.68, 0.040, pal)
    AddLightStrand(b, Vector3(-9.3, 6.45, 11.8), Vector3( 0.00, 6.10, 3.76), 0.78, 0.76, 0.038, pal)
    AddLightStrand(b, Vector3( 9.5, 6.45, 11.8), Vector3( 0.00, 6.10, 3.76), 0.78, 0.76, 0.038, pal)
    -- 东西两侧支路电线杆之间的柔和街灯串
    AddLightStrand(b, Vector3(-9.3, 6.45, 11.8), Vector3(-9.3, 6.45, -11.9), 0.85, 1.10, 0.040, pal)
    AddLightStrand(b, Vector3( 9.5, 6.45, 11.8), Vector3( 9.5, 6.45, -11.9), 0.85, 1.10, 0.040, pal)

    -- 2. 整栋建筑 1F~4F 外立面两侧垂直星光灯线 + 逐层檐口冰柱垂坠灯串
    AddVerticalFairyLine(b, -6.54, 3.76, 0.80, topRoofY + 0.55, pal)
    AddVerticalFairyLine(b,  6.54, 3.76, 0.80, topRoofY + 0.55, pal)
    -- 顶层女儿墙正立面一排华丽垂坠冰柱灯线
    AddIcicleLights(b, -6.30, 6.30, topRoofY + 0.68, 3.76, 0.52, pal)
    -- 每层（2F~topFloor）楼层腰线下方一排精致微灯线
    for f = 2, floors do
        local fy = 6.40 + (f - 2) * 4.00
        AddLightStrand(b, Vector3(-6.40, fy - 0.04, 3.78), Vector3(6.40, fy - 0.04, 3.78), 0.14, 0.58, 0.030, pal)
    end
    -- 东侧后厨附楼檐口小灯串
    AddLightStrand(b, Vector3(6.55, 5.28, -4.12), Vector3(10.65, 5.28, -4.12), 0.16, 0.55, 0.032, pal)

    -- 3. 门前庭院木护栏花箱沿线缠绕暖金小灯线（框出温馨发光露天小剧场！）
    AddLightStrand(b, Vector3(-6.20, 1.07, 8.38), Vector3(-1.72, 1.07, 8.38), 0.14, 0.42, 0.028, pal)
    AddLightStrand(b, Vector3( 1.72, 1.07, 8.38), Vector3( 6.20, 1.07, 8.38), 0.14, 0.42, 0.028, pal)
    AddLightStrand(b, Vector3(-6.26, 1.07, 5.32), Vector3(-6.26, 1.07, 8.20), 0.12, 0.44, 0.028, pal)
    AddLightStrand(b, Vector3( 6.26, 1.07, 5.32), Vector3( 6.26, 1.07, 8.20), 0.12, 0.44, 0.028, pal)

    PropBuilder.Attach(stringsRoot_, b:Build(), mats)

    -- 4. 跨街灯串真实照地柔和暖金光源（2 盏分布街前左右，零重叠闪烁，真实把夜街和积雪照出暖金氛围！）
    local lightCol = (styleKey == "sakura_pink")
        and Color(1.00, 0.78, 0.88, 1.0)
        or Color(1.00, 0.72, 0.36, 1.0)
    for idx, lx in ipairs({ -4.5, 4.5 }) do
        local ln = stringsRoot_:CreateChild("StringLightGlow_" .. tostring(idx))
        ln.position = Vector3(lx, 5.10, 9.60)
        local lt = ln:CreateComponent("Light") --[[@as Light]]
        lt.lightType = LIGHT_POINT
        lt.color = lightCol
        lt.brightness = 6.2
        lt.range = 11.5
        lt.castShadows = false
    end
end

-- =========================================================================
-- 对外 API 2：全场景 3D 立体积雪系统（飘雪天气 mode=="snow" 时自动呈现）
-- =========================================================================
---@param scene Scene
---@param builtFloors integer
---@param enabled boolean
function WinterNightDecor.RebuildSnowCover(scene, builtFloors, enabled)
    if snowRoot_ ~= nil then
        snowRoot_:Remove()
        snowRoot_ = nil
    end
    if not enabled or scene == nil then
        return
    end

    local mats = EnsureMaterials()
    snowRoot_ = scene:CreateChild("WinterSnowCoverRoot")
    local b = PropBuilder.new()

    local SW_Y = 0.052  -- 人行道石板面顶高 0.05，微抬 2mm 防共面
    local RD_Y = -0.008 -- 马路沥青顶高

    -- 1. 环屋人行道自然积雪毯（门前斑马线主通道 x∈[-1.55, +1.55] 留出清扫步道，两侧及四周银装素裹！）
    -- 西侧人行道厚雪毯
    Geo(b, "snow", ChamferBoxGeometry(2.15, 0.075, 19.6, 0.032):Translate(-7.58, SW_Y + 0.025, 0.65), false)
    -- 东侧人行道厚雪毯（避开厨房附楼）
    Geo(b, "snow", ChamferBoxGeometry(2.10, 0.075, 14.4, 0.032):Translate( 7.58, SW_Y + 0.025, 3.25), false)
    -- 正面路缘左右两侧厚雪毯（护栏花箱前方至路缘石，大门正中留清扫通路）
    Geo(b, "snow", ChamferBoxGeometry(6.90, 0.070, 2.22, 0.030):Translate(-5.10, SW_Y + 0.022, 9.52), false)
    Geo(b, "snow", ChamferBoxGeometry(6.90, 0.070, 2.22, 0.030):Translate( 5.10, SW_Y + 0.022, 9.52), false)
    -- 后街人行道厚雪毯
    Geo(b, "snow", ChamferBoxGeometry(17.2, 0.080, 1.35, 0.034):Translate( 0.00, SW_Y + 0.026, -10.82), false)
    -- 街道对面整条人行道厚雪覆盖（远景超级有冬日小镇实景感！）
    Geo(b, "snow", ChamferBoxGeometry(29.8, 0.090, 2.26, 0.036):Translate( 0.00, SW_Y + 0.030, 17.16), false)

    -- 2. 沿路缘石、电线杆脚、护栏底与街角簇状自然堆雪（多球错落叠加，彻底避免孤立规则椭圆感！）
    local function AddSnowCluster(cx, baseY, cz, spreadX, spreadZ, baseR, h)
        AddSnowMound(b, cx, baseY, cz, baseR, h, baseR * 0.92, "snow")
        AddSnowMound(b, cx + spreadX * 0.55, baseY, cz + spreadZ * 0.45, baseR * 0.72, h * 0.78, baseR * 0.68, "snowSoft")
        AddSnowMound(b, cx - spreadX * 0.50, baseY, cz - spreadZ * 0.42, baseR * 0.64, h * 0.70, baseR * 0.62, "snow")
    end

    -- 门前左右路缘边自然雪堆簇（自然衬托清扫出的门口石板通道）
    AddSnowCluster(-2.20, SW_Y, 9.88, 0.55, 0.28, 0.62, 0.20)
    AddSnowCluster( 2.25, SW_Y, 9.88, 0.55, 0.28, 0.62, 0.20)
    AddSnowCluster(-5.80, SW_Y, 9.96, 0.85, 0.32, 0.76, 0.24)
    AddSnowCluster( 5.80, SW_Y, 9.96, 0.85, 0.32, 0.76, 0.24)
    -- 紧贴东西人行道外缘路缘石的连续细软积雪缘带（自然融在人行道与马路交界处，不再突兀躺路中间）
    Geo(b, "snowSoft", ChamferBoxGeometry(0.55, 0.085, 19.2, 0.04):Translate(-8.82, RD_Y + 0.032, 0.65), false)
    Geo(b, "snowSoft", ChamferBoxGeometry(0.55, 0.085, 13.8, 0.04):Translate( 8.82, RD_Y + 0.032, 3.25), false)
    -- 紧贴对面人行道前沿路缘石的细雪缘带
    Geo(b, "snowSoft", ChamferBoxGeometry(11.6, 0.090, 0.62, 0.04):Translate(-8.80, RD_Y + 0.035, 15.86), false)
    Geo(b, "snowSoft", ChamferBoxGeometry(11.6, 0.090, 0.62, 0.04):Translate( 8.80, RD_Y + 0.035, 15.86), false)
    -- 四根主电线杆脚与售货机旁自然积雪簇
    AddSnowCluster(-9.30, RD_Y, 11.75, 0.55, 0.45, 0.72, 0.28)
    AddSnowCluster( 9.48, RD_Y, 11.75, 0.55, 0.45, 0.72, 0.28)
    AddSnowCluster(-10.15, RD_Y, 10.95, 0.45, 0.38, 0.58, 0.22)
    -- 门前庭院台阶两端角落小雪堆
    AddSnowCluster(-5.88, 0.14, 5.78, 0.26, 0.22, 0.34, 0.12)
    AddSnowCluster( 5.88, 0.14, 5.78, 0.26, 0.22, 0.34, 0.12)

    -- 3. 门前庭院木护栏顶扶手厚雪条 + 花箱灌木丛蓬松雪帽
    -- 左右两段正面花箱（x = ±3.95, z = 8.35, w = 4.5）
    for _, fx in ipairs({ -3.95, 3.95 }) do
        Geo(b, "snow", ChamferBoxGeometry(4.46, 0.065, 0.125, 0.028):Translate(fx, 1.11, 8.35), false)
        for i = -6, 6 do
            local sx = fx + i * 0.33
            local r = 0.16 + ((math.abs(i) % 3) * 0.03)
            Geo(b, "snow", SphereGeometry(r, 9, 7)
                :Scale(1.25, 0.56, 0.95)
                :Translate(sx, 0.94 + ((i % 2) * 0.05), 8.35 + ((i % 2 == 0) and 0.06 or -0.06)), false)
        end
    end
    -- 左右两段侧花箱（x = ±6.25, z = 6.75, w = 2.9）
    for _, fx in ipairs({ -6.25, 6.25 }) do
        Geo(b, "snow", ChamferBoxGeometry(0.125, 0.065, 2.86, 0.028):Translate(fx, 1.11, 6.75), false)
        for i = -3, 3 do
            local sz = 6.75 + i * 0.38
            Geo(b, "snow", SphereGeometry(0.17, 9, 7)
                :Scale(0.95, 0.56, 1.25)
                :Translate(fx, 0.95 + ((i % 2) * 0.04), sz), false)
        end
    end

    -- 4. 庭院两把八角大伞顶雪帽与伞坡柔雪圈
    for _, umb in ipairs({ { -3.20, 5.95 }, { 3.25, 6.05 } }) do
        local ux, uz = umb[1], umb[2]
        -- 顶帽柔雪盖
        Geo(b, "snow", ConeGeometry(0.43, 0.16, 8):Translate(ux, 2.71, uz), false)
        -- 伞坡中段一圈自然积雪环（保留外檐红白/粉白花纹！）
        Geo(b, "snow", TorusGeometry(0.74, 0.055, 8, 16)
            :ApplyQuaternion(Quaternion(90, Vector3.RIGHT))
            :Translate(ux, 2.44, uz), false)
    end

    -- 5. 四盏复古路灯六角灯罩雪帽 + 自动售货机顶厚雪
    local lamps = {
        { -9.6, 12.9,  20 },
        {  9.8, 12.9, -20 },
        { -13.4, 16.35,  20 },
        {  13.6, 16.35, -20 },
    }
    for _, lp in ipairs(lamps) do
        b:Push(Vector3(lp[1], -0.02, lp[2]), Quaternion(lp[3], Vector3.UP))
        Geo(b, "snow", ConeGeometry(0.29, 0.12, 6):Translate(1.12, 3.99, 0), false)
        b:Pop()
    end
    Geo(b, "snow", ChamferBoxGeometry(1.18, 0.09, 0.78, 0.035):Translate(-10.15, 2.02, 11.55), false)

    -- 6. 1F 门前雨棚 15° 坡面厚雪盖 + 前檐童话波浪雪檐
    b:Push(Vector3(0.0, 3.92, 4.48), Quaternion(15.0, Vector3.RIGHT))
    Geo(b, "snow", ChamferBoxGeometry(13.68, 0.095, 1.78, 0.04):Translate(0.0, 0.195, -0.02), false)
    for i = 0, 18 do
        local sx = -6.45 + i * (12.90 / 18)
        local r = 0.135 + (i % 2) * 0.045
        Geo(b, "snow", SphereGeometry(r, 9, 7)
            :Scale(1.38, 0.72, 0.70)
            :Translate(sx, 0.14 - (i % 3) * 0.02, 0.90), false)
    end
    b:Pop()

    -- 7. 后厨附楼平屋顶厚雪 + 西侧玻璃楼梯塔屋顶厚雪 + 2F~4F 窗台雪帽 + 顶层主屋顶厚雪波浪雪檐
    Geo(b, "snow", ChamferBoxGeometry(4.40, 0.14, 6.20, 0.05):Translate(8.45, 5.44, -7.15), false)
    local floors = math.max(1, math.min(4, builtFloors or 2))
    local topRoofY = (floors <= 1) and 6.20 or (6.40 + (floors - 1) * 4.00)
    if floors >= 2 then
        local stairTopY = 6.40 + (floors - 1) * 4.00
        Geo(b, "snow", ChamferBoxGeometry(2.68, 0.14, 7.04, 0.05):Translate(-7.79, stairTopY + 0.06, -7.49), false)
    end
    -- 2F~4F 每层正立面窗台与花箱上覆一层绵软积雪
    for f = 2, floors do
        local fy = 6.40 + (f - 2) * 4.00
        for _, sx in ipairs({ -3.80, 3.80 }) do
            Geo(b, "snow", ChamferBoxGeometry(2.38, 0.085, 0.32, 0.035):Translate(sx, fy + 1.01, 4.10), false)
        end
    end
    -- 顶层主屋顶厚实积雪毯 + 女儿墙前檐与两侧厚雪波浪檐
    Geo(b, "snow", ChamferBoxGeometry(12.70, 0.16, 13.30, 0.06):Translate(0.0, topRoofY + 0.30, -3.25), false)
    Geo(b, "snow", ChamferBoxGeometry(13.24, 0.15, 0.44, 0.045):Translate(0.0, topRoofY + 0.82, 3.56), false)
    for i = 0, 18 do
        local sx = -6.22 + i * (12.44 / 18)
        local r = 0.16 + (i % 2) * 0.055
        Geo(b, "snow", SphereGeometry(r, 10, 8)
            :Scale(1.38, 0.78, 0.68)
            :Translate(sx, topRoofY + 0.73 - (i % 3) * 0.025, 3.76), false)
    end
    Geo(b, "snow", ChamferBoxGeometry(0.44, 0.15, 13.75, 0.045):Translate(-6.34, topRoofY + 0.82, -3.25), false)
    Geo(b, "snow", ChamferBoxGeometry(0.44, 0.15, 13.75, 0.045):Translate( 6.34, topRoofY + 0.82, -3.25), false)

    PropBuilder.Attach(snowRoot_, b:Build(), mats)
end

return WinterNightDecor
