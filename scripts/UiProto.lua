-- 临时原型：像素风 UI（hud = 游戏主界面 / serve = 出餐单）
local UI = require("urhox-libs/UI")
local Restaurant = require("Game.Restaurant")
local SkyUtils = require("urhox-libs/Rendering/SkyUtils")

local MODE = "hud"

local COL = {
    bg = { 15, 15, 35, 255 },
    surface = { 27, 27, 58, 255 },
    surfaceHi = { 37, 37, 80, 255 },
    border = { 58, 58, 106, 255 },
    text = { 240, 240, 240, 255 },
    textDim = { 160, 160, 192, 255 },
    teal = { 33, 189, 174, 255 },
    purple = { 108, 92, 231, 255 },
    yellow = { 255, 217, 61, 255 },
    red = { 255, 71, 87, 255 },
    shadow = { 10, 10, 26, 204 },
}

local PIXEL_SHADOW = {
    { x = 3, y = 3, blur = 0, color = { 10, 10, 26, 204 } },
    { x = -1, y = -1, blur = 0, color = { 255, 255, 255, 48 } },
}

local function Row(children, gap)
    return UI.Panel {
        width = "100%",
        flexDirection = "row",
        alignItems = "center",
        gap = gap or 0,
        children = children,
    }
end

local function Spacer()
    return UI.Panel { flexGrow = 1 }
end

local function Divider()
    return UI.Panel { width = "100%", height = 2, backgroundColor = COL.border }
end

local function ImgTile(w, h, image)
    return UI.Panel {
        width = w,
        height = h,
        backgroundColor = COL.surfaceHi,
        backgroundImage = image,
        backgroundFit = "contain",
        borderWidth = 2,
        borderColor = COL.border,
    }
end

---@param image string
---@param count integer
local function DishChip(image, count)
    return UI.Panel {
        width = 48,
        height = 48,
        backgroundColor = COL.surfaceHi,
        backgroundImage = image,
        backgroundFit = "contain",
        borderWidth = 2,
        borderColor = COL.border,
        children = {
            UI.Label {
                text = tostring(count),
                fontSize = 11,
                fontColor = COL.text,
                backgroundColor = { 10, 10, 26, 235 },
                paddingHorizontal = 4,
                position = "absolute",
                right = 0,
                bottom = 0,
            },
        },
    }
end

local function PixelTheme()
    return UI.Theme.ExtendTheme(UI.Theme.defaultTheme, {
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/NanoPyongHanHei-Regular.ttf",
                bold = "Fonts/NanoPyongHanHei-Regular.ttf",
            } },
        },
        colors = {
            primary = COL.teal,
            primaryHover = { 61, 208, 193, 255 },
            primaryPressed = { 25, 168, 153, 255 },
            secondary = COL.purple,
            secondaryHover = { 133, 119, 237, 255 },
            secondaryPressed = { 90, 75, 214, 255 },
            background = COL.bg,
            surface = COL.surface,
            surfaceHover = COL.surfaceHi,
            text = COL.text,
            textSecondary = COL.textDim,
            textDisabled = { 80, 80, 112, 255 },
            border = COL.border,
            borderFocus = COL.teal,
            disabled = { 42, 42, 74, 255 },
            disabledText = { 80, 80, 112, 255 },
            success = { 80, 200, 120, 255 },
            warning = COL.yellow,
            error = COL.red,
            info = { 69, 170, 242, 255 },
            overlay = { 0, 0, 0, 180 },
        },
        radius = { sm = 2, md = 2, lg = 4, xl = 4, full = 0 },
        componentDefaults = { borderRadius = 0 },
        components = {
            Button = { borderWidth = 2, boxShadow = PIXEL_SHADOW },
            Card = {
                borderWidth = 2,
                boxShadow = { { x = 4, y = 4, blur = 0, color = { 10, 10, 26, 204 } } },
            },
            ProgressBar = { height = 16, borderWidth = 2 },
            Badge = { borderWidth = 1 },
        },
    })
end

-- ===== 场景（与正式游戏同一机位） =====
local function BuildScene()
    local scene_ = Scene()
    scene_:CreateComponent("Octree")
    scene_:CreateComponent("DebugRenderer")

    local lightGroup = scene_:CreateChild("LightGroup")
    lightGroup:LoadXML(cache:GetResource("XMLFile", "LightGroup/Night.xml"):GetRoot())
    local zone = lightGroup:GetComponent("Zone", true)
    if zone ~= nil then
        zone.vignetteEnabled = true
        zone.vignetteIntensity = 1.15
        zone.fogColor = Color(0.045, 0.055, 0.08)
        zone.depthFogStart = 22.0
        zone.depthFogEnd = 170.0
        zone.depthFogDensity = 1.0
        zone.ambientSource = AMBIENT_COLOR
        zone.ambientColor = Color(0.18, 0.19, 0.22)
        zone.envTextureSpecIntensity = 0.45
    end

    SkyUtils.CreateGradientSky(scene_, {
        zenith = Color(0.008, 0.012, 0.032),
        horizon = Color(0.06, 0.075, 0.115),
        ground = Color(0.012, 0.014, 0.02),
        skyExp = 0.7,
        hdrBoost = 1.2,
    })

    Restaurant.Build(scene_)

    local cameraNode = scene_:CreateChild("ProtoCamera")
    cameraNode.position = Vector3(0, 1.7, 6.3)
    cameraNode.rotation = Quaternion(-3.0, 180.0, 0.0)
    local camera = cameraNode:CreateComponent("Camera")
    camera.fov = 70.0
    camera.nearClip = 0.15
    camera.farClip = 300.0
    renderer:SetViewport(0, Viewport:new(scene_, camera))
end

-- ===== 游戏主界面：经营 HUD + 剁猪脚卡 + 操作按钮 =====
local function BuildHud()
    local dayHud = UI.Card {
        position = "absolute",
        left = 24,
        top = 24,
        width = 304,
        padding = 14,
        gap = 10,
        borderWidth = 2,
        borderColor = COL.border,
        children = {
            Row({
                UI.Label { text = "第 1 天", fontSize = 17, fontColor = COL.text },
                Spacer(),
                UI.Label { text = "00:52", fontSize = 17, fontColor = COL.yellow },
            }),
            Divider(),
            Row({
                UI.Label { text = "金币", fontSize = 12, fontColor = COL.textDim },
                Spacer(),
                UI.Label { text = "¥64", fontSize = 20, fontColor = COL.yellow },
            }),
            Row({
                UI.Label { text = "今日收入", fontSize = 12, fontColor = COL.textDim },
                Spacer(),
                UI.Label { text = "¥64", fontSize = 22, fontColor = COL.teal },
                UI.Label { text = " / ¥120", fontSize = 13, fontColor = COL.textDim },
            }),
            UI.ProgressBar { width = "100%", value = 64, max = 120, variant = "primary" },
            Row({
                UI.Label { text = "现有菜量", fontSize = 12, fontColor = COL.textDim },
                UI.Panel { flexGrow = 1, height = 2, backgroundColor = COL.border },
            }),
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                gap = 6,
                children = {
                    DishChip("image/ingredient_trotter_20261211111422.png", 3),
                    DishChip("image/dish_fill_pepper_pork.png", 2),
                    DishChip("image/dish_fill_tomato_egg.png", 4),
                    DishChip("image/dish_fill_spicy_fish.png", 1),
                },
            },
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                gap = 6,
                children = {
                    DishChip("image/dish_fill_white_chicken.png", 1),
                    DishChip("image/dish_fill_pickled_fish.png", 2),
                    DishChip("image/dish_fill_steamed_shrimp.png", 1),
                    DishChip("image/dish_fill_beef_balls.png", 2),
                },
            },
        },
    }

    -- 剁猪脚：食材卡 + 逐节进度
    local pips = {}
    for i = 1, 8 do
        pips[#pips + 1] = UI.Panel {
            flexGrow = 1,
            height = 14,
            backgroundColor = i <= 5 and COL.teal or COL.surfaceHi,
            borderWidth = 2,
            borderColor = i <= 5 and { 25, 168, 153, 255 } or COL.border,
        }
    end
    local chopCard = UI.Card {
        position = "absolute",
        left = 24,
        bottom = 24,
        width = 316,
        padding = 12,
        gap = 10,
        borderWidth = 2,
        borderColor = COL.border,
        children = {
            Row({
                ImgTile(72, 72, "image/ingredient_trotter_20261211111422.png"),
                UI.Panel {
                    flexGrow = 1,
                    flexDirection = "column",
                    gap = 2,
                    children = {
                        UI.Label { text = "卤猪脚", fontSize = 20, fontColor = COL.text },
                        UI.Label { text = "猪前蹄，老卤浸透", fontSize = 12, fontColor = COL.textDim },
                        UI.Label { text = "上案板，一节节剁开", fontSize = 12, fontColor = COL.textDim },
                    },
                },
            }, 12),
            Row({
                UI.Panel {
                    flexGrow = 1,
                    flexDirection = "row",
                    gap = 4,
                    children = pips,
                },
                UI.Label { text = "5/8 节", fontSize = 12, fontColor = COL.text },
            }, 8),
        },
    }

    local actions = UI.Panel {
        position = "absolute",
        right = 24,
        bottom = 24,
        flexDirection = "column",
        alignItems = "flex-end",
        gap = 12,
        children = {
            UI.Button {
                text = "← 回去",
                width = 180,
                height = 54,
                fontSize = 18,
                backgroundColor = COL.surface,
                hoverBackgroundColor = COL.surfaceHi,
                pressedBackgroundColor = { 22, 22, 48, 255 },
                textColor = COL.text,
            },
            UI.Button {
                text = "剁一节",
                width = 138,
                height = 138,
                fontSize = 26,
                variant = "primary",
            },
        },
    }

    return UI.Panel {
        id = "protoRoot",
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        children = { dayHud, chopCard, actions },
    }
end

-- ===== 出餐单 =====
---@class ProtoDish
---@field name string
---@field price integer
---@field image string
---@field wanted boolean
---@field plated boolean
---@type ProtoDish[]
local SELL_DISHES = {
    { name = "招牌卤猪脚", price = 28, image = "image/ingredient_trotter_20261211111422.png", wanted = true, plated = true },
    { name = "青椒炒肉", price = 18, image = "image/dish_fill_pepper_pork.png", wanted = true, plated = true },
    { name = "番茄滑蛋", price = 16, image = "image/dish_fill_tomato_egg.png", wanted = true, plated = true },
    { name = "香辣鱼", price = 22, image = "image/dish_fill_spicy_fish.png", wanted = false, plated = false },
    { name = "白切鸡", price = 24, image = "image/dish_fill_white_chicken.png", wanted = false, plated = false },
    { name = "酸菜鱼", price = 26, image = "image/dish_fill_pickled_fish.png", wanted = false, plated = false },
    { name = "白灼虾", price = 32, image = "image/dish_fill_steamed_shrimp.png", wanted = false, plated = false },
    { name = "牛肉丸", price = 20, image = "image/dish_fill_beef_balls.png", wanted = false, plated = false },
}

---@param dish ProtoDish
local function SellDishCard(dish)
    local badge = nil
    if dish.wanted then
        badge = UI.Label {
            text = dish.plated and "已装盘" or "点单",
            fontSize = 10,
            fontColor = COL.bg,
            backgroundColor = dish.plated and COL.teal or COL.yellow,
            paddingHorizontal = 4,
            paddingVertical = 1,
            position = "absolute",
            right = 2,
            top = 2,
        }
    end
    return UI.Panel {
        width = 138,
        height = 152,
        padding = 4,
        flexDirection = "column",
        gap = 4,
        backgroundColor = COL.surface,
        borderWidth = 2,
        borderColor = dish.wanted and COL.teal or COL.border,
        opacity = dish.wanted and 1.0 or 0.42,
        children = {
            UI.Panel {
                width = "100%",
                height = 86,
                backgroundColor = COL.surfaceHi,
                backgroundImage = dish.image,
                backgroundFit = "contain",
                children = { badge },
            },
            UI.Label { text = dish.name, fontSize = 13, fontColor = COL.text, textAlign = "center" },
            Row({
                UI.Label { text = "¥" .. tostring(dish.price), fontSize = 13, fontColor = COL.yellow },
                Spacer(),
                UI.Label { text = "×1", fontSize = 11, fontColor = COL.textDim },
            }),
        },
    }
end

---@param image string
local function TraySlot(image)
    return UI.Panel {
        width = 96,
        height = 96,
        backgroundColor = { 20, 20, 42, 255 },
        backgroundImage = image,
        backgroundFit = "contain",
        borderWidth = 2,
        borderColor = { 25, 168, 153, 255 },
    }
end

local function BuildServe()
    local cards = {}
    for _, dish in ipairs(SELL_DISHES) do
        cards[#cards + 1] = SellDishCard(dish)
    end
    local gridRows = {}
    for row = 1, 2 do
        local rowCards = {}
        for col = 1, 4 do
            local index = (row - 1) * 4 + col
            if cards[index] ~= nil then
                rowCards[#rowCards + 1] = cards[index]
            end
        end
        gridRows[#gridRows + 1] = UI.Panel {
            flexDirection = "row",
            gap = 8,
            children = rowCards,
        }
    end

    local tray = UI.Panel {
        width = "100%",
        padding = 14,
        flexDirection = "column",
        gap = 10,
        backgroundColor = { 20, 20, 42, 255 },
        borderWidth = 2,
        borderColor = COL.border,
        children = {
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "center",
                gap = 8,
                children = {
                    TraySlot("image/ingredient_trotter_20261211111422.png"),
                    TraySlot("image/dish_fill_pepper_pork.png"),
                    TraySlot("image/dish_fill_tomato_egg.png"),
                },
            },
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "center",
                children = {
                    UI.Panel {
                        width = 96,
                        height = 96,
                        backgroundColor = { 20, 20, 42, 255 },
                        backgroundImage = "image/ui_rice_scoop.png",
                        backgroundFit = "contain",
                        borderWidth = 2,
                        borderColor = COL.yellow,
                    },
                },
            },
        },
    }

    local body = UI.Panel {
        width = "100%",
        flexGrow = 1,
        flexDirection = "row",
        gap = 16,
        children = {
            -- 左：台面上的菜
            UI.Panel {
                flexGrow = 3,
                flexBasis = 0,
                flexDirection = "column",
                gap = 10,
                children = {
                    UI.Label { text = "台面上的菜", fontSize = 14, fontColor = COL.textDim },
                    UI.Panel {
                        width = "100%",
                        flexDirection = "column",
                        gap = 8,
                        children = gridRows,
                    },
                },
            },
            -- 右：顾客的餐托盘
            UI.Panel {
                flexGrow = 2,
                flexBasis = 0,
                flexDirection = "column",
                gap = 10,
                children = {
                    UI.Label { text = "顾客的餐托盘", fontSize = 14, fontColor = COL.textDim },
                    tray,
                    UI.Label {
                        text = "点击左侧菜卡装盘，配齐三菜一饭即可收银",
                        fontSize = 11,
                        fontColor = COL.textDim,
                    },
                    Row({
                        UI.Label { text = "米饭", fontSize = 14, fontColor = COL.text },
                        Spacer(),
                        UI.Button {
                            text = "−",
                            width = 40,
                            height = 40,
                            fontSize = 20,
                            backgroundColor = COL.surface,
                            hoverBackgroundColor = COL.surfaceHi,
                            textColor = COL.text,
                        },
                        UI.Label { text = "1 碗", fontSize = 16, fontColor = COL.text },
                        UI.Button {
                            text = "+",
                            width = 40,
                            height = 40,
                            fontSize = 20,
                            backgroundColor = COL.surface,
                            hoverBackgroundColor = COL.surfaceHi,
                            textColor = COL.text,
                        },
                    }, 10),
                },
            },
        },
    }

    local modal = UI.Panel {
        width = 1110,
        padding = 20,
        flexDirection = "column",
        gap = 14,
        backgroundColor = COL.surface,
        borderWidth = 2,
        borderColor = COL.border,
        boxShadow = { { x = 4, y = 4, blur = 0, color = { 0, 0, 0, 204 } } },
        children = {
            -- 抬头
            Row({
                UI.Label { text = "出餐单", fontSize = 30, fontColor = COL.text },
                UI.Panel {
                    width = 34,
                    height = 34,
                    borderWidth = 2,
                    borderColor = COL.red,
                    justifyContent = "center",
                    alignItems = "center",
                    children = { UI.Label { text = "卤", fontSize = 18, fontColor = COL.red } },
                },
                Spacer(),
                UI.Button {
                    text = "✕",
                    width = 44,
                    height = 44,
                    fontSize = 18,
                    backgroundColor = COL.surfaceHi,
                    hoverBackgroundColor = { 50, 50, 100, 255 },
                    textColor = COL.text,
                },
            }),
            Divider(),
            -- 顾客点单
            Row({
                ImgTile(64, 64, "image/customer_avatar.png"),
                UI.Label {
                    text = "老板，招牌卤猪脚、青椒炒肉、番茄滑蛋，再来碗米饭！",
                    fontSize = 17,
                    fontColor = COL.text,
                    flexGrow = 1,
                    flexShrink = 1,
                    whiteSpace = "normal",
                    paddingHorizontal = 12,
                },
            }, 14),
            Divider(),
            body,
            Divider(),
            -- 底部
            Row({
                UI.Label { text = "合计", fontSize = 14, fontColor = COL.textDim },
                UI.Label { text = " ¥64", fontSize = 26, fontColor = COL.yellow },
                Spacer(),
                UI.Button {
                    text = "收起",
                    width = 132,
                    height = 50,
                    fontSize = 18,
                    backgroundColor = COL.surface,
                    hoverBackgroundColor = COL.surfaceHi,
                    textColor = COL.text,
                },
                UI.Button {
                    text = "收银 ¥64",
                    width = 180,
                    height = 50,
                    fontSize = 18,
                    variant = "primary",
                },
            }, 12),
        },
    }

    return UI.Panel {
        id = "protoRoot",
        width = "100%",
        height = "100%",
        backgroundColor = { 0, 0, 0, 150 },
        justifyContent = "center",
        alignItems = "center",
        children = { modal },
    }
end

function Start()
    print("[Proto] scene start")
    BuildScene()
    print("[Proto] scene ok")
    local ok, err = pcall(function()
        UI.Init({
            theme = PixelTheme(),
            scale = UI.Scale.DESIGN_RESOLUTION(1280, 720),
        })
        print("[Proto] UI.Init ok")
        UI.SetRoot(MODE == "serve" and BuildServe() or BuildHud())
        print("[Proto] SetRoot ok")
    end)
    if not ok then
        print("[Proto] UI ERROR: " .. tostring(err))
    end
end
