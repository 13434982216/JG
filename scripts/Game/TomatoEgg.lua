-- 番茄炒鸡蛋操作台：案板上把番茄一刀刀切成片 → 和蛋液一起下锅 → 旁边炒锅颠锅 → 装盘出餐
-- 成品对应前台餐槽 / 出餐单里的「番茄滑蛋」
local U = require("Game.Util")
local Tray = require("Game.Tray")
local Dishes = require("Game.Dishes")
local BeefBalls = require("Game.BeefBalls")
local BraisedPork = require("Game.BraisedPork")

local TomatoEgg = {}

-- 操作台复用后墙最左侧那块共用菜板（卤猪脚 / 番茄炒蛋共用）；蛋液碗放在菜板角落
local STATION_X = 11.5
local BOARD_Z = 3.9
local BOARD_TOP_Y = 1.010
local BOARD_TRAY_Y = 1.012
local EGG_BOWL_X = 11.70
local EGG_BOWL_Z = 4.19
-- 玩家站多近可以开始操作（菜板与炒锅分别在两端，取中间点放宽一点距离）
local NEAR_DIST = 2.2
local NEAR_CENTER_Z = (BOARD_Z + 0.7) * 0.5

-- 后墙台面右侧那口炒锅（z = 0.7，由本模块自建，颠锅时整体起伏）
local WOK_X = 11.5
local WOK_Z = 0.7
local WOK_NODE_Y = 1.13
local WOK_RIM_Y = 1.222
local WOK_OIL_Y = 1.165

local PHASE_IDLE = "idle"
local PHASE_CUT = "cut"
local PHASE_LOAD = "load"
local PHASE_TOSS = "toss"
local PHASE_DONE = "done"

-- 3 个番茄，每个切 2 刀，一刀出一片，另一片作余下部分
local TOMATO_COUNT = 3
local CUT_PER_TOMATO = 2
local CUT_TOTAL = TOMATO_COUNT * CUT_PER_TOMATO
-- 番茄横向压扁比例
local OBLATE = 0.88
-- 颠几下算熟
local TOSS_TOTAL = 8
local TOSS_TIME = 0.55
local CUT_DOWN_TIME = 0.14
local CUT_HOLD_TIME = 0.04
local CUT_UP_TIME = 0.15
-- 最后一刀切完稍停一下再下锅，让切好的番茄片摆稳
local CUT_LINGER = 0.42
local SLICE_SETTLE_TIME = 0.34
local LOAD_FLY = 0.50
local LOAD_ARC = 0.42
local LOAD_STEP = 0.026
local EGG_PIECE_COUNT = 10

local DISH_NAME = "番茄滑蛋"
local DISH_IMAGE = "image/dish_fill_tomato_egg.png"
local TEX_TOMATO_SKIN = "image/tex_tomato_skin.png"
local CUT_SOUND_PATH = "audio/sfx/chop_trotter.mp3"
local STIR_SOUND_PATH = "audio/sfx/stir_fry_beef.mp3"

---@type GameMaterials|nil
local mats_
---@type Node|nil
local stationNode_
---@type Material|nil
local tomatoSkinMat_
---@type Material|nil
local tomatoFleshMat_
---@type Material|nil
local tomatoCookedMat_
---@type Material|nil
local eggRawMat_
---@type Material|nil
local eggCookedMat_
---@type Material|nil
local eggLiquidMat_
---@type Material|nil
local calyxMat_
---@type Model|nil
local wholeTomatoModel_
---@type Model|nil
local calyxLeafModel_
---@type Model|nil
local stemModel_
---@type Model|nil
local rem2SkinModel_
---@type Model|nil
local rem2FleshModel_
---@type Model[]
local sliceSkinModels_ = {}
---@type Model[]
local sliceFleshModels_ = {}
---@type Node|nil
local knifeNode_
---@type Node|nil
local bowlNode_
---@type Node|nil
local bowlLiquidNode_
---@type Node|nil
local wokNode_
---@type Node|nil
local wokOilNode_
---@type Node|nil
local wokGarnishRoot_
---@type Node|nil
local wokSteamRoot_

--- 番茄片上/下盘状态与炒锅里的一件食材共用
---@class TomatoPiece
---@field node Node
---@field comps StaticModel[]
---@field kind string
---@field home Vector3
---@field scale number
---@field a number
---@field b number
---@field centerX number
---@field flatRot Quaternion
---@field restPos Vector3
---@field restRot Quaternion
---@field wokBase Vector3
---@field angle number
---@field radius number
---@field phase number
---@field spin number
---@field baseRot Quaternion

---@class TomatoEntry
---@field x number
---@field z number
---@field radius number
---@field center Vector3
---@field wholeNode Node
---@field rem2Node Node
---@field slices TomatoPiece[]
---@field stage integer
---@type TomatoEntry[]
local tomatoes_ = {}
---@type TomatoPiece[]
local slicePieces_ = {}
---@type TomatoPiece[]
local eggPieces_ = {}
---@type TomatoPiece[]
local wokPieces_ = {}
---@type { node: Node, base: Vector3, angle: number, radius: number }[]
local wokGarnish_ = {}
---@type { node: Node, baseY: number, phase: number, speed: number }[]
local wokSteams_ = {}
---@type Node[]
local juiceDrops_ = {}

---@class TomatoSliceAnim
---@field node Node
---@field fromPos Vector3
---@field toPos Vector3
---@field fromRot Quaternion
---@field toRot Quaternion
---@field t number
---@field delay number
---@field dur number
---@field arc number
---@type TomatoSliceAnim[]
local sliceAnims_ = {}

---@class TomatoLoadItem
---@field piece TomatoPiece
---@field from Vector3
---@field fromRot Quaternion
---@field fromScale number
---@field to Vector3
---@field toRot Quaternion
---@field targetScale number
---@field start number
---@field done boolean
---@field arcHeight number
---@type { t: number, items: TomatoLoadItem[], duration: number }|nil
local load_ = nil
local loadSizzleDone_ = false

---@class TomatoCutAnim
---@field t number
---@field impact boolean
---@field tomatoIndex integer
---@field x number
---@field z number
---@field startY number
---@field endY number
---@type TomatoCutAnim|nil
local cut_ = nil
local cutLinger_ = 0.0

local phase_ = PHASE_IDLE
local cuts_ = 0
local tossCount_ = 0
local tossAnimT_ = 1.0
local cookedVisual_ = false
local time_ = 0.0
-- 案板上有暂存的餐盘时藏起待机番茄，避免穿进盘子里
local boardHiddenForTray_ = false

---@type Sound|nil
local cutSound_
---@type Sound|nil
local stirSound_
---@type SoundSource|nil
local cutSource_
---@type SoundSource|nil
local stirSource_

-- 三个番茄在共用菜板中部靠里一侧排开，切片朝玩家方向（-X）滑落
---@type { x: number, z: number, r: number }[]
local TOMATO_SPOTS = {
    { x = STATION_X + 0.10, z = BOARD_Z - 0.14, r = 0.054 },
    { x = STATION_X + 0.10, z = BOARD_Z, r = 0.058 },
    { x = STATION_X + 0.10, z = BOARD_Z + 0.14, r = 0.055 },
}

--- 每个番茄切出来的三片：前段 / 中段 / 后段（归一化 x 范围，沿 X 轴切开）
---@class TomatoSliceDef
---@field x0 number
---@field x1 number
---@field centerX number
---@field cap0 number
---@field cap1 number
---@field flatSign number
---@type TomatoSliceDef[]
local SLICE_DEFS = {
    { x0 = -1.0, x1 = -1.0 / 3.0, centerX = -2.0 / 3.0, cap0 = 0, cap1 = 1, flatSign = 1 },
    { x0 = -1.0 / 3.0, x1 = 1.0 / 3.0, centerX = 0.0, cap0 = -1, cap1 = 1, flatSign = 1 },
    { x0 = 1.0 / 3.0, x1 = 1.0, centerX = 2.0 / 3.0, cap0 = -1, cap1 = 0, flatSign = -1 },
}

-- 切片平躺后在菜板上的三个位置（相对 STATION_X）与轻微偏转
---@type number[]
local SLICE_REST_X = { -0.14, 0.0, 0.14 }
---@type number[]
local SLICE_YAWS = { -9.0, 5.0, -3.0 }

local FLAT_POS = Quaternion(90.0, Vector3.FORWARD)
local FLAT_NEG = Quaternion(-90.0, Vector3.FORWARD)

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

---@param t number
---@return number
local function Smooth(t)
    local x = Clamp(t, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)
end

---@param color Color
---@param metallic number
---@param roughness number
---@param spec? Color
---@return Material
local function Solid(color, metallic, roughness, spec)
    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    material:SetShaderParameter("MatDiffColor", Variant(color))
    material:SetShaderParameter("MatSpecColor", Variant(spec or Color(0.35, 0.35, 0.35, 1.0)))
    material:SetShaderParameter("Metallic", Variant(metallic))
    material:SetShaderParameter("Roughness", Variant(roughness))
    return material
end

---@param texturePath string
---@param roughness number
---@return Material
local function TexturedMaterial(texturePath, roughness)
    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    local texture = cache:GetResource("Texture2D", texturePath)
    if texture ~= nil then
        material:SetTexture(TU_DIFFUSE, texture)
    end
    material:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    material:SetShaderParameter("MatSpecColor", Variant(Color(0.30, 0.30, 0.30, 1.0)))
    material:SetShaderParameter("Metallic", Variant(0.0))
    material:SetShaderParameter("Roughness", Variant(roughness))
    return material
end

--- 生成式番茄切面贴图：果肉、三室籽腔、籽粒与外圈果皮
---@return Texture2D
local function BakeTomatoFleshTexture()
    local size = 256
    local image = Image.new()
    image:SetSize(size, size, 4)

    ---@type { x: number, y: number, rx: number, ry: number, rot: number }[]
    local seeds = {}
    for li = 0, 2 do
        local baseAng = li * math.pi * 2.0 / 3.0 + math.pi / 2.0
        for s = 0, 2 do
            local r = 0.40 + s * 0.15
            local ang = baseAng + (s - 1) * 0.17
            seeds[#seeds + 1] = {
                x = math.cos(ang) * r,
                y = math.sin(ang) * r,
                rx = 0.050,
                ry = 0.032,
                rot = ang + math.pi / 2.0,
            }
        end
    end

    for py = 0, size - 1 do
        local ny = (py / (size - 1)) * 2.0 - 1.0
        for px = 0, size - 1 do
            local nx = (px / (size - 1)) * 2.0 - 1.0
            local rr = math.sqrt(nx * nx + ny * ny)
            local ang = math.atan(ny, nx)
            -- 基础果肉红
            local r, g, b = 0.86, 0.24, 0.11
            local grain = 0.5 + 0.5 * math.sin(ang * 18.0 + rr * 14.0)
            r = r + 0.04 * (grain - 0.5)
            g = g + 0.03 * (grain - 0.5)
            -- 中央胎座颜色更浅
            if rr < 0.25 then
                local k = 1.0 - rr / 0.25
                k = k * k * 0.72
                r = Lerp(r, 0.94, k)
                g = Lerp(g, 0.54, k)
                b = Lerp(b, 0.38, k)
            end
            -- 三室籽腔（半透明暗红果胶）
            local sector = ((ang + math.pi) % (math.pi * 2.0 / 3.0)) - math.pi / 3.0
            local sectorDist = math.abs(sector) / 0.52
            local radialT = (rr - 0.25) / (0.78 - 0.25)
            if radialT > 0.0 and radialT < 1.0 and sectorDist < 1.0 then
                local inside = (1.0 - sectorDist) * math.sin(Clamp(radialT, 0.0, 1.0) * math.pi)
                local k = Clamp(inside * 1.15, 0.0, 1.0) * 0.58
                r = Lerp(r, 0.66, k)
                g = Lerp(g, 0.11, k)
                b = Lerp(b, 0.05, k)
            end
            -- 外圈果皮深红
            if rr > 0.90 then
                local k = Clamp((rr - 0.90) / 0.10, 0.0, 1.0)
                r = Lerp(r, 0.60, k)
                g = Lerp(g, 0.07, k)
                b = Lerp(b, 0.04, k)
            end
            image:SetPixel(px, py, Color(r, g, b, 1.0))
        end
    end

    -- 籽粒：米黄色小椭圆
    for _, sd in ipairs(seeds) do
        local cs = math.cos(sd.rot)
        local sn = math.sin(sd.rot)
        for py = -12, 12 do
            for px = -16, 16 do
                local lx = px / 16.0
                local ly = py / 12.0
                if lx * lx + ly * ly <= 1.0 then
                    local wx = lx * sd.rx * cs - ly * sd.ry * sn + sd.x
                    local wy = lx * sd.rx * sn + ly * sd.ry * cs + sd.y
                    local ix = math.floor((wx * 0.5 + 0.5) * (size - 1) + 0.5)
                    local iy = math.floor((wy * 0.5 + 0.5) * (size - 1) + 0.5)
                    if ix >= 0 and ix < size and iy >= 0 and iy < size then
                        image:SetPixel(ix, iy, Color(0.96, 0.86, 0.58, 1.0))
                    end
                end
            end
        end
    end

    local tex = Texture2D:new()
    tex:SetSRGB(true)
    tex:SetNumLevels(1)
    tex:SetData(image, true)
    return tex
end

---@param node Node
---@param model Model
---@param material Material
---@param castShadows boolean
---@return StaticModel
local function AddModel(node, model, material, castShadows)
    local comp = node:CreateComponent("StaticModel")
    comp.model = model
    comp.material = material
    comp.castShadows = castShadows
    return comp
end

--- 用 CustomGeometry 烘一个 Model 出来
---@param station Node
---@param name string
---@param builder fun(geo: CustomGeometry)
---@return Model
local function BuildCustomModel(station, name, builder)
    local proto = station:CreateChild("Build_" .. name)
    local geo = proto:CreateComponent("CustomGeometry") --[[@as CustomGeometry]]
    geo:BeginGeometry(0, TRIANGLE_LIST)
    builder(geo)
    geo:Commit()
    local model = Model:new()
    geo:FillModel(model)
    proto:Remove()
    return model
end

--- 椭球外壳：x ∈ [x0, x1] 的旋转面，shift 用于把切片几何居中
---@param x0 number
---@param x1 number
---@param shift number
---@return fun(geo: CustomGeometry)
local function ShellBuilder(x0, x1, shift)
    return function(geo)
        local rings = 10
        local segs = 28
        local function RingX(i)
            local t = i / rings
            local x = x0 + (x1 - x0) * t
            local rho = math.sqrt(math.max(0.001, 1.0 - x * x))
            return x, rho
        end
        ---@param x number
        ---@param rho number
        ---@param theta number
        ---@return Vector3, Vector3
        local function Vert(x, rho, theta)
            local z = rho * math.cos(theta)
            local y = OBLATE * rho * math.sin(theta)
            local nx = x
            local ny = y / (OBLATE * OBLATE)
            local nz = z
            local len = math.sqrt(nx * nx + ny * ny + nz * nz)
            if len < 1e-6 then len = 1.0 end
            return Vector3(x + shift, y, z), Vector3(nx / len, ny / len, nz / len)
        end
        for ix = 0, rings - 1 do
            local xa, ra = RingX(ix)
            local xb, rb = RingX(ix + 1)
            local v0 = (xa + 1.0) * 0.5
            local v1 = (xb + 1.0) * 0.5
            for ia = 0, segs - 1 do
                local t0 = ia * math.pi * 2.0 / segs
                local t1 = (ia + 1) * math.pi * 2.0 / segs
                local p00, n00 = Vert(xa, ra, t0)
                local p01, n01 = Vert(xa, ra, t1)
                local p10, n10 = Vert(xb, rb, t0)
                local p11, n11 = Vert(xb, rb, t1)
                local u0 = ia / segs
                local u1 = (ia + 1) / segs
                geo:DefineVertex(p00); geo:DefineNormal(n00); geo:DefineTexCoord(Vector2(u0, v0))
                geo:DefineVertex(p10); geo:DefineNormal(n10); geo:DefineTexCoord(Vector2(u0, v1))
                geo:DefineVertex(p01); geo:DefineNormal(n01); geo:DefineTexCoord(Vector2(u1, v0))
                geo:DefineVertex(p01); geo:DefineNormal(n01); geo:DefineTexCoord(Vector2(u1, v0))
                geo:DefineVertex(p10); geo:DefineNormal(n10); geo:DefineTexCoord(Vector2(u0, v1))
                geo:DefineVertex(p11); geo:DefineNormal(n11); geo:DefineTexCoord(Vector2(u1, v1))
            end
        end
    end
end

---@class TomatoCapDef
---@field x number
---@field shift number
---@field normal number

--- 切面：在指定 x 处盖一个椭圆果肉圆片
---@param caps TomatoCapDef[]
---@return fun(geo: CustomGeometry)
local function CapsBuilder(caps)
    return function(geo)
        local segs = 28
        for _, cap in ipairs(caps) do
            local x = cap.x
            local rho = math.sqrt(math.max(0.001, 1.0 - x * x))
            local cx = x + cap.shift
            local n = Vector3(cap.normal, 0.0, 0.0)
            local function Point(theta)
                local z = rho * math.cos(theta)
                local y = OBLATE * rho * math.sin(theta)
                local u = 0.5 + math.cos(theta) * 0.5
                local v = 0.5 + math.sin(theta) * 0.5
                return Vector3(cx, y, z), Vector2(u, v)
            end
            for ia = 0, segs - 1 do
                local t0 = ia * math.pi * 2.0 / segs
                local t1 = (ia + 1) * math.pi * 2.0 / segs
                local p0, uv0 = Point(t0)
                local p1, uv1 = Point(t1)
                geo:DefineVertex(Vector3(cx, 0.0, 0.0))
                geo:DefineNormal(n)
                geo:DefineTexCoord(Vector2(0.5, 0.5))
                geo:DefineVertex(p0)
                geo:DefineNormal(n)
                geo:DefineTexCoord(uv0)
                geo:DefineVertex(p1)
                geo:DefineNormal(n)
                geo:DefineTexCoord(uv1)
            end
        end
    end
end

--- 整颗番茄：轻微五瓣起伏、顶部果蒂凹窝、底部略平
---@return Model
local function BuildWholeTomatoModel()
    local g = SphereGeometry(1, 32, 24)
    g:Deform(function(x, y, z)
        local theta = math.atan2(z, x)
        local rib = 1.0 + 0.032 * math.cos(theta * 5.0 + 0.4)
            + 0.010 * math.cos(theta * 2.0 - 0.9)
        local top = math.max(y, 0.0)
        local dimple = top > 0.55 and ((top - 0.55) / 0.45) or 0.0
        local bot = math.max(-y, 0.0)
        local flat = bot > 0.62 and ((bot - 0.62) / 0.38) or 0.0
        local shrink = 1.0 - 0.06 * dimple * dimple
        return x * rib * shrink,
            y * OBLATE - 0.085 * dimple * dimple + 0.020 * flat * flat,
            z * rib * shrink
    end)
    g:ComputeVertexNormals(true)
    return g:ToModel()
end

--- 五片星形绿蒂（单位坐标，挂在整颗番茄顶部）
---@param station Node
---@return Model
local function BuildCalyxLeafModel(station)
    return BuildCustomModel(station, "CalyxLeaves", function(geo)
        local leaves = 5
        local segs = 6
        for li = 0, leaves - 1 do
            local ang = li * math.pi * 2.0 / leaves + 0.35
            local dirX, dirZ = math.cos(ang), math.sin(ang)
            local sideX, sideZ = -math.sin(ang), math.cos(ang)
            local len = 0.62 + (li % 2) * 0.06
            ---@param t number
            ---@param s number
            ---@return Vector3
            local function LeafPoint(t, s)
                local width = 0.14 * (math.sin(math.min(t, 1.0) * math.pi) ^ 0.65) + 0.015
                local y = 0.035 - 0.075 * t * t - 0.012 * (1.0 - s * s)
                return Vector3(dirX * len * t + sideX * width * s,
                    y,
                    dirZ * len * t + sideZ * width * s)
            end
            local n = Vector3(0.0, 1.0, 0.0)
            for is = 0, segs - 1 do
                local t0 = is / segs
                local t1 = (is + 1) / segs
                local a = LeafPoint(t0, -1.0)
                local b = LeafPoint(t0, 1.0)
                local c = LeafPoint(t1, -1.0)
                local d = LeafPoint(t1, 1.0)
                geo:DefineVertex(a); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(0.0, t0))
                geo:DefineVertex(b); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(1.0, t0))
                geo:DefineVertex(c); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(0.0, t1))
                geo:DefineVertex(b); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(1.0, t0))
                geo:DefineVertex(d); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(1.0, t1))
                geo:DefineVertex(c); geo:DefineNormal(n); geo:DefineTexCoord(Vector2(0.0, t1))
            end
        end
    end)
end

---@param sound Sound|nil
---@param source SoundSource|nil
---@param rate number
---@param volume? number
local function PlayOneShot(sound, source, rate, volume)
    if sound == nil or source == nil then
        return
    end
    source:Play(sound, sound:GetFrequency() * (rate or 1.0), volume or 1.0)
end

---@param parent Node
local function EnsureAudio(parent)
    if cutSource_ ~= nil then
        return
    end
    cutSound_ = cache:GetResource("Sound", CUT_SOUND_PATH)
    stirSound_ = cache:GetResource("Sound", STIR_SOUND_PATH)
    if cutSound_ == nil or stirSound_ == nil then
        print("[清馨] 番茄炒鸡蛋音效加载失败")
    end
    local cutNode = parent:CreateChild("TomatoCutAudio")
    cutNode:AddTag("NoStaticMerge")
    cutSource_ = cutNode:CreateComponent("SoundSource")
    if cutSource_ ~= nil then cutSource_.soundType = SOUND_EFFECT end
    local stirNode = parent:CreateChild("TomatoStirAudio")
    stirNode:AddTag("NoStaticMerge")
    stirSource_ = stirNode:CreateComponent("SoundSource")
    if stirSource_ ~= nil then stirSource_.soundType = SOUND_EFFECT end
end

---@param piece TomatoPiece
---@param cooked boolean
local function SetPieceMaterials(piece, cooked)
    if piece.kind == "tomato" then
        local skin = piece.comps[1]
        local flesh = piece.comps[2]
        if skin ~= nil and tomatoSkinMat_ ~= nil then
            skin.material = tomatoSkinMat_
        end
        if flesh ~= nil then
            if cooked and tomatoCookedMat_ ~= nil then
                flesh.material = tomatoCookedMat_
            elseif tomatoFleshMat_ ~= nil then
                flesh.material = tomatoFleshMat_
            end
        end
    else
        local comp = piece.comps[1]
        if comp ~= nil then
            if cooked and eggCookedMat_ ~= nil then
                comp.material = eggCookedMat_
            elseif eggRawMat_ ~= nil then
                comp.material = eggRawMat_
            end
        end
    end
end

--- 炒锅里第 index 件食材的基准落点（黄金角均匀摊开）
---@param index integer
---@param count integer
---@param y number
---@param seed number
---@return Vector3
---@return number
---@return number
local function WokSpot(index, count, y, seed)
    local a = (index - 1) * 2.399963 + seed
    local r = 0.045 + math.sqrt((index - 0.5) / count) * 0.165
    return Vector3(WOK_X + math.cos(a) * r, y, WOK_Z + math.sin(a) * r), a, r
end

--- 把菜板和碗里的食材恢复成待机状态
---@param showWhole boolean 是否显示整颗番茄和碗里的蛋液
---@param hideBowl? boolean 菜板被卤猪脚占用时整只碗也收起来
local function ResetBoard(showWhole, hideBowl)
    sliceAnims_ = {}
    for _, entry in ipairs(tomatoes_) do
        entry.stage = 0
        entry.wholeNode:SetDeepEnabled(showWhole)
        local rem2 = entry.rem2Node
        rem2:SetDeepEnabled(false)
        rem2.position = entry.center
        rem2.rotation = Quaternion()
        rem2.scale = Vector3(entry.radius, entry.radius, entry.radius)
        for _, s in ipairs(entry.slices) do
            s.node:SetDeepEnabled(false)
            s.node.position = s.restPos
            s.node.rotation = s.restRot
            s.node.scale = Vector3(s.scale, s.scale, s.scale)
            SetPieceMaterials(s, false)
        end
    end
    for _, drop in ipairs(juiceDrops_) do
        drop.enabled = false
    end
    for _, e in ipairs(eggPieces_) do
        e.node:SetDeepEnabled(false)
        e.node.position = e.home
        e.node.rotation = Quaternion()
        e.node.scale = Vector3(e.scale, e.scale, e.scale)
        SetPieceMaterials(e, false)
    end
    local hide = hideBowl == true
    if bowlNode_ ~= nil then
        bowlNode_:SetDeepEnabled(not hide)
    end
    if bowlLiquidNode_ ~= nil then
        bowlLiquidNode_:SetDeepEnabled(showWhole and not hide)
    end
end

--- 隐藏并复位炒锅、锅内食材、油面、葱花和热气
local function ClearWok()
    load_ = nil
    loadSizzleDone_ = false
    wokPieces_ = {}
    tossCount_ = 0
    tossAnimT_ = 1.0
    cookedVisual_ = false
    if wokNode_ ~= nil then
        -- 炒锅本体默认常驻台面
        wokNode_:SetDeepEnabled(true)
        wokNode_.position = Vector3(WOK_X, WOK_NODE_Y, WOK_Z)
    end
    if wokOilNode_ ~= nil then
        wokOilNode_:SetDeepEnabled(false)
        wokOilNode_.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
    end
    if wokGarnishRoot_ ~= nil then
        wokGarnishRoot_:SetDeepEnabled(false)
    end
    if wokSteamRoot_ ~= nil then
        wokSteamRoot_:SetDeepEnabled(false)
    end
    for _, g in ipairs(wokGarnish_) do
        g.node.position = g.base
    end
end

--- 让一片番茄从原位置滑落、翻平到案板指定位置
---@param slice TomatoPiece
---@param fromPos Vector3
---@param delay number
local function StartSliceSettle(slice, fromPos, delay)
    sliceAnims_[#sliceAnims_ + 1] = {
        node = slice.node,
        fromPos = fromPos,
        toPos = slice.restPos,
        fromRot = Quaternion(),
        toRot = slice.restRot,
        t = 0.0,
        delay = delay,
        dur = SLICE_SETTLE_TIME,
        arc = 0.035,
    }
end

--- 切下一刀后更新这颗番茄的案板造型
---@param entry TomatoEntry
local function ApplyCutVisual(entry)
    entry.stage = entry.stage + 1
    local r = entry.radius
    local center = entry.center
    if entry.stage == 1 then
        -- 切下前三分之一：露出剩 2/3 的番茄切面，切下的那片滑落翻平
        entry.wholeNode:SetDeepEnabled(false)
        local rem = entry.rem2Node
        rem:SetDeepEnabled(true)
        rem.position = center
        rem.rotation = Quaternion()
        rem.scale = Vector3(r, r, r)

        local slice = entry.slices[1]
        if slice ~= nil then
            local node = slice.node
            node:SetDeepEnabled(true)
            local startPos = center + Vector3(slice.centerX * r, 0.0, 0.0)
            node.position = startPos
            node.rotation = Quaternion()
            node.scale = Vector3(r, r, r)
            SetPieceMaterials(slice, false)
            StartSliceSettle(slice, startPos, 0.0)
        end
    else
        -- 第二刀把剩下 2/3 分成中段、后段两片，依次滑落翻平
        entry.rem2Node:SetDeepEnabled(false)
        for k = 2, 3 do
            local slice = entry.slices[k]
            if slice ~= nil then
                local node = slice.node
                node:SetDeepEnabled(true)
                local startPos = center + Vector3(slice.centerX * r, 0.0, 0.0)
                node.position = startPos
                node.rotation = Quaternion()
                node.scale = Vector3(r, r, r)
                SetPieceMaterials(slice, false)
                StartSliceSettle(slice, startPos, k == 3 and 0.12 or 0.0)
            end
        end
    end
end

--- 推进番茄片滑落翻平的动画
---@param dt number
local function UpdateSliceAnims(dt)
    for i = #sliceAnims_, 1, -1 do
        local a = sliceAnims_[i]
        if a.delay > 0.0 then
            a.delay = a.delay - dt
        else
            a.t = a.t + dt
            local k = Clamp(a.t / a.dur, 0.0, 1.0)
            local e = Smooth(k)
            local p = a.fromPos:Lerp(a.toPos, e)
            p = Vector3(p.x, p.y + math.sin(k * math.pi) * a.arc, p.z)
            a.node.position = p
            a.node.rotation = a.fromRot:Slerp(a.toRot, e)
            if k >= 1.0 then
                a.node.position = a.toPos
                a.node.rotation = a.toRot
                table.remove(sliceAnims_, i)
            end
        end
    end
end

--- 切番茄动画（落刀瞬间才真正切开）
---@param dt number
local function UpdateCut(dt)
    if cut_ == nil then
        return
    end
    local c = cut_
    local knife = knifeNode_
    c.t = c.t + dt
    if not c.impact then
        local k = Clamp(c.t / CUT_DOWN_TIME, 0.0, 1.0)
        local e = k * k
        if knife ~= nil then
            knife.position = Vector3(c.x, Lerp(c.startY, c.endY, e), c.z)
        end
        if k >= 1.0 then
            c.impact = true
            c.t = 0.0
            PlayOneShot(cutSound_, cutSource_, 1.12 + math.random() * 0.10, 0.75)
            local entry = tomatoes_[c.tomatoIndex]
            if entry ~= nil then
                ApplyCutVisual(entry)
            end
            cuts_ = cuts_ + 1
            for i, drop in ipairs(juiceDrops_) do
                drop.enabled = cuts_ >= i
            end
        end
    elseif c.t >= CUT_HOLD_TIME then
        local k = Clamp((c.t - CUT_HOLD_TIME) / CUT_UP_TIME, 0.0, 1.0)
        if knife ~= nil then
            knife.position = Vector3(c.x, Lerp(c.endY, c.startY, Smooth(k)), c.z)
        end
        if k >= 1.0 then
            if knife ~= nil then
                knife:SetDeepEnabled(false)
            end
            cut_ = nil
            if cuts_ >= CUT_TOTAL then
                cutLinger_ = CUT_LINGER
            end
        end
    end
end

--- 完成后装盘（成品直接摆成前台同款菜面）
local function PlateDish()
    if mats_ == nil or stationNode_ == nil then
        return
    end
    local trayNode = Tray.BeginOnBoard(Vector3(STATION_X, BOARD_TRAY_Y, BOARD_Z), DISH_NAME, DISH_IMAGE, false)
    if trayNode == nil then
        print("[清馨] 番茄炒鸡蛋装盘失败：餐盘被占用")
        return
    end
    local dishNode = trayNode:CreateChild("TomatoEggDish")
    dishNode:AddTag("NoStaticMerge")
    dishNode:AddTag("NoCollision")
    Dishes.BuildMound(dishNode, DISH_IMAGE)
    ClearWok()
    ResetBoard(false)
    phase_ = PHASE_DONE
    print("[清馨] 番茄炒鸡蛋已装盘，点「离开」端走")
end

--- 切完番茄后，番茄片和蛋液一起飞进炒锅
local function StartWokLoad()
    phase_ = PHASE_LOAD
    loadSizzleDone_ = false
    if wokNode_ ~= nil then
        wokNode_:SetDeepEnabled(true)
        wokNode_.position = Vector3(WOK_X, WOK_NODE_Y, WOK_Z)
    end
    if wokOilNode_ ~= nil then
        wokOilNode_:SetDeepEnabled(true)
        wokOilNode_.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
    end
    if wokGarnishRoot_ ~= nil then
        wokGarnishRoot_:SetDeepEnabled(true)
    end
    if wokSteamRoot_ ~= nil then
        wokSteamRoot_:SetDeepEnabled(true)
    end
    if bowlLiquidNode_ ~= nil then
        bowlLiquidNode_:SetDeepEnabled(false)
    end

    local sliceCount = #slicePieces_
    local totalCount = sliceCount + #eggPieces_
    ---@type TomatoLoadItem[]
    local items = {}
    for i, slice in ipairs(slicePieces_) do
        local targetScale = slice.scale * 0.78
        local halfT = (slice.b - slice.a) * 0.5
        local baseY = WOK_OIL_Y + 0.014 + (i % 3) * 0.005 + halfT * targetScale
        local spot, ang, radius = WokSpot(i, totalCount, baseY, 0.4)
        slice.wokBase = spot
        slice.angle = ang
        slice.radius = radius
        slice.baseRot = Quaternion(math.random() * 360.0, Vector3.UP) * slice.flatRot
        items[#items + 1] = {
            piece = slice,
            from = slice.node.position,
            fromRot = slice.node.rotation,
            fromScale = slice.node.scale.x,
            to = spot,
            toRot = slice.baseRot,
            targetScale = targetScale,
            start = (i - 1) * LOAD_STEP,
            done = false,
            arcHeight = LOAD_ARC + (i % 3) * 0.025,
        }
    end
    local eggStart = sliceCount * LOAD_STEP + 0.10
    for j, e in ipairs(eggPieces_) do
        local idx = sliceCount + j
        local spot, ang, radius = WokSpot(idx, totalCount,
            WOK_OIL_Y + 0.012 + (j % 3) * 0.004, 0.9)
        e.wokBase = spot
        e.angle = ang
        e.radius = radius
        e.baseRot = Quaternion(math.random() * 360.0, Vector3.UP)
        e.node:SetDeepEnabled(true)
        e.node.position = e.home
        e.node.rotation = Quaternion()
        e.node.scale = Vector3(e.scale, e.scale, e.scale)
        SetPieceMaterials(e, false)
        items[#items + 1] = {
            piece = e,
            from = e.home,
            fromRot = Quaternion(),
            fromScale = e.scale,
            to = spot,
            toRot = e.baseRot,
            targetScale = e.scale,
            start = eggStart + (j - 1) * LOAD_STEP,
            done = false,
            arcHeight = LOAD_ARC + (j % 3) * 0.02,
        }
    end
    local lastStart = 0.0
    for _, item in ipairs(items) do
        if item.start > lastStart then
            lastStart = item.start
        end
    end
    load_ = { t = 0.0, items = items, duration = lastStart + LOAD_FLY }
    print("[清馨] 番茄炒鸡蛋：番茄切好了，和蛋液一起下锅")
end

--- 推进食材飞进炒锅的动画
---@param dt number
local function UpdateLoad(dt)
    if load_ == nil then
        return
    end
    load_.t = load_.t + dt
    local allDone = true
    for _, item in ipairs(load_.items) do
        local node = item.piece.node
        local u = (load_.t - item.start) / LOAD_FLY
        if u >= 0.0 and u <= 1.0 then
            local e = Smooth(u)
            local pos = item.from:Lerp(item.to, e)
            pos = Vector3(pos.x, pos.y + math.sin(u * math.pi) * item.arcHeight, pos.z)
            node.position = pos
            node.rotation = item.fromRot:Slerp(item.toRot, e)
            local s = Lerp(item.fromScale, item.targetScale, e)
            node.scale = Vector3(s, s, s)
            allDone = false
        elseif u > 1.0 and not item.done then
            item.done = true
            node.position = item.to
            node.rotation = item.toRot
            local s = item.targetScale
            node.scale = Vector3(s, s, s)
            SetPieceMaterials(item.piece, false)
            wokPieces_[#wokPieces_ + 1] = item.piece
            if not loadSizzleDone_ then
                loadSizzleDone_ = true
                PlayOneShot(stirSound_, stirSource_, 0.85)
            end
        elseif not item.done then
            allDone = false
        end
    end
    if allDone and load_.t >= load_.duration then
        load_ = nil
        phase_ = PHASE_TOSS
        print("[清馨] 番茄炒鸡蛋：已下锅，可以颠锅")
    end
end

--- 颠到一定次数后，食材由生转熟（颜色变化）
local function SetCookedVisuals()
    if cookedVisual_ then
        return
    end
    cookedVisual_ = true
    for _, p in ipairs(wokPieces_) do
        SetPieceMaterials(p, true)
    end
end

--- 推进颠锅动画、锅里热气和自动出锅装盘
---@param dt number
local function UpdateWok(dt)
    local inWokPhase = (phase_ == PHASE_LOAD or phase_ == PHASE_TOSS)
    if not inWokPhase then
        return
    end
    if tossAnimT_ < 1.0 then
        tossAnimT_ = math.min(1.0, tossAnimT_ + dt / TOSS_TIME)
        local u = tossAnimT_
        local s = math.sin(u * math.pi)
        local lift = s * 0.052
        local pushX = -s * 0.030
        if wokNode_ ~= nil then
            wokNode_.position = Vector3(WOK_X + pushX, WOK_NODE_Y + lift, WOK_Z)
        end
        if wokOilNode_ ~= nil then
            wokOilNode_.position = Vector3(WOK_X + pushX, WOK_OIL_Y + lift, WOK_Z)
        end
        for _, g in ipairs(wokGarnish_) do
            g.node.position = Vector3(g.base.x + pushX, g.base.y + lift, g.base.z)
        end
        local hop = s * 0.17
        for _, p in ipairs(wokPieces_) do
            local r = p.radius + s * 0.022
            local y = p.wokBase.y + lift + hop * (0.72 + 0.28 * math.sin(p.phase))
            p.node.position = Vector3(WOK_X + pushX + math.cos(p.angle) * r, y, WOK_Z + math.sin(p.angle) * r)
            p.node.rotation = Quaternion(u * 240.0 * p.spin, Vector3.UP) * p.baseRot
        end
        if tossAnimT_ >= 1.0 then
            if wokNode_ ~= nil then
                wokNode_.position = Vector3(WOK_X, WOK_NODE_Y, WOK_Z)
            end
            if wokOilNode_ ~= nil then
                wokOilNode_.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
            end
            for _, g in ipairs(wokGarnish_) do
                g.node.position = g.base
            end
            for _, p in ipairs(wokPieces_) do
                p.node.position = p.wokBase
                p.node.rotation = p.baseRot
            end
        end
    else
        if wokNode_ ~= nil then
            wokNode_.position = Vector3(WOK_X, WOK_NODE_Y, WOK_Z)
        end
        if wokOilNode_ ~= nil then
            wokOilNode_.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
        end
        for _, g in ipairs(wokGarnish_) do
            g.node.position = g.base
        end
        for _, p in ipairs(wokPieces_) do
            p.node.position = Vector3(p.wokBase.x,
                p.wokBase.y + math.sin(time_ * 2.4 + p.phase) * 0.002, p.wokBase.z)
        end
    end

    if wokSteamRoot_ ~= nil then
        for _, steam in ipairs(wokSteams_) do
            local p = (time_ * steam.speed + steam.phase) % 1.0
            steam.node.position = Vector3(steam.node.position.x, steam.baseY + p * 0.14, steam.node.position.z)
            local sc = 0.6 + p * 0.8
            steam.node.scale = Vector3(sc, sc * 0.7, sc)
        end
    end

    -- 颠够了、食材落回锅里后自动出锅装盘
    if phase_ == PHASE_TOSS and load_ == nil
        and tossCount_ >= TOSS_TOTAL and tossAnimT_ >= 1.0 then
        PlateDish()
    end
end

--- 取消/收尾：清掉没做完的半成品，回到待机状态
function TomatoEgg.Cancel()
    local keepDish = (phase_ == PHASE_DONE)
    ClearWok()
    cut_ = nil
    cutLinger_ = 0.0
    cuts_ = 0
    if knifeNode_ ~= nil then
        knifeNode_:SetDeepEnabled(false)
    end
    if keepDish then
        -- 装好的盘子还要端走：先藏起待机番茄，等盘子端起后 Update 再恢复
        ResetBoard(false, true)
        boardHiddenForTray_ = true
    else
        ResetBoard(false, true)
        boardHiddenForTray_ = false
    end
    phase_ = PHASE_IDLE
end

--- 开始做一份番茄炒鸡蛋
---@return boolean
function TomatoEgg.Start()
    if not TomatoEgg.CanStart() then
        return false
    end
    ClearWok()
    cut_ = nil
    cutLinger_ = 0.0
    cuts_ = 0
    if knifeNode_ ~= nil then
        knifeNode_:SetDeepEnabled(false)
    end
    ResetBoard(true)
    boardHiddenForTray_ = false
    phase_ = PHASE_CUT
    print("[清馨] 番茄炒鸡蛋：开始切番茄")
    return true
end

--- 是否正在做（含装盘未端走）
---@return boolean
function TomatoEgg.IsActive()
    return phase_ ~= PHASE_IDLE and phase_ ~= PHASE_DONE
end

--- 当前是否可以开始（没有端盘、案板上没有残留餐盘）
---@return boolean
function TomatoEgg.CanStart()
    if phase_ ~= PHASE_IDLE and phase_ ~= PHASE_DONE then
        return false
    end
    if Tray.IsBusy() or Tray.IsOnBoard() then
        return false
    end
    if BraisedPork.BoardOccupied() then
        return false
    end
    return true
end

--- 切下一刀番茄
---@return boolean
function TomatoEgg.Cut()
    if phase_ ~= PHASE_CUT or cut_ ~= nil or cuts_ >= CUT_TOTAL then
        return false
    end
    local knife = knifeNode_
    if knife == nil then
        return false
    end
    if cutLinger_ > 0.0 then
        return false
    end
    local tIndex = cuts_ // CUT_PER_TOMATO + 1
    local cutStage = (cuts_ % CUT_PER_TOMATO) + 1
    local entry = tomatoes_[tIndex]
    if entry == nil then
        return false
    end
    -- 两刀分别切在番茄前 1/3 与后 1/3 的界面
    local cutNorm = (cutStage == 1) and (-1.0 / 3.0) or (1.0 / 3.0)
    local cutX = entry.x + cutNorm * entry.radius
    local startY = BOARD_TOP_Y + 0.30
    local endY = BOARD_TOP_Y + 0.002
    knife:SetDeepEnabled(true)
    knife.position = Vector3(cutX, startY, entry.z)
    knife.rotation = Quaternion(90.0, Vector3.UP)
    cut_ = {
        t = 0.0,
        impact = false,
        tomatoIndex = tIndex,
        x = cutX,
        z = entry.z,
        startY = startY,
        endY = endY,
    }
    return true
end

--- 在炒锅里颠一次锅
---@return boolean
function TomatoEgg.Toss()
    if phase_ ~= PHASE_TOSS or load_ ~= nil or tossCount_ >= TOSS_TOTAL then
        return false
    end
    tossCount_ = tossCount_ + 1
    tossAnimT_ = 0.0
    PlayOneShot(stirSound_, stirSource_, 0.95 + math.random() * 0.1)
    if tossCount_ >= 3 then
        SetCookedVisuals()
    end
    if tossCount_ >= TOSS_TOTAL then
        print("[清馨] 番茄炒鸡蛋：颠锅出锅")
    end
    return true
end

--- 当前阶段与进度（主界面据此刷新左侧面板/按钮）
---@return string phase
---@return integer filled
---@return integer total
function TomatoEgg.GetProgress()
    if phase_ == PHASE_CUT then
        return phase_, cuts_, CUT_TOTAL
    elseif phase_ == PHASE_LOAD then
        return phase_, CUT_TOTAL, CUT_TOTAL
    elseif phase_ == PHASE_TOSS then
        return phase_, tossCount_, TOSS_TOTAL
    elseif phase_ == PHASE_DONE then
        return phase_, TOSS_TOTAL, TOSS_TOTAL
    end
    return PHASE_IDLE, 0, CUT_TOTAL
end

--- 切番茄动画是否正在进行
---@return boolean
function TomatoEgg.IsCutting()
    return cut_ ~= nil
end

--- 食材是否正在飞进炒锅
---@return boolean
function TomatoEgg.IsWokLoading()
    return phase_ == PHASE_LOAD or load_ ~= nil
end

--- 进锅/颠锅动画是否正在进行
---@return boolean
function TomatoEgg.IsTossBusy()
    return load_ ~= nil or tossAnimT_ < 1.0
end

--- 炒锅是否正在使用（下锅或颠锅阶段，灶眼要点火）
---@return boolean
function TomatoEgg.IsWokCooking()
    return phase_ == PHASE_LOAD or phase_ == PHASE_TOSS
end

--- 玩家离操作台有多远（平方距离）
---@param pos Vector3
---@return number
function TomatoEgg.SqrDistance(pos)
    local dx = pos.x - STATION_X
    local dz = pos.z - NEAR_CENTER_Z
    return dx * dx + dz * dz
end

--- 玩家是否站在番茄炒鸡蛋操作台旁
---@param pos Vector3
---@return boolean
function TomatoEgg.IsNear(pos)
    return TomatoEgg.SqrDistance(pos) <= NEAR_DIST * NEAR_DIST
end

--- 每帧推进操作台动画
---@param dt number
function TomatoEgg.Update(dt)
    time_ = time_ + dt
    if phase_ == PHASE_IDLE then
        -- 食材（整颗番茄 + 蛋液碗）默认收起来，选中这道菜 Start() 时才摆上菜板
        if not boardHiddenForTray_ then
            boardHiddenForTray_ = true
            ResetBoard(false, true)
        end
    end
    UpdateSliceAnims(dt)
    UpdateCut(dt)
    if phase_ == PHASE_CUT and cut_ == nil and cuts_ >= CUT_TOTAL and cutLinger_ > 0.0 then
        cutLinger_ = cutLinger_ - dt
        if cutLinger_ <= 0.0 then
            cutLinger_ = 0.0
            StartWokLoad()
        end
    end
    UpdateLoad(dt)
    UpdateWok(dt)
end

--- 在厨房里搭好番茄炒鸡蛋操作台
---@param root Node
---@param mats GameMaterials
function TomatoEgg.Build(root, mats)
    mats_ = mats
    tomatoes_ = {}
    slicePieces_ = {}
    eggPieces_ = {}
    wokPieces_ = {}
    wokGarnish_ = {}
    wokSteams_ = {}
    juiceDrops_ = {}
    sliceAnims_ = {}
    sliceSkinModels_ = {}
    sliceFleshModels_ = {}
    cut_ = nil
    load_ = nil
    cuts_ = 0
    tossCount_ = 0
    tossAnimT_ = 1.0
    cookedVisual_ = false
    cutLinger_ = 0.0
    time_ = 0.0
    boardHiddenForTray_ = false

    local station = root:CreateChild("TomatoEggStation")
    station:AddTag("NoStaticMerge")
    stationNode_ = station

    -- 菜板复用 Kitchen 里已有的最左侧那块共用菜板，这里不再另建

    -- 材质
    tomatoSkinMat_ = TexturedMaterial(TEX_TOMATO_SKIN, 0.28)
    if tomatoSkinMat_ ~= nil then
        tomatoSkinMat_:SetShaderParameter("MatSpecColor", Variant(Color(0.55, 0.48, 0.42, 1.0)))
        tomatoSkinMat_.cullMode = CULL_NONE
    end
    local fleshTex = BakeTomatoFleshTexture()
    tomatoFleshMat_ = Material:new()
    tomatoFleshMat_:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    tomatoFleshMat_:SetTexture(TU_DIFFUSE, fleshTex)
    tomatoFleshMat_:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    tomatoFleshMat_:SetShaderParameter("MatSpecColor", Variant(Color(0.58, 0.44, 0.32, 1.0)))
    tomatoFleshMat_:SetShaderParameter("Metallic", Variant(0.0))
    tomatoFleshMat_:SetShaderParameter("Roughness", Variant(0.36))
    tomatoFleshMat_.cullMode = CULL_NONE

    tomatoCookedMat_ = Material:new()
    tomatoCookedMat_:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    tomatoCookedMat_:SetTexture(TU_DIFFUSE, fleshTex)
    tomatoCookedMat_:SetShaderParameter("MatDiffColor", Variant(Color(0.84, 0.72, 0.62, 1.0)))
    tomatoCookedMat_:SetShaderParameter("MatSpecColor", Variant(Color(0.70, 0.55, 0.42, 1.0)))
    tomatoCookedMat_:SetShaderParameter("Metallic", Variant(0.0))
    tomatoCookedMat_:SetShaderParameter("Roughness", Variant(0.28))
    tomatoCookedMat_.cullMode = CULL_NONE

    eggRawMat_ = Solid(Color(0.98, 0.76, 0.14), 0.0, 0.28, Color(0.75, 0.68, 0.45, 1.0))
    eggCookedMat_ = Solid(Color(0.96, 0.62, 0.06), 0.0, 0.52, Color(0.55, 0.42, 0.22, 1.0))
    eggLiquidMat_ = Solid(Color(0.98, 0.74, 0.10), 0.0, 0.12, Color(0.90, 0.85, 0.60, 1.0))
    calyxMat_ = Solid(Color(0.16, 0.35, 0.12), 0.0, 0.72, Color(0.25, 0.30, 0.20, 1.0))
    calyxMat_.cullMode = CULL_NONE
    local bowlRimMat = Solid(Color(0.16, 0.28, 0.45), 0.0, 0.32, Color(0.55, 0.62, 0.75, 1.0))

    -- 整颗番茄 / 切面 / 各段切片模型（单位尺寸，节点统一按半径缩放）
    wholeTomatoModel_ = BuildWholeTomatoModel()
    calyxLeafModel_ = BuildCalyxLeafModel(station)
    stemModel_ = ConeGeometry(0.070, 0.20, 8):ToModel()
    rem2SkinModel_ = BuildCustomModel(station, "Rem2Skin", ShellBuilder(-1.0 / 3.0, 1.0, 0.0))
    rem2FleshModel_ = BuildCustomModel(station, "Rem2Flesh", CapsBuilder({
        { x = -1.0 / 3.0, shift = 0.0, normal = -1 },
    }))
    for k, def in ipairs(SLICE_DEFS) do
        local shift = -def.centerX
        sliceSkinModels_[k] = BuildCustomModel(station, "SliceSkin" .. k,
            ShellBuilder(def.x0, def.x1, shift))
        ---@type TomatoCapDef[]
        local caps = {}
        if def.cap0 ~= 0 then
            caps[#caps + 1] = { x = def.x0, shift = shift, normal = def.cap0 }
        end
        if def.cap1 ~= 0 then
            caps[#caps + 1] = { x = def.x1, shift = shift, normal = def.cap1 }
        end
        sliceFleshModels_[k] = BuildCustomModel(station, "SliceFlesh" .. k, CapsBuilder(caps))
    end

    -- 案板上的番茄、余块和切好的片
    for i, spot in ipairs(TOMATO_SPOTS) do
        local r = spot.r
        local center = Vector3(spot.x, BOARD_TOP_Y + r * OBLATE, spot.z)
        local entry = {
            x = spot.x,
            z = spot.z,
            radius = r,
            center = center,
            stage = 0,
            slices = {},
        }

        local whole = station:CreateChild("TomatoWhole" .. i)
        whole:AddTag("NoStaticMerge")
        whole.position = center
        whole.scale = Vector3(r, r, r)
        local body = whole:CreateChild("Body")
        AddModel(body, wholeTomatoModel_, tomatoSkinMat_, true)
        local calyx = whole:CreateChild("Calyx")
        calyx.position = Vector3(0.0, 0.80, 0.0)
        calyx.rotation = Quaternion(35.0 * i + 10.0, Vector3.UP)
        AddModel(calyx, calyxLeafModel_, calyxMat_, true)
        local stem = calyx:CreateChild("Stem")
        stem.position = Vector3(0.0, 0.10, 0.0)
        AddModel(stem, stemModel_, calyxMat_, true)
        entry.wholeNode = whole

        local rem2 = station:CreateChild("TomatoRem2" .. i)
        rem2:AddTag("NoStaticMerge")
        rem2.position = center
        rem2.scale = Vector3(r, r, r)
        local remSkin = rem2:CreateChild("Skin")
        AddModel(remSkin, rem2SkinModel_, tomatoSkinMat_, true)
        local remFlesh = rem2:CreateChild("Flesh")
        AddModel(remFlesh, rem2FleshModel_, tomatoFleshMat_, true)
        rem2:SetDeepEnabled(false)
        entry.rem2Node = rem2

        for k, def in ipairs(SLICE_DEFS) do
            local node = station:CreateChild("TomatoSlice" .. i .. "_" .. k)
            node:AddTag("NoStaticMerge")
            node.scale = Vector3(r, r, r)
            local startPos = center + Vector3(def.centerX * r, 0.0, 0.0)
            node.position = startPos
            local skinModel = sliceSkinModels_[k]
            local fleshModel = sliceFleshModels_[k]
            if skinModel == nil then skinModel = wholeTomatoModel_ or Model:new() end
            if fleshModel == nil then fleshModel = rem2FleshModel_ or Model:new() end
            local skinComp = AddModel(node:CreateChild("Skin"), skinModel, tomatoSkinMat_, true)
            local fleshComp = AddModel(node:CreateChild("Flesh"), fleshModel, tomatoFleshMat_, true)
            node:SetDeepEnabled(false)

            local thickness = (def.x1 - def.x0) * r
            local restX = SLICE_REST_X[k] or 0.0
            local restYaw = SLICE_YAWS[k] or 0.0
            local restPos = Vector3(STATION_X + restX,
                BOARD_TOP_Y + thickness * 0.5 + 0.001, spot.z)
            local flatRot = (def.flatSign > 0) and FLAT_POS or FLAT_NEG
            local restRot = Quaternion(restYaw, Vector3.UP) * flatRot
            local piece = {
                node = node,
                comps = { skinComp, fleshComp },
                kind = "tomato",
                home = startPos,
                scale = r,
                a = def.x0,
                b = def.x1,
                centerX = def.centerX,
                flatRot = flatRot,
                restPos = restPos,
                restRot = restRot,
                wokBase = Vector3(WOK_X, WOK_OIL_Y, WOK_Z),
                angle = 0.0,
                radius = 0.0,
                phase = math.random() * math.pi * 2.0,
                spin = 0.8 + math.random() * 0.6,
                baseRot = restRot,
            }
            entry.slices[k] = piece
            slicePieces_[#slicePieces_ + 1] = piece
        end
        tomatoes_[i] = entry
    end

    -- 切番茄时案板上溅出的番茄汁点
    local dropModel = SphereGeometry(0.016, 8, 6):Scale(1.0, 0.10, 0.8):ToModel()
    ---@type { x: number, z: number }[]
    local dropSpots = {
        { x = -0.17, z = -0.12 }, { x = -0.16, z = 0.02 },
        { x = -0.15, z = 0.16 }, { x = -0.04, z = -0.07 }, { x = -0.03, z = 0.09 },
    }
    for i, sp in ipairs(dropSpots) do
        local node = U.Model(station, "TomatoJuice" .. i, dropModel, mats.foodRed,
            Vector3(STATION_X + sp.x, BOARD_TOP_Y + 0.004, BOARD_Z + sp.z))
        node:AddTag("NoStaticMerge")
        node.enabled = false
        juiceDrops_[i] = node
    end

    -- 蛋液碗：瓷碗 + 蓝边 + 碗里的蛋液
    local bowl = station:CreateChild("EggBowl")
    bowl:AddTag("NoStaticMerge")
    bowl.position = Vector3(EGG_BOWL_X, BOARD_TOP_Y, EGG_BOWL_Z)
    bowlNode_ = bowl
    local wall = bowl:CreateChild("BowlWall")
    wall.position = Vector3(0.0, 0.035, 0.0)
    AddModel(wall, CylinderGeometry(0.085, 0.060, 0.070, 22, 1, true):ToModel(), mats.porcelain, true)
    local bottom = bowl:CreateChild("BowlBottom")
    bottom.position = Vector3(0.0, 0.006, 0.0)
    AddModel(bottom, CylinderGeometry(0.060, 0.060, 0.012, 22):ToModel(), mats.porcelain, true)
    local rim = bowl:CreateChild("BowlRim")
    rim.position = Vector3(0.0, 0.070, 0.0)
    rim.rotation = Quaternion(90.0, Vector3.RIGHT)
    AddModel(rim, TorusGeometry(0.086, 0.007, 8, 26):ToModel(), bowlRimMat, true)
    local liquid = bowl:CreateChild("EggLiquid")
    liquid.position = Vector3(0.0, 0.060, 0.0)
    AddModel(liquid, CylinderGeometry(0.075, 0.070, 0.008, 22):ToModel(), eggLiquidMat_, false)
    bowlLiquidNode_ = liquid

    -- 蛋液下锅后变成的蛋块（预建，下锅动画开始时再出现）
    ---@type Model[]
    local eggModels = {
        SphereGeometry(0.042, 10, 8):Scale(1.05, 0.55, 0.95):ToModel(),
        SphereGeometry(0.036, 10, 8):Scale(1.20, 0.50, 0.90):ToModel(),
        SphereGeometry(0.046, 10, 8):Scale(0.95, 0.52, 1.10):ToModel(),
    }
    local eggFallback = SphereGeometry(0.042, 10, 8):Scale(1.05, 0.55, 0.95):ToModel()
    for j = 1, EGG_PIECE_COUNT do
        local node = station:CreateChild("EggPiece" .. j)
        node:AddTag("NoStaticMerge")
        local a = (j * 2.399963) % (math.pi * 2.0)
        local rr = 0.015 + (j % 4) * 0.012
        local from = Vector3(EGG_BOWL_X + math.cos(a) * rr,
            BOARD_TOP_Y + 0.064, EGG_BOWL_Z + math.sin(a) * rr)
        local baseScale = 0.90 + (j % 3) * 0.10
        node.position = from
        node.scale = Vector3(baseScale, baseScale, baseScale)
        local eggModel = eggFallback
        local candidate = eggModels[(j - 1) % #eggModels + 1]
        if candidate ~= nil then
            eggModel = candidate
        end
        local comp = AddModel(node, eggModel, eggRawMat_, true)
        node:SetDeepEnabled(false)
        eggPieces_[j] = {
            node = node,
            comps = { comp },
            kind = "egg",
            home = from,
            scale = baseScale,
            a = 0.0,
            b = 0.0,
            centerX = 0.0,
            flatRot = Quaternion(),
            restPos = from,
            restRot = Quaternion(),
            wokBase = Vector3(WOK_X, WOK_OIL_Y, WOK_Z),
            angle = 0.0,
            radius = 0.0,
            phase = math.random() * math.pi * 2.0,
            spin = 0.7 + math.random() * 0.6,
            baseRot = Quaternion(),
        }
    end

    -- 旁边的炒锅（与牛肉丸炒锅同款，自建以便颠锅时整体起伏）
    local wok = BeefBalls.BuildWok(station, WOK_X, WOK_NODE_Y, WOK_Z, mats)
    wok:AddTag("NoStaticMerge")
    -- 炒锅默认就摆在灶台上
    wok:SetDeepEnabled(true)
    wokNode_ = wok

    local stirOilMat = Solid(Color(0.36, 0.14, 0.035), 0.0, 0.14, Color(0.95, 0.80, 0.55, 1.0))
    local oilNode = station:CreateChild("TomatoWokOil")
    oilNode:AddTag("NoStaticMerge")
    oilNode.position = Vector3(WOK_X, WOK_OIL_Y, WOK_Z)
    AddModel(oilNode, CylinderGeometry(0.270, 0.270, 0.010, 28):ToModel(), stirOilMat, false)
    oilNode:SetDeepEnabled(false)
    wokOilNode_ = oilNode

    -- 锅面上的葱花，颠锅时跟着锅一起起伏
    local garnishRoot = station:CreateChild("TomatoWokGarnish")
    garnishRoot:AddTag("NoStaticMerge")
    garnishRoot:SetDeepEnabled(false)
    wokGarnishRoot_ = garnishRoot
    local scallionModel = ChamferBoxGeometry(0.018, 0.005, 0.010, 0.002):ToModel()
    for i = 1, 10 do
        local a = math.random() * math.pi * 2.0
        local r = 0.04 + math.sqrt(math.random()) * 0.20
        local base = Vector3(WOK_X + math.cos(a) * r, WOK_OIL_Y + 0.008, WOK_Z + math.sin(a) * r)
        local node = garnishRoot:CreateChild("TomatoScallion" .. i)
        node:AddTag("NoStaticMerge")
        node.position = base
        node.rotation = Quaternion(math.random() * 360.0, Vector3.UP)
        AddModel(node, scallionModel, mats.foodGreen, false)
        wokGarnish_[i] = { node = node, base = base, angle = a, radius = r }
    end

    -- 锅里热气
    local steamRoot = station:CreateChild("TomatoWokSteamRoot")
    steamRoot:AddTag("NoStaticMerge")
    steamRoot:SetDeepEnabled(false)
    wokSteamRoot_ = steamRoot
    for i = 1, 3 do
        local a = (i - 1) * math.pi * 2.0 / 3.0
        local node = steamRoot:CreateChild("TomatoWokSteam" .. i)
        node:AddTag("NoStaticMerge")
        node.position = Vector3(WOK_X + math.cos(a) * 0.08, WOK_RIM_Y + 0.04, WOK_Z + math.sin(a) * 0.08)
        local comp = node:CreateComponent("StaticModel")
        comp.model = SphereGeometry(0.05, 10, 8):ToModel()
        comp.material = mats.steam
        comp.castShadows = false
        wokSteams_[i] = {
            node = node,
            baseY = WOK_RIM_Y + 0.03,
            phase = (i - 1) * 0.30,
            speed = 0.30 + i * 0.04,
        }
    end

    -- 菜刀：刀刃下沿在节点原点，切番茄时垂直落在切口上
    local knife = station:CreateChild("TomatoKnife")
    knife:AddTag("NoStaticMerge")
    knife.position = Vector3(STATION_X, BOARD_TOP_Y + 0.30, BOARD_Z)
    knife.rotation = Quaternion(90.0, Vector3.UP)
    local blade = knife:CreateChild("KnifeBlade")
    blade.position = Vector3(0.0, 0.075, 0.0)
    AddModel(blade, ChamferBoxGeometry(0.20, 0.15, 0.006, 0.001):ToModel(), mats.steel, true)
    local spine = knife:CreateChild("KnifeSpine")
    spine.position = Vector3(0.0, 0.152, 0.0)
    AddModel(spine, ChamferBoxGeometry(0.21, 0.02, 0.010, 0.002):ToModel(), mats.steelDark, true)
    local handle = knife:CreateChild("KnifeHandle")
    handle.position = Vector3(-0.155, 0.14, 0.0)
    handle.rotation = Quaternion(90.0, Vector3.FORWARD)
    AddModel(handle, CylinderGeometry(0.013, 0.016, 0.14, 12):ToModel(), mats.woodDark, true)
    knife:SetDeepEnabled(false)
    knifeNode_ = knife

    EnsureAudio(station)
    ClearWok()
    ResetBoard(false, true)
    boardHiddenForTray_ = true
    phase_ = PHASE_IDLE
end

return TomatoEgg
