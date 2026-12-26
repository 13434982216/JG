-- 前台烧烤 HUD：统计 / 三张订单票 / 目标火候条 / 步骤指引 / 炉位与顾客浮标 / 结账单。
-- 复用 CookingHUD 的 UI 根节点（不再重复 UI.Init），自定义 NanoVG 部件只画火候条与 3D 投影浮标。
local UI = require("urhox-libs/UI")
local Widget = require("urhox-libs/UI/Core/Widget")
local CookingHUD = require("Game.CookingHUD")
local AnimeUI = require("Game.AnimeUI")
local PlateStock = require("Game.PlateStock")
local C = AnimeUI.C

local FrontBBQHUD = {}

-- 动漫画风配色：奶白纸面 + 深靛粗描边 + 高饱和糖果色
local PANEL_BG = { C.paper[1], C.paper[2], C.paper[3], 255 }
local PANEL_BORDER = { C.ink[1], C.ink[2], C.ink[3], 255 }
local TEXT_MAIN = { 46, 34, 78, 255 }
local TEXT_STEP = { 96, 78, 126, 255 }
local TEXT_HINT = { 136, 118, 160, 255 }
local ACCENT = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 }
local GREEN = { C.greenDeep[1], C.greenDeep[2], C.greenDeep[3], 255 }
local RED = { C.redDeep[1], C.redDeep[2], C.redDeep[3], 255 }
local LANE_COL = {
    { C.laneA[1], C.laneA[2], C.laneA[3], 255 },
    { C.laneB[1], C.laneB[2], C.laneB[3], 255 },
    { C.laneC[1], C.laneC[2], C.laneC[3], 255 },
}
-- 浅色卡片上用的车道文字色（深一档保证可读）
local LANE_TEXT = {
    { 214, 58, 68, 255 },
    { 186, 112, 20, 255 },
    { 24, 136, 132, 255 },
}
local LANE_LIGHT = LANE_TEXT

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
    local padX, padY = 2, 4
    local x, y = l.x + padX, l.y + padY
    local w, h = l.w - padX * 2, l.h - padY * 2
    local r = h * 0.5
    local flash = math.max(0.0, math.min(1.0, self.flash_))
    local stage2 = (self.stage_ ~= 1)
    local zoneTop = stage2 and { 255, 238, 150 } or { 172, 246, 172 }
    local zoneBot = stage2 and { 255, 166, 56 } or { 62, 196, 110 }
    local zoneEdge = stage2 and C.amberDeep or C.greenDeep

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

    -- 刻度
    for _, f in ipairs({ 0.25, 0.5, 0.75 }) do
        nvgBeginPath(nvg)
        nvgRect(nvg, ix + iw * f - 0.75, iy + ih * 0.25, 1.5, ih * 0.5)
        nvgFillColor(nvg, AnimeUI.rgba(C.ink, 40))
        nvgFill(nvg)
    end

    -- 目标区（高饱和渐变 + 描边 + 白色高光）
    local zx = ix + iw * self.z0_
    local zw = iw * (self.z1_ - self.z0_)
    if zw > 2 then
        local zh = ih - 4
        local zy = iy + 2
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, zx, zy, zw, zh, zh * 0.5)
        local zg = nvgLinearGradient(nvg, 0, zy, 0, zy + zh, AnimeUI.rgba(zoneTop), AnimeUI.rgba(zoneBot))
        nvgFillPaint(nvg, zg)
        nvgFill(nvg)
        nvgStrokeColor(nvg, AnimeUI.rgba(zoneEdge))
        nvgStrokeWidth(nvg, 2)
        nvgStroke(nvg)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, zx + 4, zy + 2.5, math.max(0, zw - 8), zh * 0.32, zh * 0.16)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 130))
        nvgFill(nvg)
    end

    if flash > 0.01 then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x - 2, y - 2, w + 4, h + 4, r + 2)
        nvgStrokeColor(nvg, nvgRGBA(255, 236, 150, math.floor(230 * flash)))
        nvgStrokeWidth(nvg, 3)
        nvgStroke(nvg)
    end

    if self.grace_ then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, r)
        nvgFillColor(nvg, AnimeUI.rgba(C.red, 40 + math.floor(40 * flash)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, AnimeUI.rgba(C.red))
        nvgStrokeWidth(nvg, 3.2)
        nvgStroke(nvg)
    end

    -- 指针：白芯彩色胶囊 + 粗描边
    local p = math.max(0.0, math.min(1.0, self.pointer_))
    local px = ix + iw * p
    local pcol = self.grace_ and C.red or (stage2 and C.sunnyDeep or C.green)
    nvgBeginPath(nvg)
    nvgCircle(nvg, px, y + h * 0.5, 13 + 4 * flash)
    nvgFillColor(nvg, AnimeUI.rgba(pcol, math.floor(70 + 70 * flash)))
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
    nvgFillColor(nvg, AnimeUI.rgba(pcol))
    nvgFill(nvg)

    -- 外框粗描边
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgStrokeColor(nvg, AnimeUI.rgba(self.grace_ and C.red or C.ink))
    nvgStrokeWidth(nvg, 3)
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
            local accent = C.ink2
            if state == "flip" then accent = C.greenDeep
            elseif state == "pull" then accent = C.amberDeep
            elseif state == "grace" then accent = C.redDeep
            elseif state == "empty" then accent = C.ink3 end
            local bw = (state == "empty") and 108 or 146
            local bh = (state == "empty") and 38 or 70
            local cw, ch = bw * k, bh * k
            local leftGuard = (l.w >= 760) and 236 or 6
            local cx = math.max(leftGuard + cw * 0.5, math.min(l.w - cw * 0.5 - 8, ux))
            local cy = math.max(116 + ch * 0.5, math.min(l.h - ch * 0.5 - 30, uy - ch * 0.5))
            nvgSave(nvg)
            nvgTranslate(nvg, cx, cy)
            nvgScale(nvg, k, k)
            local hw, hh = bw * 0.5, bh * 0.5
            -- 目标高亮：黄色柔光
            if it.target then
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, -hw - 7, -hh - 7, bw + 14, bh + 14, 16)
                nvgFillColor(nvg, AnimeUI.rgba(C.sunny, 60 + math.floor(40 * math.sin(time * 6.0))))
                nvgFill(nvg)
            end
            -- 漫画硬投影
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, -hw + 3, -hh + 4, bw, bh, 12)
            nvgFillColor(nvg, AnimeUI.rgba(C.ink, 70))
            nvgFill(nvg)
            -- 奶白卡片
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, -hw, -hh, bw, bh, 12)
            nvgFillColor(nvg, AnimeUI.rgba((state == "empty") and C.paper2 or C.paper))
            nvgFill(nvg)
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, -hw, -hh, bw, bh, 12)
            if it.target then
                nvgStrokeColor(nvg, AnimeUI.rgba(C.sunnyDeep))
                nvgStrokeWidth(nvg, 3.5)
            else
                nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
                nvgStrokeWidth(nvg, 2.5)
            end
            nvgStroke(nvg)
            if state == "empty" then
                AnimeUI.text(nvg, 0, 0, "空位 · 可上炉", 12, C.ink3)
            else
                -- 车道圆章
                nvgBeginPath(nvg)
                nvgCircle(nvg, -hw + 19, -hh + 19, 11.5)
                nvgFillColor(nvg, AnimeUI.rgba(lc))
                nvgFill(nvg)
                nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
                nvgStrokeWidth(nvg, 2)
                nvgStroke(nvg)
                AnimeUI.text(nvg, -hw + 19, -hh + 18, it.laneLetter or "A", 12.5, C.white, nil, C.ink, 1.5)
                AnimeUI.text(nvg, -hw + 36, -hh + 19, it.name or "", 13.5, C.ink, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE)
                AnimeUI.text(nvg, hw - 10, -hh + 19, it.stage or "", 10.5, C.ink3, NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE)
                -- 迷你火候条（深靛底 + 亮色窗口 + 白芯指针）
                local gx, gy, gw, gh = -hw + 12, -10, bw - 24, 15
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, gx, gy, gw, gh, gh * 0.5)
                nvgFillColor(nvg, AnimeUI.rgba(C.ink))
                nvgFill(nvg)
                local z0 = it.z0 or 0.55
                local z1 = it.z1 or 0.85
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, gx + 3 + (gw - 6) * z0, gy + 3, (gw - 6) * (z1 - z0), gh - 6, (gh - 6) * 0.5)
                nvgFillColor(nvg, AnimeUI.rgba(accent))
                nvgFill(nvg)
                local pr = math.max(0.0, math.min(1.0, it.prog or 0))
                local px = gx + 3 + (gw - 6) * pr
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, px - 3.2, gy - 3, 6.4, gh + 6, 3.2)
                nvgFillColor(nvg, AnimeUI.rgba(C.white))
                nvgFill(nvg)
                nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
                nvgStrokeWidth(nvg, 1.8)
                nvgStroke(nvg)
                AnimeUI.text(nvg, 0, hh - 13, it.status or "", 12, accent)
            end
            if it.target then
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, -36, -hh - 24, 72, 21, 10.5)
                nvgFillColor(nvg, AnimeUI.rgba(C.sunny))
                nvgFill(nvg)
                nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
                nvgStrokeWidth(nvg, 2.2)
                nvgStroke(nvg)
                AnimeUI.text(nvg, 0, -hh - 13, "当前目标", 10.5, C.ink)
            end
            -- 指向烤串的小三角（奶白 + 粗描边）
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, -7, hh + 1)
            nvgLineTo(nvg, 7, hh + 1)
            nvgLineTo(nvg, 0, hh + 10)
            nvgClosePath(nvg)
            nvgFillColor(nvg, AnimeUI.rgba((state == "empty") and C.paper2 or C.paper))
            nvgFill(nvg)
            nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
            nvgStrokeWidth(nvg, 2.2)
            nvgStroke(nvg)
            nvgRestore(nvg)
        elseif it.kind == "tag" then
            -- 摆位常驻小标签：奶黄贴纸 + 细描边 + 小尾巴 + 可选色点
            -- 字号按 UI 点值等效像素（15px ≈ 11pt），并单独保底缩放，避免小屏上文字过小发虚
            local text = it.text or ""
            local fs = 15
            nvgFontFace(nvg, "sans")
            nvgFontSize(nvg, fs)
            local _, bounds = nvgTextBounds(nvg, 0, 0, text, nil)
            local tw = bounds and (bounds[3] - bounds[1]) or (#text * fs)
            local hasDot = (it.accent ~= nil)
            local bw = tw + (hasDot and 34 or 22)
            local bh = 27
            local tk = math.max(0.85, k)
            local scw = bw * tk
            local bx = math.max(scw * 0.5 + 8, math.min(l.w - scw * 0.5 - 8, ux))
            -- 与气泡一样避开顶部统计 / 订单票区域
            local by = math.max(170.0, math.min(l.h - 32.0, uy - 18.0))
            -- 对齐到设备像素，避免文字发虚
            local uiScale = UI.GetScale()
            if uiScale and uiScale > 0 then
                bx = math.floor(bx * uiScale + 0.5) / uiScale
                by = math.floor(by * uiScale + 0.5) / uiScale
            end
            local bg = it.bg or C.paper2
            nvgSave(nvg)
            nvgTranslate(nvg, bx, by)
            nvgScale(nvg, tk, tk)
            local hw, hh = bw * 0.5, bh * 0.5
            -- 小尾巴（指向摆位）
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, -6, hh - 0.5)
            nvgLineTo(nvg, 6, hh - 0.5)
            nvgLineTo(nvg, 0, hh + 7)
            nvgClosePath(nvg)
            nvgFillColor(nvg, AnimeUI.rgba(bg))
            nvgFill(nvg)
            nvgStrokeColor(nvg, AnimeUI.rgba(C.ink, 200))
            nvgStrokeWidth(nvg, 1.8)
            nvgStroke(nvg)
            -- 漫画硬投影
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, -hw + 2.5, -hh + 3, bw, bh, 13.5)
            nvgFillColor(nvg, AnimeUI.rgba(C.ink, 55))
            nvgFill(nvg)
            -- 贴纸主体
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, -hw, -hh, bw, bh, 13.5)
            nvgFillColor(nvg, AnimeUI.rgba(bg))
            nvgFill(nvg)
            nvgStrokeColor(nvg, AnimeUI.rgba(C.ink, 225))
            nvgStrokeWidth(nvg, 2.2)
            nvgStroke(nvg)
            -- 盖住尾巴接缝
            nvgBeginPath(nvg)
            nvgRect(nvg, -6, hh - 2, 12, 4)
            nvgFillColor(nvg, AnimeUI.rgba(bg))
            nvgFill(nvg)
            if hasDot then
                nvgBeginPath(nvg)
                nvgCircle(nvg, -hw + 12.5, 0, 5)
                nvgFillColor(nvg, AnimeUI.rgba(it.accent))
                nvgFill(nvg)
                AnimeUI.text(nvg, -hw + 21, 0, text, fs, C.ink, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE)
            else
                AnimeUI.text(nvg, 0, 0, text, fs, C.ink)
            end
            nvgRestore(nvg)
        elseif it.kind == "bubble" then
            local text = it.text or ""
            nvgFontFace(nvg, "sans")
            nvgFontSize(nvg, 13.5)
            local _, bounds = nvgTextBounds(nvg, 0, 0, text, nil)
            local tw = bounds and (bounds[3] - bounds[1]) or (#text * 13)
            local bw = tw + 28
            local bh = 31
            local scw, sch = bw * k, bh * k
            local bx = math.max(scw * 0.5 + 8, math.min(l.w - scw * 0.5 - 8, ux))
            local by = math.max(140.0, math.min(l.h - 8.0, uy))
            local lc = LANE_COL[it.lane or 1]
            local cream = (it.style ~= "dark")
            local fillCol = cream and C.paper or C.sunny
            nvgSave(nvg)
            nvgTranslate(nvg, bx, by)
            nvgScale(nvg, k, k)
            -- 漫画硬投影
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, -bw * 0.5 + 3, -bh + 3, bw, bh, 14)
            nvgFillColor(nvg, AnimeUI.rgba(C.ink, 75))
            nvgFill(nvg)
            -- 气泡主体
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, -bw * 0.5, -bh, bw, bh, 14)
            nvgFillColor(nvg, AnimeUI.rgba(fillCol))
            nvgFill(nvg)
            nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
            nvgStrokeWidth(nvg, 2.5)
            nvgStroke(nvg)
            -- 尾巴（车道色或明黄 + 粗描边）
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, -8, -1)
            nvgLineTo(nvg, 8, -1)
            nvgLineTo(nvg, 0, 11)
            nvgClosePath(nvg)
            nvgFillColor(nvg, AnimeUI.rgba(cream and lc or C.sunny))
            nvgFill(nvg)
            nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
            nvgStrokeWidth(nvg, 2.2)
            nvgStroke(nvg)
            -- 盖住尾巴与气泡接缝
            nvgBeginPath(nvg)
            nvgRect(nvg, -7, -6, 14, 6)
            nvgFillColor(nvg, AnimeUI.rgba(fillCol))
            nvgFill(nvg)
            AnimeUI.text(nvg, 0, -bh * 0.5 - 0.5, text, 13.5, C.ink)
            nvgRestore(nvg)
        elseif it.kind == "eatRing" then
            -- 顾客头顶「圆形吃饭进度环」：Q 版奶白圆贴纸 + 12 点顺时针圆弧进度条 + 清晰倒计秒数
            local prog = math.max(0.0, math.min(1.0, it.progress or 0.0))
            local remain = math.max(1, math.floor((it.remainSec or 1) + 0.5))
            local rOuter = 23.0
            local rTrack = 16.5
            local rk = math.max(0.82, k)
            local cx = math.max(rOuter * rk + 8, math.min(l.w - rOuter * rk - 8, ux))
            local cy = math.max(70.0 + rOuter * rk, math.min(l.h - rOuter * rk - 48.0, uy - rOuter * rk))
            -- 进度色随用餐阶段自然过渡：前半段翠绿 → 55% 暖琥珀 → 最后 3 秒珊瑚红并轻柔脉冲提醒即将收盘
            local ringCol = C.green
            local pulse = 1.0
            if remain <= 3 or prog >= 0.85 then
                ringCol = C.coral
                pulse = 1.0 + 0.055 * math.sin(time * 8.0)
            elseif prog >= 0.55 then
                ringCol = C.amber
            end
            nvgSave(nvg)
            nvgTranslate(nvg, cx, cy)
            nvgScale(nvg, rk * pulse, rk * pulse)
            -- 漫画硬投影
            nvgBeginPath(nvg)
            nvgCircle(nvg, 2.5, 3.5, rOuter)
            nvgFillColor(nvg, AnimeUI.rgba(C.ink, 70))
            nvgFill(nvg)
            -- 底部指向顾客头顶的小三角尾巴
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, -6.0, rOuter - 3.0)
            nvgLineTo(nvg, 6.0, rOuter - 3.0)
            nvgLineTo(nvg, 0.0, rOuter + 7.5)
            nvgClosePath(nvg)
            nvgFillColor(nvg, AnimeUI.rgba(C.paper))
            nvgFill(nvg)
            nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
            nvgStrokeWidth(nvg, 2.2)
            nvgStroke(nvg)
            -- 奶白圆形贴纸底盘 + 深靛粗描边
            nvgBeginPath(nvg)
            nvgCircle(nvg, 0, 0, rOuter)
            nvgFillColor(nvg, AnimeUI.rgba(C.paper))
            nvgFill(nvg)
            nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
            nvgStrokeWidth(nvg, 2.6)
            nvgStroke(nvg)
            -- 浅灰圆环底轨
            nvgBeginPath(nvg)
            nvgCircle(nvg, 0, 0, rTrack)
            nvgStrokeColor(nvg, AnimeUI.rgba(C.ink, 36))
            nvgStrokeWidth(nvg, 5.0)
            nvgStroke(nvg)
            -- 从正上方 12 点顺时针填满的吃饭进度圆弧
            if prog > 0.005 then
                local a0 = -math.pi * 0.5
                local a1 = a0 + math.pi * 2.0 * prog
                nvgBeginPath(nvg)
                nvgArc(nvg, 0, 0, rTrack, a0, a1, NVG_CW)
                nvgStrokeColor(nvg, AnimeUI.rgba(ringCol))
                nvgStrokeWidth(nvg, 5.0)
                nvgLineCap(nvg, NVG_ROUND)
                nvgStroke(nvg)
            end
            -- 圆心可爱迷你小碗筷图标 + 清晰剩余秒数
            local secText = string.format("%ds", remain)
            AnimeUI.text(nvg, 0, 0.8, secText, 12.0, C.ink)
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
local subTitleLabel_
---@type Label|nil
local servedLabel_
---@type Label|nil
local targetValueLabel_
---@type Label|nil
local progressPctLabel_
---@type Label|nil
local progressValueLabel_
---@type Panel|nil
local progressFill_
---@type Label|nil
local repLabel_
---@type Label|nil
local plateValueLabel_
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
local nightTimerCard_
---@type Panel|nil
local nightTimerDot_
---@type Label|nil
local nightTimerTag_
---@type Label|nil
local nightTimerClock_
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
---@type Panel|nil
local toastAccent_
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
local safeLeft_ = 12.0
local safeTop_ = 12.0
local safeRight_ = 12.0
local safeEdgeRight_ = 12.0
local safeRightTop_ = 12.0
local safeCapsuleBottom_ = 0.0
local visibleRailCount_ = 0
local gaugeVisible_ = false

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
        if UI.GetWidth() - shiftedRight - 740 >= left + 226 + 12 then
            right = shiftedRight
        else
            rightTop = math.max(top, capsuleBottom + 8)
            toastTop = math.max(toastTop, rightTop + 190)
        end
    end
    local key = string.format("%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f",
        left, top, right, rightTop, toastTop, sa.right, capsuleBottom)
    if not force and key == lastLayoutKey_ then
        return
    end
    lastLayoutKey_ = key
    safeLeft_ = left
    safeTop_ = top
    safeRight_ = right
    safeEdgeRight_ = math.max(12.0, sa.right + 4.0)
    safeRightTop_ = rightTop
    safeCapsuleBottom_ = capsuleBottom
    leftColumn_:SetStyle({ left = left, top = top })
    rightColumn_:SetStyle({ right = right, top = rightTop })
    if toastPanel_ ~= nil then
        toastPanel_:SetStyle({ top = toastTop })
    end
end

--- 返回右侧「长方形纸质外卖小票」不会与右上倒计时胶囊、手机原生胶囊、前台烧烤卡或右下角动作按钮重叠的推荐布局：
--- 注意：小票本身位于顶行 TapTap 胶囊正下方（y >= capsuleBottom + 8），因此应紧贴物理右安全边 safeEdgeRight_，
--- 不再随顶行倒计时被 capsuleW 推入屏幕中央，彻底消除与选菜条撞车并释放中央 3D 视野！
---@return number topPx
---@return number rightPx
---@return number safeLeftPx
---@return number safeTopPx
---@return boolean compactMode
function FrontBBQHUD.GetRightOrderSlot()
    local timerBottom = safeRightTop_ + 40
    local capClear = (safeCapsuleBottom_ > 0) and (safeCapsuleBottom_ + 8) or 0
    local baseTop = math.max(54, timerBottom + 6, capClear)
    local edgeRight = math.max(12, safeEdgeRight_)
    local railShown = (root_ ~= nil and root_:IsVisible()) and (railPanel_ ~= nil and railPanel_:IsVisible())
    if not railShown or visibleRailCount_ <= 0 then
        return baseTop, edgeRight, safeLeft_, safeTop_, false
    end
    -- 前台烧烤晚班正在右上角显示 A/B/C 烧烤单时：
    -- 1) 屏高足够时全尺寸放烧烤卡下方；
    -- 2) 手机横屏等较矮画面下自动切紧凑缩放并左让开右下角圆形【取串/烤串】按钮，四面零碰擦！
    local screenH = UI.GetHeight() or 540
    local stackBottom = math.max(baseTop, timerBottom + 6) + 112 + (gaugeVisible_ and 80 or 0) + 6
    if stackBottom + 204 <= screenH - 215 then
        return stackBottom, edgeRight, safeLeft_, safeTop_, false
    end
    -- 手机横屏等较矮画面开烧烤晚班时：保持在烧烤卡正下方并切紧凑缩放（高仅 158px），稳稳高悬于右下角【取串/烤串】大圆按钮上方，零重叠！
    return stackBottom - 2, edgeRight, safeLeft_, safeTop_, true
end

-- =====================================================================
-- 构建
-- =====================================================================
local function MakeTicketCard(index)
    local laneLabel = UI.Label {
        text = "A", fontSize = 19, fontWeight = "bold",
        fontColor = { 255, 255, 255, 255 }, pointerEvents = "none",
        textStroke = { width = 2, color = { C.ink[1], C.ink[2], C.ink[3], 255 } },
    }
    local laneSub = UI.Label {
        text = "口", fontSize = 10, fontWeight = "bold",
        fontColor = { 255, 255, 255, 245 }, pointerEvents = "none", marginTop = -3,
        textStroke = { width = 1.5, color = { C.ink[1], C.ink[2], C.ink[3], 255 } },
    }
    local strip = UI.Panel {
        width = 34, alignSelf = "stretch", justifyContent = "center", alignItems = "center",
        backgroundColor = LANE_COL[1], pointerEvents = "none", borderRadius = 12,
        borderWidth = 2, borderColor = PANEL_BORDER,
        children = { laneLabel, laneSub },
    }
    local numLabel = UI.Label {
        text = "", fontSize = 13.5, fontWeight = "bold", fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    local statusLabel = UI.Label {
        text = "", fontSize = 9.5, fontWeight = "bold", fontColor = { 255, 255, 255, 255 },
        pointerEvents = "none",
        textStroke = { width = 1.5, color = { C.ink[1], C.ink[2], C.ink[3], 255 } },
    }
    local statusPill = UI.Panel {
        paddingHorizontal = 6, paddingVertical = 2, borderRadius = 9,
        backgroundColor = C.green, borderWidth = 2, borderColor = PANEL_BORDER,
        pointerEvents = "none", children = { statusLabel },
    }
    local headerRow = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
        pointerEvents = "none", children = { numLabel, statusPill },
    }
    local itemsLabel = UI.Label {
        text = "", width = "100%", fontSize = 9.6, fontColor = LANE_TEXT[1], pointerEvents = "none",
        whiteSpace = "normal", lineHeight = 1.2, marginTop = 2,
    }
    local footLabel = UI.Label {
        text = "", fontSize = 10.2, fontWeight = "bold", fontColor = ACCENT, pointerEvents = "none",
    }
    local barFill = UI.Panel {
        width = "50%", height = 5, borderRadius = 2.5, backgroundColor = ACCENT, pointerEvents = "none",
    }
    local barOuter = UI.Panel {
        width = 60, height = 9, borderRadius = 4.5, backgroundColor = PANEL_BORDER,
        padding = 2, pointerEvents = "none",
        children = { barFill },
    }
    local footerRow = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
        marginTop = "auto", pointerEvents = "none", children = { footLabel, barOuter },
    }
    local content = UI.Panel {
        flexGrow = 1, flexShrink = 1, flexDirection = "column", paddingHorizontal = 7, paddingVertical = 5,
        pointerEvents = "none", children = { headerRow, itemsLabel, footerRow },
    }
    local root = UI.Panel {
        width = 240, height = 112, flexDirection = "row",
        backgroundColor = PANEL_BG, borderRadius = 16,
        borderWidth = 3, borderColor = PANEL_BORDER,
        pointerEvents = "none", visible = false,
        boxShadow = AnimeUI.stickerShadow(4, 5, 130),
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

    -- 左上营业面板：不显示店名标题，改为目标营业额 + 当前营业进度
    subTitleLabel_ = UI.Label {
        text = "前台自取 · 第 1 晚", fontSize = 10.5, fontColor = TEXT_HINT, pointerEvents = "none",
    }
    local targetNameLabel = UI.Label {
        text = "目标营业额", fontSize = 11.8, fontWeight = "bold", fontColor = TEXT_STEP, pointerEvents = "none",
    }
    targetValueLabel_ = UI.Label {
        text = "¥0", fontSize = 17, fontWeight = "bold",
        fontColor = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 },
        pointerEvents = "none",
        textStroke = { width = 1.5, color = { 255, 255, 255, 255 } },
    }
    progressPctLabel_ = UI.Label {
        text = "当前营业进度 0%", fontSize = 10.5, fontColor = TEXT_HINT, pointerEvents = "none",
    }
    progressValueLabel_ = UI.Label {
        text = "¥0 / ¥0", fontSize = 10.8, fontWeight = "bold", fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    progressFill_ = UI.Panel {
        width = "0%", height = 8, borderRadius = 4, backgroundColor = ACCENT, pointerEvents = "none",
    }
    local progressTrack = UI.Panel {
        width = "100%", height = 14, borderRadius = 7, backgroundColor = PANEL_BORDER,
        padding = 3, marginTop = 3, pointerEvents = "none",
        children = { progressFill_ },
    }
    servedLabel_ = UI.Label {
        text = "已出餐 0/8", fontSize = 11.2, fontWeight = "bold", fontColor = TEXT_STEP, pointerEvents = "none",
    }
    repLabel_ = UI.Label {
        text = "口碑 ♥♥♥", fontSize = 11.2, fontWeight = "bold", fontColor = RED, pointerEvents = "none",
    }
    local plateTitleLabel = UI.Label {
        text = "干净餐盘", fontSize = 11.0, fontWeight = "bold", fontColor = TEXT_STEP, pointerEvents = "none",
    }
    plateValueLabel_ = UI.Label {
        text = "4/6", fontSize = 11.5, fontWeight = "bold", fontColor = GREEN, pointerEvents = "none",
    }
    statsPanel_ = UI.Panel {
        width = "100%",
        flexDirection = "column", alignItems = "flex-start",
        paddingHorizontal = 13, paddingVertical = 10,
        backgroundColor = PANEL_BG, borderRadius = 18, borderWidth = 3,
        borderColor = PANEL_BORDER, pointerEvents = "none", visible = false,
        boxShadow = AnimeUI.stickerShadow(4, 5, 130),
        children = {
            subTitleLabel_,
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
                pointerEvents = "none", marginTop = 2,
                children = { targetNameLabel, targetValueLabel_ },
            },
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
                pointerEvents = "none", marginTop = 6,
                children = { progressPctLabel_, progressValueLabel_ },
            },
            progressTrack,
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
                pointerEvents = "none", marginTop = 7,
                children = { servedLabel_, repLabel_ },
            },
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
                pointerEvents = "none", marginTop = 5,
                children = { plateTitleLabel, plateValueLabel_ },
            },
        },
    }
    local function SyncBBQPlates(clean, total)
        if plateValueLabel_ == nil then return end
        if clean <= 0 then
            SetText(plateValueLabel_, string.format("0/%d · 去后厨洗碗!", total))
            plateValueLabel_:SetStyle({ fontColor = RED })
        elseif clean == 1 then
            SetText(plateValueLabel_, string.format("1/%d · 快用完了", total))
            plateValueLabel_:SetStyle({ fontColor = ACCENT })
        else
            SetText(plateValueLabel_, string.format("%d/%d 可用", clean, total))
            plateValueLabel_:SetStyle({ fontColor = GREEN })
        end
    end
    SyncBBQPlates(PlateStock.GetCleanCount(), PlateStock.GetTotal())
    PlateStock.OnChange(SyncBBQPlates)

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
        textStroke = { width = 1.2, color = { 255, 255, 255, 255 } },
    }
    gaugeHint_ = UI.Label {
        text = "", fontSize = 10.5, fontColor = TEXT_HINT, pointerEvents = "none", marginTop = 1,
    }
    gauge_ = FrontGauge {
        width = "100%", height = 24, marginTop = 3, pointerEvents = "none",
    } --[[@as FrontGauge]]
    gaugePanel_ = UI.Panel {
        pointerEvents = "none", visible = false,
        children = {
            UI.Panel {
                width = 388, flexDirection = "column", paddingHorizontal = 12, paddingVertical = 9,
                backgroundColor = PANEL_BG, borderRadius = 18, borderWidth = 3, borderColor = PANEL_BORDER,
                pointerEvents = "none", boxShadow = AnimeUI.stickerShadow(4, 5, 130),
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
        text = "", fontSize = 11, fontWeight = "bold", fontColor = ACCENT, pointerEvents = "none", marginTop = 2,
    }
    local guideChildren = {
        guideTitle_, guideSub_,
        UI.Panel { width = "100%", height = 2, backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 36 }, borderRadius = 1, marginTop = 7, marginBottom = 3, pointerEvents = "none" },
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
        paddingHorizontal = 13, paddingVertical = 10,
        backgroundColor = PANEL_BG, borderRadius = 18, borderWidth = 3,
        borderColor = PANEL_BORDER, pointerEvents = "none", visible = false,
        boxShadow = AnimeUI.stickerShadow(4, 5, 130),
        children = guideChildren,
    }

    -- 飘字（漫画贴纸横幅：左侧色条 + 墨色粗体字）
    toastAccent_ = UI.Panel {
        width = 8, height = 18, borderRadius = 4, backgroundColor = C.coral,
        marginRight = 9, pointerEvents = "none",
    }
    toastLabel_ = UI.Label {
        text = "", fontSize = 15, fontWeight = "bold", fontColor = TEXT_MAIN,
        textAlign = "center", pointerEvents = "none",
    }
    toastPanel_ = UI.Panel {
        position = "absolute", top = 202, left = 0, right = 0,
        alignItems = "center", justifyContent = "center", pointerEvents = "none", visible = false,
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center",
                paddingHorizontal = 16, paddingVertical = 8, backgroundColor = PANEL_BG,
                borderRadius = 15, borderWidth = 3, borderColor = PANEL_BORDER, pointerEvents = "none",
                boxShadow = AnimeUI.stickerShadow(3, 4, 130),
                children = { toastAccent_, toastLabel_ },
            },
        },
    }

    -- 3D 投影浮标
    markers_ = FrontMarkers {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        pointerEvents = "none",
    } --[[@as FrontMarkers]]

    -- 结账单（漫画大弹窗）
    summaryTitle_ = UI.Label {
        text = "今晚打烊", fontSize = 32, fontWeight = "bold",
        fontColor = { C.coral[1], C.coral[2], C.coral[3], 255 }, pointerEvents = "none",
        textStroke = { width = 2.5, color = { 255, 255, 255, 255 } },
        textShadow = { offsetX = 2, offsetY = 3, blur = 0, color = { C.ink[1], C.ink[2], C.ink[3], 100 } },
    }
    summarySub_ = UI.Label {
        text = "", fontSize = 14, fontWeight = "bold", fontColor = TEXT_HINT, pointerEvents = "none", marginTop = 4,
    }
    summaryBody_ = UI.Label {
        text = "", fontSize = 15.5, fontColor = TEXT_STEP, pointerEvents = "none",
        textAlign = "center", whiteSpace = "normal", marginTop = 14, lineHeight = 1.5,
    }
    summaryRating_ = UI.Label {
        text = "", fontSize = 24, fontWeight = "bold",
        fontColor = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 },
        pointerEvents = "none", marginTop = 10,
        textStroke = { width = 2, color = { 255, 255, 255, 255 } },
        textShadow = { offsetX = 2, offsetY = 3, blur = 0, color = { C.ink[1], C.ink[2], C.ink[3], 100 } },
    }
    retryButton_ = UI.Button {
        text = "再开一晚", fontSize = 16, fontWeight = "bold",
        backgroundColor = { C.coral[1], C.coral[2], C.coral[3], 255 }, textColor = { 255, 255, 255, 255 },
        hoverBackgroundColor = { 255, 132, 122, 255 },
        pressedBackgroundColor = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 },
        borderWidth = 3, borderColor = PANEL_BORDER, borderRadius = 16,
        paddingHorizontal = 28, paddingVertical = 12,
        boxShadow = AnimeUI.hardShadow(3, 4, 130),
        onClick = function()
            if retryHandler_ ~= nil then retryHandler_() end
        end,
    }
    closeButton_ = UI.Button {
        text = "收摊看看", fontSize = 15, fontWeight = "bold",
        backgroundColor = { C.sky[1], C.sky[2], C.sky[3], 255 }, textColor = TEXT_MAIN,
        hoverBackgroundColor = { 146, 228, 255, 255 },
        pressedBackgroundColor = { C.skyDeep[1], C.skyDeep[2], C.skyDeep[3], 255 },
        borderWidth = 3, borderColor = PANEL_BORDER, borderRadius = 16,
        paddingHorizontal = 24, paddingVertical = 12,
        boxShadow = AnimeUI.hardShadow(3, 4, 130),
        onClick = function()
            if closeHandler_ ~= nil then closeHandler_() end
        end,
    }
    summaryOverlay_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        justifyContent = "center", alignItems = "center",
        backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 176 }, pointerEvents = "auto", visible = false,
        children = {
            UI.Panel {
                width = 560, flexDirection = "column", alignItems = "center",
                paddingHorizontal = 32, paddingVertical = 28,
                backgroundColor = PANEL_BG, borderRadius = 26,
                borderWidth = 4, borderColor = PANEL_BORDER, pointerEvents = "auto",
                boxShadow = AnimeUI.stickerShadow(6, 8, 150),
                children = {
                    summaryTitle_, summarySub_, summaryBody_, summaryRating_,
                    UI.Panel {
                        flexDirection = "row", gap = 14, marginTop = 20, pointerEvents = "auto",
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
    -- 右上角每晚营业倒计时胶囊（30 分钟一晚；紧凑 32px 高，自动避让 TapTap 原生胶囊且绝不遮挡画面）
    nightTimerDot_ = UI.Panel {
        width = 9, height = 9, borderRadius = 5,
        backgroundColor = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 },
        borderWidth = 1.6, borderColor = PANEL_BORDER,
        pointerEvents = "none",
    }
    nightTimerTag_ = UI.Label {
        text = "第 1 晚 · 8客", fontSize = 11.5, fontWeight = "bold",
        fontColor = TEXT_STEP, pointerEvents = "none",
    }
    nightTimerClock_ = UI.Label {
        text = "30:00", fontSize = 15, fontWeight = "bold",
        fontColor = TEXT_MAIN, pointerEvents = "none",
    }
    nightTimerCard_ = UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 7,
        paddingHorizontal = 12, paddingVertical = 5,
        backgroundColor = PANEL_BG, borderRadius = 15,
        borderWidth = 2.6, borderColor = PANEL_BORDER,
        pointerEvents = "none", visible = true,
        boxShadow = AnimeUI.stickerShadow(3, 4, 120),
        children = {
            nightTimerDot_,
            nightTimerTag_,
            UI.Panel {
                width = 2, height = 13,
                backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 50 },
                pointerEvents = "none",
            },
            nightTimerClock_,
        },
    }

    rightColumn_ = UI.Panel {
        position = "absolute", top = 12, right = 12,
        flexDirection = "column", alignItems = "flex-end", gap = 8,
        pointerEvents = "none",
        children = { nightTimerCard_, railPanel_, gaugePanel_ },
    }

    root_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        pointerEvents = "box-none", visible = false,
        children = {
            markers_, leftColumn_, rightColumn_, toastPanel_, summaryOverlay_,
        },
    }
    baseRoot:AddChild(root_)
    CookingHUD.BringTicketToFront()
    ApplySafeLayout(true)
    print("[FrontBBQHUD] 前台烧烤 HUD 已挂载")
end

-- =====================================================================
-- 对外接口
-- =====================================================================
--- 整体显隐前台烧烤根叠加层（含 3D 投影浮标 markers_；首页全景/采购弹窗打开时调用 false）
---@param visible boolean
function FrontBBQHUD.SetOverlayVisible(visible)
    if root_ ~= nil then
        root_:SetVisible(visible and true or false)
    end
end

--- 只控制 HUD 面板（统计 / 订单票 / 火候条 / 飘字 / 结账单）的显示；
--- 3D 投影层（摆位总体标签）始终保留，不随靠近/远离隐藏。
---@param visible boolean
function FrontBBQHUD.SetVisible(visible)
    if root_ == nil then return end
    if not root_:IsVisible() then
        root_:SetVisible(true)
    end
    if not visible then
        SetVisible(statsPanel_, false)
        SetVisible(railPanel_, false)
        SetVisible(gaugePanel_, false)
        SetVisible(toastPanel_, false)
        SetVisible(summaryOverlay_, false)
        SetVisible(guidePanel_, false)
        visibleRailCount_ = 0
        gaugeVisible_ = false
        toastTimer_ = 0.0
    end
end

--- 刷新右上角每晚营业倒计时胶囊（30 分钟 = 1800 秒一晚）
---@param visible boolean
---@param nightNum integer
---@param remainSec number
---@param isPlaying boolean
---@param quota integer
function FrontBBQHUD.SetNightTimer(visible, nightNum, remainSec, isPlaying, quota)
    if nightTimerCard_ == nil then
        return
    end
    SetVisible(nightTimerCard_, visible)
    if not visible then
        return
    end
    local sec = math.max(0, math.ceil(remainSec or 0))
    local mm = math.floor(sec / 60)
    local ss = sec % 60
    local clockStr = string.format("%02d:%02d", mm, ss)
    local tagStr = isPlaying
        and string.format("第 %d 晚 · 营业中", nightNum)
        or string.format("第 %d 晚 · 本晚 %d 客", nightNum, quota)
    SetText(nightTimerTag_, tagStr)
    SetText(nightTimerClock_, clockStr)

    local urgent = isPlaying and sec <= 60
    local warn = isPlaying and (not urgent) and sec <= 180
    local stateKey = urgent and "urgent" or (warn and "warn" or (isPlaying and "play" or "idle"))
    if last_["timerStyle"] ~= stateKey then
        last_["timerStyle"] = stateKey
        if urgent then
            nightTimerCard_:SetStyle({
                backgroundColor = { C.red[1], C.red[2], C.red[3], 255 },
                borderColor = PANEL_BORDER,
            })
            if nightTimerDot_ ~= nil then
                nightTimerDot_:SetStyle({ backgroundColor = { 255, 244, 180, 255 } })
            end
            if nightTimerTag_ ~= nil then
                nightTimerTag_:SetStyle({ fontColor = { 255, 246, 238, 255 } })
            end
            if nightTimerClock_ ~= nil then
                nightTimerClock_:SetStyle({ fontColor = { 255, 255, 255, 255 } })
            end
        elseif warn then
            nightTimerCard_:SetStyle({
                backgroundColor = { 255, 232, 168, 255 },
                borderColor = PANEL_BORDER,
            })
            if nightTimerDot_ ~= nil then
                nightTimerDot_:SetStyle({ backgroundColor = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 } })
            end
            if nightTimerTag_ ~= nil then
                nightTimerTag_:SetStyle({ fontColor = { 132, 54, 18, 255 } })
            end
            if nightTimerClock_ ~= nil then
                nightTimerClock_:SetStyle({ fontColor = { 196, 48, 32, 255 } })
            end
        elseif isPlaying then
            nightTimerCard_:SetStyle({
                backgroundColor = PANEL_BG,
                borderColor = PANEL_BORDER,
            })
            if nightTimerDot_ ~= nil then
                nightTimerDot_:SetStyle({ backgroundColor = GREEN })
            end
            if nightTimerTag_ ~= nil then
                nightTimerTag_:SetStyle({ fontColor = TEXT_STEP })
            end
            if nightTimerClock_ ~= nil then
                nightTimerClock_:SetStyle({ fontColor = TEXT_MAIN })
            end
        else
            nightTimerCard_:SetStyle({
                backgroundColor = PANEL_BG,
                borderColor = PANEL_BORDER,
            })
            if nightTimerDot_ ~= nil then
                nightTimerDot_:SetStyle({ backgroundColor = ACCENT })
            end
            if nightTimerTag_ ~= nil then
                nightTimerTag_:SetStyle({ fontColor = TEXT_STEP })
            end
            if nightTimerClock_ ~= nil then
                nightTimerClock_:SetStyle({ fontColor = TEXT_MAIN })
            end
        end
    end
end

---@param served integer
---@param target integer
---@param revenue integer
---@param reputation integer
---@param targetRevenue? integer 目标营业额
---@param nightNum? integer 第几晚
function FrontBBQHUD.SetStats(served, target, revenue, reputation, targetRevenue, nightNum)
    SetVisible(statsPanel_, true)
    local goal = targetRevenue or 0
    local reached = goal > 0 and revenue >= goal
    local ratio = (goal > 0) and math.max(0.0, math.min(1.0, revenue / goal)) or 0.0
    local pct = math.floor(ratio * 100 + 0.5)
    SetText(subTitleLabel_, string.format("前台自取 · 第 %d 晚", nightNum or 1))
    SetText(servedLabel_, string.format("顾客 %d/%d 位", served, target))
    SetText(targetValueLabel_, string.format("¥%d", goal))
    SetText(progressPctLabel_, string.format("当前营业进度 %d%%", pct))
    SetText(progressValueLabel_, string.format("¥%d / ¥%d", revenue, goal))
    if progressFill_ ~= nil then
        local barKey = string.format("%d:%s", pct, tostring(reached))
        if last_["bizbar"] ~= barKey then
            last_["bizbar"] = barKey
            progressFill_:SetStyle({
                width = string.format("%d%%", pct),
                backgroundColor = reached and GREEN or ACCENT,
            })
        end
    end
    local hearts = ""
    for i = 1, reputation do
        hearts = hearts .. "♥"
    end
    if hearts == "" then
        hearts = "0/3"
    end
    SetText(repLabel_, "口碑 " .. hearts)
    if repLabel_ ~= nil then
        repLabel_:SetStyle({ fontColor = (reputation <= 1) and RED
            or { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 } })
    end
end

---@param cards table[] 每条车道单张票的数据；nil 表示隐藏该卡
function FrontBBQHUD.SetTickets(cards)
    if railPanel_ == nil then return end
    local anyVisible = false
    local count = 0
    for i = 1, 3 do
        local data = cards[i]
        local card = cards_[i]
        if data == nil then
            SetVisible(card.root, false)
        else
            anyVisible = true
            count = count + 1
            SetVisible(card.root, true)
            local lane = data.lane or i
            local lc = LANE_COL[lane]
            local ll = LANE_LIGHT[lane]
            SetText(card.laneLabel, data.laneLetter or "A")
            card.strip:SetStyle({ backgroundColor = lc })
            SetText(card.numLabel, data.numText or "")
            SetText(card.statusLabel, data.statusText or "")
            card.statusLabel:SetStyle({ fontColor = data.statusColor or { 255, 255, 255, 255 } })
            card.statusPill:SetStyle({ backgroundColor = data.statusBg
                or { C.green[1], C.green[2], C.green[3], 255 } })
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
                backgroundColor = data.highlight and { 255, 247, 214, 255 } or PANEL_BG,
                borderColor = data.highlight and { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 } or PANEL_BORDER,
                borderWidth = data.highlight and 3.5 or 3,
            })
        end
    end
    visibleRailCount_ = count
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
    gaugeVisible_ = visible and true or false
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
    toastLabel_:SetStyle({ fontColor = TEXT_MAIN })
    if toastAccent_ ~= nil then
        toastAccent_:SetStyle({ backgroundColor = color or { C.coral[1], C.coral[2], C.coral[3], 255 } })
    end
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
