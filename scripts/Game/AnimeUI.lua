-- 动漫画风 UI 公共配色与绘制工具：粗描边、硬投影、高饱和糖果色
local AnimeUI = {}

AnimeUI.C = {
    ink = { 36, 28, 62 },
    ink2 = { 78, 62, 112 },
    ink3 = { 126, 108, 156 },
    paper = { 255, 251, 240 },
    paper2 = { 255, 242, 218 },
    paper3 = { 242, 228, 204 },
    coral = { 255, 104, 102 },
    coralDeep = { 232, 72, 86 },
    sunny = { 255, 210, 88 },
    sunnyDeep = { 250, 160, 44 },
    sky = { 108, 212, 255 },
    skyDeep = { 58, 148, 236 },
    mint = { 98, 224, 178 },
    mintDeep = { 40, 176, 150 },
    grape = { 160, 126, 255 },
    pink = { 255, 140, 190 },
    green = { 76, 204, 118 },
    greenDeep = { 36, 158, 88 },
    red = { 255, 86, 96 },
    redDeep = { 214, 54, 74 },
    amber = { 255, 184, 66 },
    amberDeep = { 214, 128, 30 },
    muted = { 152, 140, 174 },
    white = { 255, 255, 255 },
    laneA = { 255, 106, 96 },
    laneB = { 255, 198, 76 },
    laneC = { 70, 208, 196 },
}

local C = AnimeUI.C

---@param c number[]
---@param a? number
---@return NVGcolor
function AnimeUI.rgba(c, a)
    return nvgRGBA(c[1], c[2], c[3], a or c[4] or 255)
end

---@param a number[]
---@param b number[]
---@param t number
---@return number[]
function AnimeUI.mix(a, b, t)
    return {
        math.floor(a[1] + (b[1] - a[1]) * t + 0.5),
        math.floor(a[2] + (b[2] - a[2]) * t + 0.5),
        math.floor(a[3] + (b[3] - a[3]) * t + 0.5),
        a[4] or 255,
    }
end

--- 粗描边文字（NanoVG 用）：先画 8 向描边再填充
---@param nvg NVGContextWrapper
---@param x number
---@param y number
---@param text string
---@param size number
---@param color number[]
---@param align? number
---@param stroke? number[]
---@param sw? number
function AnimeUI.text(nvg, x, y, text, size, color, align, stroke, sw)
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, size)
    nvgTextAlign(nvg, align or (NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE))
    if stroke ~= nil and (sw or 0) > 0 then
        nvgFillColor(nvg, nvgRGBA(stroke[1], stroke[2], stroke[3], stroke[4] or 255))
        for i = 1, 8 do
            local a = (i - 1) * math.pi / 4
            nvgText(nvg, x + math.cos(a) * sw, y + math.sin(a) * sw, text, nil)
        end
    end
    nvgFillColor(nvg, nvgRGBA(color[1], color[2], color[3], color[4] or 255))
    nvgText(nvg, x, y, text, nil)
end

--- 漫画贴纸硬投影（UI boxShadow 数组）
---@param dx? number
---@param dy? number
---@param alpha? number
---@return table
function AnimeUI.hardShadow(dx, dy, alpha)
    return { { x = dx or 4, y = dy or 5, blur = 0, color = { C.ink[1], C.ink[2], C.ink[3], alpha or 120 } } }
end

--- 硬投影 + 轻柔和阴影
---@param dx? number
---@param dy? number
---@param alpha? number
---@return table
function AnimeUI.stickerShadow(dx, dy, alpha)
    return {
        { x = dx or 4, y = dy or 5, blur = 0, color = { C.ink[1], C.ink[2], C.ink[3], alpha or 130 } },
        { x = 0, y = 8, blur = 16, color = { 0, 0, 0, 70 } },
    }
end

return AnimeUI
