-- Game/StockMonitorUI.lua
-- Q 版「食材实时使用程度」悬浮看板（纯 NanoVG 自绘 Widget，60fps 流畅动画）：
--   · 实时 1:1 显示全店 15 种食材（9 烧烤生串 + 4 吧台酒水 + 2 后厨米蛋）的精确剩余量、库容进度条与已用/已购统计；
--   · 采购多少立刻涨多少（绿光充盈 + 原地弹出 "+N" 飘字），用了多少立刻少多少（残影条缩回 + 原地弹出 "-N" 飘字）；
--   · 支持一键折叠为迷你胶囊，点击购物车快捷图标直达食材采购中心；自动避让左上营业卡/后厨卡与安全区。
local UI = require("urhox-libs/UI")
local ShopEconomy = require("Game.ShopEconomy")

local StockMonitorUI = {}

-- 统一 Q 版奶霜焦糖配色（全部纯 Lua 数字表，不在 props 中存 NVGcolor userdata）
local CHOC       = { 74, 40, 22 }
local CHOC_SOFT  = { 126, 86, 62 }
local CREAM_TOP  = { 255, 250, 238 }
local CREAM_BOT  = { 252, 238, 212 }
local CELL_BG    = { 255, 246, 226 }
local TRACK_BG   = { 226, 206, 178 }
local HEADER_TOP = { 255, 212, 118 }
local HEADER_BOT = { 244, 168, 56 }
local GREEN_BAR  = { 68, 198, 108 }
local YELLOW_BAR = { 248, 184, 42 }
local ORANGE_BAR = { 244, 118, 48 }
local RED_BAR    = { 232, 62, 72 }
local BUY_GLOW   = { 64, 216, 126 }
local USE_TRAIL  = { 255, 112, 92 }

local PANEL_W = 246
local COLLAPSED_H = 38
local EXPANDED_H = 368

---@class ItemAnimState
---@field display number       当前平滑展示的库存值
---@field trail number         延迟残影值（消耗时缓慢追赶，直观显示刚少了多少）
---@field flashTimer number    边框高亮闪烁计时（秒）
---@field flashSign integer    +1 采购绿光 / -1 消耗红光
---@field popTimer number      原地飘字计时（秒）
---@field popDelta integer     合并后的飘字增量（+N / -N）

---@class StockGroupDef
---@field title string
---@field dotRGB integer[]
---@field items ShopItemDef[]

-- 预分组：烧烤(9) / 酒水(4) / 后厨(2)
---@type StockGroupDef[]
local GROUPS = {
    { title = "烧烤生串", dotRGB = { 236, 94, 72 },  items = ShopEconomy.GetItemsByCategory("bbq") },
    { title = "吧台酒水", dotRGB = { 66, 168, 236 }, items = ShopEconomy.GetItemsByCategory("drink") },
    { title = "后厨食材", dotRGB = { 242, 176, 46 }, items = ShopEconomy.GetItemsByCategory("kitchen") },
}

-- =====================================================================
-- NanoVG 绘制小工具
-- =====================================================================
---@param vg NVGContextWrapper
---@param x number
---@param y number
---@param text string
---@param size number
---@param align integer
---@param r integer
---@param g integer
---@param b integer
---@param strokeW? number
---@param sr? integer
---@param sg? integer
---@param sb? integer
---@param alpha? integer
local function DrawText(vg, x, y, text, size, align, r, g, b, strokeW, sr, sg, sb, alpha)
    local a = alpha or 255
    nvgFontFace(vg, "sans")
    nvgFontSize(vg, size)
    nvgTextAlign(vg, align)
    if strokeW ~= nil and strokeW > 0 then
        nvgFillColor(vg, nvgRGBA(sr or 74, sg or 40, sb or 22, a))
        for i = 0, 7 do
            local ang = i * 0.785398
            nvgText(vg, x + math.cos(ang) * strokeW, y + math.sin(ang) * strokeW, text)
        end
    end
    nvgFillColor(vg, nvgRGBA(r, g, b, a))
    nvgText(vg, x, y, text)
end

---@param vg NVGContextWrapper
---@param cx number
---@param cy number
---@param s number
local function DrawMiniBasketIcon(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.85, cy - s * 0.15)
    nvgLineTo(vg, cx + s * 0.85, cy - s * 0.15)
    nvgLineTo(vg, cx + s * 0.62, cy + s * 0.72)
    nvgLineTo(vg, cx - s * 0.62, cy + s * 0.72)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 246, 224, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(74, 40, 22, 255))
    nvgStrokeWidth(vg, 1.8)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgArc(vg, cx, cy - s * 0.16, s * 0.50, math.pi, 0, NVG_CW)
    nvgStrokeColor(vg, nvgRGBA(74, 40, 22, 255))
    nvgStrokeWidth(vg, 1.8)
    nvgStroke(vg)

    -- 篮子里三枚迷你彩色小圆点代表食材
    nvgBeginPath(vg)
    nvgCircle(vg, cx - s * 0.28, cy + s * 0.26, s * 0.18)
    nvgFillColor(vg, nvgRGBA(236, 94, 72, 255))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx + s * 0.28, cy + s * 0.26, s * 0.18)
    nvgFillColor(vg, nvgRGBA(74, 198, 108, 255))
    nvgFill(vg)
end

---@param ratio number
---@param cur integer
---@param safeStock integer
---@return integer[]
local function PickBarColor(ratio, cur, safeStock)
    if cur <= 0 then
        return RED_BAR
    elseif cur < math.max(3, math.floor(safeStock * 0.5)) or ratio < 0.15 then
        return ORANGE_BAR
    elseif ratio < 0.35 then
        return YELLOW_BAR
    end
    return GREEN_BAR
end

-- =====================================================================
-- 自定义 Q 版自绘监控组件
-- =====================================================================
local QStockMonitor = UI.Widget:Extend("QStockMonitor")

---@class QStockMonitor : Widget
---@field collapsed boolean
---@field clock number
---@field anims table<string, ItemAnimState>
---@field lastDeltaText string
---@field lastDeltaSign integer
---@field lastDeltaTimer number
---@field toggleRect table
---@field shopRect table
---@field onOpenMarket (fun())|nil
---@field onToggleCollapse (fun(collapsed: boolean))|nil
---@field SyncImmediate fun(self: QStockMonitor)
---@field NotifyDelta fun(self: QStockMonitor, key: string, delta: integer, newStock: integer)
---@field Tick fun(self: QStockMonitor, dt: number)
function QStockMonitor:Init(props)
    UI.Widget.Init(self, props)
    self.collapsed = false
    self.clock = 0.0
    self.anims = {}
    self.lastDeltaText = ""
    self.lastDeltaSign = 0
    self.lastDeltaTimer = 0.0
    self.toggleRect = { x = 0, y = 0, w = 0, h = 0 }
    self.shopRect = { x = 0, y = 0, w = 0, h = 0 }
    self.onOpenMarket = (props and props.onOpenMarket) or nil
    self.onToggleCollapse = (props and props.onToggleCollapse) or nil
    self:SyncImmediate()
end

function QStockMonitor:SyncImmediate()
    for _, def in ipairs(ShopEconomy.ITEMS) do
        local cur = ShopEconomy.GetStock(def.key)
        self.anims[def.key] = {
            display = cur,
            trail = cur,
            flashTimer = 0.0,
            flashSign = 0,
            popTimer = 0.0,
            popDelta = 0,
        }
    end
end

---@param key string
---@param delta integer
---@param newStock integer
function QStockMonitor:NotifyDelta(key, delta, newStock)
    local st = self.anims[key]
    if st == nil then
        st = {
            display = newStock - delta,
            trail = newStock - delta,
            flashTimer = 0.0,
            flashSign = 0,
            popTimer = 0.0,
            popDelta = 0,
        }
        self.anims[key] = st
    end
    local sign = delta > 0 and 1 or -1
    -- 同方向连续变动时合并飘字（如连买多包或连取 2 串）
    if st.popTimer > 0.25 and st.flashSign == sign then
        st.popDelta = st.popDelta + delta
    else
        st.popDelta = delta
    end
    st.flashSign = sign
    st.flashTimer = 1.65
    st.popTimer = 1.75
    if delta > 0 then
        -- 采购加货时 trail 立刻跟上，由绿光展现增长
        st.trail = math.max(st.trail, newStock)
    else
        -- 消耗减货时保留旧高度做残影缓缓回缩
        st.trail = math.max(st.trail, newStock - delta)
    end

    local def = ShopEconomy.GetItem(key)
    local shortName = def ~= nil and def.short or key
    local unit = def ~= nil and def.unit or ""
    if delta > 0 then
        self.lastDeltaText = string.format("%s +%d%s", shortName, delta, unit)
    else
        self.lastDeltaText = string.format("%s %d%s", shortName, delta, unit)
    end
    self.lastDeltaSign = sign
    self.lastDeltaTimer = 2.4
end

---@param dt number
function QStockMonitor:Tick(dt)
    self.clock = self.clock + dt
    if self.lastDeltaTimer > 0.0 then
        self.lastDeltaTimer = math.max(0.0, self.lastDeltaTimer - dt)
    end
    local follow = math.min(1.0, dt * 11.0)
    local trailFollow = math.min(1.0, dt * 3.2)
    for _, def in ipairs(ShopEconomy.ITEMS) do
        local cur = ShopEconomy.GetStock(def.key)
        local st = self.anims[def.key]
        if st == nil then
            st = {
                display = cur, trail = cur,
                flashTimer = 0.0, flashSign = 0, popTimer = 0.0, popDelta = 0,
            }
            self.anims[def.key] = st
        end
        st.display = st.display + (cur - st.display) * follow
        if math.abs(cur - st.display) < 0.02 then
            st.display = cur
        end
        if st.trail > cur then
            st.trail = st.trail + (cur - st.trail) * trailFollow
            if st.trail - cur < 0.04 then
                st.trail = cur
            end
        else
            st.trail = cur
        end
        if st.flashTimer > 0.0 then
            st.flashTimer = math.max(0.0, st.flashTimer - dt)
        end
        if st.popTimer > 0.0 then
            st.popTimer = math.max(0.0, st.popTimer - dt)
        end
    end
end

---@param rect table
---@param px number
---@param py number
---@return boolean
local function HitRect(rect, px, py)
    return rect ~= nil and px >= rect.x and px <= rect.x + rect.w
        and py >= rect.y and py <= rect.y + rect.h
end

---@param ev table
function QStockMonitor:OnPointerUp(ev)
    local px = ev and ev.x or 0
    local py = ev and ev.y or 0
    if HitRect(self.shopRect, px, py) then
        if self.onOpenMarket ~= nil then
            self.onOpenMarket()
        end
        return
    end
    if HitRect(self.toggleRect, px, py) then
        self.collapsed = not self.collapsed
        self:SetStyle({ height = self.collapsed and COLLAPSED_H or EXPANDED_H })
        if self.onToggleCollapse ~= nil then
            self.onToggleCollapse(self.collapsed)
        end
        return
    end
    -- 折叠态点击整颗迷你胶囊也能展开
    if self.collapsed then
        self.collapsed = false
        self:SetStyle({ height = EXPANDED_H })
        if self.onToggleCollapse ~= nil then
            self.onToggleCollapse(false)
        end
    end
end

---@param vg NVGContextWrapper
function QStockMonitor:Render(vg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local x, y, w, h = l.x, l.y, l.w, l.h
    local totalStock = ShopEconomy.GetTotalStock()
    local totalMax = math.max(1, ShopEconomy.GetTotalMaxStock())
    local totalUsed = ShopEconomy.GetTotalUsed()
    local totalBought = ShopEconomy.GetTotalBought()
    local outCount = ShopEconomy.GetAlertCounts()

    -- 1. Q 版贴纸硬投影 + 奶霜外框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 3, y + 4, w, h, 16)
    nvgFillColor(vg, nvgRGBA(CHOC[1], CHOC[2], CHOC[3], 92))
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, 16)
    local bg = nvgLinearGradient(vg, x, y, x, y + h,
        nvgRGBA(CREAM_TOP[1], CREAM_TOP[2], CREAM_TOP[3], 246),
        nvgRGBA(CREAM_BOT[1], CREAM_BOT[2], CREAM_BOT[3], 246))
    nvgFillPaint(vg, bg)
    nvgFill(vg)

    -- 2. 顶部暖焦糖标题带
    local hdrH = 34
    nvgBeginPath(vg)
    if self.collapsed then
        nvgRoundedRect(vg, x + 2, y + 2, w - 4, h - 4, 14)
    else
        nvgRoundedRectVarying(vg, x + 2, y + 2, w - 4, hdrH, 14, 14, 4, 4)
    end
    local hg = nvgLinearGradient(vg, x, y + 2, x, y + 2 + hdrH,
        nvgRGBA(HEADER_TOP[1], HEADER_TOP[2], HEADER_TOP[3], 255),
        nvgRGBA(HEADER_BOT[1], HEADER_BOT[2], HEADER_BOT[3], 255))
    nvgFillPaint(vg, hg)
    nvgFill(vg)

    -- 顶部光泽条
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 10, y + 5, w - 20, 6, 3)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 110))
    nvgFill(vg)

    local midY = y + (self.collapsed and (h * 0.5) or (hdrH * 0.5 + 2))
    DrawMiniBasketIcon(vg, x + 18, midY, 8.2)

    if self.collapsed then
        -- 折叠迷你胶囊态：仍实时显示总余量、已用与最近飘字
        local titleStr = string.format("食材 %d/%d", totalStock, totalMax)
        if self.lastDeltaTimer > 0.01 then
            titleStr = titleStr .. " · " .. self.lastDeltaText
        elseif outCount > 0 then
            titleStr = string.format("食材 %d/%d · %d缺", totalStock, totalMax, outCount)
        else
            titleStr = string.format("食材 %d/%d · 用%d", totalStock, totalMax, totalUsed)
        end
        DrawText(vg, x + 31, midY + 0.5, titleStr, 12.2,
            NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, 74, 40, 22, 1.3, 255, 248, 228)
    else
        DrawText(vg, x + 31, midY + 0.5, "实时食材", 13.5,
            NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, 255, 252, 242, 2.0, 96, 46, 18)
        DrawText(vg, x + 95, midY + 0.5, string.format("%d/%d", totalStock, totalMax), 11.5,
            NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, 88, 46, 18, 1.1, 255, 246, 218)
    end

    -- 标题栏右上两颗迷你按钮：「+进货」小胶囊 + 「收起/展开」箭头钮
    local toggleW, toggleH = 24, 22
    local toggleX = x + w - toggleW - 8
    local toggleY = midY - toggleH * 0.5
    self.toggleRect = { x = toggleX, y = toggleY, w = toggleW, h = toggleH }

    nvgBeginPath(vg)
    nvgRoundedRect(vg, toggleX, toggleY, toggleW, toggleH, 8)
    nvgFillColor(vg, nvgRGBA(255, 248, 232, 245))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(CHOC[1], CHOC[2], CHOC[3], 220))
    nvgStrokeWidth(vg, 1.8)
    nvgStroke(vg)
    DrawText(vg, toggleX + toggleW * 0.5, midY + 0.5, self.collapsed and "+" or "-", 14,
        NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE, CHOC[1], CHOC[2], CHOC[3])

    local shopW, shopH = 38, 22
    local shopX = toggleX - shopW - 5
    local shopY = midY - shopH * 0.5
    if not self.collapsed then
        self.shopRect = { x = shopX, y = shopY, w = shopW, h = shopH }
        nvgBeginPath(vg)
        nvgRoundedRect(vg, shopX, shopY, shopW, shopH, 8)
        local sbCol = outCount > 0 and RED_BAR or { 66, 188, 108 }
        nvgFillColor(vg, nvgRGBA(sbCol[1], sbCol[2], sbCol[3], 255))
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(CHOC[1], CHOC[2], CHOC[3], 235))
        nvgStrokeWidth(vg, 1.8)
        nvgStroke(vg)
        DrawText(vg, shopX + shopW * 0.5, midY + 0.5, "采购", 10.5,
            NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE, 255, 255, 255, 1.2, 64, 32, 16)
    else
        self.shopRect = { x = 0, y = 0, w = 0, h = 0 }
    end

    if self.collapsed then
        -- 折叠态外框描边
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x, y, w, h, 16)
        nvgStrokeColor(vg, nvgRGBA(CHOC[1], CHOC[2], CHOC[3], 255))
        nvgStrokeWidth(vg, 2.6)
        nvgStroke(vg)
        return
    end

    -- 3. 全店总览进度条 + 已购 / 已用 实时计量带
    local curY = y + hdrH + 7
    local padX = 9
    local innerW = w - padX * 2
    local totalRatio = math.max(0.0, math.min(1.0, totalStock / totalMax))
    local pctInt = math.floor(totalRatio * 100 + 0.5)

    -- 上行统计字：左「总余量 XX%」 右「已购+N · 已用-N」（刚有变动时右侧高光播报最新一条）
    DrawText(vg, x + padX, curY + 5, string.format("总充裕度 %d%%", pctInt), 10.5,
        NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, CHOC[1], CHOC[2], CHOC[3])
    if self.lastDeltaTimer > 0.01 then
        local dc = self.lastDeltaSign > 0 and { 26, 152, 74 } or { 216, 52, 62 }
        DrawText(vg, x + w - padX, curY + 5, self.lastDeltaText, 11.2,
            NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE, dc[1], dc[2], dc[3], 1.1, 255, 252, 240)
    else
        DrawText(vg, x + w - padX, curY + 5, string.format("购+%d · 用-%d", totalBought, totalUsed), 10.2,
            NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE, CHOC_SOFT[1], CHOC_SOFT[2], CHOC_SOFT[3])
    end

    -- 总览粗进度条
    local totBarY = curY + 13
    local totBarH = 8
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + padX, totBarY, innerW, totBarH, 4)
    nvgFillColor(vg, nvgRGBA(TRACK_BG[1], TRACK_BG[2], TRACK_BG[3], 255))
    nvgFill(vg)
    local totFillW = innerW * totalRatio
    if totFillW > 2 then
        local bc = (outCount > 0) and ORANGE_BAR or ((totalRatio < 0.20) and YELLOW_BAR or GREEN_BAR)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x + padX, totBarY, math.max(6, totFillW), totBarH, 4)
        nvgFillColor(vg, nvgRGBA(bc[1], bc[2], bc[3], 255))
        nvgFill(vg)
    end
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + padX, totBarY, innerW, totBarH, 4)
    nvgStrokeColor(vg, nvgRGBA(CHOC[1], CHOC[2], CHOC[3], 150))
    nvgStrokeWidth(vg, 1.3)
    nvgStroke(vg)

    curY = totBarY + totBarH + 7

    -- 4. 三大分组 × 全部 15 种食材（2 列紧凑实时进度格，零翻页、一眼尽览！）
    local colGap = 6
    local cellW = (innerW - colGap) * 0.5
    local cellH = 27
    local rowGap = 4

    for _, grp in ipairs(GROUPS) do
        -- 分组小标题行
        local grpStock, grpMax = 0, 0
        for _, def in ipairs(grp.items) do
            grpStock = grpStock + ShopEconomy.GetStock(def.key)
            grpMax = grpMax + def.maxStock
        end
        nvgBeginPath(vg)
        nvgCircle(vg, x + padX + 4, curY + 6, 3.6)
        nvgFillColor(vg, nvgRGBA(grp.dotRGB[1], grp.dotRGB[2], grp.dotRGB[3], 255))
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(CHOC[1], CHOC[2], CHOC[3], 200))
        nvgStrokeWidth(vg, 1.0)
        nvgStroke(vg)

        DrawText(vg, x + padX + 12, curY + 6, grp.title, 10.6,
            NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, CHOC[1], CHOC[2], CHOC[3])
        DrawText(vg, x + w - padX, curY + 6, string.format("%d/%d", grpStock, grpMax), 9.8,
            NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE, CHOC_SOFT[1], CHOC_SOFT[2], CHOC_SOFT[3])

        curY = curY + 14

        -- 2 列食材格
        local n = #grp.items
        for idx, def in ipairs(grp.items) do
            local col = (idx - 1) % 2
            local row = math.floor((idx - 1) / 2)
            local cx = x + padX + col * (cellW + colGap)
            local cy = curY + row * (cellH + rowGap)
            local cur = ShopEconomy.GetStock(def.key)
            local maxS = math.max(1, def.maxStock)
            local st = self.anims[def.key]
            local disp = st ~= nil and st.display or cur
            local trail = st ~= nil and st.trail or cur
            local flashT = st ~= nil and st.flashTimer or 0.0
            local flashSign = st ~= nil and st.flashSign or 0

            local ratio = math.max(0.0, math.min(1.0, disp / maxS))
            local trailRatio = math.max(ratio, math.min(1.0, trail / maxS))
            local barCol = PickBarColor(ratio, cur, def.safeStock)

            -- 格底（缺货闪烁浅红警示；刚采购/消耗瞬时泛色）
            local bgR, bgG, bgB = CELL_BG[1], CELL_BG[2], CELL_BG[3]
            if cur <= 0 then
                local pulse = 0.5 + 0.5 * math.sin(self.clock * 7.0)
                bgR = 255
                bgG = math.floor(218 + 20 * pulse)
                bgB = math.floor(214 + 20 * pulse)
            elseif flashT > 0.01 then
                local k = math.min(1.0, flashT / 1.4) * 0.35
                if flashSign > 0 then
                    bgR = math.floor(bgR * (1 - k) + 206 * k)
                    bgG = math.floor(bgG * (1 - k) + 255 * k)
                    bgB = math.floor(bgB * (1 - k) + 216 * k)
                else
                    bgR = math.floor(bgR * (1 - k) + 255 * k)
                    bgG = math.floor(bgG * (1 - k) + 214 * k)
                    bgB = math.floor(bgB * (1 - k) + 204 * k)
                end
            end

            nvgBeginPath(vg)
            nvgRoundedRect(vg, cx, cy, cellW, cellH, 7)
            nvgFillColor(vg, nvgRGBA(bgR, bgG, bgB, 255))
            nvgFill(vg)

            -- 格描边（变动中或空货高亮）
            local br, bgC, bb, ba, bw = CHOC[1], CHOC[2], CHOC[3], 85, 1.2
            if cur <= 0 then
                br, bgC, bb, ba, bw = RED_BAR[1], RED_BAR[2], RED_BAR[3], 235, 1.8
            elseif flashT > 0.01 then
                local k = math.min(1.0, flashT / 0.8)
                local fc = flashSign > 0 and BUY_GLOW or USE_TRAIL
                br, bgC, bb = fc[1], fc[2], fc[3]
                ba = math.floor(100 + 155 * k)
                bw = 1.9
            end
            nvgStrokeColor(vg, nvgRGBA(br, bgC, bb, ba))
            nvgStrokeWidth(vg, bw)
            nvgStroke(vg)

            -- 食材名 + 实时余量/库容数字（采购多少涨多少，用了多少少多少）
            local textY = cy + 9
            DrawText(vg, cx + 6, textY, def.short, 10.6,
                NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, CHOC[1], CHOC[2], CHOC[3])

            local numStr = string.format("%d/%d", cur, maxS)
            local nr, ng, nb = CHOC[1], CHOC[2], CHOC[3]
            if cur <= 0 then
                nr, ng, nb = 212, 34, 46
            elseif cur < math.max(3, math.floor(def.safeStock * 0.5)) then
                nr, ng, nb = 204, 88, 16
            end
            DrawText(vg, cx + cellW - 5, textY, numStr, 9.8,
                NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE, nr, ng, nb)

            -- 底部 6px 真实使用程度进度条（底槽 + 消耗残影条 + 现存实心条）
            local bx = cx + 5
            local by = cy + cellH - 8.5
            local bwMax = cellW - 10
            local bh = 5.5
            nvgBeginPath(vg)
            nvgRoundedRect(vg, bx, by, bwMax, bh, 2.75)
            nvgFillColor(vg, nvgRGBA(TRACK_BG[1], TRACK_BG[2], TRACK_BG[3], 255))
            nvgFill(vg)

            -- 消耗残影（红色缓缓缩回） / 采购增长预览（亮薄荷绿充盈）
            if trailRatio > ratio + 0.004 then
                local tw = math.max(3, bwMax * trailRatio)
                local tc = (flashSign > 0) and BUY_GLOW or USE_TRAIL
                local ta = (flashSign > 0) and 130 or 195
                nvgBeginPath(vg)
                nvgRoundedRect(vg, bx, by, tw, bh, 2.75)
                nvgFillColor(vg, nvgRGBA(tc[1], tc[2], tc[3], ta))
                nvgFill(vg)
            end

            -- 现存实心条
            if cur > 0 then
                local fw = math.max(4, bwMax * ratio)
                nvgBeginPath(vg)
                nvgRoundedRect(vg, bx, by, fw, bh, 2.75)
                nvgFillColor(vg, nvgRGBA(barCol[1], barCol[2], barCol[3], 255))
                nvgFill(vg)
                -- 刚采购加货时叠加柔和白亮高光
                if flashT > 0.01 and flashSign > 0 then
                    local ga = math.floor(150 * math.min(1.0, flashT))
                    nvgBeginPath(vg)
                    nvgRoundedRect(vg, bx, by, fw, bh * 0.55, 2)
                    nvgFillColor(vg, nvgRGBA(255, 255, 255, ga))
                    nvgFill(vg)
                end
            end

            -- 原地弹出实时变化小气泡（+N 翠绿 / -N 草莓红），精控在格内上浮不遮挡上行数字
            if st ~= nil and st.popTimer > 0.01 and st.popDelta ~= 0 then
                local p = 1.0 - (st.popTimer / 1.75) -- 0..1
                local rise = p * 5.0
                local alpha = math.floor(255 * math.max(0.0, math.min(1.0, st.popTimer / 0.45)))
                local pStr = st.popDelta > 0 and ("+" .. tostring(st.popDelta)) or tostring(st.popDelta)
                local pr, pg, pb = 22, 166, 76
                if st.popDelta < 0 then
                    pr, pg, pb = 226, 44, 56
                end
                local badgeW = (#pStr >= 3) and 30 or 24
                local badgeH = 14
                local px = cx + cellW * 0.5 - badgeW * 0.5 + 4
                local py = cy + 3 - rise
                nvgBeginPath(vg)
                nvgRoundedRect(vg, px, py, badgeW, badgeH, 6)
                nvgFillColor(vg, nvgRGBA(pr, pg, pb, math.floor(alpha * 0.94)))
                nvgFill(vg)
                nvgStrokeColor(vg, nvgRGBA(255, 255, 255, alpha))
                nvgStrokeWidth(vg, 1.3)
                nvgStroke(vg)
                DrawText(vg, px + badgeW * 0.5, py + badgeH * 0.5 + 0.5, pStr, 10.0,
                    NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE, 255, 255, 255, 0, 0, 0, 0, alpha)
            end
        end

        local rows = math.ceil(n / 2)
        curY = curY + rows * (cellH + rowGap) + 4
    end

    -- 5. 最外层 Q 版深焦糖粗描边
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, 16)
    nvgStrokeColor(vg, nvgRGBA(CHOC[1], CHOC[2], CHOC[3], 255))
    nvgStrokeWidth(vg, 2.6)
    nvgStroke(vg)
end

-- =====================================================================
-- 模块生命周期与布局避让
-- =====================================================================
local built_ = false
local visible_ = false
local lastTop_ = -1.0
local lastLeft_ = -1.0
---@type QStockMonitor|nil
local monitor_

---@param parentRoot Panel
---@param opts? { onOpenMarket?: fun() }
function StockMonitorUI.Build(parentRoot, opts)
    if built_ then
        return
    end
    built_ = true
    monitor_ = QStockMonitor:new({
        position = "absolute",
        left = 12,
        top = 158,
        width = PANEL_W,
        height = EXPANDED_H,
        visible = false,
        onOpenMarket = opts and opts.onOpenMarket or nil,
    }) --[[@as QStockMonitor]]
    parentRoot:AddChild(monitor_)

    ShopEconomy.OnDelta(function(key, delta, newStock)
        if monitor_ ~= nil then
            monitor_:NotifyDelta(key, delta, newStock)
        end
    end)
    print("[StockMonitorUI] 实时食材使用程度看板已挂载（15 种食材 1:1 实时显示）")
end

---@param visible boolean
---@param topCardOccupied? boolean 左上角是否显示着营业统计卡/后厨菜谱卡（自动避让不重叠）
function StockMonitorUI.SetVisible(visible, topCardOccupied)
    visible_ = visible and true or false
    if monitor_ == nil then
        return
    end
    monitor_:SetVisible(visible_)
    if not visible_ then
        return
    end
    local saLeft, saTop = 0, 0
    if UI.GetSafeAreaInsets ~= nil then
        local sa = UI.GetSafeAreaInsets()
        if sa ~= nil then
            saLeft = sa.left or 0
            saTop = sa.top or 0
        end
    end
    local targetLeft = 12 + saLeft
    local targetTop = (topCardOccupied and 158 or 16) + saTop
    if math.abs(targetLeft - lastLeft_) > 0.5 or math.abs(targetTop - lastTop_) > 0.5 then
        lastLeft_ = targetLeft
        lastTop_ = targetTop
        monitor_:SetStyle({ left = targetLeft, top = targetTop })
    end
end

---@param collapsed boolean
function StockMonitorUI.SetCollapsed(collapsed)
    if monitor_ == nil then
        return
    end
    monitor_.collapsed = collapsed and true or false
    monitor_:SetStyle({ height = monitor_.collapsed and COLLAPSED_H or EXPANDED_H })
end

---@param dt number
function StockMonitorUI.Update(dt)
    if monitor_ == nil then
        return
    end
    monitor_:Tick(dt)
end

return StockMonitorUI
