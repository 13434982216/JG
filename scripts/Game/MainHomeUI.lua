-- Game/MainHomeUI.lua
-- Q 版萌系立体果冻风 3D 全景首页 + 营业态底部 Q 版迷你快捷条：
--   · 左上角：破框圆形品牌 Logo 叠压在双层焦糖暖木 × 奶霜手账招牌板上，配 4 枚 Q 萌资源小胶囊；
--   · 右侧列（自动避让手机右上角系统胶囊）：竖排 4 颗圆滚滚 Q 弹果冻泡泡（三态动态天气 / 复位视角 / 食材采购 / 装修叠楼），
--     自带真实按下压陷物理弹性手感与缺货/套装提示气泡；
--   · 右下角：元气草莓红双层立体果冻大按钮「开始营业 / 继续营业」（配跳动暖金小火苗图标），
--     100% 释放正下方 3D 大楼、雪人、积雪庭院与对面路平台烟花视野！
--   · 进入店内后底部居中保留同款焦糖棕描边奶霜 Q 版快捷条（楼层 / 钱包 / 采购 / 装修 / 天气 / 首页）。
local UI = require("urhox-libs/UI")
local AnimeUI = require("Game.AnimeUI")
local ShopEconomy = require("Game.ShopEconomy")
local RenovationState = require("Game.RenovationState")
local BuildingManager = require("Game.BuildingManager")
local ShopSignage = require("Game.ShopSignage")
local RainWeather = require("Game.RainWeather")
local Player = require("Game.Player")

local MainHomeUI = {}

-- ===== Q 版萌系暖色体系（焦糖巧克力深棕描边 + 奶霜暖米底 + 高光立体果冻色） =====
local CHOC_ARR   = { 74, 40, 22, 255 }
local CREAM_ARR  = { 255, 246, 228, 255 }
local CREAM2_ARR = { 248, 228, 194, 255 }
local CORAL_ARR  = { 238, 76, 82, 255 }
local CORAL_DK   = { 206, 48, 58, 255 }
local SUNNY_ARR  = { 255, 214, 92, 255 }
local SUNNY_DK   = { 238, 174, 44, 255 }
local PINK_ARR   = { 255, 166, 208, 255 }
local PINK_DK    = { 234, 108, 166, 255 }
local SNOW_ARR   = { 178, 232, 255, 255 }
local SNOW_DK    = { 114, 196, 248, 255 }
local RAIN_ARR   = { 154, 214, 255, 255 }
local RAIN_DK    = { 94, 166, 236, 255 }
local WHITE_ARR  = { 255, 252, 246, 255 }
local GOLD_TEXT  = { 178, 102, 16, 255 }

local CHOC_NVG   = nvgRGBA(74, 40, 22, 255)
local SHADOW_NVG = nvgRGBA(44, 20, 10, 125)
local CREAM_NVG  = nvgRGBA(255, 246, 228, 255)
local WOOD_TOP   = nvgRGBA(228, 166, 94, 255)
local WOOD_BOT   = nvgRGBA(178, 110, 52, 255)
local WOOD_LIP   = nvgRGBA(136, 78, 32, 255)
local GOLD_COIN  = nvgRGBA(246, 184, 52, 255)

-- ===== NanoVG 通用 Q 版绘制原语 =====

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
local function DrawQText(vg, x, y, text, size, align, r, g, b, strokeW, sr, sg, sb)
    nvgFontFace(vg, "sans")
    nvgFontSize(vg, size)
    nvgTextAlign(vg, align)
    if strokeW ~= nil and strokeW > 0 then
        nvgFillColor(vg, nvgRGBA(sr or 74, sg or 40, sb or 22, 255))
        for i = 0, 11 do
            local a = i * (math.pi * 2.0 / 12.0)
            nvgText(vg, x + math.cos(a) * strokeW, y + math.sin(a) * strokeW, text, nil)
        end
    end
    nvgFillColor(vg, nvgRGBA(r, g, b, 255))
    nvgText(vg, x, y, text, nil)
end

--- Q 弹双层立体果冻圆角框（支持按下压陷偏移 pressY）
---@param vg NVGContextWrapper
---@param x number
---@param y number
---@param w number
---@param h number
---@param rad number
---@param topC any
---@param botC any
---@param lipC any
---@param lipH number
---@param pressY? number
local function DrawJellyBox(vg, x, y, w, h, rad, topC, botC, lipC, lipH, pressY)
    local py = pressY or 0.0
    local topY = y + py
    local remLip = math.max(1.5, lipH - py)
    -- 外柔和落影
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 1, y + 4.0, w, h + lipH, rad + 1)
    nvgFillColor(vg, SHADOW_NVG)
    nvgFill(vg)
    -- 底部厚实立体压边
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, topY + remLip, w, h, rad)
    nvgFillColor(vg, lipC)
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG)
    nvgStrokeWidth(vg, 2.8)
    nvgStroke(vg)
    -- 主糖霜渐变面
    local grad = nvgLinearGradient(vg, x, topY, x, topY + h, topC, botC)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, topY, w, h, rad)
    nvgFillPaint(vg, grad)
    nvgFill(vg)
    -- 顶部水润奶油高光条 + 左上水滴亮斑
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 6, topY + 3.5, w - 12, math.min(h * 0.36, 15), math.max(4, rad * 0.55))
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 92))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgEllipse(vg, x + rad * 0.72 + 4, topY + 8, 5.2, 2.6)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 165))
    nvgFill(vg)
    -- 温暖焦糖棕外描边
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, topY, w, h, rad)
    nvgStrokeColor(vg, CHOC_NVG)
    nvgStrokeWidth(vg, 2.8)
    nvgStroke(vg)
end

-- ===== 矢量手绘 Q 版小图标 =====

local function IconSnowflake(vg, cx, cy, s)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 255))
    nvgStrokeWidth(vg, 3.0)
    nvgLineCap(vg, NVG_ROUND)
    for i = 0, 5 do
        local a = i * (math.pi / 3.0)
        local dx, dy = math.cos(a) * s, math.sin(a) * s
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy)
        nvgLineTo(vg, cx + dx, cy + dy)
        nvgStroke(vg)
        local mx, my = cx + dx * 0.62, cy + dy * 0.62
        for _, da in ipairs({ -0.65, 0.65 }) do
            nvgBeginPath(vg)
            nvgMoveTo(vg, mx, my)
            nvgLineTo(vg, mx + math.cos(a + da) * s * 0.36, my + math.sin(a + da) * s * 0.36)
            nvgStroke(vg)
        end
    end
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, s * 0.22)
    nvgFillColor(vg, nvgRGBA(255, 252, 224, 255))
    nvgFill(vg)
end

local function IconRainCloud(vg, cx, cy, s)
    -- Q 萌蓬松小雨云 + 三颗晶莹小雨滴
    nvgBeginPath(vg)
    nvgCircle(vg, cx - s * 0.36, cy - s * 0.14, s * 0.34)
    nvgCircle(vg, cx + s * 0.04, cy - s * 0.32, s * 0.42)
    nvgCircle(vg, cx + s * 0.44, cy - s * 0.12, s * 0.30)
    nvgRoundedRect(vg, cx - s * 0.68, cy - s * 0.16, s * 1.40, s * 0.36, s * 0.18)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 250))
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG)
    nvgStrokeWidth(vg, 1.8)
    nvgStroke(vg)
    nvgStrokeColor(vg, nvgRGBA(230, 248, 255, 255))
    nvgStrokeWidth(vg, 2.8)
    nvgLineCap(vg, NVG_ROUND)
    for _, ox in ipairs({ -0.38, 0.0, 0.38 }) do
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx + s * ox + 2, cy + s * 0.34)
        nvgLineTo(vg, cx + s * ox - 2, cy + s * 0.72)
        nvgStroke(vg)
    end
end

local function IconClearMoon(vg, cx, cy, s)
    -- 温暖奶油小弯月 + 右上角两颗闪亮小星
    nvgBeginPath(vg)
    nvgCircle(vg, cx - s * 0.10, cy + s * 0.04, s * 0.62)
    nvgFillColor(vg, nvgRGBA(255, 246, 178, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG)
    nvgStrokeWidth(vg, 2.0)
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx + s * 0.24, cy - s * 0.16, s * 0.48)
    nvgFillColor(vg, nvgRGBA(136, 114, 214, 255))
    nvgFill(vg)
    -- 星星小点
    nvgBeginPath(vg)
    nvgCircle(vg, cx + s * 0.48, cy - s * 0.46, s * 0.15)
    nvgCircle(vg, cx + s * 0.68, cy - s * 0.06, s * 0.10)
    nvgFillColor(vg, nvgRGBA(255, 252, 224, 255))
    nvgFill(vg)
end

local function IconResetCam(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy, s * 0.72, -math.pi * 0.75, math.pi * 0.85, NVG_CW)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 255))
    nvgStrokeWidth(vg, 3.4)
    nvgLineCap(vg, NVG_ROUND)
    nvgStroke(vg)
    local ax, ay = cx - s * 0.56, cy - s * 0.52
    nvgBeginPath(vg)
    nvgMoveTo(vg, ax - 5, ay + 1)
    nvgLineTo(vg, ax + 6, ay - 6)
    nvgLineTo(vg, ax + 5, ay + 7)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, 3.2)
    nvgFillColor(vg, nvgRGBA(255, 246, 200, 255))
    nvgFill(vg)
end

local function IconMarketBasket(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgCircle(vg, cx - s * 0.28, cy - s * 0.16, s * 0.28)
    nvgFillColor(vg, nvgRGBA(255, 108, 92, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.0); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx + s * 0.24, cy - s * 0.18, s * 0.26)
    nvgFillColor(vg, nvgRGBA(126, 224, 112, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.0); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.80, cy - s * 0.04)
    nvgLineTo(vg, cx + s * 0.80, cy - s * 0.04)
    nvgLineTo(vg, cx + s * 0.58, cy + s * 0.72)
    nvgLineTo(vg, cx - s * 0.58, cy + s * 0.72)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 236, 198, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.4); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy - s * 0.06, s * 0.48, math.pi, 0, NVG_CW)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 3.0); nvgStroke(vg)
end

local function IconRenovationHouse(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.56, cy - s * 0.08, s * 1.12, s * 0.80, 4)
    nvgFillColor(vg, CREAM_NVG)
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.4); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy - s * 0.76)
    nvgLineTo(vg, cx + s * 0.78, cy - s * 0.04)
    nvgLineTo(vg, cx - s * 0.78, cy - s * 0.04)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 108, 146, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.4); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.18, cy + s * 0.22, s * 0.36, s * 0.48, 5)
    nvgFillColor(vg, nvgRGBA(255, 206, 86, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.0); nvgStroke(vg)
end

local function IconLedgerBook(vg, cx, cy, s)
    -- 封面书脊 + 奶油手账内页
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.62, cy - s * 0.72, s * 1.24, s * 1.44, 5)
    nvgFillColor(vg, CREAM_NVG)
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.4); nvgStroke(vg)
    -- 左侧复古红书脊
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.62, cy - s * 0.72, s * 0.30, s * 1.44, 4)
    nvgFillColor(vg, nvgRGBA(236, 92, 86, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.0); nvgStroke(vg)
    -- 三条金色记账横线
    for i = -1, 1 do
        local ly = cy + i * s * 0.30
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.16, ly)
        nvgLineTo(vg, cx + s * 0.44, ly)
        nvgStrokeColor(vg, nvgRGBA(168, 98, 42, 235))
        nvgStrokeWidth(vg, 2.1)
        nvgStroke(vg)
    end
end

local function IconFlamePlay(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy - s)
    nvgBezierTo(vg, cx + s * 0.75, cy - s * 0.35, cx + s * 0.85, cy + s * 0.55, cx, cy + s * 0.82)
    nvgBezierTo(vg, cx - s * 0.85, cy + s * 0.55, cx - s * 0.75, cy - s * 0.35, cx, cy - s)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 224, 96, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.2); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy + s * 0.22, s * 0.32)
    nvgFillColor(vg, nvgRGBA(255, 252, 228, 255))
    nvgFill(vg)
end

-- ===== 自定义 Q 版组件 1：左上角破框焦糖木店招 + 4 枚 Q 萌资源小胶囊 =====
local QHeaderWidget = UI.Widget:Extend("QHeaderWidget")

function QHeaderWidget:Init(props)
    UI.Widget.Init(self, props)
    self.dayText = "第 1 天"
    self.coinsText = "999999"
    self.stockText = "库存148"
    self.stockAlert = false
    self.floorNumText = "2"
    self.floorsText = "2层+11%"
end

---@param vg NVGContextWrapper
function QHeaderWidget:Render(vg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local x, y = l.x, l.y

    -- 1. 双层焦糖木外框底板 + 奶霜手账内卡
    DrawJellyBox(vg, x + 28, y + 6, 276, 66, 20, WOOD_TOP, WOOD_BOT, WOOD_LIP, 5.0, 0.0)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 36, y + 12, 260, 54, 15)
    nvgFillColor(vg, CREAM_NVG)
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(198, 134, 68, 165))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    -- 破框大圆形品牌 Logo（与 3D 门头 Logo 100% 同步整栋主题！）
    local lcx, lcy, lr = x + 36, y + 40, 36
    nvgBeginPath(vg)
    nvgCircle(vg, lcx + 2, lcy + 4, lr + 3)
    nvgFillColor(vg, SHADOW_NVG)
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, lcx, lcy, lr + 3)
    nvgFillColor(vg, CREAM_NVG)
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 3.0); nvgStroke(vg)
    ShopSignage.DrawBrandLogo(vg, lcx, lcy, lr - 1, false, "sans", RenovationState.GetWholeStyle())

    DrawQText(vg, x + 82, y + 31, "雨夜烧烤酒吧", 26, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE,
        214, 54, 58, 2.2, 255, 252, 244)
    DrawQText(vg, x + 84, y + 54, "炭火烧烤 · 铁锅炒饭 · 全景小馆", 11.5, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE,
        132, 82, 48, 0)

    -- 2. 下方 4 枚独立 Q 版资源小药丸
    local py = y + 84
    ---@param px number
    ---@param pw number
    ---@param iconDraw fun(icx: number, icy: number)
    ---@param valTxt string
    ---@param vr integer
    ---@param vgC integer
    ---@param vb integer
    local function DrawStatPill(px, pw, iconDraw, valTxt, vr, vgC, vb)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, px + 1, py + 3, pw, 28, 14)
        nvgFillColor(vg, SHADOW_NVG)
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, px, py, pw, 28, 14)
        nvgFillColor(vg, CREAM_NVG)
        nvgFill(vg)
        nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.4); nvgStroke(vg)
        iconDraw(px + 14, py + 14)
        DrawQText(vg, px + 28, py + 14.5, valTxt, 13, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, vr, vgC, vb, 0)
    end

    -- 天数草莓红小药丸
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 3, py + 3, 64, 28, 14)
    nvgFillColor(vg, SHADOW_NVG); nvgFill(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 2, py, 64, 28, 14)
    nvgFillColor(vg, nvgRGBA(232, 68, 76, 255)); nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.4); nvgStroke(vg)
    DrawQText(vg, x + 34, py + 14.5, self.dayText, 12.5, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE, 255, 250, 242, 0)

    -- 金币小药丸
    DrawStatPill(x + 74, 108, function(icx, icy)
        nvgBeginPath(vg); nvgCircle(vg, icx, icy, 8.5)
        nvgFillColor(vg, GOLD_COIN); nvgFill(vg)
        nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 1.8); nvgStroke(vg)
        DrawQText(vg, icx, icy + 0.5, "¥", 10, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE, 118, 60, 12, 0)
    end, self.coinsText, 188, 108, 14)

    -- 库存小药丸（缺货/偏低时圆点变红警示）
    DrawStatPill(x + 190, 94, function(icx, icy)
        nvgBeginPath(vg); nvgCircle(vg, icx, icy, 8.0)
        nvgFillColor(vg, self.stockAlert and nvgRGBA(238, 74, 82, 255) or nvgRGBA(118, 212, 132, 255))
        nvgFill(vg)
        nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 1.8); nvgStroke(vg)
        nvgBeginPath(vg); nvgCircle(vg, icx, icy, 3.0)
        nvgFillColor(vg, CREAM_NVG); nvgFill(vg)
    end, self.stockText, self.stockAlert and 214 or 68, self.stockAlert and 48 or 122, self.stockAlert and 54 or 58)

    -- 叠楼加成小药丸
    DrawStatPill(x + 292, 106, function(icx, icy)
        nvgBeginPath(vg); nvgCircle(vg, icx, icy, 8.0)
        nvgFillColor(vg, nvgRGBA(255, 132, 174, 255)); nvgFill(vg)
        nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 1.8); nvgStroke(vg)
        DrawQText(vg, icx, icy + 0.5, self.floorNumText, 10, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE, 255, 252, 248, 0)
    end, self.floorsText, 190, 56, 108)
end

-- ===== 自定义 Q 版组件 2：圆滚滚立体果冻功能泡泡按钮（纯 Lua RGB 存储，避免 Widget 拷贝损坏 NVGcolor userdata！） =====
local QJellyBubble = UI.Widget:Extend("QJellyBubble")

function QJellyBubble:Init(props)
    UI.Widget.Init(self, props)
    self.radius = (props and props.radius) or 30
    self.label = (props and props.label) or ""
    self.badge = (props and props.badge) or nil
    self.topRGB = (props and props.topRGB) or { 164, 232, 255 }
    self.botRGB = (props and props.botRGB) or { 92, 186, 248 }
    self.lipRGB = (props and props.lipRGB) or { 48, 126, 198 }
    self.iconKind = (props and props.iconKind) or "snow"
    self.pressed = false
    self.hovered = false
    self.onTap = (props and props.onTap) or nil
end

function QJellyBubble:OnPointerEnter()
    self.hovered = true
end

function QJellyBubble:OnPointerLeave()
    self.hovered = false
    self.pressed = false
end

function QJellyBubble:OnPointerCancel()
    self.hovered = false
    self.pressed = false
end

function QJellyBubble:OnPointerDown()
    self.pressed = true
end

function QJellyBubble:OnPointerUp()
    if self.pressed then
        self.pressed = false
        if self.onTap ~= nil then
            self.onTap()
        end
    end
end

---@param vg NVGContextWrapper
function QJellyBubble:Render(vg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local R = self.radius
    local pressOff = self.pressed and 3.0 or (self.hovered and -1.0 or 0.0)
    local cx = l.x + l.w * 0.5
    local cy = l.y + R + 6 + pressOff
    local lipRem = math.max(1.5, 4.5 - (self.pressed and 3.0 or 0.0))

    local tc = self.topRGB
    local bc = self.botRGB
    local lc = self.lipRGB
    local topCol = nvgRGBA(tc[1], tc[2], tc[3], 255)
    local botCol = nvgRGBA(bc[1], bc[2], bc[3], 255)
    local lipCol = nvgRGBA(lc[1], lc[2], lc[3], 255)

    -- 柔和落影
    nvgBeginPath(vg)
    nvgCircle(vg, cx + 1, l.y + R + 12.5, R + 1.5)
    nvgFillColor(vg, SHADOW_NVG)
    nvgFill(vg)
    -- 底部立体果冻压边
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy + lipRem, R)
    nvgFillColor(vg, lipCol)
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.8); nvgStroke(vg)
    -- 主果冻圆面
    local g = nvgLinearGradient(vg, cx, cy - R, cx, cy + R, topCol, botCol)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, R)
    nvgFillPaint(vg, g)
    nvgFill(vg)
    -- 顶部水润奶油高光弧
    nvgBeginPath(vg)
    nvgEllipse(vg, cx - R * 0.16, cy - R * 0.50, R * 0.48, R * 0.22)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, self.hovered and 150 or 118))
    nvgFill(vg)
    -- 内亮边 + 外焦糖描边
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, R - 2.2)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 95))
    nvgStrokeWidth(vg, 1.4)
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, R)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.8); nvgStroke(vg)

    -- 居中绘制对应 Q 版矢量小图标
    local isize = R * 0.54
    if self.iconKind == "snow" then
        IconSnowflake(vg, cx, cy - 1, isize)
    elseif self.iconKind == "rain" then
        IconRainCloud(vg, cx, cy - 1, isize)
    elseif self.iconKind == "clear" then
        IconClearMoon(vg, cx, cy - 1, isize)
    elseif self.iconKind == "reset" then
        IconResetCam(vg, cx, cy - 1, isize)
    elseif self.iconKind == "market" then
        IconMarketBasket(vg, cx, cy - 1, isize)
    elseif self.iconKind == "reno" then
        IconRenovationHouse(vg, cx, cy - 1, isize)
    elseif self.iconKind == "ledger" then
        IconLedgerBook(vg, cx, cy - 1, isize)
    elseif self.iconKind == "staff" then
        -- 萌系 Q 版小厨师帽/服务生头像图标
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy - isize * 0.24, isize * 0.28)
        nvgFillColor(vg, CREAM_NVG)
        nvgFill(vg)
        nvgStrokeColor(vg, CHOC_NVG)
        nvgStrokeWidth(vg, 1.8)
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - isize * 0.36, cy + isize * 0.08, isize * 0.72, isize * 0.38, isize * 0.18)
        nvgFillColor(vg, CREAM_NVG)
        nvgFill(vg)
        nvgStrokeColor(vg, CHOC_NVG)
        nvgStrokeWidth(vg, 1.8)
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - isize * 0.30, cy - isize * 0.56, isize * 0.60, isize * 0.16, 3)
        nvgFillColor(vg, nvgRGBA(255, 214, 88, 255))
        nvgFill(vg)
        nvgStrokeColor(vg, CHOC_NVG)
        nvgStrokeWidth(vg, 1.5)
        nvgStroke(vg)
    end

    -- 泡泡下沿叠压的奶油标签小药丸
    local pw, ph = math.max(R * 2.15, 68), 21
    local px, py = cx - pw * 0.5, cy + R - 10
    nvgBeginPath(vg)
    nvgRoundedRect(vg, px, py, pw, ph, 10)
    nvgFillColor(vg, CREAM_NVG)
    nvgFill(vg)
    nvgStrokeColor(vg, CHOC_NVG); nvgStrokeWidth(vg, 2.2); nvgStroke(vg)
    DrawQText(vg, cx, py + ph * 0.5 + 0.5, self.label, 12.2, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE, 84, 44, 22, 0)

    -- 可选右上角萌系红/金提示小气泡
    if self.badge ~= nil and self.badge ~= "" then
        local bx, by = cx + R * 0.68, cy - R * 0.64
        local bw = math.max(30, #self.badge * 5.2 + 12)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, bx - bw * 0.5, by - 9.5, bw, 19, 9.5)
        nvgFillColor(vg, nvgRGBA(244, 72, 86, 255))
        nvgFill(vg)
        nvgStrokeColor(vg, CREAM_NVG); nvgStrokeWidth(vg, 2.0); nvgStroke(vg)
        DrawQText(vg, bx, by + 0.5, self.badge, 10, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE, 255, 252, 245, 0)
    end
end

-- ===== 自定义 Q 版组件 3：右下角元气草莓红大果冻主按钮「开始营业 / 继续营业」 =====
local QJellyStartCTA = UI.Widget:Extend("QJellyStartCTA")

function QJellyStartCTA:Init(props)
    UI.Widget.Init(self, props)
    self.text = (props and props.text) or "开始营业"
    self.pressed = false
    self.hovered = false
    self.onTap = (props and props.onTap) or nil
end

function QJellyStartCTA:OnPointerEnter()
    self.hovered = true
end

function QJellyStartCTA:OnPointerLeave()
    self.hovered = false
    self.pressed = false
end

function QJellyStartCTA:OnPointerCancel()
    self.hovered = false
    self.pressed = false
end

function QJellyStartCTA:OnPointerDown()
    self.pressed = true
end

function QJellyStartCTA:OnPointerUp()
    if self.pressed then
        self.pressed = false
        if self.onTap ~= nil then
            self.onTap()
        end
    end
end

---@param vg NVGContextWrapper
function QJellyStartCTA:Render(vg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local pressY = self.pressed and 3.5 or (self.hovered and -1.0 or 0.0)
    local topC = self.hovered and nvgRGBA(255, 134, 118, 255) or nvgRGBA(255, 118, 104, 255)
    local botC = self.hovered and nvgRGBA(236, 66, 76, 255) or nvgRGBA(228, 56, 68, 255)
    local lipC = nvgRGBA(164, 28, 42, 255)
    local bh = l.h - 9
    DrawJellyBox(vg, l.x + 2, l.y + 2, l.w - 4, bh, 24, topC, botC, lipC, 6.5, pressY)
    local cy = l.y + 2 + pressY + bh * 0.5
    IconFlamePlay(vg, l.x + 40, cy, 13)
    DrawQText(vg, l.x + l.w * 0.5 + 14, cy + 1, self.text, 24,
        NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE, 255, 252, 244, 2.6, 116, 20, 28)
end

-- ===== 3D 全景镜头基准：随叠建楼层数自动调节构图中心、半径与俯瞰高度 =====
local buildingFloors_ = 2
local LOOK_TARGET = Vector3(0.15, 4.25, 1.8)
local ORBIT_RADIUS = 19.6
local BASE_HEIGHT = 7.45
local FLY_DURATION = 0.68

local built_ = false
local homeActive_ = true
local hasEnteredOnce_ = false
local modalBlocked_ = false

-- 相机巡航与拖拽状态
local orbitClock_ = 0.0
local userYaw_ = -0.24
local userHeight_ = 0.0
local dragging_ = false
local lastDragX_ = 0.0
local lastDragY_ = 0.0

-- 飞镜入店过渡状态
local flying_ = false
local flyT_ = 0.0
local flyFromPos_ = Vector3(0, 8, 20)
local flyFromLook_ = Vector3(0, 4, 2)

---@type Node|nil
local cameraNode_
---@type (fun())|nil
local onOpenMarket_
---@type (fun())|nil
local onOpenRenovation_
---@type (fun())|nil
local onOpenLedger_
---@type (fun())|nil
local onOpenStaff_
---@type (fun(active: boolean))|nil
local onHomeActiveChange_

-- UI 控件引用
---@type Panel|nil
local homeRoot_
---@type Panel|nil
local hudBar_
---@type any
local headerWidget_
---@type any
local weatherBubble_
---@type any
local marketBubble_
---@type any
local ledgerBubble_
---@type any
local startCTA_
---@type Button|nil
local hudMarketBtn_
---@type Button|nil
local hudWeatherBtn_
---@type Label|nil
local hudCoinsLabel_
---@type Label|nil
local hudFloorLabel_
local lastFloorBadge_ = ""

---@param v number
---@param lo number
---@param hi number
---@return number
local function Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

---@param t number
---@return number
local function EaseInOutCubic(t)
    if t < 0.5 then
        return 4.0 * t * t * t
    end
    local f = -2.0 * t + 2.0
    return 1.0 - (f * f * f) * 0.5
end

---@param a Vector3
---@param b Vector3
---@param t number
---@return Vector3
local function LerpVec(a, b, t)
    return Vector3(
        a.x + (b.x - a.x) * t,
        a.y + (b.y - a.y) * t,
        a.z + (b.z - a.z) * t
    )
end

--- 根据建筑总楼层数自动更新全景构图基准（1F~4F 全栋尽收眼底）
---@param floors integer
function MainHomeUI.SetBuildingFloors(floors)
    buildingFloors_ = math.max(1, math.min(4, math.floor(floors or 2)))
    if buildingFloors_ == 1 then
        LOOK_TARGET = Vector3(0.3, 2.35, 2.2)
        ORBIT_RADIUS = 17.5
        BASE_HEIGHT = 5.95
    elseif buildingFloors_ == 2 then
        LOOK_TARGET = Vector3(-0.35, 5.20, 1.2)
        ORBIT_RADIUS = 24.5
        BASE_HEIGHT = 8.90
    elseif buildingFloors_ == 3 then
        LOOK_TARGET = Vector3(-0.35, 7.15, 0.8)
        ORBIT_RADIUS = 29.8
        BASE_HEIGHT = 11.40
    elseif buildingFloors_ == 4 then
        LOOK_TARGET = Vector3(-0.35, 8.65, 0.5)
        ORBIT_RADIUS = 37.5
        BASE_HEIGHT = 13.80
    end
end

---@return Vector3
local function ComputePanoramaPos()
    local autoSway = math.sin(orbitClock_ * 0.14) * 0.28
    local angle = userYaw_ + autoSway
    local h = Clamp(BASE_HEIGHT + userHeight_, 3.0, BASE_HEIGHT + 7.5)
    local x = LOOK_TARGET.x + math.sin(angle) * ORBIT_RADIUS
    local z = LOOK_TARGET.z + math.cos(angle) * ORBIT_RADIUS
    return Vector3(x, h, z)
end

local function RefreshStatus()
    if not built_ then
        return
    end
    local day = ShopEconomy.GetDay()
    local coins = ShopEconomy.GetCoins()
    local totalStock = ShopEconomy.GetTotalStock()
    local outCount, lowCount = ShopEconomy.GetAlertCounts()
    local floors = RenovationState.GetBuiltFloors()
    local bonusPct = math.floor(RenovationState.GetBonusRate() * 100 + 0.5)

    -- 1. 刷新左上角 Q 版木牌与资源药丸（同步显示晚次与装修带来的每晚固定客流）
    local nightQuota = RenovationState.GetNightCustomerQuota()
    local ledgerCount = #ShopEconomy.GetNightRecords()
    if headerWidget_ ~= nil then
        headerWidget_.dayText = string.format("第 %d 晚", day)
        headerWidget_.coinsText = string.format("%d", coins)
        headerWidget_.stockText = string.format("每晚%d客", nightQuota)
        headerWidget_.stockAlert = (outCount > 0)
        headerWidget_.floorNumText = tostring(floors)
        headerWidget_.floorsText = string.format("%d层+%d%%", floors, bonusPct)
    end

    -- 2. 刷新食材采购果冻泡泡角标 & 店长账本记录角标
    if marketBubble_ ~= nil then
        if outCount > 0 then
            marketBubble_.badge = string.format("%d缺", outCount)
        elseif lowCount > 0 then
            marketBubble_.badge = "偏低"
        else
            marketBubble_.badge = nil
        end
    end
    if ledgerBubble_ ~= nil then
        if ledgerCount > 0 then
            ledgerBubble_.badge = string.format("%d晚", ledgerCount)
        else
            ledgerBubble_.badge = nil
        end
    end

    -- 3. 刷新开始/继续营业主果冻大按钮
    if startCTA_ ~= nil then
        startCTA_.text = hasEnteredOnce_ and "继续营业" or "开始营业"
    end

    -- 4. 刷新三态动态天气泡泡（飘雪 / 雨夜 / 晴夜）与营业态快捷天气按钮
    local wMode = RainWeather.GetMode()
    if weatherBubble_ ~= nil then
        if wMode == "snow" then
            weatherBubble_.label = "飘雪中"
            weatherBubble_.iconKind = "snow"
            weatherBubble_.topRGB = { 164, 232, 255 }
            weatherBubble_.botRGB = { 92, 186, 248 }
            weatherBubble_.lipRGB = { 48, 126, 198 }
        elseif wMode == "rain" then
            weatherBubble_.label = "雨夜中"
            weatherBubble_.iconKind = "rain"
            weatherBubble_.topRGB = { 146, 206, 255 }
            weatherBubble_.botRGB = { 78, 152, 232 }
            weatherBubble_.lipRGB = { 42, 98, 176 }
        else
            weatherBubble_.label = "晴夜"
            weatherBubble_.iconKind = "clear"
            weatherBubble_.topRGB = { 168, 148, 242 }
            weatherBubble_.botRGB = { 116, 94, 204 }
            weatherBubble_.lipRGB = { 72, 54, 146 }
        end
    end
    if hudWeatherBtn_ ~= nil then
        if wMode == "snow" then
            hudWeatherBtn_:SetText("飘雪中")
            hudWeatherBtn_:SetStyle({ backgroundColor = SNOW_ARR })
        elseif wMode == "rain" then
            hudWeatherBtn_:SetText("雨夜中")
            hudWeatherBtn_:SetStyle({ backgroundColor = RAIN_ARR })
        else
            hudWeatherBtn_:SetText("晴夜")
            hudWeatherBtn_:SetStyle({ backgroundColor = SUNNY_ARR })
        end
    end
    if hudCoinsLabel_ ~= nil then
        hudCoinsLabel_:SetText(string.format("¥%d", coins))
    end
    if hudMarketBtn_ ~= nil then
        if outCount > 0 then
            hudMarketBtn_:SetText(string.format("采购(%d缺)", outCount))
            hudMarketBtn_:SetStyle({ backgroundColor = CORAL_ARR, textColor = WHITE_ARR })
        elseif lowCount > 0 then
            hudMarketBtn_:SetText(string.format("采购(%d低)", lowCount))
            hudMarketBtn_:SetStyle({ backgroundColor = SUNNY_ARR, textColor = CHOC_ARR })
        else
            hudMarketBtn_:SetText("食材采购")
            hudMarketBtn_:SetStyle({ backgroundColor = SUNNY_ARR, textColor = CHOC_ARR })
        end
    end
end

local function SyncVisibility()
    if homeRoot_ ~= nil then
        homeRoot_:SetVisible(homeActive_ and not modalBlocked_)
    end
    if hudBar_ ~= nil then
        hudBar_:SetVisible((not homeActive_) and (not flying_) and (not modalBlocked_))
    end
end

--- 开始/恢复营业：触发平滑飞镜切入第一人称
function MainHomeUI.EnterGameplay()
    if not homeActive_ or flying_ then
        return
    end
    hasEnteredOnce_ = true
    homeActive_ = false
    dragging_ = false
    flying_ = true
    flyT_ = 0.0
    if cameraNode_ ~= nil then
        flyFromPos_ = cameraNode_.position
    else
        flyFromPos_ = ComputePanoramaPos()
    end
    flyFromLook_ = LOOK_TARGET
    SyncVisibility()
    RefreshStatus()
    print("[MainHomeUI] 开始飞镜切入店内营业视角")
end

--- 立即退出首页进入第一人称（供装修弹窗「前往参观」某楼层直达使用）
function MainHomeUI.ExitHomeInstant()
    hasEnteredOnce_ = true
    homeActive_ = false
    flying_ = false
    dragging_ = false
    SyncVisibility()
    RefreshStatus()
    if onHomeActiveChange_ ~= nil then
        onHomeActiveChange_(false)
    end
end

--- 返回 3D 全景首页
function MainHomeUI.ShowHome()
    flying_ = false
    homeActive_ = true
    dragging_ = false
    SyncVisibility()
    RefreshStatus()
    if onHomeActiveChange_ ~= nil then
        onHomeActiveChange_(true)
    end
    print("[MainHomeUI] 返回 3D 店铺全景首页")
end

---@param open boolean
function MainHomeUI.SetMarketOpen(open)
    modalBlocked_ = open and true or false
    if modalBlocked_ then
        dragging_ = false
    end
    SyncVisibility()
    RefreshStatus()
end

--- 供外部（如快捷键 R 切换天气）实时刷新天气与状态按钮文字
function MainHomeUI.RefreshStatus()
    RefreshStatus()
end

---@param open boolean
function MainHomeUI.SetModalOpen(open)
    MainHomeUI.SetMarketOpen(open)
end

---@return boolean
function MainHomeUI.IsHomeActive()
    return homeActive_ or flying_
end

---@param parentRoot Panel
---@param opts { cameraNode: Node, onOpenMarket?: fun(), onOpenRenovation?: fun(), onOpenLedger?: fun(), onOpenStaff?: fun(), onHomeActiveChange?: fun(active: boolean) }
function MainHomeUI.Build(parentRoot, opts)
    if built_ then
        return
    end
    built_ = true
    cameraNode_ = opts.cameraNode
    onOpenMarket_ = opts.onOpenMarket
    onOpenRenovation_ = opts.onOpenRenovation
    onOpenLedger_ = opts.onOpenLedger
    onOpenStaff_ = opts.onOpenStaff
    onHomeActiveChange_ = opts.onHomeActiveChange
    MainHomeUI.SetBuildingFloors(RenovationState.GetBuiltFloors())

    -- 底层全屏拖拽感应层：空白区域按住即可左右环绕、上下俯仰欣赏 3D 全景
    local dragLayer = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        backgroundColor = { 0, 0, 0, 0 },
        onPointerDown = function(ev)
            dragging_ = true
            lastDragX_ = ev.x or 0
            lastDragY_ = ev.y or 0
        end,
        onPointerMove = function(ev)
            if not dragging_ then
                return
            end
            local ex = ev.x or lastDragX_
            local ey = ev.y or lastDragY_
            local dx = ex - lastDragX_
            local dy = ey - lastDragY_
            lastDragX_ = ex
            lastDragY_ = ey
            userYaw_ = Clamp(userYaw_ - dx * 0.0055, -2.15, 2.15)
            userHeight_ = Clamp(userHeight_ + dy * 0.014, -2.6, 4.6)
        end,
        onPointerUp = function()
            dragging_ = false
        end,
    }

    -- ===== 1. 左上角 Q 版破框焦糖木店招 + 4 枚 Q 萌资源小胶囊 =====
    headerWidget_ = QHeaderWidget:new({
        position = "absolute", top = 18, left = 22,
        width = 410, height = 122,
        pointerEvents = "none",
    })

    -- ===== 2. 右侧列：4 颗圆滚滚 Q 弹立体果冻功能泡泡（top=64 自动避让手机系统胶囊！） =====
    weatherBubble_ = QJellyBubble:new({
        width = 80, height = 82, radius = 29,
        label = "雨夜中", iconKind = "rain",
        topRGB = { 146, 206, 255 },
        botRGB = { 78, 152, 232 },
        lipRGB = { 42, 98, 176 },
        onTap = function()
            RainWeather.CycleMode()
            RefreshStatus()
        end,
    })
    local resetBubble = QJellyBubble:new({
        width = 80, height = 82, radius = 29,
        label = "复位视角", iconKind = "reset",
        topRGB = { 255, 224, 166 },
        botRGB = { 236, 174, 96 },
        lipRGB = { 172, 108, 42 },
        onTap = function()
            userYaw_ = -0.24
            userHeight_ = 0.0
            orbitClock_ = 0.0
        end,
    })
    marketBubble_ = QJellyBubble:new({
        width = 80, height = 86, radius = 31,
        label = "食材采购", iconKind = "market",
        topRGB = { 255, 230, 118 },
        botRGB = { 246, 178, 48 },
        lipRGB = { 186, 116, 18 },
        onTap = function()
            if onOpenMarket_ ~= nil then
                onOpenMarket_()
            end
        end,
    })
    local renoBubble = QJellyBubble:new({
        width = 80, height = 86, radius = 31,
        label = "装修叠楼", iconKind = "reno", badge = "3套",
        topRGB = { 255, 172, 214 },
        botRGB = { 238, 102, 164 },
        lipRGB = { 172, 52, 110 },
        onTap = function()
            if onOpenRenovation_ ~= nil then
                onOpenRenovation_()
            end
        end,
    })

    local rightBubbleDock = UI.Panel {
        position = "absolute", top = 64, right = 18,
        flexDirection = "column", alignItems = "center", gap = 6,
        pointerEvents = "box-none",
        children = { weatherBubble_, resetBubble, marketBubble_, renoBubble },
    }

    -- ===== 3. 右下角高仪式感 Q 弹草莓红大果冻主按钮「开始营业」 + 左侧薄荷青「店长账本」 + 薰衣草紫「员工」 =====
    local staffBubble = QJellyBubble:new({
        position = "absolute", bottom = 14, right = 334,
        width = 82, height = 84, radius = 30,
        label = "招聘员工", iconKind = "staff",
        topRGB = { 196, 168, 255 },
        botRGB = { 134, 96, 224 },
        lipRGB = { 84, 52, 166 },
        onTap = function()
            if onOpenStaff_ ~= nil then
                onOpenStaff_()
            end
        end,
    })
    ledgerBubble_ = QJellyBubble:new({
        position = "absolute", bottom = 14, right = 244,
        width = 82, height = 84, radius = 30,
        label = "店长账本", iconKind = "ledger",
        topRGB = { 136, 238, 198 },
        botRGB = { 56, 186, 134 },
        lipRGB = { 28, 126, 86 },
        onTap = function()
            if onOpenLedger_ ~= nil then
                onOpenLedger_()
            end
        end,
    })

    startCTA_ = QJellyStartCTA:new({
        position = "absolute", bottom = 20, right = 20,
        width = 212, height = 67,
        text = "开始营业",
        onTap = function()
            MainHomeUI.EnterGameplay()
        end,
    })

    -- 左下角极轻巧半透操作微提示（绝不遮挡门前雪景、雪人与烟花）
    local bottomHint = UI.Panel {
        position = "absolute", bottom = 18, left = 22,
        paddingHorizontal = 12, paddingVertical = 4, borderRadius = 12,
        backgroundColor = { 38, 22, 16, 148 },
        borderWidth = 1.4, borderColor = { 255, 238, 206, 115 },
        pointerEvents = "none",
        children = {
            UI.Label {
                text = "拖动空白处环顾全景 · 右下翻看店长账本",
                fontSize = 11, fontColor = { 255, 246, 226, 238 },
                pointerEvents = "none",
            },
        },
    }

    homeRoot_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        pointerEvents = "box-none",
        children = { dragLayer, headerWidget_, rightBubbleDock, staffBubble, ledgerBubble_, startCTA_, bottomHint },
    }
    parentRoot:AddChild(homeRoot_)

    -- ===== 4. 进入店内后的底部居中 Q 版奶霜焦糖快捷条（精巧紧凑版，最大化释放 3D 视野！） =====
    hudFloorLabel_ = UI.Label {
        text = "1F 主厅", fontSize = 10.5, fontWeight = "bold", fontColor = WHITE_ARR,
        pointerEvents = "none",
    }
    hudCoinsLabel_ = UI.Label {
        text = "¥999999", fontSize = 11.2, fontWeight = "bold", fontColor = GOLD_TEXT,
        pointerEvents = "none",
    }
    hudMarketBtn_ = UI.Button {
        text = "食材采购", height = 24, paddingHorizontal = 8,
        fontSize = 10.5, borderRadius = 9,
        backgroundColor = SUNNY_ARR, hoverBackgroundColor = SUNNY_DK,
        pressedBackgroundColor = SUNNY_DK, textColor = CHOC_ARR,
        borderWidth = 1.8, borderColor = CHOC_ARR,
        onClick = function()
            if onOpenMarket_ ~= nil then
                onOpenMarket_()
            end
        end,
    }
    local hudStaffBtn = UI.Button {
        text = "员工", height = 24, paddingHorizontal = 8,
        fontSize = 10.5, borderRadius = 9,
        backgroundColor = { 188, 236, 206, 255 }, hoverBackgroundColor = { 134, 214, 168, 255 },
        pressedBackgroundColor = { 134, 214, 168, 255 }, textColor = CHOC_ARR,
        borderWidth = 1.8, borderColor = CHOC_ARR,
        onClick = function()
            if onOpenStaff_ ~= nil then
                onOpenStaff_()
            end
        end,
    }
    local hudRenoBtn = UI.Button {
        text = "装修叠楼", height = 24, paddingHorizontal = 8,
        fontSize = 10.5, borderRadius = 9,
        backgroundColor = PINK_ARR, hoverBackgroundColor = PINK_DK,
        pressedBackgroundColor = PINK_DK, textColor = CHOC_ARR,
        borderWidth = 1.8, borderColor = CHOC_ARR,
        onClick = function()
            if onOpenRenovation_ ~= nil then
                onOpenRenovation_()
            end
        end,
    }
    hudWeatherBtn_ = UI.Button {
        text = "雨夜中", height = 24, paddingHorizontal = 8,
        fontSize = 10.5, borderRadius = 9,
        backgroundColor = RAIN_ARR, hoverBackgroundColor = RAIN_DK,
        pressedBackgroundColor = SNOW_DK, textColor = CHOC_ARR,
        borderWidth = 1.8, borderColor = CHOC_ARR,
        onClick = function()
            RainWeather.CycleMode()
            RefreshStatus()
        end,
    }
    local hudHomeBtn = UI.Button {
        text = "全景首页", height = 24, paddingHorizontal = 8,
        fontSize = 10.5, borderRadius = 9,
        backgroundColor = CREAM2_ARR, hoverBackgroundColor = SUNNY_ARR,
        pressedBackgroundColor = SUNNY_DK, textColor = CHOC_ARR,
        borderWidth = 1.8, borderColor = CHOC_ARR,
        onClick = function()
            MainHomeUI.ShowHome()
        end,
    }

    hudBar_ = UI.Panel {
        position = "absolute", bottom = 10, left = 0, right = 0,
        alignItems = "center", pointerEvents = "box-none", visible = false,
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 5,
                paddingHorizontal = 8, paddingVertical = 3.5,
                backgroundColor = CREAM_ARR, borderRadius = 14,
                borderWidth = 2.2, borderColor = CHOC_ARR,
                boxShadow = AnimeUI.stickerShadow(2.5, 3.5, 115),
                children = {
                    UI.Panel {
                        paddingHorizontal = 7, paddingVertical = 2, borderRadius = 8,
                        backgroundColor = CORAL_DK,
                        borderWidth = 1.4, borderColor = CHOC_ARR,
                        pointerEvents = "none",
                        children = { hudFloorLabel_ },
                    },
                    hudCoinsLabel_,
                    UI.Panel { width = 1.5, height = 12, backgroundColor = { 74, 40, 22, 55 } },
                    hudMarketBtn_,
                    hudStaffBtn,
                    hudRenoBtn,
                    hudWeatherBtn_,
                    hudHomeBtn,
                },
            },
        },
    }
    parentRoot:AddChild(hudBar_)

    -- 初始把相机立即摆在全景位，防止首帧闪过室内画面
    if cameraNode_ ~= nil then
        cameraNode_.position = ComputePanoramaPos()
        cameraNode_:LookAt(LOOK_TARGET)
    end

    ShopEconomy.OnChange(RefreshStatus)
    RenovationState.OnChange(function()
        MainHomeUI.SetBuildingFloors(RenovationState.GetBuiltFloors())
        RefreshStatus()
    end)
    RefreshStatus()
    SyncVisibility()
    print("[MainHomeUI] Q 版萌系立体果冻风 3D 全景首页与营业快捷条已挂载")
end

--- 每帧驱动全景相机巡航或飞镜入店过渡，并刷新游戏内当前楼层徽章
---@param dt number
function MainHomeUI.Update(dt)
    if cameraNode_ == nil then
        return
    end
    if not homeActive_ and not flying_ and hudFloorLabel_ ~= nil then
        local px, pz = Player.GetPosition()
        local py = Player.GetFeetY()
        local badge = BuildingManager.GetLocationBadge(px, pz, py)
        if badge ~= lastFloorBadge_ then
            lastFloorBadge_ = badge
            hudFloorLabel_:SetText(badge)
        end
    end
    if homeActive_ then
        if not dragging_ then
            orbitClock_ = orbitClock_ + dt
        end
        cameraNode_.position = ComputePanoramaPos()
        cameraNode_:LookAt(LOOK_TARGET)
    elseif flying_ then
        flyT_ = flyT_ + dt
        local u = Clamp(flyT_ / FLY_DURATION, 0.0, 1.0)
        local e = EaseInOutCubic(u)
        local yaw = Player.GetYaw()
        local pitch = Player.GetPitch()
        local targetEye = Player.GetEyePosition()
        local cp = math.cos(pitch)
        local fwd = Vector3(-math.sin(yaw) * cp, math.sin(pitch), -math.cos(yaw) * cp)
        local targetLook = targetEye + fwd * 4.0

        cameraNode_.position = LerpVec(flyFromPos_, targetEye, e)
        cameraNode_:LookAt(LerpVec(flyFromLook_, targetLook, e))

        if u >= 1.0 then
            flying_ = false
            SyncVisibility()
            if onHomeActiveChange_ ~= nil then
                onHomeActiveChange_(false)
            end
            print("[MainHomeUI] 飞镜完成，已切换至店内第一人称营业模式")
        end
    end
end

return MainHomeUI
