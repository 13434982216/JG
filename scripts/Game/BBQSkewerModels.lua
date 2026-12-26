-- Game/BBQSkewerModels.lua
-- 前台炭火烧烤 9 大招牌食材「真 3D 立体低模烤串」程序化建模与专属生→熟 PBR 材质：
--   · 彻底替代发白薄平面纸片，360° 立体厚实饱满，翻面/竖插/摆盘从任何角度都极具食欲；
--   · 顶点色 RGB 存高饱和鲜嫩生材本色（带自然噪声肌理），Alpha 通道区分竹签(0.06)与食材(1.0)；
--   · 配合 Shaders/BLGL/BBQSkewer3D.shader 在炭火炉上实现青虾变橘红、白馒头变金黄、红肉变焦香油亮的实时变色！
local BBQSkewerModels = {}

---@param deg number
---@return Quaternion
local function QX(deg) return Quaternion(deg, Vector3.RIGHT) end
---@param deg number
---@return Quaternion
local function QY(deg) return Quaternion(deg, Vector3.UP) end
---@param deg number
---@return Quaternion
local function QZ(deg) return Quaternion(deg, Vector3.FORWARD) end

-- 每种烤串的专属熟烤色（sRGB）、混合强度与生鲜粗糙度
---@type table<string, { cooked: Vector3, mix: number, rough: number }>
local KIND_LOOK = {
    lamb     = { cooked = Vector3(0.62, 0.22, 0.08), mix = 0.72, rough = 0.56 }, -- 鲜红瘦肉+白膘 → 焦香枣红油亮
    sausage  = { cooked = Vector3(0.76, 0.24, 0.10), mix = 0.65, rough = 0.44 }, -- 粉嫩脆皮肠 → 红亮焦糖开花肠
    gluten   = { cooked = Vector3(0.78, 0.34, 0.10), mix = 0.80, rough = 0.58 }, -- 麦白面筋 → 香辣赤金酱香面筋
    wing     = { cooked = Vector3(0.76, 0.36, 0.11), mix = 0.78, rough = 0.50 }, -- 粉嫩鸡翅 → 琥珀蜜汁奥尔良金棕
    eggplant = { cooked = Vector3(0.68, 0.46, 0.18), mix = 0.58, rough = 0.54 }, -- 紫皮白瓤 → 蒜油软糯金黄茄子
    shrimp   = { cooked = Vector3(0.92, 0.34, 0.10), mix = 0.88, rough = 0.36 }, -- 青灰生大虾 → 鲜艳橘红熟大虾！
    squid    = { cooked = Vector3(0.80, 0.32, 0.12), mix = 0.74, rough = 0.40 }, -- 嫩粉生鱿鱼 → 酱香焦红大鱿鱼
    chive    = { cooked = Vector3(0.16, 0.44, 0.12), mix = 0.60, rough = 0.52 }, -- 翠绿生韭菜 → 油亮深翠烤韭菜
    bun      = { cooked = Vector3(0.86, 0.56, 0.18), mix = 0.82, rough = 0.72 }, -- 雪白生馒头 → 酥脆金黄烤馒头！
}

-- 生串盒竖插立放时的统一等比缩放（确保每束 12 根立体饱满、稳落各自木分格、绝不碰前方高吧台）
---@type table<string, number>
BBQSkewerModels.RAW_BOX_SCALE = {
    lamb = 0.94, sausage = 0.94, gluten = 0.94,
    wing = 0.90, eggplant = 0.92, shrimp = 0.88,
    squid = 0.90, chive = 0.94, bun = 0.90,
}

--- 为几何体赋顶点色（rgb = sRGB 本色，a = 烤熟遮罩：竹签 0.06 / 食材 1.0）+ 可选自然肌理噪声
---@param g ProceduralGeometry
---@param r number
---@param gC number
---@param b number
---@param mask number
---@param noiseScale? number
---@param noiseSeed? integer
---@return ProceduralGeometry
local function Paint(g, r, gC, b, mask, noiseScale, noiseSeed)
    g:SetVertexColor(Color(r, gC, b, mask))
    if noiseScale ~= nil and noiseScale > 0 then
        g:ApplyNoiseColor({
            scale = noiseScale,
            base = 0.84,
            range = 0.24,
            seed = noiseSeed or 7,
        })
    end
    return g
end

--- 向零件表追加一根标准立体竹签（沿 Z 轴：-0.215 签柄 → +0.215 削尖签尖；alpha=0.06 烤制不变红）
---@param parts ProceduralGeometry[]
---@param zMin? number
---@param zMax? number
local function AddBambooStick(parts, zMin, zMax)
    local a = zMin or -0.215
    local b = zMax or 0.188
    local len = b - a
    local mid = (a + b) * 0.5
    -- 竹签杆（温暖原木淡棕）
    parts[#parts + 1] = Paint(
        CylinderGeometry(0.0036, 0.0044, len, 8):ApplyQuaternion(QX(90)):Translate(0, 0, mid),
        0.84, 0.68, 0.42, 0.06, 22, 11)
    -- 签柄底微粗端
    parts[#parts + 1] = Paint(
        CylinderGeometry(0.0048, 0.0052, 0.055, 8):ApplyQuaternion(QX(90)):Translate(0, 0, a + 0.027),
        0.78, 0.60, 0.34, 0.06)
    -- 削尖签尖（朝 +Z）
    parts[#parts + 1] = Paint(
        ConeGeometry(0.0036, 0.032, 8):ApplyQuaternion(QX(90)):Translate(0, 0, b + 0.016),
        0.88, 0.74, 0.48, 0.06)
end

---@param parts ProceduralGeometry[]
---@return Model
local function MergeToModel(parts)
    local merged = MergeGeometries(parts, false)
    if merged ~= nil then
        return merged:ToModel()
    end
    return parts[1]:ToModel()
end

-- ===== 1. 羊肉串（5 块厚切肥瘦相间鲜红羊肉 + 乳白肥膘 + 孜然红椒点缀）=====
local function BuildLamb()
    local parts = {} ---@type ProceduralGeometry[]
    AddBambooStick(parts)
    local chunks = {
        { z = -0.095, w = 0.038, h = 0.026, d = 0.044, lean = true,  rot =  10 },
        { z = -0.044, w = 0.034, h = 0.024, d = 0.036, lean = false, rot = -14 },
        { z =  0.008, w = 0.040, h = 0.027, d = 0.046, lean = true,  rot =   8 },
        { z =  0.062, w = 0.034, h = 0.024, d = 0.036, lean = false, rot = -12 },
        { z =  0.114, w = 0.037, h = 0.025, d = 0.044, lean = true,  rot =  14 },
    }
    for i, c in ipairs(chunks) do
        local g = ChamferBoxGeometry(c.w, c.h, c.d, 0.007)
            :ApplyQuaternion(QY(c.rot) * QZ(c.rot * 0.6))
            :Translate((i % 2 == 0) and 0.002 or -0.002, 0, c.z)
        if c.lean then
            -- 鲜红嫩瘦羊肉（浓郁正红，绝不苍白）
            parts[#parts + 1] = Paint(g, 0.78, 0.14, 0.14, 1.0, 36, 100 + i)
        else
            -- 奶白透润羊尾肥油块
            parts[#parts + 1] = Paint(g, 0.96, 0.87, 0.74, 0.72, 28, 200 + i)
        end
        -- 肉块上下表面零星撒几粒红辣椒/孜然粒增加食欲细节
        for _, sideY in ipairs({ -1, 1 }) do
            local sp = SphereGeometry(0.0030, 6, 5)
                :Scale(1.2, 0.5, 1.1)
                :Translate(((i * 3) % 2 == 0 and 0.007 or -0.006), sideY * (c.h * 0.48), c.z + 0.005 * sideY)
            parts[#parts + 1] = Paint(sp, 0.88, 0.24, 0.08, 0.35)
        end
    end
    return MergeToModel(parts)
end

-- ===== 2. 脆皮开花烤肠（鲜红饱满大脆皮肠 + 4 道斜切浅粉开花刀纹）=====
local function BuildSausage()
    local parts = {} ---@type ProceduralGeometry[]
    AddBambooStick(parts)
    -- 主肠身（光滑饱满）
    parts[#parts + 1] = Paint(
        CylinderGeometry(0.020, 0.020, 0.235, 14):ApplyQuaternion(QX(90)):Translate(0, 0, 0.012),
        0.86, 0.25, 0.22, 1.0, 26, 301)
    -- 两端浑圆肠头
    parts[#parts + 1] = Paint(
        SphereGeometry(0.020, 12, 10):Scale(1.0, 1.0, 0.88):Translate(0, 0, -0.105),
        0.84, 0.23, 0.20, 1.0)
    parts[#parts + 1] = Paint(
        SphereGeometry(0.020, 12, 10):Scale(1.0, 1.0, 0.88):Translate(0, 0,  0.129),
        0.84, 0.23, 0.20, 1.0)
    -- 4 道立体斜切开花刀口（鲜粉肉心微翻出来，辨识度拉满！）
    for i = 1, 4 do
        local z = -0.072 + (i - 1) * 0.056
        local slit = TorusGeometry(0.0195, 0.0032, 6, 14)
            :ApplyQuaternion(QY(24) * QX(18))
            :Translate(0, 0, z)
        parts[#parts + 1] = Paint(slit, 0.96, 0.56, 0.48, 0.88)
    end
    return MergeToModel(parts)
end

-- ===== 3. 螺旋烤面筋（7 圈立体斜切螺旋卷 + 中轴筋芯）=====
local function BuildGluten()
    local parts = {} ---@type ProceduralGeometry[]
    AddBambooStick(parts)
    -- 中轴实心面筋芯
    parts[#parts + 1] = Paint(
        CylinderGeometry(0.012, 0.013, 0.230, 10):ApplyQuaternion(QX(90)):Translate(0, 0, 0.012),
        0.88, 0.76, 0.54, 1.0, 30, 401)
    -- 7 圈斜倾螺旋厚切卷环
    for i = 1, 7 do
        local z = -0.092 + (i - 1) * 0.034
        local r = 0.0185 + ((i == 1 or i == 7) and -0.0025 or 0.0015)
        local ring = TorusGeometry(r, 0.0085, 8, 14)
            :ApplyQuaternion(QX(22) * QY((i % 2 == 0) and 14 or -14))
            :Translate(0, 0, z)
        parts[#parts + 1] = Paint(ring, 0.94, 0.84, 0.62, 1.0, 32, 410 + i)
    end
    return MergeToModel(parts)
end

-- ===== 4. 奥尔良烤鸡翅（2 节厚实双骨鸡中翅立体造型 + 入味切花）=====
local function BuildWing()
    local parts = {} ---@type ProceduralGeometry[]
    AddBambooStick(parts)
    for idx, zc in ipairs({ -0.048, 0.068 }) do
        local flip = (idx == 1) and 1 or -1
        -- 鸡中翅肥厚主体（两翼饱满肉丘 + 扁椭圆中骨）
        parts[#parts + 1] = Paint(
            SphereGeometry(0.025, 12, 10):Scale(1.38, 0.68, 1.65)
                :ApplyQuaternion(QY(flip * 8))
                :Translate(0, 0, zc),
            0.92, 0.66, 0.52, 1.0, 28, 500 + idx)
        -- 翅端圆鼓关节肉
        parts[#parts + 1] = Paint(
            SphereGeometry(0.018, 10, 8):Scale(1.18, 0.72, 1.15)
                :Translate(flip * 0.012, 0.002, zc + 0.028),
            0.90, 0.60, 0.46, 1.0, 24, 510 + idx)
        parts[#parts + 1] = Paint(
            SphereGeometry(0.017, 10, 8):Scale(1.12, 0.68, 1.08)
                :Translate(-flip * 0.010, -0.001, zc - 0.026),
            0.88, 0.58, 0.44, 1.0, 24, 520 + idx)
        -- 表面 2 道浅切入味花刀
        for _, sideY in ipairs({ -1, 1 }) do
            for _, dz in ipairs({ -0.012, 0.012 }) do
                parts[#parts + 1] = Paint(
                    ChamferBoxGeometry(0.036, 0.004, 0.0045, 0.001)
                        :ApplyQuaternion(QY(flip * 16))
                        :Translate(0, sideY * 0.0155, zc + dz),
                    0.76, 0.36, 0.24, 0.90)
            end
        end
    end
    return MergeToModel(parts)
end

-- ===== 5. 蒜蓉烤茄子（深亮紫茄皮船槽 + 嫩白切开茄肉 + 金黄蒜蓉与翠绿葱花）=====
local function BuildEggplant()
    local parts = {} ---@type ProceduralGeometry[]
    AddBambooStick(parts)
    -- 背面深紫油亮茄皮半槽（alpha=0.25 烤熟后依然保持浓紫亮皮！）
    parts[#parts + 1] = Paint(
        SphereGeometry(0.028, 14, 10):Scale(1.12, 0.56, 4.45)
            :Translate(0, -0.005, 0.014),
        0.30, 0.09, 0.44, 0.22, 18, 601)
    -- 上面嫩青白饱满切开茄肉（烤熟变金黄蒜油软糯）
    parts[#parts + 1] = Paint(
        ChamferBoxGeometry(0.048, 0.014, 0.225, 0.006)
            :Translate(0, 0.005, 0.014),
        0.90, 0.88, 0.70, 1.0, 26, 602)
    -- 顶部一排金黄蒜蓉 + 翠绿葱花碎
    for i = 1, 6 do
        local z = -0.075 + (i - 1) * 0.036
        parts[#parts + 1] = Paint(
            SphereGeometry(0.0062, 8, 6):Scale(1.3, 0.52, 1.2)
                :Translate((i % 2 == 0) and 0.007 or -0.007, 0.013, z),
            0.96, 0.82, 0.34, 0.40)
        parts[#parts + 1] = Paint(
            ChamferBoxGeometry(0.006, 0.0035, 0.008, 0.001)
                :ApplyQuaternion(QY(i * 31))
                :Translate((i % 2 == 0) and -0.008 or 0.008, 0.0135, z + 0.012),
            0.16, 0.68, 0.20, 0.20)
    end
    return MergeToModel(parts)
end

-- ===== 6. 盐烤大基围虾（3 只弯弓肥美立体大青虾：5 节弧身 + 虾头 + 黑眼 + 扇尾；烤熟变通红！）=====
local function BuildShrimp()
    local parts = {} ---@type ProceduralGeometry[]
    AddBambooStick(parts)
    for idx, zc in ipairs({ -0.088, 0.006, 0.100 }) do
        -- 每只虾呈精致饱满的 C 字弯弓（横向跨竹签，5 节渐变虾腹 + 圆虾头 + 扇尾）
        local segs = {
            { x = -0.014, z =  0.022, r = 0.0145 }, -- 饱满虾头
            { x =  0.006, z =  0.024, r = 0.0142 }, -- 第 1 节虾身
            { x =  0.022, z =  0.012, r = 0.0132 }, -- 第 2 节虾身
            { x =  0.024, z = -0.006, r = 0.0115 }, -- 第 3 节虾身
            { x =  0.012, z = -0.021, r = 0.0095 }, -- 第 4 节虾身
            { x = -0.004, z = -0.024, r = 0.0076 }, -- 虾尾节
        }
        for sIdx, sg in ipairs(segs) do
            local isHead = (sIdx == 1)
            local cr = isHead and 0.40 or 0.48
            local cg = isHead and 0.50 or 0.60
            local cb = isHead and 0.54 or 0.64
            parts[#parts + 1] = Paint(
                SphereGeometry(sg.r, 10, 8):Scale(1.12, 0.90, 1.05)
                    :Translate(sg.x, 0, zc + sg.z),
                cr, cg, cb, 1.0, 34, 700 + idx * 10 + sIdx)
        end
        -- 两片展开的精致小虾尾扇（微微泛红尖）
        for _, ang in ipairs({ -22, 22 }) do
            parts[#parts + 1] = Paint(
                SphereGeometry(0.0085, 8, 6):Scale(1.4, 0.28, 0.65)
                    :ApplyQuaternion(QY(ang))
                    :Translate(-0.015, 0, zc - 0.024),
                0.76, 0.36, 0.32, 0.85)
        end
        -- 一对黑亮圆虾眼（不烤红）
        for _, sy in ipairs({ -1, 1 }) do
            parts[#parts + 1] = Paint(
                SphereGeometry(0.0028, 6, 5):Translate(-0.024, sy * 0.0055, zc + 0.026),
                0.08, 0.08, 0.10, 0.02)
        end
    end
    return MergeToModel(parts)
end

-- ===== 7. 铁板烤大鱿鱼（立体火箭筒鱿鱼身 + 三角侧鳍 + 4 条卷曲立体鱿鱼须）=====
local function BuildSquid()
    local parts = {} ---@type ProceduralGeometry[]
    AddBambooStick(parts)
    -- 饱满扁圆火箭筒鱿鱼身（嫩粉透红）
    parts[#parts + 1] = Paint(
        SphereGeometry(0.026, 14, 10):Scale(1.22, 0.56, 3.05)
            :Translate(0, 0, 0.055),
        0.94, 0.72, 0.74, 1.0, 26, 801)
    -- 顶部一对三角形鱿鱼侧鳍
    for _, sideX in ipairs({ -1, 1 }) do
        parts[#parts + 1] = Paint(
            ConeGeometry(0.018, 0.048, 6)
                :Scale(1.0, 1.0, 0.32)
                :ApplyQuaternion(QZ(sideX * 56) * QX(90))
                :Translate(sideX * 0.016, 0, 0.118),
            0.90, 0.64, 0.68, 1.0)
    end
    -- 身体表面 3 道花刀棱纹
    for i = 1, 3 do
        local z = 0.015 + (i - 1) * 0.032
        parts[#parts + 1] = Paint(
            ChamferBoxGeometry(0.046, 0.026, 0.004, 0.001)
                :ApplyQuaternion(QY(16))
                :Translate(0, 0, z),
            0.86, 0.56, 0.60, 0.92)
    end
    -- 下半截 4 条立体弯卷鱿鱼须触手
    local tentX = { -0.018, -0.006, 0.006, 0.018 }
    for t = 1, 4 do
        local tx = tentX[t]
        local curve = (t <= 2) and -1 or 1
        local pts = {
            Vector3(tx * 0.7, 0.002, -0.015),
            Vector3(tx * 1.15, (t % 2 == 0 and 0.006 or -0.005), -0.058),
            Vector3(tx * 0.90 + curve * 0.006, (t % 2 == 0 and -0.004 or 0.005), -0.106),
        }
        parts[#parts + 1] = Paint(
            TubeGeometry(pts, 8, 0.0052, 6, false),
            0.90, 0.60, 0.66, 1.0, 24, 810 + t)
    end
    return MergeToModel(parts)
end

-- ===== 8. 翠绿烤韭菜束（9 根紧簇立体的鲜嫩青韭菜 + 雪白根梗）=====
local function BuildChive()
    local parts = {} ---@type ProceduralGeometry[]
    AddBambooStick(parts)
    for i = 1, 9 do
        local span = (i - 5) / 4.0 -- -1 .. +1
        local ox = span * 0.024
        local oy = ((i % 2 == 0) and 0.0055 or -0.0055)
        -- 上半截浓郁翠绿韭菜叶
        parts[#parts + 1] = Paint(
            ChamferBoxGeometry(0.0072, 0.0042, 0.195, 0.0014)
                :ApplyQuaternion(QY(span * 4.5))
                :Translate(ox, oy, 0.036),
            0.16, 0.62, 0.20, 1.0, 32, 900 + i)
        -- 靠签柄一截雪白鲜嫩韭菜根梗
        parts[#parts + 1] = Paint(
            CylinderGeometry(0.0032, 0.0036, 0.068, 6)
                :ApplyQuaternion(QX(90))
                :Translate(ox * 0.88, oy * 0.85, -0.092),
            0.92, 0.95, 0.82, 0.45)
    end
    return MergeToModel(parts)
end

-- ===== 9. 金黄烤馒头片（3 块厚实方圆白胖烤馒头片，烤熟秒变焦糖金黄酥脆！）=====
local function BuildBun()
    local parts = {} ---@type ProceduralGeometry[]
    AddBambooStick(parts)
    for i, zc in ipairs({ -0.082, 0.012, 0.106 }) do
        -- 蓬松雪白厚切馒头片（带圆角弧度）
        parts[#parts + 1] = Paint(
            ChamferBoxGeometry(0.056, 0.022, 0.072, 0.007)
                :ApplyQuaternion(QY((i == 2) and -4 or 4))
                :Translate(0, 0, zc),
            0.97, 0.93, 0.82, 1.0, 24, 1000 + i)
        -- 馒头顶面微隆蓬松包皮感
        parts[#parts + 1] = Paint(
            SphereGeometry(0.025, 10, 8):Scale(1.06, 0.24, 1.32)
                :Translate(0, 0.008, zc),
            0.98, 0.95, 0.86, 1.0)
    end
    return MergeToModel(parts)
end

---@return table<string, Model>
function BBQSkewerModels.BuildModels()
    return {
        lamb     = BuildLamb(),
        sausage  = BuildSausage(),
        gluten   = BuildGluten(),
        wing     = BuildWing(),
        eggplant = BuildEggplant(),
        shrimp   = BuildShrimp(),
        squid    = BuildSquid(),
        chive    = BuildChive(),
        bun      = BuildBun(),
    }
end

--- 创建 3D 立体低模烤串专属 PBR 材质（支持 cook 0→1 生熟变色 + tint 烤焦变暗 + 自身色相柔光）
---@param kind string
---@param cook? number 0 生 ~ 1 熟
---@param emissive? Color
---@param roughnessOverride? number
---@return Material
function BBQSkewerModels.CreateMaterial(kind, cook, emissive, roughnessOverride)
    local look = KIND_LOOK[kind] or KIND_LOOK.lamb
    local m = Material:new()
    if not m:SetSurfaceShader("Shaders/BLGL/BBQSkewer3D.shader") then
        m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
        m:SetShaderParameter("MatDiffColor", Variant(Color(0.85, 0.45, 0.25, 1.0)))
        return m
    end
    m:SetShaderParameter("cook", Variant(cook or 0.0))
    m:SetShaderParameter("tint", Variant(Color(1.0, 1.0, 1.0, 1.0)))
    m:SetShaderParameter("cooked_color", Variant(look.cooked))
    m:SetShaderParameter("cooked_mix", Variant(look.mix))
    local e = emissive or Color(0.0, 0.0, 0.0, 1.0)
    m:SetShaderParameter("emission", Variant(Vector3(e.r, e.g, e.b)))
    m:SetShaderParameter("roughness_value", Variant(roughnessOverride or look.rough))
    return m
end

return BBQSkewerModels
