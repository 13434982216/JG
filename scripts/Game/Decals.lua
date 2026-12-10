-- 运行时贴花：门头灯箱、LOGO、菜单、营业霓虹、自助点餐屏
local DecalAtlas = require("urhox-libs/Rendering/DecalAtlas")

local Decals = {}

--- 创建贴花图集并完成绘制
---@return DecalAtlas
function Decals.Create()
    local atlas = DecalAtlas.new({ size = 2048 })

    -- 门头灯箱：黑底白字 + 红色细线
    atlas:Add("sign", 1400, 220, function(vg, w, h)
        DecalAtlas.Text(vg, "清馨快餐店", w / 2, 92, {
            size = 126, maxWidth = w - 140, spacing = 6, color = nvgRGBA(248, 248, 246, 255),
        })
        DecalAtlas.Text(vg, "FAST  FOOD  ·  SINCE  2026", w / 2, 178, {
            size = 40, maxWidth = w - 240, spacing = 6, color = nvgRGBA(214, 214, 210, 255),
        })
        nvgBeginPath(vg)
        nvgRect(vg, w / 2 - 260, 128, 520, 5)
        nvgFillColor(vg, nvgRGBA(214, 48, 36, 255))
        nvgFill(vg)
    end)

    -- 墙面 LOGO
    atlas:Add("logo", 512, 512, function(vg, w, h)
        DecalAtlas.Text(vg, "清馨", w / 2, 232, {
            size = 190, spacing = 18, color = nvgRGBA(246, 246, 244, 255),
        })
        nvgBeginPath(vg)
        nvgRect(vg, 96, 352, w - 192, 14)
        nvgFillColor(vg, nvgRGBA(214, 48, 36, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "FAST FOOD", w / 2, 412, {
            size = 56, spacing = 14, color = nvgRGBA(228, 228, 224, 240),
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

    -- 厨房墙面厨具挂板：用图片表现，避免 3D 小模型不像
    atlas:Add("utensils", 1200, 560, function(vg, w, h)
        local steel = nvgRGBA(82, 86, 92, 255)
        local steelLight = nvgRGBA(146, 150, 156, 255)
        local steelDark = nvgRGBA(52, 55, 60, 255)

        -- 不锈钢冲孔挂板
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 2, 2, w - 4, h - 4, 26)
        nvgFillColor(vg, nvgRGBA(126, 130, 135, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 12, 12, w - 24, h - 24, 20)
        nvgFillColor(vg, nvgRGBA(196, 199, 203, 255))
        nvgFill(vg)

        nvgFillColor(vg, nvgRGBA(170, 174, 179, 255))
        for row = 0, 6 do
            for col = 0, 17 do
                nvgBeginPath(vg)
                nvgCircle(vg, 52 + col * 64, 60 + row * 66, 5)
                nvgFill(vg)
            end
        end

        -- 顶部挂杆
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 44, 46, w - 88, 16, 8)
        nvgFillColor(vg, nvgRGBA(92, 96, 102, 255))
        nvgFill(vg)

        -- 挂钩
        nvgStrokeColor(vg, steelDark)
        nvgStrokeWidth(vg, 5)
        for _, hx in ipairs({ 150, 300, 440, 580, 700, 960 }) do
            nvgBeginPath(vg)
            nvgMoveTo(vg, hx, 62)
            nvgLineTo(vg, hx, 78)
            nvgStroke(vg)
        end

        -- 炒锅
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 142, 70, 16, 170, 8)
        nvgFillColor(vg, steel)
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, 150, 310, 96)
        nvgFillColor(vg, steelDark)
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, 150, 310, 80)
        nvgFillColor(vg, steelLight)
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, 150, 310, 46)
        nvgFillColor(vg, steel)
        nvgFill(vg)

        -- 锅盖
        nvgBeginPath(vg)
        nvgCircle(vg, 300, 300, 84)
        nvgFillColor(vg, steel)
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, 300, 300, 66)
        nvgStrokeColor(vg, steelLight)
        nvgStrokeWidth(vg, 12)
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, 300, 300, 22)
        nvgFillColor(vg, steelDark)
        nvgFill(vg)

        -- 锅铲
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 432, 70, 16, 200, 8)
        nvgFillColor(vg, steel)
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 404, 268, 72, 132, 16)
        nvgFillColor(vg, steelLight)
        nvgFill(vg)
        nvgStrokeColor(vg, steelDark)
        nvgStrokeWidth(vg, 6)
        for i = 0, 2 do
            nvgBeginPath(vg)
            nvgMoveTo(vg, 424 + i * 16, 300)
            nvgLineTo(vg, 424 + i * 16, 368)
            nvgStroke(vg)
        end

        -- 汤勺
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 572, 70, 16, 200, 8)
        nvgFillColor(vg, steel)
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, 580, 326, 64)
        nvgFillColor(vg, steelDark)
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, 580, 326, 50)
        nvgFillColor(vg, steelLight)
        nvgFill(vg)

        -- 打蛋器
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 692, 70, 16, 150, 8)
        nvgFillColor(vg, steel)
        nvgFill(vg)
        nvgStrokeColor(vg, steelDark)
        nvgStrokeWidth(vg, 7)
        nvgBeginPath(vg)
        nvgMoveTo(vg, 690, 214)
        nvgBezierTo(vg, 646, 312, 660, 420, 700, 442)
        nvgBezierTo(vg, 740, 420, 754, 312, 710, 214)
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgMoveTo(vg, 700, 218)
        nvgBezierTo(vg, 676, 318, 680, 412, 700, 446)
        nvgBezierTo(vg, 720, 412, 724, 318, 700, 218)
        nvgStroke(vg)

        -- 漏勺
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 952, 70, 16, 200, 8)
        nvgFillColor(vg, steel)
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, 960, 326, 70)
        nvgFillColor(vg, steelDark)
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, 960, 326, 56)
        nvgFillColor(vg, steelLight)
        nvgFill(vg)
        for i = 0, 2 do
            for j = 0, 2 do
                nvgBeginPath(vg)
                nvgCircle(vg, 936 + i * 24, 302 + j * 24, 6)
                nvgFillColor(vg, steelDark)
                nvgFill(vg)
            end
        end

        -- 磁性刀架 + 三把刀
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 1004, 100, 150, 14, 7)
        nvgFillColor(vg, steelDark)
        nvgFill(vg)
        for i = 0, 2 do
            local kx = 1035 + i * 50
            nvgBeginPath(vg)
            nvgMoveTo(vg, kx - 11, 118)
            nvgLineTo(vg, kx + 11, 118)
            nvgLineTo(vg, kx + 11, 330)
            nvgLineTo(vg, kx, 352)
            nvgLineTo(vg, kx - 11, 330)
            nvgClosePath(vg)
            nvgFillColor(vg, steelLight)
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgRoundedRect(vg, kx - 12, 118, 24, 64, 8)
            nvgFillColor(vg, steel)
            nvgFill(vg)
        end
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

    -- 柔和的蒸汽（径向渐变，避免一粒粒假球）
    atlas:Add("steam", 256, 512, function(vg, w, h)
        ---@type { x: number, y: number, r: number, a: number }[]
        local puffs = {
            { x = 128, y = 440, r = 54, a = 120 },
            { x = 110, y = 372, r = 64, a = 96 },
            { x = 140, y = 300, r = 58, a = 88 },
            { x = 116, y = 228, r = 50, a = 76 },
            { x = 136, y = 158, r = 42, a = 60 },
            { x = 124, y = 92, r = 32, a = 42 },
        }
        for _, p in ipairs(puffs) do
            local grad = nvgRadialGradient(vg, p.x, p.y, 0, p.r,
                nvgRGBA(255, 255, 255, p.a), nvgRGBA(255, 255, 255, 0))
            nvgBeginPath(vg)
            nvgCircle(vg, p.x, p.y, p.r)
            nvgFillPaint(vg, grad)
            nvgFill(vg)
        end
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
