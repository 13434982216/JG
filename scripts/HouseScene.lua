-- 独立汉堡店夜景：依据用户提供的参考图重新搭建，不引用旧场景。
-- 场景比例、厚墙、砖缝、雨棚、玻璃纵深和暖冷灯光均按真实三维结构制作。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

---@type Scene
local scene_
---@type Node
local cameraNode_
---@type table<string, Material>
local ownedMaterials_ = {}
local yaw_ = 0.0
local pitch_ = 0.0
local touchLookId_ = -1
local MOVE_SPEED = 5.0
local FAST_MOVE_SPEED = 10.0
local MOUSE_SENSITIVITY = 0.11
local HUMAN_REFERENCE_HEIGHT = 1.75
local SHOP_FLOOR_HEIGHT = 0.57
local DOOR_SILL_HEIGHT = SHOP_FLOOR_HEIGHT
local DOOR_HEIGHT = HUMAN_REFERENCE_HEIGHT * 1.38
local DOOR_FRAME_CENTER = DOOR_SILL_HEIGHT + DOOR_HEIGHT * 0.5
local DOOR_GLASS_HEIGHT = DOOR_HEIGHT - 0.075
local DOOR_GLASS_CENTER = DOOR_SILL_HEIGHT + DOOR_GLASS_HEIGHT * 0.5

local COLORS = {
    mortar = Color(0.075, 0.055, 0.082, 1.0),
    brickA = Color(0.22, 0.075, 0.085, 1.0),
    brickB = Color(0.29, 0.09, 0.10, 1.0),
    brickC = Color(0.17, 0.065, 0.085, 1.0),
    base = Color(0.11, 0.12, 0.17, 1.0),
    frame = Color(0.035, 0.045, 0.07, 1.0),
    red = Color(0.60, 0.075, 0.095, 1.0),
    redLight = Color(1.0, 0.16, 0.055, 1.0),
    wood = Color(0.34, 0.16, 0.09, 1.0),
    woodLight = Color(0.62, 0.34, 0.13, 1.0),
    interior = Color(0.38, 0.20, 0.105, 1.0),
    pavement = Color(0.095, 0.12, 0.18, 1.0),
    puddle = Color(0.045, 0.105, 0.19, 1.0),
    warmGlow = Color(1.0, 0.49, 0.14, 1.0),
    lettuce = Color(0.18, 0.55, 0.14, 1.0),
    bun = Color(0.91, 0.48, 0.12, 1.0),
    bunLight = Color(1.0, 0.72, 0.32, 1.0),
}

local function CreateMaterial(name, color, roughness, metallic, emissive, transparent)
    local material = Material:new()
    local techniquePath = transparent
        and "Techniques/PBR/PBRNoTextureAlpha.xml"
        or "Techniques/PBR/PBRNoTexture.xml"
    material:SetTechnique(0, cache:GetResource("Technique", techniquePath))
    material:SetShaderParameter("MatDiffColor", Variant(color))
    material:SetShaderParameter("MatSpecColor", Variant(Color(0.42, 0.42, 0.48, 1.0)))
    material:SetShaderParameter("Metallic", Variant(metallic or 0.0))
    material:SetShaderParameter("Roughness", Variant(roughness or 0.65))
    if emissive ~= nil then
        material:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    ownedMaterials_[name] = material
    return material
end

local function CreateMaterials()
    CreateMaterial("mortar", COLORS.mortar, 0.91)
    CreateMaterial("brickA", COLORS.brickA, 0.86)
    CreateMaterial("brickB", COLORS.brickB, 0.83)
    CreateMaterial("brickC", COLORS.brickC, 0.9)
    CreateMaterial("base", COLORS.base, 0.72)
    CreateMaterial("frame", COLORS.frame, 0.36, 0.55)
    CreateMaterial("red", COLORS.red, 0.56, 0.0, Color(0.12, 0.012, 0.008, 1.0))
    CreateMaterial("redGlow", COLORS.redLight, 0.35, 0.0, Color(2.2, 0.11, 0.025, 1.0))
    CreateMaterial("wood", COLORS.wood, 0.72)
    CreateMaterial("woodLight", COLORS.woodLight, 0.54)
    CreateMaterial("interior", COLORS.interior, 0.9)
    CreateMaterial("barBase", Color(0.15, 0.075, 0.055, 1.0), 0.56)
    CreateMaterial("counterTop", Color(0.19, 0.21, 0.24, 1.0), 0.29, 0.12)
    CreateMaterial("barAccent", Color(0.78, 0.30, 0.075, 1.0), 0.38, 0.0,
        Color(0.28, 0.045, 0.008, 1.0))
    CreateMaterial("bottleGreen", Color(0.10, 0.28, 0.17, 1.0), 0.24, 0.04)
    CreateMaterial("bottleAmber", Color(0.57, 0.25, 0.055, 1.0), 0.26, 0.04)
    CreateMaterial("pavement", COLORS.pavement, 0.27, 0.08)
    CreateMaterial("puddle", COLORS.puddle, 0.12, 0.16)
    CreateMaterial("warmGlow", COLORS.warmGlow, 0.32, 0.0, Color(2.6, 1.05, 0.23, 1.0))
    CreateMaterial("lettuce", COLORS.lettuce, 0.66)
    CreateMaterial("bun", COLORS.bun, 0.72)
    CreateMaterial("bunLight", COLORS.bunLight, 0.62)
    CreateMaterial("patty", Color(0.12, 0.052, 0.028, 1.0), 0.84)
    CreateMaterial("cheese", Color(1.0, 0.65, 0.10, 1.0), 0.55)
    CreateMaterial("glass", Color(0.52, 0.72, 0.82, 0.16), 0.13, 0.14, nil, true)
end

local function AddBox(builder, materialName, x, y, z, width, height, depth, color, castShadows)
    builder:Add(materialName, BoxGeometry(width, height, depth):Translate(x, y, z), {
        color = color or Color.WHITE,
        castShadows = castShadows ~= false,
    })
end

local function AddGeometry(builder, materialName, geometry, color, castShadows)
    builder:Add(materialName, geometry, {
        color = color or Color.WHITE,
        castShadows = castShadows ~= false,
    })
end

local function AttachBuilder(name, builder, parent)
    local node = parent:CreateChild(name)
    PropBuilder.Attach(node, builder:Build(), ownedMaterials_)
    return node
end

local function AddBrickFacade(builder)
    -- 真正的砌块覆盖在深色砂浆墙上，砖块有厚度并错缝排列。
    local row = 0
    local y = 4.48
    while y <= 6.34 do
        local x = -6.23 - (row % 2) * 0.30
        while x < 6.23 do
            local left = math.max(x, -6.23)
            local right = math.min(x + 0.56, 6.23)
            local width = right - left
            if width > 0.18 then
                local pick = (row + math.floor((x + 7.0) * 3.0)) % 3
                local key = pick == 0 and "brickA" or (pick == 1 and "brickB" or "brickC")
                AddBox(builder, key, (left + right) * 0.5, y, 3.23,
                    width, 0.205, 0.065, nil, true)
            end
            x = x + 0.61
        end
        row = row + 1
        y = y + 0.265
    end

    -- 右端外墙也有砖缝，转角处有可见侧面厚度。
    row = 0
    y = 0.66
    while y <= 6.22 do
        local z = -2.46 - (row % 2) * 0.27
        while z < 2.79 do
            local back = math.max(z, -2.46)
            local front = math.min(z + 0.49, 2.79)
            if front - back > 0.16 then
                local pick = (row + math.floor((z + 3.0) * 2.0)) % 3
                local key = pick == 0 and "brickA" or (pick == 1 and "brickB" or "brickC")
                AddBox(builder, key, 6.54, y, (back + front) * 0.5,
                    0.055, 0.205, front - back, nil, true)
            end
            z = z + 0.54
        end
        row = row + 1
        y = y + 0.265
    end
end

local function AddBurgerEmblem(builder)
    -- 浮雕式汉堡图标放在招牌右侧；不写数字或文字。
    AddGeometry(builder, "bun", SphereGeometry(1.0, 20, 12):Scale(0.88, 0.33, 0.24)
        :Translate(4.55, 5.57, 3.49))
    AddBox(builder, "patty", 4.55, 5.28, 3.50, 1.48, 0.17, 0.31)
    AddBox(builder, "lettuce", 4.55, 5.40, 3.51, 1.62, 0.12, 0.33)
    AddBox(builder, "cheese", 4.55, 5.33, 3.53, 1.35, 0.08, 0.35)
    AddGeometry(builder, "bun", SphereGeometry(1.0, 20, 12):Scale(0.78, 0.16, 0.25)
        :Translate(4.55, 5.18, 3.50))

    for i = 1, 7 do
        local x = 4.05 + (i - 1) * 0.17
        local z = 3.70 + ((i % 2) * 0.025)
        AddGeometry(builder, "bunLight", SphereGeometry(1.0, 8, 6):Scale(0.045, 0.027, 0.018)
            :Translate(x, 5.65 + (i % 3) * 0.045, z), nil, false)
    end
end

local function CreateArchitecture()
    local building = PropBuilder.new()

    -- 路面、湿润人行道与建筑基座按房屋本身控制尺寸，保留周边约十余米空间。
    AddBox(building, "pavement", 0.0, -0.20, 0.0, 24.0, 0.36, 24.0)
    -- 人体参照高 1.75 m，室内完成地坪抬高 0.57 m，门洞净高约 2.42 m。
    AddBox(building, "base", 0.0, SHOP_FLOOR_HEIGHT - 0.25, 0.0, 13.55, 0.50, 6.85)
    AddBox(building, "pavement", 0.0, 0.035, 5.68, 15.2, 0.12, 5.45)
    -- 入口踏步升至室内地坪，前三阶各约 16 cm，末级与门槛齐平。
    AddBox(building, "base", 0.0, 0.06, 5.57, 2.60, 0.16, 0.82)
    AddBox(building, "base", 0.0, 0.22, 4.75, 2.60, 0.16, 0.82)
    AddBox(building, "base", 0.0, 0.38, 3.93, 2.60, 0.16, 0.82)
    AddBox(building, "base", 0.0, DOOR_SILL_HEIGHT - 0.07, 3.23, 2.60, 0.14, 0.58)
    AddBox(building, "base", 0.0, DOOR_SILL_HEIGHT - 0.12, 2.85, 11.80, 0.24, 0.72)
    AddBox(building, "base", 0.0, 0.23, 2.88, 13.68, 0.22, 0.38)

    -- 真实的后墙、两侧墙与顶板；店面中间留出门窗开口。
    AddBox(building, "mortar", 0.0, 3.48, -2.93, 13.05, 6.10, 0.44)
    AddBox(building, "mortar", -6.34, 3.47, -0.02, 0.48, 6.08, 5.68)
    AddBox(building, "mortar", 6.34, 3.47, -0.02, 0.48, 6.08, 5.68)
    AddBox(building, "base", 0.0, 6.51, -0.02, 13.45, 0.34, 6.15)

    -- 店面玻璃入口与上方横梁按约 2.4 m 门高控制，适配约 1.7–1.8 m 的成人比例。
    AddBox(building, "mortar", 0.0, 5.49, 2.81, 12.92, 1.69, 0.62)
    AddBox(building, "mortar", -6.01, 2.04, 2.83, 0.77, 2.98, 0.72)
    AddBox(building, "mortar", 6.01, 2.04, 2.83, 0.77, 2.98, 0.72)
    AddBox(building, "mortar", 0.0, DOOR_SILL_HEIGHT + DOOR_HEIGHT + 0.21,
        2.83, 12.50, 0.34, 0.72)
    AddBox(building, "base", 0.0, SHOP_FLOOR_HEIGHT + 0.04, 2.85, 11.80, 0.08, 0.72)
    AddBrickFacade(building)

    -- 大块无字招牌、压边和一条细长暖红色灯带。
    AddBox(building, "frame", -1.32, 5.37, 3.34, 8.55, 1.51, 0.24)
    AddBox(building, "red", -1.32, 5.37, 3.49, 8.30, 1.28, 0.10)
    AddBox(building, "frame", -1.32, 4.62, 3.40, 8.55, 0.065, 0.13)
    AddBox(building, "redGlow", 0.0, 4.46, 3.53, 13.15, 0.075, 0.10)
    AddBurgerEmblem(building)

    -- 金属窗框、约 2.4 m 高玻璃入口与双开门。
    for _, x in ipairs({ -5.67, -3.37, -1.55, 0.0, 1.55, 3.37, 5.67 }) do
        AddBox(building, "frame", x, DOOR_FRAME_CENTER, 3.25, 0.105, DOOR_HEIGHT, 0.18)
    end
    AddBox(building, "frame", 0.0, DOOR_FRAME_CENTER, 3.27, 0.07, DOOR_HEIGHT - 0.04, 0.20)
    AddBox(building, "frame", 0.0, DOOR_SILL_HEIGHT + 0.035, 3.27, 11.65, 0.07, 0.18)
    AddBox(building, "frame", 0.0, DOOR_SILL_HEIGHT + DOOR_HEIGHT + 0.015,
        3.25, 11.65, 0.105, 0.18)

    -- 门把手位于普通成年人顺手高度，使用实体金属竖条。
    local handleHeight = 0.48
    local handleY = DOOR_SILL_HEIGHT + 0.98
    AddBox(building, "woodLight", -0.18, handleY, 3.39, 0.055, handleHeight, 0.065)
    AddBox(building, "woodLight", 0.18, handleY, 3.39, 0.055, handleHeight, 0.065)

    -- 红色布质雨棚具有斜度、厚度、分色布幅和立起的前沿。
    building:Push(Vector3(0.0, 3.91, 4.02), Quaternion(15.0, Vector3.RIGHT))
    AddBox(building, "red", 0.0, 0.0, 0.0, 13.72, 0.24, 1.86)
    for i = 1, 16 do
        local x = -6.43 + (i - 0.5) * 0.805
        local key = i % 2 == 0 and "brickB" or "red"
        AddBox(building, key, x, 0.131, 0.0, 0.78, 0.045, 1.81)
    end
    AddBox(building, "red", 0.0, -0.15, 0.89, 13.72, 0.31, 0.10)
    for i = 1, 16 do
        local x = -6.43 + (i - 0.5) * 0.805
        local key = i % 2 == 0 and "brickB" or "red"
        AddBox(building, key, x, -0.15, 0.951, 0.78, 0.29, 0.045)
    end
    building:Pop()

    -- 可见的门口小灯与檐下灯罩。
    for _, x in ipairs({ -4.8, -1.7, 1.7, 4.8 }) do
        AddBox(building, "warmGlow", x, 3.60, 4.30, 0.42, 0.055, 0.28)
    end
    for _, x in ipairs({ -6.02, 6.02 }) do
        AddBox(building, "frame", x, 3.35, 3.32, 0.32, 0.48, 0.22)
        AddBox(building, "warmGlow", x, 3.34, 3.45, 0.24, 0.31, 0.10)
    end

    -- 低矮铺装接缝和零星浅水，强调雨夜的冷色反光。
    for i = -7, 7 do
        AddBox(building, "base", i * 0.94, 0.103, 5.72, 0.018, 0.012, 5.20, nil, false)
    end
    for i = 1, 5 do
        local x = -5.6 + i * 2.15
        local z = 4.55 + (i % 2) * 1.16
        AddGeometry(building, "puddle", SphereGeometry(1.0, 16, 8):Scale(0.78, 0.018, 0.31)
            :Translate(x, 0.105, z), nil, false)
    end

    AttachBuilder("HouseExterior", building, scene_)

    local glass = PropBuilder.new()
    local panes = {
        { -4.52, 1.95 }, { -2.46, 1.50 }, { -0.78, 1.38 },
        { 0.78, 1.38 }, { 2.46, 1.50 }, { 4.52, 1.95 },
    }
    for _, pane in ipairs(panes) do
        AddBox(glass, "glass", pane[1], DOOR_GLASS_CENTER, 3.285,
            pane[2], DOOR_GLASS_HEIGHT, 0.035, nil, false)
    end
    AttachBuilder("StorefrontGlass", glass, scene_)
end

local function AddTable(builder, x, z)
    -- 桌面离室内地坪约 0.75 m，四条桌腿完整落地。
    AddBox(builder, "wood", x, 1.245, z, 1.00, 0.095, 0.64)
    AddBox(builder, "woodLight", x, 1.3025, z, 1.05, 0.035, 0.68)
    for _, dx in ipairs({ -0.40, 0.40 }) do
        for _, dz in ipairs({ -0.24, 0.24 }) do
            AddBox(builder, "frame", x + dx, 0.88375, z + dz, 0.055, 0.6275, 0.055)
        end
    end
end

local function AddDiningChair(builder, x, z, backDirection)
    local seatY = SHOP_FLOOR_HEIGHT + 0.42
    AddBox(builder, "wood", x, seatY, z, 0.43, 0.09, 0.43)
    for _, dx in ipairs({ -0.16, 0.16 }) do
        for _, dz in ipairs({ -0.15, 0.15 }) do
            AddBox(builder, "frame", x + dx, SHOP_FLOOR_HEIGHT + 0.185, z + dz,
                0.045, 0.37, 0.045)
        end
    end
    local backZ = z + backDirection * 0.19
    AddBox(builder, "woodLight", x, seatY + 0.38, backZ, 0.43, 0.67, 0.075)
end

local function AddBarStool(builder, x, z)
    -- 坐面离室内地坪约 0.75 m，底座和脚踏圈都落在地面上。
    AddGeometry(builder, "frame", CylinderGeometry(0.30, 0.30, 0.075, 16)
        :Translate(x, SHOP_FLOOR_HEIGHT + 0.0375, z))
    AddGeometry(builder, "frame", CylinderGeometry(0.055, 0.055, 0.6125, 12)
        :Translate(x, SHOP_FLOOR_HEIGHT + 0.30625, z))
    AddGeometry(builder, "frame", CylinderGeometry(0.20, 0.20, 0.035, 16)
        :Translate(x, SHOP_FLOOR_HEIGHT + 0.31, z))
    AddGeometry(builder, "frame", CylinderGeometry(0.23, 0.23, 0.10, 16)
        :Translate(x, SHOP_FLOOR_HEIGHT + 0.6625, z))
    AddGeometry(builder, "woodLight", CylinderGeometry(0.21, 0.21, 0.045, 16)
        :Translate(x, SHOP_FLOOR_HEIGHT + 0.73, z))
    -- 靠背位于客人外侧，朝向与吧台相反。
    AddBox(builder, "wood", x, SHOP_FLOOR_HEIGHT + 0.98, z + 0.235, 0.48, 0.43, 0.075)
    AddBox(builder, "woodLight", x, SHOP_FLOOR_HEIGHT + 1.20, z + 0.235, 0.44, 0.045, 0.09)
end

local function CreateInterior()
    local interior = PropBuilder.new()

    -- 店内完成地坪与建筑整体地台一致，顶板下净高约 3.3 m。
    AddBox(interior, "wood", 0.0, SHOP_FLOOR_HEIGHT - 0.055, -0.05, 11.85, 0.11, 5.55)
    AddBox(interior, "interior", 0.0, (SHOP_FLOOR_HEIGHT + 3.89) * 0.5, -2.66,
        11.88, 3.89 - SHOP_FLOOR_HEIGHT, 0.25)
    AddBox(interior, "interior", 0.0, 3.82, -0.03, 11.85, 0.20, 5.35)
    AddBox(interior, "wood", 0.0, 3.48, -2.49, 11.80, 0.12, 0.17)

    -- 酒吧式前台横向靠后墙，台面高约 1.0 m；柜台后留 1.2 m 操作通道。
    AddBox(interior, "barBase", 0.0, 1.015, -0.65, 9.10, 0.89, 0.72)
    AddBox(interior, "counterTop", 0.0, 1.51, -0.65, 9.38, 0.10, 0.91)
    AddBox(interior, "barAccent", 0.0, 1.00, -0.275, 8.68, 0.055, 0.035, nil, false)
    AddBox(interior, "woodLight", 0.0, SHOP_FLOOR_HEIGHT + 0.0275, -0.65,
        9.10, 0.055, 0.76)

    -- 后吧底柜贴地，层板逐层抬高至 2.7 m，保留顶部空间。
    AddBox(interior, "barBase", 0.0, 1.16, -2.43, 9.40, 1.18, 0.22)
    AddBox(interior, "wood", 0.0, 1.82, -2.26, 9.62, 0.10, 0.42)
    AddBox(interior, "woodLight", 0.0, 1.885, -2.24, 9.68, 0.035, 0.44)
    AddBox(interior, "frame", 0.0, 2.54, -2.43, 9.70, 0.055, 0.32)
    AddBox(interior, "wood", 0.0, 2.57, -2.27, 9.82, 0.075, 0.48)
    AddBox(interior, "frame", 0.0, 3.20, -2.43, 9.70, 0.055, 0.32)
    AddBox(interior, "wood", 0.0, 3.23, -2.27, 9.82, 0.075, 0.48)

    -- 后吧的垂直分格、暖光层板和瓶罐陈列。
    for _, x in ipairs({ -4.40, -2.20, 0.0, 2.20, 4.40 }) do
        AddBox(interior, "woodLight", x, 2.51, -2.32, 0.045, 1.42, 0.035)
        AddBox(interior, "warmGlow", x, 1.91, -2.04, 0.40, 0.035, 0.035, nil, false)
        for j = 0, 2 do
            local bottleZ = -2.02 + (j % 2) * 0.11
            AddGeometry(interior, j % 2 == 0 and "bottleGreen" or "bottleAmber",
                CylinderGeometry(0.065, 0.075, 0.26 + (j % 2) * 0.06, 10)
                    :Translate(x - 0.56 + j * 0.23, 2.12 + (j % 2) * 0.03, bottleZ), nil, false)
        end
    end

    -- 吧凳位于顾客侧，坐面约 0.75 m 高，沿吧台等距排列并面向前台。
    for _, x in ipairs({ -3.60, -1.80, 0.0, 1.80, 3.60 }) do
        AddBarStool(interior, x, 0.24)
    end

    -- 靠两侧窗设置小型双人桌，桌面高约 0.75 m；中央入口通道保持畅通。
    for _, x in ipairs({ -4.58, 4.58 }) do
        AddTable(interior, x, 0.82)
        AddDiningChair(interior, x - 0.12, 1.42, 1.0)
        AddDiningChair(interior, x + 0.12, 0.22, -1.0)
    end

    -- 后吧正上方三盏吊灯照亮工作台，吊灯中心离地约 2.6 m。
    for _, x in ipairs({ -3.20, 0.0, 3.20 }) do
        AddBox(interior, "frame", x, 3.30, -0.65, 0.035, 0.46, 0.035)
        AddGeometry(interior, "woodLight", ConeGeometry(0.34, 0.25, 20)
            :Translate(x, 3.05, -0.65))
        AddBox(interior, "warmGlow", x, 2.89, -0.65, 0.25, 0.06, 0.25, nil, false)
    end

    AttachBuilder("WarmInterior", interior, scene_)
end


local function CreateLightingAndSky()
    local zoneNode = scene_:CreateChild("NightEnvironment")
    local zone = zoneNode:CreateComponent("Zone")
    zone.boundingBox = BoundingBox(-1000.0, 1000.0)
    zone.ambientSource = AMBIENT_COLOR
    zone.ambientColor = Color(0.19, 0.20, 0.29, 1.0)
    zone.ambientIntensity = 0.48
    zone.fogColor = Color(0.07, 0.09, 0.17, 1.0)
    zone.depthFogStart = 40.0
    zone.depthFogEnd = 100.0
    zone.bloomMode = BLOOM_MODE_UE
    zone.bloomUEIntensity = 0.48
    zone.bloomUEThreshold = 1.15
    zone.bloomUESizeScale = 3.4

    local sky = scene_:CreateChild("RainyNightSky"):CreateComponent("ProceduralSky")
    sky.skyTopColor = Color(0.025, 0.04, 0.12, 1.0)
    sky.skyHorizonColor = Color(0.115, 0.13, 0.24, 1.0)
    sky.skyCurve = 0.42
    sky.groundHorizonColor = Color(0.075, 0.09, 0.16, 1.0)
    sky.groundBottomColor = Color(0.025, 0.035, 0.075, 1.0)
    sky.groundCurve = 0.72

    local moonNode = scene_:CreateChild("CoolNightFill")
    moonNode.direction = Vector3(-0.35, -1.0, 0.24)
    local moonLight = moonNode:CreateComponent("Light")
    moonLight.lightType = LIGHT_DIRECTIONAL
    moonLight.color = Color(0.40, 0.52, 0.92, 1.0)
    moonLight.brightness = 0.42
    moonLight.castShadows = true

    local streetFillNode = scene_:CreateChild("BlueStreetFill")
    streetFillNode.position = Vector3(-7.0, 5.5, 1.8)
    local streetFill = streetFillNode:CreateComponent("Light")
    streetFill.lightType = LIGHT_POINT
    streetFill.color = Color(0.24, 0.40, 0.95, 1.0)
    streetFill.brightness = 2.0
    streetFill.range = 15.0
    streetFill.castShadows = false

    for i, x in ipairs({ -3.25, 0.0, 3.25 }) do
        local pendant = scene_:CreateChild("PendantLight" .. tostring(i))
        pendant.position = Vector3(x, 2.84, -0.65)
        local light = pendant:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = Color(1.0, 0.47, 0.16, 1.0)
        light.brightness = 5.0
        light.range = 4.5
        light.castShadows = false
    end

    for i, x in ipairs({ -4.8, -1.7, 1.7, 4.8 }) do
        local soffit = scene_:CreateChild("AwningLamp" .. tostring(i))
        soffit.position = Vector3(x, 3.48, 4.27)
        local light = soffit:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = Color(1.0, 0.50, 0.18, 1.0)
        light.brightness = 3.3
        light.range = 3.0
        light.castShadows = false
    end

    for i, x in ipairs({ -6.0, 6.0 }) do
        local sconce = scene_:CreateChild("FacadeSconce" .. tostring(i))
        sconce.position = Vector3(x, 3.28, 3.66)
        local light = sconce:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = Color(1.0, 0.35, 0.10, 1.0)
        light.brightness = 2.8
        light.range = 2.8
        light.castShadows = false
    end
end

local function SetupCamera()
    cameraNode_ = scene_:CreateChild("Camera")
    cameraNode_.position = Vector3(1.15, 5.0, -11.4)
    cameraNode_:LookAt(Vector3(0.0, 3.13, 0.35))
    yaw_ = cameraNode_.rotation:YawAngle()
    pitch_ = cameraNode_.rotation:PitchAngle()
    input.mouseMode = MM_RELATIVE

    local camera = cameraNode_:CreateComponent("Camera")
    camera.nearClip = 0.1
    camera.farClip = 180.0
    camera.fov = 48.0
    renderer:SetViewport(0, Viewport:new(scene_, camera))
end

---@param eventType string
---@param eventData TouchBeginEventData
local function HandleTouchBegin(eventType, eventData)
    -- 相机漫游不叠加触摸按钮；只跟踪第一个触点，避免双指误触造成视角跳变。
    if touchLookId_ < 0 then
        touchLookId_ = eventData["TouchID"]:GetInt()
    end
end

---@param eventType string
---@param eventData TouchMoveEventData
local function HandleTouchMove(eventType, eventData)
    if eventData["TouchID"]:GetInt() ~= touchLookId_ then
        return
    end

    yaw_ = yaw_ + eventData["DX"]:GetInt() * MOUSE_SENSITIVITY
    pitch_ = Clamp(pitch_ + eventData["DY"]:GetInt() * MOUSE_SENSITIVITY, -72.0, 50.0)
    cameraNode_.rotation = Quaternion(pitch_, yaw_, 0.0)
end

---@param eventType string
---@param eventData TouchEndEventData
local function HandleTouchEnd(eventType, eventData)
    if eventData["TouchID"]:GetInt() == touchLookId_ then
        touchLookId_ = -1
    end
end

---@param eventType string
---@param eventData UpdateEventData
local function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    if input.mouseMode == MM_RELATIVE then
        yaw_ = yaw_ + input.mouseMoveX * MOUSE_SENSITIVITY
        pitch_ = Clamp(pitch_ + input.mouseMoveY * MOUSE_SENSITIVITY, -72.0, 50.0)
        cameraNode_.rotation = Quaternion(pitch_, yaw_, 0.0)
    end

    local speed = input:GetKeyDown(KEY_SHIFT) and FAST_MOVE_SPEED or MOVE_SPEED
    if input:GetKeyDown(KEY_W) then
        cameraNode_:Translate(Vector3(0.0, 0.0, 1.0) * speed * dt)
    end
    if input:GetKeyDown(KEY_S) then
        cameraNode_:Translate(Vector3(0.0, 0.0, -1.0) * speed * dt)
    end
    if input:GetKeyDown(KEY_A) then
        cameraNode_:Translate(Vector3(-1.0, 0.0, 0.0) * speed * dt)
    end
    if input:GetKeyDown(KEY_D) then
        cameraNode_:Translate(Vector3(1.0, 0.0, 0.0) * speed * dt)
    end
    if input:GetKeyDown(KEY_E) then
        cameraNode_:Translate(Vector3(0.0, 1.0, 0.0) * speed * dt, TS_WORLD)
    end
    if input:GetKeyDown(KEY_Q) then
        cameraNode_:Translate(Vector3(0.0, -1.0, 0.0) * speed * dt, TS_WORLD)
    end
end

local HouseScene = {}

function HouseScene.Start()
    graphics.windowTitle = "雨夜汉堡店 · 3D 房屋"
    renderer.hdrRendering = true

    scene_ = Scene()
    scene_:CreateComponent("Octree")

    CreateMaterials()
    CreateArchitecture()
    CreateInterior()
    CreateLightingAndSky()
    SetupCamera()

    SubscribeToEvent("Update", HandleUpdate)
    SubscribeToEvent("TouchBegin", HandleTouchBegin)
    SubscribeToEvent("TouchMove", HandleTouchMove)
    SubscribeToEvent("TouchEnd", HandleTouchEnd)
    print("[HouseScene] 独立夜景房屋已创建；PC 移动鼠标、手机单指拖动可旋转视角。")
end

return HouseScene
