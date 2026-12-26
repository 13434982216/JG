-- 后厨做菜 HUD：顶部紧凑步骤条、左上出餐统计、中央飘字提示、翻炒/搅拌节奏条。
-- 只负责显示（pointerEvents 全部穿透），实际点击由 VirtualControls 的圆形动作按钮处理。
local UI = require("urhox-libs/UI")
local Widget = require("urhox-libs/UI/Core/Widget")
local AnimeUI = require("Game.AnimeUI")
local PlateStock = require("Game.PlateStock")
local C = AnimeUI.C

local CookingHUD = {}

-- 动漫画风配色：奶白纸面 + 深靛粗描边 + 高饱和糖果色
local PANEL_BG = { C.paper[1], C.paper[2], C.paper[3], 255 }
local PANEL_BORDER = { C.ink[1], C.ink[2], C.ink[3], 255 }
local TEXT_MAIN = { 46, 34, 78, 255 }
local TEXT_STEP = { 96, 78, 126, 255 }
local TEXT_HINT = { 136, 118, 160, 255 }
local ACCENT = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 }

-- ===== 节奏条（绿区 + 往返指针） =====
local CookingGauge = Widget:Extend("CookingGauge")
---@class CookingGaugeProps : WidgetProps
---@field zoneHalf? number

---@class CookingGauge : Widget
---@field pointer_ number
---@field zoneHalf_ number
---@field flash_ number
---@field SetPointer fun(self: CookingGauge, p: number)
---@field SetZoneHalf fun(self: CookingGauge, half: number)
---@field SetFlash fun(self: CookingGauge, value: number)
function CookingGauge:Init(props)
    props = props or {}
    props.width = props.width or 300
    props.height = props.height or 32
    Widget.Init(self, props)
    self.pointer_ = 0.5
    self.zoneHalf_ = props.zoneHalf or 0.17
    self.flash_ = 0.0
end

---@param p number 0..1
function CookingGauge:SetPointer(p)
    self.pointer_ = p
end

---@param half number 绿区半宽（0..0.5）
function CookingGauge:SetZoneHalf(half)
    self.zoneHalf_ = half
end

---@param value number 0..1 命中时短暂高亮
function CookingGauge:SetFlash(value)
    self.flash_ = value
end

---@param nvg NVGContextWrapper
function CookingGauge:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local padX, padY = 4, 4
    local x, y = l.x + padX, l.y + padY
    local w, h = l.w - padX * 2, l.h - padY * 2
    local r = h * 0.5
    local flash = math.max(0.0, math.min(1.0, self.flash_))

    -- 漫画硬投影
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x + 2, y + 3, w, h, r)
    nvgFillColor(nvg, AnimeUI.rgba(C.ink, 70))
    nvgFill(nvg)
    -- 深靛底槽
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillColor(nvg, AnimeUI.rgba(C.ink))
    nvgFill(nvg)
    -- 内层奶油轨
    local ix, iy, iw, ih = x + 4, y + 4, w - 8, h - 8
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, ix, iy, iw, ih, ih * 0.5)
    nvgFillColor(nvg, AnimeUI.rgba(C.paper3))
    nvgFill(nvg)
    nvgStrokeColor(nvg, AnimeUI.rgba(C.ink, 200))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)
    -- 刻度线（25% / 75%）
    for _, f in ipairs({ 0.25, 0.75 }) do
        nvgBeginPath(nvg)
        nvgRect(nvg, ix + iw * f - 0.75, iy + ih * 0.25, 1.5, ih * 0.5)
        nvgFillColor(nvg, AnimeUI.rgba(C.ink, 40))
        nvgFill(nvg)
    end
    -- 绿色火候区（高饱和渐变 + 描边 + 高光）
    local cx = ix + iw * 0.5
    local half = iw * self.zoneHalf_
    local zh = ih - 4
    local zy = iy + 2
    local gTop = nvgLinearGradient(nvg, 0, zy, 0, zy + zh,
        nvgRGBA(math.floor(180 + 60 * flash), math.floor(246 + 10 * flash), math.floor(184 + 40 * flash), 255),
        nvgRGBA(math.floor(58 + 60 * flash), math.floor(196 + 30 * flash), math.floor(108 + 20 * flash), 255))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, cx - half, zy, half * 2, zh, zh * 0.5)
    nvgFillPaint(nvg, gTop)
    nvgFill(nvg)
    nvgStrokeColor(nvg, AnimeUI.rgba(C.greenDeep))
    nvgStrokeWidth(nvg, 2)
    nvgStroke(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, cx - half + 4, zy + 2.5, math.max(0, half * 2 - 8), zh * 0.32, zh * 0.16)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 130))
    nvgFill(nvg)
    if flash > 0.01 then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x - 2, y - 2, w + 4, h + 4, r + 2)
        nvgStrokeColor(nvg, nvgRGBA(255, 236, 150, math.floor(230 * flash)))
        nvgStrokeWidth(nvg, 3)
        nvgStroke(nvg)
    end
    -- 中心线
    nvgBeginPath(nvg)
    nvgRect(nvg, cx - 1, iy + 3, 2, ih - 6)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 170))
    nvgFill(nvg)

    -- 指针：白芯橙色胶囊 + 粗描边
    local p = math.max(0.0, math.min(1.0, self.pointer_))
    local px = ix + iw * p
    nvgBeginPath(nvg)
    nvgCircle(nvg, px, y + h * 0.5, 13 + 4 * flash)
    nvgFillColor(nvg, AnimeUI.rgba(C.sunnyDeep, math.floor(70 + 70 * flash)))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px - 6, y - 5, 12, h + 10, 6)
    nvgFillColor(nvg, AnimeUI.rgba(C.white))
    nvgFill(nvg)
    nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
    nvgStrokeWidth(nvg, 3)
    nvgStroke(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px - 2.5, y + 1, 5, h - 2, 2.5)
    nvgFillColor(nvg, AnimeUI.rgba(C.sunnyDeep))
    nvgFill(nvg)

    -- 外框粗描边
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
    nvgStrokeWidth(nvg, 3)
    nvgStroke(nvg)
end

-- ===== 屏幕指引箭头 =====
-- 目标在画面内：箭头直接悬在目标上方、朝下指向目标；
-- 目标不在画面内：箭头贴屏幕边缘，指向要转向/前进的方位。
local CookingArrow = Widget:Extend("CookingArrow")
---@class CookingArrowProps : WidgetProps

---@class CookingArrow : Widget
---@field u_ number
---@field v_ number
---@field angle_ number
---@field anchored_ boolean
---@field label_ string
---@field distance_ number
---@field shown_ boolean
---@field pulse_ number
---@field SetArrow fun(self: CookingArrow, shown: boolean, u: number, v: number, angle: number, anchored: boolean, label: string, distance: number)
---@field Advance fun(self: CookingArrow, dt: number)
function CookingArrow:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or "100%"
    Widget.Init(self, props)
    self.u_ = 0.5
    self.v_ = 0.5
    self.angle_ = 0.0
    self.anchored_ = false
    self.label_ = ""
    self.distance_ = 0.0
    self.shown_ = false
    self.pulse_ = 0.0
end

---@param shown boolean
---@param u number 屏幕横向归一化坐标 0..1（目标点或边缘点）
---@param v number 屏幕纵向归一化坐标 0..1
---@param angle number 箭头旋转角（0 = 朝上，顺时针为正；画面内锚定时传 pi 朝下）
---@param anchored boolean true = 画面内锚定在目标上方
---@param label string
---@param distance number
function CookingArrow:SetArrow(shown, u, v, angle, anchored, label, distance)
    self.shown_ = shown
    self.u_ = u
    self.v_ = v
    self.angle_ = angle
    self.anchored_ = anchored
    self.label_ = label
    self.distance_ = distance
    self:SetVisible(shown)
end

---@param dt number
function CookingArrow:Advance(dt)
    self.pulse_ = self.pulse_ + dt
end

---@param nvg NVGContextWrapper
---@param sx number
---@param sy number
---@param scale number
local function DrawGuideArrowShape(nvg, sx, sy, scale)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, sx, sy - 30 * scale)
    nvgLineTo(nvg, sx + 20 * scale, sy + 2 * scale)
    nvgLineTo(nvg, sx + 8 * scale, sy + 2 * scale)
    nvgLineTo(nvg, sx + 8 * scale, sy + 24 * scale)
    nvgLineTo(nvg, sx - 8 * scale, sy + 24 * scale)
    nvgLineTo(nvg, sx - 8 * scale, sy + 2 * scale)
    nvgLineTo(nvg, sx - 20 * scale, sy + 2 * scale)
    nvgClosePath(nvg)
end

---@param nvg NVGContextWrapper
function CookingArrow:Render(nvg)
    if not self.shown_ then
        return
    end
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local pulse = 0.5 + 0.5 * math.sin(self.pulse_ * 4.2)
    local ax = l.x + self.u_ * l.w
    local ay = l.y + self.v_ * l.h
    local bob = 0.0
    if self.anchored_ then
        ay = ay - 60
        bob = 4.0 * math.sin(self.pulse_ * 4.2)
    end
    ax = math.max(l.x + 64, math.min(l.x + l.w - 64, ax))
    ay = math.max(l.y + 78, math.min(l.y + l.h - 90, ay))

    -- 箭头（动漫画风：明黄渐变 + 深靛粗描边 + 白色高光）
    local scale = 1.0 * (1.0 + 0.05 * pulse)
    nvgSave(nvg)
    nvgTranslate(nvg, ax, ay + bob)
    nvgRotate(nvg, self.angle_)
    -- 外发光轮廓
    DrawGuideArrowShape(nvg, 0, 0, scale * (1.22 + 0.06 * pulse))
    nvgFillColor(nvg, AnimeUI.rgba(C.sunny, math.floor(40 + 30 * pulse)))
    nvgFill(nvg)
    -- 深靛粗描边打底
    DrawGuideArrowShape(nvg, 0, 0, scale)
    nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
    nvgStrokeWidth(nvg, 7)
    nvgStroke(nvg)
    -- 主体渐变
    local grad = nvgLinearGradient(nvg, 0, -30 * scale, 0, 24 * scale,
        AnimeUI.rgba(C.sunny), AnimeUI.rgba(C.sunnyDeep))
    DrawGuideArrowShape(nvg, 0, 0, scale)
    nvgFillPaint(nvg, grad)
    nvgFill(nvg)
    -- 内高光
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, 0, -25 * scale)
    nvgLineTo(nvg, 8 * scale, -2 * scale)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 190))
    nvgStrokeWidth(nvg, 2.5)
    nvgStroke(nvg)
    nvgRestore(nvg)

    -- 目标名称 + 距离胶囊（奶白贴纸 + 深靛描边 + 墨色字）
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 15)
    local text = string.format("%s · %d m", self.label_, math.floor(self.distance_ + 0.5))
    local _, bounds = nvgTextBounds(nvg, 0, 0, text, nil)
    local tw = bounds and (bounds[3] - bounds[1]) or 0
    local pw, ph = tw + 26, 29
    local px = math.max(l.x + 6, math.min(l.x + l.w - pw - 6, ax - pw * 0.5))
    local py = math.min(l.y + l.h - ph - 6, ay + 44)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px + 2, py + 3, pw, ph, 14)
    nvgFillColor(nvg, AnimeUI.rgba(C.ink, 70))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px, py, pw, ph, 14)
    nvgFillColor(nvg, AnimeUI.rgba(C.paper))
    nvgFill(nvg)
    nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
    nvgStrokeWidth(nvg, 2.2)
    nvgStroke(nvg)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, AnimeUI.rgba(C.ink))
    nvgText(nvg, px + pw * 0.5, py + ph * 0.5, text, nil)
end

-- ===== HUD 引用 =====
---@type Panel|nil
local root_
---@type Panel|nil
local card_
---@type Label|nil
local titleLabel_
---@type Label|nil
local stepLabel_
---@type Label|nil
local hintLabel_
---@type CookingGauge|nil
local gauge_
---@type Label|nil
local gaugeLabel_
---@type Panel|nil
local statsPanel_
---@type Panel|nil
local timerDot_
---@type Label|nil
local timerLabel_
---@type Label|nil
local servedLabel_
---@type Label|nil
local platesLabel_
---@type Label|nil
local coinsLabel_
---@type Panel|nil
local toastPanel_
---@type Label|nil
local toastLabel_
---@type Panel|nil
local guidePanel_
---@type Label|nil
local guideTitle_
---@type Label|nil
local guideFooter_
---@type CookingArrow|nil
local guideArrow_
---@type Label[]
local guideRows_ = {}
local GUIDE_ROW_COUNT = 5
---@type Panel|nil
local leaveFocusHost_
---@type (fun())|nil
local onLeaveFocusCb_
local leaveFocusVisible_ = false
-- 右上角「外卖订单小票风格」单张订单卡（一单一单来，取代旧右侧指引框）
---@class DeliveryOrderTicketData
---@field orderNo string        单号（如 "#01" 或 "收盘"）
---@field headerTag string      抬头短标（如 "堂食外卖单" / "餐桌收盘单"）
---@field headerBg number[]     抬头背景色 {r,g,b,a}
---@field status string         右上状态药丸（如 "待制作" / "制作中" / "待上酒" / "配送中" / "享用中" / "待收盘"）
---@field statusBg number[]     状态药丸底色 {r,g,b,a}
---@field address string        桌位/送达地（如 "送至：东前圆桌"）
---@field items { name: string, qty: string, done: boolean }[]
---@field priceText string      底部金额（如 "预计实收 ¥69"）
---@field actionText string     底部当前一步行动条文案（如 "点小票切菜 · 去案板开做"）
---@field progress number       0..1
---@field barColor number[]     {r,g,b,a}
---@field dishId? string        关联的后厨菜品 ID（点击小票可一键选中该菜）

local OrderReceiptWidget = Widget:Extend("OrderReceiptWidget")
---@class OrderReceiptWidget : Widget
---@field ticket_ DeliveryOrderTicketData|nil
---@field hovered_ boolean
---@field SetTicket fun(self: OrderReceiptWidget, ticket: DeliveryOrderTicketData|nil)

-- 伪条形码固定宽度序列（纯粹纸质外卖小票装饰，不依赖随机数保证稳定美观）
local BARCODE_WEIGHTS = {
    2, 1, 1, 3, 1, 2, 1, 1, 2, 3, 1, 1, 2, 1, 3, 1, 2, 1, 1, 2, 1, 3, 1, 2, 1, 2,
}

function OrderReceiptWidget:Init(props)
    props = props or {}
    props.width = props.width or 172
    props.height = props.height or 174
    Widget.Init(self, props)
    self.ticket_ = nil
    self.hovered_ = false
end

---@param ticket DeliveryOrderTicketData|nil
function OrderReceiptWidget:SetTicket(ticket)
    self.ticket_ = ticket
end

function OrderReceiptWidget:OnMouseEnter()
    self.hovered_ = true
end

function OrderReceiptWidget:OnMouseLeave()
    self.hovered_ = false
end

--- 绘出带上下热敏纸撕口锯齿的长方形纸张路径
---@param nvg NVGContextWrapper
---@param x number
---@param y number
---@param w number
---@param h number
---@param teeth integer
---@param toothH number
local function TracePaperPath(nvg, x, y, w, h, teeth, toothH)
    local step = w / teeth
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x, y + toothH)
    -- 顶边撕纸锯齿
    for i = 0, teeth - 1 do
        local x0 = x + i * step
        nvgLineTo(nvg, x0 + step * 0.5, y)
        nvgLineTo(nvg, x0 + step, y + toothH)
    end
    -- 右边直下
    nvgLineTo(nvg, x + w, y + h - toothH)
    -- 底边撕纸锯齿（从右向左）
    for i = teeth - 1, 0, -1 do
        local x1 = x + (i + 1) * step
        nvgLineTo(nvg, x1 - step * 0.5, y + h)
        nvgLineTo(nvg, x1 - step, y + h - toothH)
    end
    -- 左边直上闭合
    nvgClosePath(nvg)
end

---@param nvg NVGContextWrapper
---@param x number
---@param y number
---@param w number
---@param withNotches boolean
local function DrawReceiptDashedLine(nvg, x, y, w, withNotches)
    local dashW = 6.0
    local gapW = 4.0
    local cx = x + 10
    local endX = x + w - 10
    nvgBeginPath(nvg)
    while cx < endX do
        local nx = math.min(cx + dashW, endX)
        nvgMoveTo(nvg, cx, y)
        nvgLineTo(nvg, nx, y)
        cx = cx + dashW + gapW
    end
    nvgStrokeColor(nvg, nvgRGBA(138, 114, 86, 150))
    nvgStrokeWidth(nvg, 1.2)
    nvgStroke(nvg)
    if withNotches then
        -- 左右两侧半圆撕口小缺口（真实票据穿孔感）
        for _, sx in ipairs({ x, x + w }) do
            nvgBeginPath(nvg)
            nvgCircle(nvg, sx, y, 4.2)
            nvgFillColor(nvg, nvgRGBA(44, 34, 54, 175))
            nvgFill(nvg)
            nvgStrokeColor(nvg, nvgRGBA(72, 52, 38, 180))
            nvgStrokeWidth(nvg, 1.2)
            nvgStroke(nvg)
        end
    end
end

---@param nvg NVGContextWrapper
function OrderReceiptWidget:Render(nvg)
    local tk = self.ticket_
    if tk == nil then
        return
    end
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end

    local px = l.x + 4
    local py = l.y + 8
    local pw = l.w - 8
    local ph = l.h - 14
    local teeth = 18
    local toothH = 4.8

    -- 1. 纸张立体落影（沿锯齿轮廓投影）
    TracePaperPath(nvg, px + 3.5, py + 5.0, pw, ph, teeth, toothH)
    nvgFillColor(nvg, nvgRGBA(24, 18, 36, 98))
    nvgFill(nvg)

    -- 2. 热敏暖米黄纸张本体（微微悬停提亮）
    local hoverBoost = self.hovered_ and 4 or 0
    local paperGrad = nvgLinearGradient(nvg, px, py, px, py + ph,
        nvgRGBA(math.min(255, 254 + hoverBoost), math.min(255, 251 + hoverBoost), math.min(255, 240 + hoverBoost), 252),
        nvgRGBA(math.min(255, 243 + hoverBoost), math.min(255, 232 + hoverBoost), math.min(255, 210 + hoverBoost), 252))
    TracePaperPath(nvg, px, py, pw, ph, teeth, toothH)
    nvgFillPaint(nvg, paperGrad)
    nvgFill(nvg)

    -- 淡淡的复古纸面横向纤维微纹
    nvgBeginPath(nvg)
    for gy = py + 16, py + ph - 14, 14 do
        nvgMoveTo(nvg, px + 6, gy)
        nvgLineTo(nvg, px + pw - 6, gy)
    end
    nvgStrokeColor(nvg, nvgRGBA(168, 142, 106, 22))
    nvgStrokeWidth(nvg, 1.0)
    nvgStroke(nvg)

    -- 右下角微卷折角高光细节
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, px + pw - 16, py + ph - toothH)
    nvgLineTo(nvg, px + pw, py + ph - toothH - 16)
    nvgLineTo(nvg, px + pw, py + ph - toothH)
    nvgClosePath(nvg)
    nvgFillColor(nvg, nvgRGBA(218, 198, 168, 95))
    nvgFill(nvg)

    -- 纸张深墨棕粗描边
    TracePaperPath(nvg, px, py, pw, ph, teeth, toothH)
    nvgStrokeColor(nvg, nvgRGBA(62, 44, 34, 240))
    nvgStrokeWidth(nvg, 2.2)
    nvgStroke(nvg)

    -- 顶部小圆图钉 / 票夹钉（把纸质外卖小票牢牢钉在出餐板上）
    local pinX = px + pw * 0.5
    local pinY = py + 4.5
    nvgBeginPath(nvg)
    nvgCircle(nvg, pinX + 1.2, pinY + 2.0, 5.8)
    nvgFillColor(nvg, nvgRGBA(30, 22, 24, 95))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgCircle(nvg, pinX, pinY, 5.6)
    nvgFillColor(nvg, nvgRGBA(224, 78, 62, 255))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(62, 34, 28, 255))
    nvgStrokeWidth(nvg, 1.6)
    nvgStroke(nvg)
    nvgBeginPath(nvg)
    nvgCircle(nvg, pinX - 1.6, pinY - 1.6, 1.8)
    nvgFillColor(nvg, nvgRGBA(255, 232, 220, 220))
    nvgFill(nvg)

    local padX = 9.5
    local leftX = px + padX
    local rightX = px + pw - padX
    local innerW = pw - padX * 2
    nvgFontFace(nvg, "sans")

    -- 3. 顶头店名小票横标
    local yTopBrand = py + 14.5
    nvgFontSize(nvg, 8.2)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(134, 102, 74, 230))
    local brandText = "— 烧烤酒馆 · " .. (tk.headerTag or "堂食点单") .. " —"
    nvgText(nvg, px + pw * 0.5, yTopBrand, brandText, nil)

    -- 4. 粗黑单号（#01） + 复古微斜印章
    local yNo = py + 29.5
    nvgFontSize(nvg, 17.0)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(44, 30, 24, 255))
    local orderNoStr = tk.orderNo or "#01"
    nvgText(nvg, leftX, yNo, orderNoStr, nil)
    nvgText(nvg, leftX + 0.5, yNo, orderNoStr, nil)

    -- 复古双线手盖状态印章（微斜 -6°）
    local sc = tk.statusBg or { 226, 76, 62, 255 }
    local sr, sg, sb = sc[1] or 226, sc[2] or 76, sc[3] or 62
    local stampCx = rightX - 22
    local stampCy = yNo - 0.6
    nvgSave(nvg)
    nvgTranslate(nvg, stampCx, stampCy)
    nvgRotate(nvg, math.rad(-6.0))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, -22, -8.2, 44, 16.4, 2.8)
    nvgFillColor(nvg, nvgRGBA(sr, sg, sb, 28))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(sr, sg, sb, 228))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, -19.8, -6.2, 39.6, 12.4, 1.8)
    nvgStrokeColor(nvg, nvgRGBA(sr, sg, sb, 130))
    nvgStrokeWidth(nvg, 0.75)
    nvgStroke(nvg)
    nvgFontSize(nvg, 8.6)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(sr, sg, sb, 245))
    nvgText(nvg, 0, 0.2, tk.status or "新订单", nil)
    nvgRestore(nvg)

    -- 5. 带两侧穿孔缺口的虚线撕裂线
    DrawReceiptDashedLine(nvg, px, py + 41.5, pw, true)

    -- 6. 桌位地址行 + 备注行
    nvgFontSize(nvg, 9.5)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(58, 42, 34, 255))
    nvgText(nvg, leftX, py + 51.5, tk.address or "", nil)

    nvgFontSize(nvg, 7.8)
    nvgFillColor(nvg, nvgRGBA(136, 114, 92, 225))
    local noteText = (tk.orderNo == "收盘") and "备注：顾客已离席，请收空餐盘" or "备注：现点现做，趁热放餐盘端出"
    nvgText(nvg, leftX, py + 62.5, noteText, nil)

    -- 7. 明细区细虚线 + 表头 + 菜品/酒水条目
    DrawReceiptDashedLine(nvg, px, py + 70, pw, false)
    nvgFontSize(nvg, 7.8)
    nvgFillColor(nvg, nvgRGBA(146, 122, 98, 220))
    nvgTextAlign(nvg, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE)
    nvgText(nvg, leftX, py + 78, "点单品项", nil)
    nvgTextAlign(nvg, NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE)
    nvgText(nvg, rightX, py + 78, "数量/状态", nil)

    local items = tk.items or {}
    local rowBaseY = py + 90
    for i = 1, 2 do
        local it = items[i]
        if it ~= nil then
            local ry = rowBaseY + (i - 1) * 15.2
            local bx, by, bs = leftX, ry - 4.2, 8.4
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, bx, by, bs, bs, 1.6)
            if it.done then
                nvgFillColor(nvg, nvgRGBA(58, 178, 104, 255))
                nvgFill(nvg)
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, bx + 1.9, by + 4.2)
                nvgLineTo(nvg, bx + 3.5, by + 6.1)
                nvgLineTo(nvg, bx + 6.6, by + 2.2)
                nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 255))
                nvgStrokeWidth(nvg, 1.45)
                nvgStroke(nvg)
            else
                nvgStrokeColor(nvg, nvgRGBA(92, 68, 52, 220))
                nvgStrokeWidth(nvg, 1.15)
                nvgStroke(nvg)
            end
            nvgFontSize(nvg, 10.4)
            nvgTextAlign(nvg, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE)
            if it.done then
                nvgFillColor(nvg, nvgRGBA(48, 146, 86, 255))
            else
                nvgFillColor(nvg, nvgRGBA(42, 28, 22, 255))
            end
            nvgText(nvg, leftX + 12, ry, it.name or "", nil)
            nvgFontSize(nvg, 9.6)
            nvgTextAlign(nvg, NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE)
            if it.done then
                nvgFillColor(nvg, nvgRGBA(48, 146, 86, 255))
            else
                nvgFillColor(nvg, nvgRGBA(198, 72, 46, 255))
            end
            nvgText(nvg, rightX, ry, it.qty or "x1", nil)
        end
    end

    -- 8. 合计区细虚线 + 实收金额 + 复古纸面进度条
    DrawReceiptDashedLine(nvg, px, py + 115.5, pw, false)
    local ySum = py + 125.5
    nvgFontSize(nvg, 9.8)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(196, 98, 24, 255))
    nvgText(nvg, leftX, ySum, tk.priceText or "", nil)

    local barW, barH = 44, 6.0
    local barX, barY = rightX - barW, ySum - barH * 0.5
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, barX, barY, barW, barH, 2.8)
    nvgFillColor(nvg, nvgRGBA(88, 66, 48, 42))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(88, 66, 48, 170))
    nvgStrokeWidth(nvg, 0.9)
    nvgStroke(nvg)
    local prog = math.max(0.0, math.min(1.0, tk.progress or 0.0))
    local fillW = math.max(4.0, (barW - 2.0) * prog)
    local bc = tk.barColor or { 236, 134, 46, 255 }
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, barX + 1.0, barY + 1.0, fillW, barH - 2.0, 2.0)
    nvgFillColor(nvg, nvgRGBA(bc[1] or 236, bc[2] or 134, bc[3] or 46, 255))
    nvgFill(nvg)

    -- 9. 纸底热敏小票条形码装饰
    local codeY = py + 134.5
    local codeH = 7.5
    local totalUnits = 0
    for _, wv in ipairs(BARCODE_WEIGHTS) do
        totalUnits = totalUnits + wv + 1
    end
    local unitW = (innerW - 10) / totalUnits
    local bxCur = leftX + 5
    nvgFillColor(nvg, nvgRGBA(58, 42, 34, 155))
    for i, wv in ipairs(BARCODE_WEIGHTS) do
        local bw = math.max(0.9, wv * unitW)
        if i % 2 == 1 then
            nvgBeginPath(nvg)
            nvgRect(nvg, bxCur, codeY, bw, codeH)
            nvgFill(nvg)
        end
        bxCur = bxCur + bw + unitW * 0.9
    end

    -- 10. 底部纸签行动提示栏
    local actY = py + 145.5
    local actH = 16.0
    local hbg = tk.headerBg or { 255, 224, 122, 255 }
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, leftX - 1, actY, innerW + 2, actH, 3.2)
    nvgFillColor(nvg, nvgRGBA(hbg[1] or 255, hbg[2] or 224, hbg[3] or 122, 165))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(88, 64, 44, 160))
    nvgStrokeWidth(nvg, 1.0)
    nvgStroke(nvg)
    nvgFontSize(nvg, 8.6)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(54, 34, 22, 255))
    nvgText(nvg, px + pw * 0.5, actY + actH * 0.5 + 0.3, tk.actionText or "", nil)
end

---@type OrderReceiptWidget|nil
local ticketPanel_
---@type Panel|nil
local cardHost_
---@type string|nil
local ticketDishId_
local ticketHasData_ = false
local ticketOverlayAllowed_ = true
local lastTicketTop_ = -1.0
local lastTicketRight_ = -1.0
local lastTicketCompact_ = false
local lastSafeLeft_ = -1.0
local lastSafeTop_ = -1.0
local TICKET_WIDTH = 172
local TICKET_HEIGHT = 174
local lastTimerText_ = ""
local lastTimerState_ = ""
local groupVisible_ = true
---@type (fun(dishId: string))|nil
local onOrderCardClick_
local toastTimer_ = 0.0
local gaugeFlash_ = 0.0
local built_ = false

local GUIDE_COLORS = {
    done = { C.greenDeep[1], C.greenDeep[2], C.greenDeep[3], 255 },
    current = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 },
    todo = { C.ink3[1], C.ink3[2], C.ink3[3], 255 },
    info = { C.ink2[1], C.ink2[2], C.ink2[3], 255 },
}
local GUIDE_PREFIX = {
    done = "✓ ",
    current = "▶ ",
    todo = "○ ",
    info = "· ",
}

function CookingHUD.Init()
    if built_ then
        return
    end
    built_ = true
    -- 加载页已提前初始化过 UI 时直接复用（同主题 / 同字体 / 同缩放）
    if UI.GetNVGContext() == nil then
        UI.Init({
            theme = "default-dark",
            fonts = { { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
                bold = "Fonts/MiSans-Regular.ttf",
            } } },
            scale = UI.Scale.DEFAULT,
        })
        if UI.Inspector ~= nil and UI.Inspector.Shutdown ~= nil then
            UI.Inspector.Shutdown()
        end
    end

    titleLabel_ = UI.Label {
        text = "后厨备餐", fontSize = 13.5, fontWeight = "bold",
        fontColor = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 }, pointerEvents = "none",
        textStroke = { width = 1.2, color = { 255, 255, 255, 255 } },
        textShadow = { offsetX = 1.0, offsetY = 1.6, blur = 0, color = { C.ink[1], C.ink[2], C.ink[3], 80 } },
    }
    stepLabel_ = UI.Label {
        text = "", fontSize = 11.8, fontWeight = "bold", fontColor = TEXT_STEP,
        pointerEvents = "none",
    }
    hintLabel_ = UI.Label {
        text = "", fontSize = 9.8, fontColor = TEXT_HINT,
        pointerEvents = "none", marginTop = 0,
    }
    gauge_ = CookingGauge {
        width = 240, height = 24, marginTop = 4, visible = false,
        pointerEvents = "none",
    } --[[@as CookingGauge]]
    gaugeLabel_ = UI.Label {
        text = "", fontSize = 10.2, fontWeight = "bold", fontColor = ACCENT,
        pointerEvents = "none", marginTop = 1, visible = false,
    }
    card_ = UI.Panel {
        flexDirection = "column", alignItems = "center",
        paddingHorizontal = 11, paddingVertical = 4,
        backgroundColor = PANEL_BG, borderRadius = 12, borderWidth = 2.2,
        borderColor = PANEL_BORDER, pointerEvents = "none",
        boxShadow = AnimeUI.stickerShadow(2.5, 3.5, 115),
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 5,
                pointerEvents = "none",
                children = {
                    titleLabel_,
                    UI.Panel {
                        width = 1.8, height = 10, borderRadius = 1, backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 50 },
                        pointerEvents = "none",
                    },
                    stepLabel_,
                },
            },
            hintLabel_,
            gauge_,
            gaugeLabel_,
        },
    }

    timerDot_ = UI.Panel {
        width = 7, height = 7, borderRadius = 3.5,
        backgroundColor = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 },
        borderWidth = 1.2, borderColor = PANEL_BORDER, pointerEvents = "none",
    }
    timerLabel_ = UI.Label {
        text = "第1晚 30:00", fontSize = 11.0, fontWeight = "bold", fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    servedLabel_ = UI.Label {
        text = "出餐 0/5", fontSize = 11.0, fontWeight = "bold", fontColor = TEXT_STEP, pointerEvents = "none",
    }
    platesLabel_ = UI.Label {
        text = "净盘 4/6", fontSize = 11.0, fontWeight = "bold",
        fontColor = { C.greenDeep[1], C.greenDeep[2], C.greenDeep[3], 255 },
        pointerEvents = "none",
    }
    coinsLabel_ = UI.Label {
        text = "¥0", fontSize = 11.0, fontWeight = "bold", fontColor = ACCENT,
        pointerEvents = "none",
        textStroke = { width = 1.2, color = { 255, 255, 255, 255 } },
    }
    statsPanel_ = UI.Panel {
        position = "absolute", top = 10, left = 10,
        flexDirection = "row", alignItems = "center", gap = 6,
        paddingHorizontal = 9, paddingVertical = 5,
        backgroundColor = PANEL_BG, borderRadius = 12, borderWidth = 2.2,
        borderColor = PANEL_BORDER, pointerEvents = "none",
        boxShadow = AnimeUI.stickerShadow(2.5, 3.5, 115),
        children = {
            timerDot_,
            timerLabel_,
            UI.Panel { width = 1.6, height = 10, borderRadius = 1, backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 50 } },
            servedLabel_,
            UI.Panel { width = 1.6, height = 10, borderRadius = 1, backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 50 } },
            platesLabel_,
            UI.Panel { width = 1.6, height = 10, borderRadius = 1, backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 50 } },
            coinsLabel_,
        },
    }
    local function SyncPlatesLabel(clean, total)
        if platesLabel_ == nil then return end
        if clean <= 0 then
            platesLabel_:SetText(string.format("净盘 0/%d·去洗碗!", total))
            platesLabel_:SetStyle({ fontColor = { C.redDeep[1], C.redDeep[2], C.redDeep[3], 255 } })
        elseif clean == 1 then
            platesLabel_:SetText(string.format("净盘 1/%d·告急", total))
            platesLabel_:SetStyle({ fontColor = ACCENT })
        else
            platesLabel_:SetText(string.format("净盘 %d/%d", clean, total))
            platesLabel_:SetStyle({ fontColor = { C.greenDeep[1], C.greenDeep[2], C.greenDeep[3], 255 } })
        end
    end
    SyncPlatesLabel(PlateStock.GetCleanCount(), PlateStock.GetTotal())
    PlateStock.OnChange(SyncPlatesLabel)

    -- 右上角「长方形复古热敏纸质外卖小票」（紧贴安全区右缘、位于顶部胶囊正下方，清爽利落绝不与中上选菜条相撞）
    ticketPanel_ = OrderReceiptWidget {
        position = "absolute", top = 58, right = 14, width = TICKET_WIDTH, height = TICKET_HEIGHT,
        visible = false,
        onClick = function()
            if ticketDishId_ ~= nil and onOrderCardClick_ ~= nil then
                onOrderCardClick_(ticketDishId_)
            end
        end,
    } --[[@as OrderReceiptWidget]]

    -- 保留旧 guidePanel_ 为隐藏兜底节点（仅在洗碗等无外卖订单时按需显示）
    guideTitle_ = UI.Label {
        text = "后厨操作", fontSize = 14, fontWeight = "bold",
        fontColor = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 }, pointerEvents = "none",
        textStroke = { width = 1.5, color = { 255, 255, 255, 255 } },
    }
    local guideChildren = { guideTitle_ }
    for i = 1, GUIDE_ROW_COUNT do
        local row = UI.Label {
            text = "", fontSize = 12.5, fontColor = TEXT_MAIN,
            pointerEvents = "none", marginTop = 3, visible = false,
            whiteSpace = "normal",
        }
        guideRows_[i] = row
        guideChildren[#guideChildren + 1] = row
    end
    guideFooter_ = UI.Label {
        text = "", fontSize = 11.5, fontColor = TEXT_HINT,
        pointerEvents = "none", marginTop = 5, visible = false,
        whiteSpace = "normal",
    }
    guideChildren[#guideChildren + 1] = guideFooter_
    guidePanel_ = UI.Panel {
        position = "absolute", top = 54, right = 14, width = 230,
        flexDirection = "column", alignItems = "flex-start",
        paddingHorizontal = 13, paddingVertical = 10,
        backgroundColor = PANEL_BG, borderRadius = 18, borderWidth = 3,
        borderColor = PANEL_BORDER, pointerEvents = "none", visible = false,
        boxShadow = AnimeUI.stickerShadow(4, 5, 130),
        children = guideChildren,
    }

    toastLabel_ = UI.Label {
        text = "", fontSize = 15.5, fontWeight = "bold", fontColor = TEXT_MAIN,
        textAlign = "center", pointerEvents = "none",
    }
    toastPanel_ = UI.Panel {
        position = "absolute", top = 104, left = 0, right = 0,
        alignItems = "center", justifyContent = "center",
        pointerEvents = "none", visible = false,
        children = {
            UI.Panel {
                paddingHorizontal = 16, paddingVertical = 7,
                backgroundColor = PANEL_BG, borderRadius = 14,
                borderWidth = 2.6, borderColor = PANEL_BORDER, pointerEvents = "none",
                boxShadow = AnimeUI.stickerShadow(3, 4, 130),
                children = { toastLabel_ },
            },
        },
    }

    guideArrow_ = CookingArrow {
        position = "absolute", top = 0, left = 0,
        width = "100%", height = "100%",
        pointerEvents = "none", visible = false,
    } --[[@as CookingArrow]]

    -- 视角锁定/聚焦时浮现的「离开」解除锁定胶囊按钮（悬浮于底部快捷条上方居中，零遮挡）
    local leaveBtn = UI.Button {
        text = "✕ 离开",
        height = 36,
        paddingHorizontal = 18,
        fontSize = 14,
        borderRadius = 18,
        backgroundColor = { C.coral[1], C.coral[2], C.coral[3], 255 },
        hoverBackgroundColor = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 },
        pressedBackgroundColor = { 188, 52, 68, 255 },
        textColor = { 255, 255, 255, 255 },
        borderWidth = 3,
        borderColor = PANEL_BORDER,
        boxShadow = AnimeUI.stickerShadow(3, 4, 145),
        onClick = function()
            if onLeaveFocusCb_ ~= nil then
                onLeaveFocusCb_()
            end
        end,
    }
    leaveFocusHost_ = UI.Panel {
        position = "absolute",
        bottom = 64,
        left = 0,
        right = 0,
        alignItems = "center",
        pointerEvents = "box-none",
        visible = false,
        children = { leaveBtn },
    }

    cardHost_ = UI.Panel {
        position = "absolute", top = 12, left = 0, right = 0,
        alignItems = "center", pointerEvents = "box-none",
        children = { card_ },
    }
    root_ = UI.Panel {
        width = "100%", height = "100%", pointerEvents = "box-none",
        children = {
            cardHost_,
            statsPanel_,
            ticketPanel_,
            guidePanel_,
            toastPanel_,
            guideArrow_,
            leaveFocusHost_,
        },
    }
    UI.SetRoot(root_)
    CookingHUD.SetVisible(false)
end

---@param cb fun(dishId: string)|nil
function CookingHUD.SetOnOrderCardClick(cb)
    onOrderCardClick_ = cb
end

--- 设置右上角「长方形纸质外卖小票」单张订单卡（传入 nil 表示暂无订单，自动隐藏）
--- 小票与后厨步骤栏独立：只要店里有顾客（且未打开首页/采购/装修等全屏遮罩），无论玩家身在前台、大厅、洗碗池还是后厨，始终清晰展示！
---@param ticket DeliveryOrderTicketData|nil
function CookingHUD.SetSingleOrderTicket(ticket)
    if ticketPanel_ == nil then
        return
    end
    if ticket == nil then
        ticketHasData_ = false
        ticketDishId_ = nil
        ticketPanel_:SetTicket(nil)
        ticketPanel_:SetVisible(false)
        return
    end
    ticketHasData_ = true
    ticketDishId_ = ticket.dishId
    ticketPanel_:SetTicket(ticket)
    -- 外卖纸质小票激活时自动隐藏旧 guidePanel_，避免右上角双面板重叠！
    if guidePanel_ ~= nil then
        guidePanel_:SetVisible(false)
    end
    ticketPanel_:SetVisible(ticketOverlayAllowed_)
end

--- 独立控制右侧外卖纸质订单小票的全局显示权限（仅在首页全景或全屏弹窗打开时传 false）
---@param allowed boolean
function CookingHUD.SetOrderTicketOverlayVisible(allowed)
    local a = allowed and true or false
    if ticketOverlayAllowed_ == a then
        return
    end
    ticketOverlayAllowed_ = a
    if ticketPanel_ ~= nil then
        ticketPanel_:SetVisible(ticketOverlayAllowed_ and ticketHasData_)
    end
end

--- 动态调整右侧纸质订单小票的 top / right 与紧凑缩放（手机横屏烧烤晚班时自动缩小让开右下动作按钮，绝不重叠）
---@param topPx number
---@param rightPx number
---@param compact? boolean
function CookingHUD.SetOrderTicketLayout(topPx, rightPx, compact)
    if ticketPanel_ == nil then
        return
    end
    local t = math.floor(topPx + 0.5)
    local r = math.floor(rightPx + 0.5)
    local c = compact and true or false
    if t == lastTicketTop_ and r == lastTicketRight_ and c == lastTicketCompact_ then
        return
    end
    lastTicketTop_ = t
    lastTicketRight_ = r
    lastTicketCompact_ = c
    ticketPanel_:SetStyle({ top = t, right = r, scale = c and 0.84 or 1.0 })
end

--- 更新合并在左上角后厨/大厅统计胶囊里的每晚营业倒计时（与前台左上角保持 100% 同步）
---@param nightNum integer
---@param remainSec number
---@param isPlaying boolean
---@param quota integer
function CookingHUD.SetNightTimer(nightNum, remainSec, isPlaying, quota)
    local _ = quota
    if timerLabel_ == nil then
        return
    end
    local sec = math.max(0, math.ceil(remainSec or 0))
    local mm = math.floor(sec / 60)
    local ss = sec % 60
    local txt = string.format("第%d晚 %02d:%02d", nightNum, mm, ss)
    if txt ~= lastTimerText_ then
        lastTimerText_ = txt
        timerLabel_:SetText(txt)
    end
    local urgent = isPlaying and sec <= 60
    local warn = isPlaying and (not urgent) and sec <= 180
    local stateKey = urgent and "urgent" or (warn and "warn" or (isPlaying and "play" or "idle"))
    if stateKey ~= lastTimerState_ then
        lastTimerState_ = stateKey
        if urgent then
            if timerDot_ ~= nil then timerDot_:SetStyle({ backgroundColor = { C.red[1], C.red[2], C.red[3], 255 } }) end
            timerLabel_:SetStyle({ fontColor = { C.redDeep[1], C.redDeep[2], C.redDeep[3], 255 } })
        elseif warn then
            if timerDot_ ~= nil then timerDot_:SetStyle({ backgroundColor = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 } }) end
            timerLabel_:SetStyle({ fontColor = { 196, 48, 32, 255 } })
        elseif isPlaying then
            if timerDot_ ~= nil then timerDot_:SetStyle({ backgroundColor = { C.green[1], C.green[2], C.green[3], 255 } }) end
            timerLabel_:SetStyle({ fontColor = TEXT_MAIN })
        else
            if timerDot_ ~= nil then timerDot_:SetStyle({ backgroundColor = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 } }) end
            timerLabel_:SetStyle({ fontColor = TEXT_STEP })
        end
    end
end

--- 同步顶部安全区边距（让左上统计胶囊与顶部步骤卡避开手机刘海/圆角，与右上倒计时齐平）
---@param safeLeftPx number
---@param safeTopPx number
function CookingHUD.ApplySafeInsets(safeLeftPx, safeTopPx)
    local l = math.floor(math.max(12, safeLeftPx) + 0.5)
    local t = math.floor(math.max(10, safeTopPx) + 0.5)
    if l == lastSafeLeft_ and t == lastSafeTop_ then
        return
    end
    lastSafeLeft_ = l
    lastSafeTop_ = t
    if statsPanel_ ~= nil then
        statsPanel_:SetStyle({ left = l, top = t })
    end
    if cardHost_ ~= nil then
        cardHost_:SetStyle({ top = t })
    end
    if toastPanel_ ~= nil then
        toastPanel_:SetStyle({ top = t + 94 })
    end
end

--- 返回右侧纸质外卖小票像素宽度（供选菜条精确预留右边界，绝不交叉重叠）
---@return integer
function CookingHUD.GetOrderTicketWidth()
    return TICKET_WIDTH
end

--- 将右侧纸质订单小票置于共享根节点最顶层，防止前台 3D 浮标（如「餐盘回收台」）漂过时遮盖小票文字
function CookingHUD.BringTicketToFront()
    if root_ ~= nil and ticketPanel_ ~= nil then
        root_:RemoveChild(ticketPanel_)
        root_:AddChild(ticketPanel_)
    end
end

---@return boolean
function CookingHUD.IsOrderTicketVisible()
    return ticketOverlayAllowed_ and ticketHasData_
end

---@param cb fun()|nil
function CookingHUD.SetOnLeaveFocus(cb)
    onLeaveFocusCb_ = cb
end

---@param visible boolean
function CookingHUD.SetLeaveFocusVisible(visible)
    local v = visible and true or false
    if leaveFocusVisible_ == v then
        return
    end
    leaveFocusVisible_ = v
    if leaveFocusHost_ ~= nil then
        leaveFocusHost_:SetVisible(v)
    end
end

---@return boolean
function CookingHUD.IsLeaveFocusVisible()
    return leaveFocusVisible_
end

---@param visible boolean 仅控制顶部步骤卡片（统计与右侧指引常驻）
function CookingHUD.SetVisible(visible)
    if card_ ~= nil then
        card_:SetVisible(visible)
    end
end

--- 共享 UI 根节点，供其他玩法 HUD 挂载叠加层（如前台烧烤）。
---@return Panel|nil
function CookingHUD.GetRoot()
    return root_
end

--- 一次控制后厨 HUD 的操作面板（统计 / 指引 / 顶部步骤卡 / 箭头），
--- 前台烧烤接管操作条时用它整组隐藏，离开后再恢复；右侧纸质外卖订单小票由 SetOrderTicketOverlayVisible 独立常驻控制。
---@param visible boolean
function CookingHUD.SetGroupVisible(visible)
    groupVisible_ = visible and true or false
    if card_ ~= nil then
        card_:SetVisible(groupVisible_)
    end
    if statsPanel_ ~= nil then
        statsPanel_:SetVisible(groupVisible_)
    end
    if guidePanel_ ~= nil then
        guidePanel_:SetVisible(groupVisible_ and (not ticketHasData_))
    end
    if not groupVisible_ then
        if guideArrow_ ~= nil then
            guideArrow_:SetVisible(false)
        end
        if toastPanel_ ~= nil then
            toastPanel_:SetVisible(false)
        end
    end
end

--- 右侧操作指引：标题 + 若干步骤行 + 底部提示
---@param title string
---@param lines { text: string, state: string }[]
---@param footer? string
function CookingHUD.SetGuide(title, lines, footer)
    if guidePanel_ == nil then
        return
    end
    -- 当右上角正在展示外卖小票风订单时，不覆盖显示旧指引框（洗碗区等需要时仍会先清掉或自动接管）
    if ticketHasData_ then
        guidePanel_:SetVisible(false)
        return
    end
    guidePanel_:SetVisible(groupVisible_)
    if guideTitle_ ~= nil then
        guideTitle_:SetText(title)
    end
    for i = 1, GUIDE_ROW_COUNT do
        local row = guideRows_[i]
        if row ~= nil then
            local item = lines[i]
            if item ~= nil then
                local state = item.state or "todo"
                local prefix = GUIDE_PREFIX[state] or "· "
                row:SetText(prefix .. item.text)
                row:SetStyle({ fontColor = GUIDE_COLORS[state] or GUIDE_COLORS.todo })
                row:SetVisible(true)
            else
                row:SetVisible(false)
            end
        end
    end
    if guideFooter_ ~= nil then
        local text = footer or ""
        guideFooter_:SetText(text)
        guideFooter_:SetVisible(text ~= "")
    end
end

---@param title string
---@param step string
---@param hint string
function CookingHUD.SetState(title, step, hint)
    if titleLabel_ ~= nil then
        titleLabel_:SetText(title)
    end
    if stepLabel_ ~= nil then
        stepLabel_:SetText(step)
    end
    if hintLabel_ ~= nil then
        hintLabel_:SetText(hint)
        hintLabel_:SetVisible(hint ~= "")
    end
end

---@param visible boolean
---@param pointer number
---@param zoneHalf number
---@param labelText string
function CookingHUD.SetGauge(visible, pointer, zoneHalf, labelText)
    if gauge_ ~= nil then
        gauge_:SetVisible(visible)
        if visible then
            gauge_:SetPointer(pointer)
            gauge_:SetZoneHalf(zoneHalf)
        end
    end
    if gaugeLabel_ ~= nil then
        gaugeLabel_:SetVisible(visible)
        if visible then
            gaugeLabel_:SetText(labelText)
        end
    end
end

---@param value number 0..1
function CookingHUD.FlashGauge(value)
    gaugeFlash_ = math.max(gaugeFlash_, value)
end

---@param served integer
---@param target integer
---@param coins integer
---@param prefix? string 默认为 "出餐"
function CookingHUD.SetStats(served, target, coins, prefix)
    if servedLabel_ ~= nil then
        servedLabel_:SetText(string.format("%s %d/%d", prefix or "出餐", served, target))
    end
    if coinsLabel_ ~= nil then
        coinsLabel_:SetText(string.format("¥%d", coins))
    end
end

---@param text string
---@param duration? number
function CookingHUD.Toast(text, duration)
    if toastLabel_ == nil or toastPanel_ == nil then
        return
    end
    local dur = duration or 1.6
    if text == nil or text == "" or dur <= 0.0 then
        toastPanel_:SetVisible(false)
        toastTimer_ = 0.0
        return
    end
    toastLabel_:SetText(text)
    toastPanel_:SetVisible(true)
    toastTimer_ = dur
end

--- 屏幕指引箭头：显示/隐藏、归一化屏幕位置、旋转角、是否画面内锚定、目标名称、距离（米）
---@param visible boolean
---@param u number
---@param v number
---@param angle number
---@param anchored boolean
---@param label string
---@param distance number
function CookingHUD.SetArrow(visible, u, v, angle, anchored, label, distance)
    if guideArrow_ ~= nil then
        guideArrow_:SetArrow(visible, u, v, angle, anchored, label, distance)
    end
end

---@param dt number
function CookingHUD.Update(dt)
    if guideArrow_ ~= nil then
        guideArrow_:Advance(dt)
    end
    if toastTimer_ > 0 then
        toastTimer_ = toastTimer_ - dt
        if toastTimer_ <= 0 then
            toastTimer_ = 0
            if toastPanel_ ~= nil then
                toastPanel_:SetVisible(false)
            end
        end
    end
    if gaugeFlash_ > 0 then
        gaugeFlash_ = math.max(0, gaugeFlash_ - dt * 2.8)
        if gauge_ ~= nil then
            gauge_:SetFlash(gaugeFlash_)
        end
    end
end

return CookingHUD
