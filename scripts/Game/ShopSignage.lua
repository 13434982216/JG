-- Game/ShopSignage.lua
-- 全店统一品牌视觉识别系统（VI：主门头灯箱 + 圆形炭火月夜品牌 Logo + 屋顶地标大招牌 + 楼层竖条霓虹侧招）：
--   · 所有 3D 招牌共用一张 2048×2048 高清 DecalAtlas + 精准控辉度 NeonDecal.shader（深绯红灯箱底沉稳不糊，
--     香槟金字与火焰微泛电影级 Bloom 柔光）；
--   · 导出 DrawBrandLogo(vg, cx, cy, R, withText, fontBold) 供 3D 圆形霓虹 Logo 灯箱与 2D 首页店招 UI 共同复用，
--     保证全游戏品牌 Logo 100% 统一精致。
local DecalAtlas = require("urhox-libs/Rendering/DecalAtlas")

local ShopSignage = {}

---@type DecalAtlas|nil
local atlas_
---@type Material|nil
local neonMat_
---@type Material|nil
local logoNeonMat_

--- 绘制四角复古金线回字/菱形角饰
---@param vg NVGContextWrapper
---@param x number
---@param y number
---@param w number
---@param h number
---@param arm number
---@param col any
local function DrawCornerOrnaments(vg, x, y, w, h, arm, col)
    local corners = {
        { x,     y,      1,  1 },
        { x + w, y,     -1,  1 },
        { x,     y + h,  1, -1 },
        { x + w, y + h, -1, -1 },
    }
    nvgStrokeColor(vg, col)
    nvgStrokeWidth(vg, 3.0)
    for _, c in ipairs(corners) do
        local cx, cy, dx, dy = c[1], c[2], c[3], c[4]
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy + dy * arm)
        nvgLineTo(vg, cx, cy)
        nvgLineTo(vg, cx + dx * arm, cy)
        nvgStroke(vg)
        -- 内角小菱形点缀
        local rx, ry = cx + dx * (arm * 0.48), cy + dy * (arm * 0.48)
        local d = arm * 0.22
        nvgBeginPath(vg)
        nvgMoveTo(vg, rx, ry - d)
        nvgLineTo(vg, rx + d, ry)
        nvgLineTo(vg, rx, ry + d)
        nvgLineTo(vg, rx - d, ry)
        nvgClosePath(vg)
        nvgFillColor(vg, col)
        nvgFill(vg)
    end
end

--- 绘制一串精致斜放烤肉串（带竹签、焦糖烤肉块、翠绿青椒/葱段与高光）
---@param vg NVGContextWrapper
---@param cx number
---@param cy number
---@param scale number
---@param angleRad number
local function DrawSkewerIcon(vg, cx, cy, scale, angleRad)
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, angleRad)
    nvgScale(vg, scale, scale)

    -- 暖金竹签主体 + 尖端
    nvgBeginPath(vg)
    nvgMoveTo(vg, -96, 0)
    nvgLineTo(vg, 94, 0)
    nvgStrokeColor(vg, nvgRGBA(246, 212, 134, 255))
    nvgStrokeWidth(vg, 6.5)
    nvgLineCap(vg, NVG_ROUND)
    nvgStroke(vg)

    -- 左侧把手金属环饰
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -104, -5.5, 22, 11, 5)
    nvgFillColor(vg, nvgRGBA(255, 228, 152, 255))
    nvgFill(vg)

    -- 穿在签上的烤物：焦香肉块 ×3 + 绿椒/葱段 ×2 交替排列
    local pieces = {
        { x = -48, w = 28, h = 24, r = 9,  c1 = nvgRGBA(242, 132, 52, 255), c2 = nvgRGBA(168, 48, 22, 255) },
        { x = -18, w = 18, h = 20, r = 6,  c1 = nvgRGBA(116, 210, 96, 255), c2 = nvgRGBA(46, 128, 52, 255) },
        { x =  10, w = 30, h = 26, r = 10, c1 = nvgRGBA(252, 152, 58, 255), c2 = nvgRGBA(178, 54, 22, 255) },
        { x =  40, w = 17, h = 20, r = 6,  c1 = nvgRGBA(255, 214, 96, 255), c2 = nvgRGBA(206, 128, 32, 255) },
        { x =  64, w = 24, h = 22, r = 8,  c1 = nvgRGBA(238, 122, 48, 255), c2 = nvgRGBA(158, 44, 22, 255) },
    }
    for _, p in ipairs(pieces) do
        local g = nvgLinearGradient(vg, p.x, -p.h * 0.5, p.x, p.h * 0.5, p.c1, p.c2)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, p.x - p.w * 0.5, -p.h * 0.5, p.w, p.h, p.r)
        nvgFillPaint(vg, g)
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(58, 18, 14, 220))
        nvgStrokeWidth(vg, 2.6)
        nvgStroke(vg)
        -- 烤肉焦亮高光点
        nvgBeginPath(vg)
        nvgEllipse(vg, p.x - p.w * 0.14, -p.h * 0.22, p.w * 0.22, p.h * 0.13)
        nvgFillColor(vg, nvgRGBA(255, 244, 206, 185))
        nvgFill(vg)
    end

    nvgRestore(vg)
end

--- 绘制全店统一的高颜值矢量品牌徽章 Logo：「雨夜弦月 × 炭火盆三层焰 × 交叉炙烤双串」
--- 同时用于 3D 门头圆形霓虹 Logo 灯箱与 2D 首页左上角看板！
---@param vg NVGContextWrapper
---@param cx number 圆心 X
---@param cy number 圆心 Y
---@param R number 外半径
---@param withText? boolean 是否绘制底部复古红金缎带与品牌文字（小尺寸 2D 图标可传 false 更精致）
---@param fontBold? string 字体名（DecalAtlas 内用 "bold"，UI 内用 "sans"）
---@param styleOrPink? string|boolean "classic_red" | "sakura_pink" | "christmas_wonder"（兼容旧 boolean）
function ShopSignage.DrawBrandLogo(vg, cx, cy, R, withText, fontBold, styleOrPink)
    local style = "classic_red"
    if styleOrPink == true or styleOrPink == "sakura_pink" then
        style = "sakura_pink"
    elseif styleOrPink == "christmas_wonder" then
        style = "christmas_wonder"
    end
    local pinkMode = (style == "sakura_pink")
    local xmasMode = (style == "christmas_wonder")
    local s = R / 240.0
    local face = fontBold or "bold"

    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgScale(vg, s, s)

    -- 1. 外圈暖金/玫瑰金/圣诞金底盘 + 主题径向渐变圆底
    nvgBeginPath(vg)
    nvgCircle(vg, 0, 0, 238)
    nvgFillColor(vg, pinkMode and nvgRGBA(255, 194, 214, 255)
        or (xmasMode and nvgRGBA(255, 214, 96, 255) or nvgRGBA(232, 178, 76, 255)))
    nvgFill(vg)

    local bgGrad = pinkMode
        and nvgRadialGradient(vg, 0, 38, 20, 235,
            nvgRGBA(198, 66, 114, 255), nvgRGBA(72, 22, 58, 255))
        or (xmasMode
            and nvgRadialGradient(vg, 0, 38, 20, 235,
                nvgRGBA(24, 108, 56, 255), nvgRGBA(10, 44, 28, 255))
            or nvgRadialGradient(vg, 0, 38, 20, 235,
                nvgRGBA(112, 26, 30, 255), nvgRGBA(20, 24, 52, 255)))
    nvgBeginPath(vg)
    nvgCircle(vg, 0, 0, 224)
    nvgFillPaint(vg, bgGrad)
    nvgFill(vg)

    -- 2. 内圈双细金边/粉金徽章环 + 顶部雨夜弦月与微雨星芒（圣诞模式换成漫天洁白雪点 + 冬青红果！）
    nvgBeginPath(vg)
    nvgCircle(vg, 0, 0, 208)
    nvgStrokeColor(vg, pinkMode and nvgRGBA(255, 220, 234, 245)
        or (xmasMode and nvgRGBA(255, 222, 120, 248) or nvgRGBA(248, 202, 102, 235)))
    nvgStrokeWidth(vg, 4.2)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgCircle(vg, 0, 0, 196)
    nvgStrokeColor(vg, pinkMode and nvgRGBA(255, 186, 214, 150)
        or (xmasMode and nvgRGBA(228, 52, 58, 185) or nvgRGBA(248, 202, 102, 110)))
    nvgStrokeWidth(vg, xmasMode and 2.4 or 1.8)
    nvgStroke(vg)

    if xmasMode then
        -- 圣诞专属雪花点点与顶部三颗亮红冬青浆果
        local flakes = {
            { -142, -96, 6 }, { -114, -142, 4.5 }, { 126, -112, 5.5 },
            { 152, -62, 4.5 }, { -156, -34, 4.0 }, { 144, -10, 5.0 },
        }
        for _, fl in ipairs(flakes) do
            nvgBeginPath(vg)
            nvgCircle(vg, fl[1], fl[2], fl[3])
            nvgFillColor(vg, nvgRGBA(248, 252, 255, 220))
            nvgFill(vg)
        end
        for _, bx in ipairs({ -16, 0, 16 }) do
            nvgBeginPath(vg)
            nvgCircle(vg, bx, -172 + (bx == 0 and -6 or 4), 8.5)
            nvgFillColor(vg, nvgRGBA(236, 42, 48, 255))
            nvgFill(vg)
        end
    else
        -- 轻柔雨夜斜雨丝点缀（背景氛围）
        nvgStrokeColor(vg, nvgRGBA(172, 206, 255, 95))
        nvgStrokeWidth(vg, 3.0)
        nvgLineCap(vg, NVG_ROUND)
        local streaks = {
            { -136, -110, -148, -64 },
            { -104, -144, -112, -110 },
            {  122, -118,  112, -78 },
            {  152,  -78,  144, -46 },
        }
        for _, st in ipairs(streaks) do
            nvgBeginPath(vg)
            nvgMoveTo(vg, st[1], st[2])
            nvgLineTo(vg, st[3], st[4])
            nvgStroke(vg)
        end
    end

    -- 顶部一弯精致奶油金新月
    nvgBeginPath(vg)
    nvgCircle(vg, -68, -132, 24)
    nvgFillColor(vg, pinkMode and nvgRGBA(255, 236, 242, 255) or nvgRGBA(255, 224, 126, 255))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, -56, -138, 21)
    nvgFillColor(vg, pinkMode and nvgRGBA(98, 32, 72, 255)
        or (xmasMode and nvgRGBA(14, 58, 34, 255) or nvgRGBA(26, 24, 50, 255)))
    nvgFill(vg)

    -- 星星点缀（右上角两颗四芒星 + 左右两枚金点）
    ---@param sx number
    ---@param sy number
    ---@param sr number
    local function DrawStar4(sx, sy, sr)
        nvgBeginPath(vg)
        nvgMoveTo(vg, sx, sy - sr)
        nvgQuadTo(vg, sx, sy, sx + sr, sy)
        nvgQuadTo(vg, sx, sy, sx, sy + sr)
        nvgQuadTo(vg, sx, sy, sx - sr, sy)
        nvgQuadTo(vg, sx, sy, sx, sy - sr)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(255, 232, 152, 245))
        nvgFill(vg)
    end
    DrawStar4(76, -136, 15)
    DrawStar4(104, -108, 9)
    DrawStar4(-104, -92, 8)

    -- 3. 底部复古炭炉碗与红热炭粒（托住上方火焰）
    local bowlY = withText and 38 or 56
    nvgBeginPath(vg)
    nvgMoveTo(vg, -102, bowlY)
    nvgBezierTo(vg, -94, bowlY + 62, 94, bowlY + 62, 102, bowlY)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(36, 20, 24, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(242, 188, 86, 240))
    nvgStrokeWidth(vg, 5.0)
    nvgStroke(vg)
    -- 烤炉炉口金边 + 炽红木炭粒
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -112, bowlY - 9, 224, 15, 7)
    nvgFillColor(vg, nvgRGBA(242, 188, 86, 255))
    nvgFill(vg)
    for _, cxEmber in ipairs({ -66, -34, 0, 34, 66 }) do
        nvgBeginPath(vg)
        nvgEllipse(vg, cxEmber, bowlY - 12, 22, 11)
        nvgFillColor(vg, nvgRGBA(255, 92, 34, 240))
        nvgFill(vg)
    end

    -- 4. 核心三层跃动炭火火焰（外层朱红 → 中层炙金橙 → 内核奶油白金）
    local fy = bowlY - 12
    -- 外焰
    local flameOuter = nvgLinearGradient(vg, 0, fy - 155, 0, fy,
        nvgRGBA(255, 110, 36, 255), nvgRGBA(218, 34, 28, 255))
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, fy - 158)
    nvgBezierTo(vg, 46, fy - 108, 92, fy - 54, 76, fy)
    nvgLineTo(vg, -76, fy)
    nvgBezierTo(vg, -94, fy - 52, -48, fy - 110, 0, fy - 158)
    nvgClosePath(vg)
    nvgFillPaint(vg, flameOuter)
    nvgFill(vg)
    -- 两侧跳动小火舌
    nvgBeginPath(vg)
    nvgMoveTo(vg, -68, fy - 86)
    nvgBezierTo(vg, -42, fy - 56, -42, fy - 20, -56, fy)
    nvgLineTo(vg, -86, fy)
    nvgBezierTo(vg, -96, fy - 36, -86, fy - 66, -68, fy - 86)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(238, 68, 30, 245))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, 68, fy - 82)
    nvgBezierTo(vg, 88, fy - 60, 96, fy - 32, 84, fy)
    nvgLineTo(vg, 54, fy)
    nvgBezierTo(vg, 42, fy - 24, 46, fy - 54, 68, fy - 82)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(238, 68, 30, 245))
    nvgFill(vg)
    -- 中焰（明橙金）
    local flameMid = nvgLinearGradient(vg, 0, fy - 116, 0, fy,
        nvgRGBA(255, 224, 96, 255), nvgRGBA(255, 134, 34, 255))
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, fy - 116)
    nvgBezierTo(vg, 34, fy - 76, 56, fy - 36, 46, fy)
    nvgLineTo(vg, -46, fy)
    nvgBezierTo(vg, -58, fy - 38, -34, fy - 78, 0, fy - 116)
    nvgClosePath(vg)
    nvgFillPaint(vg, flameMid)
    nvgFill(vg)
    -- 内芯（温润奶油白）
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, fy - 66)
    nvgBezierTo(vg, 18, fy - 42, 26, fy - 18, 20, fy)
    nvgLineTo(vg, -20, fy)
    nvgBezierTo(vg, -26, fy - 18, -18, fy - 42, 0, fy - 66)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 246, 206, 250))
    nvgFill(vg)

    -- 5. 一对交叉炙烤黄金烤串（标志性烧烤图腾，斜角 X 交叉）
    local skY = fy - 48
    DrawSkewerIcon(vg, 0, skY, 1.05, math.rad(-28))
    DrawSkewerIcon(vg, 0, skY, 1.05, math.rad(28))

    -- 6. 底部复古红金/樱粉金/圣诞红金缎带与中文品牌名（3D 门头大 Logo 显示）
    if withText then
        local ribY = 82
        nvgBeginPath(vg)
        nvgRoundedRect(vg, -186, ribY, 372, 62, 16)
        nvgFillColor(vg, pinkMode and nvgRGBA(214, 72, 126, 255)
            or (xmasMode and nvgRGBA(188, 26, 34, 255) or nvgRGBA(126, 20, 26, 255)))
        nvgFill(vg)
        nvgStrokeColor(vg, pinkMode and nvgRGBA(255, 228, 238, 255) or nvgRGBA(252, 208, 108, 255))
        nvgStrokeWidth(vg, 4.5)
        nvgStroke(vg)

        nvgFontFace(vg, face)
        nvgTextAlign(vg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
        nvgFontSize(vg, 44)
        nvgTextLetterSpacing(vg, 5)
        nvgFillColor(vg, pinkMode and nvgRGBA(255, 248, 252, 255) or nvgRGBA(255, 244, 212, 255))
        nvgText(vg, 0, ribY + 32, pinkMode and "樱夜 · 炭火" or (xmasMode and "圣诞 · 炭火" or "雨夜 · 炭火"), nil)

        nvgFontSize(vg, 22)
        nvgTextLetterSpacing(vg, 4)
        nvgFillColor(vg, pinkMode and nvgRGBA(255, 220, 236, 245) or nvgRGBA(248, 206, 118, 245))
        nvgText(vg, 0, 170, pinkMode and "SAKURA BBQ" or (xmasMode and "MERRY XMAS" or "BBQ & BAR"), nil)
    end

    nvgRestore(vg)
end

--- 绘制 1F 门头主灯箱（经典复古红 / 樱花甜梦粉红 / 圣诞冬日童话 三套系）
---@param vg NVGContextWrapper
---@param rawW integer
---@param rawH integer
---@param style string "classic_red" | "sakura_pink" | "christmas_wonder"
local function DrawMainSignStyled(vg, rawW, rawH, style)
    local pinkMode = (style == "sakura_pink")
    local xmasMode = (style == "christmas_wonder")
    local w, h = 1400, 210
    nvgSave(vg)
    nvgScale(vg, rawW / w, rawH / h)

    local bg = pinkMode
        and nvgRadialGradient(vg, w * 0.48, h * 0.50, 80, w * 0.62,
            nvgRGBA(212, 78, 130, 255), nvgRGBA(118, 32, 72, 255))
        or (xmasMode
            and nvgRadialGradient(vg, w * 0.48, h * 0.50, 80, w * 0.62,
                nvgRGBA(24, 106, 52, 255), nvgRGBA(10, 48, 26, 255))
            or nvgRadialGradient(vg, w * 0.48, h * 0.50, 80, w * 0.62,
                nvgRGBA(146, 24, 30, 255), nvgRGBA(68, 11, 18, 255)))
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, w, h)
    nvgFillPaint(vg, bg)
    nvgFill(vg)

    local topSheen = nvgLinearGradient(vg, 0, 0, 0, 36,
        pinkMode and nvgRGBA(255, 220, 236, 48)
            or (xmasMode and nvgRGBA(255, 244, 198, 46) or nvgRGBA(255, 196, 132, 34)),
        nvgRGBA(255, 220, 236, 0))
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, w, 36)
    nvgFillPaint(vg, topSheen)
    nvgFill(vg)

    local goldBright = pinkMode and nvgRGBA(255, 232, 242, 255)
        or (xmasMode and nvgRGBA(255, 220, 106, 255) or nvgRGBA(252, 206, 102, 255))
    local goldSoft   = pinkMode and nvgRGBA(255, 192, 218, 195)
        or (xmasMode and nvgRGBA(228, 56, 62, 215) or nvgRGBA(232, 170, 74, 175))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, 12, 12, w - 24, h - 24, 10)
    nvgStrokeColor(vg, goldBright)
    nvgStrokeWidth(vg, 4.5)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgRoundedRect(vg, 22, 22, w - 44, h - 44, 6)
    nvgStrokeColor(vg, goldSoft)
    nvgStrokeWidth(vg, xmasMode and 2.8 or 2.0)
    nvgStroke(vg)

    DrawCornerOrnaments(vg, 28, 28, w - 56, h - 56, 22, goldBright)

    if xmasMode then
        -- 圣诞专属雪花星点洒在灯箱背景
        for _, sp in ipairs({
            { 255, 48, 5 }, { 320, 152, 4 }, { 1090, 44, 5.5 }, { 1132, 148, 4 }, { 690, 34, 4.5 },
        }) do
            nvgBeginPath(vg)
            nvgCircle(vg, sp[1], sp[2], sp[3])
            nvgFillColor(vg, nvgRGBA(255, 250, 238, 215))
            nvgFill(vg)
        end
    end

    -- 左侧复古小印章
    local sx, sy, sw, sh = 64, 42, 66, 126
    nvgBeginPath(vg)
    nvgRoundedRect(vg, sx, sy, sw, sh, 10)
    nvgFillColor(vg, pinkMode and nvgRGBA(236, 94, 148, 255)
        or (xmasMode and nvgRGBA(198, 28, 34, 255) or nvgRGBA(178, 30, 30, 255)))
    nvgFill(vg)
    nvgStrokeColor(vg, goldBright)
    nvgStrokeWidth(vg, 3.5)
    nvgStroke(vg)
    DecalAtlas.Text(vg, pinkMode and "樱" or (xmasMode and "圣" or "炭"), sx + sw * 0.5, sy + 36, { size = 44, color = nvgRGBA(255, 248, 244, 255) })
    DecalAtlas.Text(vg, pinkMode and "夜" or (xmasMode and "诞" or "火"), sx + sw * 0.5, sy + 90, { size = 44, color = nvgRGBA(255, 248, 244, 255) })

    local tagX = 166
    local tags = pinkMode and { "甜", "梦", "烧", "烤" }
        or (xmasMode and { "冬", "日", "童", "话" } or { "深", "夜", "食", "堂" })
    for i, ch in ipairs(tags) do
        DecalAtlas.Text(vg, ch, tagX, 48 + (i - 1) * 36, {
            size = 24, color = pinkMode and nvgRGBA(255, 226, 238, 245) or nvgRGBA(252, 218, 126, 245),
        })
    end
    nvgBeginPath(vg)
    nvgRect(vg, 202, 42, 2.5, h - 84)
    nvgFillColor(vg, goldBright)
    nvgFill(vg)

    -- 中央主店名
    local titleCX = w * 0.49
    local titleY = 88
    DecalAtlas.Text(vg, "雨 夜 烧 烤 酒 吧", titleCX + 5, titleY + 6, {
        size = 98, spacing = 14, color = pinkMode and nvgRGBA(68, 12, 42, 215)
            or (xmasMode and nvgRGBA(6, 26, 14, 225) or nvgRGBA(36, 6, 10, 220)),
    })
    DecalAtlas.Text(vg, "雨 夜 烧 烤 酒 吧", titleCX, titleY, {
        size = 102, spacing = 14, color = pinkMode and nvgRGBA(255, 134, 196, 130)
            or (xmasMode and nvgRGBA(255, 210, 88, 135) or nvgRGBA(255, 166, 54, 110)),
    })
    DecalAtlas.Text(vg, "雨 夜 烧 烤 酒 吧", titleCX, titleY, {
        size = 98, spacing = 14, color = pinkMode and nvgRGBA(255, 248, 252, 255)
            or (xmasMode and nvgRGBA(255, 250, 232, 255) or nvgRGBA(255, 246, 218, 255)),
    })

    local subY = 160
    DecalAtlas.Text(vg,
        pinkMode and "SAKURA NIGHT  ·  PINK BBQ & DREAM BAR"
            or (xmasMode and "MERRY CHRISTMAS  ·  WINTER BBQ & CRAFT BAR"
                or "RAINY NIGHT  ·  CHARCOAL BBQ & CRAFT BAR"),
        titleCX, subY, {
            size = 22, spacing = 5, font = "bold",
            color = pinkMode and nvgRGBA(255, 224, 238, 248) or nvgRGBA(255, 216, 114, 248),
        })
    nvgBeginPath(vg)
    nvgRect(vg, 224, subY - 1, 78, 2.5)
    nvgRect(vg, 1072, subY - 1, 78, 2.5)
    nvgFillColor(vg, goldBright)
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRect(vg, 1168, 42, 2.5, h - 84)
    nvgFillColor(vg, goldBright)
    nvgFill(vg)

    DrawSkewerIcon(vg, 1272, 74, 0.56, math.rad(-14))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, 1194, 118, 156, 36, 18)
    nvgFillColor(vg, pinkMode and nvgRGBA(92, 22, 58, 235)
        or (xmasMode and nvgRGBA(172, 24, 30, 245) or nvgRGBA(48, 10, 16, 235)))
    nvgFill(vg)
    nvgStrokeColor(vg, goldBright)
    nvgStrokeWidth(vg, 2.5)
    nvgStroke(vg)
    DecalAtlas.Text(vg, xmasMode and "XMAS SPECIAL" or "18:00 - 04:00", 1272, 136, {
        size = xmasMode and 17 or 20, spacing = 1,
        color = pinkMode and nvgRGBA(255, 238, 246, 255) or nvgRGBA(255, 242, 194, 255),
    })
    DecalAtlas.Text(vg,
        pinkMode and "樱夜微醺 · 甜梦现烤"
            or (xmasMode and "暖炉雪夜 · 圣诞欢聚" or "炭火现烤 · 微醺夜宵"),
        1272, 174, {
            size = 16, spacing = 1,
            color = pinkMode and nvgRGBA(255, 218, 236, 235) or nvgRGBA(248, 218, 144, 238),
        })

    nvgRestore(vg)
end

---@param vg NVGContextWrapper
---@param w integer
---@param h integer
local function DrawMainSign(vg, w, h)
    DrawMainSignStyled(vg, w, h, "classic_red")
end

---@param vg NVGContextWrapper
---@param w integer
---@param h integer
local function DrawMainSignPink(vg, w, h)
    DrawMainSignStyled(vg, w, h, "sakura_pink")
end

---@param vg NVGContextWrapper
---@param w integer
---@param h integer
local function DrawMainSignXmas(vg, w, h)
    DrawMainSignStyled(vg, w, h, "christmas_wonder")
end

--- 绘制顶层屋顶超大霓虹地标看板（经典复古红 / 樱花甜梦粉红 / 圣诞冬日童话 三套系）
---@param vg NVGContextWrapper
---@param rawW integer
---@param rawH integer
---@param style string
local function DrawRoofSignStyled(vg, rawW, rawH, style)
    local pinkMode = (style == "sakura_pink")
    local xmasMode = (style == "christmas_wonder")
    local w, h = 1520, 150
    nvgSave(vg)
    nvgScale(vg, rawW / w, rawH / h)

    local bg = pinkMode
        and nvgRadialGradient(vg, w * 0.5, h * 0.5, 60, w * 0.58,
            nvgRGBA(210, 74, 128, 255), nvgRGBA(108, 28, 68, 255))
        or (xmasMode
            and nvgRadialGradient(vg, w * 0.5, h * 0.5, 60, w * 0.58,
                nvgRGBA(24, 108, 54, 255), nvgRGBA(10, 46, 26, 255))
            or nvgRadialGradient(vg, w * 0.5, h * 0.5, 60, w * 0.58,
                nvgRGBA(140, 22, 28, 255), nvgRGBA(62, 10, 18, 255)))
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, w, h)
    nvgFillPaint(vg, bg)
    nvgFill(vg)

    local gold = pinkMode and nvgRGBA(255, 230, 242, 255)
        or (xmasMode and nvgRGBA(255, 222, 108, 255) or nvgRGBA(252, 208, 104, 255))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, 10, 10, w - 20, h - 20, 8)
    nvgStrokeColor(vg, gold)
    nvgStrokeWidth(vg, 4.0)
    nvgStroke(vg)

    local function DrawMiniLantern(lx, ly)
        nvgBeginPath(vg)
        nvgEllipse(vg, lx, ly, 26, 32)
        nvgFillColor(vg, pinkMode and nvgRGBA(255, 168, 208, 255)
            or (xmasMode and nvgRGBA(228, 38, 42, 255) or nvgRGBA(255, 114, 52, 255)))
        nvgFill(vg)
        nvgStrokeColor(vg, gold)
        nvgStrokeWidth(vg, 3.0)
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgRect(vg, lx - 14, ly - 38, 28, 8)
        nvgRect(vg, lx - 14, ly + 30, 28, 8)
        nvgFillColor(vg, pinkMode and nvgRGBA(72, 22, 48, 255) or nvgRGBA(36, 18, 16, 255))
        nvgFill(vg)
    end
    DrawMiniLantern(74, h * 0.5)
    DrawMiniLantern(w - 74, h * 0.5)

    DecalAtlas.Text(vg, pinkMode and "樱花夜馆" or (xmasMode and "圣诞暖炉" or "炭火现烤"),
        198, h * 0.36, { size = 30, spacing = 4, color = gold })
    DecalAtlas.Text(vg, pinkMode and "SAKURA" or (xmasMode and "MERRY XMAS" or "CHARCOAL"),
        198, h * 0.72, {
            size = 18, spacing = 3,
            color = pinkMode and nvgRGBA(255, 226, 240, 230) or nvgRGBA(252, 232, 180, 235),
        })

    DecalAtlas.Text(vg, pinkMode and "甜梦不打烊" or (xmasMode and "冬夜欢聚" or "雨夜不打烊"),
        w - 198, h * 0.36, { size = 30, spacing = 4, color = gold })
    DecalAtlas.Text(vg, xmasMode and "WINTER BAR" or "OPEN LATE", w - 198, h * 0.72, {
        size = 18, spacing = 3,
        color = pinkMode and nvgRGBA(255, 226, 240, 230) or nvgRGBA(252, 232, 180, 235),
    })

    nvgBeginPath(vg)
    nvgRect(vg, 304, 28, 3, h - 56)
    nvgRect(vg, w - 307, 28, 3, h - 56)
    nvgFillColor(vg, pinkMode and nvgRGBA(255, 204, 228, 195) or nvgRGBA(252, 208, 102, 205))
    nvgFill(vg)

    local cx = w * 0.5
    DecalAtlas.Text(vg, "雨 夜 烧 烤 酒 吧", cx + 4, h * 0.50 + 5, {
        size = 86, spacing = 18,
        color = pinkMode and nvgRGBA(68, 14, 44, 215)
            or (xmasMode and nvgRGBA(6, 26, 14, 225) or nvgRGBA(32, 6, 10, 220)),
    })
    DecalAtlas.Text(vg, "雨 夜 烧 烤 酒 吧", cx, h * 0.50, {
        size = 86, spacing = 18,
        color = pinkMode and nvgRGBA(255, 248, 252, 255)
            or (xmasMode and nvgRGBA(255, 250, 232, 255) or nvgRGBA(255, 246, 218, 255)),
    })

    nvgRestore(vg)
end

---@param vg NVGContextWrapper
---@param w integer
---@param h integer
local function DrawRoofSign(vg, w, h)
    DrawRoofSignStyled(vg, w, h, "classic_red")
end

---@param vg NVGContextWrapper
---@param w integer
---@param h integer
local function DrawRoofSignPink(vg, w, h)
    DrawRoofSignStyled(vg, w, h, "sakura_pink")
end

---@param vg NVGContextWrapper
---@param w integer
---@param h integer
local function DrawRoofSignXmas(vg, w, h)
    DrawRoofSignStyled(vg, w, h, "christmas_wonder")
end

--- 绘制楼层东南角竖条日式霓虹侧招（基准 160 × 560 等比缩放）
---@param vg NVGContextWrapper
---@param rawW number
---@param rawH number
---@param floorTag string
---@param chars string[]
---@param bgCol any
---@param borderCol any
---@param textCol any
local function DrawVerticalSideSign(vg, rawW, rawH, floorTag, chars, bgCol, borderCol, textCol)
    local w, h = 160, 560
    nvgSave(vg)
    nvgScale(vg, rawW / w, rawH / h)
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, w, h)
    nvgFillColor(vg, bgCol)
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRoundedRect(vg, 10, 10, w - 20, h - 20, 12)
    nvgStrokeColor(vg, borderCol)
    nvgStrokeWidth(vg, 5.0)
    nvgStroke(vg)

    -- 顶部楼层标牌圆角底
    nvgBeginPath(vg)
    nvgRoundedRect(vg, 26, 26, w - 52, 68, 12)
    nvgFillColor(vg, borderCol)
    nvgFill(vg)
    DecalAtlas.Text(vg, floorTag, w * 0.5, 60, {
        size = 44, color = nvgRGBA(26, 14, 18, 255),
    })

    -- 竖排中文霓虹字
    local n = #chars
    local y0 = 148
    local step = (h - 190) / math.max(1, n - 1)
    for i, ch in ipairs(chars) do
        DecalAtlas.Text(vg, ch, w * 0.5, y0 + (i - 1) * step, {
            size = 66, color = textCol,
        })
    end
    nvgRestore(vg)
end

--- 初始化全店招牌高清图集与自发光材质（幂等，自动缓存）
function ShopSignage.EnsureInit()
    if atlas_ ~= nil then
        return
    end
    atlas_ = DecalAtlas.new({ size = 2048 })

    -- 1. 1F 前立面主灯箱招牌（经典红 & 樱花甜梦粉红 & 圣诞冬日童话）
    atlas_:Add("main_sign", 1200, 180, DrawMainSign)
    atlas_:Add("main_sign_pink", 1200, 180, DrawMainSignPink)
    atlas_:Add("main_sign_xmas", 1200, 180, DrawMainSignXmas)

    -- 2. 圆形炭火月夜品牌 Logo 徽章（经典红金 & 樱花玫瑰粉金 & 圣诞松绿暖金）
    atlas_:Add("brand_logo", 448, 448, function(vg, w, h)
        ShopSignage.DrawBrandLogo(vg, w * 0.5, h * 0.5, w * 0.484, true, "bold", "classic_red")
    end)
    atlas_:Add("brand_logo_pink", 448, 448, function(vg, w, h)
        ShopSignage.DrawBrandLogo(vg, w * 0.5, h * 0.5, w * 0.484, true, "bold", "sakura_pink")
    end)
    atlas_:Add("brand_logo_xmas", 448, 448, function(vg, w, h)
        ShopSignage.DrawBrandLogo(vg, w * 0.5, h * 0.5, w * 0.484, true, "bold", "christmas_wonder")
    end)

    -- 3. 顶层屋顶超大霓虹地标看板（经典红 & 樱花甜梦粉红 & 圣诞冬日童话）
    atlas_:Add("roof_sign", 1360, 136, DrawRoofSign)
    atlas_:Add("roof_sign_pink", 1360, 136, DrawRoofSignPink)
    atlas_:Add("roof_sign_xmas", 1360, 136, DrawRoofSignXmas)

    -- 4. 2F / 3F / 4F 东南角竖排日式霓虹侧招（经典 / 樱花 / 圣诞三套系）
    atlas_:Add("side_2f", 140, 480, function(vg, w, h)
        DrawVerticalSideSign(vg, w, h, "2F", { "观", "景", "雅", "座" },
            nvgRGBA(102, 18, 24, 255), nvgRGBA(252, 206, 102, 255), nvgRGBA(255, 244, 212, 255))
    end)
    atlas_:Add("side_3f", 140, 480, function(vg, w, h)
        DrawVerticalSideSign(vg, w, h, "3F", { "空", "中", "阁", "楼" },
            nvgRGBA(22, 32, 66, 255), nvgRGBA(108, 224, 255, 255), nvgRGBA(236, 248, 255, 255))
    end)
    atlas_:Add("side_4f", 140, 480, function(vg, w, h)
        DrawVerticalSideSign(vg, w, h, "4F", { "星", "空", "会", "所" },
            nvgRGBA(88, 16, 42, 255), nvgRGBA(255, 214, 118, 255), nvgRGBA(255, 246, 224, 255))
    end)
    atlas_:Add("side_pink_2f", 140, 480, function(vg, w, h)
        DrawVerticalSideSign(vg, w, h, "2F", { "樱", "花", "雅", "座" },
            nvgRGBA(186, 62, 112, 255), nvgRGBA(255, 222, 236, 255), nvgRGBA(255, 248, 252, 255))
    end)
    atlas_:Add("side_pink_3f", 140, 480, function(vg, w, h)
        DrawVerticalSideSign(vg, w, h, "3F", { "甜", "梦", "阁", "楼" },
            nvgRGBA(202, 74, 128, 255), nvgRGBA(255, 222, 236, 255), nvgRGBA(255, 248, 252, 255))
    end)
    atlas_:Add("side_pink_4f", 140, 480, function(vg, w, h)
        DrawVerticalSideSign(vg, w, h, "4F", { "粉", "星", "会", "所" },
            nvgRGBA(168, 48, 102, 255), nvgRGBA(255, 222, 236, 255), nvgRGBA(255, 248, 252, 255))
    end)
    atlas_:Add("side_xmas_2f", 140, 480, function(vg, w, h)
        DrawVerticalSideSign(vg, w, h, "2F", { "圣", "诞", "雅", "座" },
            nvgRGBA(18, 86, 44, 255), nvgRGBA(255, 218, 104, 255), nvgRGBA(255, 250, 234, 255))
    end)
    atlas_:Add("side_xmas_3f", 140, 480, function(vg, w, h)
        DrawVerticalSideSign(vg, w, h, "3F", { "冬", "日", "雪", "阁" },
            nvgRGBA(168, 24, 30, 255), nvgRGBA(255, 222, 114, 255), nvgRGBA(255, 250, 236, 255))
    end)
    atlas_:Add("side_xmas_4f", 140, 480, function(vg, w, h)
        DrawVerticalSideSign(vg, w, h, "4F", { "极", "光", "星", "殿" },
            nvgRGBA(16, 78, 42, 255), nvgRGBA(255, 218, 104, 255), nvgRGBA(255, 250, 234, 255))
    end)

    atlas_:Bake()
    local shared = atlas_:CreateSharedMaterial()

    -- 精准控辉度灯箱发光材质（glow=1.18：深红灯箱底沉稳透亮，金白主字与火焰边缘自然微泛 Bloom 柔光）
    local function MakeNeon(glowVal)
        local m = Material:new()
        if m:SetSurfaceShader("Shaders/BLGL/NeonDecal.shader") then
            m:SetSurfaceTexture("atlas", shared:GetSurfaceTexture("atlas"))
            m:SetSurfaceTexture("entry_table", shared:GetSurfaceTexture("entry_table"))
            m:SetShaderParameter("atlas_size", Variant(Vector2(2048, 2048)))
            m:SetShaderParameter("glow", Variant(glowVal))
            m:SetDepthBias(BiasParameters(-0.000012, -1.0))
            return m
        end
        return shared
    end

    neonMat_ = MakeNeon(1.18)
    logoNeonMat_ = MakeNeon(1.32)
    print("[ShopSignage] 全店品牌视觉图集已烘焙：主招牌 / 圆形霓虹 Logo / 屋顶地标看板 / 2F~4F 竖排侧招")
end

---@return Material
function ShopSignage.GetSignMaterial()
    ShopSignage.EnsureInit()
    return neonMat_ --[[@as Material]]
end

---@return Material
function ShopSignage.GetLogoMaterial()
    ShopSignage.EnsureInit()
    return logoNeonMat_ --[[@as Material]]
end

--- 生成朝向指定法线的招牌贴花几何（自动 MapUV）
---@param entryName string
---@param heightMeters number 贴花实际高度（米），宽度按像素宽高比自动计算零拉伸
---@param pos Vector3
---@param normal? Vector3 默认朝 +Z（正立面朝向街道）
---@return ProceduralGeometry
function ShopSignage.BuildPlane(entryName, heightMeters, pos, normal)
    ShopSignage.EnsureInit()
    local da = atlas_ --[[@as any]]
    local geo = da:MapUV(da:Plane(entryName, heightMeters), entryName)
    local n = normal or Vector3(0, 0, 1)
    if n.z > 0.5 then
        geo = geo:ApplyQuaternion(Quaternion(180.0, Vector3.UP))
    elseif n.x > 0.5 or n.x < -0.5 or n.y > 0.5 or n.y < -0.5 then
        geo = geo:ApplyQuaternion(Quaternion(Vector3(0, 0, -1), n))
    end
    return geo:Translate(pos.x, pos.y, pos.z)
end

return ShopSignage
