-- Game/StaffModels.lua
-- 高定级 3D 全骨骼关节风格化店员模型与多态动画驱动（约 4.2 头身精致日系手办比例）：
--   · 局部标准坐标系：+Z 为正前方，+Y 为正上方，+X 为右手侧（-X 为左手侧），脚底精准对齐 y=0；
--   · 三位员工各具高辨识度夜宵小馆制服与专属配饰：
--       1. runner    传菜员「小满」：栗棕高马尾 + 亮金发圈 + 暖红贝雷帽 + 白衬衫 + 深红复古围裙蝴蝶结 + 深靛百褶裙
--       2. busser    洗碗工「阿强」：阳光短发 + 湖蓝白纹日式扭绳头巾双飘带 + 湖蓝防水挂脖长围裙 + 亮黄洗碗手套 + 卡其工装裤
--       3. bartender 调酒师「小柚」：暗酒红齐肩短发 + 金发夹 + 白衬衫 + 酒红领结 + 深紫黑金扣修身马甲 + 皮革金扣腰带 + 黑西裤
--   · 支持 6 种全身骨骼关节平滑动画：idle / walk / carry / place / wash / shake：
--       · carry / place：双臂屈肘 90° 双掌精准贴合托盘底面稳托热菜烤串，到桌前优雅鞠躬前送；
--       · wash：左手稳托油污瓷盘，右手戴黄手套握双层菜瓜布海绵画圈刷洗，伴随 3 颗灵动泡沫泡泡；
--       · shake：双手一上一下牢牢抱握银亮不锈钢雪克杯，在胸肩前酷飒斜向花式摇酒！
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local StaffModels = {}

local OUTLINE_THICKNESS = 0.006
local OUTLINE_COLOR = Color(0.16, 0.09, 0.08, 1.0)
local HIP_Y = 0.63

---@class StaffRig
---@field id "runner"|"busser"|"bartender"
---@field root Node
---@field hips Node
---@field torso Node
---@field head Node
---@field lArm Node
---@field lForearm Node
---@field rArm Node
---@field rForearm Node
---@field lThigh Node
---@field lShin Node
---@field rThigh Node
---@field rShin Node
---@field trayAnchor Node
---@field trayFood Node
---@field trayDirty Node
---@field trayDrink Node
---@field washPlateNode Node
---@field washSpongeNode Node
---@field washFoamNode Node
---@field shakerAnchor Node
---@field shakerNode Node
---@field height number
---@field poseBlend { carry: number, bow: number, wash: number, shake: number }

---@type table<string, Material>
local mats_ = {}

---@param name string
---@param color Color
---@param rough number
---@param metal? number
---@param emissive? Color
---@param transparent? boolean
---@return Material
local function Mat(name, color, rough, metal, emissive, transparent)
    if mats_[name] ~= nil then
        return mats_[name]
    end
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", transparent
        and "Techniques/PBR/PBRNoTextureAlpha.xml" or "Techniques/PBR/PBRNoTexture.xml"))
    m:SetShaderParameter("MatDiffColor", Variant(color))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.28, 0.28, 0.28, 16.0)))
    m:SetShaderParameter("Roughness", Variant(rough))
    m:SetShaderParameter("Metallic", Variant(metal or 0.0))
    if emissive ~= nil then
        m:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    mats_[name] = m
    return m
end

local function EnsureMaterials()
    -- 通用肤色 / 五官 / 服装基础材质
    Mat("skinFair",   Color(0.99, 0.86, 0.77, 1.0), 0.60, 0.0, Color(0.06, 0.04, 0.03, 1.0))
    Mat("skinWarm",   Color(0.95, 0.78, 0.64, 1.0), 0.62, 0.0, Color(0.05, 0.03, 0.02, 1.0))
    Mat("blush",      Color(0.98, 0.56, 0.58, 1.0), 0.70, 0.0, Color(0.04, 0.01, 0.01, 1.0))
    Mat("eyeDark",    Color(0.11, 0.09, 0.16, 1.0), 0.14, 0.05)
    Mat("eyeWhite",   Color(1.00, 1.00, 1.00, 1.0), 0.15, 0.0, Color(0.14, 0.14, 0.16, 1.0))
    Mat("mouthPink",  Color(0.88, 0.36, 0.40, 1.0), 0.48, 0.0, Color(0.04, 0.01, 0.01, 1.0))
    Mat("shirtWhite", Color(0.97, 0.96, 0.93, 1.0), 0.72, 0.0, Color(0.03, 0.03, 0.03, 1.0))
    Mat("goldBtn",    Color(0.97, 0.80, 0.30, 1.0), 0.22, 0.84, Color(0.07, 0.05, 0.01, 1.0))
    Mat("beltDark",   Color(0.18, 0.12, 0.10, 1.0), 0.40, 0.08)
    Mat("shoeDark",   Color(0.16, 0.13, 0.15, 1.0), 0.40, 0.06)
    Mat("soleWhite",  Color(0.95, 0.93, 0.90, 1.0), 0.65, 0.0)

    -- 传菜员「小满」：栗棕发 + 暖红贝雷帽 + 深红围裙 + 深靛裙 + 奶油长袜
    Mat("hairRunner",  Color(0.38, 0.21, 0.12, 1.0), 0.52, 0.0)
    Mat("hatRunner",   Color(0.88, 0.24, 0.20, 1.0), 0.60, 0.0, Color(0.05, 0.01, 0.01, 1.0))
    Mat("apronRunner", Color(0.78, 0.18, 0.18, 1.0), 0.66, 0.0, Color(0.04, 0.01, 0.01, 1.0))
    Mat("skirtRunner", Color(0.18, 0.20, 0.32, 1.0), 0.66, 0.0)

    -- 洗碗工「阿强」：深黑棕发 + 湖蓝白纹头巾 + 湖蓝防水围裙 + 亮黄橡胶手套 + 卡其工装裤
    Mat("hairBusser",  Color(0.16, 0.12, 0.10, 1.0), 0.58, 0.0)
    Mat("bandBusser",  Color(0.18, 0.60, 0.86, 1.0), 0.56, 0.0, Color(0.01, 0.04, 0.06, 1.0))
    Mat("apronBusser", Color(0.13, 0.46, 0.70, 1.0), 0.30, 0.06, Color(0.01, 0.03, 0.05, 1.0))
    Mat("gloveYellow", Color(0.99, 0.82, 0.18, 1.0), 0.32, 0.0, Color(0.06, 0.05, 0.01, 1.0))
    Mat("pantsKhaki",  Color(0.48, 0.39, 0.28, 1.0), 0.76, 0.0)

    -- 调酒师「小柚」：暗酒红齐肩短发 + 深紫黑马甲 + 酒红领结 + 黑色修身西裤
    Mat("hairBar",    Color(0.36, 0.13, 0.26, 1.0), 0.44, 0.0, Color(0.03, 0.01, 0.02, 1.0))
    Mat("vestBar",    Color(0.19, 0.11, 0.28, 1.0), 0.52, 0.05, Color(0.02, 0.01, 0.03, 1.0))
    Mat("tieWine",    Color(0.78, 0.12, 0.22, 1.0), 0.42, 0.0, Color(0.05, 0.01, 0.01, 1.0))
    Mat("pantsDark",  Color(0.14, 0.13, 0.18, 1.0), 0.62, 0.0)

    -- 手持 3D 干活道具材质
    Mat("propWood",    Color(0.50, 0.30, 0.16, 1.0), 0.42, 0.05)
    Mat("propPad",     Color(0.22, 0.16, 0.13, 1.0), 0.72, 0.0)
    Mat("propPorc",    Color(0.98, 0.97, 0.93, 1.0), 0.18, 0.04)
    Mat("propMeat",    Color(0.76, 0.24, 0.11, 1.0), 0.36, 0.0)
    Mat("propStick",   Color(0.84, 0.70, 0.44, 1.0), 0.65, 0.0)
    Mat("propGold",    Color(0.94, 0.62, 0.18, 1.0), 0.34, 0.0)
    Mat("propGreen",   Color(0.22, 0.68, 0.26, 1.0), 0.48, 0.0)
    Mat("propDirty",   Color(0.52, 0.25, 0.10, 0.90), 0.38, 0.0, nil, true)
    Mat("propSponge",  Color(0.99, 0.85, 0.18, 1.0), 0.75, 0.0)
    Mat("propFoam",    Color(0.94, 0.98, 1.00, 0.82), 0.22, 0.0, Color(0.10, 0.12, 0.15, 1.0), true)
    Mat("propSteel",   Color(0.86, 0.90, 0.95, 1.0), 0.14, 0.90, Color(0.05, 0.05, 0.06, 1.0))
    Mat("propGlass",   Color(0.90, 0.96, 1.00, 0.48), 0.08, 0.05, nil, true)
    Mat("propBeer",    Color(0.96, 0.68, 0.15, 0.92), 0.14, 0.02, nil, true)
    Mat("propWine",    Color(0.54, 0.06, 0.14, 0.94), 0.12, 0.02, nil, true)
end

---@param node Node
---@param pb PropBuilder
local function AttachOutlined(node, pb)
    PropBuilder.Attach(node, pb:Build(), mats_)
    local sm = node:GetComponent("StaticModel") --[[@as StaticModel|nil]]
    if sm ~= nil then
        sm:SetOutlineEnabled(true)
        sm:SetOutlineThickness(OUTLINE_THICKNESS)
        sm:SetOutlineColor(OUTLINE_COLOR)
    end
    local children = node:GetChildren()
    if children ~= nil then
        for i = 1, #children do
            local csm = children[i]:GetComponent("StaticModel") --[[@as StaticModel|nil]]
            if csm ~= nil then
                csm:SetOutlineEnabled(true)
                csm:SetOutlineThickness(OUTLINE_THICKNESS)
                csm:SetOutlineColor(OUTLINE_COLOR)
            end
        end
    end
end

---@param deg number
---@return Quaternion
local function QX(deg) return Quaternion(deg, Vector3.RIGHT) end
---@param deg number
---@return Quaternion
local function QY(deg) return Quaternion(deg, Vector3.UP) end
---@param deg number
---@return Quaternion
local function QZ(deg) return Quaternion(deg, Vector3.FORWARD) end

---@param a number
---@param b number
---@param t number
---@return number
local function Lerp(a, b, t)
    return a + (b - a) * t
end

--- 构建圆润灵动 Q 萌手办风五官与各岗位专属发型/帽饰（局部原点在头心，+Z 为正面）
---@param headNode Node
---@param id "runner"|"busser"|"bartender"
local function BuildHead(headNode, id)
    local b = PropBuilder.new()
    local skin = (id == "busser") and "skinWarm" or "skinFair"
    local hair = (id == "runner") and "hairRunner" or ((id == "busser") and "hairBusser" or "hairBar")

    -- 饱满可爱微圆下巴的日系手办头型（半径 0.140）
    b:Add(skin, SphereGeometry(0.140, 20, 14):Scale(1.00, 1.02, 0.96))
    -- 两侧圆润小耳朵
    for _, sx in ipairs({ -1, 1 }) do
        b:Add(skin, SphereGeometry(0.022, 8, 6):Scale(0.60, 1.05, 0.80):Translate(sx * 0.136, -0.008, -0.008))
    end
    -- 清澈明亮双眸（大黑瞳 + 双重纯白星光高光 + 淡粉腮红 + 柔和弯眉）
    for _, sx in ipairs({ -1, 1 }) do
        b:Add("eyeDark",  SphereGeometry(0.022, 12, 10):Scale(0.92, 1.18, 0.50):Translate(sx * 0.052, 0.008, 0.125))
        -- 大星光高光 + 小星光点
        b:Add("eyeWhite", SphereGeometry(0.0082, 8, 6):Translate(sx * 0.052 - 0.007, 0.018, 0.136))
        b:Add("eyeWhite", SphereGeometry(0.0040, 6, 5):Translate(sx * 0.052 + 0.007, -0.002, 0.135))
        -- 温柔腮红（贴在眼角斜下方）
        b:Add("blush",    SphereGeometry(0.020, 8, 6):Scale(1.35, 0.60, 0.30):Translate(sx * 0.076, -0.022, 0.114))
        -- 弯弯细眉
        b:Add(hair, ChamferBoxGeometry(0.032, 0.006, 0.005, 0.002)
            :ApplyQuaternion(QZ(sx * -7)):Translate(sx * 0.052, 0.042, 0.126))
    end
    -- 甜甜微笑小弧嘴（三粒精致圆弧拼出温暖月牙笑，彻底告别小圆孔感！）
    b:Add("mouthPink", SphereGeometry(0.012, 8, 6):Scale(1.35, 0.55, 0.45):Translate(0, -0.042, 0.128))
    for _, sx in ipairs({ -1, 1 }) do
        b:Add("mouthPink", SphereGeometry(0.0065, 6, 5):Scale(1.1, 0.6, 0.45)
            :Translate(sx * 0.014, -0.037, 0.126))
    end

    -- 饱满后脑头发罩
    b:Add(hair, SphereGeometry(0.150, 20, 14):Scale(1.02, 1.03, 1.02):Translate(0, 0.018, -0.020))
    -- 蓬松层次感空气刘海
    for _, bx in ipairs({ -0.064, -0.022, 0.022, 0.064 }) do
        b:Add(hair, SphereGeometry(0.040, 10, 8):Scale(0.84, 1.10, 0.48)
            :ApplyQuaternion(QX(-16)):Translate(bx, 0.094, 0.104))
    end

    if id == "runner" then
        -- 传菜员「小满」：活力栗棕高马尾 + 金发圈 + 斜戴暖红复古贝雷帽！
        b:Add("goldBtn", TorusGeometry(0.036, 0.009, 8, 14):ApplyQuaternion(QX(68)):Translate(0, 0.064, -0.156))
        b:Add(hair, SphereGeometry(0.054, 12, 10):Scale(0.85, 1.60, 0.85)
            :ApplyQuaternion(QX(-26)):Translate(0, -0.014, -0.208))
        b:Add(hair, ConeGeometry(0.038, 0.105, 10):ApplyQuaternion(QX(155)):Translate(0, -0.118, -0.242))
        for _, sx in ipairs({ -1, 1 }) do
            b:Add(hair, SphereGeometry(0.034, 10, 8):Scale(0.55, 1.65, 0.72):Translate(sx * 0.124, -0.016, 0.050))
        end
        b:Add("hatRunner", SphereGeometry(0.156, 18, 12):Scale(1.08, 0.42, 1.08)
            :ApplyQuaternion(QZ(-13) * QX(-10)):Translate(0.018, 0.142, -0.008))
        b:Add("hatRunner", CylinderGeometry(0.012, 0.016, 0.024, 8)
            :ApplyQuaternion(QZ(-13)):Translate(0.032, 0.198, -0.014))
        b:Add("goldBtn", SphereGeometry(0.019, 10, 8):Scale(1.0, 1.0, 0.45):Translate(-0.046, 0.126, 0.126))

    elseif id == "busser" then
        -- 洗碗工「阿强」：利落阳光短发 + 湖蓝白纹日式扭绳头巾（鉢巻）+ 脑后双飘带！
        for i = -2, 2 do
            b:Add(hair, ConeGeometry(0.030, 0.072, 8)
                :ApplyQuaternion(QX(-18) * QZ(i * 14)):Translate(i * 0.036, 0.156, 0.016))
        end
        b:Add("bandBusser", TorusGeometry(0.144, 0.020, 8, 22):ApplyQuaternion(QX(82)):Translate(0, 0.076, -0.004))
        b:Add("shirtWhite", TorusGeometry(0.147, 0.009, 6, 20):ApplyQuaternion(QX(82)):Translate(0, 0.082, -0.002))
        b:Add("bandBusser", SphereGeometry(0.030, 10, 8):Translate(0, 0.058, -0.154))
        for _, sx in ipairs({ -1, 1 }) do
            b:Add("bandBusser", ChamferBoxGeometry(0.028, 0.11, 0.010, 0.003)
                :ApplyQuaternion(QX(-24) * QZ(sx * 18)):Translate(sx * 0.030, -0.006, -0.178))
        end

    else
        -- 调酒师「小柚」：暗酒红俐落齐肩短发 + 精致内扣发尾 + 金色酷飒发夹！
        for _, sx in ipairs({ -1, 1 }) do
            b:Add(hair, SphereGeometry(0.048, 12, 10):Scale(0.56, 1.88, 0.90)
                :Translate(sx * 0.130, -0.040, 0.015))
        end
        b:Add(hair, SphereGeometry(0.134, 14, 10):Scale(1.06, 0.85, 0.65):Translate(0, -0.082, -0.100))
        b:Add("goldBtn", ChamferBoxGeometry(0.038, 0.009, 0.008, 0.002)
            :ApplyQuaternion(QZ(18)):Translate(0.088, 0.076, 0.106))
    end

    AttachOutlined(headNode, b)
end

--- 构建柔和自然收肩、腰臀平滑过渡的各岗位专属制服躯干（局部原点 y=0，向上至肩颈 y=0.40）
---@param torsoNode Node
---@param id "runner"|"busser"|"bartender"
local function BuildTorso(torsoNode, id)
    local b = PropBuilder.new()
    local skin = (id == "busser") and "skinWarm" or "skinFair"

    -- 纤细脖颈
    b:Add(skin, CylinderGeometry(0.038, 0.044, 0.08, 12):Translate(0, 0.405, 0))

    if id == "runner" then
        -- 柔和收肩白衬衫（用截锥椭圆体避免方盒子大垫肩！）
        b:Add("shirtWhite", CylinderGeometry(0.102, 0.118, 0.30, 18):Scale(1.12, 1.0, 0.72):Translate(0, 0.22, 0))
        b:Add("shirtWhite", SphereGeometry(0.112, 14, 10):Scale(1.08, 0.48, 0.72):Translate(0, 0.36, 0))
        -- 小圆翻领
        b:Add("shirtWhite", CylinderGeometry(0.056, 0.068, 0.034, 14):Translate(0, 0.378, 0.006))
        -- 深红复古挂脖围裙（前胸护片 + 腰带 + 背后俏皮大蝴蝶结 + 金名牌）
        b:Add("apronRunner", ChamferBoxGeometry(0.175, 0.21, 0.022, 0.008):Translate(0, 0.20, 0.076))
        b:Add("apronRunner", CylinderGeometry(0.122, 0.125, 0.038, 18):Scale(1.08, 1.0, 0.72):Translate(0, 0.076, 0))
        -- 围裙前摆
        b:Add("apronRunner", CylinderGeometry(0.128, 0.185, 0.24, 18):Scale(1.04, 1.0, 0.76):Translate(0, -0.048, 0.018))
        -- 背后大蝴蝶结
        for _, sx in ipairs({ -1, 1 }) do
            b:Add("apronRunner", SphereGeometry(0.040, 10, 8):Scale(1.30, 0.74, 0.45)
                :ApplyQuaternion(QZ(sx * -18)):Translate(sx * 0.044, 0.076, -0.095))
        end
        b:Add("goldBtn", ChamferBoxGeometry(0.048, 0.022, 0.008, 0.003):Translate(0.046, 0.265, 0.090))
        -- 深靛百褶短裙（与腰线自然顺滑展开）
        b:Add("skirtRunner", CylinderGeometry(0.124, 0.198, 0.26, 20):Scale(1.04, 1.0, 0.78):Translate(0, -0.068, -0.005))

    elseif id == "busser" then
        -- 阳光宽肩 T 恤 + 湖蓝防水挂脖长围裙 + 双肩带 + 前袋
        b:Add("shirtWhite", CylinderGeometry(0.126, 0.132, 0.32, 18):Scale(1.14, 1.0, 0.72):Translate(0, 0.22, 0))
        b:Add("shirtWhite", SphereGeometry(0.130, 14, 10):Scale(1.12, 0.46, 0.72):Translate(0, 0.365, 0))
        b:Add("apronBusser", ChamferBoxGeometry(0.21, 0.27, 0.026, 0.008):Translate(0, 0.195, 0.088))
        b:Add("apronBusser", ChamferBoxGeometry(0.23, 0.25, 0.026, 0.010):Translate(0, -0.055, 0.090))
        b:Add("apronBusser", CylinderGeometry(0.138, 0.140, 0.034, 18):Scale(1.10, 1.0, 0.72):Translate(0, 0.068, 0))
        for _, sx in ipairs({ -1, 1 }) do
            b:Add("apronBusser", ChamferBoxGeometry(0.026, 0.15, 0.016, 0.004):Translate(sx * 0.072, 0.335, 0.080))
        end
        b:Add("bandBusser", ChamferBoxGeometry(0.135, 0.078, 0.016, 0.005):Translate(0, 0.055, 0.104))
        b:Add("goldBtn", SphereGeometry(0.0095, 8, 6):Translate(-0.072, 0.298, 0.100))
        b:Add("goldBtn", SphereGeometry(0.0095, 8, 6):Translate( 0.072, 0.298, 0.100))
        -- 卡其裤平滑腰臀衔接（略收于腰线，无台面断层！）
        b:Add("pantsKhaki", CylinderGeometry(0.130, 0.128, 0.16, 18):Scale(1.08, 1.0, 0.72):Translate(0, -0.035, 0))

    else
        -- 调酒师「小柚」：柔肩白衬衫 + 收腰深紫黑双排金扣马甲 + 皮革金扣腰带 + 平滑收臀黑西裤！
        -- 白衬衫下半段略收于马甲内侧，杜绝腰际白边外溢穿模
        b:Add("shirtWhite", CylinderGeometry(0.100, 0.098, 0.29, 18):Scale(1.06, 1.0, 0.66):Translate(0, 0.225, 0))
        b:Add("shirtWhite", SphereGeometry(0.106, 14, 10):Scale(1.06, 0.46, 0.70):Translate(0, 0.358, 0))
        -- 收腰马甲主体（完整包裹腰线并自然衔接金扣腰带）
        b:Add("vestBar", CylinderGeometry(0.112, 0.112, 0.24, 18):Scale(1.12, 1.0, 0.75):Translate(0, 0.20, -0.002))
        b:Add("vestBar", CylinderGeometry(0.112, 0.122, 0.11, 18):Scale(1.11, 1.0, 0.75):Translate(0, 0.060, 0.002))
        -- 前胸 V 字白衬衫三角区
        b:Add("shirtWhite", ConeGeometry(0.058, 0.135, 4):Scale(1.0, 1.0, 0.26)
            :ApplyQuaternion(QX(180) * QY(45)):Translate(0, 0.312, 0.076))
        -- 酒红精致小领结
        for _, sx in ipairs({ -1, 1 }) do
            b:Add("tieWine", ConeGeometry(0.020, 0.038, 6):ApplyQuaternion(QZ(sx * 90))
                :Translate(sx * 0.018, 0.362, 0.084))
        end
        b:Add("tieWine", SphereGeometry(0.012, 8, 6):Translate(0, 0.362, 0.088))
        -- 4 颗亮金马甲纽扣
        for _, sy in ipairs({ 0.205, 0.138 }) do
            for _, sx in ipairs({ -0.034, 0.034 }) do
                b:Add("goldBtn", SphereGeometry(0.0085, 8, 6):Translate(sx, sy, 0.082))
            end
        end
        -- 皮革腰带 + 金色方扣 + 与马甲下摆严丝合缝过渡的修身黑西裤臀部！
        b:Add("beltDark", CylinderGeometry(0.120, 0.120, 0.030, 18):Scale(1.08, 1.0, 0.74):Translate(0, 0.012, 0))
        b:Add("goldBtn",  ChamferBoxGeometry(0.034, 0.026, 0.010, 0.003):Translate(0, 0.012, 0.092))
        b:Add("pantsDark", CylinderGeometry(0.118, 0.116, 0.15, 18):Scale(1.06, 1.0, 0.73):Translate(0, -0.055, 0))
    end

    AttachOutlined(torsoNode, b)
end

--- 构建柔和自然收肩的双节手臂（上臂 0.22 + 前臂手掌 0.22；原点在肩关节，自然垂直指向 -Y）
---@param armNode Node
---@param forearmNode Node
---@param id "runner"|"busser"|"bartender"
local function BuildArm(armNode, forearmNode, id)
    local skin = (id == "busser") and "skinWarm" or "skinFair"
    local sleeveMat = (id == "busser") and "bandBusser" or "shirtWhite"
    local handMat = (id == "busser") and "gloveYellow" or skin
    local rTop = (id == "busser") and 0.042 or 0.036

    local ub = PropBuilder.new()
    ub:Add(sleeveMat, SphereGeometry(rTop, 10, 8))
    ub:Add(sleeveMat, CylinderGeometry(rTop * 0.96, rTop * 0.90, 0.13, 10):Translate(0, -0.065, 0))
    local lowArmMat = (id == "bartender") and "shirtWhite" or skin
    ub:Add(lowArmMat, CylinderGeometry(rTop * 0.84, rTop * 0.78, 0.10, 10):Translate(0, -0.17, 0))
    AttachOutlined(armNode, ub)

    local fb = PropBuilder.new()
    local foreMat = (id == "busser") and "gloveYellow" or ((id == "bartender") and "shirtWhite" or skin)
    fb:Add(foreMat, SphereGeometry(rTop * 0.78, 10, 8))
    fb:Add(foreMat, CylinderGeometry(rTop * 0.78, rTop * 0.68, 0.18, 10):Translate(0, -0.09, 0))
    if id == "busser" then
        fb:Add("gloveYellow", TorusGeometry(rTop * 0.82, 0.007, 6, 12):ApplyQuaternion(QX(90)):Translate(0, -0.012, 0))
    elseif id == "bartender" then
        -- 调酒师白色衬衣精致翻袖口 + 金袖扣
        fb:Add("shirtWhite", CylinderGeometry(rTop * 0.82, rTop * 0.80, 0.030, 10):Translate(0, -0.165, 0))
    end
    fb:Add(handMat, SphereGeometry(rTop * 0.86, 10, 8):Scale(0.95, 1.02, 1.15):Translate(0, -0.20, 0.010))
    AttachOutlined(forearmNode, fb)
end

--- 构建匀称手办风双节腿（大腿 0.28 + 小腿 0.27 + 鞋底 0.08 = 0.63m 严丝合缝贴地！）
---@param thighNode Node
---@param shinNode Node
---@param id "runner"|"busser"|"bartender"
local function BuildLeg(thighNode, shinNode, id)
    local skin = (id == "busser") and "skinWarm" or "skinFair"
    local upperMat = (id == "runner") and skin or ((id == "busser") and "pantsKhaki" or "pantsDark")
    local lowerMat = (id == "runner") and "shirtWhite" or upperMat

    local tb = PropBuilder.new()
    tb:Add(upperMat, SphereGeometry(0.058, 12, 8))
    tb:Add(upperMat, CylinderGeometry(0.058, 0.049, 0.28, 14):Translate(0, -0.14, 0))
    AttachOutlined(thighNode, tb)

    local sb = PropBuilder.new()
    sb:Add(lowerMat, SphereGeometry(0.048, 12, 8))
    sb:Add(lowerMat, CylinderGeometry(0.048, 0.040, 0.27, 14):Translate(0, -0.135, 0))
    -- 圆头萌系小皮鞋 + 白鞋底（底面正好在 -0.27 - 0.08 = -0.35，合计 0.28 + 0.35 = 0.63m！）
    sb:Add("shoeDark",  ChamferBoxGeometry(0.092, 0.062, 0.168, 0.024):Translate(0, -0.305, 0.032))
    sb:Add("soleWhite", ChamferBoxGeometry(0.096, 0.018, 0.174, 0.005):Translate(0, -0.341, 0.032))
    AttachOutlined(shinNode, sb)
end

--- 构建挂在双手之间的 3 套丰盛 3D 托盘道具（宽 0.38m，左右边缘底面刚好落在双手掌心！）
---@param anchor Node
---@return Node foodNode, Node dirtyNode, Node drinkNode
local function BuildHandTrays(anchor)
    -- 1. 传菜胡桃木双把热餐托盘：金黄招牌炒饭碗 + 两串油亮炭烤肉串 + 冰镇扎啤杯！
    local foodNode = anchor:CreateChild("CarryFoodTray")
    local fb = PropBuilder.new()
    fb:Add("propWood", ChamferBoxGeometry(0.38, 0.016, 0.28, 0.005):Translate(0, 0.008, 0))
    fb:Add("propPad",  ChamferBoxGeometry(0.33, 0.004, 0.23, 0.002):Translate(0, 0.018, 0))
    for _, sx in ipairs({ -0.194, 0.194 }) do
        fb:Add("goldBtn", ChamferBoxGeometry(0.014, 0.014, 0.086, 0.003):Translate(sx, 0.019, 0))
    end
    -- 招牌主菜瓷碗
    fb:Add("propPorc",  CylinderGeometry(0.092, 0.068, 0.036, 18):Translate(-0.072, 0.036, -0.018))
    fb:Add("propGold",  SphereGeometry(0.072, 12, 8):Scale(1.0, 0.48, 1.0):Translate(-0.072, 0.054, -0.018))
    fb:Add("propMeat",  SphereGeometry(0.020, 8, 6):Translate(-0.095, 0.072, 0.0))
    fb:Add("propGreen", SphereGeometry(0.015, 8, 6):Translate(-0.056, 0.074, -0.015))
    -- 盘前两串立体焦香烤串（竹签 + 3 块烤肉粒）
    for _, sz in ipairs({ 0.058, 0.092 }) do
        fb:Add("propStick", CylinderGeometry(0.0035, 0.0035, 0.21, 6)
            :ApplyQuaternion(QZ(90)):Translate(-0.03, 0.032, sz))
        for _, mx in ipairs({ -0.09, -0.04, 0.01 }) do
            fb:Add("propMeat", ChamferBoxGeometry(0.036, 0.020, 0.024, 0.006):Translate(mx, 0.034, sz))
        end
    end
    -- 右侧冰镇扎啤杯
    fb:Add("propGlass", CylinderGeometry(0.030, 0.026, 0.094, 12):Translate(0.108, 0.066, -0.01))
    fb:Add("propBeer",  CylinderGeometry(0.025, 0.022, 0.070, 12):Translate(0.108, 0.056, -0.01))
    AttachOutlined(foodNode, fb)
    foodNode:SetDeepEnabled(false)

    -- 2. 油污脏餐盘摞
    local dirtyNode = anchor:CreateChild("CarryDirtyTray")
    local db = PropBuilder.new()
    db:Add("propWood", ChamferBoxGeometry(0.36, 0.016, 0.26, 0.004):Translate(0, 0.008, 0))
    for i = 0, 1 do
        local py = 0.024 + i * 0.026
        db:Add("propPorc",  CylinderGeometry(0.104, 0.076, 0.018, 18):Translate(-0.022, py, 0))
        db:Add("propDirty", CylinderGeometry(0.056, 0.048, 0.005, 12):Translate(-0.014, py + 0.010, 0.01))
    end
    db:Add("propGlass", CylinderGeometry(0.028, 0.024, 0.082, 12):Translate(0.105, 0.056, -0.02))
    AttachOutlined(dirtyNode, db)
    dirtyNode:SetDeepEnabled(false)

    -- 3. 调酒师圆形木托酒盘 + 精酿扎啤 + 宝石红酒杯
    local drinkNode = anchor:CreateChild("CarryDrinkTray")
    local kb = PropBuilder.new()
    kb:Add("propWood",  CylinderGeometry(0.158, 0.152, 0.016, 20):Translate(0, 0.008, 0))
    kb:Add("propGlass", CylinderGeometry(0.034, 0.028, 0.120, 14):Translate(-0.042, 0.076, 0))
    kb:Add("propBeer",  CylinderGeometry(0.029, 0.024, 0.088, 14):Translate(-0.042, 0.064, 0))
    kb:Add("propGlass", CylinderGeometry(0.030, 0.017, 0.068, 14):Translate(0.050, 0.108, 0.01))
    kb:Add("propWine",  CylinderGeometry(0.026, 0.015, 0.042, 14):Translate(0.050, 0.100, 0.01))
    kb:Add("propGlass", CylinderGeometry(0.005, 0.005, 0.064, 8):Translate(0.050, 0.048, 0.01))
    AttachOutlined(drinkNode, kb)
    drinkNode:SetDeepEnabled(false)

    return foodNode, dirtyNode, drinkNode
end

--- 创建一套全新的高定级 3D 全骨骼关节员工角色
---@param parent Node
---@param id "runner"|"busser"|"bartender"
---@return StaffRig
function StaffModels.Create(parent, id)
    EnsureMaterials()
    local root = parent:CreateChild("StaffRig_" .. id)

    -- 髋部高度 HIP_Y = 0.63m（精确匹配腿长 0.28 + 0.27 + 0.08 = 0.63m，脚底严丝合缝贴地！）
    local hips = root:CreateChild("Hips")
    hips.position = Vector3(0, HIP_Y, 0)

    local torso = hips:CreateChild("Torso")
    torso.position = Vector3(0, 0.04, 0)
    BuildTorso(torso, id)

    local head = torso:CreateChild("Head")
    head.position = Vector3(0, 0.515, 0)
    BuildHead(head, id)

    -- 收紧肩宽让体态纤巧柔和，且双手自然前伸时稳稳落进 0.38m 托盘底边！
    local shoulderX = (id == "busser") and 0.162 or 0.142
    local lArm = torso:CreateChild("LArm")
    lArm.position = Vector3(-shoulderX, 0.335, 0)
    local lForearm = lArm:CreateChild("LForearm")
    lForearm.position = Vector3(0, -0.22, 0)
    BuildArm(lArm, lForearm, id)

    local rArm = torso:CreateChild("RArm")
    rArm.position = Vector3(shoulderX, 0.335, 0)
    local rForearm = rArm:CreateChild("RForearm")
    rForearm.position = Vector3(0, -0.22, 0)
    BuildArm(rArm, rForearm, id)

    local hipX = (id == "busser") and 0.078 or 0.068
    local lThigh = hips:CreateChild("LThigh")
    lThigh.position = Vector3(-hipX, 0, 0)
    local lShin = lThigh:CreateChild("LShin")
    lShin.position = Vector3(0, -0.28, 0)
    BuildLeg(lThigh, lShin, id)

    local rThigh = hips:CreateChild("RThigh")
    rThigh.position = Vector3(hipX, 0, 0)
    local rShin = rThigh:CreateChild("RShin")
    rShin.position = Vector3(0, -0.28, 0)
    BuildLeg(rThigh, rShin, id)

    -- 胸前双手托盘挂点（与屈肘 90° 双掌心精确吻合！）
    local trayAnchor = torso:CreateChild("TrayAnchor")
    trayAnchor.position = Vector3(0, 0.165, 0.305)
    local trayFood, trayDirty, trayDrink = BuildHandTrays(trayAnchor)

    -- 阿强专属：左手稳托油污瓷盘 + 右手黄绿双层菜瓜布海绵 + 灵动洗洁精泡泡
    local washPlateNode = lForearm:CreateChild("WashPlateProp")
    washPlateNode.position = Vector3(0.055, -0.205, 0.045)
    washPlateNode.rotation = QX(76)
    do
        local wp = PropBuilder.new()
        wp:Add("propPorc",  CylinderGeometry(0.112, 0.084, 0.018, 18))
        wp:Add("propDirty", CylinderGeometry(0.052, 0.044, 0.004, 12):Translate(0, 0.011, 0))
        AttachOutlined(washPlateNode, wp)
        washPlateNode:SetDeepEnabled(false)
    end
    local washFoamNode = washPlateNode:CreateChild("WashFoamProp")
    do
        local fm = PropBuilder.new()
        fm:Add("propFoam", SphereGeometry(0.022, 8, 6):Translate(-0.04, 0.022, 0.02))
        fm:Add("propFoam", SphereGeometry(0.016, 8, 6):Translate( 0.03, 0.025, -0.02))
        fm:Add("propFoam", SphereGeometry(0.013, 8, 6):Translate( 0.00, 0.028, 0.04))
        PropBuilder.Attach(washFoamNode, fm:Build(), mats_)
        washFoamNode:SetDeepEnabled(false)
    end
    local washSpongeNode = rForearm:CreateChild("WashSpongeProp")
    washSpongeNode.position = Vector3(-0.025, -0.205, 0.030)
    do
        local ws = PropBuilder.new()
        ws:Add("propSponge", ChamferBoxGeometry(0.068, 0.026, 0.090, 0.008))
        ws:Add("propGreen",  ChamferBoxGeometry(0.070, 0.012, 0.092, 0.004):Translate(0, -0.016, 0))
        AttachOutlined(washSpongeNode, ws)
        washSpongeNode:SetDeepEnabled(false)
    end

    -- 小柚专属：胸前双手共同抱握的银亮不锈钢调酒雪克杯（挂在胸前 shakerAnchor，左右手一上一下完美抱紧！）
    local shakerAnchor = torso:CreateChild("ShakerAnchor")
    shakerAnchor.position = Vector3(0.02, 0.255, 0.275)
    local shakerNode = shakerAnchor:CreateChild("ShakerProp")
    do
        local sk = PropBuilder.new()
        sk:Add("propSteel", CylinderGeometry(0.040, 0.030, 0.148, 16):Translate(0, 0.0, 0))
        sk:Add("propSteel", CylinderGeometry(0.026, 0.040, 0.046, 16):Translate(0, 0.096, 0))
        sk:Add("propSteel", CylinderGeometry(0.020, 0.024, 0.026, 14):Translate(0, 0.130, 0))
        AttachOutlined(shakerNode, sk)
        shakerNode:SetDeepEnabled(false)
    end

    local totalH = (id == "busser") and 1.48 or ((id == "bartender") and 1.44 or 1.46)
    return {
        id = id,
        root = root,
        hips = hips,
        torso = torso,
        head = head,
        lArm = lArm,
        lForearm = lForearm,
        rArm = rArm,
        rForearm = rForearm,
        lThigh = lThigh,
        lShin = lShin,
        rThigh = rThigh,
        rShin = rShin,
        trayAnchor = trayAnchor,
        trayFood = trayFood,
        trayDirty = trayDirty,
        trayDrink = trayDrink,
        washPlateNode = washPlateNode,
        washSpongeNode = washSpongeNode,
        washFoamNode = washFoamNode,
        shakerAnchor = shakerAnchor,
        shakerNode = shakerNode,
        height = totalH,
        poseBlend = { carry = 0.0, bow = 0.0, wash = 0.0, shake = 0.0 },
    }
end

--- 每帧按角色坐标、朝向、动作模式平滑驱动全身骨骼关节动画与手持道具
---@param rig StaffRig
---@param opts { visible: boolean, x: number, y: number, z: number, yawDeg: number, walkPhase: number, walkAmt: number, mode: "idle"|"walk"|"carry"|"place"|"wash"|"shake", carryKind: "none"|"food"|"dirty"|"drink", clock: number, dt: number }
function StaffModels.UpdatePose(rig, opts)
    if rig == nil or rig.root == nil then
        return
    end
    if not opts.visible then
        rig.root:SetDeepEnabled(false)
        return
    end
    rig.root:SetEnabled(true)
    rig.hips:SetEnabled(true)
    rig.torso:SetEnabled(true)
    rig.head:SetDeepEnabled(true)
    rig.lArm:SetEnabled(true); rig.lForearm:SetEnabled(true)
    rig.rArm:SetEnabled(true); rig.rForearm:SetEnabled(true)
    rig.lThigh:SetDeepEnabled(true); rig.rThigh:SetDeepEnabled(true)
    rig.trayAnchor:SetEnabled(true)
    rig.shakerAnchor:SetEnabled(true)

    local function EnableBodyMeshes(node)
        local cs = node:GetChildren()
        if cs == nil then return end
        for i = 1, #cs do
            local n = cs[i]
            if n ~= rig.lForearm and n ~= rig.rForearm and n ~= rig.trayAnchor
                and n ~= rig.shakerAnchor and n ~= rig.washPlateNode and n ~= rig.washSpongeNode
                and n ~= rig.shakerNode and n ~= rig.head and n ~= rig.lArm and n ~= rig.rArm
                and n ~= rig.torso and n ~= rig.lThigh and n ~= rig.rThigh then
                n:SetDeepEnabled(true)
            end
        end
    end
    EnableBodyMeshes(rig.torso)
    EnableBodyMeshes(rig.lArm); EnableBodyMeshes(rig.lForearm)
    EnableBodyMeshes(rig.rArm); EnableBodyMeshes(rig.rForearm)

    local dt = math.min(0.05, opts.dt or 0.016)
    local t = opts.clock or 0.0
    local wAmt = math.max(0.0, math.min(1.0, opts.walkAmt or 0.0))
    local wp = opts.walkPhase or 0.0
    local mode = opts.mode or "idle"

    local k = math.min(1.0, dt * 10.0)
    local wantCarry = (mode == "carry" or mode == "place" or opts.carryKind ~= "none") and 1.0 or 0.0
    local wantBow = (mode == "place") and 1.0 or 0.0
    local wantWash = (mode == "wash") and 1.0 or 0.0
    local wantShake = (mode == "shake") and 1.0 or 0.0
    rig.poseBlend.carry = Lerp(rig.poseBlend.carry, wantCarry, k)
    rig.poseBlend.bow = Lerp(rig.poseBlend.bow, wantBow, k)
    rig.poseBlend.wash = Lerp(rig.poseBlend.wash, wantWash, k)
    rig.poseBlend.shake = Lerp(rig.poseBlend.shake, wantShake, k)

    local bCarry = rig.poseBlend.carry
    local bBow = rig.poseBlend.bow
    local bWash = rig.poseBlend.wash
    local bShake = rig.poseBlend.shake

    -- 1. 根节点坐标与前向朝向（+Z 朝前）
    rig.root.position = Vector3(opts.x, opts.y, opts.z)
    rig.root.rotation = QY(opts.yawDeg)

    -- 2. 迈步双腿动画（轻快有弹性）
    local legSwing = math.sin(wp) * 30.0 * wAmt
    local lKnee = math.max(0.0, math.sin(wp + 0.55)) * 32.0 * wAmt
    local rKnee = math.max(0.0, math.sin(wp + math.pi + 0.55)) * 32.0 * wAmt
    rig.lThigh.rotation = QX(-legSwing)
    rig.lShin.rotation = QX(lKnee)
    rig.rThigh.rotation = QX(legSwing)
    rig.rShin.rotation = QX(rKnee)

    -- 3. 髋部步态起伏 + 待命呼吸
    local walkBob = math.abs(math.sin(wp)) * 0.022 * wAmt
    local idleBreath = math.sin(t * 2.4 + rig.height * 3.0) * 0.005 * (1.0 - wAmt)
    rig.hips.position = Vector3(0, HIP_Y + walkBob + idleBreath, 0)
    rig.hips.rotation = QZ(math.sin(wp) * 2.2 * wAmt)

    -- 4. 躯干微倾与动作跟随
    local torsoPitch = 5.0 * wAmt + 16.0 * bBow + 16.0 * bWash + math.sin(t * 9.0) * 3.5 * bShake
    local torsoYaw = -math.sin(wp) * 5.0 * wAmt * (1.0 - bCarry * 0.72) + math.sin(t * 7.5) * 8.0 * bShake
    rig.torso.rotation = QX(torsoPitch) * QY(torsoYaw)

    -- 5. 头部环顾 / 专注低头看盘 / 俏皮微歪头
    local headYaw = math.sin(t * 0.9 + rig.height) * 14.0 * (1.0 - wAmt) * (1.0 - bWash) * (1.0 - bShake)
    local headPitch = 10.0 * bWash + 7.0 * bBow + math.sin(t * 1.8) * 2.2
    local headRoll = math.sin(t * 7.5) * 5.0 * bShake
    rig.head.rotation = QX(headPitch) * QY(headYaw) * QZ(headRoll)

    -- 6. 双臂关节合成（精准数学解，手掌严丝合缝贴合每一件 3D 道具！）
    local baseLShX = legSwing * 0.88
    local baseRShX = -legSwing * 0.88
    local baseLElbX = -math.max(0.0, -legSwing) * 0.45 - 8.0
    local baseRElbX = -math.max(0.0, legSwing) * 0.45 - 8.0
    local baseLShZ, baseRShZ = -4.0, 4.0

    -- 传菜端盘：双臂微内收 6° 屈肘 90°，左右小手掌心在 x=±0.135 处牢牢托住 0.38m 宽托盘底面两侧！
    local carryLShX = -24.0 - 18.0 * bBow + math.sin(wp * 2.0) * 1.6 * wAmt
    local carryRShX = -24.0 - 18.0 * bBow + math.sin(wp * 2.0) * 1.6 * wAmt
    local carryLElbX = -72.0 + 20.0 * bBow
    local carryRElbX = -72.0 + 20.0 * bBow
    local carryLShZ, carryRShZ = 5.0, -5.0

    -- 水槽洗盘：左手稳定托起斜瓷盘，右手戴黄手套握菜瓜布海绵绕盘心高速画圈搓洗！
    local scrubX = math.sin(t * 12.0) * 16.0
    local scrubZ = math.cos(t * 12.0) * 14.0
    local washLShX, washLElbX, washLShZ = -46.0, -54.0, 16.0
    local washRShX = -50.0 + scrubX * 0.55
    local washRElbX = -58.0 + scrubX * 0.45
    local washRShZ = -22.0 + scrubZ

    -- 吧台花式摇酒：左右双臂同时向胸中线内收，一上一下共同抱握不锈钢雪克杯斜向高频摇晃！
    local shakeOsc = math.sin(t * 14.0)
    local shLShX = -54.0 + shakeOsc * 16.0
    local shLElbX = -68.0 - shakeOsc * 10.0
    local shLShZ = 28.0
    local shRShX = -72.0 + shakeOsc * 16.0
    local shRElbX = -64.0 - shakeOsc * 10.0
    local shRShZ = -26.0

    local lShX = Lerp(baseLShX, carryLShX, bCarry)
    local rShX = Lerp(baseRShX, carryRShX, bCarry)
    local lElbX = Lerp(baseLElbX, carryLElbX, bCarry)
    local rElbX = Lerp(baseRElbX, carryRElbX, bCarry)
    local lShZ = Lerp(baseLShZ, carryLShZ, bCarry)
    local rShZ = Lerp(baseRShZ, carryRShZ, bCarry)

    lShX = Lerp(lShX, washLShX, bWash); lElbX = Lerp(lElbX, washLElbX, bWash); lShZ = Lerp(lShZ, washLShZ, bWash)
    rShX = Lerp(rShX, washRShX, bWash); rElbX = Lerp(rElbX, washRElbX, bWash); rShZ = Lerp(rShZ, washRShZ, bWash)

    lShX = Lerp(lShX, shLShX, bShake); lElbX = Lerp(lElbX, shLElbX, bShake); lShZ = Lerp(lShZ, shLShZ, bShake)
    rShX = Lerp(rShX, shRShX, bShake); rElbX = Lerp(rElbX, shRElbX, bShake); rShZ = Lerp(rShZ, shRShZ, bShake)

    rig.lArm.rotation = QX(lShX) * QZ(lShZ)
    rig.lForearm.rotation = QX(lElbX)
    rig.rArm.rotation = QX(rShX) * QZ(rShZ)
    rig.rForearm.rotation = QX(rElbX)

    -- 7. 托盘精准跟随双手掌心，鞠躬放盘时自然前送并自动抵消躯干前倾保持水平不洒酒！
    local trayZ = 0.295 + 0.088 * bBow
    local trayY = 0.168 - 0.028 * bBow + math.sin(wp * 2.0) * 0.004 * wAmt
    rig.trayAnchor.position = Vector3(0.0, trayY, trayZ)
    rig.trayAnchor.rotation = QX(-torsoPitch * 0.78)

    -- 8. 雪克杯精准位于双手抱握中心并随节拍斜向甩动！
    rig.shakerAnchor.position = Vector3(0.01 + shakeOsc * 0.016, 0.265 + shakeOsc * 0.042, 0.275 + shakeOsc * 0.022)
    rig.shakerAnchor.rotation = QZ(-26.0 + shakeOsc * 12.0) * QX(20.0 + shakeOsc * 16.0)

    -- 9. 洗盘泡沫旋转脉动
    if bWash > 0.35 then
        rig.washFoamNode.rotation = QY(t * 160.0)
    end

    local ck = opts.carryKind or "none"
    rig.trayFood:SetDeepEnabled(ck == "food")
    rig.trayDirty:SetDeepEnabled(ck == "dirty")
    rig.trayDrink:SetDeepEnabled(ck == "drink")
    rig.washPlateNode:SetDeepEnabled(bWash > 0.35)
    rig.washFoamNode:SetDeepEnabled(bWash > 0.35)
    rig.washSpongeNode:SetDeepEnabled(bWash > 0.35)
    rig.shakerNode:SetDeepEnabled(bShake > 0.35)
end

return StaffModels
