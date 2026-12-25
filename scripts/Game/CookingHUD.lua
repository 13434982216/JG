-- 后厨做菜 HUD：顶部紧凑步骤条、左上出餐统计、中央飘字提示、翻炒/搅拌节奏条。
-- 只负责显示（pointerEvents 全部穿透），实际点击由 VirtualControls 的圆形动作按钮处理。
local UI = require("urhox-libs/UI")
local Widget = require("urhox-libs/UI/Core/Widget")
local AnimeUI = require("Game.AnimeUI")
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
---@type Label|nil
local servedLabel_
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

---@type Panel|nil
local ticketPanel_
---@type Panel|nil
local ticketHeader_
---@type Label|nil
local ticketNoLabel_
---@type Label|nil
local ticketTagLabel_
---@type Panel|nil
local ticketStatusPill_
---@type Label|nil
local ticketStatusLabel_
---@type Label|nil
local ticketAddrLabel_
---@type { row: Panel, name: Label, qty: Label }[]
local ticketItemRows_ = {}
---@type Label|nil
local ticketPriceLabel_
---@type Panel|nil
local ticketBarFill_
---@type Label|nil
local ticketActionLabel_
---@type string|nil
local ticketDishId_
local ticketLastPct_ = ""
local ticketHasData_ = false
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
    end

    titleLabel_ = UI.Label {
        text = "后厨备餐", fontSize = 18, fontWeight = "bold",
        fontColor = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 }, pointerEvents = "none",
        textStroke = { width = 1.5, color = { 255, 255, 255, 255 } },
        textShadow = { offsetX = 1.5, offsetY = 2.5, blur = 0, color = { C.ink[1], C.ink[2], C.ink[3], 90 } },
    }
    stepLabel_ = UI.Label {
        text = "", fontSize = 15, fontWeight = "bold", fontColor = TEXT_STEP,
        pointerEvents = "none",
    }
    hintLabel_ = UI.Label {
        text = "", fontSize = 12, fontColor = TEXT_HINT,
        pointerEvents = "none", marginTop = 1,
    }
    gauge_ = CookingGauge {
        width = 300, height = 32, marginTop = 6, visible = false,
        pointerEvents = "none",
    } --[[@as CookingGauge]]
    gaugeLabel_ = UI.Label {
        text = "", fontSize = 12, fontWeight = "bold", fontColor = ACCENT,
        pointerEvents = "none", marginTop = 1, visible = false,
    }
    card_ = UI.Panel {
        flexDirection = "column", alignItems = "center",
        paddingHorizontal = 18, paddingVertical = 9,
        backgroundColor = PANEL_BG, borderRadius = 18, borderWidth = 3,
        borderColor = PANEL_BORDER, pointerEvents = "none",
        boxShadow = AnimeUI.stickerShadow(4, 5, 130),
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 8,
                pointerEvents = "none",
                children = {
                    titleLabel_,
                    UI.Panel {
                        width = 2, height = 14, borderRadius = 1, backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 50 },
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

    servedLabel_ = UI.Label {
        text = "出餐 0/5", fontSize = 14, fontWeight = "bold", fontColor = TEXT_STEP, pointerEvents = "none",
    }
    coinsLabel_ = UI.Label {
        text = "¥0", fontSize = 14, fontWeight = "bold", fontColor = ACCENT,
        pointerEvents = "none",
        textStroke = { width = 1.5, color = { 255, 255, 255, 255 } },
    }
    statsPanel_ = UI.Panel {
        position = "absolute", top = 14, left = 14,
        flexDirection = "row", alignItems = "center", gap = 10,
        paddingHorizontal = 14, paddingVertical = 8,
        backgroundColor = PANEL_BG, borderRadius = 16, borderWidth = 3,
        borderColor = PANEL_BORDER, pointerEvents = "none",
        boxShadow = AnimeUI.stickerShadow(4, 5, 130),
        children = {
            servedLabel_,
            UI.Panel { width = 2, height = 14, borderRadius = 1, backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 50 } },
            coinsLabel_,
        },
    }

    -- 右上角「外卖订单小票风格」单张订单卡（紧贴 30:00 倒计时正下方，一单一单来，清爽零堆叠）
    local function MakeDashedLine()
        local dashes = {} ---@type Widget[]
        for _ = 1, 14 do
            dashes[#dashes + 1] = UI.Panel {
                width = 8, height = 1.6, borderRadius = 1,
                backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 52 },
                pointerEvents = "none",
            }
        end
        return UI.Panel {
            width = "100%", flexDirection = "row", alignItems = "center",
            justifyContent = "space-between", marginTop = 5, marginBottom = 5,
            pointerEvents = "none", children = dashes,
        }
    end

    ticketNoLabel_ = UI.Label {
        text = "#01", fontSize = 15, fontWeight = "bold",
        fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    ticketTagLabel_ = UI.Label {
        text = "堂食单", fontSize = 10.5, fontWeight = "bold",
        fontColor = { 82, 54, 24, 255 }, pointerEvents = "none",
    }
    ticketStatusLabel_ = UI.Label {
        text = "待制作", fontSize = 10, fontWeight = "bold",
        fontColor = { 255, 255, 255, 255 }, pointerEvents = "none",
        textStroke = { width = 1.4, color = PANEL_BORDER },
    }
    ticketStatusPill_ = UI.Panel {
        paddingHorizontal = 7, paddingVertical = 2, borderRadius = 9,
        backgroundColor = { C.coral[1], C.coral[2], C.coral[3], 255 },
        borderWidth = 1.8, borderColor = PANEL_BORDER,
        pointerEvents = "none", children = { ticketStatusLabel_ },
    }
    ticketHeader_ = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center",
        justifyContent = "space-between",
        paddingHorizontal = 10, paddingVertical = 6,
        backgroundColor = { C.sunny[1], C.sunny[2], C.sunny[3], 255 },
        borderRadius = 12, borderWidth = 2, borderColor = PANEL_BORDER,
        pointerEvents = "none",
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 6,
                pointerEvents = "none",
                children = { ticketNoLabel_, ticketTagLabel_ },
            },
            ticketStatusPill_,
        },
    }

    ticketAddrLabel_ = UI.Label {
        text = "送至：东前圆桌", fontSize = 11.5, fontWeight = "bold",
        fontColor = TEXT_STEP, marginTop = 6, pointerEvents = "none",
    }

    ticketItemRows_ = {}
    local itemRowWidgets = {} ---@type Widget[]
    for i = 1, 2 do
        local nameLbl = UI.Label {
            text = "", fontSize = 12.5, fontWeight = "bold",
            fontColor = TEXT_MAIN, pointerEvents = "none",
        }
        local qtyLbl = UI.Label {
            text = "x1", fontSize = 11.5, fontWeight = "bold",
            fontColor = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 },
            pointerEvents = "none",
        }
        local rowPanel = UI.Panel {
            width = "100%", flexDirection = "row", alignItems = "center",
            justifyContent = "space-between", marginTop = (i == 1) and 0 or 4,
            pointerEvents = "none", visible = false,
            children = { nameLbl, qtyLbl },
        }
        ticketItemRows_[i] = { row = rowPanel, name = nameLbl, qty = qtyLbl }
        itemRowWidgets[i] = rowPanel
    end

    ticketPriceLabel_ = UI.Label {
        text = "预计实收 ¥48", fontSize = 11.5, fontWeight = "bold",
        fontColor = ACCENT, pointerEvents = "none",
    }
    ticketBarFill_ = UI.Panel {
        width = "15%", height = 5, borderRadius = 2.5,
        backgroundColor = ACCENT, pointerEvents = "none",
    }
    local ticketBarOuter = UI.Panel {
        width = 58, height = 9, borderRadius = 4.5,
        backgroundColor = PANEL_BORDER, padding = 2, pointerEvents = "none",
        children = { ticketBarFill_ },
    }
    local summaryRow = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center",
        justifyContent = "space-between", pointerEvents = "none",
        children = { ticketPriceLabel_, ticketBarOuter },
    }

    ticketActionLabel_ = UI.Label {
        text = "点小票切菜 · 去案板开做", fontSize = 11, fontWeight = "bold",
        fontColor = TEXT_MAIN, textAlign = "center", pointerEvents = "none",
    }
    local actionBar = UI.Panel {
        width = "100%", marginTop = 6,
        paddingHorizontal = 8, paddingVertical = 5,
        backgroundColor = { 255, 243, 206, 255 },
        borderRadius = 10, borderWidth = 1.8, borderColor = PANEL_BORDER,
        alignItems = "center", justifyContent = "center", pointerEvents = "none",
        children = { ticketActionLabel_ },
    }

    ticketPanel_ = UI.Panel {
        position = "absolute", top = 54, right = 14, width = 230,
        flexDirection = "column", alignItems = "stretch",
        paddingHorizontal = 10, paddingVertical = 9,
        backgroundColor = PANEL_BG, borderRadius = 18, borderWidth = 3,
        borderColor = PANEL_BORDER, visible = false,
        boxShadow = AnimeUI.stickerShadow(4, 5, 135),
        onClick = function()
            if ticketDishId_ ~= nil and onOrderCardClick_ ~= nil then
                onOrderCardClick_(ticketDishId_)
            end
        end,
        children = {
            ticketHeader_,
            ticketAddrLabel_,
            MakeDashedLine(),
            itemRowWidgets[1],
            itemRowWidgets[2],
            MakeDashedLine(),
            summaryRow,
            actionBar,
        },
    }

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
        text = "", fontSize = 20, fontWeight = "bold", fontColor = TEXT_MAIN,
        textAlign = "center", pointerEvents = "none",
    }
    toastPanel_ = UI.Panel {
        position = "absolute", top = 152, left = 0, right = 0,
        alignItems = "center", justifyContent = "center",
        pointerEvents = "none", visible = false,
        children = {
            UI.Panel {
                paddingHorizontal = 20, paddingVertical = 9,
                backgroundColor = PANEL_BG, borderRadius = 16,
                borderWidth = 3, borderColor = PANEL_BORDER, pointerEvents = "none",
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

    root_ = UI.Panel {
        width = "100%", height = "100%", pointerEvents = "box-none",
        children = {
            UI.Panel {
                position = "absolute", top = 12, left = 0, right = 0,
                alignItems = "center", pointerEvents = "box-none",
                children = { card_ },
            },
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

--- 设置右上角「外卖订单小票风格」单张订单卡（传入 nil 表示暂无订单，自动隐藏）
---@param ticket DeliveryOrderTicketData|nil
function CookingHUD.SetSingleOrderTicket(ticket)
    if ticketPanel_ == nil then
        return
    end
    if ticket == nil then
        ticketHasData_ = false
        ticketDishId_ = nil
        ticketPanel_:SetVisible(false)
        return
    end
    ticketHasData_ = true
    ticketDishId_ = ticket.dishId
    if ticketNoLabel_ ~= nil then ticketNoLabel_:SetText(ticket.orderNo or "#01") end
    if ticketTagLabel_ ~= nil then ticketTagLabel_:SetText(ticket.headerTag or "堂食单") end
    if ticketHeader_ ~= nil and ticket.headerBg ~= nil then
        ticketHeader_:SetStyle({ backgroundColor = ticket.headerBg })
    end
    if ticketStatusLabel_ ~= nil then ticketStatusLabel_:SetText(ticket.status or "") end
    if ticketStatusPill_ ~= nil and ticket.statusBg ~= nil then
        ticketStatusPill_:SetStyle({ backgroundColor = ticket.statusBg })
    end
    if ticketAddrLabel_ ~= nil then ticketAddrLabel_:SetText(ticket.address or "") end
    local items = ticket.items or {}
    for i = 1, 2 do
        local rw = ticketItemRows_[i]
        local it = items[i]
        if rw ~= nil then
            if it == nil then
                rw.row:SetVisible(false)
            else
                rw.row:SetVisible(true)
                local prefix = it.done and "✓ " or "○ "
                rw.name:SetText(prefix .. (it.name or ""))
                rw.name:SetStyle({
                    fontColor = it.done and { C.greenDeep[1], C.greenDeep[2], C.greenDeep[3], 255 } or TEXT_MAIN,
                })
                rw.qty:SetText(it.qty or "x1")
                rw.qty:SetStyle({
                    fontColor = it.done and { C.greenDeep[1], C.greenDeep[2], C.greenDeep[3], 255 }
                        or { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 },
                })
            end
        end
    end
    if ticketPriceLabel_ ~= nil then ticketPriceLabel_:SetText(ticket.priceText or "") end
    if ticketActionLabel_ ~= nil then ticketActionLabel_:SetText(ticket.actionText or "") end
    local pct = math.max(0, math.min(100, math.floor((ticket.progress or 0.0) * 100 + 0.5)))
    local pctStr = string.format("%d%%", pct)
    if ticketBarFill_ ~= nil and ticketLastPct_ ~= pctStr then
        ticketLastPct_ = pctStr
        ticketBarFill_:SetStyle({
            width = pctStr,
            backgroundColor = ticket.barColor or ACCENT,
        })
    end
    -- 外卖小票激活时自动隐藏旧 guidePanel_，避免右上角双面板重叠！
    if guidePanel_ ~= nil then
        guidePanel_:SetVisible(false)
    end
    ticketPanel_:SetVisible(groupVisible_)
end

---@return boolean
function CookingHUD.IsOrderTicketVisible()
    return groupVisible_ and ticketHasData_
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

--- 一次控制后厨 HUD 的全部面板（统计 / 指引 / 顶部步骤卡 / 箭头），
--- 前台烧烤接管画面时用它整组隐藏，离开后再整组恢复。
---@param visible boolean
function CookingHUD.SetGroupVisible(visible)
    groupVisible_ = visible and true or false
    if card_ ~= nil then
        card_:SetVisible(groupVisible_)
    end
    if statsPanel_ ~= nil then
        statsPanel_:SetVisible(groupVisible_)
    end
    if ticketPanel_ ~= nil then
        ticketPanel_:SetVisible(groupVisible_ and ticketHasData_)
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
    toastLabel_:SetText(text)
    toastPanel_:SetVisible(true)
    toastTimer_ = duration or 1.6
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
