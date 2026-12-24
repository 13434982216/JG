-- 加载页：进入游戏前先下载并预加载全部图片 / 模型贴图 / 音效，完成后再搭建 3D 场景。
-- 流程：下载 DWP 媒体资源 → 逐帧预载进 ResourceCache → 搭建场景（HouseScene.Start）。
-- 加载页复用 urhox-libs/UI，与游戏内 HUD 使用同一套主题与字体。
local UI = require("urhox-libs/UI")
local AnimeUI = require("Game.AnimeUI")
local C = AnimeUI.C

local LoadingScreen = {}

-- 动漫画风配色（与 FrontBBQHUD 一致）
local PANEL_BG = { C.paper[1], C.paper[2], C.paper[3], 255 }
local PANEL_BORDER = { C.ink[1], C.ink[2], C.ink[3], 255 }
local TEXT_MAIN = { 46, 34, 78, 255 }
local TEXT_HINT = { 120, 102, 150, 255 }
local ACCENT = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 }
local GREEN = { C.greenDeep[1], C.greenDeep[2], C.greenDeep[3], 255 }

-- 进度权重与节奏
local DOWNLOAD_WEIGHT = 0.50
local PRELOAD_WEIGHT = 0.45
local BUILD_WEIGHT = 0.05
local PRELOAD_PER_FRAME = 3
local DOWNLOAD_TIMEOUT = 45.0
local BUILD_WAIT_FRAMES = 3
local MIN_SHOW_TIME = 0.6

---@type Panel|nil
local root_
---@type Panel|nil
local fill_
---@type Label|nil
local phaseLabel_
---@type Label|nil
local percentLabel_
---@type Label|nil
local detailLabel_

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

local function BuildUI()
    if root_ ~= nil then
        return
    end
    local title = UI.Label {
        text = "雨夜烧烤酒吧", fontSize = 34, fontWeight = "bold",
        fontColor = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 },
        pointerEvents = "none", textAlign = "center",
        textStroke = { width = 2.5, color = { 255, 255, 255, 255 } },
        textShadow = { offsetX = 2, offsetY = 3, blur = 0, color = { C.ink[1], C.ink[2], C.ink[3], 110 } },
    }
    local subtitle = UI.Label {
        text = "炭火烧烤 · 铁锅炒饭", fontSize = 13.5, fontWeight = "bold",
        fontColor = TEXT_HINT, pointerEvents = "none", marginTop = 2,
    }
    fill_ = UI.Panel {
        width = "0%", height = 18, borderRadius = 9, backgroundColor = ACCENT, pointerEvents = "none",
    }
    local track = UI.Panel {
        width = "100%", height = 24, borderRadius = 12, backgroundColor = PANEL_BORDER,
        padding = 3, marginTop = 18, pointerEvents = "none",
        children = { fill_ },
    }
    phaseLabel_ = UI.Label {
        text = "正在准备资源…", fontSize = 13, fontWeight = "bold", fontColor = TEXT_MAIN,
        pointerEvents = "none",
    }
    percentLabel_ = UI.Label {
        text = "0%", fontSize = 14, fontWeight = "bold",
        fontColor = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 },
        pointerEvents = "none",
        textStroke = { width = 1.2, color = { 255, 255, 255, 255 } },
    }
    detailLabel_ = UI.Label {
        text = "", fontSize = 11.5, fontColor = TEXT_HINT, pointerEvents = "none",
        width = "100%", textAlign = "left", marginTop = 2,
    }
    local divider = UI.Panel {
        width = "100%", height = 2, borderRadius = 1,
        backgroundColor = { C.ink[1], C.ink[2], C.ink[3], 36 },
        marginTop = 14, marginBottom = 10, pointerEvents = "none",
    }
    local tip = UI.Label {
        text = "小提示：烤串要等进度进入绿区 / 金区再翻面、起串；顾客等不及会离开，口碑掉光就提前打烊。",
        fontSize = 11.5, fontColor = TEXT_HINT, pointerEvents = "none",
        whiteSpace = "normal", textAlign = "center", lineHeight = 1.35,
    }
    local card = UI.Panel {
        width = "86%", maxWidth = 560,
        flexDirection = "column", alignItems = "center",
        paddingHorizontal = 26, paddingVertical = 22,
        backgroundColor = PANEL_BG, borderRadius = 26,
        borderWidth = 4, borderColor = PANEL_BORDER, pointerEvents = "auto",
        boxShadow = AnimeUI.stickerShadow(6, 8, 150),
        children = {
            title, subtitle,
            track,
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
                marginTop = 7, pointerEvents = "none",
                children = { phaseLabel_, percentLabel_ },
            },
            detailLabel_,
            divider,
            tip,
        },
    }
    root_ = UI.Panel {
        width = "100%", height = "100%",
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 20, 15, 38, 255 },
        pointerEvents = "auto",
        children = { card },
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

    EnsureUI()
    BuildUI()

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

    local pct = math.floor(shownRatio_ * 100 + 0.5)
    local pctStr = string.format("%d%%", pct)
    if fill_ ~= nil then
        fill_:SetStyle({
            width = pctStr,
            backgroundColor = (pct >= 100) and GREEN or ACCENT,
        })
    end
    SetText(percentLabel_, pctStr)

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
    fill_ = nil
    phaseLabel_ = nil
    percentLabel_ = nil
    detailLabel_ = nil
end

return LoadingScreen
