-- 像素风 UI 基础：色板、字体主题、斜面/分隔线/按钮样式
local UI = require("urhox-libs/UI")

local PixelUI = {}

local C = {
    panel = { 29, 34, 44, 255 },
    panelHi = { 37, 43, 56, 255 },
    panelDark = { 20, 24, 32, 255 },
    border = { 5, 7, 10, 255 },
    bevHi = { 58, 66, 82, 255 },
    bevLo = { 10, 13, 19, 255 },
    text = { 237, 233, 222, 255 },
    dim = { 142, 150, 166, 255 },
    amber = { 240, 178, 62, 255 },
    amberHi = { 255, 213, 118, 255 },
    amberLo = { 168, 116, 24, 255 },
    btnDark = { 36, 42, 53, 255 },
    btnDarkHi = { 58, 66, 82, 255 },
    recess = { 14, 17, 24, 255 },
    ink = { 16, 19, 25, 255 },
    red = { 196, 44, 58, 255 },
    overlay = { 0, 0, 0, 150 },
}
PixelUI.COL = C

--- 像素斜面：左上亮边 + 右下暗边（硬边 inset，无模糊）
---@param hi table
---@param lo table
---@return table
function PixelUI.Bevel(hi, lo)
    return {
        { x = 2, y = 2, blur = 0, color = hi, inset = true },
        { x = -2, y = -2, blur = 0, color = lo, inset = true },
    }
end
PixelUI.BEVEL = PixelUI.Bevel(C.bevHi, C.bevLo)
PixelUI.BEVEL_AMBER = PixelUI.Bevel(C.amberHi, C.amberLo)
PixelUI.BEVEL_RECESS = PixelUI.Bevel(C.bevLo, C.bevHi)

--- 像素主题：默认字体族为 pixel，零圆角
---@return table
function PixelUI.Theme()
    return UI.Theme.ExtendTheme(UI.Theme.defaultTheme, {
        typography = { fontFamily = "pixel" },
        colors = {
            primary = C.amber,
            primaryHover = C.amberHi,
            primaryPressed = C.amberLo,
            secondary = C.btnDark,
            secondaryHover = C.btnDarkHi,
            secondaryPressed = C.panelDark,
            background = { 16, 20, 27, 255 },
            surface = C.panel,
            surfaceHover = C.panelHi,
            text = C.text,
            textSecondary = C.dim,
            textDisabled = C.dim,
            border = C.border,
            borderFocus = C.amber,
            disabled = C.panelDark,
            disabledText = C.dim,
            success = C.amber,
            warning = C.amber,
            error = C.red,
            info = C.amber,
            overlay = C.overlay,
        },
        radius = { sm = 0, md = 0, lg = 0, xl = 0, full = 0 },
        componentDefaults = { borderRadius = 0 },
        components = {
            Button = { borderWidth = 2, boxShadow = {} },
            Card = { borderWidth = 2, boxShadow = {} },
            ProgressBar = { borderWidth = 2 },
        },
    })
end

--- 注册像素字体子集（自定义字体族 pixel）
function PixelUI.Init()
    -- 手机（CSS 短边 < 540）按 CSS 像素排版并切紧凑尺寸；
    -- 桌面/平板按 1280x720 设计分辨率缩放，保证固定面板完整落在屏内
    local dpr = graphics:GetDPR()
    local cssShort = math.min(graphics.width, graphics.height) / dpr
    local compact = cssShort < 540
    PixelUI.Compact = compact
    UI.Init({
        theme = PixelUI.Theme(),
        fonts = {
            { family = "pixel", weights = {
                normal = "Fonts/PixelUI-Regular.ttf",
                bold = "Fonts/PixelUI-Regular.ttf",
            } },
            { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
            } },
        },
        scale = compact and UI.Scale.DPR or UI.Scale.DESIGN_RESOLUTION(1280, 720),
    })
end

--- 像素面板：2px 深色描边 + 内斜面，无圆角、无外投影
---@param fill table|nil
---@param extra table|nil
---@return Panel
function PixelUI.Panel(fill, extra)
    local props = {
        backgroundColor = fill or C.panel,
        borderWidth = 2,
        borderColor = C.border,
        boxShadow = PixelUI.BEVEL,
    }
    if extra ~= nil then
        for k, v in pairs(extra) do
            props[k] = v
        end
    end
    return UI.Panel(props) --[[@as Panel]]
end

--- 按钮样式：主按钮琥珀底深色字，次按钮深灰底浅色字
---@param primary boolean
---@return table
function PixelUI.ButtonStyle(primary)
    if primary then
        return {
            backgroundColor = C.amber,
            hoverBackgroundColor = C.amberHi,
            pressedBackgroundColor = C.amberLo,
            disabledBackgroundColor = C.amberLo,
            textColor = C.ink,
            disabledTextColor = C.ink,
            borderWidth = 2,
            borderColor = C.border,
            boxShadow = PixelUI.BEVEL_AMBER,
            borderRadius = 0,
        }
    end
    return {
        backgroundColor = C.btnDark,
        hoverBackgroundColor = C.btnDarkHi,
        pressedBackgroundColor = C.panelDark,
        disabledBackgroundColor = C.panelDark,
        textColor = C.text,
        disabledTextColor = C.dim,
        borderWidth = 2,
        borderColor = C.border,
        boxShadow = PixelUI.BEVEL,
        borderRadius = 0,
    }
end

--- 像素按钮
---@param props table
---@return Button
function PixelUI.Button(props)
    local primary = props.primary == true
    local style = PixelUI.ButtonStyle(primary)
    for k, v in pairs(props) do
        if k ~= "primary" then
            style[k] = v
        end
    end
    return UI.Button(style) --[[@as Button]]
end

--- 分隔线：2px 深线 + 1px 亮线
---@return Panel
function PixelUI.Divider()
    return UI.Panel {
        width = "100%",
        flexDirection = "column",
        children = {
            UI.Panel { width = "100%", height = 2, backgroundColor = C.border },
            UI.Panel { width = "100%", height = 1, backgroundColor = C.bevHi },
        },
    }
end

--- 标签
---@param text string
---@param size number
---@param color table|nil
---@param extra table|nil
---@return Label
function PixelUI.Label(text, size, color, extra)
    local props = {
        text = text,
        fontSize = size,
        fontColor = color or C.text,
    }
    if extra ~= nil then
        for k, v in pairs(extra) do
            props[k] = v
        end
    end
    return UI.Label(props) --[[@as Label]]
end

return PixelUI
