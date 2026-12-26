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
---@type Material|nil
local roadSnowMat_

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
        -- 精致 3D 雪人专属材质组（蓬松手堆雪体 / 复古黑绒礼帽 / 针织红白围巾 / 鲜橙胡萝卜 / 亮黑煤球 / 树枝 / 腮红 / 暖金提灯）
        smSnow    = MakeMat(Color(0.97, 0.985, 1.00, 1.0), 0.76, 0.0, Color(0.085, 0.11, 0.165, 1.0)),
        smHat     = MakeMat(Color(0.065, 0.070, 0.095, 1.0), 0.78, 0.05, Color(0.012, 0.014, 0.020, 1.0)),
        smScarfR  = MakeMat(Color(0.84, 0.085, 0.11, 1.0), 0.82, 0.0, Color(0.14, 0.012, 0.015, 1.0)),
        smScarfW  = MakeMat(Color(0.98, 0.94, 0.86, 1.0), 0.82, 0.0, Color(0.16, 0.14, 0.11, 1.0)),
        smCarrot  = MakeMat(Color(0.98, 0.42, 0.06, 1.0), 0.52, 0.0, Color(0.24, 0.08, 0.01, 1.0)),
        smCoal    = MakeMat(Color(0.04, 0.04, 0.05, 1.0), 0.22, 0.12),
        smEyeSpec = MakeMat(Color(1.00, 1.00, 1.00, 1.0), 0.10, 0.0, Color(0.95, 0.98, 1.00, 1.0)),
        smBlush   = MakeMat(Color(1.00, 0.56, 0.62, 1.0), 0.85, 0.0, Color(0.22, 0.07, 0.09, 1.0)),
        smTwig    = MakeMat(Color(0.26, 0.14, 0.07, 1.0), 0.88, 0.0, Color(0.03, 0.015, 0.008, 1.0)),
        smHollyG  = MakeMat(Color(0.05, 0.34, 0.14, 1.0), 0.64, 0.0, Color(0.01, 0.07, 0.028, 1.0)),
        smBrass   = MakeMat(Color(0.88, 0.68, 0.26, 1.0), 0.26, 0.72, Color(0.16, 0.11, 0.03, 1.0)),
    }
    return mats_
end

---@return Material
local function EnsureRoadSnowMaterial()
    if roadSnowMat_ ~= nil then
        return roadSnowMat_
    end
    local m = Material:new()
    if m:SetSurfaceShader("Shaders/BLGL/RoadSnow.shader") then
        m:SetDepthBias(BiasParameters(-0.00002, -1.0))
        print("[WinterNightDecor] RoadSnow.shader 全环屋写实车辙路面积雪着色器已加载")
    else
        print("[WinterNightDecor] WARNING: RoadSnow.shader 加载失败，回退柔和积雪材质")
        m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
        m:SetShaderParameter("MatDiffColor", Variant(Color(0.92, 0.95, 1.00, 1.0)))
        m:SetShaderParameter("MatEmissiveColor", Variant(Color(0.05, 0.07, 0.12, 1.0)))
        m:SetShaderParameter("Roughness", Variant(0.78))
    end
    roadSnowMat_ = m
    return roadSnowMat_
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

--- 高精细 3D 童话雪人雕塑（高约 1.54m）：
---   · LatheGeometry 连续手堆感三节圆润胖雪身 + 融地雪裙底座（告别生硬几何球叠罗汉！）
---   · 亮黑煤球大眼带雪眸高光点 + 多节车削胡萝卜长鼻 + 7 颗弯弯笑嘴 + 粉嫩小腮红 + 3 颗煤球大纽扣
---   · 微歪 11° 复古黑绒高礼帽（曲线帽檐 + 红缎带 + 金帽扣 + 两片冬青叶三颗红浆果 + 帽顶积雪）
---   · 红白条纹厚实针织围巾（双层环颈 + 围巾结 + 两根自然贴胸垂坠飘带与末端流苏）
---   · 自然弯曲分叉树枝双臂（左臂扬起热情招手，右臂稳稳提着一盏真实发光的复古暖金小提灯！）
---@param b PropBuilder
---@param root Node
---@param cx number
---@param baseY number
---@param cz number
---@param yawDeg number 面向角度（度，0 = 朝 +Z 正街）
local function AddCuteSnowman(b, root, cx, baseY, cz, yawDeg)
    local qYaw = Quaternion(yawDeg, Vector3.UP)
    b:Push(Vector3(cx, baseY, cz), qYaw)

    -- 1. 手堆感三节圆润胖雪身 + 融地蓬松雪裙底座（单条平滑 LatheGeometry 剖面，过渡圆润自然！）
    local bodyProfile = {
        Vector2(0.000, 0.00),
        Vector2(0.580, 0.00),
        Vector2(0.545, 0.05),
        Vector2(0.475, 0.12), -- 底部柔和雪裙自然过渡到下肚
        Vector2(0.445, 0.24),
        Vector2(0.432, 0.36),
        Vector2(0.382, 0.49),
        Vector2(0.305, 0.58), -- 肚与胸之间自然凹腰
        Vector2(0.334, 0.69),
        Vector2(0.330, 0.81),
        Vector2(0.285, 0.92),
        Vector2(0.205, 0.99), -- 颈部凹槽（给厚围巾让位）
        Vector2(0.238, 1.07),
        Vector2(0.248, 1.18), -- 圆滚滚雪人脑袋
        Vector2(0.222, 1.29),
        Vector2(0.155, 1.37),
        Vector2(0.070, 1.40),
        Vector2(0.000, 1.41),
    }
    Geo(b, "smSnow", LatheGeometry(bodyProfile, 28))

    -- 底部环绕 4 团柔和蓬松小雪堆，让雪人脚底像真用手拍实进雪地里一样自然
    for _, sp in ipairs({
        { -0.34, 0.04,  0.26, 0.26, 0.12, 0.22 },
        {  0.32, 0.04,  0.24, 0.24, 0.11, 0.24 },
        { -0.26, 0.04, -0.30, 0.25, 0.12, 0.23 },
        {  0.28, 0.04, -0.28, 0.24, 0.11, 0.22 },
    }) do
        Geo(b, "smSnow", SphereGeometry(1.0, 10, 8)
            :Scale(sp[4], sp[5], sp[6])
            :Translate(sp[1], sp[2], sp[3]), false)
    end

    -- 2. 灵动五官表情（面向局部 +Z）：亮煤球大眼 + 白色眸光 + 俏皮微翘胡萝卜长鼻 + 弯弯煤球笑嘴 + 粉嫩腮红
    local headCY = 1.18
    for _, sx in ipairs({ -1, 1 }) do
        -- 煤球圆眼
        Geo(b, "smCoal", SphereGeometry(0.032, 12, 10)
            :Scale(1.0, 1.08, 0.80)
            :Translate(sx * 0.088, headCY + 0.048, 0.226))
        -- 眼内白色雪眸高光点（让雪人瞬间神采奕奕！）
        Geo(b, "smEyeSpec", SphereGeometry(0.010, 8, 6)
            :Translate(sx * 0.088 + 0.011, headCY + 0.060, 0.249), false)
        -- 淡淡粉嫩圆腮红
        Geo(b, "smBlush", SphereGeometry(0.034, 10, 8)
            :Scale(1.20, 0.72, 0.42)
            :Translate(sx * 0.145, headCY - 0.010, 0.205), false)
    end
    -- 俏皮微翘车削胡萝卜长鼻（沿 +Z 伸出 0.23m，根粗尖细带微凹凸环纹）
    local carrotProfile = {
        Vector2(0.000, 0.000),
        Vector2(0.036, 0.006),
        Vector2(0.032, 0.055),
        Vector2(0.029, 0.080),
        Vector2(0.024, 0.125),
        Vector2(0.018, 0.170),
        Vector2(0.009, 0.212),
        Vector2(0.000, 0.230),
    }
    Geo(b, "smCarrot", LatheGeometry(carrotProfile, 16)
        :ApplyQuaternion(Quaternion(83.0, Vector3.RIGHT)) -- 绕 X 转 83° 使尖端朝 +Z 且俏皮微上扬 7°！
        :Translate(0.0, headCY + 0.002, 0.232))

    -- 7 颗大小错落的煤球弧形灿烂笑嘴（严格沿球面贴合外凸，颗颗清晰露出温暖月牙大笑！）
    for mi = -3, 3 do
        local mx = mi * 0.032
        local my = headCY - 0.098 + (mi * mi) * 0.0056
        local dy = my - headCY
        local surfR = 0.246
        local mz = math.sqrt(math.max(0.01, surfR * surfR - mx * mx - dy * dy)) + 0.004
        local mr = (math.abs(mi) == 3) and 0.016 or 0.019
        Geo(b, "smCoal", SphereGeometry(mr, 10, 8):Translate(mx, my, mz))
    end

    -- 3. 肚子与胸口 3 颗微错落光滑黑煤球大纽扣
    for _, btn in ipairs({
        {  0.004, 0.80, 0.326, 0.034 },
        { -0.008, 0.65, 0.332, 0.038 },
        {  0.006, 0.48, 0.392, 0.036 },
    }) do
        Geo(b, "smCoal", SphereGeometry(btn[4], 12, 8)
            :Scale(1.0, 1.0, 0.68)
            :Translate(btn[1], btn[2], btn[3]))
    end

    -- 4. 厚实针织红白相间大围巾（双层柔软围巾环 + 左侧圆结 + 一长一短自然贴胸垂坠飘带与末端流苏）
    Geo(b, "smScarfR", TorusGeometry(0.215, 0.052, 12, 28)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
        :Translate(0.0, 1.005, 0.005))
    -- 下沿衬一圈精致奶油白针织滚边（柔和围裹颈部，干净自然绝不穿帮！）
    Geo(b, "smScarfW", TorusGeometry(0.228, 0.020, 10, 28)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
        :Translate(0.0, 0.962, 0.005), false)
    -- 颈前偏左大围巾结
    Geo(b, "smScarfR", SphereGeometry(0.068, 12, 10)
        :Scale(1.15, 0.92, 0.92)
        :Translate(-0.115, 0.985, 0.215))
    -- 长飘带（自然贴着圆胸垂下，带白条纹与末端金白流苏）
    local tailLong = {
        Vector3(-0.12, 0.96, 0.23),
        Vector3(-0.15, 0.84, 0.30),
        Vector3(-0.17, 0.70, 0.34),
        Vector3(-0.19, 0.56, 0.37),
    }
    Geo(b, "smScarfR", TubeGeometry(tailLong, 12, 0.042, 10, false))
    Geo(b, "smScarfW", SphereGeometry(0.044, 10, 8):Scale(1.05, 0.42, 0.85):Translate(-0.155, 0.81, 0.312), false)
    Geo(b, "smScarfW", SphereGeometry(0.044, 10, 8):Scale(1.05, 0.42, 0.85):Translate(-0.180, 0.64, 0.355), false)
    -- 末端流苏穗
    for fi = -1, 1 do
        Geo(b, "smScarfW", CylinderGeometry(0.008, 0.006, 0.065, 6)
            :Translate(-0.19 + fi * 0.022, 0.515, 0.375), false)
    end
    -- 短飘带（略向外俏皮扬起）
    local tailShort = {
        Vector3(-0.10, 0.95, 0.23),
        Vector3(-0.04, 0.84, 0.32),
        Vector3( 0.02, 0.73, 0.35),
    }
    Geo(b, "smScarfR", TubeGeometry(tailShort, 10, 0.036, 10, false))
    Geo(b, "smScarfW", SphereGeometry(0.038, 8, 6):Scale(1.0, 0.40, 0.85):Translate(-0.01, 0.79, 0.338), false)

    -- 5. 微歪 11° 戴在头顶的复古优雅黑绒大礼帽 + 红缎带 + 金帽扣 + 冬青叶三红果 + 帽顶积雪
    b:Push(Vector3(0.025, 1.355, -0.015), Quaternion(-11.0, Vector3.FORWARD) * Quaternion(-6.0, Vector3.RIGHT))
    local hatProfile = {
        Vector2(0.000, 0.00),
        Vector2(0.325, 0.00),
        Vector2(0.335, 0.022), -- 微卷优雅宽帽檐
        Vector2(0.295, 0.042),
        Vector2(0.205, 0.048),
        Vector2(0.212, 0.165),
        Vector2(0.238, 0.330), -- 复古上宽下收礼帽筒身
        Vector2(0.228, 0.355),
        Vector2(0.000, 0.360),
    }
    Geo(b, "smHat", LatheGeometry(hatProfile, 24))
    -- 鲜红丝绒帽箍缎带 + 前侧复古金色方扣
    Geo(b, "smScarfR", CylinderGeometry(0.214, 0.208, 0.072, 24):Translate(0.0, 0.082, 0.0))
    Geo(b, "smBrass", ChamferBoxGeometry(0.072, 0.068, 0.026, 0.006):Translate(0.0, 0.082, 0.210), false)
    -- 帽箍右前方冬青绿叶 ×2 + 亮红冬青浆果 ×3
    Geo(b, "smHollyG", SphereGeometry(0.055, 8, 6):Scale(1.45, 0.55, 0.35)
        :ApplyQuaternion(Quaternion(28, Vector3.FORWARD))
        :Translate(0.145, 0.095, 0.185), false)
    Geo(b, "smHollyG", SphereGeometry(0.050, 8, 6):Scale(1.40, 0.55, 0.35)
        :ApplyQuaternion(Quaternion(-22, Vector3.FORWARD))
        :Translate(0.185, 0.072, 0.150), false)
    for _, br in ipairs({ { 0.13, 0.09, 0.205 }, { 0.158, 0.105, 0.198 }, { 0.155, 0.075, 0.202 } }) do
        Geo(b, "bulbRed", SphereGeometry(0.019, 8, 6):Translate(br[1], br[2], br[3]), false)
    end
    -- 帽顶一撮可爱蓬松积雪帽
    Geo(b, "smSnow", SphereGeometry(0.215, 14, 8):Scale(1.0, 0.32, 1.0):Translate(0.0, 0.365, 0.0), false)
    b:Pop()

    -- 6. 自然有机分叉树枝双臂：
    -- 左臂（-X，热情向斜上方扬起挥手迎客！）
    local leftArm = {
        Vector3(-0.30, 0.80, 0.02),
        Vector3(-0.50, 0.90, 0.08),
        Vector3(-0.68, 1.08, 0.14),
        Vector3(-0.78, 1.22, 0.18),
    }
    Geo(b, "smTwig", TubeGeometry(leftArm, 12, 0.024, 8, false))
    -- 左手三根自然小分叉树枝手指
    Geo(b, "smTwig", TubeGeometry({ Vector3(-0.67, 1.07, 0.14), Vector3(-0.78, 1.12, 0.24) }, 6, 0.013, 6, false))
    Geo(b, "smTwig", TubeGeometry({ Vector3(-0.72, 1.14, 0.16), Vector3(-0.68, 1.28, 0.16) }, 6, 0.012, 6, false))
    Geo(b, "smTwig", TubeGeometry({ Vector3(-0.76, 1.20, 0.18), Vector3(-0.88, 1.26, 0.12) }, 6, 0.011, 6, false))

    -- 右臂（+X，优雅向前平伸，末端稳稳提着一盏复古发光暖金小提灯！）
    local rightArm = {
        Vector3(0.30, 0.80, 0.03),
        Vector3(0.49, 0.83, 0.14),
        Vector3(0.64, 0.89, 0.28),
    }
    Geo(b, "smTwig", TubeGeometry(rightArm, 10, 0.024, 8, false))
    Geo(b, "smTwig", TubeGeometry({ Vector3(0.56, 0.85, 0.21), Vector3(0.68, 0.97, 0.22) }, 6, 0.012, 6, false))

    -- 7. 右手树枝悬吊的复古黄铜玻璃暖金小提灯（点亮雪人笑脸与周围积雪的灵魂点睛细节！）
    local lx, ly, lz = 0.63, 0.66, 0.28
    -- 提环
    Geo(b, "smBrass", TorusGeometry(0.036, 0.008, 6, 14):Translate(lx, ly + 0.195, lz), false)
    -- 顶帽与底盘
    Geo(b, "smBrass", ConeGeometry(0.095, 0.075, 6):Translate(lx, ly + 0.135, lz), false)
    Geo(b, "smBrass", CylinderGeometry(0.088, 0.095, 0.028, 6):Translate(lx, ly - 0.085, lz), false)
    -- 四根细铜框立柱
    for _, ox in ipairs({ -0.064, 0.064 }) do
        for _, oz in ipairs({ -0.064, 0.064 }) do
            Geo(b, "smBrass", CylinderGeometry(0.007, 0.007, 0.18, 6):Translate(lx + ox, ly + 0.012, lz + oz), false)
        end
    end
    -- 提灯内温暖发光烛芯球
    Geo(b, "bulbGold", SphereGeometry(0.058, 12, 10):Scale(1.0, 1.32, 1.0):Translate(lx, ly + 0.012, lz), false)

    b:Pop()

    -- 为雪人手中小提灯挂 1 盏专属柔和暖金点光源（把雪人胖乎乎的身体、红围巾、胡萝卜鼻子和脚下积雪温柔照亮！）
    local worldLantern = Vector3(cx, baseY, cz) + qYaw * Vector3(lx, ly + 0.08, lz + 0.12)
    local ln = root:CreateChild("SnowmanLanternLight")
    ln.position = worldLantern
    local lt = ln:CreateComponent("Light") --[[@as Light]]
    lt.lightType = LIGHT_POINT
    lt.color = Color(1.0, 0.72, 0.32, 1.0)
    lt.brightness = 4.6
    lt.range = 5.4
    lt.castShadows = false
end

-- =========================================================================
-- 对外 API 1：全场 3D 梦幻灯线装饰（黑夜常驻点亮，随楼层与整栋主题动态更新）
-- =========================================================================
---@param scene Scene
---@param builtFloors integer
---@param styleKey string
---@param enabled? boolean 是否已装修店外星空灯绳（缺省 true；传 false 时清空隐藏）
function WinterNightDecor.RebuildLightStrings(scene, builtFloors, styleKey, enabled)
    if stringsRoot_ ~= nil then
        stringsRoot_:Remove()
        stringsRoot_ = nil
    end
    if scene == nil or enabled == false then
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
---@param hasWestUmbrella? boolean
---@param hasEastUmbrella? boolean
function WinterNightDecor.RebuildSnowCover(scene, builtFloors, enabled, hasWestUmbrella, hasEastUmbrella)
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

    -- 门前左右路缘边自然雪堆簇（自然衬托清扫出的门口石板通道，东侧给雪人留出开阔平滑雪毯）
    AddSnowCluster(-2.20, SW_Y, 9.88, 0.55, 0.28, 0.62, 0.20)
    AddSnowCluster( 2.25, SW_Y, 9.88, 0.55, 0.28, 0.62, 0.20)
    AddSnowCluster(-5.40, SW_Y, 9.96, 0.78, 0.30, 0.70, 0.22)
    AddSnowCluster( 4.65, SW_Y, 9.96, 0.72, 0.30, 0.66, 0.21)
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

    -- 4. 庭院已安装八角大伞的伞顶雪帽与伞坡柔雪圈（未安装的空伞位不悬空生成积雪）
    local activeUmbrellas = {}
    if hasWestUmbrella ~= false then
        activeUmbrellas[#activeUmbrellas + 1] = { -3.20, 5.95 }
    end
    if hasEastUmbrella ~= false then
        activeUmbrellas[#activeUmbrellas + 1] = { 3.25, 6.05 }
    end
    for _, umb in ipairs(activeUmbrellas) do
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

    -- 8. 黄金迎宾位可爱 3D 大雪人（东侧发光大圣诞树正前方开阔积雪人行道上，
    --    面向店门与街口灿烂微笑招手、手提暖金小提灯；首页全景位于「开始营业」按钮左外侧 100% 完整露脸不遮挡！）
    AddCuteSnowman(b, snowRoot_, 6.95, SW_Y + 0.055, 9.42, -28.0)

    PropBuilder.Attach(snowRoot_, b:Build(), mats)

    -- 9. 全环屋马路写实车辙积雪覆盖层（独立使用 RoadSnow.shader，PBR 吃四盏暖黄路灯光池 + 汽车双车辙 + 冰晶微闪！）
    local roadMat = EnsureRoadSnowMaterial()
    local rb = PropBuilder.new()
    local ROAD_SNOW_Y = 0.002 -- 略高于路面标线(-0.006)且带负 DepthBias，绝对零 Z-Fighting！
    ---@param rx number
    ---@param rz number
    ---@param rw number
    ---@param rd number
    local function AddRoadSnowSheet(rx, rz, rw, rd)
        local quad = PlaneGeometry(rw, rd, 1, 1)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
            :Translate(rx, ROAD_SNOW_Y, rz)
        rb:Add("roadSnow", quad, { castShadows = false })
    end
    -- 正面主马路（z 10.70..16.05）+ 背面后街（z -17.45..-11.45）+ 东西双侧支路（x ±8.70..±15.00）
    AddRoadSnowSheet(  0.00,  13.38, 30.0,  5.36)
    AddRoadSnowSheet(  0.00, -14.45, 30.0,  6.00)
    AddRoadSnowSheet(-11.85,  -0.38,  6.32, 22.16)
    AddRoadSnowSheet( 11.85,  -0.38,  6.32, 22.16)
    local roadSnowNode = snowRoot_:CreateChild("RoadSnowSurface")
    PropBuilder.Attach(roadSnowNode, rb:Build(), { roadSnow = roadMat })
end

return WinterNightDecor
