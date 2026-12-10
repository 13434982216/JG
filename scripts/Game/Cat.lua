-- 会巡逻、会看人的蓝猫：NanoVG 实时绘制，贴到朝向相机的公告板上
local Cat = {}

local MEOW_PATH = "audio/sfx/cat_meow.mp3"

local TEX_SIZE = 512
local QUAD_SIZE = 0.62
local FEET_PX = 468
local BASE_Y = (FEET_PX / TEX_SIZE - 0.5) * QUAD_SIZE

local MOVE_SPEED = 0.30
local TURN_RATE = 3.4
local NEAR_DISTANCE = 3.6
local MEOW_DISTANCE = 6.0
local WAYPOINT_REACH = 0.28
local RENDER_INTERVAL = 1.0 / 30.0

-- 蓝猫毛色
local C_FUR_LIGHT = nvgRGBA(166, 175, 190, 255)
local C_FUR_MID = nvgRGBA(112, 122, 138, 255)
local C_FUR_DARK = nvgRGBA(68, 76, 91, 255)
local C_FUR_SHADOW = nvgRGBA(44, 50, 62, 255)
local C_BELLY = nvgRGBA(190, 197, 207, 255)
local C_EAR_INNER = nvgRGBA(146, 112, 120, 255)
local C_NOSE = nvgRGBA(150, 108, 118, 255)
local C_EYE = nvgRGBA(232, 168, 62, 255)
local C_EYE_DARK = nvgRGBA(92, 58, 18, 255)
local C_PUPIL = nvgRGBA(20, 17, 20, 255)
local C_MOUTH = nvgRGBA(84, 44, 50, 255)
local C_TONGUE = nvgRGBA(214, 138, 146, 255)

---@class CatWaypoint
---@field x number
---@field z number

---@type CatWaypoint[]
local WAYPOINTS = {
    { x = 9.9, z = 6.9 },
    { x = 8.4, z = 6.0 },
    { x = 7.8, z = 3.8 },
    { x = 8.4, z = 1.4 },
    { x = 9.6, z = -0.8 },
    { x = 10.4, z = -3.4 },
    { x = 9.4, z = -5.6 },
    { x = 8.2, z = -4.6 },
    { x = 7.8, z = -1.8 },
    { x = 8.6, z = 1.0 },
    { x = 9.6, z = 4.0 },
    { x = 10.4, z = 5.8 },
}

---@class FurStroke
---@field x number
---@field y number
---@field len number
---@field ang number
---@field alpha integer
---@field width number
---@field light boolean

---@type FurStroke[]
local FUR_STROKES = {}

do
    local seed = 987654321
    local function rnd()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed / 2147483648
    end
    for _ = 1, 170 do
        local a = rnd() * math.pi * 2
        local r = math.sqrt(rnd()) * 0.92
        FUR_STROKES[#FUR_STROKES + 1] = {
            x = math.cos(a) * r,
            y = math.sin(a) * r,
            len = 5 + rnd() * 11,
            ang = -1.05 + (rnd() - 0.5) * 0.9,
            alpha = 14 + math.floor(rnd() * 34),
            width = 0.7 + rnd() * 1.0,
            light = rnd() > 0.55,
        }
    end
end

---@class CatRuntime
---@field node Node
---@field vg NVGContextWrapper
---@field tex Texture2D
---@field material Material
---@field target integer
---@field heading number
---@field walkPhase number
---@field pauseTimer number
---@field meowTimer number
---@field mouthTimer number
---@field blinkTimer number
---@field blinkTime number
---@field wasNear boolean
---@field idleTime number
---@field animTime number
---@field moveBlend number
---@field lookBlend number
---@field flip number
---@field renderTimer number
---@field sound Sound|nil
---@field source SoundSource|nil

---@type CatRuntime|nil
local runtime_

local debugFrames_ = 0

---@param from number
---@param to number
---@return number
local function ShortestAngle(from, to)
    return (to - from + math.pi) % (2.0 * math.pi) - math.pi
end

---@param from number
---@param to number
---@param maxStep number
---@return number
local function TurnToward(from, to, maxStep)
    local diff = ShortestAngle(from, to)
    if math.abs(diff) <= maxStep then
        return to
    end
    return from + (diff > 0 and maxStep or -maxStep)
end

---@param current number
---@param target number
---@param rate number
---@param dt number
---@return number
local function Approach(current, target, rate, dt)
    local step = rate * dt
    if current < target then
        return math.min(target, current + step)
    end
    return math.max(target, current - step)
end

---@param dx number
---@param dz number
---@return number
local function YawTo(dx, dz)
    return math.atan(-dz, dx)
end

---@param c CatRuntime
local function Meow(c)
    if c.sound == nil or c.source == nil then
        return
    end
    local pitch = 0.94 + math.random() * 0.16
    c.source:Play(c.sound, c.sound:GetFrequency() * pitch, 0.75)
    c.mouthTimer = 0.45
    print("[清馨] 蓝猫：喵~")
end

-- ───────────────────────────── 绘制 ─────────────────────────────

---@param vg NVGContextWrapper
---@param cx number
---@param cy number
---@param rx number
---@param ry number
---@param time number
local function DrawBodyFur(vg, cx, cy, rx, ry, time)
    nvgLineCap(vg, NVG_ROUND)
    for _, s in ipairs(FUR_STROKES) do
        local px = cx + s.x * rx
        local py = cy + s.y * ry
        local dx = math.cos(s.ang)
        local dy = math.sin(s.ang)
        local wob = math.sin(time * 1.4 + s.x * 7.0) * 1.2
        nvgBeginPath(vg)
        nvgMoveTo(vg, px, py)
        nvgQuadTo(vg, px + dx * s.len * 0.5 - dy * wob, py + dy * s.len * 0.5 + dx * wob,
            px + dx * s.len, py + dy * s.len)
        if s.light then
            nvgStrokeColor(vg, nvgRGBA(198, 206, 219, s.alpha))
        else
            nvgStrokeColor(vg, nvgRGBA(34, 40, 52, s.alpha))
        end
        nvgStrokeWidth(vg, s.width)
        nvgStroke(vg)
    end

    -- 轮廓绒毛，弱化“塑料椭圆”的边缘
    for i = 1, 46 do
        local a = (i / 46.0) * math.pi * 2.0
        local nx = math.cos(a)
        local ny = math.sin(a)
        local px = cx + nx * rx * 0.99
        local py = cy + ny * ry * 0.99
        local wob = math.sin(time * 1.2 + i) * 2.0
        nvgBeginPath(vg)
        nvgMoveTo(vg, px, py)
        nvgQuadTo(vg, px + nx * 5.0 - ny * wob, py + ny * 5.0 + nx * wob,
            px + nx * 9.0, py + ny * 9.0)
        nvgStrokeColor(vg, nvgRGBA(126, 136, 152, 28))
        nvgStrokeWidth(vg, 1.2)
        nvgStroke(vg)
    end
end

---@param vg NVGContextWrapper
---@param hipX number
---@param hipY number
---@param footX number
---@param footY number
---@param width number
---@param top NVGcolor
---@param bottom NVGcolor
local function DrawLeg(vg, hipX, hipY, footX, footY, width, top, bottom)
    local kneeX = (hipX + footX) * 0.5 + 7.0
    local kneeY = (hipY + footY) * 0.5
    nvgBeginPath(vg)
    nvgMoveTo(vg, hipX, hipY)
    nvgQuadTo(vg, kneeX, kneeY, footX, footY)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeWidth(vg, width)
    nvgStrokePaint(vg, nvgLinearGradient(vg, hipX, hipY, footX, footY, top, bottom))
    nvgStroke(vg)

    -- 脚掌
    nvgBeginPath(vg)
    nvgEllipse(vg, footX + 3.0, footY + 1.5, width * 0.62, 9.0)
    nvgFillColor(vg, bottom)
    nvgFill(vg)
end

---@param vg NVGContextWrapper
---@param bx number
---@param by number
---@param time number
---@param look number
local function DrawTail(vg, bx, by, time, look)
    local s1 = math.sin(time * 1.5) * (10.0 + look * 4.0)
    local s2 = math.sin(time * 1.5 + 1.1) * (20.0 + look * 6.0)
    local p0x, p0y = bx, by
    local p1x, p1y = bx - 42.0, by - 28.0
    local p2x, p2y = bx - 56.0 + s1 * 0.4, by - 118.0 + s1
    local p3x, p3y = bx - 26.0 + s2, by - 188.0 + s2 * 0.35

    local ptsX, ptsY = {}, {}
    for i = 0, 16 do
        local t = i / 16.0
        local mt = 1.0 - t
        local x = mt * mt * mt * p0x + 3 * mt * mt * t * p1x + 3 * mt * t * t * p2x + t * t * t * p3x
        local y = mt * mt * mt * p0y + 3 * mt * mt * t * p1y + 3 * mt * t * t * p2y + t * t * t * p3y
        ptsX[i + 1] = x
        ptsY[i + 1] = y
    end

    local leftX, leftY, rightX, rightY = {}, {}, {}, {}
    for i = 1, 17 do
        local nx, ny = 0.0, 0.0
        local i0 = math.max(1, i - 1)
        local i1 = math.min(17, i + 1)
        local tx = ptsX[i1] - ptsX[i0]
        local ty = ptsY[i1] - ptsY[i0]
        local len = math.sqrt(tx * tx + ty * ty)
        if len > 0.0001 then
            nx = -ty / len
            ny = tx / len
        end
        local w = 16.0 - (i - 1) * 0.55
        local cx = ptsX[i] --[[@as number]]
        local cy = ptsY[i] --[[@as number]]
        leftX[i] = cx + nx * w
        leftY[i] = cy + ny * w
        rightX[i] = cx - nx * w
        rightY[i] = cy - ny * w
    end

    nvgBeginPath(vg)
    nvgMoveTo(vg, leftX[1] --[[@as number]], leftY[1] --[[@as number]])
    for i = 2, 17 do
        nvgLineTo(vg, leftX[i] --[[@as number]], leftY[i] --[[@as number]])
    end
    for i = 17, 1, -1 do
        nvgLineTo(vg, rightX[i] --[[@as number]], rightY[i] --[[@as number]])
    end
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg, p0x, p0y, p3x, p3y, C_FUR_DARK, C_FUR_MID))
    nvgFill(vg)

    -- 尾巴上的毛束
    for i = 3, 14, 2 do
        local a = i / 17.0
        local x = ptsX[i] --[[@as number]]
        local y = ptsY[i] --[[@as number]]
        nvgBeginPath(vg)
        nvgMoveTo(vg, x - 3.0, y)
        nvgQuadTo(vg, x - 8.0, y - 4.0, x - 12.0 * a, y - 9.0 * a)
        nvgStrokeColor(vg, nvgRGBA(160, 169, 183, 46))
        nvgStrokeWidth(vg, 1.3)
        nvgStroke(vg)
    end
end

---@param vg NVGContextWrapper
---@param hx number
---@param hy number
---@param look number
---@param blink number
---@param mouth number
---@param time number
local function DrawHead(vg, hx, hy, look, blink, mouth, time)
    local tilt = (look * 0.09) + math.sin(time * 0.9) * 0.012
    nvgSave(vg)
    nvgTranslate(vg, hx, hy)
    nvgRotate(vg, tilt)

    -- 耳朵
    local twitch = math.sin(time * 1.7) * 0.05 + look * 0.05
    local function DrawEar(ex, ey, dir)
        nvgBeginPath(vg)
        nvgMoveTo(vg, ex - 22.0 * dir, ey + 18.0)
        nvgQuadTo(vg, ex - 14.0 * dir, ey - 34.0, ex + 4.0 * dir, ey - 40.0 - twitch * 24.0)
        nvgQuadTo(vg, ex + 16.0 * dir, ey - 10.0, ex + 20.0 * dir, ey + 20.0)
        nvgClosePath(vg)
        nvgFillColor(vg, C_FUR_MID)
        nvgFill(vg)
        nvgStrokeColor(vg, C_FUR_SHADOW)
        nvgStrokeWidth(vg, 1.4)
        nvgStroke(vg)

        nvgBeginPath(vg)
        nvgMoveTo(vg, ex - 13.0 * dir, ey + 12.0)
        nvgQuadTo(vg, ex - 8.0 * dir, ey - 18.0, ex + 2.0 * dir, ey - 24.0 - twitch * 18.0)
        nvgQuadTo(vg, ex + 9.0 * dir, ey - 4.0, ex + 11.0 * dir, ey + 12.0)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(146, 112, 120, 210))
        nvgFill(vg)
    end
    DrawEar(-30.0, -30.0, -1.0)
    DrawEar(34.0, -34.0, 1.0)

    -- 头
    nvgBeginPath(vg)
    nvgEllipse(vg, 0.0, 0.0, 64.0, 57.0)
    nvgFillPaint(vg, nvgRadialGradient(vg, -22.0, -24.0, 8.0, 88.0, C_FUR_LIGHT, C_FUR_MID))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(52, 59, 72, 90))
    nvgStrokeWidth(vg, 1.6)
    nvgStroke(vg)

    -- 脸颊绒毛
    nvgLineCap(vg, NVG_ROUND)
    for i = 1, 16 do
        local a = -0.5 + i * 0.16
        local px = math.cos(a) * 54.0
        local py = math.sin(a) * 48.0 + 12.0
        nvgBeginPath(vg)
        nvgMoveTo(vg, px, py)
        nvgLineTo(vg, px + math.cos(a) * 9.0, py + math.sin(a) * 9.0)
        nvgStrokeColor(vg, nvgRGBA(186, 194, 206, 40))
        nvgStrokeWidth(vg, 1.1)
        nvgStroke(vg)
    end

    -- 眼睛
    local eyeOpen = 1.0 - blink * 0.92
    local eyeRy = 11.5 * eyeOpen
    local pupilRy = (8.2 - look * 3.4) * eyeOpen
    local function DrawEye(ex, ey, scale)
        nvgBeginPath(vg)
        nvgEllipse(vg, ex, ey, 14.0 * scale, eyeRy * scale)
        nvgFillPaint(vg, nvgRadialGradient(vg, ex - 2.0, ey - 3.0, 1.0, 16.0 * scale, C_EYE, C_EYE_DARK))
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(38, 30, 22, 220))
        nvgStrokeWidth(vg, 2.0)
        nvgStroke(vg)

        nvgBeginPath(vg)
        nvgEllipse(vg, ex, ey, 3.4 * scale, pupilRy)
        nvgFillColor(vg, C_PUPIL)
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgCircle(vg, ex - 2.5 * scale, ey - 3.0 * eyeOpen, 2.2 * scale)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 200))
        nvgFill(vg)
    end
    -- 3/4 侧脸，两只眼睛都能看到
    DrawEye(-18.0 + look * 5.0, -6.0, 0.92)
    DrawEye(23.0, -7.0, 1.0)

    -- 口鼻
    nvgBeginPath(vg)
    nvgEllipse(vg, 8.0, 26.0, 37.0, 24.0)
    nvgFillPaint(vg, nvgRadialGradient(vg, 0.0, 20.0, 2.0, 42.0,
        nvgRGBA(206, 211, 220, 235), nvgRGBA(160, 169, 183, 0)))
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgMoveTo(vg, 26.0, 10.0)
    nvgQuadTo(vg, 28.0, 18.0, 21.0, 20.0)
    nvgQuadTo(vg, 17.0, 16.0, 18.0, 10.0)
    nvgClosePath(vg)
    nvgFillColor(vg, C_NOSE)
    nvgFill(vg)

    if mouth > 0.02 then
        nvgBeginPath(vg)
        nvgEllipse(vg, 20.0, 26.0, 8.0, 11.0 * mouth)
        nvgFillColor(vg, C_MOUTH)
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgEllipse(vg, 20.0, 29.0, 5.0, 5.0 * mouth)
        nvgFillColor(vg, C_TONGUE)
        nvgFill(vg)
    else
        nvgBeginPath(vg)
        nvgMoveTo(vg, 20.0, 19.0)
        nvgQuadTo(vg, 16.0, 25.0, 10.0, 24.0)
        nvgMoveTo(vg, 20.0, 19.0)
        nvgQuadTo(vg, 24.0, 25.0, 30.0, 24.0)
        nvgStrokeColor(vg, nvgRGBA(60, 45, 45, 190))
        nvgStrokeWidth(vg, 1.5)
        nvgStroke(vg)
    end

    -- 胡须
    nvgLineCap(vg, NVG_ROUND)
    for i = 1, 3 do
        local dy = -5.0 + i * 4.0
        local len = 30.0 + i * 3.0
        nvgBeginPath(vg)
        nvgMoveTo(vg, 6.0, 20.0)
        nvgQuadTo(vg, -len * 0.5, 14.0 + dy, -len, 10.0 + dy * 1.6)
        nvgStrokeColor(vg, nvgRGBA(236, 240, 246, 130))
        nvgStrokeWidth(vg, 0.9)
        nvgStroke(vg)

        nvgBeginPath(vg)
        nvgMoveTo(vg, 34.0, 20.0)
        nvgQuadTo(vg, 34.0 + len * 0.5, 14.0 + dy, 34.0 + len, 10.0 + dy * 1.6)
        nvgStrokeColor(vg, nvgRGBA(236, 240, 246, 130))
        nvgStrokeWidth(vg, 0.9)
        nvgStroke(vg)
    end

    -- 额头花纹
    for i = 1, 3 do
        local x = -10.0 + i * 9.0
        nvgBeginPath(vg)
        nvgMoveTo(vg, x, -36.0)
        nvgQuadTo(vg, x + 1.5, -26.0, x - 1.0, -18.0)
        nvgStrokeColor(vg, nvgRGBA(56, 63, 76, 60))
        nvgStrokeWidth(vg, 2.2)
        nvgStroke(vg)
    end

    nvgRestore(vg)
end

---@param vg NVGContextWrapper
---@param c CatRuntime
local function DrawCat(vg, c)
    local t = c.animTime
    local phase = c.walkPhase
    local walk = c.moveBlend
    local look = c.lookBlend
    local blink = 0.0
    if c.blinkTime > 0.0 then
        blink = math.sin((1.0 - c.blinkTime / 0.14) * math.pi)
    end
    local mouth = math.min(1.0, c.mouthTimer / 0.18)

    local bodyCX = 250.0
    local bodyCY = 300.0 - math.abs(math.sin(phase)) * 5.0 * walk
    local bodyRX = 142.0
    local bodyRY = 92.0 * (1.0 + math.sin(t * 2.1) * 0.008)

    nvgSave(vg)
    if c.flip < 0 then
        nvgTranslate(vg, TEX_SIZE, 0.0)
        nvgScale(vg, -1.0, 1.0)
    end

    -- 脚下接触阴影（下半部分会被地板自然裁掉）
    nvgBeginPath(vg)
    nvgEllipse(vg, bodyCX + 6.0, FEET_PX, 138.0, 15.0)
    nvgFillPaint(vg, nvgRadialGradient(vg, bodyCX + 6.0, FEET_PX, 10.0, 140.0,
        nvgRGBA(10, 12, 16, 120), nvgRGBA(10, 12, 16, 0)))
    nvgFill(vg)

    -- 腿的摆动：对角步态
    local function LegFoot(baseX, offset)
        local sw = math.sin(phase + offset) * 30.0 * walk
        local lift = math.max(0.0, math.sin(phase + offset + math.pi * 0.5)) * 22.0 * walk
        return baseX + sw, FEET_PX - lift
    end

    -- 远侧后腿
    local ffx, ffy = LegFoot(186.0, math.pi + 0.45)
    DrawLeg(vg, 198.0, 352.0, ffx, ffy, 24.0, C_FUR_SHADOW, C_FUR_SHADOW)
    -- 近侧后腿
    local nfx, nfy = LegFoot(205.0, math.pi)
    DrawLeg(vg, 214.0, 356.0, nfx, nfy, 27.0, C_FUR_DARK, C_FUR_SHADOW)

    -- 尾巴
    DrawTail(vg, 122.0, 300.0, t + (1.0 - look) * 0.5, look)

    -- 身体
    nvgBeginPath(vg)
    nvgEllipse(vg, bodyCX, bodyCY, bodyRX, bodyRY)
    nvgFillPaint(vg, nvgRadialGradient(vg, bodyCX - 40.0, bodyCY - 46.0, 12.0, 168.0,
        C_FUR_LIGHT, C_FUR_MID))
    nvgFill(vg)

    -- 腹部亮部
    nvgBeginPath(vg)
    nvgEllipse(vg, bodyCX + 18.0, bodyCY + 30.0, 96.0, 46.0)
    nvgFillPaint(vg, nvgRadialGradient(vg, bodyCX + 18.0, bodyCY + 30.0, 4.0, 100.0,
        nvgRGBA(198, 204, 214, 150), nvgRGBA(198, 204, 214, 0)))
    nvgFill(vg)

    -- 背脊高光
    nvgBeginPath(vg)
    nvgEllipse(vg, bodyCX - 18.0, bodyCY - 44.0, 108.0, 34.0)
    nvgFillPaint(vg, nvgRadialGradient(vg, bodyCX - 18.0, bodyCY - 44.0, 4.0, 112.0,
        nvgRGBA(214, 221, 231, 95), nvgRGBA(214, 221, 231, 0)))
    nvgFill(vg)

    DrawBodyFur(vg, bodyCX, bodyCY, bodyRX * 0.94, bodyRY * 0.9, t)

    -- 颈与胸
    nvgBeginPath(vg)
    nvgMoveTo(vg, 330.0, 258.0)
    nvgQuadTo(vg, 360.0, 270.0, 366.0, 306.0)
    nvgQuadTo(vg, 340.0, 330.0, 318.0, 316.0)
    nvgClosePath(vg)
    nvgFillColor(vg, C_FUR_MID)
    nvgFill(vg)

    -- 远近前腿
    local fffx, fffy = LegFoot(300.0, 0.45)
    DrawLeg(vg, 302.0, 360.0, fffx, fffy, 23.0, C_FUR_DARK, C_FUR_SHADOW)
    local nffx, nffy = LegFoot(316.0, 0.0)
    DrawLeg(vg, 318.0, 364.0, nffx, nffy, 26.0, C_FUR_MID, C_FUR_DARK)

    -- 胸口绒毛
    nvgLineCap(vg, NVG_ROUND)
    for i = 1, 8 do
        local x = 330.0 + i * 3.5
        nvgBeginPath(vg)
        nvgMoveTo(vg, x, 290.0)
        nvgQuadTo(vg, x - 3.0, 310.0, x - 8.0, 326.0)
        nvgStrokeColor(vg, nvgRGBA(200, 207, 218, 48))
        nvgStrokeWidth(vg, 1.4)
        nvgStroke(vg)
    end

    -- 头
    DrawHead(vg, 366.0 - look * 12.0, 238.0 - look * 2.0, look, blink, mouth, t)

    nvgRestore(vg)
end

--- EndAllViewsRender 回调：把猫画进 512×512 的渲染纹理
---@param eventType string
---@param eventData table
function Cat.Render(eventType, eventData)
    local c = runtime_
    if c == nil or not Cat.NeedsRender() then
        return
    end

    nvgSetRenderTarget(c.vg, c.tex)
    nvgBeginFrame(c.vg, TEX_SIZE, TEX_SIZE, 1.0)

    -- 画到纹理时不会自动清屏，用 COPY 合成模式盖一层全透明
    nvgBeginPath(c.vg)
    nvgRect(c.vg, 0.0, 0.0, TEX_SIZE, TEX_SIZE)
    nvgGlobalCompositeOperation(c.vg, NVG_COPY)
    nvgFillColor(c.vg, nvgRGBA(0, 0, 0, 0))
    nvgFill(c.vg)
    nvgGlobalCompositeOperation(c.vg, NVG_SOURCE_OVER)

    DrawCat(c.vg, c)

    nvgEndFrame(c.vg)

    debugFrames_ = debugFrames_ + 1
    if debugFrames_ == 1 then
        print("[清馨][DEBUG] 猫纹理开始绘制")
    elseif debugFrames_ == 10 then
        local img = c.tex:GetImage()
        if img ~= nil then
            img:SavePNG("/workspace/.tmp/cat_tex_gl.png")
            print("[清馨][DEBUG] 猫纹理已导出")
        else
            print("[清馨][DEBUG] 猫纹理 GetImage 失败")
        end
    end
end

-- ───────────────────────────── 逻辑 ─────────────────────────────

---@param root Node
function Cat.Build(root)
    local tex = Texture2D:new()
    tex:SetNumLevels(1)
    tex:SetSize(TEX_SIZE, TEX_SIZE, Graphics:GetRGBAFormat(), TEXTURE_RENDERTARGET)
    tex:SetFilterMode(FILTER_BILINEAR)
    tex:SetSRGB(true)

    local vg = nvgCreate(1)
    if vg == nil then
        print("[清馨] NanoVG 上下文创建失败，蓝猫无法绘制")
        tex:Dispose()
        return
    end
    nvgSetRenderTarget(vg, tex)

    local node = root:CreateChild("BlueCat")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")

    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlitAlpha.xml"))
    material:SetTexture(TU_DIFFUSE, tex)
    material:SetShaderParameter("MatDiffColor", Variant(Color(1.0, 1.0, 1.0, 1.0)))
    material.cullMode = CULL_NONE

    local staticModel = node:CreateComponent("StaticModel")
    staticModel.model = PlaneGeometry(QUAD_SIZE, QUAD_SIZE):ToModel()
    staticModel.material = material
    staticModel.castShadows = false

    local start = WAYPOINTS[1] --[[@as CatWaypoint]]
    local heading = math.pi * 0.5
    node.position = Vector3(start.x, BASE_Y, start.z)

    ---@type Sound
    local sound = cache:GetResource("Sound", MEOW_PATH)
    local source = node:CreateComponent("SoundSource")
    source.soundType = SOUND_EFFECT
    source.gain = 0.75

    runtime_ = {
        node = node,
        vg = vg,
        tex = tex,
        material = material,
        target = 2,
        heading = heading,
        walkPhase = 0.0,
        pauseTimer = 0.0,
        meowTimer = 2.0,
        mouthTimer = 0.0,
        blinkTimer = 2.5,
        blinkTime = 0.0,
        wasNear = false,
        idleTime = 0.0,
        animTime = 0.0,
        moveBlend = 0.0,
        lookBlend = 0.0,
        flip = 1,
        renderTimer = RENDER_INTERVAL,
        sound = sound,
        source = source,
    }

    SubscribeToEvent("EndAllViewsRender", Cat.Render)

    if sound == nil then
        print("[清馨] 喵叫音效加载失败")
    end
end

---@param cameraNode Node
---@param dt number
function Cat.Update(cameraNode, dt)
    local c = runtime_
    if c == nil then
        return
    end

    local playerPos = cameraNode.position
    local pos = c.node.position
    local dx = playerPos.x - pos.x
    local dz = playerPos.z - pos.z
    local distSq = dx * dx + dz * dz
    local near = distSq <= NEAR_DISTANCE * NEAR_DISTANCE
    local moving = false
    local moveX, moveZ = 0.0, 0.0

    c.animTime = c.animTime + dt
    c.lookBlend = Approach(c.lookBlend, near and 1.0 or 0.0, 4.0, dt)

    if c.mouthTimer > 0.0 then
        c.mouthTimer = math.max(0.0, c.mouthTimer - dt)
    end

    c.blinkTimer = c.blinkTimer - dt
    if c.blinkTimer <= 0.0 then
        c.blinkTime = 0.14
        c.blinkTimer = 2.4 + math.random() * 3.6
    end
    if c.blinkTime > 0.0 then
        c.blinkTime = math.max(0.0, c.blinkTime - dt)
    end

    if near then
        c.heading = TurnToward(c.heading, YawTo(dx, dz), TURN_RATE * dt)
        c.idleTime = c.idleTime + dt

        c.meowTimer = c.meowTimer - dt
        if not c.wasNear or c.meowTimer <= 0.0 then
            if distSq <= MEOW_DISTANCE * MEOW_DISTANCE then
                Meow(c)
            end
            c.meowTimer = 5.0 + math.random() * 3.5
        end
    else
        c.idleTime = 0.0

        if c.pauseTimer > 0.0 then
            c.pauseTimer = c.pauseTimer - dt
        else
            local wp = WAYPOINTS[c.target] --[[@as CatWaypoint]]
            local wx = wp.x - pos.x
            local wz = wp.z - pos.z
            local d = math.sqrt(wx * wx + wz * wz)
            if d <= WAYPOINT_REACH then
                c.target = (c.target % #WAYPOINTS) + 1
                c.pauseTimer = 0.8 + math.random() * 1.2
            else
                c.heading = TurnToward(c.heading, YawTo(wx, wz), TURN_RATE * dt)
                local step = math.min(MOVE_SPEED * dt, d)
                moveX = math.cos(c.heading)
                moveZ = -math.sin(c.heading)
                pos.x = pos.x + moveX * step
                pos.z = pos.z + moveZ * step
                c.walkPhase = c.walkPhase + dt * 9.5
                moving = true
            end
        end
    end

    c.moveBlend = Approach(c.moveBlend, moving and 1.0 or 0.0, 6.0, dt)

    -- 走路时按相机左右方向翻转贴图，让朝向和移动方向一致
    if moving then
        local right = cameraNode.worldRight
        local dot = moveX * right.x + moveZ * right.z
        if dot > 0.08 then
            c.flip = 1
        elseif dot < -0.08 then
            c.flip = -1
        end
    end

    c.wasNear = near
    c.node.position = Vector3(pos.x, BASE_Y, pos.z)
    c.node.rotation = cameraNode.worldRotation

    c.renderTimer = c.renderTimer + dt
end

--- 测试/调试用：当前是否在渲染节流窗口内
---@return boolean
function Cat.NeedsRender()
    local c = runtime_
    if c == nil then
        return false
    end
    if c.renderTimer >= RENDER_INTERVAL then
        c.renderTimer = 0.0
        return true
    end
    return false
end

return Cat
