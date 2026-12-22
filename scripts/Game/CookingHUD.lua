-- 后厨做菜 HUD：顶部紧凑步骤条、左上出餐统计、中央飘字提示、翻炒/搅拌节奏条。
-- 只负责显示（pointerEvents 全部穿透），实际点击由 VirtualControls 的圆形动作按钮处理。
local UI = require("urhox-libs/UI")
local Widget = require("urhox-libs/UI/Core/Widget")

local CookingHUD = {}

local PANEL_BG = { 24, 16, 11, 216 }
local PANEL_BORDER = { 206, 162, 84, 140 }
local TEXT_MAIN = { 250, 238, 214, 255 }
local TEXT_STEP = { 232, 206, 160, 255 }
local TEXT_HINT = { 178, 156, 124, 255 }
local ACCENT = { 246, 192, 90, 255 }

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
    local padX, padY = 4, 3
    local x, y = l.x + padX, l.y + padY
    local w, h = l.w - padX * 2, l.h - padY * 2
    local r = h * 0.5
    local flash = math.max(0.0, math.min(1.0, self.flash_))

    -- 底槽
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillColor(nvg, nvgRGBA(12, 9, 7, 240))
    nvgFill(nvg)
    -- 刻度线（25% / 75%）
    for _, f in ipairs({ 0.25, 0.75 }) do
        nvgBeginPath(nvg)
        nvgRect(nvg, x + w * f - 0.5, y + h * 0.28, 1.0, h * 0.44)
        nvgFillColor(nvg, nvgRGBA(206, 162, 84, 70))
        nvgFill(nvg)
    end
    -- 绿色火候区（命中时提亮）
    local cx = x + w * 0.5
    local half = w * self.zoneHalf_
    local gTop = nvgLinearGradient(nvg, 0, y + 3, 0, y + h - 3,
        nvgRGBA(math.floor(126 + 70 * flash), math.floor(206 + 30 * flash), 128, 245),
        nvgRGBA(math.floor(62 + 50 * flash), math.floor(146 + 40 * flash), 76, 245))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, cx - half, y + 3, half * 2, h - 6, (h - 6) * 0.5)
    nvgFillPaint(nvg, gTop)
    nvgFill(nvg)
    if flash > 0.01 then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, cx - half - 2, y + 1, half * 2 + 4, h - 2, (h - 2) * 0.5)
        nvgStrokeColor(nvg, nvgRGBA(255, 240, 180, math.floor(210 * flash)))
        nvgStrokeWidth(nvg, 2)
        nvgStroke(nvg)
    end
    -- 中心线
    nvgBeginPath(nvg)
    nvgRect(nvg, cx - 1, y + 5, 2, h - 10)
    nvgFillColor(nvg, nvgRGBA(232, 248, 204, 150))
    nvgFill(nvg)

    -- 指针
    local p = math.max(0.0, math.min(1.0, self.pointer_))
    local px = x + w * p
    nvgBeginPath(nvg)
    nvgCircle(nvg, px, y + h * 0.5, 11 + 4 * flash)
    nvgFillColor(nvg, nvgRGBA(255, 196, 92, math.floor(70 + 60 * flash)))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px - 4.5, y - 4, 9, h + 8, 4.5)
    nvgFillColor(nvg, nvgRGBA(255, 242, 202, 255))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px - 4.5, y - 4, 9, h + 8, 4.5)
    nvgStrokeColor(nvg, nvgRGBA(120, 74, 22, 200))
    nvgStrokeWidth(nvg, 1.2)
    nvgStroke(nvg)

    -- 外框
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgStrokeColor(nvg, nvgRGBA(206, 162, 84, 170))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)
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
---@type Label[]
local guideRows_ = {}
local GUIDE_ROW_COUNT = 5
local toastTimer_ = 0.0
local gaugeFlash_ = 0.0
local built_ = false

local GUIDE_COLORS = {
    done = { 146, 204, 134, 255 },
    current = { 255, 228, 160, 255 },
    todo = { 158, 144, 122, 255 },
    info = { 236, 222, 196, 255 },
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
    UI.Init({
        theme = "default-dark",
        fonts = { { family = "sans", weights = {
            normal = "Fonts/MiSans-Regular.ttf",
            bold = "Fonts/MiSans-Regular.ttf",
        } } },
        scale = UI.Scale.DEFAULT,
    })

    titleLabel_ = UI.Label {
        text = "后厨备餐", fontSize = 18, fontWeight = "bold",
        fontColor = ACCENT, pointerEvents = "none",
    }
    stepLabel_ = UI.Label {
        text = "", fontSize = 15, fontColor = TEXT_STEP,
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
        text = "", fontSize = 12, fontColor = ACCENT,
        pointerEvents = "none", marginTop = 1, visible = false,
    }
    card_ = UI.Panel {
        flexDirection = "column", alignItems = "center",
        paddingHorizontal = 16, paddingVertical = 7,
        backgroundColor = PANEL_BG, borderRadius = 12, borderWidth = 1,
        borderColor = PANEL_BORDER, pointerEvents = "none",
        boxShadow = { { x = 0, y = 4, blur = 10, color = { 0, 0, 0, 80 } } },
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 8,
                pointerEvents = "none",
                children = {
                    titleLabel_,
                    UI.Panel {
                        width = 1, height = 12, backgroundColor = { 206, 162, 84, 120 },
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
        text = "出餐 0/5", fontSize = 14, fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    coinsLabel_ = UI.Label {
        text = "¥0", fontSize = 14, fontWeight = "bold", fontColor = ACCENT,
        pointerEvents = "none",
    }
    statsPanel_ = UI.Panel {
        position = "absolute", top = 14, left = 14,
        flexDirection = "row", alignItems = "center", gap = 10,
        paddingHorizontal = 12, paddingVertical = 6,
        backgroundColor = PANEL_BG, borderRadius = 10, borderWidth = 1,
        borderColor = PANEL_BORDER, pointerEvents = "none",
        boxShadow = { { x = 0, y = 3, blur = 8, color = { 0, 0, 0, 70 } } },
        children = {
            servedLabel_,
            UI.Panel { width = 1, height = 12, backgroundColor = { 206, 162, 84, 120 } },
            coinsLabel_,
        },
    }

    -- 右侧操作指引面板：列出当前菜品的全部步骤，高亮当前步骤
    guideTitle_ = UI.Label {
        text = "后厨做菜", fontSize = 14, fontWeight = "bold",
        fontColor = ACCENT, pointerEvents = "none",
    }
    local guideChildren = { guideTitle_ }
    for i = 1, GUIDE_ROW_COUNT do
        local row = UI.Label {
            text = "", fontSize = 13, fontColor = TEXT_MAIN,
            pointerEvents = "none", marginTop = 3, visible = false,
            whiteSpace = "normal",
        }
        guideRows_[i] = row
        guideChildren[#guideChildren + 1] = row
    end
    guideFooter_ = UI.Label {
        text = "", fontSize = 12, fontColor = TEXT_HINT,
        pointerEvents = "none", marginTop = 5, visible = false,
        whiteSpace = "normal",
    }
    guideChildren[#guideChildren + 1] = guideFooter_
    guidePanel_ = UI.Panel {
        position = "absolute", top = 14, right = 14, width = 236,
        flexDirection = "column", alignItems = "flex-start",
        paddingHorizontal = 12, paddingVertical = 9,
        backgroundColor = PANEL_BG, borderRadius = 12, borderWidth = 1,
        borderColor = PANEL_BORDER, pointerEvents = "none",
        boxShadow = { { x = 0, y = 3, blur = 8, color = { 0, 0, 0, 70 } } },
        children = guideChildren,
    }

    toastLabel_ = UI.Label {
        text = "", fontSize = 20, fontWeight = "bold", fontColor = ACCENT,
        textAlign = "center", pointerEvents = "none",
    }
    toastPanel_ = UI.Panel {
        position = "absolute", top = 132, left = 0, right = 0,
        alignItems = "center", justifyContent = "center",
        pointerEvents = "none", visible = false,
        children = {
            UI.Panel {
                paddingHorizontal = 20, paddingVertical = 8,
                backgroundColor = { 20, 13, 9, 228 }, borderRadius = 10,
                borderWidth = 1, borderColor = PANEL_BORDER, pointerEvents = "none",
                boxShadow = { { x = 0, y = 3, blur = 10, color = { 0, 0, 0, 80 } } },
                children = { toastLabel_ },
            },
        },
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
            guidePanel_,
            toastPanel_,
        },
    }
    UI.SetRoot(root_)
    CookingHUD.SetVisible(false)
end

---@param visible boolean 仅控制顶部步骤卡片（统计与右侧指引常驻）
function CookingHUD.SetVisible(visible)
    if card_ ~= nil then
        card_:SetVisible(visible)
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
function CookingHUD.SetStats(served, target, coins)
    if servedLabel_ ~= nil then
        servedLabel_:SetText(string.format("出餐 %d/%d", served, target))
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

---@param dt number
function CookingHUD.Update(dt)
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
