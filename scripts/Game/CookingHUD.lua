-- 后厨做菜 HUD：顶部步骤卡片、左上出餐统计、中央飘字提示、翻炒/搅拌节奏条。
-- 只负责显示（pointerEvents 全部穿透），实际点击由 VirtualControls 的圆形动作按钮处理。
local UI = require("urhox-libs/UI")
local Widget = require("urhox-libs/UI/Core/Widget")

local CookingHUD = {}

local PANEL_BG = { 26, 17, 12, 222 }
local PANEL_BORDER = { 206, 162, 84, 150 }
local TEXT_MAIN = { 248, 236, 212, 255 }
local TEXT_DIM = { 214, 192, 158, 255 }
local TEXT_HINT = { 176, 154, 122, 255 }
local ACCENT = { 244, 190, 88, 255 }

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
    props.width = props.width or 340
    props.height = props.height or 36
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
    local padX, padY = 6, 4
    local x, y = l.x + padX, l.y + padY
    local w, h = l.w - padX * 2, l.h - padY * 2
    local r = h * 0.5
    -- 底槽
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillColor(nvg, nvgRGBA(14, 10, 8, 235))
    nvgFill(nvg)
    -- 绿色火候区
    local cx = x + w * 0.5
    local half = w * self.zoneHalf_
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, cx - half, y + 3, half * 2, h - 6, (h - 6) * 0.5)
    local flash = math.max(0.0, math.min(1.0, self.flash_))
    nvgFillColor(nvg, nvgRGBA(
        math.floor(76 + 90 * flash), math.floor(150 + 70 * flash), 84, 235))
    nvgFill(nvg)
    -- 中心线
    nvgBeginPath(nvg)
    nvgRect(nvg, cx - 1, y + 6, 2, h - 12)
    nvgFillColor(nvg, nvgRGBA(226, 244, 196, 150))
    nvgFill(nvg)
    -- 指针
    local p = math.max(0.0, math.min(1.0, self.pointer_))
    local px = x + w * p
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px - 5, y - 4, 10, h + 8, 5)
    nvgFillColor(nvg, nvgRGBA(255, 238, 186, 255))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgCircle(nvg, px, y + h * 0.5, 8)
    nvgFillColor(nvg, nvgRGBA(255, 196, 92, 110))
    nvgFill(nvg)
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
local toastTimer_ = 0.0
local gaugeFlash_ = 0.0
local built_ = false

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
        text = "后厨备餐", fontSize = 20, fontWeight = "bold",
        fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    stepLabel_ = UI.Label {
        text = "", fontSize = 16, fontColor = TEXT_DIM,
        pointerEvents = "none", marginTop = 2,
    }
    hintLabel_ = UI.Label {
        text = "", fontSize = 13, fontColor = TEXT_HINT,
        pointerEvents = "none", marginTop = 2,
    }
    gauge_ = CookingGauge {
        width = 340, height = 36, marginTop = 8, visible = false,
        pointerEvents = "none",
    } --[[@as CookingGauge]]
    gaugeLabel_ = UI.Label {
        text = "", fontSize = 13, fontColor = ACCENT,
        pointerEvents = "none", marginTop = 3, visible = false,
    }
    card_ = UI.Panel {
        flexDirection = "column", alignItems = "center",
        paddingHorizontal = 22, paddingVertical = 10,
        backgroundColor = PANEL_BG, borderRadius = 12, borderWidth = 1,
        borderColor = PANEL_BORDER, pointerEvents = "none",
        children = { titleLabel_, stepLabel_, hintLabel_, gauge_, gaugeLabel_ },
    }

    servedLabel_ = UI.Label {
        text = "已出餐 0", fontSize = 15, fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    coinsLabel_ = UI.Label {
        text = "收入 ¥0", fontSize = 15, fontColor = ACCENT, pointerEvents = "none",
    }
    statsPanel_ = UI.Panel {
        position = "absolute", top = 16, left = 16,
        flexDirection = "row", alignItems = "center", gap = 12,
        paddingHorizontal = 14, paddingVertical = 8,
        backgroundColor = PANEL_BG, borderRadius = 12, borderWidth = 1,
        borderColor = PANEL_BORDER, pointerEvents = "none",
        children = {
            servedLabel_,
            UI.Panel { width = 1, height = 14, backgroundColor = { 206, 162, 84, 120 } },
            coinsLabel_,
        },
    }

    toastLabel_ = UI.Label {
        text = "", fontSize = 24, fontWeight = "bold", fontColor = ACCENT,
        textAlign = "center", pointerEvents = "none",
    }
    toastPanel_ = UI.Panel {
        position = "absolute", top = 176, left = 0, right = 0,
        alignItems = "center", justifyContent = "center",
        pointerEvents = "none", visible = false,
        children = {
            UI.Panel {
                paddingHorizontal = 24, paddingVertical = 10,
                backgroundColor = { 20, 13, 9, 225 }, borderRadius = 12,
                borderWidth = 1, borderColor = PANEL_BORDER, pointerEvents = "none",
                children = { toastLabel_ },
            },
        },
    }

    root_ = UI.Panel {
        width = "100%", height = "100%", pointerEvents = "box-none",
        children = {
            UI.Panel {
                position = "absolute", top = 14, left = 0, right = 0,
                alignItems = "center", pointerEvents = "box-none",
                children = { card_ },
            },
            statsPanel_,
            toastPanel_,
        },
    }
    UI.SetRoot(root_)
    CookingHUD.SetVisible(false)
end

---@param visible boolean
function CookingHUD.SetVisible(visible)
    if card_ ~= nil then
        card_:SetVisible(visible)
    end
    if statsPanel_ ~= nil then
        statsPanel_:SetVisible(visible)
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
---@param coins integer
function CookingHUD.SetStats(served, coins)
    if servedLabel_ ~= nil then
        servedLabel_:SetText(string.format("已出餐 %d", served))
    end
    if coinsLabel_ ~= nil then
        coinsLabel_:SetText(string.format("收入 ¥%d", coins))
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
        gaugeFlash_ = math.max(0, gaugeFlash_ - dt * 3.0)
        if gauge_ ~= nil then
            gauge_:SetFlash(gaugeFlash_)
        end
    end
end

return CookingHUD
