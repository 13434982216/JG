-- 卤猪脚：程序化几何 + 程序化 PBR 皮肤贴图（卤汁焦糖色、毛孔、法线细节）
-- 单只猪脚以「切口端」为原点，向 +Y 延伸约 24cm，便于后续用铁钩勾取、搬到菜板上剁。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local BraisedPork = {}

local LENGTH = 0.262
local TEX_SIZE = 256

---@type Material|nil
local skinMaterial_
---@type table<string, Material>|nil
local materials_
---@type PropBuilderProp|nil
local prop_

-- 已放置在场景里的猪脚（供铁钩勾取）
---@class BraisedTrotterEntry
---@field node Node
---@field state string
---@field t number
---@field fromPos Vector3
---@field fromRot Quaternion
---@field liftPos Vector3
---@field targetPos Vector3
---@field targetRot Quaternion

---@type BraisedTrotterEntry[]
local trotters_ = {}
---@type Node|nil
local hookNode_
---@type Node|nil
local hookParent_
---@type Material|nil
local hookMaterial_
local RISE_TIME = 0.45
local FLY_TIME = 0.9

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
            local idx = y * size + x + 1
            bases[idx] = base
            fines[idx] = fine
            pores[idx] = pore
            heights[idx] = base * 0.55 + fine * 0.22 + pore * 0.13 + wrinkle * 0.10
        end
    end

    local albedoImg = Image.new()
    albedoImg:SetSize(size, size, 4)
    local ormImg = Image.new()
    ormImg:SetSize(size, size, 4)
    local normalImg = Image.new()
    normalImg:SetSize(size, size, 4)

    local normalStrength = 2.4
    for y = 0, size - 1 do
        local row = y * size
        for x = 0, size - 1 do
            local idx = row + x + 1
            local base = bases[idx] or 0.5
            local fine = fines[idx] or 0.5
            local pore = pores[idx] or 0.0

            -- 卤汁焦糖色：红棕 -> 琥珀色，整体调亮方便在暖光暗场景里看清
            local t = SmoothStep(0.22, 0.82, base)
            local r, g, b
            if t < 0.5 then
                local k = t / 0.5
                r = Lerp(0.32, 0.58, k)
                g = Lerp(0.13, 0.25, k)
                b = Lerp(0.06, 0.11, k)
            else
                local k = (t - 0.5) / 0.5
                r = Lerp(0.58, 0.82, k)
                g = Lerp(0.25, 0.48, k)
                b = Lerp(0.11, 0.22, k)
            end
            -- 细颗粒感
            local grain = (fine - 0.5) * 0.10
            r = r + grain
            g = g + grain * 0.7
            b = b + grain * 0.5
            -- 毛孔：稀疏暗点
            local pk = SmoothStep(0.62, 0.92, pore)
            local poreK = 1.0 - 0.18 * pk
            r = Clamp(r * poreK, 0.0, 1.0)
            g = Clamp(g * poreK, 0.0, 1.0)
            b = Clamp(b * poreK, 0.0, 1.0)
            albedoImg:SetPixel(x, y, Color(r, g, b, 1.0))

            -- ORM：AO / 粗糙度 / 金属度（湿润但不过分镜面）
            local ao = Clamp(0.84 + 0.16 * base - 0.10 * pk, 0.62, 1.0)
            local rough = Clamp(0.48 - 0.06 * (t - 0.5) + 0.06 * (fine - 0.5) + 0.04 * pk, 0.32, 0.66)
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
---@return Material
local function CreateSkinMaterial()
    local albedo, orm, normal = BakeSkinTextures()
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
    mat:SetShaderParameter("uv_scale", Variant(Vector2(2.0, 1.0)))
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

--- 单只猪脚的几何体（切口端在 y=0，蹄尖朝 +Y）
--- 参考真实猪前脚：短粗的小腿肉 → 脚踝收细并起皱 → 脚掌外扩 → 两瓣蹄
---@return PropBuilderProp
local function BuildProp()
    -- 侧轮廓（x 半径）：切端接近满径，腿身近圆柱，脚踝略收，脚掌平顺过渡
    local profile = {
        { 0.000, 0.000 },
        { 0.050, 0.000 },
        { 0.052, 0.012 },
        { 0.054, 0.035 },
        { 0.055, 0.065 },
        { 0.055, 0.095 },
        { 0.054, 0.125 },
        { 0.052, 0.150 },
        { 0.049, 0.170 },
        { 0.047, 0.188 },
        { 0.047, 0.202 },
        { 0.048, 0.216 },
        { 0.047, 0.230 },
        { 0.043, 0.242 },
        { 0.034, 0.252 },
        { 0.020, 0.258 },
        { 0.000, 0.262 },
    }
    ---@type Vector2[]
    local pts = {}
    for i, p in ipairs(profile) do
        pts[i] = Vector2(p[1], p[2])
    end

    -- 中线弯曲：小腿基本竖直，脚踝以下向前折出约 40°
    ---@param t number
    ---@return number
    local function BendZ(t)
        local b = 0.015 * t * t
        if t > 0.70 then
            local k = (t - 0.70) / 0.30
            b = b + 0.039 * k * k
        end
        return b
    end
    -- 中线斜率 dB/dy，用于让截面跟着弯折方向转
    ---@param t number
    ---@return number
    local function BendSlope(t)
        local s = 0.030 * t / LENGTH
        if t > 0.70 then
            s = s + (2.0 * 0.039 * ((t - 0.70) / 0.30)) / (0.30 * LENGTH)
        end
        return s
    end

    local skin = LatheGeometry(pts, 32)
    skin:Scale(1.0, 1.0, 0.85)
    skin:Deform(function(x, y, z)
        local t = y / LENGTH
        local r = math.sqrt(x * x + z * z)

        local s = 1.0
        local flat = 1.0
        if r > 1e-6 then
            local dirX = x / r
            local dirZ = z / r

            -- 小腿外侧的轻微肌肉起伏（不对称）
            local bump = 0.004 * math.exp(-((t - 0.34) / 0.18) ^ 2) * math.max(0.0, dirZ)
            -- 脚踝后侧的脚跟鼓包
            local heel = 0.006 * math.exp(-((t - 0.74) / 0.10) ^ 2) * math.max(0.0, -dirZ)

            -- 脚踝处两圈皮肤褶皱
            local fold = 0.0
            if t > 0.56 and t < 0.76 then
                local f = (t - 0.56) / 0.20
                fold = 0.07 * math.sin(f * math.pi) * math.sin(f * math.pi * 4.0)
            end

            -- 脚掌沿 X 方向分成两瓣（Z 方向收窄，形成蹄缝）
            local lobe = 0.0
            if t > 0.78 then
                local k = (t - 0.78) / 0.22
                lobe = 0.32 * k * (dirX * dirX - dirZ * dirZ)
            end

            -- 脚掌进一步压扁（蹄甲比小腿扁）
            if t > 0.80 then
                flat = 1.0 - 0.20 * (t - 0.80) / 0.20
            end

            s = 1.0 + bump / r + heel / r + fold + lobe
        end

        -- 截面跟随中线弯折，避免斜切变形
        local offX = x * s
        local offZ = z * s * flat
        local theta = math.atan(BendSlope(t))
        local cosT, sinT = math.cos(theta), math.sin(theta)
        return offX, y - offZ * sinT, BendZ(t) + offZ * cosT
    end)
    -- 切口与蹄缝保留硬边，避免端面被平滑成圆头
    skin = ToCreasedNormals(skin, math.rad(50))
    -- 顶点色：轻微沿腿的皮肤起伏 + 蹄部略深的角质色
    skin:ApplyNoiseColor({ scale = Vector3(0, 12, 0), base = 0.93, range = 0.07, seed = 9 })
    skin:ApplyGradientColor({
        axis = Vector3.UP,
        from = 0.180,
        to = 0.265,
        colorFrom = Color(1, 1, 1),
        colorTo = Color(0.74, 0.64, 0.58),
    })

    -- 两瓣蹄：沿脚掌折角前伸、压扁、尖端收窄的蹄甲
    local toeT = 0.90
    local toeBaseY = toeT * LENGTH
    local toeBaseZ = BendZ(toeT)
    local toeTheta = math.atan(BendSlope(toeT))
    local toeDirY, toeDirZ = math.cos(toeTheta), math.sin(toeTheta)
    local toeY = toeBaseY + toeDirY * 0.012
    local toeZ = toeBaseZ + toeDirZ * 0.012
    local toeAngle = math.deg(toeTheta)
    ---@param dx number
    ---@param splay number
    local function Toe(dx, splay)
        local g = SphereGeometry(0.024, 16, 12):Scale(0.90, 1.70, 0.58)
        -- 蹄甲从根部向尖端收窄
        g:Deform(function(x, y, z)
            local k = 1.0 - 0.30 * ((y + 0.0408) / 0.0816)
            return x * k, y, z * k
        end)
        g:ApplyQuaternion(Quaternion(toeAngle, Vector3.RIGHT))
        g:ApplyQuaternion(Quaternion(splay, Vector3.FORWARD))
        g:Translate(dx, toeY, toeZ)
        g:ApplyGradientColor({
            axis = Vector3.UP,
            from = 0.22,
            to = 0.29,
            colorFrom = Color(0.95, 0.89, 0.85),
            colorTo = Color(0.60, 0.51, 0.46),
        })
        return g
    end
    local toeL = Toe(-0.024, 8.0)
    local toeR = Toe(0.024, -8.0)

    -- 切口：外圈皮、皮下脂肪、熟肉、两根并排的骨头与骨髓
    local fat = RingGeometry(0.040, 0.050, 28)
        :Scale(1.0, 0.85, 1.0)
        :ApplyQuaternion(Quaternion(-90, Vector3.RIGHT))
        :Translate(0, -0.0012, 0)
    local meat = CircleGeometry(0.040, 28)
        :Scale(1.0, 0.85, 1.0)
        :ApplyQuaternion(Quaternion(-90, Vector3.RIGHT))
        :Translate(0, -0.0022, 0)
    local boneL = CylinderGeometry(0.0100, 0.0095, 0.004, 14):Translate(-0.0115, -0.0042, 0)
    local boneR = CylinderGeometry(0.0100, 0.0095, 0.004, 14):Translate(0.0115, -0.0042, 0)
    local marrowL = CylinderGeometry(0.0048, 0.0046, 0.004, 10):Translate(-0.0115, -0.0066, 0)
    local marrowR = CylinderGeometry(0.0048, 0.0046, 0.004, 10):Translate(0.0115, -0.0066, 0)

    local b = PropBuilder.new()
    b:Add("skin", skin)
    b:Add("skin", toeL)
    b:Add("skin", toeR)
    b:Add("fat", fat)
    b:Add("meat", meat)
    b:Add("bone", boneL)
    b:Add("bone", boneR)
    b:Add("marrow", marrowL)
    b:Add("marrow", marrowR)
    return b:Build()
end

--- 懒加载资源（贴图只生成一次）
local function EnsureResources()
    if prop_ ~= nil then
        return
    end
    skinMaterial_ = CreateSkinMaterial()
    materials_ = {
        skin = skinMaterial_,
        fat = Solid(Color(0.86, 0.74, 0.56), 0.0, 0.55),
        meat = Solid(Color(0.40, 0.16, 0.11), 0.0, 0.52),
        bone = Solid(Color(0.80, 0.74, 0.60), 0.0, 0.34),
        marrow = Solid(Color(0.34, 0.12, 0.09), 0.0, 0.5),
    }
    prop_ = BuildProp()
    print("[清馨] 卤猪脚模型与皮肤贴图已生成")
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
    local prop = prop_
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
    if prop ~= nil and mats ~= nil then
        PropBuilder.Attach(node, prop, mats)
    end
    hookParent_ = parent
    trotters_[#trotters_ + 1] = {
        node = node,
        state = "pot",
        t = 0.0,
        fromPos = node.position,
        fromRot = node.rotation,
        liftPos = node.position,
        targetPos = node.position,
        targetRot = node.rotation,
    }
    return node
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
    for _, e in ipairs(trotters_) do
        if e.state == "moving" then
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

--- 每帧推进勾取动画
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
                e.state = "done"
                if hook ~= nil then
                    hook:SetDeepEnabled(false)
                end
            end
            if e.state == "moving" and hook ~= nil then
                hook.position = node:LocalToWorld(Vector3(0.0, 0.14, 0.0))
            end
        end
    end
end

return BraisedPork
