-- Game/Fireworks.lua
-- 路平台 3D 实体烟花发射装置矩阵 + 5 大多样电影级 CascadeParticle 烟花表演系统：
--   3D 实体烟花模型（全部稳稳摆放在对面人行道平台 z≈17.2 与东西支路宽敞路边平台 x=±12.4 上，零穿模不挡路）：
--     1) 「36 发锦绣豪华烟花礼箱」×2（红金木箱 + 3×3 九管炮筒 + 炮膛与引信）
--     2) 「宝塔圆锥黄金冷烟花喷泉筒」×2（红金旋纹宝塔锥 + 黄铜喷火嘴，定时直冲 3.5m 金银瀑布！）
--     3) 「大口径双筒加农礼花炮」×1（街对面正中 C 位，一高一矮红金螺旋条纹高筒）
--     4) 「V 字扇形 5 管齐射礼花排炮架」×2（摆在大楼左右支路平台，向 4F 大楼左右高空发射对称巨型礼花！）
--   5 种截然不同的高颜值烟花品种：
--     · peony         双层牡丹锦冠（外层主色大花球 + 内层撞色花芯 + 闪烁余烬）
--     · willow        垂柳金瀑雨（Velocity 长拖尾拉丝金柳缓慢垂落 + 碎钻银闪）
--     · ring          星环土星光圈（斜挂夜空的璀璨圆环 + 撞色脉冲核爆）
--     · chrysanthemum 千丝菊花连环爆（260 条高速放射针状光轨 + 延时外圈 Crackle 二爆）
--     · fountain      地面黄金喷泉冷烟花（从宝塔筒口喷涌 3.5m 高金银抛物线火花瀑布！）
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local Fireworks = {}

---@class FireworkPad
---@field id string
---@field kind string "cake" | "fountain" | "twin" | "rack"
---@field x number
---@field y number
---@field z number
---@field muzzleY number

---@class FireworkPalette
---@field outer Color
---@field core Color

---@class FireworkCue
---@field delay number
---@field shots { padId: string, effect: string, palette: integer, tiltX?: number, tiltZ?: number }[]

---@class FireworkShow
---@field scene Scene
---@field rootNode Node
---@field systems table<string, CascadeParticleSystem>
---@field padsById table<string, FireworkPad>
---@field timer number
---@field next number
---@field cueIdx integer
---@field flashNode Node
---@field flashLight Light
---@field flashTimer number
---@field pending { x: number, y: number, z: number, tint: Color, t: number, delay: number }[]

---@type FireworkShow|nil
local show_ = nil
local enabled_ = false

-- 8 套高级节日撞色组合（外层主色 outer × 花芯/碎星撞色 core）
---@type FireworkPalette[]
local PALETTES = {
    { outer = Color(1.00, 0.24, 0.28, 1.0), core = Color(1.00, 0.88, 0.42, 1.0) }, -- 1 宝石红 × 璀璨金
    { outer = Color(1.00, 0.46, 0.78, 1.0), core = Color(0.92, 0.97, 1.00, 1.0) }, -- 2 樱花粉 × 冰晶白
    { outer = Color(0.28, 0.84, 1.00, 1.0), core = Color(1.00, 0.84, 0.40, 1.0) }, -- 3 电光青 × 香槟金
    { outer = Color(1.00, 0.76, 0.26, 1.0), core = Color(1.00, 0.96, 0.82, 1.0) }, -- 4 鎏金琥珀 × 炽雪白
    { outer = Color(0.76, 0.42, 1.00, 1.0), core = Color(1.00, 0.56, 0.82, 1.0) }, -- 5 紫罗兰 × 玫瑰粉
    { outer = Color(0.26, 0.96, 0.56, 1.0), core = Color(1.00, 0.86, 0.36, 1.0) }, -- 6 极光翠绿 × 暖日金
    { outer = Color(1.00, 0.22, 0.22, 1.0), core = Color(0.32, 0.96, 0.54, 1.0) }, -- 7 圣诞绯红 × 松林绿
    { outer = Color(1.00, 0.52, 0.20, 1.0), core = Color(0.68, 0.92, 1.00, 1.0) }, -- 8 珊瑚暖橙 × 冰蓝白
}

-- 各品种升空耗时（与 .effect 内 emitterDelay 严格一致，用于对齐绽放闪光灯）
---@type table<string, { rise: number, burstH: number }>
local EFFECT_META = {
    peony         = { rise = 1.15, burstH = 14.5 },
    willow        = { rise = 1.25, burstH = 16.2 },
    ring          = { rise = 1.10, burstH = 13.8 },
    chrysanthemum = { rise = 1.20, burstH = 15.4 },
    fountain      = { rise = 0.05, burstH =  2.4 },
}

-- 7 座实体 3D 烟花发射装置摆放位置（全数稳稳落在真实路平台石板/路肩上，绝不悬空不挡道！）
---@type FireworkPad[]
local PADS = {
    { id = "cake_w",   kind = "cake",     x =  -8.40, y = 0.05, z = 17.22, muzzleY = 0.62 }, -- 对面人行道西：36发豪华礼花箱
    { id = "fount_w",  kind = "fountain", x =  -4.40, y = 0.05, z = 17.18, muzzleY = 0.66 }, -- 对面人行道西南：黄金宝塔喷泉筒
    { id = "twin_c",   kind = "twin",     x =   0.00, y = 0.05, z = 17.32, muzzleY = 0.84 }, -- 对面人行道正中：双筒加农礼花炮
    { id = "fount_e",  kind = "fountain", x =   4.40, y = 0.05, z = 17.18, muzzleY = 0.66 }, -- 对面人行道东南：黄金宝塔喷泉筒
    { id = "cake_e",   kind = "cake",     x =   8.40, y = 0.05, z = 17.22, muzzleY = 0.62 }, -- 对面人行道东：36发豪华礼花箱
    { id = "rack_w",   kind = "rack",     x = -12.40, y = 0.00, z = -3.60, muzzleY = 0.78 }, -- 西侧支路平台：5管扇形礼花排炮架
    { id = "rack_e",   kind = "rack",     x =  12.40, y = 0.00, z = -3.60, muzzleY = 0.78 }, -- 东侧支路平台：5管扇形礼花排炮架
}

-- 8 幕交响乐式多彩烟花编排队列（轮番呈现双层牡丹、垂柳金雨、倾斜土星环、千丝菊花、黄金喷泉与双侧齐射！）
---@type FireworkCue[]
local CUES = {
    {
        delay = 1.65,
        shots = {
            { padId = "rack_e",  effect = "peony",         palette = 1 },
            { padId = "fount_w", effect = "fountain",      palette = 4 },
            { padId = "fount_e", effect = "fountain",      palette = 4 },
        },
    },
    {
        delay = 1.70,
        shots = {
            { padId = "rack_w",  effect = "willow",        palette = 4 },
            { padId = "cake_e",  effect = "ring",          palette = 3, tiltX = 28, tiltZ = -18 },
        },
    },
    {
        delay = 1.65,
        shots = {
            { padId = "twin_c",  effect = "chrysanthemum", palette = 2 },
        },
    },
    {
        delay = 1.85,
        shots = {
            { padId = "rack_w",  effect = "peony",         palette = 6 },
            { padId = "rack_e",  effect = "peony",         palette = 7 },
        },
    },
    {
        delay = 1.65,
        shots = {
            { padId = "cake_w",  effect = "ring",          palette = 5, tiltX = 32, tiltZ = 20 },
            { padId = "fount_w", effect = "fountain",      palette = 2 },
            { padId = "fount_e", effect = "fountain",      palette = 3 },
        },
    },
    {
        delay = 1.70,
        shots = {
            { padId = "rack_e",  effect = "chrysanthemum", palette = 8 },
            { padId = "cake_w",  effect = "willow",        palette = 4 },
        },
    },
    {
        delay = 1.65,
        shots = {
            { padId = "twin_c",  effect = "ring",          palette = 1, tiltX = 26, tiltZ = 14 },
        },
    },
    -- 第 8 幕高潮齐射：大楼左右双排炮垂柳金瀑 + 街对面牡丹 + 双宝塔黄金喷泉同时怒放！
    {
        delay = 2.35,
        shots = {
            { padId = "rack_w",  effect = "willow",        palette = 4, tiltZ =  8 },
            { padId = "rack_e",  effect = "willow",        palette = 2, tiltZ = -8 },
            { padId = "cake_e",  effect = "peony",         palette = 3 },
            { padId = "fount_w", effect = "fountain",      palette = 4 },
            { padId = "fount_e", effect = "fountain",      palette = 4 },
        },
    },
}

---@param diff Color
---@param rough number
---@param metal? number
---@param em? Color
---@return Material
local function MakeMat(diff, rough, metal, em)
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    m:SetShaderParameter("MatDiffColor", Variant(diff))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.35, 0.35, 0.35, 1.0)))
    m:SetShaderParameter("Roughness", Variant(rough))
    m:SetShaderParameter("Metallic", Variant(metal or 0.0))
    if em ~= nil then
        m:SetShaderParameter("MatEmissiveColor", Variant(em))
    end
    return m
end

---@param b PropBuilder
---@param mat string
---@param geo ProceduralGeometry
---@param shadow? boolean
local function Geo(b, mat, geo, shadow)
    b:Add(mat, geo, { castShadows = shadow ~= false })
end

--- 模型 1：36 发锦绣豪华烟花礼箱（复古红底烫金包边 + 3×3 九管齐露红金炮筒 + 引信火星）
---@param b PropBuilder
---@param pad FireworkPad
local function BuildCakeBox(b, pad)
    b:Push(Vector3(pad.x, pad.y, pad.z))
    -- 稳重暗木底座板
    Geo(b, "woodRack", ChamferBoxGeometry(0.76, 0.06, 0.76, 0.010):Translate(0, 0.03, 0))
    -- 主绯红礼花箱体
    Geo(b, "fwRed", ChamferBoxGeometry(0.66, 0.44, 0.66, 0.014):Translate(0, 0.28, 0))
    -- 四周烫金上下镶边与腰带装饰
    Geo(b, "fwGold", BoxGeometry(0.69, 0.05, 0.69):Translate(0, 0.47, 0), false)
    Geo(b, "fwGold", BoxGeometry(0.69, 0.045, 0.69):Translate(0, 0.11, 0), false)
    Geo(b, "fwGold", BoxGeometry(0.68, 0.035, 0.68):Translate(0, 0.29, 0), false)
    -- 四面中央吉祥金菱徽章
    for _, ang in ipairs({ 0, 90, 180, 270 }) do
        b:Push(Vector3(0, 0.29, 0), Quaternion(ang, Vector3.UP))
        Geo(b, "fwGold", BoxGeometry(0.18, 0.18, 0.025)
            :ApplyQuaternion(Quaternion(45, Vector3.FORWARD))
            :Translate(0, 0, 0.335), false)
        Geo(b, "fwCrimson", BoxGeometry(0.11, 0.11, 0.030)
            :ApplyQuaternion(Quaternion(45, Vector3.FORWARD))
            :Translate(0, 0, 0.338), false)
        b:Pop()
    end
    -- 顶部 3×3 整齐排列的 9 根礼花发射管 + 深黑炮膛口 + 中心引信火星
    for ix = -1, 1 do
        for iz = -1, 1 do
            local tx, tz = ix * 0.18, iz * 0.18
            local tubeMat = ((ix + iz) % 2 == 0) and "fwRed" or "fwBlue"
            Geo(b, tubeMat, CylinderGeometry(0.072, 0.072, 0.16, 14):Translate(tx, 0.54, tz))
            Geo(b, "fwGold", TorusGeometry(0.072, 0.010, 6, 14)
                :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(tx, 0.618, tz), false)
            Geo(b, "boreDark", CylinderGeometry(0.056, 0.056, 0.02, 12):Translate(tx, 0.616, tz), false)
        end
    end
    -- 引信与微微亮红待发火星
    Geo(b, "fuseGlow", SphereGeometry(0.028, 8, 6):Translate(0.0, 0.64, 0.0), false)
    b:Pop()
end

--- 模型 2：宝塔圆锥黄金冷烟花喷泉筒（八角底座 + 红金旋纹锥体 + 顶口黄铜喷火嘴）
---@param b PropBuilder
---@param pad FireworkPad
local function BuildFountainCone(b, pad)
    b:Push(Vector3(pad.x, pad.y, pad.z))
    Geo(b, "woodRack", CylinderGeometry(0.28, 0.31, 0.06, 8):Translate(0, 0.03, 0))
    Geo(b, "fwGold",   CylinderGeometry(0.26, 0.28, 0.04, 16):Translate(0, 0.075, 0))
    -- 宝塔红金主体圆锥
    Geo(b, "fwRed", ConeGeometry(0.23, 0.54, 18):Translate(0, 0.36, 0))
    -- 三道渐收金色节日腰环
    Geo(b, "fwGold", TorusGeometry(0.205, 0.016, 8, 20)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.16, 0), false)
    Geo(b, "fwGold", TorusGeometry(0.145, 0.015, 8, 20)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.31, 0), false)
    Geo(b, "fwGold", TorusGeometry(0.085, 0.014, 8, 20)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.46, 0), false)
    -- 顶口黄铜喷火嘴 + 微亮余烬
    Geo(b, "fwGold", CylinderGeometry(0.056, 0.068, 0.08, 14):Translate(0, 0.61, 0))
    Geo(b, "boreDark", CylinderGeometry(0.040, 0.040, 0.02, 12):Translate(0, 0.648, 0), false)
    Geo(b, "fuseGlow", SphereGeometry(0.026, 8, 6):Translate(0, 0.66, 0), false)
    b:Pop()
end

--- 模型 3：大口径双筒加农礼花炮（一高一矮红金螺旋高筒 + 厚实八角座 + 金色卷边炮口）
---@param b PropBuilder
---@param pad FireworkPad
local function BuildTwinMortar(b, pad)
    b:Push(Vector3(pad.x, pad.y, pad.z))
    Geo(b, "woodRack", ChamferBoxGeometry(0.76, 0.08, 0.48, 0.012):Translate(0, 0.04, 0))
    local tubes = {
        { x = -0.17, h = 0.78, r = 0.115, mat = "fwRed" },
        { x =  0.17, h = 0.62, r = 0.105, mat = "fwBlue" },
    }
    for _, t in ipairs(tubes) do
        Geo(b, t.mat, CylinderGeometry(t.r, t.r * 1.06, t.h, 18):Translate(t.x, 0.08 + t.h * 0.5, 0))
        -- 上中下三道金属金箍
        for _, fy in ipairs({ 0.16, 0.08 + t.h * 0.52, 0.08 + t.h - 0.02 }) do
            Geo(b, "fwGold", TorusGeometry(t.r + 0.006, 0.015, 8, 18)
                :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(t.x, fy, 0), false)
        end
        Geo(b, "boreDark", CylinderGeometry(t.r * 0.78, t.r * 0.78, 0.03, 14)
            :Translate(t.x, 0.08 + t.h - 0.005, 0), false)
        Geo(b, "fuseGlow", SphereGeometry(0.026, 8, 6):Translate(t.x, 0.08 + t.h + 0.015, 0), false)
    end
    b:Pop()
end

--- 模型 4：V 字扇形 5 管齐射礼花排炮架（木质工字架 + 5 根斜插红蓝金大口径炮筒）
---@param b PropBuilder
---@param pad FireworkPad
local function BuildFanRack(b, pad)
    local yaw = (pad.x < 0) and 90.0 or -90.0 -- 沿支路顺向优雅摆放
    b:Push(Vector3(pad.x, pad.y, pad.z), Quaternion(yaw, Vector3.UP))
    -- 稳固木质工字炮架底座与前后夹梁
    Geo(b, "woodRack", ChamferBoxGeometry(1.38, 0.07, 0.56, 0.010):Translate(0, 0.035, 0))
    for _, sz in ipairs({ -0.15, 0.15 }) do
        Geo(b, "woodRack", ChamferBoxGeometry(1.24, 0.09, 0.06, 0.008):Translate(0, 0.36, sz))
    end
    for _, sx in ipairs({ -0.60, 0.60 }) do
        Geo(b, "woodRack", ChamferBoxGeometry(0.08, 0.44, 0.40, 0.008):Translate(sx, 0.25, 0))
    end
    -- 5 根呈扇形斜插的红/金/蓝大口径礼花迫击炮筒
    local cols = { "fwRed", "fwBlue", "fwRed", "fwBlue", "fwRed" }
    for i = -2, 2 do
        local bx = i * 0.23
        local tilt = -i * 8.5
        b:Push(Vector3(bx, 0.08, 0), Quaternion(tilt, Vector3.FORWARD))
        Geo(b, cols[i + 3] or "fwRed", CylinderGeometry(0.082, 0.088, 0.72, 16):Translate(0, 0.36, 0))
        Geo(b, "fwGold", TorusGeometry(0.086, 0.013, 8, 16)
            :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.71, 0), false)
        Geo(b, "fwGold", TorusGeometry(0.088, 0.012, 8, 16)
            :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.42, 0), false)
        Geo(b, "boreDark", CylinderGeometry(0.065, 0.065, 0.025, 12):Translate(0, 0.715, 0), false)
        b:Pop()
    end
    Geo(b, "fuseGlow", SphereGeometry(0.032, 8, 6):Translate(0, 0.82, 0), false)
    b:Pop()
end

--- 在路平台上一次性搭建全部 7 座 3D 烟花实体模型 + 底座柔和点缀光
---@param scene Scene
---@return Node
local function BuildLauncherModels(scene)
    local root = scene:CreateChild("FireworkLaunchersRoot")
    local mats = {
        woodRack  = MakeMat(Color(0.28, 0.16, 0.09, 1.0), 0.78, 0.0, Color(0.03, 0.018, 0.008, 1.0)),
        fwRed     = MakeMat(Color(0.86, 0.10, 0.14, 1.0), 0.42, 0.05, Color(0.18, 0.015, 0.020, 1.0)),
        fwCrimson = MakeMat(Color(0.58, 0.05, 0.08, 1.0), 0.46, 0.05, Color(0.10, 0.008, 0.012, 1.0)),
        fwBlue    = MakeMat(Color(0.12, 0.28, 0.76, 1.0), 0.42, 0.08, Color(0.03, 0.07, 0.20, 1.0)),
        fwGold    = MakeMat(Color(0.98, 0.76, 0.24, 1.0), 0.26, 0.72, Color(0.28, 0.18, 0.03, 1.0)),
        boreDark  = MakeMat(Color(0.02, 0.02, 0.025, 1.0), 0.90),
        fuseGlow  = MakeMat(Color(1.00, 0.68, 0.22, 1.0), 0.18, 0.0, Color(3.20, 1.65, 0.35, 1.0)),
    }

    local b = PropBuilder.new()
    for _, pad in ipairs(PADS) do
        if pad.kind == "cake" then
            BuildCakeBox(b, pad)
        elseif pad.kind == "fountain" then
            BuildFountainCone(b, pad)
        elseif pad.kind == "twin" then
            BuildTwinMortar(b, pad)
        elseif pad.kind == "rack" then
            BuildFanRack(b, pad)
        end
    end
    PropBuilder.Attach(root, b:Build(), mats)

    -- 在对面人行道平台正中加 1 盏极柔和的暖金小补光，让路平台上的红金烟花筒在深邃黑夜里依然立体醒目！
    local ln = root:CreateChild("FireworkPadAccent")
    ln.position = Vector3(0.0, 1.65, 16.40)
    local lt = ln:CreateComponent("Light") --[[@as Light]]
    lt.lightType = LIGHT_POINT
    lt.color = Color(1.0, 0.72, 0.38, 1.0)
    lt.brightness = 4.2
    lt.range = 10.5
    lt.castShadows = false

    return root
end

--- 从指定实体烟花装置炮口发射一枚指定品种与配色的烟花
---@param show FireworkShow
---@param pad FireworkPad
---@param effectKey string
---@param pal FireworkPalette
---@param tiltX? number
---@param tiltZ? number
local function LaunchFromPad(show, pad, effectKey, pal, tiltX, tiltZ)
    local sys = show.systems[effectKey] or show.systems["peony"]
    if sys == nil then
        return
    end
    local rot = Quaternion()
    if (tiltX or 0) ~= 0 or (tiltZ or 0) ~= 0 then
        rot = Quaternion(tiltX or 0, Vector3.RIGHT) * Quaternion(tiltZ or 0, Vector3.FORWARD)
    end
    -- 炮口坐标 = 装置世界坐标 + 炮口高度
    local pos = Vector3(pad.x, pad.y + pad.muzzleY, pad.z)
    local inst = CascadeParticle.SpawnEmitterAtLocation(show.scene, sys,
        pos, rot, Vector3.ONE,
        true, CASCADE_POOL_AUTO_RELEASE, true)
    if inst == nil then
        return
    end
    inst:SetColorParameter("Tint", pal.outer)
    inst:SetColorParameter("CoreTint", pal.core)

    local meta = EFFECT_META[effectKey] or EFFECT_META.peony
    show.pending[#show.pending + 1] = {
        x = pad.x,
        y = pad.y + pad.muzzleY + meta.burstH,
        z = pad.z,
        tint = pal.outer,
        t = 0.0,
        delay = meta.rise,
    }
end

--- 绽放：按烟花位置与主色点亮柔和彩光映照大楼与雪地
---@param show FireworkShow
---@param p { x: number, y: number, z: number, tint: Color }
local function TriggerBurstFlash(show, p)
    show.flashNode.position = Vector3(p.x * 0.45, math.min(p.y * 0.75, 14.0), math.max(5.5, p.z * 0.55))
    show.flashLight.color = p.tint
    show.flashTimer = 0.90
end

--- 构建路平台 3D 烟花模型与多样烟花表演系统。由 HouseScene.Start 调用一次。
---@param scene Scene
function Fireworks.Build(scene)
    ---@type table<string, CascadeParticleSystem>
    local systems = {}
    local files = {
        peony         = "Effects/Fireworks/FireworkPeony.effect",
        willow        = "Effects/Fireworks/FireworkWillow.effect",
        ring          = "Effects/Fireworks/FireworkRing.effect",
        chrysanthemum = "Effects/Fireworks/FireworkChrysanthemum.effect",
        fountain      = "Effects/Fireworks/FireworkFountain.effect",
    }
    local loaded = 0
    for k, path in pairs(files) do
        local s = cache:GetResource("CascadeParticleSystem", path) --[[@as CascadeParticleSystem|nil]]
        if s ~= nil then
            systems[k] = s
            loaded = loaded + 1
        else
            print("[Fireworks] WARNING: 加载失败 " .. path)
        end
    end
    if loaded == 0 then
        local fallback = cache:GetResource("CascadeParticleSystem", "Effects/Fireworks/Firework.effect") --[[@as CascadeParticleSystem|nil]]
        if fallback == nil then
            print("[Fireworks] 未找到任何烟花粒子资源，跳过")
            return
        end
        systems["peony"] = fallback
    end

    local rootNode = BuildLauncherModels(scene)
    ---@type table<string, FireworkPad>
    local padsById = {}
    for _, pad in ipairs(PADS) do
        padsById[pad.id] = pad
    end

    local flashNode = scene:CreateChild("FireworkFlash")
    flashNode.position = Vector3(0.0, 9.5, 9.5)
    local light = flashNode:CreateComponent("Light") --[[@as Light]]
    light.lightType = LIGHT_POINT
    light.color = Color(1.0, 0.72, 0.28, 1.0)
    light.brightness = 0.0
    light.range = 28.0
    light.castShadows = false

    show_ = {
        scene = scene,
        rootNode = rootNode,
        systems = systems,
        padsById = padsById,
        timer = 0.0,
        next = 0.35, -- 开场 0.35s 立即点燃第一幕迎宾礼花与双黄金喷泉！
        cueIdx = 0,
        flashNode = flashNode,
        flashLight = light,
        flashTimer = 0.0,
        pending = {},
    }
    -- 烟花列入「庭院外摆」装修：开局默认隐藏并暂停燃放，待玩家购买后立即落成齐射
    rootNode:SetDeepEnabled(enabled_)
    print(string.format("[Fireworks] 路平台 7 座 3D 烟花实体模型 + %d 大多样烟花特效已就绪（随庭院装修开关）！", loaded))
end

--- 同步烟花庆典阵的装修安装状态（true 时显现 7 座发射装置并开始演出；newlyUnlocked 可触发开张大齐射）
---@param enabled boolean
---@param celebrate? boolean
function Fireworks.SetEnabled(enabled, celebrate)
    local nextOn = (enabled == true)
    local wasOn = enabled_
    enabled_ = nextOn
    local show = show_
    if show == nil then
        return
    end
    if show.rootNode ~= nil then
        show.rootNode:SetDeepEnabled(enabled_)
    end
    if not enabled_ then
        show.pending = {}
        show.flashTimer = 0.0
        show.flashLight.brightness = 0.0
        show.timer = 0.0
        show.next = 0.35
    elseif not wasOn then
        show.timer = 0.0
        show.next = celebrate and 2.10 or 0.45
        if celebrate then
            Fireworks.TriggerShowcaseSalvo()
        end
    end
end

---@return boolean
function Fireworks.IsEnabled()
    return enabled_
end

--- 立即齐射一轮绚丽展示烟花（可用于实机验收或节日庆典瞬间点燃全套品种）
function Fireworks.TriggerShowcaseSalvo()
    local show = show_
    if show == nil then
        return
    end
    ---@type { padId: string, effect: string, palette: integer, tiltX?: number, tiltZ?: number }[]
    local salvo = {
        { padId = "rack_w",  effect = "willow",        palette = 4, tiltZ =  8 },
        { padId = "rack_e",  effect = "peony",         palette = 1, tiltZ = -8 },
        { padId = "cake_w",  effect = "ring",          palette = 3, tiltX = 24, tiltZ = 16 },
        { padId = "cake_e",  effect = "chrysanthemum", palette = 2, tiltZ = -6 },
        { padId = "fount_w", effect = "fountain",      palette = 4 },
        { padId = "fount_e", effect = "fountain",      palette = 4 },
    }
    for _, sh in ipairs(salvo) do
        local pad = show.padsById[sh.padId]
        local pal = PALETTES[sh.palette] or PALETTES[1]
        if pad ~= nil and pal ~= nil then
            LaunchFromPad(show, pad, sh.effect, pal, sh.tiltX, sh.tiltZ)
        end
    end
end

--- 每帧推进多样烟花演出队列与夜空彩色闪光
---@param dt number
function Fireworks.Update(dt)
    local show = show_
    if show == nil or not enabled_ then
        return
    end
    show.timer = show.timer + dt
    if show.timer >= show.next then
        show.timer = show.timer - show.next
        show.cueIdx = (show.cueIdx % #CUES) + 1
        local cue = CUES[show.cueIdx]
        if cue ~= nil then
            show.next = cue.delay
            for _, sh in ipairs(cue.shots) do
                local pad = show.padsById[sh.padId]
                local pal = PALETTES[sh.palette] or PALETTES[1]
                if pad ~= nil and pal ~= nil then
                    LaunchFromPad(show, pad, sh.effect, pal, sh.tiltX, sh.tiltZ)
                end
            end
        end
    end

    for i = #show.pending, 1, -1 do
        local p = show.pending[i]
        p.t = p.t + dt
        if p.t >= p.delay then
            TriggerBurstFlash(show, p)
            table.remove(show.pending, i)
        end
    end

    if show.flashTimer > 0.0 then
        show.flashTimer = math.max(0.0, show.flashTimer - dt)
        local k = 1.0 - show.flashTimer / 0.90
        show.flashLight.brightness = math.max(0.0, 1.0 - k * 2.1) * 7.5
    else
        show.flashLight.brightness = 0.0
    end
end

return Fireworks
