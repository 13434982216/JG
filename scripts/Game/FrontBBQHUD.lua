-- 前台烧烤 HUD：统计 / 三张订单票 / 目标火候条 / 步骤指引 / 炉位与顾客浮标 / 结账单。
-- 复用 CookingHUD 的 UI 根节点（不再重复 UI.Init），自定义 NanoVG 部件只画火候条与 3D 投影浮标。
local UI = require("urhox-libs/UI")
local Widget = require("urhox-libs/UI/Core/Widget")
local CookingHUD = require("Game.CookingHUD")

local FrontBBQHUD = {}

local PANEL_BG = { 24, 15, 11, 232 }
local PANEL_BORDER = { 156, 110, 58, 190 }
local TEXT_MAIN = { 250, 238, 214, 255 }
local TEXT_STEP = { 232, 206, 160, 255 }
local TEXT_HINT = { 176, 154, 124, 255 }
local ACCENT = { 246, 192, 90, 255 }
local GREEN = { 128, 208, 130, 255 }
local RED = { 228, 100, 78, 255 }
local LANE_COL = {
    { 216, 88, 66, 255 },
    { 230, 168, 62, 255 },
    { 74, 164, 152, 255 },
}
local LANE_LIGHT = {
    { 255, 186, 160, 255 },
    { 255, 226, 158, 255 },
    { 176, 238, 228, 255 },
}

local function RGBA(t, a)
    return nvgRGBA(t[1], t[2], t[3], a or 255)
end

-- =====================================================================
-- 目标火候条（两段判定共用一条：绿区翻面 / 金区起串）
-- =====================================================================
local FrontGauge = Widget:Extend("FrontGauge")
---@class FrontGaugeProps : WidgetProps
---@class FrontGauge : Widget
---@field pointer_ number
---@field z0_ number
---@field z1_ number
---@field stage_ integer
---@field grace_ boolean
---@field late_ boolean
---@field flash_ number
---@field SetValues fun(self: FrontGauge, pointer: number, z0: number, z1: number, stage: integer, grace: boolean, late: boolean)
---@field SetFlash fun(self: FrontGauge, value: number)
function FrontGauge:Init(props)
    props = props or {}
    props.width = props.width or 420
    props.height = props.height or 26
    Widget.Init(self, props)
    self.pointer_ = 0.5
    self.z0_ = 0.55
    self.z1_ = 0.85
    self.stage_ = 1
    self.grace_ = false
    self.late_ = false
    self.flash_ = 0.0
end

---@param pointer number
---@param z0 number
---@param z1 number
---@param stage integer
---@param grace boolean
---@param late boolean
function FrontGauge:SetValues(pointer, z0, z1, stage, grace, late)
    self.pointer_ = math.max(0.0, math.min(1.0, pointer))
    self.z0_ = z0
    self.z1_ = z1
    self.stage_ = stage
    self.grace_ = grace
    self.late_ = late
end

---@param value number
function FrontGauge:SetFlash(value)
    self.flash_ = math.max(self.flash_, value)
end

---@param nvg NVGContextWrapper
function FrontGauge:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local padX, padY = 2, 3
    local x, y = l.x + padX, l.y + padY
    local w, h = l.w - padX * 2, l.h - padY * 2
    local r = h * 0.5
    local flash = math.max(0.0, math.min(1.0, self.flash_))
    local col = (self.stage_ == 1) and { 62, 146, 76 } or { 150, 108, 26 }
    local light = (self.stage_ == 1) and { 146, 224, 150 } or { 255, 220, 140 }

    -- 底槽
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillColor(nvg, nvgRGBA(12, 9, 7, 242))
    nvgFill(nvg)
    -- 刻度
    for _, f in ipairs({ 0.25, 0.5, 0.75 }) do
        nvgBeginPath(nvg)
        nvgRect(nvg, x + w * f - 0.5, y + h * 0.28, 1.0, h * 0.44)
        nvgFillColor(nvg, nvgRGBA(206, 162, 84, 60))
        nvgFill(nvg)
    end
    -- 目标区
    local zx = x + w * self.z0_
    local zw = w * (self.z1_ - self.z0_)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, zx, y + 3, zw, h - 6, (h - 6) * 0.5)
    nvgFillColor(nvg, nvgRGBA(col[1], col[2], col[3], 245))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, zx + 2, y + 5, zw * 0.55, h - 10, (h - 10) * 0.5)
    nvgFillColor(nvg, nvgRGBA(light[1], light[2], light[3], 165))
    nvgFill(nvg)
    if flash > 0.01 then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, zx - 2, y + 1, zw + 4, h - 2, (h - 2) * 0.5)
        nvgStrokeColor(nvg, nvgRGBA(255, 244, 196, math.floor(220 * flash)))
        nvgStrokeWidth(nvg, 2.2)
        nvgStroke(nvg)
    end
    -- 宽限阶段：整条泛红
    if self.grace_ then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, r)
        nvgStrokeColor(nvg, nvgRGBA(244, 96, 72, 225))
        nvgStrokeWidth(nvg, 2.6)
        nvgStroke(nvg)
    end
    -- 指针
    local p = math.max(0.0, math.min(1.0, self.pointer_))
    local px = x + w * p
    local pcol = self.grace_ and { 255, 112, 84 } or ((self.stage_ == 1) and { 150, 230, 156 } or { 255, 214, 130 })
    nvgBeginPath(nvg)
    nvgCircle(nvg, px, y + h * 0.5, 11 + 4 * flash)
    nvgFillColor(nvg, nvgRGBA(pcol[1], pcol[2], pcol[3], math.floor(70 + 60 * flash)))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px - 4.5, y - 4, 9, h + 8, 4.5)
    nvgFillColor(nvg, nvgRGBA(255, 242, 202, 255))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px - 4.5, y - 4, 9, h + 8, 4.5)
    nvgStrokeColor(nvg, nvgRGBA(120, 74, 22, 210))
    nvgStrokeWidth(nvg, 1.2)
    nvgStroke(nvg)
    -- 外框
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgStrokeColor(nvg, self.grace_ and nvgRGBA(244, 110, 82, 235) or nvgRGBA(206, 162, 84, 170))
    nvgStrokeWidth(nvg, 1.6)
    nvgStroke(nvg)
end

-- =====================================================================
-- 3D 投影浮标：炉位小牌 + 顾客气泡
-- =====================================================================
local FrontMarkers = Widget:Extend("FrontMarkers")
---@class FrontMarkersProps : WidgetProps
---@class FrontMarkers : Widget
---@field items_ table[]
---@field time_ number
---@field SetItems fun(self: FrontMarkers, items: table[])
function FrontMarkers:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or "100%"
    Widget.Init(self, props)
    self.items_ = {}
    self.time_ = 0.0
end

---@param items table[]
function FrontMarkers:SetItems(items)
    self.items_ = items or {}
end

---@param nvg NVGContextWrapper
---@param x number
---@param y number
---@param text string
---@param size number
---@param r number
---@param g number
---@param b number
---@param a number
local function DrawText(nvg, x, y, text, size, r, g, b, a, align)
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, size)
    nvgTextAlign(nvg, align or (NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE))
    nvgFillColor(nvg, nvgRGBA(r, g, b, a or 255))
    nvgText(nvg, x, y, text, nil)
end

---@param nvg NVGContextWrapper
function FrontMarkers:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local time = self.time_
    -- 按界面宽度自适应缩放：手机/小窗上浮标和气泡缩小，避免互相遮挡
    local k = math.max(0.68, math.min(1.0, l.w / 1280.0))
    for _, it in ipairs(self.items_) do
        local ux = l.x + it.u * l.w
        local uy = l.y + it.v * l.h
        if it.kind == "chip" then
            local lane = it.lane or 1
            local lc = LANE_COL[lane]
            local state = it.state or "cook"
            local accent = { 150, 132, 108 }
            if state == "flip" then accent = { 128, 208, 130 }
            elseif state == "pull" then accent = { 255, 214, 130 }
            elseif state == "grace" then accent = { 244, 100, 78 }
            elseif state == "empty" then accent = { 98, 82, 64 } end
            local bw = (state == "empty") and 106 or 142
            local bh = (state == "empty") and 36 or 66
            local cw, ch = bw * k, bh * k
            local leftGuard = (l.w >= 760) and 236 or 6
            local cx = math.max(leftGuard + cw * 0.5, math.min(l.w - cw * 0.5 - 8, ux))
            local cy = math.max(116 + ch * 0.5, math.min(l.h - ch * 0.5 - 30, uy - ch * 0.5))
            nvgSave(nvg)
            nvgTranslate(nvg, cx, cy)
            nvgScale(nvg, k, k)
            local hw, hh = bw * 0.5, bh * 0.5
            if it.target then
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, -hw - 5, -hh - 5, bw + 10, bh + 10, 14)
                nvgFillColor(nvg, nvgRGBA(255, 190, 86, 44 + math.floor(24 * math.sin(time * 6.0))))
                nvgFill(nvg)
            end
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, -hw, -hh, bw, bh, 11)
            nvgFillColor(nvg, nvgRGBA(24, 16, 11, 232))
            nvgFill(nvg)
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, -hw, -hh, bw, bh, 11)
            if it.target then
                nvgStrokeColor(nvg, nvgRGBA(255, 214, 130, 245))
                nvgStrokeWidth(nvg, 2.4)
            else
                nvgStrokeColor(nvg, nvgRGBA(accent[1], accent[2], accent[3], 200))
                nvgStrokeWidth(nvg, 1.5)
            end
            nvgStroke(nvg)
            if state == "empty" then
                DrawText(nvg, 0, 0, "空位 · 可上炉", 12, 150, 130, 108, 235)
            else
                nvgBeginPath(nvg)
                nvgCircle(nvg, -hw + 18, -hh + 18, 11)
                nvgFillColor(nvg, RGBA(lc, 255))
                nvgFill(nvg)
                DrawText(nvg, -hw + 18, -hh + 17, it.laneLetter or "A", 12.5, 32, 18, 10, 255)
                DrawText(nvg, -hw + 35, -hh + 18, it.name or "", 13.5, 250, 238, 214, 255, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE)
                DrawText(nvg, hw - 10, -hh + 18, it.stage or "", 10.5, 176, 154, 124, 255, NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE)
                local gx, gy, gw, gh = -hw + 12, -12, bw - 24, 14
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, gx, gy, gw, gh, gh * 0.5)
                nvgFillColor(nvg, nvgRGBA(12, 8, 6, 245))
                nvgFill(nvg)
                local z0 = it.z0 or 0.55
                local z1 = it.z1 or 0.85
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, gx + gw * z0, gy + 2, gw * (z1 - z0), gh - 4, (gh - 4) * 0.5)
                nvgFillColor(nvg, nvgRGBA(accent[1], accent[2], accent[3], 235))
                nvgFill(nvg)
                local pr = math.max(0.0, math.min(1.0, it.prog or 0))
                local px = gx + gw * pr
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, px - 2.4, gy - 3, 4.8, gh + 6, 2.4)
                nvgFillColor(nvg, nvgRGBA(255, 242, 206, 255))
                nvgFill(nvg)
                DrawText(nvg, 0, hh - 12, it.status or "", 12, accent[1], accent[2], accent[3], 255)
            end
            if it.target then
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, -34, -hh - 22, 68, 19, 9.5)
                nvgFillColor(nvg, RGBA(ACCENT, 242))
                nvgFill(nvg)
                DrawText(nvg, 0, -hh - 12, "当前目标", 10.5, 38, 22, 8, 255)
            end
            -- 指向烤串的小三角
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, -6, hh + 1)
            nvgLineTo(nvg, 6, hh + 1)
            nvgLineTo(nvg, 0, hh + 9)
            nvgClosePath(nvg)
            nvgFillColor(nvg, nvgRGBA(24, 16, 11, 225))
            nvgFill(nvg)
            nvgRestore(nvg)
        elseif it.kind == "arrow" then
            -- 操作目标上方的小号朝下箭头指引（不遮挡操作区）
            local scw = 20 * k
            local bx = math.max(scw * 0.5 + 6, math.min(l.w - scw * 0.5 - 6, ux))
            local bob = 2.5 * math.sin(time * 5.0)
            local by = math.max(56.0, math.min(l.h - 36.0, uy + bob))
            nvgSave(nvg)
            nvgTranslate(nvg, bx, by)
            nvgScale(nvg, k, k)
            -- 朝下箭头路径：竖杆 + 三角头
            local function ArrowPath(scale)
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, -5 * scale, -13 * scale)
                nvgLineTo(nvg, 5 * scale, -13 * scale)
                nvgLineTo(nvg, 5 * scale, 0)
                nvgLineTo(nvg, 10.5 * scale, 0)
                nvgLineTo(nvg, 0, 11.5 * scale)
                nvgLineTo(nvg, -10.5 * scale, 0)
                nvgLineTo(nvg, -5 * scale, 0)
                nvgClosePath(nvg)
            end
            -- 柔和外发光
            ArrowPath(1.32)
            nvgFillColor(nvg, nvgRGBA(255, 196, 96, 52))
            nvgFill(nvg)
            -- 深色描边打底
            ArrowPath(1.0)
            nvgStrokeColor(nvg, nvgRGBA(30, 18, 8, 235))
            nvgStrokeWidth(nvg, 4.2)
            nvgStroke(nvg)
            -- 琥珀渐变主体
            local grad = nvgLinearGradient(nvg, 0, -13, 0, 11.5,
                nvgRGBA(255, 238, 178, 255), nvgRGBA(238, 158, 52, 255))
            ArrowPath(1.0)
            nvgFillPaint(nvg, grad)
            nvgFill(nvg)
            nvgRestore(nvg)
        elseif it.kind == "bubble" then
            local text = it.text or ""
            nvgFontFace(nvg, "sans")
            nvgFontSize(nvg, 13.5)
            local _, bounds = nvgTextBounds(nvg, 0, 0, text, nil)
            local tw = bounds and (bounds[3] - bounds[1]) or (#text * 13)
            local bw = tw + 26
            local bh = 30
            local scw, sch = bw * k, bh * k
            local bx = math.max(scw * 0.5 + 8, math.min(l.w - scw * 0.5 - 8, ux))
            local by = math.max(140.0, math.min(l.h - 8.0, uy))
            local lc = LANE_COL[it.lane or 1]
            local cream = (it.style ~= "dark")
            nvgSave(nvg)
            nvgTranslate(nvg, bx, by)
            nvgScale(nvg, k, k)
            if cream then
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, -bw * 0.5 + 2, -bh - 2, bw, bh, 13)
                nvgFillColor(nvg, nvgRGBA(0, 0, 0, 90))
                nvgFill(nvg)
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, -bw * 0.5, -bh, bw, bh, 13)
                nvgFillColor(nvg, nvgRGBA(252, 240, 216, 248))
                nvgFill(nvg)
                nvgStrokeColor(nvg, nvgRGBA(lc[1], lc[2], lc[3], 235))
                nvgStrokeWidth(nvg, 2.0)
                nvgStroke(nvg)
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, -7, -1)
                nvgLineTo(nvg, 7, -1)
                nvgLineTo(nvg, 0, 10)
                nvgClosePath(nvg)
                nvgFillColor(nvg, nvgRGBA(252, 240, 216, 248))
                nvgFill(nvg)
                DrawText(nvg, 0, -bh * 0.5 - 0.5, text, 13.5, 40, 24, 14, 255)
            else
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, -bw * 0.5, -bh, bw, bh, 11)
                nvgFillColor(nvg, nvgRGBA(24, 16, 11, 235))
                nvgFill(nvg)
                nvgStrokeColor(nvg, nvgRGBA(lc[1], lc[2], lc[3], 230))
                nvgStrokeWidth(nvg, 1.8)
                nvgStroke(nvg)
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, -5, -1)
                nvgLineTo(nvg, 5, -1)
                nvgLineTo(nvg, 0, 8)
                nvgClosePath(nvg)
                nvgFillColor(nvg, nvgRGBA(24, 16, 11, 235))
                nvgFill(nvg)
                DrawText(nvg, 0, -bh * 0.5 - 0.5, text, 13, 252, 238, 210, 255)
            end
            nvgRestore(nvg)
        end
    end
end

-- =====================================================================
-- HUD 引用
-- =====================================================================
---@type Panel|nil
local root_
---@type Panel|nil
local statsPanel_
---@type Label|nil
local titleLabel_
---@type Label|nil
local subTitleLabel_
---@type Label|nil
local servedLabel_
---@type Label|nil
local coinsLabel_
---@type Label|nil
local repLabel_
---@type Panel|nil
local railPanel_
---@type Panel|nil
local leftColumn_
---@type Panel|nil
local rightColumn_
local layoutTimer_ = 0.0
local lastLayoutKey_ = ""
---@type table[] -- 3 张订单卡
local cards_ = {}
---@type Panel|nil
local gaugePanel_
---@type Label|nil
local gaugeTitle_
---@type Label|nil
local gaugeHint_
---@type Label|nil
local gaugeTag_
---@type FrontGauge|nil
local gauge_
---@type Panel|nil
local guidePanel_
---@type Label|nil
local guideTitle_
---@type Label|nil
local guideSub_
---@type Label[]
local guideRows_ = {}
---@type Label|nil
local guideFooter_
---@type Panel|nil
local toastPanel_
---@type Label|nil
local toastLabel_
local toastTimer_ = 0.0
---@type FrontMarkers|nil
local markers_
---@type Panel|nil
local summaryOverlay_
---@type Label|nil
local summaryTitle_
---@type Label|nil
local summarySub_
---@type Label|nil
local summaryBody_
---@type Label|nil
local summaryRating_
---@type Button|nil
local retryButton_
---@type Button|nil
local closeButton_
local retryHandler_ = nil ---@type function|nil
local closeHandler_ = nil ---@type function|nil
local built_ = false
local last_ = {}
local GUIDE_ROW_COUNT = 7

local function SetText(label, text)
    if label ~= nil and label:GetText() ~= text then
        label:SetText(text)
    end
end

local function SetVisible(widget, visible)
    if widget ~= nil then
        widget:SetVisible(visible)
    end
end

-- 读取系统安全区（刘海/挖孔/圆角）与右上角 TapTap 胶囊尺寸（基准像素）
local function ReadSafeInsets()
    local sa = { left = 0, top = 0, right = 0, bottom = 0 }
    if UI.GetSafeAreaInsets ~= nil then
        local got = UI.GetSafeAreaInsets()
        if got ~= nil then
            sa.left = got.left or 0
            sa.top = got.top or 0
            sa.right = got.right or 0
            sa.bottom = got.bottom or 0
        end
    end
    local capsuleW, capsuleBottom = 0, 0
    if sdk ~= nil and sdk.GetNativeExitMenuRect ~= nil then
        local ok, rect = pcall(function() return sdk:GetNativeExitMenuRect() end)
        if ok and rect ~= nil and rect.left ~= nil then
            capsuleW = math.max(0.0, (1.0 - rect.left) * UI.GetWidth())
            capsuleBottom = math.max(0.0, (rect.bottom or 0) * UI.GetHeight())
        end
    end
    return sa, capsuleW, capsuleBottom
end

-- 左列避开屏幕开孔，右列避开 TapTap 胶囊；窗口尺寸/胶囊变化时重新应用
local function ApplySafeLayout(force)
    if leftColumn_ == nil or rightColumn_ == nil then
        return
    end
    local sa, capsuleW, capsuleBottom = ReadSafeInsets()
    local left = 12 + sa.left
    local top = 12 + sa.top
    local right = 12 + sa.right
    local rightTop = top
    local toastTop = 202 + sa.top
    if capsuleW > 0 then
        local shiftedRight = math.max(right, capsuleW + 8)
        -- 宽度够就把订单列移到胶囊左侧；窄屏放不下时整体下移到胶囊下方
        if UI.GetWidth() - shiftedRight - 652 >= left + 226 + 12 then
            right = shiftedRight
        else
            rightTop = math.max(top, capsuleBottom + 8)
            toastTop = math.max(toastTop, rightTop + 190)
        end
    end
    local key = string.format("%.1f,%.1f,%.1f,%.1f,%.1f", left, top, right, rightTop, toastTop)
    if not force and key == lastLayoutKey_ then
        return
    end
    lastLayoutKey_ = key
    leftColumn_:SetStyle({ left = left, top = top })
    rightColumn_:SetStyle({ right = right, top = rightTop })
    if toastPanel_ ~= nil then
        toastPanel_:SetStyle({ top = toastTop })
    end
end

-- =====================================================================
-- 构建
-- =====================================================================
local function MakeTicketCard(index)
    local laneLabel = UI.Label {
        text = "A", fontSize = 19, fontWeight = "bold",
        fontColor = { 32, 18, 10, 255 }, pointerEvents = "none",
    }
    local laneSub = UI.Label {
        text = "口", fontSize = 10, fontWeight = "bold",
        fontColor = { 32, 18, 10, 235 }, pointerEvents = "none", marginTop = -3,
    }
    local strip = UI.Panel {
        width = 32, alignSelf = "stretch", justifyContent = "center", alignItems = "center",
        backgroundColor = LANE_COL[1], pointerEvents = "none", borderRadius = 10,
        children = { laneLabel, laneSub },
    }
    local numLabel = UI.Label {
        text = "", fontSize = 16, fontWeight = "bold", fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    local statusLabel = UI.Label {
        text = "", fontSize = 9.5, fontWeight = "bold", fontColor = ACCENT, pointerEvents = "none",
    }
    local statusPill = UI.Panel {
        paddingHorizontal = 5, paddingVertical = 2, borderRadius = 7,
        backgroundColor = { 70, 46, 18, 255 }, pointerEvents = "none",
        children = { statusLabel },
    }
    local headerRow = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
        pointerEvents = "none", children = { numLabel, statusPill },
    }
    local itemsLabel = UI.Label {
        text = "", fontSize = 9.8, fontColor = TEXT_STEP, pointerEvents = "none",
        whiteSpace = "normal", marginTop = 2,
    }
    local footLabel = UI.Label {
        text = "", fontSize = 10.2, fontColor = ACCENT, pointerEvents = "none",
    }
    local barFill = UI.Panel {
        width = "50%", height = 5, borderRadius = 2.5, backgroundColor = ACCENT, pointerEvents = "none",
    }
    local barOuter = UI.Panel {
        width = 58, height = 5, borderRadius = 2.5, backgroundColor = { 14, 9, 7, 255 },
        borderWidth = 1, borderColor = { 92, 66, 42, 170 }, pointerEvents = "none",
        children = { barFill },
    }
    local footerRow = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
        marginTop = "auto", pointerEvents = "none", children = { footLabel, barOuter },
    }
    local content = UI.Panel {
        flexGrow = 1, flexShrink = 1, flexDirection = "column", paddingHorizontal = 6, paddingVertical = 5,
        pointerEvents = "none", children = { headerRow, itemsLabel, footerRow },
    }
    local root = UI.Panel {
        width = 212, height = 108, flexDirection = "row",
        backgroundColor = { 32, 21, 14, 236 }, borderRadius = 12,
        borderWidth = 1.3, borderColor = { 92, 64, 38, 235 },
        pointerEvents = "none", visible = false,
        boxShadow = { { x = 0, y = 4, blur = 10, color = { 0, 0, 0, 110 } } },
        children = { strip, content },
    }
    return {
        root = root, strip = strip, laneLabel = laneLabel, laneSub = laneSub,
        numLabel = numLabel, statusLabel = statusLabel, statusPill = statusPill,
        itemsLabel = itemsLabel, footLabel = footLabel, barFill = barFill,
    }
end

function FrontBBQHUD.Init()
    if built_ then
        return
    end
    local baseRoot = CookingHUD.GetRoot()
    if baseRoot == nil then
        print("[FrontBBQHUD] 警告：CookingHUD 尚未初始化，无法挂载前台烧烤 HUD")
        return
    end
    built_ = true

    titleLabel_ = UI.Label {
        text = "444 号烧烤摊", fontSize = 16.5, fontWeight = "bold", fontColor = ACCENT, pointerEvents = "none",
    }
    subTitleLabel_ = UI.Label {
        text = "前台自取 · 第 1 晚", fontSize = 10.5, fontColor = TEXT_HINT, pointerEvents = "none", marginTop = 1,
    }
    servedLabel_ = UI.Label {
        text = "已出餐 0/8", fontSize = 11.8, fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    coinsLabel_ = UI.Label {
        text = "¥0", fontSize = 12.8, fontWeight = "bold", fontColor = ACCENT, pointerEvents = "none",
    }
    repLabel_ = UI.Label {
        text = "口碑 ♥♥♥", fontSize = 11.8, fontColor = RED, pointerEvents = "none",
    }
    statsPanel_ = UI.Panel {
        width = "100%",
        flexDirection = "column", alignItems = "flex-start",
        paddingHorizontal = 11, paddingVertical = 8,
        backgroundColor = PANEL_BG, borderRadius = 14, borderWidth = 1.3,
        borderColor = PANEL_BORDER, pointerEvents = "none", visible = false,
        boxShadow = { { x = 0, y = 4, blur = 10, color = { 0, 0, 0, 100 } } },
        children = {
            titleLabel_, subTitleLabel_,
            UI.Panel {
                width = "100%", height = 1, backgroundColor = { 92, 64, 38, 180 },
                marginTop = 7, marginBottom = 6, pointerEvents = "none",
            },
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
                pointerEvents = "none", children = { servedLabel_, coinsLabel_ },
            },
            repLabel_,
        },
    }

    -- 三张订单卡
    local cardChildren = {}
    for i = 1, 3 do
        cards_[i] = MakeTicketCard(i)
        cardChildren[i] = cards_[i].root
    end
    railPanel_ = UI.Panel {
        flexDirection = "row", justifyContent = "flex-end", gap = 8,
        pointerEvents = "none", visible = false,
        children = cardChildren,
    }

    -- 目标火候条
    gaugeTitle_ = UI.Label {
        text = "", fontSize = 13.5, fontWeight = "bold", fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    gaugeTag_ = UI.Label {
        text = "", fontSize = 10.5, fontWeight = "bold", fontColor = GREEN, pointerEvents = "none",
    }
    gaugeHint_ = UI.Label {
        text = "", fontSize = 10.5, fontColor = TEXT_HINT, pointerEvents = "none", marginTop = 1,
    }
    gauge_ = FrontGauge {
        width = "100%", height = 22, marginTop = 2, pointerEvents = "none",
    } --[[@as FrontGauge]]
    gaugePanel_ = UI.Panel {
        pointerEvents = "none", visible = false,
        children = {
            UI.Panel {
                width = 384, flexDirection = "column", paddingHorizontal = 11, paddingVertical = 7,
                backgroundColor = PANEL_BG, borderRadius = 12, borderWidth = 1.5, borderColor = ACCENT,
                pointerEvents = "none", boxShadow = { { x = 0, y = 4, blur = 10, color = { 0, 0, 0, 100 } } },
                children = {
                    UI.Panel {
                        width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
                        pointerEvents = "none", children = { gaugeTitle_, gaugeTag_ },
                    },
                    gaugeHint_,
                    gauge_,
                },
            },
        },
    }

    -- 左侧本单指引
    guideTitle_ = UI.Label {
        text = "前台炭火烧烤", fontSize = 15, fontWeight = "bold", fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    guideSub_ = UI.Label {
        text = "", fontSize = 11, fontColor = ACCENT, pointerEvents = "none", marginTop = 2,
    }
    local guideChildren = {
        guideTitle_, guideSub_,
        UI.Panel { width = "100%", height = 1, backgroundColor = { 92, 64, 38, 180 }, marginTop = 7, marginBottom = 3, pointerEvents = "none" },
    }
    for i = 1, GUIDE_ROW_COUNT do
        local row = UI.Label {
            text = "", fontSize = 11.8, fontColor = TEXT_MAIN, pointerEvents = "none",
            marginTop = 3, visible = false, whiteSpace = "normal",
        }
        guideRows_[i] = row
        guideChildren[#guideChildren + 1] = row
    end
    guideFooter_ = UI.Label {
        text = "", fontSize = 10.6, fontColor = TEXT_HINT, pointerEvents = "none",
        marginTop = 6, visible = false, whiteSpace = "normal",
    }
    guideChildren[#guideChildren + 1] = guideFooter_
    guidePanel_ = UI.Panel {
        width = "100%",
        flexDirection = "column", alignItems = "flex-start",
        paddingHorizontal = 11, paddingVertical = 9,
        backgroundColor = PANEL_BG, borderRadius = 13, borderWidth = 1.2,
        borderColor = PANEL_BORDER, pointerEvents = "none", visible = false,
        boxShadow = { { x = 0, y = 4, blur = 9, color = { 0, 0, 0, 95 } } },
        children = guideChildren,
    }

    -- 飘字
    toastLabel_ = UI.Label {
        text = "", fontSize = 15, fontWeight = "bold", fontColor = ACCENT,
        textAlign = "center", pointerEvents = "none",
    }
    toastPanel_ = UI.Panel {
        position = "absolute", top = 202, left = 0, right = 0,
        alignItems = "center", justifyContent = "center", pointerEvents = "none", visible = false,
        children = {
            UI.Panel {
                paddingHorizontal = 18, paddingVertical = 7, backgroundColor = { 20, 13, 9, 232 },
                borderRadius = 10, borderWidth = 1, borderColor = PANEL_BORDER, pointerEvents = "none",
                children = { toastLabel_ },
            },
        },
    }

    -- 3D 投影浮标
    markers_ = FrontMarkers {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        pointerEvents = "none",
    } --[[@as FrontMarkers]]

    -- 结账单
    summaryTitle_ = UI.Label {
        text = "今晚打烊", fontSize = 30, fontWeight = "bold", fontColor = ACCENT, pointerEvents = "none",
    }
    summarySub_ = UI.Label {
        text = "", fontSize = 14, fontColor = TEXT_HINT, pointerEvents = "none", marginTop = 4,
    }
    summaryBody_ = UI.Label {
        text = "", fontSize = 15.5, fontColor = TEXT_MAIN, pointerEvents = "none",
        textAlign = "center", whiteSpace = "normal", marginTop = 14,
    }
    summaryRating_ = UI.Label {
        text = "", fontSize = 22, fontWeight = "bold", fontColor = ACCENT, pointerEvents = "none", marginTop = 10,
    }
    retryButton_ = UI.Button {
        text = "再开一晚", fontSize = 16, fontWeight = "bold",
        backgroundColor = { 246, 192, 90, 255 }, textColor = { 38, 20, 8, 255 },
        borderRadius = 10, paddingHorizontal = 26, paddingVertical = 11,
        onClick = function()
            if retryHandler_ ~= nil then retryHandler_() end
        end,
    }
    closeButton_ = UI.Button {
        text = "收摊看看", fontSize = 15,
        backgroundColor = { 56, 38, 24, 255 }, textColor = TEXT_MAIN,
        borderRadius = 10, paddingHorizontal = 22, paddingVertical = 11,
        onClick = function()
            if closeHandler_ ~= nil then closeHandler_() end
        end,
    }
    summaryOverlay_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 10, 6, 4, 198 }, pointerEvents = "auto", visible = false,
        children = {
            UI.Panel {
                width = 540, flexDirection = "column", alignItems = "center",
                paddingHorizontal = 30, paddingVertical = 26,
                backgroundColor = { 28, 18, 12, 248 }, borderRadius = 18,
                borderWidth = 2, borderColor = { 156, 110, 58, 255 }, pointerEvents = "auto",
                boxShadow = { { x = 0, y = 10, blur = 30, color = { 0, 0, 0, 160 } } },
                children = {
                    summaryTitle_, summarySub_, summaryBody_, summaryRating_,
                    UI.Panel {
                        flexDirection = "row", gap = 12, marginTop = 20, pointerEvents = "auto",
                        children = { retryButton_, closeButton_ },
                    },
                },
            },
        },
    }

    leftColumn_ = UI.Panel {
        position = "absolute", top = 12, left = 12, width = 226,
        flexDirection = "column", alignItems = "stretch", gap = 8,
        pointerEvents = "none",
        -- 本单步骤指引面板已移除（太挡视线），左上只保留营业统计
        children = { statsPanel_ },
    }
    rightColumn_ = UI.Panel {
        position = "absolute", top = 12, right = 12,
        flexDirection = "column", alignItems = "flex-end", gap = 8,
        pointerEvents = "none",
        children = { railPanel_, gaugePanel_ },
    }

    root_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        pointerEvents = "box-none", visible = false,
        children = {
            markers_, leftColumn_, rightColumn_, toastPanel_, summaryOverlay_,
        },
    }
    baseRoot:AddChild(root_)
    ApplySafeLayout(true)
    print("[FrontBBQHUD] 前台烧烤 HUD 已挂载")
end

-- =====================================================================
-- 对外接口
-- =====================================================================
---@param visible boolean
function FrontBBQHUD.SetVisible(visible)
    if root_ == nil then return end
    if root_:IsVisible() ~= visible then
        root_:SetVisible(visible)
    end
    if not visible and markers_ ~= nil then
        markers_:SetItems({})
    end
end

---@param served integer
---@param target integer
---@param revenue integer
---@param reputation integer
function FrontBBQHUD.SetStats(served, target, revenue, reputation)
    SetVisible(statsPanel_, true)
    SetText(servedLabel_, string.format("已出餐 %d/%d", served, target))
    SetText(coinsLabel_, string.format("¥%d", revenue))
    local hearts = ""
    for i = 1, 3 do
        hearts = hearts .. (i <= reputation and "♥" or "♡")
    end
    SetText(repLabel_, "口碑 " .. hearts)
    if repLabel_ ~= nil then
        repLabel_:SetStyle({ fontColor = (reputation <= 1) and RED or { 228, 100, 78, 255 } })
    end
end

---@param card table 单张票的数据；nil 表示隐藏该卡
function FrontBBQHUD.SetTickets(cards)
    if railPanel_ == nil then return end
    local anyVisible = false
    for i = 1, 3 do
        local data = cards[i]
        local card = cards_[i]
        if data == nil then
            SetVisible(card.root, false)
        else
            anyVisible = true
            SetVisible(card.root, true)
            local lane = data.lane or i
            local lc = LANE_COL[lane]
            local ll = LANE_LIGHT[lane]
            SetText(card.laneLabel, data.laneLetter or "A")
            card.strip:SetStyle({ backgroundColor = lc })
            SetText(card.numLabel, data.numText or "")
            SetText(card.statusLabel, data.statusText or "")
            card.statusLabel:SetStyle({ fontColor = data.statusColor or ACCENT })
            card.statusPill:SetStyle({ backgroundColor = data.statusBg or { 70, 46, 18, 255 } })
            SetText(card.itemsLabel, data.itemsText or "")
            card.itemsLabel:SetStyle({ fontColor = ll })
            SetText(card.footLabel, data.footText or "")
            card.footLabel:SetStyle({ fontColor = data.footColor or ACCENT })
            local pct = math.max(0, math.min(100, math.floor((data.progress or 0) * 100 + 0.5)))
            local pctStr = string.format("%d%%", pct)
            if last_["bar" .. i] ~= pctStr then
                last_["bar" .. i] = pctStr
                card.barFill:SetStyle({ width = pctStr, backgroundColor = data.barColor or ACCENT })
            elseif last_["barc" .. i] ~= data.barColor then
                last_["barc" .. i] = data.barColor
                card.barFill:SetStyle({ backgroundColor = data.barColor or ACCENT })
            end
            card.root:SetStyle({
                backgroundColor = data.highlight and { 50, 32, 18, 242 } or { 32, 21, 14, 236 },
                borderColor = data.highlight and ACCENT or { 92, 64, 38, 235 },
                borderWidth = data.highlight and 2.2 or 1.3,
            })
        end
    end
    SetVisible(railPanel_, anyVisible)
end

---@param title string
---@param sub string
---@param lines { text: string, state: string }[]
---@param footer string
---@param visible? boolean 是否显示指引面板（默认 true；有可用操作时可由调用方隐藏）
function FrontBBQHUD.SetGuide(title, sub, lines, footer, visible)
    -- 本单步骤指引面板已从界面移除（挡住 3D 视线），保留空实现兼容调用方
    local _ = title, sub, lines, footer, visible
    if guidePanel_ ~= nil then
        SetVisible(guidePanel_, false)
    end
    return
end

---@param visible boolean
---@param title string
---@param hint string
---@param tag string
---@param pointer number 0..1
---@param z0 number
---@param z1 number
---@param stage integer
---@param grace boolean
---@param late boolean
---@param tagColor table|nil
function FrontBBQHUD.SetGauge(visible, title, hint, tag, pointer, z0, z1, stage, grace, late, tagColor)
    if gaugePanel_ == nil then return end
    SetVisible(gaugePanel_, visible)
    if not visible then return end
    SetText(gaugeTitle_, title or "")
    SetText(gaugeHint_, hint or "")
    SetText(gaugeTag_, tag or "")
    if gaugeTag_ ~= nil then
        gaugeTag_:SetStyle({ fontColor = tagColor or (grace and RED or ((stage == 1) and GREEN or ACCENT)) })
    end
    if gauge_ ~= nil then
        gauge_:SetValues(pointer, z0, z1, stage, grace, late)
    end
end

---@param value number
function FrontBBQHUD.FlashGauge(value)
    if gauge_ ~= nil then gauge_:SetFlash(value) end
end

---@param text string
---@param duration? number
---@param color? table
function FrontBBQHUD.Toast(text, duration, color)
    if toastPanel_ == nil or toastLabel_ == nil then return end
    SetText(toastLabel_, text)
    toastLabel_:SetStyle({ fontColor = color or ACCENT })
    SetVisible(toastPanel_, true)
    toastTimer_ = duration or 1.6
end

function FrontBBQHUD.ClearToast()
    toastTimer_ = 0.0
    SetVisible(toastPanel_, false)
end

---@param items table[]
function FrontBBQHUD.SetMarkers(items)
    if markers_ ~= nil then
        markers_:SetItems(items or {})
    end
end

---@param retry function
---@param close function
function FrontBBQHUD.SetSummaryHandlers(retry, close)
    retryHandler_ = retry
    closeHandler_ = close
end

---@param data table
function FrontBBQHUD.ShowSummary(data)
    if summaryOverlay_ == nil then return end
    SetText(summaryTitle_, data.success and "今晚打烊 · 好评收工" or "提前打烊 · 口碑见底")
    SetText(summarySub_, data.subtitle or "")
    SetText(summaryBody_, data.body or "")
    SetText(summaryRating_, data.rating or "")
    SetVisible(summaryOverlay_, true)
end

function FrontBBQHUD.HideSummary()
    SetVisible(summaryOverlay_, false)
end

--- 一次性把前台 HUD 全部收起来（离开吧台区域时用）
function FrontBBQHUD.HideAllTransient()
    if root_ == nil then return end
    SetVisible(gaugePanel_, false)
    if toastPanel_ ~= nil then toastPanel_:SetVisible(false) end
    toastTimer_ = 0.0
    if markers_ ~= nil then markers_:SetItems({}) end
    if summaryOverlay_ ~= nil then summaryOverlay_:SetVisible(false) end
    if railPanel_ ~= nil then railPanel_:SetVisible(false) end
    if statsPanel_ ~= nil then statsPanel_:SetVisible(false) end
    if guidePanel_ ~= nil then guidePanel_:SetVisible(false) end
end

---@param dt number
function FrontBBQHUD.Update(dt)
    layoutTimer_ = layoutTimer_ + dt
    if layoutTimer_ >= 0.5 then
        layoutTimer_ = 0.0
        ApplySafeLayout(false)
    end
    if gauge_ ~= nil then
        gauge_:SetFlash(0.0)
    end
    if markers_ ~= nil then
        markers_.time_ = markers_.time_ + dt
    end
    if toastTimer_ > 0 then
        toastTimer_ = toastTimer_ - dt
        if toastTimer_ <= 0 then
            toastTimer_ = 0.0
            SetVisible(toastPanel_, false)
        end
    end
end

function FrontBBQHUD.IsBuilt()
    return built_ and root_ ~= nil
end

return FrontBBQHUD
