-- 卤猪脚：程序化几何 + 程序化 PBR 皮肤贴图（卤汁焦糖色、毛孔、法线细节）
-- 单只猪脚以「切口端」为原点，向 +Y 延伸约 24cm，便于后续用铁钩勾取、搬到菜板上剁。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local BraisedPork = {}

local LENGTH = 0.270
local TEX_SIZE = 256

---@type Material|nil
local skinMaterial_
---@type table<string, Material>|nil
local materials_
-- 整只 / 剁掉 1~3 节后的剩余猪脚（索引为已剁节数）
---@type table<number, PropBuilderProp>
local stageProps_ = {}
-- 四段切块（索引 1 为蹄尖那段）
---@type table<number, PropBuilderProp>
local pieceProps_ = {}
-- 每段切块贴板时轴心距菜板上表面的高度（猪脚局部单位）
---@type table<number, number>
local pieceRestZ_ = {}
-- 整只猪脚贴板时的轴心高度（猪脚局部单位）
local restZWhole_ = 0.0
---@type Texture2D|nil
local skinAlbedo_
---@type Texture2D|nil
local skinOrm_
---@type Texture2D|nil
local skinNormal_

-- 已放置在场景里的猪脚（供铁钩勾取）
---@class BraisedTrotterEntry
---@field node Node
---@field state string
---@field t number
---@field chops integer
---@field fromPos Vector3
---@field fromRot Quaternion
---@field liftPos Vector3
---@field targetPos Vector3
---@field targetRot Quaternion
---@field yScaleFrom number
---@field yScaleTo number
---@field yScaleT number
---@field modelNode Node|nil
---@field modelComponents StaticModel[]|nil
---@field potPos Vector3
---@field potRot Quaternion

---@type BraisedTrotterEntry[]
local trotters_ = {}
---@type Node|nil
local hookNode_
---@type Node|nil
local hookParent_
---@class BraisedPorkPlateItem
---@field node Node
---@field fromPos Vector3
---@field toPos Vector3
---@field fromRot Quaternion
---@field toRot Quaternion
---@type { t: number, items: BraisedPorkPlateItem[] }|nil
local plate_ = nil
local PLATE_TIME = 0.38
-- 盘内切块排成网格：列距大于块长、行距大于块粗，切块之间始终留缝，不连成一根
local PLATE_COL_STEP = 0.094
local PLATE_ROW_STEP = 0.100
local PLATE_MAX_COLS = 5
-- 切块在餐盘局部坐标里的中心高度（盘底上表面 + 半个切块）
local PLATE_PIECE_Y = 0.054
---@type Material|nil
local hookMaterial_
---@type Node|nil
local cleaverNode_
---@type Material|nil
local cleaverMetal_
---@type Material|nil
local cleaverHandle_
---@type { active: boolean, t: number, impact: boolean, entry: BraisedTrotterEntry|nil, x: number, z: number, startY: number, endY: number, boardTop: number }|nil
local chop_ = nil
local RISE_TIME = 0.45
local FLY_TIME = 0.9
-- 一只整猪脚总共剁成几节，以及身体在模型局部坐标里的长度
local CHOP_SEGMENTS = 5
local chopLinger_ = 0.0
local CHOP_SOUND_PATH = "audio/sfx/chop_trotter.mp3"
-- 切块被剁下后立刻横向甩离剩余身体，读起来才是“一刀两断”
local PIECE_FALL_TIME = 0.30
-- 垂直猪脚长度方向甩开的距离（左右交替，避免几块堆在一起）
local PIECE_SLIDE_SIDE = 0.11
-- 沿长度方向再错开一点，相邻切块落点不重叠
local PIECE_SLIDE_ALONG = 0.02
-- 落刀瞬间切块与断面之间的刀缝
local PIECE_GAP = 0.008

---@class BraisedPorkSettlePiece
---@field node Node
---@field fromPos Vector3
---@field toPos Vector3
---@field fromRot Quaternion
---@field toRot Quaternion
---@field t number
---@field dur number
---@type BraisedPorkSettlePiece[]
local settlePieces_ = {}
---@type Sound|nil
local chopSound_
---@type SoundSource|nil
local chopSource_
local chopSoundWarned_ = false

-- ===== 程序化皮肤贴图 =====

---@param a number
---@param b number
---@param t number
---@return number
local function Lerp(a, b, t)
    return a + (b - a) * t
end

---@param v number
---@param lo number
---@param hi number
---@return number
local function Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

---@param edge0 number
---@param edge1 number
---@param x number
---@return number
local function SmoothStep(edge0, edge1, x)
    local t = Clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)
end

--- 32 位整数哈希，平铺噪声的随机源
---@param ix integer
---@param iy integer
---@return number
local function Hash2(ix, iy)
    local n = (ix * 374761393 + iy * 668265263) & 0xffffffff
    n = (n ~ (n >> 13)) & 0xffffffff
    n = (n * 1274126177) & 0xffffffff
    n = (n ~ (n >> 16)) & 0xffffffff
    return (n & 0x7fffffff) / 2147483647.0
end

--- 可平铺的值噪声（period 为整数，采样范围 0..period 时首尾衔接）
---@param x number
---@param y number
---@param period integer
---@return number
local function SmoothNoise(x, y, period)
    local xi = math.floor(x)
    local yi = math.floor(y)
    local fx = x - xi
    local fy = y - yi
    local sx = fx * fx * (3.0 - 2.0 * fx)
    local sy = fy * fy * (3.0 - 2.0 * fy)
    local x0 = xi % period
    local y0 = yi % period
    local x1 = (x0 + 1) % period
    local y1 = (y0 + 1) % period
    local a = Hash2(x0, y0)
    local b = Hash2(x1, y0)
    local c = Hash2(x0, y1)
    local d = Hash2(x1, y1)
    local ab = a + (b - a) * sx
    local cd = c + (d - c) * sx
    return ab + (cd - ab) * sy
end

--- 四倍频分形噪声，u/v 均在 0..1 内
---@param u number
---@param v number
---@return number
local function Fbm(u, v)
    local sum, amp, norm, p = 0.0, 1.0, 0.0, 4
    for _ = 1, 4 do
        sum = sum + amp * SmoothNoise(u * p, v * p, p)
        norm = norm + amp
        amp = amp * 0.5
        p = p * 2
    end
    return sum / norm
end

---@param image Image
---@param srgb boolean
---@return Texture2D
local function ImageToTexture(image, srgb)
    local tex = Texture2D:new()
    if srgb then
        tex:SetSRGB(true)
    end
    tex:SetNumLevels(1)
    tex:SetData(image, true)
    return tex
end

--- 生成卤猪脚皮肤的三套贴图：albedo（sRGB）、ORM（AO/粗糙度/金属度）、法线
---@return Texture2D albedo
---@return Texture2D orm
---@return Texture2D normal
local function BakeSkinTextures()
    local size = TEX_SIZE
    ---@type number[]
    local heights = {}
    ---@type number[]
    local bases = {}
    ---@type number[]
    local fines = {}
    ---@type number[]
    local pores = {}

    for y = 0, size - 1 do
        local v = y / size
        for x = 0, size - 1 do
            local u = x / size
            local base = Fbm(u, v)
            local fine = SmoothNoise(u * 16.0, v * 16.0, 16)
            local pore = SmoothNoise(u * 34.0, v * 34.0, 34)
            -- 皮肤细纹
            local wrinkle = SmoothNoise(u * 8.0, v * 8.0, 8)
            -- 横向皮褶（法线用）：少量、被噪声打乱
            local ring = math.sin(v * math.pi * 2.0 * 9.0 + SmoothNoise(u * 4.0, v * 4.0, 4) * 7.0)
            local idx = y * size + x + 1
            bases[idx] = base
            fines[idx] = fine
            pores[idx] = pore
            heights[idx] = base * 0.52 + fine * 0.18 + pore * 0.10 + wrinkle * 0.05 + ring * 0.10
        end
    end

    local albedoImg = Image.new()
    albedoImg:SetSize(size, size, 4)
    local ormImg = Image.new()
    ormImg:SetSize(size, size, 4)
    local normalImg = Image.new()
    normalImg:SetSize(size, size, 4)

    local normalStrength = 2.2
    for y = 0, size - 1 do
        local row = y * size
        for x = 0, size - 1 do
            local idx = row + x + 1
            local base = bases[idx] or 0.5
            local fine = fines[idx] or 0.5
            local pore = pores[idx] or 0.0

            -- 均匀的枣红色卤皮，颜色只做轻微起伏，层次交给皮褶和反光
            local r = 0.48 + 0.11 * (base - 0.5) + 0.025 * (fine - 0.5)
            local g = 0.175 + 0.05 * (base - 0.5) + 0.012 * (fine - 0.5)
            local b = 0.068 + 0.022 * (base - 0.5) + 0.006 * (fine - 0.5)
            -- 毛孔：稀疏暗点
            local pk = SmoothStep(0.60, 0.90, pore)
            local poreK = 1.0 - 0.10 * pk
            r = Clamp(r * poreK, 0.0, 1.0)
            g = Clamp(g * poreK, 0.0, 1.0)
            b = Clamp(b * poreK, 0.0, 1.0)
            albedoImg:SetPixel(x, y, Color(r, g, b, 1.0))

            -- ORM：AO / 粗糙度 / 金属度（卤汁挂皮，偏亮）
            local ao = Clamp(0.84 + 0.16 * base - 0.10 * pk, 0.62, 1.0)
            local rough = Clamp(0.46 + 0.05 * (base - 0.5) + 0.04 * (fine - 0.5) + 0.03 * pk, 0.34, 0.62)
            ormImg:SetPixel(x, y, Color(ao, rough, 0.0, 1.0))

            -- 法线：由高度场做中心差分（环绕平铺）
            local xm = (x - 1) % size
            local xp = (x + 1) % size
            local ym = (y - 1) % size
            local yp = (y + 1) % size
            local hl = heights[ym * size + x + 1] or 0.0
            local hr = heights[yp * size + x + 1] or 0.0
            local hd = heights[row + xm + 1] or 0.0
            local hu = heights[row + xp + 1] or 0.0
            local nx = (hl - hr) * normalStrength
            local ny = (hd - hu) * normalStrength
            local len = math.sqrt(nx * nx + ny * ny + 1.0)
            nx = nx / len
            ny = ny / len
            local nz = 1.0 / len
            normalImg:SetPixel(x, y, Color(nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5, 1.0))
        end
    end

    return ImageToTexture(albedoImg, false), ImageToTexture(ormImg, false), ImageToTexture(normalImg, false)
end

--- 卤猪脚皮肤材质：复用 TextureBaker 的 PBR 表面着色器，接自己的三套贴图
---@param uvX number
---@param uvY number
---@return Material
local function MakeSkinMaterial(uvX, uvY)
    if skinAlbedo_ == nil or skinOrm_ == nil or skinNormal_ == nil then
        skinAlbedo_, skinOrm_, skinNormal_ = BakeSkinTextures()
    end
    local albedo = skinAlbedo_
    local orm = skinOrm_
    local normal = skinNormal_
    if albedo == nil or orm == nil or normal == nil then
        error("BraisedPork: skin textures failed")
    end
    local mat = Material:new()
    mat:SetSurfaceShader("urhox-libs/Rendering/TextureBaker/Shaders/BakedOpaqueVertexColor.shader")
    mat:SetSurfaceTexture("albedo_map", albedo)
    mat:SetSurfaceTexture("orm_map", orm)
    mat:SetSurfaceTexture("normal_map", normal)
    mat:SetShaderParameter("tint_color", Variant(Color(1, 1, 1, 1)))
    mat:SetShaderParameter("tint_mode", Variant(0.0))
    mat:SetShaderParameter("vertex_color_scale", Variant(1.0))
    mat:SetShaderParameter("roughness_scale", Variant(1.0))
    mat:SetShaderParameter("metallic_scale", Variant(1.0))
    mat:SetShaderParameter("normal_strength", Variant(1.0))
    mat:SetShaderParameter("uv_scale", Variant(Vector2(uvX, uvY)))
    mat:SetShaderParameter("macro_params", Variant(Vector4(0, 0, 0, 0)))
    mat:SetShaderParameter("macro_ground", Variant(0.0))
    return mat
end

--- 纯色 PBR 材质（骨、肉、髓）
---@param color Color
---@param metallic number
---@param roughness number
---@return Material
local function Solid(color, metallic, roughness)
    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    material:SetShaderParameter("MatDiffColor", Variant(color))
    material:SetShaderParameter("MatSpecColor", Variant(Color(0.35, 0.35, 0.35, 1.0)))
    material:SetShaderParameter("Metallic", Variant(metallic))
    material:SetShaderParameter("Roughness", Variant(roughness))
    return material
end

-- 猪脚侧轮廓（半径 → y）：切段网格也按这条轮廓裁剪
---@type { [1]: number, [2]: number }[]
local PROFILE = {
    { 0.000, 0.000 },
    { 0.047, 0.000 },
    { 0.050, 0.014 },
    { 0.051, 0.045 },
    { 0.051, 0.085 },
    { 0.049, 0.125 },
    { 0.046, 0.160 },
    { 0.043, 0.190 },
    { 0.041, 0.215 },
    { 0.040, 0.234 },
    { 0.038, 0.248 },
    { 0.033, 0.258 },
    { 0.024, 0.265 },
    { 0.000, 0.270 },
}

-- 轻微弯曲的体轴线（真实卤猪脚接近直的粗圆柱，只在末端略弯）
---@param t number
---@return number
local function BendZ(t)
    return 0.012 * t * t
end

---@param t number
---@return number
local function BendSlope(t)
    return 0.024 * t / LENGTH
end

--- 皮肤表面形变：肌肉起伏、皱纹、深皮褶、脚掌两瓣
---@param x number
---@param y number
---@param z number
---@return number
---@return number
---@return number
local function DeformSkin(x, y, z)
    local t = y / LENGTH
    local r = math.sqrt(x * x + z * z)

    local s = 1.0
    local flat = 1.0
    if r > 1e-6 then
        local dirX = x / r
        local dirZ = z / r

        -- 小腿的轻微肌肉起伏
        local bump = 0.003 * math.exp(-((t - 0.30) / 0.20) ^ 2) * math.max(0.0, dirZ)

        -- 细碎皱纹
        local wrinkle = 0.012 * math.sin(y * 700.0 + 1.6 * dirX)
            + 0.008 * math.sin(y * 1400.0 + 2.4 * dirZ)
        -- 五道明显凹进去的深皮褶
        local groove = -(0.075 * math.exp(-((t - 0.15) / 0.022) ^ 2)
            + 0.085 * math.exp(-((t - 0.28) / 0.020) ^ 2)
            + 0.080 * math.exp(-((t - 0.41) / 0.018) ^ 2)
            + 0.105 * math.exp(-((t - 0.58) / 0.018) ^ 2)
            + 0.095 * math.exp(-((t - 0.70) / 0.016) ^ 2))
        groove = groove * (0.60 + 0.40 * math.sin(2.0 * math.atan(z, x) + 1.3))
        wrinkle = wrinkle + groove

        -- 脚掌沿 X 方向略微分成两瓣
        local lobe = 0.0
        if t > 0.82 then
            local k = (t - 0.82) / 0.18
            lobe = 0.18 * k * (dirX * dirX - dirZ * dirZ)
        end

        -- 脚掌略压扁
        if t > 0.78 then
            flat = 1.0 - 0.16 * (t - 0.78) / 0.22
        end

        s = 1.0 + bump / r + wrinkle + lobe
    end

    local offX = x * s
    local offZ = z * s * flat
    local theta = math.atan(BendSlope(t))
    local cosT, sinT = math.cos(theta), math.sin(theta)
    return offX, y - offZ * sinT, BendZ(t) + offZ * cosT
end

--- 轮廓在高度 y 处的半径
---@param y number
---@return number
local function ProfileRadius(y)
    local prev = PROFILE[1]
    if prev == nil then
        return 0.0
    end
    for i = 2, #PROFILE do
        local cur = PROFILE[i]
        if cur == nil then
            break
        end
        local y1 = cur[2]
        local y0 = prev[2]
        local r0 = prev[1]
        local r1 = cur[1]
        if y <= y1 then
            if y1 - y0 <= 1e-6 then
                return r1
            end
            return r0 + (r1 - r0) * ((y - y0) / (y1 - y0))
        end
        prev = cur
    end
    return 0.0
end

--- 轮廓在 [y0, y1] 之间的折线，用于生成一段皮肤
---@param y0 number
---@param y1 number
---@return Vector2[]
local function ProfileSlice(y0, y1)
    ---@type Vector2[]
    local pts = {}
    for _, p in ipairs(PROFILE) do
        local py = p[2]
        if py >= y0 - 1e-6 and py <= y1 + 1e-6 then
            pts[#pts + 1] = Vector2(p[1], py)
        end
    end
    if #pts == 0 then
        pts[#pts + 1] = Vector2(ProfileRadius(y0), y0)
    else
        local first = pts[1]
        if first ~= nil and first.y > y0 + 1e-6 then
            table.insert(pts, 1, Vector2(ProfileRadius(y0), y0))
        end
    end
    local last = pts[#pts]
    if last == nil or last.y < y1 - 1e-6 then
        pts[#pts + 1] = Vector2(ProfileRadius(y1), y1)
    end
    return pts
end

-- 两瓣大蹄的位置：前伸、压扁、向尖端收窄，中间形成 V 形蹄缝
local TOE_T = 0.90
local TOE_BASE_Y = TOE_T * LENGTH
local TOE_BASE_Z = BendZ(TOE_T)
local TOE_THETA = math.atan(BendSlope(TOE_T))
local TOE_DIR_Y = math.cos(TOE_THETA)
local TOE_DIR_Z = math.sin(TOE_THETA)
local TOE_Y = TOE_BASE_Y + TOE_DIR_Y * 0.008
local TOE_Z = TOE_BASE_Z + TOE_DIR_Z * 0.008
local TOE_ANGLE = math.deg(TOE_THETA)

---@param dx number
---@param splay number
---@return ProceduralGeometry
local function BuildToe(dx, splay)
    local g = SphereGeometry(0.023, 16, 12):Scale(0.95, 1.55, 0.85)
    -- 蹄甲向尖端收窄
    g:Deform(function(x, y, z)
        local k = 1.0 - 0.18 * ((y + 0.03565) / 0.0713)
        return x * k, y, z * k
    end)
    g:ApplyQuaternion(Quaternion(TOE_ANGLE, Vector3.RIGHT))
    g:ApplyQuaternion(Quaternion(splay, Vector3.FORWARD))
    g:Translate(dx, TOE_Y, TOE_Z)
    g:ApplyGradientColor({
        axis = Vector3.UP,
        from = 0.22,
        to = 0.295,
        colorFrom = Color(0.95, 0.89, 0.85),
        colorTo = Color(0.62, 0.52, 0.47),
    })
    return g
end

--- 整只猪脚原有的切口断面：不规则熟肉 + 四根参差骨茬
---@param b PropBuilder
---@param offset number 切段重新居中时的平移
local function AddBaseFace(b, offset)
    local meat = CircleGeometry(0.044, 36)
    meat:Deform(function(x, y, z)
        local a = math.atan(y, x)
        local k = 1.0 + 0.09 * math.sin(a * 3.0 + 0.6) + 0.05 * math.sin(a * 5.0 - 1.1)
        return x * k, y * k, z
    end)
    meat:Scale(1.0, 0.85, 1.0)
    meat:ApplyQuaternion(Quaternion(-90, Vector3.RIGHT))
    meat:Translate(0, -0.0015 + offset, 0)
    b:Add("meat", meat)

    ---@param x number
    ---@param z number
    ---@param radius number
    ---@param len number
    ---@param tiltX number
    ---@param tiltZ number
    local function BoneStub(x, z, radius, len, tiltX, tiltZ)
        local g = CylinderGeometry(radius, radius * 0.9, len, 12)
        g:ApplyQuaternion(Quaternion(tiltX, Vector3.RIGHT))
        g:ApplyQuaternion(Quaternion(tiltZ, Vector3.FORWARD))
        g:Translate(x, -len * 0.42 + offset, z)
        return g
    end
    b:Add("bone", BoneStub(-0.011, 0.004, 0.011, 0.034, 7.0, -5.0))
    b:Add("bone", BoneStub(0.011, -0.006, 0.009, 0.030, -6.0, 6.0))
    b:Add("bone", BoneStub(0.003, 0.014, 0.007, 0.024, 9.0, 2.0))
    b:Add("bone", BoneStub(-0.007, -0.014, 0.006, 0.020, -8.0, -7.0))
end

--- 新切开的断面：熟肉圆片 + 两根骨茬
---@param b PropBuilder
---@param y number 切面高度（猪脚局部坐标）
---@param up boolean 切面是否朝 +Y
---@param offset number 切段重新居中时的平移
local function AddCutFace(b, y, up, offset)
    local cap = CircleGeometry(ProfileRadius(y) * 0.98, 30)
    cap:ApplyQuaternion(Quaternion(up and 90.0 or -90.0, Vector3.RIGHT))
    cap:Translate(0, y + offset + (up and -0.0015 or 0.0015), 0)
    b:Add("meat", cap)

    local boneY = y + offset + (up and 0.0022 or -0.0022)
    b:Add("bone", CylinderGeometry(0.0095, 0.009, 0.007, 12):Translate(-0.0115, boneY, 0))
    b:Add("bone", CylinderGeometry(0.0095, 0.009, 0.007, 12):Translate(0.0115, boneY, 0))
end

--- 猪脚的一段（整只、剩余、切块共用同一套皮肤与断面）。
--- recenter 为 true 时把原点移到该段中心，并把蹄与断面一起平移。
---@param y0 number
---@param y1 number
---@param recenter boolean
---@return PropBuilderProp
---@return number restZ 段身在局部 +Z 方向的最大半径（猪脚局部 +Z 朝下），供贴板高度使用
local function BuildTrotterPart(y0, y1, recenter)
    local center = (y0 + y1) * 0.5
    local offset = recenter and -center or 0.0
    local b = PropBuilder.new()

    local skin = LatheGeometry(ProfileSlice(y0, y1), 44)
    skin:Scale(1.0, 1.0, 0.85)
    skin:Deform(DeformSkin)
    skin = ToCreasedNormals(skin, math.rad(70))
    skin:ApplyGradientColor({
        axis = Vector3.UP,
        from = 0.20,
        to = 0.275,
        colorFrom = Color(1, 1, 1),
        colorTo = Color(0.76, 0.66, 0.60),
    })
    local box = skin:GetBoundingBox() --[[@as BoundingBox]]
    local restZ = box.max.z
    skin:Translate(0, offset, 0)
    b:Add("skin", skin)

    -- 只有包含蹄尖的那一段才有两瓣大蹄
    if y1 >= LENGTH - 1e-6 then
        local toeL = BuildToe(-0.025, 6.0)
        local toeR = BuildToe(0.025, -6.0)
        if recenter then
            toeL:Translate(0, offset, 0)
            toeR:Translate(0, offset, 0)
        end
        b:Add("skin", toeL)
        b:Add("skin", toeR)
    end

    if y0 <= 1e-6 then
        AddBaseFace(b, offset)
    else
        AddCutFace(b, y0, false, offset)
    end
    if y1 < LENGTH - 1e-6 then
        AddCutFace(b, y1, true, offset)
    end

    return b:Build(), restZ
end

--- 懒加载资源（贴图与各段模型只生成一次）
local function EnsureResources()
    if stageProps_[0] ~= nil then
        return
    end
    skinMaterial_ = MakeSkinMaterial(2.0, 1.0)
    local meatMat = Solid(Color(0.42, 0.17, 0.11), 0.0, 0.52)
    local boneMat = Solid(Color(0.72, 0.65, 0.51), 0.0, 0.4)
    materials_ = {
        skin = skinMaterial_,
        meat = meatMat,
        bone = boneMat,
    }
    cleaverMetal_ = Solid(Color(0.52, 0.54, 0.57), 0.85, 0.25)
    cleaverHandle_ = Solid(Color(0.14, 0.09, 0.055), 0.0, 0.7)

    -- 整只与剩余猪脚：按四等分裁剪，剁完一刀就换成真正切短的网格
    for stage = 0, CHOP_SEGMENTS - 1 do
        local y1 = LENGTH * (1.0 - stage / CHOP_SEGMENTS)
        local prop, restZ = BuildTrotterPart(0.0, y1, false)
        stageProps_[stage] = prop
        if stage == 0 then
            restZWhole_ = restZ
        end
    end
    -- 四段切块：第 1 段带蹄尖，最后一段带原始切口断面
    for k = 1, CHOP_SEGMENTS do
        local y1 = LENGTH * (1.0 - (k - 1) / CHOP_SEGMENTS)
        local y0 = LENGTH * (1.0 - k / CHOP_SEGMENTS)
        local prop, restZ = BuildTrotterPart(y0, y1, true)
        pieceProps_[k] = prop
        pieceRestZ_[k] = restZ
    end
    print("[清馨] 卤猪脚模型与皮肤贴图已生成")
end

--- 整只猪脚贴板时的轴心高度
---@param boardTop number 菜板上表面高度
---@param scale number 猪脚整体缩放
---@return number
function BraisedPork.RestY(boardTop, scale)
    EnsureResources()
    return boardTop + restZWhole_ * scale
end

--- 放置一只卤猪脚。pivot 在切口端，scale 为整体缩放。
---@param parent Node
---@param name string
---@param position Vector3
---@param rotation? Quaternion
---@param scale? number
---@return Node
function BraisedPork.Spawn(parent, name, position, rotation, scale)
    EnsureResources()
    local mats = materials_
    local node = parent:CreateChild(name)
    node:AddTag("NoStaticMerge")
    node.position = position
    if rotation ~= nil then
        node.rotation = rotation
    end
    if scale ~= nil and scale ~= 1.0 then
        node.scale = Vector3(scale, scale, scale)
    end
    -- 模型挂在一个子节点上，剁的时候只换这里的网格
    local modelNode = node:CreateChild("TrotterModel")
    modelNode:AddTag("NoStaticMerge")
    ---@type StaticModel[]|nil
    local modelComponents = nil
    if stageProps_[0] ~= nil and mats ~= nil then
        modelComponents = PropBuilder.Attach(modelNode, stageProps_[0], mats)
    end
    hookParent_ = parent
    trotters_[#trotters_ + 1] = {
        node = node,
        state = "pot",
        t = 0.0,
        chops = 0,
        fromPos = node.position,
        fromRot = node.rotation,
        liftPos = node.position,
        targetPos = node.position,
        targetRot = node.rotation,
        yScaleFrom = 1.0,
        yScaleTo = 1.0,
        yScaleT = 1.0,
        modelNode = modelNode,
        modelComponents = modelComponents,
        potPos = node.position,
        potRot = node.rotation,
    }
    return node
end

--- 是否有一只猪脚正在铁钩上飞向菜板
---@return boolean
function BraisedPork.IsMoving()
    for _, e in ipairs(trotters_) do
        if e.state == "moving" then
            return true
        end
    end
    return false
end

--- 是否还能再勾一只猪脚（锅里还有、且没有正在勾取或停在案板上的）
---@return boolean
function BraisedPork.CanHook()
    local hasPot = false
    for _, e in ipairs(trotters_) do
        if e.state == "moving" or e.state == "board" then
            return false
        end
        if e.state == "pot" then
            hasPot = true
        end
    end
    return hasPot
end

--- 取消还没落刀的剁切动画（不产生切块）
function BraisedPork.CancelChop()
    if chop_ ~= nil then
        chop_ = nil
        if cleaverNode_ ~= nil then
            cleaverNode_:SetDeepEnabled(false)
        end
    end
end

--- 菜板上还没装盘的切块数量
---@return integer
function BraisedPork.ChoppedPieceCount()
    if hookParent_ == nil then
        return 0
    end
    local count = 0
    for i = 0, hookParent_.numChildren - 1 do
        local child = hookParent_:GetChild(i)
        if child.name:sub(1, 12) == "ChoppedPiece" then
            count = count + 1
        end
    end
    return count
end

--- 菜板是否正被卤猪脚占用（勾取飞行、在案板上或还有没装盘的切块）
---@return boolean
function BraisedPork.BoardOccupied()
    for _, e in ipairs(trotters_) do
        if e.state == "moving" or e.state == "board" then
            return true
        end
    end
    return BraisedPork.ChoppedPieceCount() > 0
end

--- 把菜板上剁好的切块收进餐盘。盘里已有上一只的切块时，两批一起重新铺网格。
---@param trayNode Node
function BraisedPork.PlatePieces(trayNode)
    if trayNode == nil or hookParent_ == nil then
        return
    end
    local root = hookParent_
    -- 装盘接管切块位置，先停掉还在进行的落板动画
    settlePieces_ = {}
    ---@type Node[]
    local pieces = {}
    -- 盘里已有的切块（上一只剁好的）也要一起重新铺
    for i = 0, trayNode.numChildren - 1 do
        local child = trayNode:GetChild(i)
        if child.name:sub(1, 12) == "ChoppedPiece" then
            pieces[#pieces + 1] = child
        end
    end
    for i = 0, root.numChildren - 1 do
        local child = root:GetChild(i)
        if child.name:sub(1, 12) == "ChoppedPiece" then
            pieces[#pieces + 1] = child
        end
    end
    if #pieces == 0 then
        return
    end
    local trayRotInv = trayNode.worldRotation:Inverse()
    local count = #pieces
    -- 排成网格：每行最多 PLATE_MAX_COLS 块，列距按块长、行距按块粗留缝
    local cols = math.min(count, PLATE_MAX_COLS)
    local rows = math.ceil(count / cols)
    ---@type BraisedPorkPlateItem[]
    local items = {}
    for i, piece in ipairs(pieces) do
        local row = (i - 1) // cols
        local col = (i - 1) % cols
        -- 末行块数可能更少，按本行实际块数居中
        local rowCount = math.min(cols, count - row * cols)
        local worldPos = piece.worldPosition
        local worldRot = piece.worldRotation
        piece:SetParent(trayNode)
        local startLocal = trayNode:WorldToLocal(worldPos)
        local startRot = trayRotInv * worldRot
        piece.position = startLocal
        piece.rotation = startRot
        -- 切块原本沿 Z 横放；绕盘面 Y 轴转 90° 让长度轴朝 X，
        -- 端盘时切块铺满整个视野宽度，而不是前后排成一条
        local targetRot = Quaternion(-90.0, Vector3.UP) * startRot
        items[#items + 1] = {
            node = piece,
            fromPos = startLocal,
            toPos = Vector3(
                (col - (rowCount - 1) * 0.5) * PLATE_COL_STEP,
                PLATE_PIECE_Y,
                (row - (rows - 1) * 0.5) * PLATE_ROW_STEP),
            fromRot = startRot,
            toRot = targetRot,
        }
    end
    plate_ = { t = 0.0, items = items }
end

-- ===== 铁钩勾取动画 =====

---@param k number
---@return number
local function EaseOut(k)
    return 1.0 - (1.0 - k) * (1.0 - k)
end

---@param k number
---@return number
local function EaseInOut(k)
    return k * k * (3.0 - 2.0 * k)
end

--- 在场景里建一把铁钩（只建一次），默认隐藏
local function EnsureHook()
    if hookNode_ ~= nil then
        return
    end
    local parent = hookParent_
    if parent == nil then
        return
    end
    hookMaterial_ = Solid(Color(0.14, 0.14, 0.16), 0.75, 0.3)
    local b = PropBuilder.new()
    -- 竖杆
    b:Add("metal", CylinderGeometry(0.012, 0.012, 0.55, 10):Translate(0, 0.30, 0))
    -- 下方开口的弯钩（半圆环翻转到下半圈）
    b:Add("metal", TorusGeometry(0.045, 0.011, 8, 14, math.pi)
        :ApplyQuaternion(Quaternion(180, Vector3.FORWARD))
        :Translate(0, 0.045, 0))
    -- 杆与钩的接头
    b:Add("metal", SphereGeometry(0.016, 10, 8):Translate(0, 0.075, 0))

    local hook = parent:CreateChild("TrotterHook")
    hook:AddTag("NoStaticMerge")
    PropBuilder.Attach(hook, b:Build(), { metal = hookMaterial_ --[[@as Material]] })
    hook:SetDeepEnabled(false)
    hookNode_ = hook
end

--- 勾取锅里的一只猪脚，移到 targetPos 并以 targetRot 放下。
--- 一次只处理一只；有动画进行中或无猪脚可勾时返回 false。
---@param targetPos Vector3
---@param targetRot Quaternion
---@return boolean
function BraisedPork.HookNext(targetPos, targetRot)
    EnsureResources()
    EnsureHook()
    local hook = hookNode_
    if hook == nil then
        return false
    end
    if chop_ ~= nil and chop_.active then
        return false
    end
    for _, e in ipairs(trotters_) do
        if e.state == "moving" or e.state == "board" then
            return false
        end
    end
    local chosen = nil --[[@as BraisedTrotterEntry|nil]]
    for _, e in ipairs(trotters_) do
        if e.state == "pot" then
            chosen = e
            break
        end
    end
    if chosen == nil then
        return false
    end
    local node = chosen.node
    chosen.state = "moving"
    chosen.t = 0.0
    chosen.fromPos = node.position
    chosen.fromRot = node.rotation
    chosen.liftPos = Vector3(chosen.fromPos.x, chosen.fromPos.y + 0.42, chosen.fromPos.z)
    chosen.targetPos = targetPos
    chosen.targetRot = targetRot
    hook:SetDeepEnabled(true)
    hook.position = node:LocalToWorld(Vector3(0.0, 0.14, 0.0))
    return true
end

-- ===== 剁猪脚 =====

--- 在场景里建一把菜刀（只建一次），刀刃下沿在节点原点，默认隐藏
local function EnsureCleaver()
    if cleaverNode_ ~= nil then
        return
    end
    EnsureResources()
    local parent = hookParent_
    if parent == nil then
        return
    end
    local blade = cleaverMetal_
    local handle = cleaverHandle_
    if blade == nil or handle == nil then
        return
    end
    local b = PropBuilder.new()
    -- 中式菜刀：宽刀身，刀背在上、刀刃贴着 y=0，刀柄朝 -X（玩家一侧）
    b:Add("blade", ChamferBoxGeometry(0.22, 0.17, 0.009, 0.0015):Translate(0, 0.085, 0))
    b:Add("blade", ChamferBoxGeometry(0.23, 0.022, 0.014, 0.002):Translate(0, 0.177, 0))
    -- 刀柄（沿 X 方向，从刀身左侧伸向玩家）
    b:Add("handle", CylinderGeometry(0.016, 0.018, 0.15, 12)
        :ApplyQuaternion(Quaternion(90, Vector3.FORWARD))
        :Translate(-0.16, 0.17, 0))
    b:Add("blade", CylinderGeometry(0.020, 0.020, 0.03, 12)
        :ApplyQuaternion(Quaternion(90, Vector3.FORWARD))
        :Translate(-0.095, 0.17, 0))

    local node = parent:CreateChild("Cleaver")
    node:AddTag("NoStaticMerge")
    PropBuilder.Attach(node, b:Build(), { blade = blade, handle = handle })
    -- 刀身朝向镜头一侧偏转，玩家能看到完整刀面，刀柄在近处
    node.rotation = Quaternion(-35, Vector3.UP)
    node:SetDeepEnabled(false)
    cleaverNode_ = node
end

--- 创建剁切音效（独立节点，菜刀隐藏时也能正常出声）
local function EnsureChopAudio()
    if chopSource_ ~= nil then
        return
    end
    local parent = hookParent_
    if parent == nil then
        return
    end
    chopSound_ = cache:GetResource("Sound", CHOP_SOUND_PATH)
    if chopSound_ == nil then
        if not chopSoundWarned_ then
            chopSoundWarned_ = true
            print("[清馨] 剁猪脚音效加载失败")
        end
        return
    end
    local node = parent:CreateChild("ChopAudio")
    node:AddTag("NoStaticMerge")
    chopSource_ = node:CreateComponent("SoundSource")
    if chopSource_ ~= nil then
        chopSource_.soundType = SOUND_EFFECT
    end
end

--- 切换猪脚当前显示的剩余段（0=整只，1~3=剁掉后剩下的部分）
---@param entry BraisedTrotterEntry
---@param stage integer
local function SetTrotterStage(entry, stage)
    local modelNode = entry.modelNode
    local mats = materials_
    if modelNode == nil or mats == nil or stageProps_[stage] == nil then
        return
    end
    local old = entry.modelComponents
    if old ~= nil then
        for _, component in ipairs(old) do
            modelNode:RemoveComponent(component)
        end
    end
    entry.modelComponents = PropBuilder.Attach(modelNode, stageProps_[stage], mats)
end

--- 从猪脚上切下一节：切块在原位置生成，再滑开落板
---@param entry BraisedTrotterEntry
---@param boardTop number 菜板上表面高度
local function SpawnSegment(entry, boardTop)
    local parent = hookParent_
    local index = entry.chops + 1
    local prop = pieceProps_[index]
    local mats = materials_
    if parent == nil or prop == nil or mats == nil then
        return
    end
    local node = entry.node
    local rot = node.rotation
    local axis = rot * Vector3(0.0, 1.0, 0.0)
    local base = node.position
    local baseScale = node.scale.x
    local y1 = LENGTH * (1.0 - (index - 1) / CHOP_SEGMENTS)
    local y0 = LENGTH * (1.0 - index / CHOP_SEGMENTS)
    local centerLocal = (y0 + y1) * 0.5
    local restY = boardTop + (pieceRestZ_[index] or 0.045) * baseScale

    local piece = parent:CreateChild("ChoppedPiece" .. tostring(#trotters_) .. "_" .. tostring(index))
    piece:AddTag("NoStaticMerge")
    piece.scale = Vector3(baseScale, baseScale, baseScale)
    -- 切块保持完整一节长度，只沿长度向蹄尖方向让出刀缝：
    -- 落刀瞬间就能看到断面与切块之间断开，而不是拼回一根
    local pieceDist = centerLocal * baseScale + PIECE_GAP
    local worldPos = Vector3(base.x + axis.x * pieceDist, base.y,
        base.z + axis.z * pieceDist)
    local worldRot = Quaternion(((entry.chops % 3) - 1) * 8.0, Vector3.UP) * rot
    PropBuilder.Attach(piece, prop, mats)

    -- 切块从断面处横向甩开、微微翻滚后落回菜板；
    -- 甩开距离大于猪脚直径，落板后与剩余身体明确分开，一眼看出少了一节
    local rollDeg = (entry.chops % 2 == 0) and -14.0 or 14.0
    local side = Vector3(axis.z, 0.0, -axis.x)
    if side:Length() < 0.001 then
        side = Vector3(1.0, 0.0, 0.0)
    else
        side = side:Normalized()
    end
    local sideSign = (entry.chops % 2 == 0) and -1.0 or 1.0
    local slideSide = PIECE_SLIDE_SIDE * sideSign
    local toPos = Vector3(
        worldPos.x + side.x * slideSide + axis.x * PIECE_SLIDE_ALONG,
        restY,
        worldPos.z + side.z * slideSide + axis.z * PIECE_SLIDE_ALONG)
    piece.position = worldPos
    piece.rotation = worldRot
    settlePieces_[#settlePieces_ + 1] = {
        node = piece,
        fromPos = worldPos,
        toPos = toPos,
        fromRot = worldRot,
        toRot = Quaternion(rollDeg, Vector3.FORWARD) * worldRot,
        t = 0.0,
        dur = PIECE_FALL_TIME,
    }
end

--- 把剩余还没剁下的各节原地转成切块（与剩余身体完全重合）。
--- 剁完最后一刀时只补最后一节；剁到一半就离开时把剩下的几节一起补上。
---@param entry BraisedTrotterEntry
---@param fromIndex integer 从第几节开始补（1 为蹄尖段，CHOP_SEGMENTS 为切口端段）
local function ClaimRemainingSegments(entry, fromIndex)
    local parent = hookParent_
    local mats = materials_
    if parent == nil or mats == nil then
        return
    end
    local node = entry.node
    local axis = node.rotation * Vector3(0.0, 1.0, 0.0)
    local base = node.position
    local baseScale = node.scale.x
    for index = fromIndex, CHOP_SEGMENTS do
        local prop = pieceProps_[index]
        if prop ~= nil then
            local y1 = LENGTH * (1.0 - (index - 1) / CHOP_SEGMENTS)
            local y0 = LENGTH * (1.0 - index / CHOP_SEGMENTS)
            local centerLocal = (y0 + y1) * 0.5
            local piece = parent:CreateChild(
                "ChoppedPiece" .. tostring(#trotters_) .. "_" .. tostring(index))
            piece:AddTag("NoStaticMerge")
            piece.scale = Vector3(baseScale, baseScale, baseScale)
            piece.position = Vector3(base.x + axis.x * centerLocal * baseScale, base.y,
                base.z + axis.z * centerLocal * baseScale)
            piece.rotation = node.rotation
            PropBuilder.Attach(piece, prop, mats)
        end
    end
end

--- 离开剁切台时清理案板：没剁过的原样放回锅里，剁了一半的把剩余各节补成切块
function BraisedPork.ResetBoardTrotters()
    for _, e in ipairs(trotters_) do
        if e.state == "board" then
            if e.chops == 0 then
                e.state = "pot"
                e.node.position = e.potPos
                e.node.rotation = e.potRot
                SetTrotterStage(e, 0)
                e.node:SetDeepEnabled(true)
            else
                ClaimRemainingSegments(e, e.chops + 1)
                e.node:SetDeepEnabled(false)
                e.state = "done"
            end
        end
    end
end


--- 剁菜板上的下一只整猪脚（一次切下一节）
---@param boardTop number 菜板上表面高度
---@return boolean
function BraisedPork.ChopNext(boardTop)
    EnsureResources()
    EnsureCleaver()
    EnsureChopAudio()
    local cleaver = cleaverNode_
    if cleaver == nil then
        return false
    end
    if chop_ ~= nil and chop_.active then
        return false
    end
    local chosen = nil --[[@as BraisedTrotterEntry|nil]]
    for _, e in ipairs(trotters_) do
        -- 最后一节留在案板上，不再需要剁，所以只需剁 CHOP_SEGMENTS-1 刀
        if e.state == "board" and e.chops < CHOP_SEGMENTS - 1 then
            chosen = e
            break
        end
    end
    if chosen == nil then
        return false
    end
    local node = chosen.node
    local axis = node.rotation * Vector3(0.0, 1.0, 0.0)
    local remainingAfter = 1.0 - (chosen.chops + 1) / CHOP_SEGMENTS
    local cutDist = remainingAfter * LENGTH * node.scale.x
    local cx = node.position.x + axis.x * cutDist
    local cz = node.position.z + axis.z * cutDist
    local startY = node.position.y + 0.14
    cleaver.position = Vector3(cx, startY, cz)
    cleaver:SetDeepEnabled(true)
    chop_ = {
        active = true,
        t = 0.0,
        impact = false,
        entry = chosen,
        x = cx,
        z = cz,
        startY = startY,
        endY = 1.002,
        boardTop = boardTop,
    }
    return true
end

--- 当前整只猪脚的剁切进度（已剁节数 / 总节数 / 是否有可剁的整只猪脚）
---@return integer filled
---@return integer total
---@return boolean active
function BraisedPork.GetChopProgress()
    for _, e in ipairs(trotters_) do
        if e.state == "board" then
            return e.chops, CHOP_SEGMENTS, true
        end
    end
    if chopLinger_ > 0.0 then
        return CHOP_SEGMENTS, CHOP_SEGMENTS, true
    end
    return 0, CHOP_SEGMENTS, false
end

--- 每帧推进勾取与剁切动画
---@param dt number
function BraisedPork.Update(dt)
    local hook = hookNode_
    for _, e in ipairs(trotters_) do
        if e.state == "moving" then
            local node = e.node
            e.t = e.t + dt
            if e.t < RISE_TIME then
                local k = EaseOut(e.t / RISE_TIME)
                node.position = e.fromPos:Lerp(e.liftPos, k)
            elseif e.t < RISE_TIME + FLY_TIME then
                local k = EaseInOut((e.t - RISE_TIME) / FLY_TIME)
                local p = e.liftPos:Lerp(e.targetPos, k)
                node.position = Vector3(p.x, p.y + math.sin(math.pi * k) * 0.20, p.z)
                node.rotation = e.fromRot:Slerp(e.targetRot, k)
            else
                node.position = e.targetPos
                node.rotation = e.targetRot
                e.state = "board"
                if hook ~= nil then
                    hook:SetDeepEnabled(false)
                end
            end
            if e.state == "moving" and hook ~= nil then
                hook.position = node:LocalToWorld(Vector3(0.0, 0.14, 0.0))
            end
        end
        -- 剁切后残余猪脚的回弹
        if e.yScaleT < 0.2 and e.yScaleTo > 0.0 then
            e.yScaleT = e.yScaleT + dt
            local k = math.min(e.yScaleT / 0.2, 1.0)
            local sx = e.node.scale.x
            e.node.scale = Vector3(sx, Lerp(e.yScaleFrom, e.yScaleTo, EaseOut(k)), sx)
        end
    end

    if chop_ ~= nil and chop_.active then
        local c = chop_
        local cleaver = cleaverNode_
        c.t = c.t + dt
        if not c.impact then
            local k = Clamp(c.t / 0.24, 0.0, 1.0)
            local e = k * k
            if cleaver ~= nil then
                cleaver.position = Vector3(c.x, Lerp(c.startY, c.endY, e), c.z)
            end
            if k >= 1.0 then
                c.impact = true
                c.t = 0.0
                if chopSound_ ~= nil and chopSource_ ~= nil then
                    local freq = chopSound_:GetFrequency() * (0.94 + math.random() * 0.12)
                    chopSource_:Play(chopSound_, freq, 1.0)
                end
                local entry = c.entry
                if entry ~= nil then
                    local node = entry.node
                    local baseScale = node.scale.x
                    SpawnSegment(entry, c.boardTop)
                    entry.chops = entry.chops + 1
                    SetTrotterStage(entry, entry.chops)
                    -- 剁完第 CHOP_SEGMENTS-1 刀后只剩最后一节：它留在案板上不再剁，
                    -- 原地转成切块，和剁下的前几块凑成 CHOP_SEGMENTS 块
                    if entry.chops >= CHOP_SEGMENTS - 1 then
                        ClaimRemainingSegments(entry, CHOP_SEGMENTS)
                        node:SetDeepEnabled(false)
                        entry.state = "done"
                        chopLinger_ = 0.9
                    else
                        -- 落刀瞬间新的一段被压一下再弹回，剁感更实
                        entry.yScaleFrom = baseScale * 0.90
                        entry.yScaleTo = baseScale
                        entry.yScaleT = 0.0
                        node.scale = Vector3(baseScale, entry.yScaleFrom, baseScale)
                    end
                end
            end
        else
            -- 落刀后先吃住 0.06s，再顺着刀口抬回，避免菜刀在肉里凭空消失
            if c.t > 0.06 then
                local k = Clamp((c.t - 0.06) / 0.26, 0.0, 1.0)
                local e = EaseOut(k)
                if cleaver ~= nil then
                    cleaver.position = Vector3(c.x, Lerp(c.endY, c.startY, e), c.z)
                end
                if k >= 1.0 then
                    if cleaver ~= nil then
                        cleaver:SetDeepEnabled(false)
                    end
                    chop_ = nil
                end
            end
        end
    end

    -- 剁下的切块滑开、翻滚、落板
    for i = #settlePieces_, 1, -1 do
        local p = settlePieces_[i]
        p.t = p.t + dt
        local k = math.min(p.t / p.dur, 1.0)
        local e = EaseOut(k)
        local pos = p.fromPos:Lerp(p.toPos, e)
        pos.y = pos.y + math.sin(math.pi * k) * 0.018
        p.node.position = pos
        p.node.rotation = p.fromRot:Slerp(p.toRot, e)
        if k >= 1.0 then
            p.node.position = p.toPos
            p.node.rotation = p.toRot
            table.remove(settlePieces_, i)
        end
    end

    if plate_ ~= nil then
        plate_.t = plate_.t + dt
        local k = math.min(plate_.t / PLATE_TIME, 1.0)
        local e = EaseInOut(k)
        for _, item in ipairs(plate_.items) do
            local p = item.fromPos:Lerp(item.toPos, e)
            p.y = p.y + math.sin(math.pi * e) * 0.035
            item.node.position = p
            item.node.rotation = item.fromRot:Slerp(item.toRot, e)
        end
        if k >= 1.0 then
            plate_ = nil
        end
    end

    if chopLinger_ > 0.0 then
        chopLinger_ = math.max(0.0, chopLinger_ - dt)
    end
end

return BraisedPork
