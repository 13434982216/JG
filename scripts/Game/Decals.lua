-- 运行时贴花：招牌、菜单、价目牌、竖幅、营业牌
local DecalAtlas = require("urhox-libs/Rendering/DecalAtlas")

local Decals = {}

local function GoldColor()
    return nvgRGBA(255, 207, 96, 255)
end

local function CreamColor()
    return nvgRGBA(246, 232, 198, 255)
end

local function DarkRedColor()
    return nvgRGBA(126, 24, 18, 255)
end

--- 创建贴花图集并完成绘制
---@return DecalAtlas
function Decals.Create()
    local atlas = DecalAtlas.new({ size = 2048 })

    -- 门头招牌：金色「444号快餐店」
    atlas:Add("sign", 1024, 220, function(vg, w, h)
        DecalAtlas.Text(vg, "444号快餐店", w / 2 + 5, h / 2 + 7, {
            size = 150, maxWidth = w - 80, spacing = 8, color = nvgRGBA(58, 18, 8, 255),
        })
        DecalAtlas.Text(vg, "444号快餐店", w / 2, h / 2, {
            size = 150, maxWidth = w - 80, spacing = 8, color = nvgRGBA(255, 206, 92, 255),
        })
    end)

    -- 厨房玻璃上方的横幅
    atlas:Add("kitchenBanner", 1400, 180, function(vg, w, h)
        DecalAtlas.Text(vg, "中 华 美 食", w / 2 + 4, h / 2 + 5, {
            size = 118, maxWidth = w - 100, spacing = 18, color = nvgRGBA(60, 18, 8, 255),
        })
        DecalAtlas.Text(vg, "中 华 美 食", w / 2, h / 2, {
            size = 118, maxWidth = w - 100, spacing = 18, color = nvgRGBA(255, 206, 92, 255),
        })
    end)

    -- 今日推荐菜单
    atlas:Add("menu", 760, 440, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 16)
        nvgFillColor(vg, CreamColor())
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgRoundedRect(vg, 10, 10, w - 20, 84, 10)
        nvgFillColor(vg, DarkRedColor())
        nvgFill(vg)

        DecalAtlas.Text(vg, "今日推荐", w / 2, 53, {
            size = 52, spacing = 8, color = GoldColor(),
        })

        local items = {
            { "宫保鸡丁", "18元" },
            { "鱼香肉丝", "16元" },
            { "番茄炒蛋", "14元" },
            { "青椒肉丝", "16元" },
            { "酸辣土豆丝", "12元" },
        }
        local y = 148
        for _, item in ipairs(items) do
            DecalAtlas.Text(vg, item[1], 54, y, {
                size = 38, align = NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE, color = nvgRGBA(60, 40, 20, 255),
            })
            DecalAtlas.Text(vg, item[2], w - 48, y, {
                size = 38, align = NVG_ALIGN_RIGHT | NVG_ALIGN_MIDDLE, color = nvgRGBA(170, 40, 26, 255),
            })
            y = y + 58
        end
    end)

    -- 今日特价小黑板
    atlas:Add("price", 520, 360, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 10)
        nvgFillColor(vg, nvgRGBA(38, 52, 42, 255))
        nvgFill(vg)

        DecalAtlas.Text(vg, "今日特价", w / 2, 52, {
            size = 46, spacing = 6, color = GoldColor(),
        })

        local lines = { "小笼包    8元", "牛肉面   15元", "炒饭     14元", "盖浇饭   16元" }
        local y = 130
        for _, line in ipairs(lines) do
            DecalAtlas.Text(vg, line, w / 2, y, {
                size = 34, color = nvgRGBA(240, 240, 230, 255),
            })
            y = y + 58
        end
    end)

    -- 竖幅「食」
    atlas:Add("banner", 220, 660, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(168, 26, 20, 255))
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgRect(vg, 12, 12, w - 24, h - 24)
        nvgStrokeColor(vg, nvgRGBA(240, 200, 110, 255))
        nvgStrokeWidth(vg, 5)
        nvgStroke(vg)

        DecalAtlas.Text(vg, "食", w / 2, 268, {
            size = 300, color = nvgRGBA(250, 216, 130, 255),
        })
        DecalAtlas.Text(vg, "快 餐", w / 2, 560, {
            size = 54, spacing = 10, color = nvgRGBA(250, 216, 130, 255),
        })
    end)

    -- 营业中
    atlas:Add("open", 380, 120, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 14)
        nvgFillColor(vg, CreamColor())
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 8, 8, w - 16, h - 16, 10)
        nvgStrokeColor(vg, DarkRedColor())
        nvgStrokeWidth(vg, 6)
        nvgStroke(vg)
        DecalAtlas.Text(vg, "营业中", w / 2, h / 2 + 2, {
            size = 54, spacing = 8, color = DarkRedColor(),
        })
    end)

    -- 传菜口标识
    atlas:Add("pass", 360, 100, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, 0, 0, w, h, 10)
        nvgFillColor(vg, DarkRedColor())
        nvgFill(vg)
        DecalAtlas.Text(vg, "传菜口", w / 2, h / 2, {
            size = 52, spacing = 8, color = GoldColor(),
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
---@param position Vector3 世界（或父节点局部）坐标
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
