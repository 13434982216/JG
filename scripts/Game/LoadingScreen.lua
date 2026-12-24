-- 加载页：进入游戏前先下载并预加载全部图片 / 模型贴图 / 音效，完成后再搭建 3D 场景。
-- 流程：下载 DWP 媒体资源 → 逐帧预载进 ResourceCache → 搭建场景（HouseScene.Start）。
-- 视觉（方案 B）：雨夜酒吧插画背景 + 左侧烤串吉祥物 + 中央奶白贴纸卡片 + 粗描边进度条。
local UI = require("urhox-libs/UI")
local Widget = require("urhox-libs/UI/Core/Widget")
local AnimeUI = require("Game.AnimeUI")
local C = AnimeUI.C

local LoadingScreen = {}

-- 动漫画风配色（与 FrontBBQHUD 一致）
local PANEL_BG = { C.paper[1], C.paper[2], C.paper[3], 255 }
local PANEL_BORDER = { C.ink[1], C.ink[2], C.ink[3], 255 }
local TEXT_MAIN = { 46, 34, 78, 255 }
local TEXT_HINT = { 120, 102, 150, 255 }
local TEXT_SOFT = { 96, 78, 126, 255 }
local ACCENT = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 }
local GREEN = { C.greenDeep[1], C.greenDeep[2], C.greenDeep[3], 255 }
local CHIP_TODO_BG = { C.paper3[1], C.paper3[2], C.paper3[3], 255 }
local AMBER_TEXT = { C.amberDeep[1], C.amberDeep[2], C.amberDeep[3], 255 }
local CORAL_DEEP = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 }

-- 加载页美术资源（在 resources.json 的 loading 预下载组中，启动即可用）
local BG_IMAGE = "image/loading/bg.jpg"
local MASCOT_IMAGE = "image/loading/mascot.png"
local SKEWER_IMAGE = "image/loading/skewer.png"

-- 进度权重与节奏
local DOWNLOAD_WEIGHT = 0.50
local PRELOAD_WEIGHT = 0.45
local BUILD_WEIGHT = 0.05
local PRELOAD_PER_FRAME = 3
local DOWNLOAD_TIMEOUT = 45.0
local BUILD_WAIT_FRAMES = 3
local MIN_SHOW_TIME = 0.6

-- =====================================================================
-- 前景特效层：暗角 + 飘升火星（叠在插画背景上）
-- =====================================================================
local LoadingFx = Widget:Extend("LoadingFx")
---@class LoadingFxProps : WidgetProps
---@class LoadingFx : Widget
---@field time_ number
---@field SetTime fun(self: LoadingFx, time: number)
function LoadingFx:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or "100%"
    Widget.Init(self, props)
    self.time_ = 0.0
end

---@param time number
function LoadingFx:SetTime(time)
    self.time_ = time
end

---@param nvg NVGContextWrapper
function LoadingFx:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local x, y, w, h = l.x, l.y, l.w, l.h
    local t = self.time_

    -- 四周轻微暗角，让中央卡片更聚焦
    local vig = nvgRadialGradient(nvg, x + w * 0.55, y + h * 0.5, math.min(w, h) * 0.34, math.max(w, h) * 0.78,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(10, 8, 24, 110))
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, h)
    nvgFillPaint(nvg, vig)
    nvgFill(nvg)

    -- 飘升火星
    for i = 1, 22 do
        local speed = 0.05 + (i % 5) * 0.014
        local phase = (t * speed + i * 0.137) % 1.0
        local ex = x + (((i * 53.7) % 100) / 100) * w + math.sin(t * 0.9 + i * 1.3) * 12
        local ey = y + h * (1.02 - phase * 0.9)
        local fade = (1.0 - phase) * (0.55 + 0.45 * math.sin(t * 5.0 + i * 2.1))
        local a = math.floor(190 * math.max(0.0, fade))
        local er = 1.4 + (i % 4) * 0.7
        nvgBeginPath(nvg)
        nvgCircle(nvg, ex, ey, er * 4.0)
        nvgFillColor(nvg, nvgRGBA(255, 160, 70, math.floor(a * 0.28)))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgCircle(nvg, ex, ey, er)
        nvgFillColor(nvg, nvgRGBA(255, 206, 120, a))
        nvgFill(nvg)
    end
end

-- =====================================================================
-- 进度条：深靛粗外框 + 奶油内轨 + 明黄→珊瑚渐变填充 + 流光 + 火花
-- =====================================================================
local LoadingBar = Widget:Extend("LoadingBar")
---@class LoadingBarProps : WidgetProps
---@class LoadingBar : Widget
---@field progress_ number
---@field done_ boolean
---@field time_ number
---@field SetValues fun(self: LoadingBar, progress: number, done: boolean, time: number)
function LoadingBar:Init(props)
    props = props or {}
    props.width = props.width or 100
    props.height = props.height or 38
    Widget.Init(self, props)
    self.progress_ = 0.0
    self.done_ = false
    self.time_ = 0.0
end

---@param progress number
---@param done boolean
---@param time number
function LoadingBar:SetValues(progress, done, time)
    self.progress_ = math.max(0.0, math.min(1.0, progress))
    self.done_ = done
    self.time_ = time
end

---@param nvg NVGContextWrapper
function LoadingBar:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then
        return
    end
    local x, y, w, h = l.x, l.y, l.w, l.h
    local t = self.time_
    local p = math.max(0.0, math.min(1.0, self.progress_))
    local done = self.done_
    local r = h * 0.5

    -- 漫画硬投影
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x + 2.5, y + 3.5, w, h, r)
    nvgFillColor(nvg, nvgRGBA(0, 0, 0, 70))
    nvgFill(nvg)

    -- 深靛外框
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillColor(nvg, AnimeUI.rgba(C.ink))
    nvgFill(nvg)

    -- 奶油内轨
    local pad = 4
    local ix, iy, iw, ih = x + pad, y + pad, w - pad * 2, h - pad * 2
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, ix, iy, iw, ih, ih * 0.5)
    nvgFillColor(nvg, AnimeUI.rgba(C.paper3))
    nvgFill(nvg)
    nvgStrokeColor(nvg, AnimeUI.rgba(C.ink, 160))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)

    -- 刻度
    for _, f in ipairs({ 0.25, 0.5, 0.75 }) do
        nvgBeginPath(nvg)
        nvgRect(nvg, ix + iw * f - 1, iy + ih * 0.25, 2, ih * 0.5)
        nvgFillColor(nvg, AnimeUI.rgba(C.ink, 34))
        nvgFill(nvg)
    end

    -- 进度填充
    if p > 0.01 then
        local fw = math.min(iw, math.max(ih, iw * p))
        local fill
        if done then
            fill = nvgLinearGradient(nvg, ix, iy, ix, iy + ih,
                nvgRGBA(150, 240, 160, 255), nvgRGBA(34, 158, 88, 255))
        else
            fill = nvgLinearGradient(nvg, ix, iy, ix, iy + ih,
                nvgRGBA(255, 226, 116, 255), nvgRGBA(255, 122, 84, 255))
        end
        -- 外发光
        local glowPulse = 0.5 + 0.5 * math.sin(t * 5.0)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, ix - 2, iy - 2, fw + 4, ih + 4, ih * 0.5 + 2)
        if done then
            nvgFillColor(nvg, nvgRGBA(110, 230, 140, math.floor(40 + 40 * glowPulse)))
        else
            nvgFillColor(nvg, nvgRGBA(255, 168, 80, 46))
        end
        nvgFill(nvg)
        -- 主体渐变
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, ix, iy, fw, ih, ih * 0.5)
        nvgFillPaint(nvg, fill)
        nvgFill(nvg)
        -- 顶部高光
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, ix + 7, iy + 3, math.max(0, fw - 14), ih * 0.30, ih * 0.15)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 120))
        nvgFill(nvg)
        -- 流动高光（未完成时）
        if not done and fw > 34 then
            local sweep = (t * 0.45) % 1.0
            local sx = ix + 8 + sweep * (fw - 26)
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, sx, iy + 2.5, 12, ih - 5, 6)
            nvgFillColor(nvg, nvgRGBA(255, 255, 255, 95))
            nvgFill(nvg)
        end
        -- 前端火花：径向光晕 + 旋转星芒
        local cx = ix + fw - ih * 0.5
        local cy = iy + ih * 0.5
        local sparkCol = done and nvgRGBA(190, 255, 200, 235) or nvgRGBA(255, 250, 220, 235)
        local sparkGlow = nvgRadialGradient(nvg, cx, cy, 0, ih * 1.5,
            done and nvgRGBA(150, 255, 170, 150) or nvgRGBA(255, 236, 150, 160),
            done and nvgRGBA(150, 255, 170, 0) or nvgRGBA(255, 236, 150, 0))
        nvgBeginPath(nvg)
        nvgCircle(nvg, cx, cy, ih * 1.5)
        nvgFillPaint(nvg, sparkGlow)
        nvgFill(nvg)
        local spin = t * 1.6
        local arm = ih * (done and 0.55 or 0.62)
        nvgSave(nvg)
        nvgTranslate(nvg, cx, cy)
        nvgRotate(nvg, spin)
        for k = 0, 1 do
            nvgRotate(nvg, math.pi * 0.5 * k)
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, -arm, 0)
            nvgLineTo(nvg, arm, 0)
            nvgStrokeColor(nvg, sparkCol)
            nvgStrokeWidth(nvg, 2.4)
            nvgStroke(nvg)
        end
        nvgRestore(nvg)
        nvgBeginPath(nvg)
        nvgCircle(nvg, cx, cy, ih * 0.24)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 240))
        nvgFill(nvg)
    end

    -- 外框粗描边
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgStrokeColor(nvg, AnimeUI.rgba(C.ink))
    nvgStrokeWidth(nvg, 3)
    nvgStroke(nvg)
end

-- =====================================================================
-- 加载状态
-- =====================================================================
---@type Panel|nil
local root_
---@type LoadingFx|nil
local fx_
---@type LoadingBar|nil
local bar_
---@type Label|nil
local phaseLabel_
---@type Label|nil
local percentLabel_
---@type Label|nil
local detailLabel_
---@type { root: Panel, label: Label, text: string }[]
local chips_ = {}
local lastChipPhase_ = ""

---@type string[]
local resources_ = {}
local totalResources_ = 0
local nextLoadIndex_ = 1
local downloaded_ = false
local downloadRatio_ = 0.0
local preloadRatio_ = 0.0
local shownRatio_ = 0.0
local phase_ = "download"
local elapsed_ = 0.0
local buildFrames_ = 0
local dotsTimer_ = 0.0
local dots_ = 0
local finished_ = false
---@type function|nil
local onDone_ = nil

local function SetText(label, text)
    if label ~= nil and label:GetText() ~= text then
        label:SetText(text)
    end
end

--- 当前场景实际用到的 DWP 媒体资源清单（图片 / 模型贴图 / 音效）。
--- 模型 .mdl 与材质等属于引擎启动前预载的 render-blocking 资源，无需列入。
---@return string[]
local function BuildPreloadList()
    local list = {}
    local seen = {}
    ---@param path string
    local function add(path)
        if path ~= nil and not seen[path] then
            seen[path] = true
            list[#list + 1] = path
        end
    end

    -- 场景海报 / 烤炉炭床
    add("image/bbq_poster_food1.jpg")
    add("image/bbq_poster_food2.jpg")
    add("image/tex_grill_bed.jpg")

    -- 烤串（生 / 熟）
    add("image/front_bbq/edited_bbq_skewer_lamb_raw_20261224104959.png")
    add("image/front_bbq/edited_bbq_skewer_wing_raw_20261224105024.png")
    add("image/front_bbq/edited_bbq_skewer_bun_raw_20261224105048.png")
    add("image/front_bbq/bbq_skewer_lamb_cooked_20261224104911.png")
    add("image/front_bbq/bbq_skewer_wing_cooked_20261224104911.png")
    add("image/front_bbq/bbq_skewer_bun_cooked_20261224104912.png")

    -- 招牌 / 生串盒标签 / 酒水台标牌 / 托盘纸
    add("image/front_bbq/bbq_sign_A_flipv.png")
    add("image/front_bbq/bbq_sign_B_flipv.png")
    add("image/front_bbq/bbq_sign_C_flipv.png")
    add("image/front_bbq/bbq_sign_A_rot180.png")
    add("image/front_bbq/bbq_sign_B_rot180.png")
    add("image/front_bbq/bbq_sign_C_rot180.png")
    add("image/front_bbq/bbq_header_flipv.png")
    add("image/front_bbq/bbq_header_rot180.png")
    add("image/front_bbq/bbq_box_A_flipv.png")
    add("image/front_bbq/bbq_box_B_flipv.png")
    add("image/front_bbq/bbq_box_C_flipv.png")
    add("image/front_bbq/drink_sign_beer_flipv.png")
    add("image/front_bbq/drink_sign_baijiu_flipv.png")
    add("image/front_bbq/drink_sign_wine_flipv.png")
    add("image/front_bbq/drink_sign_whiskey_flipv.png")
    add("image/front_bbq/tray_return_sign_flipv.png")
    add("image/front_bbq/bbq_tray_paper.png")

    -- 取餐号码旗（A/B/C × 01-08，玩家侧与顾客侧两套）
    for _, L in ipairs({ "A", "B", "C" }) do
        for n = 1, 8 do
            add(string.format("image/front_bbq/flags/flag_%s_%02d_flipv.png", L, n))
            add(string.format("image/front_bbq/flags/flag_%s_%02d_rot180.png", L, n))
        end
    end

    -- 顾客模型贴图（两位顾客）
    for _, id in ipairs({
        "51c12deaac074882bdca9f4afcd0bd8d",
        "30c94588db7a4e5785ea51070113566e",
    }) do
        add("model/" .. id .. "/Textures/" .. id .. "_00_D.jpg")
        add("model/" .. id .. "/Textures/" .. id .. "_00_N.png")
    end

    -- 烟花粒子贴图
    add("TextureBaker/star-spark.png")

    -- 音效
    add("audio/sfx/bell_ding.mp3")
    add("audio/sfx/chop_trotter.mp3")
    add("audio/sfx/drink_clink.mp3")
    add("audio/sfx/drink_pour.mp3")
    add("audio/sfx/drink_spill.mp3")
    add("audio/sfx/stir_fry_beef.mp3")

    return list
end

---@param path string
---@return string|nil
local function ResourceTypeFor(path)
    local ext = path:match("%.([%w]+)$")
    ext = ext and ext:lower() or ""
    if ext == "png" or ext == "jpg" or ext == "jpeg" or ext == "tga" or ext == "dds" or ext == "webp" then
        return "Texture2D"
    elseif ext == "mp3" or ext == "ogg" or ext == "wav" then
        return "Sound"
    end
    return nil
end

local function EnsureUI()
    if UI.GetNVGContext() == nil then
        UI.Init({
            theme = "default-dark",
            fonts = { { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
                bold = "Fonts/MiSans-Regular.ttf",
            } } },
            scale = UI.Scale.DEFAULT,
        })
    end
end

---@param text string
---@return { root: Panel, label: Label, text: string }
local function MakeChip(text)
    local label = UI.Label {
        text = text, fontSize = 12, fontWeight = "bold", fontColor = TEXT_HINT,
        pointerEvents = "none",
    }
    local root = UI.Panel {
        flexDirection = "row", alignItems = "center",
        paddingHorizontal = 12, paddingVertical = 6,
        borderRadius = 16, borderWidth = 2, borderColor = PANEL_BORDER,
        backgroundColor = CHIP_TODO_BG, pointerEvents = "none",
        children = { label },
    }
    return { root = root, label = label, text = text }
end

local function BuildUI()
    if root_ ~= nil then
        return
    end
    -- 雨夜酒吧插画背景（resources.json 预下载组，启动即可用）
    local bg = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        backgroundImage = BG_IMAGE, backgroundFit = "cover",
        backgroundColor = { 18, 13, 40, 255 }, pointerEvents = "none",
    }
    fx_ = LoadingFx {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        pointerEvents = "none",
    } --[[@as LoadingFx]]

    -- 左侧吉祥物：拟人烤串 + 小炭炉
    local mascot = UI.Panel {
        width = 360, height = 360,
        backgroundImage = MASCOT_IMAGE, backgroundFit = "contain",
        pointerEvents = "none", marginRight = -64, marginBottom = -12,
    }

    -- 标题 + 烤串小图标
    local title = UI.Label {
        text = "雨夜烧烤酒吧", fontSize = 42, fontWeight = "bold",
        fontColor = CORAL_DEEP,
        pointerEvents = "none", textAlign = "center",
        textStroke = { width = 3, color = { 255, 255, 255, 255 } },
        textShadow = { offsetX = 2, offsetY = 3, blur = 0, color = { C.ink[1], C.ink[2], C.ink[3], 110 } },
    }
    local skewerIcon = UI.Panel {
        width = 48, height = 48,
        backgroundImage = SKEWER_IMAGE, backgroundFit = "contain",
        pointerEvents = "none", rotate = 18, marginLeft = 4, marginTop = -8,
    }
    local titleRow = UI.Panel {
        flexDirection = "row", alignItems = "center", justifyContent = "center",
        pointerEvents = "none", children = { title, skewerIcon },
    }

    -- 副标题木牌
    local subBanner = UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 8,
        paddingHorizontal = 16, paddingVertical = 5, marginTop = 4,
        backgroundColor = { C.sunny[1], C.sunny[2], C.sunny[3], 255 },
        borderRadius = 12, borderWidth = 3, borderColor = PANEL_BORDER,
        pointerEvents = "none", boxShadow = AnimeUI.hardShadow(2, 3, 100),
        children = {
            UI.Label { text = "★", fontSize = 13, fontColor = AMBER_TEXT, pointerEvents = "none" },
            UI.Label {
                text = "炭火烧烤 · 铁锅炒饭", fontSize = 14.5, fontWeight = "bold",
                fontColor = TEXT_MAIN, pointerEvents = "none",
            },
            UI.Label { text = "★", fontSize = 13, fontColor = AMBER_TEXT, pointerEvents = "none" },
        },
    }

    chips_ = {
        MakeChip("下载资源"),
        MakeChip("载入贴图音效"),
        MakeChip("搭建场景"),
    }
    local chipsRow = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "center",
        gap = 8, marginTop = 12, pointerEvents = "none",
        children = { chips_[1].root, chips_[2].root, chips_[3].root },
    }

    bar_ = LoadingBar {
        width = "100%", height = 38, marginTop = 12, pointerEvents = "none",
    } --[[@as LoadingBar]]

    percentLabel_ = UI.Label {
        text = "0%", fontSize = 32, fontWeight = "bold",
        fontColor = CORAL_DEEP,
        pointerEvents = "none",
        textStroke = { width = 2.5, color = { 255, 255, 255, 255 } },
        textShadow = { offsetX = 2, offsetY = 3, blur = 0, color = { C.ink[1], C.ink[2], C.ink[3], 90 } },
    }
    phaseLabel_ = UI.Label {
        text = "正在准备资源…", fontSize = 14, fontWeight = "bold", fontColor = TEXT_MAIN,
        pointerEvents = "none",
    }
    detailLabel_ = UI.Label {
        text = "", fontSize = 11.5, fontColor = TEXT_HINT, pointerEvents = "none",
        marginTop = 1,
    }
    local statusRow = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center", gap = 14,
        marginTop = 6, pointerEvents = "none",
        children = {
            percentLabel_,
            UI.Panel {
                flexGrow = 1, flexShrink = 1, flexDirection = "column", alignItems = "flex-start",
                pointerEvents = "none", children = { phaseLabel_, detailLabel_ },
            },
        },
    }

    -- 小提示条
    local tipBadge = UI.Panel {
        paddingHorizontal = 9, paddingVertical = 4,
        backgroundColor = { C.sunny[1], C.sunny[2], C.sunny[3], 255 },
        borderRadius = 10, borderWidth = 2, borderColor = PANEL_BORDER,
        pointerEvents = "none", flexShrink = 0,
        boxShadow = AnimeUI.hardShadow(1.5, 2, 90),
        children = {
            UI.Label {
                text = "小提示", fontSize = 11, fontWeight = "bold", fontColor = TEXT_MAIN,
                pointerEvents = "none",
            },
        },
    }
    local tipText = UI.Label {
        text = "烤串要等进度进入绿区 / 金区再翻面、起串；顾客等不及会离开，口碑掉光就提前打烊。",
        fontSize = 12, fontColor = TEXT_SOFT, pointerEvents = "none",
        whiteSpace = "normal", lineHeight = 1.35, flexShrink = 1, flexGrow = 1,
    }
    local tipBar = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center", gap = 10,
        paddingHorizontal = 12, paddingVertical = 9, marginTop = 12,
        backgroundColor = { 255, 246, 224, 255 }, borderRadius = 16,
        borderWidth = 3, borderColor = PANEL_BORDER, pointerEvents = "none",
        boxShadow = AnimeUI.hardShadow(2, 3, 90),
        children = { tipBadge, tipText },
    }

    local card = UI.Panel {
        width = 540,
        flexDirection = "column", alignItems = "center",
        paddingHorizontal = 26, paddingVertical = 20,
        backgroundColor = PANEL_BG, borderRadius = 28,
        borderWidth = 4, borderColor = PANEL_BORDER, pointerEvents = "auto",
        boxShadow = AnimeUI.stickerShadow(6, 8, 160),
        children = {
            titleRow,
            subBanner,
            chipsRow,
            bar_,
            statusRow,
            tipBar,
        },
    }

    local content = UI.Panel {
        width = "100%", height = "100%",
        flexDirection = "row", alignItems = "center", justifyContent = "center",
        pointerEvents = "box-none",
        children = { mascot, card },
    }

    root_ = UI.Panel {
        width = "100%", height = "100%",
        pointerEvents = "auto",
        children = { bg, fx_, content },
    }
    UI.SetRoot(root_)
end

local function StartDownloads()
    if #resources_ == 0 or cache.DownloadResources == nil then
        downloaded_ = true
        downloadRatio_ = 1.0
        return
    end
    local uris = {}
    for i, path in ipairs(resources_) do
        uris[i] = path
    end
    local ok, err = pcall(function()
        cache:DownloadResources(uris, function(success, failedCount)
            downloaded_ = true
            downloadRatio_ = 1.0
            if failedCount ~= nil and failedCount > 0 then
                print(string.format("[LoadingScreen] 资源下载完成，%d 项失败", failedCount))
            end
        end, function(completed, total, downloadedBytes, totalBytes)
            local p = 0.0
            if totalBytes ~= nil and totalBytes > 0 then
                p = downloadedBytes / totalBytes
            elseif total ~= nil and total > 0 then
                p = completed / total
            end
            downloadRatio_ = math.max(downloadRatio_, math.max(0.0, math.min(1.0, p)))
        end)
    end)
    if not ok then
        print("[LoadingScreen] 发起下载失败：" .. tostring(err))
        downloaded_ = true
        downloadRatio_ = 1.0
    end
end

---@param kind string
---@param path string
---@return Resource|nil
local function LoadCachedResource(kind, path)
    if kind == "Texture2D" then
        return cache:GetResource("Texture2D", path)
    elseif kind == "Sound" then
        return cache:GetResource("Sound", path)
    end
    return nil
end

local function PreloadStep()
    local loaded = 0
    while nextLoadIndex_ <= totalResources_ and loaded < PRELOAD_PER_FRAME do
        local path = resources_[nextLoadIndex_]
        nextLoadIndex_ = nextLoadIndex_ + 1
        loaded = loaded + 1
        local kind = ResourceTypeFor(path)
        if kind ~= nil then
            local ok, res = pcall(function()
                return LoadCachedResource(kind, path)
            end)
            if not ok or res == nil then
                print("[LoadingScreen] 预加载失败：" .. path .. " (" .. kind .. ")")
            end
        end
    end
    preloadRatio_ = (totalResources_ > 0)
        and math.max(0.0, math.min(1.0, (nextLoadIndex_ - 1) / totalResources_)) or 1.0
end

---@return number
local function TargetRatio()
    if phase_ == "download" then
        return downloadRatio_ * DOWNLOAD_WEIGHT
    elseif phase_ == "preload" then
        return DOWNLOAD_WEIGHT + preloadRatio_ * PRELOAD_WEIGHT
    elseif phase_ == "build" then
        local k = math.min(1.0, buildFrames_ / 2.0)
        return DOWNLOAD_WEIGHT + PRELOAD_WEIGHT + BUILD_WEIGHT * k
    end
    return 0.0
end

local function UpdateChips()
    if lastChipPhase_ == phase_ then
        return
    end
    lastChipPhase_ = phase_
    local cur = 1
    if phase_ == "preload" then
        cur = 2
    elseif phase_ == "build" then
        cur = 3
    end
    for i, chip in ipairs(chips_) do
        if i < cur then
            SetText(chip.label, "✓ " .. chip.text)
            chip.root:SetStyle({ backgroundColor = GREEN, borderColor = PANEL_BORDER })
            chip.label:SetStyle({ fontColor = { 255, 255, 255, 255 } })
        elseif i == cur then
            SetText(chip.label, chip.text)
            chip.root:SetStyle({ backgroundColor = ACCENT, borderColor = PANEL_BORDER })
            chip.label:SetStyle({ fontColor = TEXT_MAIN })
        else
            SetText(chip.label, chip.text)
            chip.root:SetStyle({ backgroundColor = CHIP_TODO_BG, borderColor = PANEL_BORDER })
            chip.label:SetStyle({ fontColor = TEXT_HINT })
        end
    end
end

--- 显示加载页并开始预加载；全部完成后回调 onDone（用于搭建场景并进入游戏）。
---@param onDone function
function LoadingScreen.Show(onDone)
    finished_ = false
    onDone_ = onDone
    elapsed_ = 0.0
    buildFrames_ = 0
    dotsTimer_ = 0.0
    dots_ = 0
    downloaded_ = false
    downloadRatio_ = 0.0
    preloadRatio_ = 0.0
    shownRatio_ = 0.0
    nextLoadIndex_ = 1
    phase_ = "download"
    lastChipPhase_ = ""

    EnsureUI()
    BuildUI()
    UpdateChips()

    -- 过滤掉清单里不存在的资源，避免下载任务无谓失败
    resources_ = {}
    for _, path in ipairs(BuildPreloadList()) do
        local exists = true
        if cache ~= nil and cache.GetResInfo ~= nil then
            exists = (cache:GetResInfo(path) ~= nil)
            if not exists then
                print("[LoadingScreen] 跳过不存在的资源：" .. path)
            end
        end
        if exists then
            resources_[#resources_ + 1] = path
        end
    end
    totalResources_ = #resources_
    print(string.format("[LoadingScreen] 开始加载：%d 项资源", totalResources_))

    StartDownloads()
end

--- 每帧驱动：推进下载 / 预加载 / 进度条动画；完成后调用 onDone。
---@param dt number
function LoadingScreen.Update(dt)
    if finished_ or root_ == nil then
        return
    end
    elapsed_ = elapsed_ + dt
    dotsTimer_ = dotsTimer_ + dt
    if dotsTimer_ >= 0.35 then
        dotsTimer_ = dotsTimer_ - 0.35
        dots_ = (dots_ + 1) % 4
    end

    if phase_ == "download" then
        if downloaded_ or elapsed_ >= DOWNLOAD_TIMEOUT then
            if not downloaded_ then
                print("[LoadingScreen] 下载超时，跳过等待继续加载")
                downloaded_ = true
                downloadRatio_ = 1.0
            end
            phase_ = "preload"
            buildFrames_ = 0
        end
    elseif phase_ == "preload" then
        PreloadStep()
        if nextLoadIndex_ > totalResources_ then
            phase_ = "build"
            buildFrames_ = 0
        end
    elseif phase_ == "build" then
        buildFrames_ = buildFrames_ + 1
    end
    UpdateChips()

    local target = TargetRatio()
    if phase_ == "build" then
        -- 进入搭建阶段直接显示满格，避免场景搭建前百分比还停在 9x%
        shownRatio_ = 1.0
    else
        shownRatio_ = shownRatio_ + (target - shownRatio_) * math.min(1.0, dt * 10.0)
        if target >= 1.0 and shownRatio_ > 0.995 then
            shownRatio_ = 1.0
        end
    end

    if fx_ ~= nil then
        fx_:SetTime(elapsed_)
    end
    if bar_ ~= nil then
        bar_:SetValues(shownRatio_, phase_ == "build", elapsed_)
    end

    local pct = math.floor(shownRatio_ * 100 + 0.5)
    SetText(percentLabel_, string.format("%d%%", pct))

    local dots = string.rep("·", dots_)
    if phase_ == "download" then
        SetText(phaseLabel_, "正在下载图片与音效" .. dots)
        SetText(detailLabel_, string.format("图片 / 模型贴图 / 音效 · 共 %d 项", totalResources_))
    elseif phase_ == "preload" then
        SetText(phaseLabel_, "正在加载贴图与音效" .. dots)
        SetText(detailLabel_, string.format("已载入 %d / %d 项资源", nextLoadIndex_ - 1, totalResources_))
    else
        SetText(phaseLabel_, "正在搭建场景" .. dots)
        SetText(detailLabel_, "马上就好…")
    end

    if phase_ == "build" and buildFrames_ >= BUILD_WAIT_FRAMES and elapsed_ >= MIN_SHOW_TIME then
        finished_ = true
        local cb = onDone_
        onDone_ = nil
        if cb ~= nil then
            cb()
        end
    end
end

--- 收起加载页（搭建场景时 CookingHUD 会接管 UI 根节点）。
function LoadingScreen.Hide()
    if root_ ~= nil and UI.GetRoot() == root_ then
        UI.SetRoot(nil)
    end
    root_ = nil
    fx_ = nil
    bar_ = nil
    phaseLabel_ = nil
    percentLabel_ = nil
    detailLabel_ = nil
    chips_ = {}
    lastChipPhase_ = ""
end

return LoadingScreen
