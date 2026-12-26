-- 加载页：进入游戏前先下载并预加载全部图片 / 模型贴图 / 音效，完成后再搭建 3D 场景。
-- 流程：下载 DWP 媒体资源 → 逐帧预载进 ResourceCache → 搭建场景（HouseScene.Start）。
-- 视觉：严格按 1280×720 方案 B 底图（image/loading/frame_skjg.jpg）同坐标系绘制动态层，
-- 包含「烧烤酒馆」立体双描边主标题、三枚阶段标签、深蓝底槽横向渐变进度条与前端斜星芒、立体双描边百分比、单行状态文字与飘升火星。
local UI = require("urhox-libs/UI")
local Widget = require("urhox-libs/UI/Core/Widget")

local LoadingScreen = {}

local DESIGN_W = 1280.0
local DESIGN_H = 720.0

-- 加载页美术资源（在 resources.json 的 loading 预下载组中，启动即可用）
local FRAME_IMAGE = "image/loading/frame_skjg.jpg"

-- 进度权重与节奏
local DOWNLOAD_WEIGHT = 0.50
local PRELOAD_WEIGHT = 0.45
local BUILD_WEIGHT = 0.05
local PRELOAD_PER_FRAME = 3
local DOWNLOAD_TIMEOUT = 45.0
local BUILD_WAIT_FRAMES = 3
local MIN_SHOW_TIME = 0.6

-- =====================================================================
-- 绘制辅助（严格对齐 1280×720 原型坐标）
-- =====================================================================
---@param nvg NVGContextWrapper
---@param x number
---@param y number
---@param text string
---@param radius number
---@param steps integer
---@param color NVGcolor
local function StrokeRingText(nvg, x, y, text, radius, steps, color)
    nvgFillColor(nvg, color)
    for i = 0, steps - 1 do
        local a = (i / steps) * math.pi * 2.0
        nvgText(nvg, x + math.cos(a) * radius, y + math.sin(a) * radius, text, nil)
    end
end

---@param nvg NVGContextWrapper
---@param x number
---@param y number
---@param w number
---@param h number
---@param state string "done" | "active" | "todo"
---@param label string
---@param t number
local function DrawPhaseChip(nvg, x, y, w, h, state, label, t)
    local r = h * 0.5
    local cy = y + r

    -- 轻微底影
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y + 2.5, w, h, r)
    nvgFillColor(nvg, nvgRGBA(35, 24, 68, 36))
    nvgFill(nvg)

    -- 胶囊底色与描边
    local bgTop, bgBot, borderCol
    if state == "done" then
        bgTop = nvgRGBA(246, 253, 238, 255)
        bgBot = nvgRGBA(228, 246, 212, 255)
        borderCol = nvgRGBA(92, 166, 62, 255)
    elseif state == "active" then
        bgTop = nvgRGBA(255, 253, 238, 255)
        bgBot = nvgRGBA(254, 236, 196, 255)
        borderCol = nvgRGBA(232, 142, 32, 255)
    else
        bgTop = nvgRGBA(250, 249, 248, 255)
        bgBot = nvgRGBA(236, 233, 232, 255)
        borderCol = nvgRGBA(180, 173, 178, 255)
    end
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, x, y, x, y + h, bgTop, bgBot))
    nvgFill(nvg)
    nvgStrokeColor(nvg, borderCol)
    nvgStrokeWidth(nvg, 2.8)
    nvgStroke(nvg)

    -- 左侧状态圆标
    local cx = x + 26
    local cr = 17.0
    if state == "done" then
        nvgBeginPath(nvg)
        nvgCircle(nvg, cx, cy, cr)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, cx, cy - cr, cx, cy + cr,
            nvgRGBA(106, 224, 48, 255), nvgRGBA(38, 166, 28, 255)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(36, 126, 26, 255))
        nvgStrokeWidth(nvg, 2.0)
        nvgStroke(nvg)
        -- 顶部高光
        nvgBeginPath(nvg)
        nvgEllipse(nvg, cx, cy - cr * 0.42, cr * 0.55, cr * 0.26)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 115))
        nvgFill(nvg)
        -- 粗白勾选矢量路径
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - 7.5, cy + 0.5)
        nvgLineTo(nvg, cx - 2.0, cy + 6.5)
        nvgLineTo(nvg, cx + 8.5, cy - 6.0)
        nvgLineCap(nvg, NVG_ROUND)
        nvgLineJoin(nvg, NVG_ROUND)
        nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 255))
        nvgStrokeWidth(nvg, 4.0)
        nvgStroke(nvg)
    elseif state == "active" then
        nvgBeginPath(nvg)
        nvgCircle(nvg, cx, cy, cr)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, cx, cy - cr, cx, cy + cr,
            nvgRGBA(255, 214, 62, 255), nvgRGBA(244, 134, 24, 255)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(186, 92, 16, 255))
        nvgStrokeWidth(nvg, 2.0)
        nvgStroke(nvg)
        -- 顶部高光
        nvgBeginPath(nvg)
        nvgEllipse(nvg, cx, cy - cr * 0.42, cr * 0.55, cr * 0.26)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 115))
        nvgFill(nvg)
        -- 旋转白色进度弧
        local a0 = t * 4.5
        nvgBeginPath(nvg)
        nvgArc(nvg, cx, cy, 8.0, a0, a0 + math.pi * 1.35, NVG_CW)
        nvgLineCap(nvg, NVG_ROUND)
        nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 245))
        nvgStrokeWidth(nvg, 3.4)
        nvgStroke(nvg)
    else
        nvgBeginPath(nvg)
        nvgCircle(nvg, cx, cy, cr)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, cx, cy - cr, cx, cy + cr,
            nvgRGBA(220, 217, 216, 255), nvgRGBA(202, 198, 197, 255)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(170, 163, 168, 255))
        nvgStrokeWidth(nvg, 2.0)
        nvgStroke(nvg)
    end

    -- 粗体深靛标签文字（紧致 0.45px 四向微加粗，边缘锐利不发虚）
    local tx = x + 52 + (w - 64) * 0.5
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 27)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
    local textCol = nvgRGBA(35, 26, 68, 255)
    StrokeRingText(nvg, tx, cy + 0.5, label, 0.45, 4, textCol)
    nvgFillColor(nvg, textCol)
    nvgText(nvg, tx, cy + 0.5, label, nil)
end

---@param nvg NVGContextWrapper
---@param x number
---@param y number
---@param w number
---@param h number
---@param progress number
---@param t number
local function DrawProgressBar(nvg, x, y, w, h, progress, t)
    local r = h * 0.5
    local p = math.max(0.0, math.min(1.0, progress))

    -- 底部柔和硬投影
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y + 4, w, h, r)
    nvgFillColor(nvg, nvgRGBA(26, 18, 58, 55))
    nvgFill(nvg)

    -- 外框深靛底
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillColor(nvg, nvgRGBA(26, 22, 68, 255))
    nvgFill(nvg)

    -- 内层深蓝靛底槽（严格对照原型图）
    local pad = 5.5
    local ix, iy, iw, ih = x + pad, y + pad, w - pad * 2, h - pad * 2
    local ir = ih * 0.5
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, ix, iy, iw, ih, ir)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ix, iy, ix, iy + ih,
        nvgRGBA(46, 48, 112, 255), nvgRGBA(62, 62, 130, 255)))
    nvgFill(nvg)
    -- 内槽顶部微暗边
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, ix + 1, iy + 1, iw - 2, ih - 2, ir - 1)
    nvgStrokeColor(nvg, nvgRGBA(20, 18, 56, 140))
    nvgStrokeWidth(nvg, 2.5)
    nvgStroke(nvg)

    -- 填充条（横向金黄 → 暖橙 → 橘红渐变 + 顶部圆润亮白高光 + 前端斜星芒）
    if p > 0.005 then
        local fw = math.min(iw, math.max(ih, iw * p))
        nvgSave(nvg)
        -- 用圆角路径画横向渐变填充（随当前填充长度从金黄过渡到热辣橘红）
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, ix, iy, fw, ih, ir)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, ix, iy, ix + math.max(fw, 140), iy,
            nvgRGBA(255, 220, 62, 255), nvgRGBA(254, 74, 34, 255)))
        nvgFill(nvg)

        -- 中段叠加一层柔暖橙过渡，更饱满
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, ix, iy, fw, ih, ir)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, ix, iy, ix, iy + ih,
            nvgRGBA(255, 245, 160, 75), nvgRGBA(210, 48, 20, 55)))
        nvgFill(nvg)

        -- 顶部亮白反光高光带
        local hw = math.max(0, fw - 16)
        if hw > 4 then
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, ix + 8, iy + 4, hw, ih * 0.28, ih * 0.14)
            nvgFillPaint(nvg, nvgLinearGradient(nvg, ix, iy + 4, ix, iy + 4 + ih * 0.28,
                nvgRGBA(255, 255, 255, 155), nvgRGBA(255, 255, 255, 20)))
            nvgFill(nvg)
        end

        -- 流动高光
        if p < 0.995 and fw > 48 then
            local sweep = (t * 0.42) % 1.0
            local sx = ix + 10 + sweep * (fw - 36)
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, sx, iy + 3, 18, ih - 6, 9)
            nvgFillColor(nvg, nvgRGBA(255, 255, 240, 65))
            nvgFill(nvg)
        end
        nvgRestore(nvg)

        -- 前端斜向金色星芒闪光（还原原型图那道斜切闪光）
        local fx = ix + fw - ir * 0.45
        local fy = iy + ir
        local pulse = 0.85 + 0.15 * math.sin(t * 7.0)
        -- 径向暖光晕
        nvgBeginPath(nvg)
        nvgCircle(nvg, fx, fy, 36 * pulse)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, fx, fy, 0, 36 * pulse,
            nvgRGBA(255, 232, 130, 175), nvgRGBA(255, 180, 60, 0)))
        nvgFill(nvg)
        -- 倾斜 15° 的细长菱形光束（竖长 + 横短）
        nvgSave(nvg)
        nvgTranslate(nvg, fx, fy)
        nvgRotate(nvg, math.rad(16))
        -- 竖向斜光束（上下略微探出进度条边框，和原型图一致）
        local lenV = 42 * pulse
        local widV = 4.6
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, 0, -lenV)
        nvgLineTo(nvg, widV, 0)
        nvgLineTo(nvg, 0, lenV)
        nvgLineTo(nvg, -widV, 0)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(255, 248, 200, 235))
        nvgFill(nvg)
        -- 横向短光束
        local lenH = 18 * pulse
        local widH = 3.8
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, -lenH, 0)
        nvgLineTo(nvg, 0, widH)
        nvgLineTo(nvg, lenH, 0)
        nvgLineTo(nvg, 0, -widH)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(255, 250, 220, 225))
        nvgFill(nvg)
        -- 中心纯白亮核
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, 5.2 * pulse)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 250))
        nvgFill(nvg)
        nvgRestore(nvg)
    end

    -- 外框粗深靛描边
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgStrokeColor(nvg, nvgRGBA(24, 18, 62, 255))
    nvgStrokeWidth(nvg, 4.5)
    nvgStroke(nvg)
end

---@param nvg NVGContextWrapper
local function DrawTitleBanner(nvg)
    -- 严格对齐木牌「炭火烧烤 · 铁锅炒饭」正上方（DESIGN_W=1280, DESIGN_H=720）
    -- 分层绘制 4 字：先整体白贴纸外框 → 再整体午夜深靛立体框 → 最后胖润亮朱红字芯与果冻高光，
    -- 保证相邻字的外白边无缝融合，不互相遮挡红字主体。
    local chars = {
        { ch = "烧", x = 582.0, y = 165.0, rot = math.rad(-3.6) },
        { ch = "烤", x = 704.0, y = 155.0, rot = math.rad(-1.2) },
        { ch = "酒", x = 826.0, y = 155.0, rot = math.rad(1.2)  },
        { ch = "馆", x = 948.0, y = 165.0, rot = math.rad(3.6)  },
    }

    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 114)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)

    ---@param drawFn fun(ch: string)
    local function forEachChar(drawFn)
        for _, item in ipairs(chars) do
            nvgSave(nvg)
            nvgTranslate(nvg, item.x, item.y)
            nvgRotate(nvg, item.rot)
            drawFn(item.ch)
            nvgRestore(nvg)
        end
    end

    -- 1) 柔和底影
    forEachChar(function(ch)
        StrokeRingText(nvg, 1.5, 8.5, ch, 17.5, 18, nvgRGBA(16, 14, 52, 95))
    end)

    -- 2) 最外层圆润纯白贴纸大外圈（双圈实心填充，零缝隙）
    local pureWhite = nvgRGBA(255, 255, 255, 255)
    forEachChar(function(ch)
        StrokeRingText(nvg, 0, 1.5, ch, 17.0, 24, pureWhite)
        StrokeRingText(nvg, 0, 1.0, ch, 12.2, 18, pureWhite)
    end)

    -- 3) 内层厚实午夜深靛立体框（向下偏移形成漫画厚底 + 周边粗描边）
    local deepNavy = nvgRGBA(18, 22, 72, 255)
    forEachChar(function(ch)
        StrokeRingText(nvg, 0, 4.2, ch, 9.6, 20, deepNavy)
        StrokeRingText(nvg, 0, 0.5, ch, 9.4, 20, deepNavy)
        StrokeRingText(nvg, 0, 0.0, ch, 5.2, 14, deepNavy)
    end)

    -- 4) 胖润高饱和亮朱红字芯（小半径环形撑胖笔画，还原卡通大标题体）
    local vividRed = nvgRGBA(252, 42, 24, 255)
    local deepRed = nvgRGBA(228, 28, 16, 255)
    forEachChar(function(ch)
        -- 下半微深朱红做立体底色
        StrokeRingText(nvg, 0, 1.6, ch, 3.0, 14, deepRed)
        -- 亮朱红主填充
        StrokeRingText(nvg, 0, 0.0, ch, 2.8, 14, vividRed)
        nvgFillColor(nvg, vividRed)
        nvgText(nvg, 0, 0, ch, nil)
        -- 顶部柔和亮橘粉果冻反光高光
        nvgFillColor(nvg, nvgRGBA(255, 138, 96, 120))
        nvgText(nvg, 0, -2.2, ch, nil)
    end)
end

---@param nvg NVGContextWrapper
---@param rightX number
---@param cy number
---@param pctText string
local function DrawPercentBadge(nvg, rightX, cy, pctText)
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 66)
    nvgTextLetterSpacing(nvg, 2.5)
    nvgTextAlign(nvg, NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE)

    -- 1) 底部漫画硬投影
    StrokeRingText(nvg, rightX + 2.0, cy + 5.0, pctText, 8.6, 16, nvgRGBA(28, 16, 56, 115))
    -- 2) 最外层厚深靛轮廓
    StrokeRingText(nvg, rightX, cy, pctText, 8.4, 20, nvgRGBA(34, 20, 62, 255))
    -- 3) 粗白贴纸内轮廓（直接衬托红字，还原原型图无黑内圈的胖润立体字）
    StrokeRingText(nvg, rightX, cy, pctText, 4.6, 16, nvgRGBA(255, 255, 255, 255))
    -- 4) 加粗珊瑚红填充（用同色小半径描边撑胖笔画）
    local redFill = nvgRGBA(253, 68, 66, 255)
    StrokeRingText(nvg, rightX, cy, pctText, 1.8, 14, redFill)
    nvgFillColor(nvg, redFill)
    nvgText(nvg, rightX, cy, pctText, nil)
    -- 5) 顶部微妙亮红高光感
    nvgFillColor(nvg, nvgRGBA(255, 134, 116, 105))
    nvgText(nvg, rightX, cy - 1.5, pctText, nil)
    nvgTextLetterSpacing(nvg, 0)
end

-- =====================================================================
-- 全屏自绘控件：同坐标系绘制原型底图 + 动态加载区 + 柔和火星
-- =====================================================================
local LoadingCanvas = Widget:Extend("LoadingCanvas")
---@class LoadingCanvasProps : WidgetProps
---@class LoadingCanvas : Widget
---@field progress_ number
---@field phase_ string
---@field statusText_ string
---@field time_ number
---@field frameHandle_ integer
---@field SetState fun(self: LoadingCanvas, progress: number, phase: string, statusText: string, time: number)
---@field Release fun(self: LoadingCanvas)
function LoadingCanvas:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or "100%"
    Widget.Init(self, props)
    self.progress_ = 0.0
    self.phase_ = "download"
    self.statusText_ = "正在准备资源…"
    self.time_ = 0.0
    self.frameHandle_ = 0
end

function LoadingCanvas:Release()
    if self.frameHandle_ and self.frameHandle_ > 0 then
        local nvg = UI.GetNVGContext()
        if nvg ~= nil then
            nvgDeleteImage(nvg, self.frameHandle_)
        end
        self.frameHandle_ = 0
    end
end

---@param progress number
---@param phase string
---@param statusText string
---@param time number
function LoadingCanvas:SetState(progress, phase, statusText, time)
    self.progress_ = math.max(0.0, math.min(1.0, progress))
    self.phase_ = phase
    self.statusText_ = statusText
    self.time_ = time
end

---@param nvg NVGContextWrapper
function LoadingCanvas:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local x, y, w, h = l.x, l.y, l.w, l.h
    local t = self.time_

    -- 底层夜空→暖地渐变兜底（极端屏比超出 16:9 画布时自然衔接）
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, h)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, x, y, x, y + h,
        nvgRGBA(18, 16, 54, 255), nvgRGBA(44, 24, 42, 255)))
    nvgFill(nvg)

    -- 在 16:9 ~ 20:9（桌面与主流手机横屏）尽量 cover 铺满，同时保证安全区（标题 / 吉祥物 / 小提示）绝不被裁
    local coverScale = math.max(w / DESIGN_W, h / DESIGN_H)
    local scale = math.min(coverScale, h / 580.0, w / 1160.0)
    local ox = x + (w - DESIGN_W * scale) * 0.5
    local oy = y + (h - DESIGN_H * scale) * 0.5

    nvgSave(nvg)
    nvgTranslate(nvg, ox, oy)
    nvgScale(nvg, scale, scale)

    -- 1) 原型图 B 2560×1440 超清底图（带 Mipmap：2K/Retina 1:1 超清，小屏缩小时无锯齿）
    if self.frameHandle_ <= 0 then
        local hImg = nvgCreateImage(nvg, FRAME_IMAGE, NVG_IMAGE_GENERATE_MIPMAPS)
        if hImg ~= nil and hImg > 0 then
            self.frameHandle_ = math.floor(hImg)
        end
    end
    local frameHandle = self.frameHandle_
    if frameHandle and frameHandle > 0 then
        nvgBeginPath(nvg)
        nvgRect(nvg, 0, 0, DESIGN_W, DESIGN_H)
        nvgFillPaint(nvg, nvgImagePattern(nvg, 0, 0, DESIGN_W, DESIGN_H, 0, frameHandle, 1.0))
        nvgFill(nvg)
        -- 若画布边缘落在屏幕内部（如 iPad 4:3 或超长屏），给露出的边加柔化过渡避免硬切线
        if ox > x + 1 then
            nvgBeginPath(nvg)
            nvgRect(nvg, 0, 0, 36, DESIGN_H)
            nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, 0, 36, 0,
                nvgRGBA(24, 18, 52, 220), nvgRGBA(24, 18, 52, 0)))
            nvgFill(nvg)
            nvgBeginPath(nvg)
            nvgRect(nvg, DESIGN_W - 36, 0, 36, DESIGN_H)
            nvgFillPaint(nvg, nvgLinearGradient(nvg, DESIGN_W - 36, 0, DESIGN_W, 0,
                nvgRGBA(24, 18, 52, 0), nvgRGBA(24, 18, 52, 220)))
            nvgFill(nvg)
        end
        if oy > y + 1 then
            nvgBeginPath(nvg)
            nvgRect(nvg, 0, 0, DESIGN_W, 36)
            nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, 0, 0, 36,
                nvgRGBA(18, 16, 54, 220), nvgRGBA(18, 16, 54, 0)))
            nvgFill(nvg)
            nvgBeginPath(nvg)
            nvgRect(nvg, 0, DESIGN_H - 36, DESIGN_W, 36)
            nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, DESIGN_H - 36, 0, DESIGN_H,
                nvgRGBA(44, 24, 42, 0), nvgRGBA(44, 24, 42, 220)))
            nvgFill(nvg)
        end
    end

    -- 1.5) 「烧烤酒馆」拱形立体双描边贴纸大标题
    DrawTitleBanner(nvg)

    -- 2) 三枚阶段标签（精确对齐原型坐标 y = 313..365）
    local curIdx = 1
    if self.phase_ == "preload" then
        curIdx = 2
    elseif self.phase_ == "build" then
        curIdx = 3
    end
    local function chipState(i)
        if i < curIdx then return "done" end
        if i == curIdx then return "active" end
        return "todo"
    end
    DrawPhaseChip(nvg, 471, 313, 182, 52, chipState(1), "下载资源", t)
    DrawPhaseChip(nvg, 673, 313, 228, 52, chipState(2), "载入贴图音效", t)
    DrawPhaseChip(nvg, 920, 313, 175, 52, chipState(3), "搭建场景", t)

    -- 3) 进度条（精确对齐原型坐标 x = 446..1108, y = 385..443）
    DrawProgressBar(nvg, 446, 385, 662, 58, self.progress_, t)

    -- 4) 超大立体百分比 + 右侧单行状态文字（精确对齐原型坐标 y ≈ 486）
    local pct = math.floor(self.progress_ * 100 + 0.5)
    DrawPercentBadge(nvg, 658, 486, string.format("%d%%", pct))

    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 31)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE)
    local statusCol = nvgRGBA(35, 26, 68, 255)
    StrokeRingText(nvg, 680, 489, self.statusText_, 0.45, 4, statusCol)
    nvgFillColor(nvg, statusCol)
    nvgText(nvg, 680, 489, self.statusText_, nil)

    -- 5) 柔和飘升火星（点缀在烤炉火焰和夜空周围，不挡卡片内容）
    for i = 1, 14 do
        local speed = 0.09 + (i % 4) * 0.025
        local ph = (t * speed + i * 0.19) % 1.0
        local ex = (i <= 7)
            and (130 + ((i * 37) % 140) + math.sin(t * 2.2 + i) * 14)
            or (60 + ((i * 193) % 1160) + math.sin(t * 1.1 + i) * 16)
        local ey = (i <= 7)
            and (400 - ph * 260)
            or (690 - ph * 640)
        -- 避开卡片右侧文字区
        if not (ex > 450 and ex < 1120 and ey > 150 and ey < 610) then
            local fade = (1.0 - ph) * (0.55 + 0.45 * math.sin(t * 5.0 + i * 1.7))
            local a = math.floor(200 * math.max(0.0, fade))
            local er = 1.8 + (i % 3) * 0.9
            nvgBeginPath(nvg)
            nvgCircle(nvg, ex, ey, er * 3.8)
            nvgFillColor(nvg, nvgRGBA(255, 170, 70, math.floor(a * 0.30)))
            nvgFill(nvg)
            nvgBeginPath(nvg)
            nvgCircle(nvg, ex, ey, er)
            nvgFillColor(nvg, nvgRGBA(255, 224, 140, a))
            nvgFill(nvg)
        end
    end

    nvgRestore(nvg)
end

-- =====================================================================
-- 加载状态与资源清单
-- =====================================================================
---@type Panel|nil
local root_
---@type LoadingCanvas|nil
local canvas_

---@type string[]
local resources_ = {}
local totalResources_ = 0
local nextLoadIndex_ = 1
local downloaded_ = false
local downloadRatio_ = 0.0
local downloadCompleted_ = 0
local downloadTotal_ = 0
local preloadRatio_ = 0.0
local shownRatio_ = 0.0
local phase_ = "download"
local elapsed_ = 0.0
local buildFrames_ = 0
local finished_ = false
---@type function|nil
local onDone_ = nil

--- 当前场景实际用到的 DWP 媒体资源清单（图片 / 模型贴图 / 音效）。
--- 模型 .mdl 与材质等属于引擎启动前预载的 render-blocking 资源，无需列入。
---@return string[]
local function BuildPreloadList()
    local list = {}
    local seen = {}
    ---@param path string
    local function add(path)
        if path ~= nil and not seen[path] then
            seen[path] = true
            list[#list + 1] = path
        end
    end

    -- 场景海报 / 烤炉炭床 / 厨房门帘
    add("image/bbq_poster_food1.jpg")
    add("image/bbq_poster_food2.jpg")
    add("image/tex_grill_bed.jpg")
    add("image/kitchen_curtain/noren_front_20261225024124.png")
    add("image/kitchen_curtain/noren_back_20261225024120.png")

    -- 烤串（生 / 熟，共 9 种烧烤食材）
    add("image/front_bbq/edited_bbq_skewer_lamb_raw_20261224104959.png")
    add("image/front_bbq/edited_bbq_skewer_wing_raw_20261224105024.png")
    add("image/front_bbq/edited_bbq_skewer_bun_raw_20261224105048.png")
    add("image/front_bbq/edited_bbq_skewer_gluten_raw_20261225020150.png")
    add("image/front_bbq/edited_bbq_skewer_sausage_raw_20261225020214.png")
    add("image/front_bbq/edited_bbq_skewer_eggplant_raw_20261225020238.png")
    add("image/front_bbq/edited_bbq_skewer_squid_raw_20261225020305.png")
    add("image/front_bbq/edited_bbq_skewer_shrimp_raw_20261225020335.png")
    add("image/front_bbq/edited_bbq_skewer_chive_raw_20261225020403.png")
    add("image/front_bbq/bbq_skewer_lamb_cooked_20261224104911.png")
    add("image/front_bbq/bbq_skewer_wing_cooked_20261224104911.png")
    add("image/front_bbq/bbq_skewer_bun_cooked_20261224104912.png")
    add("image/front_bbq/bbq_skewer_gluten_cooked_v2_20261225020049.png")
    add("image/front_bbq/bbq_skewer_sausage_cooked_v2_20261225020048.png")
    add("image/front_bbq/bbq_skewer_eggplant_cooked_20261225015956.png")
    add("image/front_bbq/bbq_skewer_squid_cooked_20261225015954.png")
    add("image/front_bbq/bbq_skewer_shrimp_cooked_v2_20261225020051.png")
    add("image/front_bbq/bbq_skewer_chive_cooked_20261225015956.png")

    -- 招牌 / 生串盒标签 / 酒水台标牌 / 托盘纸
    add("image/front_bbq/bbq_sign_A_flipv.png")
    add("image/front_bbq/bbq_sign_B_flipv.png")
    add("image/front_bbq/bbq_sign_C_flipv.png")
    add("image/front_bbq/bbq_sign_A_rot180.png")
    add("image/front_bbq/bbq_sign_B_rot180.png")
    add("image/front_bbq/bbq_sign_C_rot180.png")
    add("image/front_bbq/bbq_header_flipv.png")
    add("image/front_bbq/bbq_header_rot180.png")
    add("image/front_bbq/bbq_box_A_flipv.png")
    add("image/front_bbq/bbq_box_B_flipv.png")
    add("image/front_bbq/bbq_box_C_flipv.png")
    add("image/front_bbq/drink_sign_beer_flipv.png")
    add("image/front_bbq/drink_sign_baijiu_flipv.png")
    add("image/front_bbq/drink_sign_wine_flipv.png")
    add("image/front_bbq/drink_sign_whiskey_flipv.png")
    add("image/front_bbq/drink_sign_beer.png")
    add("image/front_bbq/drink_sign_baijiu.png")
    add("image/front_bbq/drink_sign_wine.png")
    add("image/front_bbq/drink_sign_whiskey.png")
    -- 店铺装修与叠楼实景参考效果图（12 张）
    add("image/renovation/floor_1f.png")
    add("image/renovation/floor_2f.png")
    add("image/renovation/floor_3f.png")
    add("image/renovation/floor_4f.png")
    add("image/renovation/theme_warm_wood.png")
    add("image/renovation/theme_kyoto_izakaya.png")
    add("image/renovation/theme_cyber_night.png")
    add("image/renovation/theme_luxury_brick.png")
    add("image/renovation/furn_booths.png")
    add("image/renovation/furn_lounge_bar.png")
    add("image/renovation/furn_lantern_wall.png")
    add("image/renovation/furn_balcony.png")
    add("image/renovation/whole_classic.png")
    add("image/renovation/whole_sakura_pink.png")
    add("image/renovation/whole_christmas.png")
    add("image/renovation/outdoor_umbrella_west.png")
    add("image/renovation/outdoor_umbrella_east.png")
    add("image/renovation/outdoor_light_strings.png")
    add("image/renovation/outdoor_menu_board.png")
    add("image/renovation/outdoor_fireworks.png")
    add("image/renovation/tex_white_stucco_wall.png")
    add("image/renovation/tex_cream_white_floor.png")
    add("image/renovation/tex_sakura_wood_floor.png")
    add("image/front_bbq/tray_return_sign_flipv.png")

    -- 取餐号码旗（A/B/C × 01-08，玩家侧与顾客侧两套）
    for _, L in ipairs({ "A", "B", "C" }) do
        for n = 1, 8 do
            add(string.format("image/front_bbq/flags/flag_%s_%02d_flipv.png", L, n))
            add(string.format("image/front_bbq/flags/flag_%s_%02d_rot180.png", L, n))
        end
    end

    -- 顾客模型贴图（全部 7 位不同长相着装的顾客）
    for _, id in ipairs({
        "51c12deaac074882bdca9f4afcd0bd8d",
        "30c94588db7a4e5785ea51070113566e",
        "0ba6b260bf9543dab8708309ff90d87e",
        "ef3e71d4766b4300b99b5f010d893c19",
        "e2a951956997421190d22cfc3e00e828",
        "9d8d882a572147628d28071761a45d5b",
        "a592f365667543b4b1b4991069bd8bc8",
    }) do
        add("model/" .. id .. "/Textures/" .. id .. "_00_D.jpg")
        add("model/" .. id .. "/Textures/" .. id .. "_00_N.png")
    end

    -- 3D 烧烤木炭模型贴图（3 种木炭造型）
    for _, id in ipairs({
        "0ac60bd8e49340038f8970587aad49bf",
        "81a32d57c6184220a3ec2a63a7a60fb2",
        "421de55a31664413a68ae41921b45e25",
    }) do
        add("model/" .. id .. "/Textures/" .. id .. "_00_D.jpg")
        add("model/" .. id .. "/Textures/" .. id .. "_00_N.png")
    end

    -- 烟花粒子贴图
    add("TextureBaker/star-spark.png")

    -- 音效
    add("audio/sfx/bell_ding.mp3")
    add("audio/sfx/chop_trotter.mp3")
    add("audio/sfx/dish_rinse.mp3")
    add("audio/sfx/dish_scrub.mp3")
    add("audio/sfx/dish_sparkle.mp3")
    add("audio/sfx/drink_clink.mp3")
    add("audio/sfx/drink_pour.mp3")
    add("audio/sfx/drink_spill.mp3")
    add("audio/sfx/stir_fry_beef.mp3")

    return list
end

---@param path string
---@return string|nil
local function ResourceTypeFor(path)
    local ext = path:match("%.([%w]+)$")
    ext = ext and ext:lower() or ""
    if ext == "png" or ext == "jpg" or ext == "jpeg" or ext == "tga" or ext == "dds" or ext == "webp" then
        return "Texture2D"
    elseif ext == "mp3" or ext == "ogg" or ext == "wav" then
        return "Sound"
    end
    return nil
end

local function EnsureUI()
    if UI.GetNVGContext() == nil then
        UI.Init({
            theme = "default-dark",
            fonts = { { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
                bold = "Fonts/MiSans-Regular.ttf",
            } } },
            scale = UI.Scale.DEFAULT,
        })
        -- 正式游玩模式：关闭 F9 UI Inspector 调试器
        if UI.Inspector ~= nil and UI.Inspector.Shutdown ~= nil then
            UI.Inspector.Shutdown()
        end
    end
end

local function BuildUI()
    if root_ ~= nil then
        return
    end
    canvas_ = LoadingCanvas {
        width = "100%", height = "100%",
        pointerEvents = "none",
    } --[[@as LoadingCanvas]]
    root_ = UI.Panel {
        width = "100%", height = "100%",
        pointerEvents = "auto",
        children = { canvas_ },
    }
    UI.SetRoot(root_)
end

local function StartDownloads()
    if #resources_ == 0 or cache.DownloadResources == nil then
        downloaded_ = true
        downloadRatio_ = 1.0
        return
    end
    local uris = {}
    for i, path in ipairs(resources_) do
        uris[i] = path
    end
    local ok, err = pcall(function()
        cache:DownloadResources(uris, function(success, failedCount)
            downloaded_ = true
            downloadRatio_ = 1.0
            if failedCount ~= nil and failedCount > 0 then
                print(string.format("[LoadingScreen] 资源下载完成，%d 项失败", failedCount))
            end
        end, function(completed, total, downloadedBytes, totalBytes)
            downloadCompleted_ = completed or 0
            downloadTotal_ = total or 0
            local p = 0.0
            if totalBytes ~= nil and totalBytes > 0 then
                p = downloadedBytes / totalBytes
            elseif total ~= nil and total > 0 then
                p = completed / total
            end
            downloadRatio_ = math.max(downloadRatio_, math.max(0.0, math.min(1.0, p)))
        end)
    end)
    if not ok then
        print("[LoadingScreen] 发起下载失败：" .. tostring(err))
        downloaded_ = true
        downloadRatio_ = 1.0
    end
end

---@param kind string
---@param path string
---@return Resource|nil
local function LoadCachedResource(kind, path)
    if kind == "Texture2D" then
        return cache:GetResource("Texture2D", path)
    elseif kind == "Sound" then
        return cache:GetResource("Sound", path)
    end
    return nil
end

local function PreloadStep()
    local loaded = 0
    while nextLoadIndex_ <= totalResources_ and loaded < PRELOAD_PER_FRAME do
        local path = resources_[nextLoadIndex_]
        nextLoadIndex_ = nextLoadIndex_ + 1
        loaded = loaded + 1
        local kind = ResourceTypeFor(path)
        if kind ~= nil then
            local ok, res = pcall(function()
                return LoadCachedResource(kind, path)
            end)
            if not ok or res == nil then
                print("[LoadingScreen] 预加载失败：" .. path .. " (" .. kind .. ")")
            end
        end
    end
    preloadRatio_ = (totalResources_ > 0)
        and math.max(0.0, math.min(1.0, (nextLoadIndex_ - 1) / totalResources_)) or 1.0
end

---@return number
local function TargetRatio()
    if phase_ == "download" then
        return downloadRatio_ * DOWNLOAD_WEIGHT
    elseif phase_ == "preload" then
        return DOWNLOAD_WEIGHT + preloadRatio_ * PRELOAD_WEIGHT
    elseif phase_ == "build" then
        local k = math.min(1.0, buildFrames_ / 2.0)
        return DOWNLOAD_WEIGHT + PRELOAD_WEIGHT + BUILD_WEIGHT * k
    end
    return 0.0
end

--- 显示加载页并开始预加载；全部完成后回调 onDone（用于搭建场景并进入游戏）。
---@param onDone function
function LoadingScreen.Show(onDone)
    finished_ = false
    onDone_ = onDone
    elapsed_ = 0.0
    buildFrames_ = 0
    downloaded_ = false
    downloadRatio_ = 0.0
    downloadCompleted_ = 0
    downloadTotal_ = 0
    preloadRatio_ = 0.0
    shownRatio_ = 0.0
    nextLoadIndex_ = 1
    phase_ = "download"

    EnsureUI()
    BuildUI()

    -- 过滤掉清单里不存在的资源，避免下载任务无谓失败
    resources_ = {}
    for _, path in ipairs(BuildPreloadList()) do
        local exists = true
        if cache ~= nil and cache.GetResInfo ~= nil then
            exists = (cache:GetResInfo(path) ~= nil)
            if not exists then
                print("[LoadingScreen] 跳过不存在的资源：" .. path)
            end
        end
        if exists then
            resources_[#resources_ + 1] = path
        end
    end
    totalResources_ = #resources_
    print(string.format("[LoadingScreen] 开始加载：%d 项资源", totalResources_))

    StartDownloads()
end

--- 每帧驱动：推进下载 / 预加载 / 进度条动画；完成后调用 onDone。
---@param dt number
function LoadingScreen.Update(dt)
    if finished_ or root_ == nil then
        return
    end
    elapsed_ = elapsed_ + dt

    if phase_ == "download" then
        if downloaded_ or elapsed_ >= DOWNLOAD_TIMEOUT then
            if not downloaded_ then
                print("[LoadingScreen] 下载超时，跳过等待继续加载")
                downloaded_ = true
                downloadRatio_ = 1.0
            end
            phase_ = "preload"
            buildFrames_ = 0
        end
    elseif phase_ == "preload" then
        PreloadStep()
        if nextLoadIndex_ > totalResources_ then
            phase_ = "build"
            buildFrames_ = 0
        end
    elseif phase_ == "build" then
        buildFrames_ = buildFrames_ + 1
    end

    local target = TargetRatio()
    if phase_ == "build" then
        shownRatio_ = 1.0
    else
        shownRatio_ = shownRatio_ + (target - shownRatio_) * math.min(1.0, dt * 10.0)
        if target >= 1.0 and shownRatio_ > 0.995 then
            shownRatio_ = 1.0
        end
    end

    local statusText
    if phase_ == "download" then
        local total = (downloadTotal_ > 0) and downloadTotal_ or totalResources_
        statusText = string.format("正在下载图片与音效… %d/%d",
            math.min(downloadCompleted_, total), total)
    elseif phase_ == "preload" then
        statusText = string.format("正在加载贴图与音效… %d/%d",
            math.min(nextLoadIndex_ - 1, totalResources_), totalResources_)
    else
        statusText = "正在搭建场景…"
    end

    if canvas_ ~= nil then
        canvas_:SetState(shownRatio_, phase_, statusText, elapsed_)
    end

    if phase_ == "build" and buildFrames_ >= BUILD_WAIT_FRAMES and elapsed_ >= MIN_SHOW_TIME then
        finished_ = true
        local cb = onDone_
        onDone_ = nil
        if cb ~= nil then
            cb()
        end
    end
end

--- 收起加载页（搭建场景时 CookingHUD 会接管 UI 根节点，并释放加载页大图显存）。
function LoadingScreen.Hide()
    if canvas_ ~= nil then
        canvas_:Release()
    end
    if root_ ~= nil and UI.GetRoot() == root_ then
        UI.SetRoot(nil)
    end
    root_ = nil
    canvas_ = nil
end

return LoadingScreen
