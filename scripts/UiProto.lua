-- 临时原型：像素风 UI（hud = 游戏主界面 / serve = 出餐单）
local UI = require("urhox-libs/UI")
local Restaurant = require("Game.Restaurant")
local SkyUtils = require("urhox-libs/Rendering/SkyUtils")

local MODE = "serve"

local IMG = {
    hud = "image/pxui_frame_hud.png",
    chop = "image/pxui_frame_chop.png",
    modal = "image/pxui_frame_modal.png",
    tray = "image/pxui_frame_tray.png",
    dish = "image/pxui_frame_dish.png",
    dishOn = "image/pxui_frame_dish_on.png",
    chip = "image/pxui_frame_chip.png",
    box72 = "image/pxui_frame_box72.png",
    box80 = "image/pxui_frame_box80.png",
    slot = "image/pxui_frame_slot.png",
    bar = "image/pxui_frame_bar.png",
    seal = "image/pxui_frame_seal.png",
    btnPrimary = "image/pxui_btn_primary.png",
    btnPrimaryWide = "image/pxui_btn_primary_wide.png",
    btnSecondary = "image/pxui_btn_secondary.png",
    btnSmall = "image/pxui_btn_small.png",
    scanlines = "image/pxui_scanlines.png",
}

local COL = {
    text = { 240, 240, 240, 255 },
    dim = { 160, 160, 192, 255 },
    teal = { 33, 189, 174, 255 },
    yellow = { 255, 217, 61, 255 },
    red = { 196, 44, 58, 255 },
    ink = { 6, 6, 15, 255 },
    tealInk = { 6, 34, 28, 255 },
}
local SHADOW = { x = 2, y = 2, color = { 6, 6, 15, 255 } }
local TEAL = { 33, 189, 174, 255 }
local EMPTY = { 18, 18, 40, 255 }

---@param children Widget[]
---@param gap? number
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
    return UI.Panel {
        width = "100%",
        flexDirection = "column",
        children = {
            UI.Panel { width = "100%", height = 2, backgroundColor = COL.ink },
            UI.Panel { width = "100%", height = 1, backgroundColor = { 70, 70, 120, 255 } },
        },
    }
end

---@param text string
---@param size number
---@param color table
---@param extra? table
---@return Label
local function Txt(text, size, color, extra)
    local props = {
        text = text,
        fontSize = size,
        fontColor = color,
        textShadow = SHADOW,
    }
    if extra ~= nil then
        for k, v in pairs(extra) do
            props[k] = v
        end
    end
    return UI.Label(props) --[[@as Label]]
end

---@param text string
---@param image string
---@param w number
---@param h number
---@param size number
---@param color table
---@return Panel
local function PxButton(text, image, w, h, size, color)
    local label = Txt(text, size, color)
    label.props.textShadow = nil
    return UI.Panel {
        width = w,
        height = h,
        backgroundImage = image,
        backgroundFit = "fill",
        justifyContent = "center",
        alignItems = "center",
        onClick = function() end,
        children = { label },
    }
end

---@param icon string
---@param count integer
local function DishChip(icon, count)
    return UI.Panel {
        width = 56,
        height = 56,
        backgroundImage = IMG.chip,
        backgroundFit = "fill",
        justifyContent = "center",
        alignItems = "center",
        children = {
            UI.Panel {
                width = 44,
                height = 44,
                backgroundImage = icon,
                backgroundFit = "contain",
            },
            UI.Label {
                text = tostring(count),
                fontSize = 10,
                fontColor = COL.text,
                backgroundColor = { 6, 6, 15, 235 },
                paddingHorizontal = 3,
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
            secondary = { 108, 92, 231, 255 },
            secondaryHover = { 133, 119, 237, 255 },
            secondaryPressed = { 90, 75, 214, 255 },
            background = { 15, 15, 35, 255 },
            surface = { 27, 27, 58, 255 },
            surfaceHover = { 37, 37, 80, 255 },
            text = COL.text,
            textSecondary = COL.dim,
            textDisabled = { 80, 80, 112, 255 },
            border = { 58, 58, 106, 255 },
            borderFocus = COL.teal,
            disabled = { 42, 42, 74, 255 },
            disabledText = { 80, 80, 112, 255 },
            success = { 80, 200, 120, 255 },
            warning = COL.yellow,
            error = { 255, 71, 87, 255 },
            info = { 69, 170, 242, 255 },
            overlay = { 0, 0, 0, 180 },
        },
        radius = { sm = 0, md = 0, lg = 0, xl = 0, full = 0 },
        componentDefaults = { borderRadius = 0 },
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

-- ===== 游戏主界面 =====
local function BuildHud()
    local chips1 = Row({
        DishChip("image/px_dish_trotter_44.png", 3),
        DishChip("image/px_dish_pepper_pork_44.png", 2),
        DishChip("image/px_dish_tomato_egg_44.png", 4),
        DishChip("image/px_dish_spicy_fish_44.png", 1),
    }, 6)
    local chips2 = Row({
        DishChip("image/px_dish_white_chicken_44.png", 1),
        DishChip("image/px_dish_pickled_fish_44.png", 2),
        DishChip("image/px_dish_shrimp_44.png", 1),
        DishChip("image/px_dish_beef_balls_44.png", 2),
    }, 6)

    local barCells = {}
    for i = 1, 12 do
        barCells[#barCells + 1] = UI.Panel {
            flexGrow = 1,
            height = "100%",
            backgroundColor = i <= 6 and COL.teal or { 14, 14, 30, 255 },
        }
    end
    local hud = UI.Panel {
        position = "absolute",
        left = 24,
        top = 24,
        width = 336,
        height = 392,
        backgroundImage = IMG.hud,
        backgroundFit = "fill",
        padding = 18,
        flexDirection = "column",
        gap = 9,
        children = {
            Row({
                Txt("第 1 天", 18, COL.text),
                Spacer(),
                UI.Panel {
                    width = 22,
                    height = 22,
                    backgroundImage = "image/px_clock_22.png",
                    backgroundFit = "contain",
                },
                Txt("00:52", 18, COL.yellow),
            }, 8),
            Divider(),
            Row({
                Txt("金币", 12, COL.dim),
                Spacer(),
                Txt("¥64", 22, COL.yellow),
            }),
            Row({
                Txt("今日收入", 12, COL.dim),
                Spacer(),
                Txt("¥64", 24, COL.teal),
                Txt(" /¥120", 13, COL.dim),
            }),
            UI.Panel {
                width = "100%",
                height = 22,
                backgroundImage = IMG.bar,
                backgroundFit = "fill",
                padding = 4,
                flexDirection = "row",
                gap = 2,
                children = barCells,
            },
            Row({
                Txt("现有菜量", 12, COL.dim),
                UI.Panel { flexGrow = 1, height = 2, backgroundColor = COL.ink },
            }, 8),
            chips1,
            chips2,
        },
    }

    local pips = {}
    for i = 1, 8 do
        local on = i <= 5
        pips[#pips + 1] = UI.Panel {
            flexGrow = 1,
            height = 14,
            backgroundColor = on and COL.teal or EMPTY,
            borderWidth = 2,
            borderColor = COL.ink,
        }
    end
    local chop = UI.Panel {
        position = "absolute",
        left = 24,
        bottom = 24,
        width = 336,
        height = 156,
        backgroundImage = IMG.chop,
        backgroundFit = "fill",
        padding = 18,
        flexDirection = "column",
        gap = 10,
        children = {
            Row({
                UI.Panel {
                    width = 72,
                    height = 72,
                    backgroundImage = IMG.box72,
                    backgroundFit = "fill",
                    justifyContent = "center",
                    alignItems = "center",
                    children = {
                        UI.Panel {
                            width = 64,
                            height = 64,
                            backgroundImage = "image/px_dish_trotter_64.png",
                            backgroundFit = "contain",
                        },
                    },
                },
                UI.Panel {
                    flexGrow = 1,
                    flexShrink = 1,
                    flexDirection = "column",
                    gap = 2,
                    children = {
                        Txt("卤猪脚", 20, COL.text),
                        Txt("猪前蹄，老卤浸透", 12, COL.dim),
                        Txt("上案板，一节节剁开", 12, COL.dim),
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
                Txt("5/8 节", 12, COL.text),
            }, 8),
        },
    }

    local actions = UI.Panel {
        position = "absolute",
        right = 24,
        bottom = 24,
        flexDirection = "column",
        alignItems = "flex-end",
        gap = 14,
        children = {
            PxButton("← 回去", IMG.btnSecondary, 190, 60, 18, COL.text),
            PxButton("剁一节", IMG.btnPrimary, 144, 144, 26, COL.ink),
        },
    }

    local scan = UI.Panel {
        position = "absolute",
        left = 0,
        top = 0,
        width = "100%",
        height = "100%",
        backgroundImage = IMG.scanlines,
        backgroundFit = "fill",
        pointerEvents = "none",
    }

    return UI.Panel {
        id = "protoRoot",
        width = "100%",
        height = "100%",
        pointerEvents = "box-none",
        children = { hud, chop, actions, scan },
    }
end

-- ===== 出餐单 =====
---@class ProtoDish
---@field name string
---@field price integer
---@field icon string
---@field wanted boolean
---@field plated boolean
---@type ProtoDish[]
local SELL_DISHES = {
    { name = "招牌卤猪脚", price = 28, icon = "image/px_dish_trotter_72.png", wanted = true, plated = true },
    { name = "青椒炒肉", price = 18, icon = "image/px_dish_pepper_pork_72.png", wanted = true, plated = true },
    { name = "番茄滑蛋", price = 16, icon = "image/px_dish_tomato_egg_72.png", wanted = true, plated = true },
    { name = "香辣鱼", price = 22, icon = "image/px_dish_spicy_fish_72.png", wanted = false, plated = false },
    { name = "白切鸡", price = 24, icon = "image/px_dish_white_chicken_72.png", wanted = false, plated = false },
    { name = "酸菜鱼", price = 26, icon = "image/px_dish_pickled_fish_72.png", wanted = false, plated = false },
    { name = "白灼虾", price = 32, icon = "image/px_dish_shrimp_72.png", wanted = false, plated = false },
    { name = "牛肉丸", price = 20, icon = "image/px_dish_beef_balls_72.png", wanted = false, plated = false },
}

---@param dish ProtoDish
local function DishCard(dish)
    local children = {
        UI.Panel {
            width = 122,
            height = 78,
            justifyContent = "center",
            alignItems = "center",
            children = {
                UI.Panel {
                    width = 72,
                    height = 72,
                    backgroundImage = dish.icon,
                    backgroundFit = "contain",
                },
            },
        },
        Txt(dish.name, 13, COL.text, { width = "100%", textAlign = "center" }),
        Row({
            Txt("¥" .. tostring(dish.price), 13, COL.yellow),
            Spacer(),
            Txt("×1", 11, COL.dim),
        }),
    }
    if dish.wanted then
        children[#children + 1] = UI.Label {
            text = dish.plated and "已装盘" or "点单",
            fontSize = 10,
            fontColor = COL.ink,
            backgroundColor = dish.plated and COL.teal or COL.yellow,
            paddingHorizontal = 4,
            position = "absolute",
            right = 4,
            top = 4,
        }
    end
    return UI.Panel {
        width = 136,
        height = 150,
        backgroundImage = dish.wanted and IMG.dishOn or IMG.dish,
        backgroundFit = "fill",
        padding = 7,
        flexDirection = "column",
        gap = 3,
        opacity = dish.wanted and 1.0 or 0.5,
        children = children,
    }
end

---@param icon string
local function TraySlot(icon)
    return UI.Panel {
        width = 96,
        height = 96,
        backgroundImage = IMG.slot,
        backgroundFit = "fill",
        justifyContent = "center",
        alignItems = "center",
        children = {
            UI.Panel {
                width = 72,
                height = 72,
                backgroundImage = icon,
                backgroundFit = "contain",
            },
        },
    }
end

local function BuildServe()
    local cards = {}
    for _, dish in ipairs(SELL_DISHES) do
        cards[#cards + 1] = DishCard(dish)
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
        width = 400,
        height = 240,
        backgroundImage = IMG.tray,
        backgroundFit = "fill",
        padding = 12,
        flexDirection = "column",
        gap = 8,
        children = {
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "center",
                gap = 8,
                children = {
                    TraySlot("image/px_dish_trotter_72.png"),
                    TraySlot("image/px_dish_pepper_pork_72.png"),
                    TraySlot("image/px_dish_tomato_egg_72.png"),
                },
            },
            UI.Panel {
                width = "100%",
                flexDirection = "row",
                justifyContent = "center",
                children = {
                    TraySlot("image/px_rice_72.png"),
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
            UI.Panel {
                flexGrow = 3,
                flexBasis = 0,
                flexDirection = "column",
                gap = 10,
                children = {
                    Txt("台面上的菜", 14, COL.dim),
                    UI.Panel {
                        width = "100%",
                        flexDirection = "column",
                        gap = 8,
                        children = gridRows,
                    },
                },
            },
            UI.Panel {
                flexGrow = 2,
                flexBasis = 0,
                flexDirection = "column",
                gap = 10,
                children = {
                    Txt("顾客的餐托盘", 14, COL.dim),
                    tray,
                    Txt("点击左侧菜卡装盘，配齐三菜一饭即可收银", 11, COL.dim),
                    Row({
                        Txt("米饭", 14, COL.text),
                        Spacer(),
                        PxButton("−", IMG.btnSmall, 48, 48, 22, COL.text),
                        Txt("1 碗", 16, COL.text),
                        PxButton("+", IMG.btnSmall, 48, 48, 22, COL.text),
                    }, 10),
                },
            },
        },
    }

    local modal = UI.Panel {
        width = 1160,
        height = 700,
        backgroundImage = IMG.modal,
        backgroundFit = "fill",
        padding = 18,
        flexDirection = "column",
        gap = 10,
        children = {
            Row({
                Txt("出餐单", 30, COL.text),
                UI.Panel {
                    width = 40,
                    height = 40,
                    backgroundImage = IMG.seal,
                    backgroundFit = "fill",
                    justifyContent = "center",
                    alignItems = "center",
                    children = {
                        Txt("卤", 18, { 40, 8, 12, 255 }),
                    },
                },
                Spacer(),
                PxButton("X", IMG.btnSmall, 48, 48, 18, COL.text),
            }, 10),
            Divider(),
            Row({
                UI.Panel {
                    width = 80,
                    height = 80,
                    backgroundImage = IMG.box80,
                    backgroundFit = "fill",
                    justifyContent = "center",
                    alignItems = "center",
                    children = {
                        UI.Panel {
                            width = 72,
                            height = 72,
                            backgroundImage = "image/px_customer_72.png",
                            backgroundFit = "contain",
                        },
                    },
                },
                Txt("老板，招牌卤猪脚、青椒炒肉、番茄滑蛋，再来碗米饭！", 17, COL.text, {
                    flexGrow = 1,
                    flexShrink = 1,
                    whiteSpace = "normal",
                    paddingHorizontal = 12,
                }),
            }, 14),
            Divider(),
            body,
            Divider(),
            Row({
                Txt("合计", 14, COL.dim),
                Txt(" ¥64", 26, COL.yellow),
                Spacer(),
                PxButton("收起", IMG.btnSecondary, 190, 60, 18, COL.text),
                PxButton("收银 ¥64", IMG.btnPrimaryWide, 190, 60, 18, COL.ink),
            }, 12),
        },
    }

    local scan = UI.Panel {
        position = "absolute",
        left = 0,
        top = 0,
        width = "100%",
        height = "100%",
        backgroundImage = IMG.scanlines,
        backgroundFit = "fill",
        pointerEvents = "none",
    }

    return UI.Panel {
        id = "protoRoot",
        width = "100%",
        height = "100%",
        backgroundColor = { 0, 0, 0, 150 },
        justifyContent = "center",
        alignItems = "center",
        children = { modal, scan },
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
