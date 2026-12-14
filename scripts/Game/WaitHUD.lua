-- 屏幕顶部中央的顾客等待指示：圆形头像 + 外圈耐心进度环
-- 进度从 12 点开始顺时针缩短；越低越红，最后阶段脉动提醒
local Widget = require("urhox-libs/UI/Core/Widget")
local ImageCache = require("urhox-libs/UI/Core/ImageCache")
local UI = require("urhox-libs/UI")

local WaitHUD = {}

local PatienceRing = Widget:Extend("PatienceRing")

---@class PatienceRingProps : WidgetProps
---@field avatar? string
---@field patience? number
---@field size? number

---@class PatienceRing : Widget
---@field avatar_ string
---@field patience_ number
---@field clock_ number
---@field SetInfo fun(self: PatienceRing, avatar: string, patience: number)

---@param props PatienceRingProps?
function PatienceRing:Init(props)
    props = props or {}
    local size = props.size or 76
    props.width = props.width or size
    props.height = props.height or size
    self.avatar_ = props.avatar or ""
    self.patience_ = props.patience or 1.0
    self.clock_ = 0.0
    Widget.Init(self, props)
end

---@param avatar string
---@param patience number
function PatienceRing:SetInfo(avatar, patience)
    self.avatar_ = avatar or ""
    self.patience_ = patience or 0.0
end

---@param dt number
function PatienceRing:Update(dt)
    self.clock_ = self.clock_ + dt
end

---@param nvg NVGContextWrapper
function PatienceRing:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local size = math.min(l.w, l.h)
    if size <= 0 then
        return
    end
    local cx = l.x + l.w * 0.5
    local cy = l.y + l.h * 0.5
    local p = math.max(0.0, math.min(1.0, self.patience_))

    local ringW = math.max(4.0, size * 0.075)
    local ringR = size * 0.5 - ringW * 0.5
    local faceR = ringR - ringW * 0.5 - 3.0
    local top = -math.pi * 0.5

    -- 底盘：深色圆，让头像和进度环有依托
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, ringR + ringW * 0.5)
    nvgFillColor(nvg, nvgRGBA(12, 15, 21, 235))
    nvgFill(nvg)

    -- 头像：圆形裁剪的顾客立绘
    nvgSave(nvg)
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, faceR)
    local handle = ImageCache.Get(self.avatar_)
    if handle and handle > 0 then
        local paint = nvgImagePattern(nvg, cx - faceR, cy - faceR, faceR * 2, faceR * 2, 0, math.floor(handle), 1)
        nvgFillPaint(nvg, paint)
    else
        nvgFillColor(nvg, nvgRGBA(29, 34, 44, 255))
    end
    nvgFill(nvg)
    nvgRestore(nvg)

    -- 头像内描边，把立绘和圆环分开
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, faceR + 1.0)
    nvgStrokeWidth(nvg, 2.0)
    nvgStrokeColor(nvg, nvgRGBA(5, 7, 10, 255))
    nvgStroke(nvg)

    -- 进度轨道
    nvgBeginPath(nvg)
    nvgArc(nvg, cx, cy, ringR, top, top + math.pi * 2.0, NVG_CW)
    nvgStrokeWidth(nvg, ringW)
    nvgStrokeColor(nvg, nvgRGBA(58, 66, 82, 255))
    nvgStroke(nvg)

    -- 剩余耐心弧：从 12 点顺时针画 p 圈，耐心耗尽时弧消失
    if p > 0.001 then
        local r, g, b = 240, 178, 62
        if p <= 0.25 then
            r, g, b = 226, 64, 58
        elseif p <= 0.5 then
            r, g, b = 238, 132, 44
        end
        local alpha = 255
        if p <= 0.25 then
            -- 最后阶段脉动，提醒玩家赶紧上菜
            local pulse = 0.55 + 0.45 * (0.5 + 0.5 * math.sin(self.clock_ * 9.0))
            alpha = math.floor(255 * pulse)
        end
        nvgBeginPath(nvg)
        nvgArc(nvg, cx, cy, ringR, top, top + math.pi * 2.0 * p, NVG_CW)
        nvgStrokeWidth(nvg, ringW)
        nvgStrokeColor(nvg, nvgRGBA(r, g, b, alpha))
        nvgStroke(nvg)
    end
end

---@class WaitHUDRefs
---@field root Panel
---@field ring PatienceRing
---@field nameLabel Label
---@field stateLabel Label

--- 构建顶部中央的等待指示（默认隐藏，有顾客时显示）
---@param compact boolean
---@param top number
---@return WaitHUDRefs
function WaitHUD.Build(compact, top)
    local ringSize = compact and 56 or 76
    local ring = PatienceRing { size = ringSize }
    local nameLabel = UI.Label {
        text = "",
        fontSize = compact and 11 or 13,
        fontColor = { 240, 178, 62, 255 },
        backgroundColor = { 16, 19, 25, 190 },
        paddingHorizontal = compact and 5 or 7,
        paddingVertical = 1,
        borderWidth = 1,
        borderColor = { 5, 7, 10, 255 },
    }
    local stateLabel = UI.Label {
        text = "",
        fontSize = compact and 9 or 10,
        fontColor = { 142, 150, 166, 255 },
    }
    local column = UI.Panel {
        alignItems = "center",
        gap = compact and 2 or 3,
        children = { ring, nameLabel, stateLabel },
    }
    local root = UI.Panel {
        id = "waitHud",
        position = "absolute",
        left = 0,
        right = 0,
        top = top,
        alignItems = "center",
        pointerEvents = "none",
        children = { column },
    }
    root:SetVisible(false)
    return {
        root = root,
        ring = ring,
        nameLabel = nameLabel,
        stateLabel = stateLabel,
    }
end

--- 刷新等待指示；info 为 nil 表示没有排队顾客
---@param refs WaitHUDRefs
---@param info CustomerWaitInfo|nil
---@param lastSlot integer|nil 上一位显示的顾客所在的队列位（用于切换时立即刷新）
---@return integer|nil currentSlot
function WaitHUD.Refresh(refs, info, lastSlot)
    if info == nil then
        if refs.root:IsVisible() then
            refs.root:SetVisible(false)
        end
        return nil
    end
    if not refs.root:IsVisible() then
        refs.root:SetVisible(true)
    end
    refs.ring:SetInfo(info.avatar, info.patience)
    if lastSlot ~= info.slot or refs.nameLabel:GetText() ~= info.name then
        refs.nameLabel:SetText(info.name)
        refs.stateLabel:SetText(info.ordering and "点单中" or "排队等待")
    end
    return info.slot
end

return WaitHUD
