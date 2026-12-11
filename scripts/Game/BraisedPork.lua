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

    local normalStrength = 3.0
    for y = 0, size - 1 do
        local row = y * size
        for x = 0, size - 1 do
            local idx = row + x + 1
            local base = bases[idx] or 0.5
            local fine = fines[idx] or 0.5
            local pore = pores[idx] or 0.0

            -- 卤汁色：整体偏均匀的枣红/琥珀，靠细纹而非大斑块出层次
            local t = Clamp(0.30 + 0.55 * base, 0.0, 1.0)
            local r, g, b
            if t < 0.5 then
                local k = t / 0.5
                r = Lerp(0.34, 0.56, k)
                g = Lerp(0.14, 0.24, k)
                b = Lerp(0.06, 0.10, k)
            else
                local k = (t - 0.5) / 0.5
                r = Lerp(0.56, 0.74, k)
                g = Lerp(0.24, 0.38, k)
                b = Lerp(0.10, 0.16, k)
            end
            -- 细颗粒感
            local grain = (fine - 0.5) * 0.08
            r = r + grain
            g = g + grain * 0.7
            b = b + grain * 0.5
            -- 毛孔：稀疏暗点
            local pk = SmoothStep(0.60, 0.90, pore)
            local poreK = 1.0 - 0.16 * pk
            r = Clamp(r * poreK, 0.0, 1.0)
            g = Clamp(g * poreK, 0.0, 1.0)
            b = Clamp(b * poreK, 0.0, 1.0)
            albedoImg:SetPixel(x, y, Color(r, g, b, 1.0))

            -- ORM：AO / 粗糙度 / 金属度（卤汁挂皮，偏亮）
            local ao = Clamp(0.84 + 0.16 * base - 0.10 * pk, 0.62, 1.0)
            local rough = Clamp(0.34 + 0.06 * (base - 0.5) + 0.05 * (fine - 0.5) + 0.03 * pk, 0.22, 0.52)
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
    -- 侧轮廓（x 半径）：切端接近满径，腿身近圆柱、缓慢收细
    local profile = {
        { 0.000, 0.000 },
        { 0.044, 0.000 },
        { 0.047, 0.014 },
        { 0.049, 0.045 },
        { 0.049, 0.085 },
        { 0.048, 0.125 },
        { 0.046, 0.160 },
        { 0.044, 0.190 },
        { 0.042, 0.215 },
        { 0.041, 0.234 },
        { 0.039, 0.248 },
        { 0.034, 0.258 },
        { 0.025, 0.265 },
        { 0.000, 0.270 },
    }
    ---@type Vector2[]
    local pts = {}
    for i, p in ipairs(profile) do
        pts[i] = Vector2(p[1], p[2])
    end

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

    local skin = LatheGeometry(pts, 44)
    skin:Scale(1.0, 1.0, 0.85)
    skin:Deform(function(x, y, z)
        local t = y / LENGTH
        local r = math.sqrt(x * x + z * z)

        local s = 1.0
        local flat = 1.0
        if r > 1e-6 then
            local dirX = x / r
            local dirZ = z / r

            -- 小腿的轻微肌肉起伏
            local bump = 0.003 * math.exp(-((t - 0.30) / 0.20) ^ 2) * math.max(0.0, dirZ)

            -- 几条深浅不一的大皮褶 + 细碎皱纹，按角度扰动避免规则圆环
            ---@param center number
            ---@param width number
            ---@param amp number
            ---@param phase number
            local function FoldBand(center, width, amp, phase)
                local d = (t - center) / width
                return amp * math.exp(-d * d) * math.sin(y * 260.0 + phase)
            end
            local wrinkle = FoldBand(0.18, 0.06, 0.05, 0.3)
                + FoldBand(0.34, 0.07, 0.06, 1.7)
                + FoldBand(0.50, 0.06, 0.045, 3.1)
                + FoldBand(0.68, 0.05, 0.07, 0.9)
            wrinkle = wrinkle + 0.010 * math.sin(y * 900.0 + 2.0 * dirX)
                + 0.008 * math.sin(y * 1500.0 + 3.0 * dirZ)
            wrinkle = wrinkle * (0.70 + 0.30 * math.sin(2.0 * math.atan(z, x) + y * 40.0))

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
    end)
    -- 切口与蹄缝保留硬边
    skin = ToCreasedNormals(skin, math.rad(70))
    skin:ApplyGradientColor({
        axis = Vector3.UP,
        from = 0.20,
        to = 0.275,
        colorFrom = Color(1, 1, 1),
        colorTo = Color(0.76, 0.66, 0.60),
    })

    -- 两瓣大蹄：前伸、压扁、向尖端收窄，中间形成 V 形蹄缝
    local toeT = 0.90
    local toeBaseY = toeT * LENGTH
    local toeBaseZ = BendZ(toeT)
    local toeTheta = math.atan(BendSlope(toeT))
    local toeDirY, toeDirZ = math.cos(toeTheta), math.sin(toeTheta)
    local toeY = toeBaseY + toeDirY * 0.008
    local toeZ = toeBaseZ + toeDirZ * 0.008
    local toeAngle = math.deg(toeTheta)
    ---@param dx number
    ---@param splay number
    local function Toe(dx, splay)
        local g = SphereGeometry(0.023, 16, 12):Scale(0.95, 1.55, 0.85)
        -- 蹄甲向尖端收窄
        g:Deform(function(x, y, z)
            local k = 1.0 - 0.18 * ((y + 0.03565) / 0.0713)
            return x * k, y, z * k
        end)
        g:ApplyQuaternion(Quaternion(toeAngle, Vector3.RIGHT))
        g:ApplyQuaternion(Quaternion(splay, Vector3.FORWARD))
        g:Translate(dx, toeY, toeZ)
        g:ApplyGradientColor({
            axis = Vector3.UP,
            from = 0.22,
            to = 0.295,
            colorFrom = Color(0.95, 0.89, 0.85),
            colorTo = Color(0.62, 0.52, 0.47),
        })
        return g
    end
    local toeL = Toe(-0.025, 6.0)
    local toeR = Toe(0.025, -6.0)

    -- 切口：不规则熟肉断面 + 四根参差的骨茬
    local meat = CircleGeometry(0.044, 36)
    meat:Deform(function(x, y, z)
        local a = math.atan(y, x)
        local k = 1.0 + 0.09 * math.sin(a * 3.0 + 0.6) + 0.05 * math.sin(a * 5.0 - 1.1)
        return x * k, y * k, z
    end)
    meat:Scale(1.0, 0.85, 1.0)
    meat:ApplyQuaternion(Quaternion(-90, Vector3.RIGHT))
    meat:Translate(0, -0.0015, 0)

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
        g:Translate(x, -len * 0.42, z)
        return g
    end
    local bone1 = BoneStub(-0.011, 0.004, 0.011, 0.034, 7.0, -5.0)
    local bone2 = BoneStub(0.011, -0.006, 0.009, 0.030, -6.0, 6.0)
    local bone3 = BoneStub(0.003, 0.014, 0.007, 0.024, 9.0, 2.0)
    local bone4 = BoneStub(-0.007, -0.014, 0.006, 0.020, -8.0, -7.0)

    local b = PropBuilder.new()
    b:Add("skin", skin)
    b:Add("skin", toeL)
    b:Add("skin", toeR)
    b:Add("meat", meat)
    b:Add("bone", bone1)
    b:Add("bone", bone2)
    b:Add("bone", bone3)
    b:Add("bone", bone4)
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
        meat = Solid(Color(0.42, 0.17, 0.11), 0.0, 0.52),
        bone = Solid(Color(0.82, 0.76, 0.63), 0.0, 0.34),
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
