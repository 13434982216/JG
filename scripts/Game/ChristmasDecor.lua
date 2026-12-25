-- Game/ChristmasDecor.lua
-- 整栋「圣诞冬日童话」专属 3D 实体圣诞装饰系统：
--   · 门前东西双迎宾豪华发光圣诞树（5 层积雪松冠 + 30+ 彩球 + 树顶发光金星 + 树脚丝带礼盒堆 + 柔和氛围灯）
--   · 1F 室内大厅角落暖光圣诞树与礼盒
--   · 1F 大门上方雨棚正中巨型圣诞松绿花环 + 鲜红大蝴蝶结 + 金色铃铛
--   · 2F~4F 逐层随叠建楼层动态生长的欧式弧形垂坠圣诞松枝彩灯花环（Garland）
--   · 顶层屋顶女儿墙檐口一圈立体波浪初雪积雪檐
-- 切换至其他整栋主题时自动隐藏，零穿模、零开销、无残留。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local ChristmasDecor = {}

---@type Node|nil
local rootNode_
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
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.32, 0.32, 0.32, 1.0)))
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
        -- 深浅两层北欧冷杉圣诞复古深松针（沉稳高级不发薄荷亮绿，更好衬托积雪与璀璨彩灯！）
        pineDark   = MakeMat(Color(0.035, 0.20, 0.085, 1.0), 0.80, 0.0, Color(0.008, 0.045, 0.018, 1.0)),
        pineBright = MakeMat(Color(0.065, 0.30, 0.125, 1.0), 0.76, 0.0, Color(0.015, 0.072, 0.028, 1.0)),
        -- 树冠与屋檐初雪（微冷蓝白补光中和暖棕环境光，真雪白不糊 Bloom）
        snow       = MakeMat(Color(1.00, 1.00, 1.00, 1.0), 0.56, 0.0, Color(0.66, 0.76, 0.86, 1.0)),
        -- 树干木桶底座
        trunk      = MakeMat(Color(0.28, 0.14, 0.07, 1.0), 0.82, 0.0, Color(0.03, 0.015, 0.008, 1.0)),
        potRed     = MakeMat(Color(0.64, 0.06, 0.07, 1.0), 0.48, 0.0, Color(0.18, 0.012, 0.012, 1.0)),
        -- 圣诞丝带与礼盒
        ribbonRed  = MakeMat(Color(0.84, 0.07, 0.09, 1.0), 0.36, 0.05, Color(0.28, 0.015, 0.018, 1.0)),
        ribbonGold = MakeMat(Color(0.96, 0.74, 0.22, 1.0), 0.24, 0.65, Color(0.38, 0.24, 0.04, 1.0)),
        giftGreen  = MakeMat(Color(0.045, 0.28, 0.13, 1.0), 0.45, 0.0, Color(0.012, 0.075, 0.032, 1.0)),
        giftCream  = MakeMat(Color(1.00, 0.96, 0.90, 1.0), 0.46, 0.0, Color(0.46, 0.50, 0.56, 1.0)),
        -- 发光圣诞彩灯球（精准控辉度，晶莹璀璨不糊边）
        glowGold   = MakeMat(Color(1.00, 0.84, 0.34, 1.0), 0.18, 0.2, Color(2.45, 1.72, 0.46, 1.0)),
        glowRed    = MakeMat(Color(1.00, 0.20, 0.18, 1.0), 0.18, 0.2, Color(2.35, 0.26, 0.20, 1.0)),
        glowWarm   = MakeMat(Color(1.00, 0.94, 0.76, 1.0), 0.20, 0.1, Color(2.15, 1.80, 1.15, 1.0)),
        glowIce    = MakeMat(Color(0.68, 0.92, 1.00, 1.0), 0.18, 0.2, Color(1.10, 1.85, 2.35, 1.0)),
        starGold   = MakeMat(Color(1.00, 0.90, 0.40, 1.0), 0.16, 0.4, Color(2.90, 2.15, 0.55, 1.0)),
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

--- 在指定坐标摆一只带十字金/红丝带的立体圣诞礼盒
---@param b PropBuilder
---@param x number
---@param baseY number
---@param z number
---@param w number
---@param h number
---@param d number
---@param yawDeg number
---@param boxMat string
---@param ribMat string
local function AddGiftBox(b, x, baseY, z, w, h, d, yawDeg, boxMat, ribMat)
    b:Push(Vector3(x, baseY, z), Quaternion(yawDeg, Vector3.UP))
    Geo(b, boxMat, ChamferBoxGeometry(w, h, d, 0.012):Translate(0, h * 0.5, 0))
    -- 十字丝带（微凸 8mm 零闪烁）
    Geo(b, ribMat, BoxGeometry(w + 0.016, h + 0.012, math.min(w, d) * 0.18):Translate(0, h * 0.5 + 0.002, 0), false)
    Geo(b, ribMat, BoxGeometry(math.min(w, d) * 0.18, h + 0.012, d + 0.016):Translate(0, h * 0.5 + 0.002, 0), false)
    -- 顶面蝴蝶结双环
    local bowY = h + 0.032
    Geo(b, ribMat, TorusGeometry(0.042, 0.012, 8, 14)
        :ApplyQuaternion(Quaternion(32, Vector3.FORWARD))
        :Translate(-0.034, bowY, 0), false)
    Geo(b, ribMat, TorusGeometry(0.042, 0.012, 8, 14)
        :ApplyQuaternion(Quaternion(-32, Vector3.FORWARD))
        :Translate(0.034, bowY, 0), false)
    b:Pop()
end

--- 生成一棵多层积雪发光圣诞树 + 树顶金星 + 树脚礼物堆
---@param b PropBuilder
---@param cx number
---@param baseY number
---@param cz number
---@param scale number 1.0 ≈ 3.4m 户外豪华主树，0.65 ≈ 2.2m 室内树
local function AddChristmasTree(b, cx, baseY, cz, scale)
    local s = scale or 1.0
    b:Push(Vector3(cx, baseY, cz))

    -- 1. 圣诞红金箍木桶底座 + 树干
    Geo(b, "potRed", CylinderGeometry(0.28 * s, 0.22 * s, 0.40 * s, 16):Translate(0, 0.20 * s, 0))
    Geo(b, "ribbonGold", TorusGeometry(0.275 * s, 0.016 * s, 8, 18)
        :ApplyQuaternion(Quaternion(90, Vector3.RIGHT)):Translate(0, 0.35 * s, 0), false)
    Geo(b, "trunk", CylinderGeometry(0.11 * s, 0.14 * s, 0.65 * s, 12):Translate(0, 0.62 * s, 0))

    -- 2. 五层错落松绿树冠 + 每层顶沿雪白积雪小檐 + 环绕彩球与暖灯
    ---@type { y: number, r: number, h: number, mat: string, orbs: integer }[]
    local tiers = {
        { y = 0.78, r = 1.04, h = 0.96, mat = "pineDark",   orbs = 10 },
        { y = 1.32, r = 0.88, h = 0.86, mat = "pineBright", orbs = 9  },
        { y = 1.82, r = 0.70, h = 0.76, mat = "pineDark",   orbs = 8  },
        { y = 2.26, r = 0.52, h = 0.64, mat = "pineBright", orbs = 6  },
        { y = 2.66, r = 0.34, h = 0.52, mat = "pineDark",   orbs = 5  },
    }
    ---@type string[]
    local orbMats = { "glowRed", "glowGold", "glowWarm", "glowIce" }

    for ti, t in ipairs(tiers) do
        local ty = (t.y + t.h * 0.5) * s
        Geo(b, t.mat, ConeGeometry(t.r * s, t.h * s, 14):Translate(0, ty, 0))
        -- 树层下沿柔和雪白积雪圈（薄圆环模拟落雪，立体清新）
        Geo(b, "snow", TorusGeometry(t.r * 0.84 * s, 0.048 * s, 8, 16)
            :ApplyQuaternion(Quaternion(90, Vector3.RIGHT))
            :Translate(0, (t.y + 0.12) * s, 0), false)
        -- 螺旋排列的发光圣诞彩球
        for oi = 1, t.orbs do
            local ang = (oi / t.orbs) * math.pi * 2.0 + ti * 0.72
            local frac = 0.22 + ((oi % 2) * 0.30)
            local rr = t.r * (1.0 - frac * 0.72) * s + 0.02 * s
            local oy = (t.y + t.h * frac) * s
            local om = orbMats[((ti + oi) % #orbMats) + 1] or "glowGold"
            Geo(b, om, SphereGeometry(0.056 * s, 10, 8)
                :Translate(math.cos(ang) * rr, oy, math.sin(ang) * rr), false)
        end
    end

    -- 3. 树顶璀璨发光圣诞金星（双交叉八芒星立体造型）
    local starY = 3.28 * s
    Geo(b, "starGold", SphereGeometry(0.11 * s, 12, 10):Translate(0, starY, 0), false)
    for _, ang in ipairs({ 0, 45, 90, 135 }) do
        Geo(b, "starGold", BoxGeometry(0.36 * s, 0.07 * s, 0.07 * s)
            :ApplyQuaternion(Quaternion(ang, Vector3.FORWARD))
            :Translate(0, starY, 0), false)
        Geo(b, "starGold", BoxGeometry(0.07 * s, 0.07 * s, 0.36 * s)
            :ApplyQuaternion(Quaternion(ang, Vector3.RIGHT))
            :Translate(0, starY, 0), false)
    end

    -- 4. 树脚精致圣诞礼盒堆
    AddGiftBox(b, -0.44 * s, 0,  0.34 * s, 0.36 * s, 0.28 * s, 0.32 * s,  18, "ribbonRed",  "ribbonGold")
    AddGiftBox(b,  0.42 * s, 0,  0.38 * s, 0.32 * s, 0.24 * s, 0.30 * s, -24, "giftGreen",  "ribbonRed")
    AddGiftBox(b,  0.04 * s, 0,  0.54 * s, 0.28 * s, 0.20 * s, 0.24 * s,   8, "giftCream",  "ribbonRed")
    AddGiftBox(b, -0.18 * s, 0, -0.46 * s, 0.34 * s, 0.26 * s, 0.30 * s, -12, "ribbonGold", "ribbonRed")

    b:Pop()
end

--- 在雨棚正中央前檐挂一只立体圣诞松枝冬青花环 + 大红蝴蝶结 + 金红彩球
---@param b PropBuilder
---@param cx number
---@param cy number
---@param cz number
---@param R number
local function AddDoorWreath(b, cx, cy, cz, R)
    b:Push(Vector3(cx, cy, cz))
    -- 主松绿花环（双层蓬松叠加）
    Geo(b, "pineDark", TorusGeometry(R, R * 0.26, 12, 24))
    Geo(b, "pineBright", TorusGeometry(R * 0.94, R * 0.19, 10, 22):Translate(0, 0, 0.045), false)
    -- 环上均匀点缀 8 颗红/金圣诞果球 + 雪花点
    for i = 0, 7 do
        local a = (i / 8) * math.pi * 2.0
        local mat = (i % 2 == 0) and "glowRed" or "glowGold"
        Geo(b, mat, SphereGeometry(R * 0.14, 10, 8)
            :Translate(math.cos(a) * R, math.sin(a) * R, R * 0.25), false)
    end
    -- 顶部鲜红大蝴蝶结 + 两条飘带
    local bowY = R + R * 0.10
    local bowZ = R * 0.28
    Geo(b, "ribbonRed", SphereGeometry(R * 0.16, 10, 8):Translate(0, bowY, bowZ), false)
    Geo(b, "ribbonRed", TorusGeometry(R * 0.24, R * 0.085, 8, 16)
        :ApplyQuaternion(Quaternion(22, Vector3.FORWARD))
        :Translate(-R * 0.24, bowY + R * 0.04, bowZ), false)
    Geo(b, "ribbonRed", TorusGeometry(R * 0.24, R * 0.085, 8, 16)
        :ApplyQuaternion(Quaternion(-22, Vector3.FORWARD))
        :Translate(R * 0.24, bowY + R * 0.04, bowZ), false)
    Geo(b, "ribbonRed", BoxGeometry(R * 0.13, R * 0.44, 0.025)
        :ApplyQuaternion(Quaternion(16, Vector3.FORWARD))
        :Translate(-R * 0.12, bowY - R * 0.26, bowZ - 0.01), false)
    Geo(b, "ribbonRed", BoxGeometry(R * 0.13, R * 0.44, 0.025)
        :ApplyQuaternion(Quaternion(-16, Vector3.FORWARD))
        :Translate(R * 0.12, bowY - R * 0.26, bowZ - 0.01), false)
    b:Pop()
end

--- 在指定高度沿楼体正立面挂一排 3 拱弧形圣诞松枝彩灯花环（Garland）
---@param b PropBuilder
---@param y number
---@param z number
---@param x0 number
---@param x1 number
---@param arches integer
local function AddFacadeGarland(b, y, z, x0, x1, arches)
    local span = (x1 - x0) / arches
    ---@type string[]
    local bulbs = { "glowGold", "glowRed", "glowWarm", "glowIce" }
    for ai = 0, arches - 1 do
        local ax0 = x0 + ai * span
        local pts = {} ---@type Vector3[]
        local segs = 10
        for si = 0, segs do
            local t = si / segs
            local px = ax0 + span * t
            local sag = 0.36 * 4.0 * t * (1.0 - t)
            pts[#pts + 1] = Vector3(px, y - sag, z)
        end
        Geo(b, "pineDark", TubeGeometry(pts, 18, 0.068, 8, false), false)
        -- 沿弧线挂发光小彩球
        for si = 1, segs - 1, 2 do
            local p = pts[si + 1]
            if p ~= nil then
                local m = bulbs[((ai * 3 + si) % #bulbs) + 1] or "glowGold"
                Geo(b, m, SphereGeometry(0.055, 8, 6):Translate(p.x, p.y - 0.04, p.z + 0.055), false)
            end
        end
        -- 节点处系一只圣诞小红蝴蝶结
        if ai > 0 then
            Geo(b, "ribbonRed", SphereGeometry(0.095, 10, 8):Translate(ax0, y + 0.02, z + 0.06), false)
            Geo(b, "ribbonGold", SphereGeometry(0.045, 8, 6):Translate(ax0, y + 0.02, z + 0.14), false)
        end
    end
end

--- 在顶层屋顶女儿墙檐口一圈铺上童话感波浪形白雪檐
---@param b PropBuilder
---@param topRoofY number
local function AddRoofSnowEaves(b, topRoofY)
    local snowY = topRoofY + 0.78
    local frontZ = 3.74
    -- 前檐连绵雪帽波浪球 + 顶部厚雪压条
    Geo(b, "snow", ChamferBoxGeometry(13.18, 0.14, 0.42, 0.04):Translate(0.0, snowY + 0.04, 3.56), false)
    for i = 0, 18 do
        local sx = -6.20 + i * (12.40 / 18)
        local r = 0.16 + (i % 2) * 0.055
        Geo(b, "snow", SphereGeometry(r, 10, 8)
            :Scale(1.35, 0.78, 0.65)
            :Translate(sx, snowY - 0.04 - (i % 3) * 0.025, frontZ), false)
    end
    -- 左右两侧女儿墙顶雪盖
    Geo(b, "snow", ChamferBoxGeometry(0.42, 0.14, 13.70, 0.04):Translate(-6.34, snowY + 0.04, -3.25), false)
    Geo(b, "snow", ChamferBoxGeometry(0.42, 0.14, 13.70, 0.04):Translate(6.34, snowY + 0.04, -3.25), false)
end

--- 重建整栋圣诞节专属 3D 装饰（在叠建楼层或切换整栋风格时调用）
---@param scene Scene
---@param builtFloors integer 1..4
---@param enabled boolean true = 显示圣诞节装饰，false = 隐藏
function ChristmasDecor.Rebuild(scene, builtFloors, enabled)
    if rootNode_ ~= nil then
        rootNode_:Remove()
        rootNode_ = nil
    end
    if not enabled or scene == nil then
        return
    end

    local mats = EnsureMaterials()
    rootNode_ = scene:CreateChild("ChristmasDecorRoot")

    local b = PropBuilder.new()

    -- 1. 门前东西两侧对称豪华发光迎宾圣诞树（立于宽敞人行道两侧，绝不挡门与外摆桌椅！）
    AddChristmasTree(b, -7.45, 0.05, 7.65, 1.05) -- 西侧主圣诞树（约 3.6m 高）
    AddChristmasTree(b,  7.45, 0.05, 7.65, 1.05) -- 东侧主圣诞树（约 3.6m 高）

    -- 2. 1F 室内东南迎宾角精致圣诞树（避开所有餐桌与走道）
    AddChristmasTree(b, 5.02, 0.57, 2.25, 0.62)

    -- 3. 1F 雨棚正中央门头上方的巨型圣诞松枝冬青花环 + 鲜红大蝴蝶结
    AddDoorWreath(b, 0.0, 3.86, 4.98, 0.44)
    -- 1F 门头主招牌左右两侧垂挂小型圣诞花环点缀
    AddDoorWreath(b, -5.82, 5.38, 4.30, 0.24)
    AddDoorWreath(b,  5.82, 5.38, 4.30, 0.24)

    -- 4. 2F~4F 逐层随楼层高度自动挂满弧形圣诞松枝彩灯花环（Garland）
    local floors = math.max(1, math.min(4, builtFloors or 2))
    for f = 2, floors do
        local fy = 6.40 + (f - 2) * 4.00
        -- 沿每层顶部檐口下方横跨正立面挂 4 拱松绿发光彩灯花环
        AddFacadeGarland(b, fy + 3.82, 3.82, -6.10, 6.10, 4)
    end

    -- 5. 顶层屋顶女儿墙檐口厚实童话波浪雪檐
    local topRoofY = (floors <= 1) and 6.20 or (6.40 + (floors - 1) * 4.00)
    AddRoofSnowEaves(b, topRoofY)

    -- 6. 1F 后厨附楼屋檐一排白雪帽
    Geo(b, "snow", ChamferBoxGeometry(4.30, 0.14, 0.36, 0.04):Translate(8.55, 5.42, -4.18), false)

    PropBuilder.Attach(rootNode_, b:Build(), mats)

    -- 门前两棵主圣诞树各配一盏柔和暖金节日氛围点光源（距离 15m 互不打架，烘托满街节日星光）
    for idx, tx in ipairs({ -7.45, 7.45 }) do
        local ln = rootNode_:CreateChild("XmasTreeLight_" .. tostring(idx))
        ln.position = Vector3(tx, 2.55, 8.20)
        local lt = ln:CreateComponent("Light") --[[@as Light]]
        lt.lightType = LIGHT_POINT
        lt.color = Color(1.0, 0.76, 0.34, 1.0)
        lt.brightness = 2.6
        lt.range = 6.5
        lt.castShadows = false
    end
end

return ChristmasDecor
