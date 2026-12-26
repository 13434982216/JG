-- 运行时贴花：门头灯箱、LOGO、菜单、营业霓虹、自助点餐屏
local DecalAtlas = require("urhox-libs/Rendering/DecalAtlas")

local Decals = {}

--- 创建贴花图集并完成绘制
---@return DecalAtlas
function Decals.Create()
    local atlas = DecalAtlas.new({ size = 2048 })

    -- 门头灯箱：深红底 + 金黄发光「444」+ 像素风汉堡图标（参考雨夜像素风门面）
    atlas:Add("sign", 1400, 220, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(52, 14, 18, 255))
        nvgFill(vg)

        --- 发光字：由外到内叠几层递减字号、递增亮度，模拟霓虹光晕
        ---@param text string
        ---@param cx number
        ---@param cy number
        ---@param size number
        ---@param spacing number
        local function neon(text, cx, cy, size, spacing)
            local layers = {
                { size + 10, nvgRGBA(255, 120, 40, 45) },
                { size + 5, nvgRGBA(255, 170, 60, 90) },
                { size, nvgRGBA(255, 214, 110, 255) },
            }
            for _, layer in ipairs(layers) do
                DecalAtlas.Text(vg, text, cx, cy, {
                    size = layer[1], spacing = spacing, color = layer[2],
                })
            end
        end
        neon("烧烤酒馆", 620, 118, 130, 18)

        -- 汉堡图标：面包 / 生菜 / 肉饼 / 芝士，用硬边色块画成像素插画感
        local bx, by, bw = 1120, 62, 150
        nvgBeginPath(vg)
        nvgRoundedRect(vg, bx, by + 22, bw, 44, 22)
        nvgFillColor(vg, nvgRGBA(226, 152, 62, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, bx + 4, by + 8, bw - 8, 34, 17)
        nvgFillColor(vg, nvgRGBA(240, 186, 88, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, bx + 6, by + 58, bw - 12, 10)
        nvgFillColor(vg, nvgRGBA(96, 168, 72, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, bx + 6, by + 68, bw - 12, 20)
        nvgFillColor(vg, nvgRGBA(112, 58, 34, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, bx + 6, by + 88, bw - 12, 12)
        nvgFillColor(vg, nvgRGBA(248, 196, 72, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, bx + 4, by + 100, bw - 8, 22, 10)
        nvgFillColor(vg, nvgRGBA(214, 138, 58, 255))
        nvgFill(vg)
        -- 面包上的芝麻
        for i = 0, 5 do
            nvgBeginPath(vg)
            nvgEllipse(vg, bx + 26 + i * 20, by + 24 + (i % 2) * 10, 5, 3)
            nvgFillColor(vg, nvgRGBA(255, 238, 202, 255))
            nvgFill(vg)
        end
    end)

    -- 墙面 LOGO
    atlas:Add("logo", 512, 512, function(vg, w, h)
        DecalAtlas.Text(vg, "烧烤酒馆", w / 2, 232, {
            size = 112, spacing = 10, color = nvgRGBA(246, 246, 244, 255),
        })
        nvgBeginPath(vg)
        nvgRect(vg, 96, 352, w - 192, 14)
        nvgFillColor(vg, nvgRGBA(214, 48, 36, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "BBQ & TAVERN", w / 2, 412, {
            size = 46, spacing = 10, color = nvgRGBA(228, 228, 224, 240),
        })
    end)

    -- 菜单灯箱
    atlas:Add("menu", 820, 480, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 14)
        nvgFillColor(vg, nvgRGBA(250, 250, 248, 255))
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, 96)
        nvgFillColor(vg, nvgRGBA(244, 244, 241, 255))
        nvgFill(vg)

        DecalAtlas.Text(vg, "MENU 今日菜单", 46, 48, {
            size = 46, align = NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, color = nvgRGBA(28, 28, 30, 255),
        })
        DecalAtlas.Text(vg, "现点现做", w - 40, 50, {
            size = 30, align = NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE, color = nvgRGBA(214, 48, 36, 255),
        })

        local items = {
            { "招牌牛肉饭", "22元" },
            { "香辣鸡腿饭", "20元" },
            { "番茄滑蛋饭", "18元" },
            { "黑椒牛柳饭", "24元" },
            { "鲜虾馄饨面", "19元" },
            { "例汤 / 饮品", "6元" },
        }
        ---@type number[]
        local colX = { 46, 430 }
        ---@type number[]
        local rowY = { 168, 248, 328 }
        for i, item in ipairs(items) do
            local col = math.floor((i - 1) / 3) + 1
            local row = (i - 1) % 3 + 1
            local x = colX[col] or 0
            local y = rowY[row] or 0
            nvgBeginPath(vg)
            nvgRoundedRect(vg, x, y - 26, 36, 36, 8)
            nvgFillColor(vg, nvgRGBA(232, 120, 40, 255))
            nvgFill(vg)
            DecalAtlas.Text(vg, item[1], x + 50, y - 8, {
                size = 32, align = NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, color = nvgRGBA(40, 40, 42, 255),
            })
            DecalAtlas.Text(vg, item[2], x + 340, y - 8, {
                size = 32, align = NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE, color = nvgRGBA(214, 48, 36, 255),
            })
        end

        DecalAtlas.Text(vg, "出餐口自取 · 支持扫码点餐", w / 2, 430, {
            size = 26, color = nvgRGBA(130, 130, 132, 255),
        })
    end)

    -- 霓虹 OPEN
    atlas:Add("open", 420, 140, function(vg, w, h)
        local function neonText(size, alpha)
            DecalAtlas.Text(vg, "OPEN", w / 2, h / 2 + 2, {
                size = size, spacing = 12, color = nvgRGBA(236, 40, 60, alpha),
            })
        end
        neonText(96, 40)
        neonText(90, 70)
        neonText(84, 130)
        neonText(80, 255)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 22, 22, w - 44, h - 44, 22)
        nvgStrokeColor(vg, nvgRGBA(236, 40, 60, 180))
        nvgStrokeWidth(vg, 4)
        nvgStroke(vg)
    end)

    -- 点餐 / 取餐
    atlas:Add("service", 720, 160, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 12)
        nvgFillColor(vg, nvgRGBA(22, 22, 24, 255))
        nvgFill(vg)

        DecalAtlas.Text(vg, "点餐 · 取餐", w / 2, 72, {
            size = 58, spacing = 8, color = nvgRGBA(250, 250, 248, 255),
        })
        DecalAtlas.Text(vg, "ORDER · PICK UP", w / 2, 126, {
            size = 22, spacing = 6, color = nvgRGBA(200, 200, 196, 255),
        })
    end)

    -- 传菜口
    atlas:Add("pass", 360, 100, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 10)
        nvgFillColor(vg, nvgRGBA(24, 24, 26, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "PASS · 传菜口", w / 2, h / 2, {
            size = 44, spacing = 4, color = nvgRGBA(248, 248, 246, 255),
        })
    end)

    -- 自助点餐屏
    atlas:Add("kiosk", 420, 620, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(250, 250, 249, 255))
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, 96)
        nvgFillColor(vg, nvgRGBA(214, 48, 36, 255))
        nvgFill(vg)

        DecalAtlas.Text(vg, "自助点餐", w / 2, 48, {
            size = 46, spacing = 4, color = nvgRGBA(255, 255, 255, 255),
        })

        ---@type NVGcolor[]
        local colors = {
            nvgRGBA(232, 120, 40, 255),
            nvgRGBA(90, 150, 70, 255),
            nvgRGBA(210, 70, 60, 255),
            nvgRGBA(70, 120, 200, 255),
            nvgRGBA(230, 180, 60, 255),
            nvgRGBA(140, 90, 160, 255),
        }
        for i = 0, 5 do
            local col = i % 3
            local row = math.floor(i / 3)
            local x = 28 + col * 124
            local y = 128 + row * 132
            nvgBeginPath(vg)
            nvgRoundedRect(vg, x, y, 112, 112, 12)
            nvgFillColor(vg, nvgRGBA(240, 240, 238, 255))
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgCircle(vg, x + 56, y + 44, 28)
            ---@diagnostic disable-next-line: param-type-mismatch
            nvgFillColor(vg, colors[i + 1] or nvgRGBA(200, 200, 198, 255))
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgRoundedRect(vg, x + 18, y + 84, 76, 12, 6)
            nvgFillColor(vg, nvgRGBA(200, 200, 198, 255))
            nvgFill(vg)
        end

        nvgBeginPath(vg)
        nvgRoundedRect(vg, 40, 520, w - 80, 66, 12)
        nvgFillColor(vg, nvgRGBA(214, 48, 36, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "开始点餐", w / 2, 553, {
            size = 34, color = nvgRGBA(255, 255, 255, 255),
        })
    end)

    -- 收银机屏幕界面
    atlas:Add("pos", 640, 420, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 10)
        nvgFillColor(vg, nvgRGBA(25, 27, 31, 255))
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, 60)
        nvgFillColor(vg, nvgRGBA(196, 48, 40, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "烧烤酒馆 · 收银台", 24, 30, {
            size = 28, align = NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, color = nvgRGBA(255, 255, 255, 255),
        })
        DecalAtlas.Text(vg, "12:30", w - 24, 30, {
            size = 24, align = NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE, color = nvgRGBA(255, 240, 220, 255),
        })

        ---@type { name: string, price: string }[]
        local rows = {
            { name = "招牌牛肉饭", price = "22.00" },
            { name = "香辣鸡腿饭", price = "20.00" },
            { name = "番茄滑蛋饭", price = "18.00" },
        }
        for i, r in ipairs(rows) do
            local y = 94 + (i - 1) * 56
            DecalAtlas.Text(vg, r.name, 28, y, {
                size = 26, align = NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, color = nvgRGBA(230, 230, 228, 255),
            })
            DecalAtlas.Text(vg, "¥ " .. r.price, 348, y, {
                size = 26, align = NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE, color = nvgRGBA(214, 214, 210, 255),
            })
        end

        nvgBeginPath(vg)
        nvgRect(vg, 24, 262, w - 48, 2)
        nvgFillColor(vg, nvgRGBA(72, 74, 80, 255))
        nvgFill(vg)

        DecalAtlas.Text(vg, "合计", 28, 304, {
            size = 28, align = NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, color = nvgRGBA(200, 200, 196, 255),
        })
        DecalAtlas.Text(vg, "¥ 60.00", 356, 304, {
            size = 40, align = NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE, color = nvgRGBA(255, 200, 90, 255),
        })

        nvgBeginPath(vg)
        nvgRoundedRect(vg, 24, 342, 274, 48, 10)
        nvgFillColor(vg, nvgRGBA(60, 160, 90, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "收款", 161, 366, {
            size = 28, color = nvgRGBA(255, 255, 255, 255),
        })

        nvgBeginPath(vg)
        nvgRoundedRect(vg, 322, 342, 294, 48, 10)
        nvgFillColor(vg, nvgRGBA(58, 60, 66, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "挂单 / 取消", 469, 366, {
            size = 26, color = nvgRGBA(220, 220, 216, 255),
        })

        DecalAtlas.Text(vg, "支持扫码 / 现金", w / 2, 408, {
            size = 18, color = nvgRGBA(140, 142, 146, 255),
        })
    end)

    -- 电饭煲控制面板
    atlas:Add("ricepanel", 320, 200, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 18)
        nvgFillColor(vg, nvgRGBA(30, 32, 36, 255))
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgRoundedRect(vg, 20, 22, 132, 58, 8)
        nvgFillColor(vg, nvgRGBA(30, 66, 58, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "12:30", 86, 51, {
            size = 30, color = nvgRGBA(120, 240, 188, 255),
        })

        for i = 0, 2 do
            nvgBeginPath(vg)
            nvgCircle(vg, 208 + i * 34, 50, 13)
            nvgFillColor(vg, nvgRGBA(92, 96, 102, 255))
            nvgFill(vg)
        end

        DecalAtlas.Text(vg, "煮饭", 78, 130, {
            size = 28, color = nvgRGBA(232, 232, 228, 255),
        })
        DecalAtlas.Text(vg, "保温", 200, 130, {
            size = 28, color = nvgRGBA(232, 232, 228, 255),
        })

        nvgBeginPath(vg)
        nvgRect(vg, 20, 164, w - 40, 4)
        nvgFillColor(vg, nvgRGBA(200, 60, 50, 255))
        nvgFill(vg)
    end)

    -- 厨房后墙壁纸：暖米色底 + 细竖条纹 + 极淡菱形暗纹
    atlas:Add("wallpaper", 1024, 512, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(237, 231, 218, 255))
        nvgFill(vg)

        -- 竖条纹底色
        for x = 0, w, 32 do
            nvgBeginPath(vg)
            nvgRect(vg, x, 0, 8, h)
            nvgFillColor(vg, nvgRGBA(226, 218, 201, 255))
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgRect(vg, x + 10, 0, 2, h)
            nvgFillColor(vg, nvgRGBA(246, 241, 231, 255))
            nvgFill(vg)
        end

        -- 条带上的小菱形暗纹
        for x = 20, w, 64 do
            for y = 48, h, 96 do
                nvgBeginPath(vg)
                nvgMoveTo(vg, x, y - 7)
                nvgLineTo(vg, x + 7, y)
                nvgLineTo(vg, x, y + 7)
                nvgLineTo(vg, x - 7, y)
                nvgClosePath(vg)
                nvgFillColor(vg, nvgRGBA(214, 203, 182, 150))
                nvgFill(vg)
            end
        end
    end)

    -- 储物架上的食材标签
    local function AddPantryLabel(name, title, subtitle, bg, fg)
        atlas:Add(name, 256, 128, function(vg, w, h)
            nvgBeginPath(vg)
            nvgRoundedRect(vg, 0, 0, w, h, 12)
            nvgFillColor(vg, bg)
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgRoundedRect(vg, 9, 9, w - 18, h - 18, 7)
            nvgStrokeColor(vg, fg)
            nvgStrokeWidth(vg, 3)
            nvgStroke(vg)
            DecalAtlas.Text(vg, title, w / 2, h / 2 - 10, { size = 44, spacing = 2, color = fg })
            DecalAtlas.Text(vg, subtitle, w / 2, h / 2 + 32, { size = 18, spacing = 1, color = fg })
        end)
    end

    AddPantryLabel("label_rice", "东北大米", "RICE  25KG", nvgRGBA(242, 236, 222, 255), nvgRGBA(150, 30, 24, 255))
    AddPantryLabel("label_flour", "高筋面粉", "FLOUR  10KG", nvgRGBA(245, 244, 240, 255), nvgRGBA(34, 82, 140, 255))
    AddPantryLabel("label_soy", "精选黄豆", "SOYBEAN", nvgRGBA(238, 226, 190, 255), nvgRGBA(110, 74, 28, 255))
    AddPantryLabel("label_carton", "生鲜食材", "FOOD · CHILLED", nvgRGBA(214, 184, 138, 255), nvgRGBA(140, 32, 26, 255))
    AddPantryLabel("label_sugar", "白砂糖", "SUGAR", nvgRGBA(246, 244, 238, 255), nvgRGBA(80, 80, 84, 255))
    AddPantryLabel("label_salt", "食用盐", "SALT", nvgRGBA(246, 246, 244, 255), nvgRGBA(68, 96, 120, 255))
    AddPantryLabel("label_bean", "红豆", "RED BEAN", nvgRGBA(238, 226, 208, 255), nvgRGBA(128, 40, 30, 255))

    -- 灶台调料架上的瓶罐标签
    AddPantryLabel("label_soy_sauce", "酱油", "SOY SAUCE", nvgRGBA(240, 228, 202, 255), nvgRGBA(74, 40, 20, 255))
    AddPantryLabel("label_vinegar", "香醋", "VINEGAR", nvgRGBA(244, 232, 210, 255), nvgRGBA(118, 30, 24, 255))
    AddPantryLabel("label_oil", "食用油", "COOKING OIL", nvgRGBA(244, 226, 160, 255), nvgRGBA(96, 62, 18, 255))
    AddPantryLabel("label_wine", "料酒", "COOKING WINE", nvgRGBA(232, 214, 178, 255), nvgRGBA(94, 48, 22, 255))
    AddPantryLabel("label_chili_oil", "辣椒油", "CHILI OIL", nvgRGBA(240, 226, 190, 255), nvgRGBA(170, 30, 20, 255))
    AddPantryLabel("label_pepper", "花椒", "SICHUAN PEPPER", nvgRGBA(240, 224, 194, 255), nvgRGBA(104, 56, 22, 255))
    AddPantryLabel("label_star_anise", "八角", "STAR ANISE", nvgRGBA(240, 224, 194, 255), nvgRGBA(122, 62, 26, 255))
    AddPantryLabel("label_cinnamon", "桂皮", "CINNAMON", nvgRGBA(238, 220, 190, 255), nvgRGBA(110, 58, 26, 255))
    AddPantryLabel("label_chili_flake", "辣椒面", "CHILI FLAKE", nvgRGBA(244, 228, 194, 255), nvgRGBA(178, 44, 24, 255))
    AddPantryLabel("label_seasoning", "五香粉", "SPICE MIX", nvgRGBA(238, 224, 192, 255), nvgRGBA(102, 60, 28, 255))

    -- 电饭煲里的熟米饭
    atlas:Add("rice", 512, 512, function(vg, w, h)
        local cxp, cyp = w / 2, h / 2

        nvgBeginPath(vg)
        nvgCircle(vg, cxp, cyp, 246)
        nvgFillColor(vg, nvgRGBA(246, 242, 231, 255))
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgCircle(vg, cxp, cyp, 240)
        nvgStrokeColor(vg, nvgRGBA(208, 202, 187, 255))
        nvgStrokeWidth(vg, 8)
        nvgStroke(vg)

        -- 随机铺开的米粒
        for i = 0, 220 do
            local a = (i * 2.39996) % (math.pi * 2)
            local rad = math.sqrt((i + 0.5) / 221) * 214
            local px = cxp + math.cos(a) * rad
            local py = cyp + math.sin(a) * rad
            local shade = 255 - (i % 4) * 6
            nvgBeginPath(vg)
            nvgEllipse(vg, px, py, 13, 6)
            nvgFillColor(vg, nvgRGBA(shade, shade - 5, shade - 18, 255))
            nvgFill(vg)
        end

        -- 几粒黑芝麻
        for i = 0, 7 do
            local a = i * 0.785
            nvgBeginPath(vg)
            nvgCircle(vg, cxp + math.cos(a) * 150, cyp + math.sin(a) * 150, 5)
            nvgFillColor(vg, nvgRGBA(44, 42, 38, 255))
            nvgFill(vg)
        end
    end)

    atlas:Bake()
    return atlas
end

--- 店外专用小图集：外墙彩绘 LOGO、门口菜单立牌、员工通道门牌、营业霓虹
---@return DecalAtlas
function Decals.CreateExterior()
    local atlas = DecalAtlas.new({ size = 2048 })

    -- 橱窗暖橙食物海报：深红底 + 汉堡剪影 + 菜品名
    atlas:Add("poster", 420, 560, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(150, 42, 26, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, 20, 20, w - 40, h - 40)
        nvgFillColor(vg, nvgRGBA(232, 118, 42, 255))
        nvgFill(vg)
        local cx = w / 2
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - 130, 190, 260, 90, 45)
        nvgFillColor(vg, nvgRGBA(242, 186, 88, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, cx - 126, 280, 252, 26)
        nvgFillColor(vg, nvgRGBA(96, 158, 64, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, cx - 126, 306, 252, 46)
        nvgFillColor(vg, nvgRGBA(108, 52, 28, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - 130, 352, 260, 44, 18)
        nvgFillColor(vg, nvgRGBA(226, 150, 62, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "招牌汉堡", cx, 106, {
            size = 62, spacing = 6, color = nvgRGBA(255, 240, 210, 255),
        })
        DecalAtlas.Text(vg, "现 点 现 做", cx, 472, {
            size = 36, spacing = 4, color = nvgRGBA(255, 226, 176, 255),
        })
    end)

    -- 小红底金字「营业中」霓虹
    atlas:Add("business", 420, 140, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 8, 8, w - 16, h - 16, 16)
        nvgFillColor(vg, nvgRGBA(168, 32, 30, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "营业中", w / 2, h / 2 + 2, {
            size = 76, spacing = 8, color = nvgRGBA(255, 214, 120, 255),
        })
    end)

    -- 东墙彩绘 LOGO（透明底，贴在白墙上）
    atlas:Add("ext_logo", 720, 260, function(vg, w, h)
        DecalAtlas.Text(vg, "烧烤", w * 0.30, 108, {
            size = 150, spacing = 10, color = nvgRGBA(28, 32, 40, 255),
        })
        nvgBeginPath(vg)
        nvgRoundedRect(vg, w * 0.54, 44, 8, 128, 4)
        nvgFillColor(vg, nvgRGBA(232, 160, 36, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "酒馆", w * 0.60, 84, {
            size = 62, spacing = 8, align = NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, color = nvgRGBA(232, 160, 36, 255),
        })
        DecalAtlas.Text(vg, "BBQ  TAVERN  ·  SINCE  2026", w * 0.60, 146, {
            size = 24, spacing = 4, align = NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, color = nvgRGBA(44, 48, 56, 255),
        })
        nvgBeginPath(vg)
        nvgRect(vg, w * 0.06, 216, w * 0.88, 8)
        nvgFillColor(vg, nvgRGBA(28, 32, 40, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, w * 0.06, 236, w * 0.44, 6)
        nvgFillColor(vg, nvgRGBA(232, 160, 36, 255))
        nvgFill(vg)
    end)

    -- 门口菜单立牌海报
    atlas:Add("ext_board", 384, 520, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 18)
        nvgFillColor(vg, nvgRGBA(22, 25, 32, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 14, 14, w - 28, h - 28, 12)
        nvgStrokeColor(vg, nvgRGBA(232, 160, 36, 190))
        nvgStrokeWidth(vg, 4)
        nvgStroke(vg)

        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, 104)
        nvgFillColor(vg, nvgRGBA(232, 160, 36, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "今日推荐", w / 2, 44, {
            size = 50, spacing = 6, color = nvgRGBA(24, 26, 32, 255),
        })
        DecalAtlas.Text(vg, "TODAY'S  SPECIAL", w / 2, 84, {
            size = 18, spacing = 4, color = nvgRGBA(46, 40, 26, 255),
        })

        local items = {
            { "招牌牛肉饭", "22" },
            { "番茄滑蛋饭", "18" },
            { "手打牛肉丸", "20" },
            { "老卤猪脚饭", "24" },
            { "例汤 / 饮品", "6" },
        }
        for i, item in ipairs(items) do
            local y = 160 + (i - 1) * 62
            DecalAtlas.Text(vg, item[1], 34, y, {
                size = 30, align = NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, color = nvgRGBA(240, 238, 230, 255),
            })
            DecalAtlas.Text(vg, "¥" .. item[2], w - 34, y, {
                size = 34, align = NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE, color = nvgRGBA(240, 170, 48, 255),
            })
            nvgBeginPath(vg)
            nvgRect(vg, 34, y + 28, w - 68, 2)
            nvgFillColor(vg, nvgRGBA(70, 76, 88, 200))
            nvgFill(vg)
        end

        DecalAtlas.Text(vg, "现点现做 · 烧烤酒馆", w / 2, h - 38, {
            size = 20, spacing = 2, color = nvgRGBA(170, 176, 188, 255),
        })
    end)

    -- 员工通道门牌
    atlas:Add("ext_staff", 400, 120, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 10)
        nvgFillColor(vg, nvgRGBA(24, 27, 34, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 6, 6, w - 12, h - 12, 6)
        nvgStrokeColor(vg, nvgRGBA(232, 160, 36, 220))
        nvgStrokeWidth(vg, 3)
        nvgStroke(vg)
        DecalAtlas.Text(vg, "员工通道", w / 2, 48, {
            size = 44, spacing = 6, color = nvgRGBA(244, 242, 236, 255),
        })
        DecalAtlas.Text(vg, "STAFF  ONLY", w / 2, 90, {
            size = 20, spacing = 5, color = nvgRGBA(232, 168, 52, 255),
        })
    end)

    -- 小号营业霓虹（侧门/橱窗用）
    atlas:Add("ext_neon", 256, 128, function(vg, w, h)
        for i = 0, 3 do
            local size = 62 - i * 4
            local alpha = (i == 3) and 255 or (60 + i * 50)
            DecalAtlas.Text(vg, "OPEN", w / 2, h / 2, {
                size = size, spacing = 8, color = nvgRGBA(255, 96, 74, alpha),
            })
        end
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 14, 14, w - 28, h - 28, 16)
        nvgStrokeColor(vg, nvgRGBA(255, 96, 74, 200))
        nvgStrokeWidth(vg, 4)
        nvgStroke(vg)
    end)

    -- 日本路面字「止まれ」：透明底白色粗字，用共享材质贴在沥青路面上（alpha scissor）
    atlas:Add("tomare", 1024, 280, function(vg, w, h)
        nvgFontFace(vg, "bold")
        nvgTextAlign(vg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
        nvgFontSize(vg, 220)
        nvgFillColor(vg, nvgRGBA(244, 244, 240, 255))
        nvgText(vg, w / 2, h / 2 - 6, "止まれ", nil)
    end, { distress = 0.12, roughness = 0.55, metallic = 0.0, seed = 3 })

    -- 日式街道路牌「さくら通り」：蓝底白字
    atlas:Add("streetSign", 512, 340, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 18)
        nvgFillColor(vg, nvgRGBA(22, 74, 158, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 12, 12, w - 24, h - 24, 12)
        nvgStrokeColor(vg, nvgRGBA(238, 242, 248, 255))
        nvgStrokeWidth(vg, 6)
        nvgStroke(vg)
        DecalAtlas.Text(vg, "さくら通り", w / 2, h * 0.42, {
            size = 84, spacing = 2, color = nvgRGBA(244, 246, 250, 255),
        })
        DecalAtlas.Text(vg, "SAKURA DORI", w / 2, h * 0.78, {
            size = 34, spacing = 6, color = nvgRGBA(214, 224, 240, 255),
        })
    end)

    atlas:Bake()
    return atlas
end

--- 把贴花贴到某个面上。normal 指向贴花正面朝外的方向。
---@param parent Node
---@param atlas DecalAtlas
---@param name string
---@param height number 贴花高度（米）
---@param position Vector3
---@param normal Vector3 正面朝向
---@param options? DecalAtlasMaterialOptions
---@return Node
function Decals.Place(parent, atlas, name, height, position, normal, options)
    local node = parent:CreateChild("Decal_" .. name)
    node.position = position

    local geometry = atlas:Plane(name, height)
    if normal.x > 0.5 or normal.x < -0.5 or normal.y > 0.5 or normal.y < -0.5 then
        geometry:ApplyQuaternion(Quaternion(Vector3(0, 0, -1), normal))
    elseif normal.z > 0.5 then
        geometry:ApplyQuaternion(Quaternion(180, Vector3.UP))
    end

    local model = node:CreateComponent("StaticModel")
    model.model = geometry:ToModel()
    model.material = atlas:CreateMaterial(name, options)
    model.castShadows = false
    return node
end

return Decals
