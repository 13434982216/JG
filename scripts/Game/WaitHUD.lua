
-- 屏幕顶部中央的顾客等待指示：一排「圆形头像 + 外圈耐心进度环」，队列里的每个人各占一格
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

--- 单个顾客的头像 + 名字 + 状态
---@class WaitHUDCell
---@field column Panel
---@field ring PatienceRing
---@field nameLabel Label
---@field stateLabel Label

---@class WaitHUDRefs
---@field root Panel
---@field cells WaitHUDCell[]

--- 构建顶部中央的等待指示（默认隐藏，队列里有人时显示）
---@param compact boolean
---@param top number
---@param count integer|nil 队列格子数量，默认 3
---@return WaitHUDRefs
function WaitHUD.Build(compact, top, count)
    count = math.max(1, count or 3)
    local ringSize = compact and 54 or 72
    local gap = compact and 8 or 12
    ---@type WaitHUDCell[]
    local cells = {}
    ---@type Widget[]
    local columns = {}
    for i = 1, count do
        local ring = PatienceRing { size = ringSize }
        local nameLabel = UI.Label {
            text = "",
            fontSize = compact and 10 or 12,
            fontColor = { 240, 178, 62, 255 },
            backgroundColor = { 16, 19, 25, 190 },
            paddingHorizontal = compact and 4 or 6,
            paddingVertical = 1,
            borderWidth = 1,
            borderColor = { 5, 7, 10, 255 },
            maxWidth = ringSize + (compact and 10 or 16),
        }
        local stateLabel = UI.Label {
            text = "",
            fontSize = compact and 8 or 9,
            fontColor = { 198, 205, 218, 255 },
            backgroundColor = { 16, 19, 25, 200 },
            paddingHorizontal = 4,
            paddingVertical = 0,
        }
        local column = UI.Panel {
            width = ringSize + (compact and 6 or 10),
            flexDirection = "column",
            alignItems = "center",
            gap = compact and 2 or 3,
            children = { ring, nameLabel, stateLabel },
        }
        column:SetVisible(false)
        cells[i] = {
            column = column,
            ring = ring,
            nameLabel = nameLabel,
            stateLabel = stateLabel,
        }
        columns[i] = column
    end
    local row = UI.Panel {
        flexDirection = "row",
        alignItems = "flex-start",
        gap = gap,
        children = columns,
    }
    local root = UI.Panel {
        id = "waitHud",
        position = "absolute",
        left = 0,
        right = 0,
        top = top,
        alignItems = "center",
        pointerEvents = "none",
        -- 压在售卖弹窗、首页、账本等浮层之上，顾客耐心环永远不被弹窗挡住
        zIndex = 400,
        children = { row },
    }
    root:SetVisible(false)
    return {
        root = root,
        cells = cells,
    }
end

---@param info CustomerWaitInfo
---@return string
local function StateText(info)
    if info.ordering then
        return "点单中"
    end
    if info.walking then
        return "进店中"
    end
    return "排队等待"
end

--- 刷新等待指示；infos 为空表表示没有排队顾客
---@param refs WaitHUDRefs
---@param infos CustomerWaitInfo[]
function WaitHUD.Refresh(refs, infos)
    local count = #infos
    if count == 0 then
        if refs.root:IsVisible() then
            refs.root:SetVisible(false)
        end
        return
    end
    if not refs.root:IsVisible() then
        refs.root:SetVisible(true)
    end
    for i, cell in ipairs(refs.cells) do
        local info = infos[i]
        if info == nil then
            cell.column:SetVisible(false)
        else
            if not cell.column:IsVisible() then
                cell.column:SetVisible(true)
            end
            cell.ring:SetInfo(info.avatar, info.patience)
            if cell.nameLabel:GetText() ~= info.name then
                cell.nameLabel:SetText(info.name)
            end
            local stateText = StateText(info)
            if cell.stateLabel:GetText() ~= stateText then
                cell.stateLabel:SetText(stateText)
            end
        end
    end
end

return WaitHUD
