-- 独立夜间烧烤酒吧场景：参考图的砖面、红雨棚、玻璃店面与冷暖光。
-- 以 1.75 m 成人尺度建模，室内深约 12.5 m，含后吧台、炭火烤炉与圆桌客席。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

---@type Scene
local scene_
---@type Node
local cameraNode_
---@type table<string, Material>
local materials_ = {}
local yaw_ = 0.0
local pitch_ = 0.0
local touchLookId_ = -1
local MOVE_SPEED = 5.0
local FAST_MOVE_SPEED = 10.0
local LOOK_SENSITIVITY = 0.11

local HUMAN_HEIGHT = 1.75
local FLOOR_Y = 0.57
local FACADE_Z = 3.05
local FRONT_WALL_Z = FACADE_Z + 0.30
local ROOM_FRONT_Z = FACADE_Z - 0.36
local REAR_Z = -9.80
local REAR_WALL_Z = REAR_Z - 0.22
local ROOM_DEPTH = ROOM_FRONT_Z - REAR_Z
local ROOM_CENTER_Z = (ROOM_FRONT_Z + REAR_Z) * 0.5
local BUILDING_BACK_Z = REAR_WALL_Z - 0.22
local BUILDING_CENTER_Z = (FACADE_Z + BUILDING_BACK_Z) * 0.5
local BUILDING_DEPTH = FACADE_Z - BUILDING_BACK_Z
local ROOM_CEILING = 6.15
local ROOF_Y = 6.4
local DOOR_HEIGHT = HUMAN_HEIGHT * 1.38
local DOOR_SILL_Y = FLOOR_Y
local DOOR_CENTER_Y = DOOR_SILL_Y + DOOR_HEIGHT * 0.5
local WINDOW_SILL_Y = 1.02
local WINDOW_HEAD_Y = 3.02
-- 店内布局行（由后至前）：酒柜、吧台、吧凳、烤炉、两排圆桌客席。
local SHELF_Z = REAR_Z + 0.50
local BAR_Z = REAR_Z + 1.65
local STOOL_Z = BAR_Z + 1.10
local GRILL_ROW_Z = REAR_Z + 4.20
local GUEST_ROW_A_Z = REAR_Z + 7.20
local GUEST_ROW_B_Z = ROOM_FRONT_Z - 1.60

local COLORS = {
    mortar = Color(0.075, 0.055, 0.082, 1.0),
    brickA = Color(0.22, 0.075, 0.085, 1.0),
    brickB = Color(0.29, 0.09, 0.10, 1.0),
    brickC = Color(0.17, 0.065, 0.085, 1.0),
    base = Color(0.11, 0.12, 0.17, 1.0),
    frame = Color(0.035, 0.045, 0.07, 1.0),
    red = Color(0.60, 0.075, 0.095, 1.0),
    redGlow = Color(1.0, 0.16, 0.055, 1.0),
    wood = Color(0.34, 0.16, 0.09, 1.0),
    woodLight = Color(0.62, 0.34, 0.13, 1.0),
    woodCherry = Color(0.30, 0.10, 0.055, 1.0),
    interior = Color(0.36, 0.22, 0.15, 1.0),
    pavement = Color(0.095, 0.12, 0.18, 1.0),
    puddle = Color(0.045, 0.105, 0.19, 1.0),
    warmGlow = Color(1.0, 0.49, 0.14, 1.0),
}

local function CreateMaterial(name, color, roughness, metallic, emissive, transparent)
    local material = Material:new()
    local technique = transparent
        and "Techniques/PBR/PBRNoTextureAlpha.xml"
        or "Techniques/PBR/PBRNoTexture.xml"
    material:SetTechnique(0, cache:GetResource("Technique", technique))
    material:SetShaderParameter("MatDiffColor", Variant(color))
    material:SetShaderParameter("MatSpecColor", Variant(Color(0.42, 0.42, 0.48, 1.0)))
    material:SetShaderParameter("Metallic", Variant(metallic or 0.0))
    material:SetShaderParameter("Roughness", Variant(roughness or 0.65))
    if emissive ~= nil then
        material:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    materials_[name] = material
    return material
end

local function CreateMaterials()
    CreateMaterial("mortar", COLORS.mortar, 0.91)
    CreateMaterial("brickA", COLORS.brickA, 0.86)
    CreateMaterial("brickB", COLORS.brickB, 0.83)
    CreateMaterial("brickC", COLORS.brickC, 0.90)
    CreateMaterial("base", COLORS.base, 0.72)
    CreateMaterial("frame", COLORS.frame, 0.36, 0.55)
    CreateMaterial("red", COLORS.red, 0.56, 0.0, Color(0.12, 0.012, 0.008, 1.0))
    CreateMaterial("redGlow", COLORS.redGlow, 0.35, 0.0, Color(2.2, 0.11, 0.025, 1.0))
    CreateMaterial("wood", COLORS.wood, 0.72)
    CreateMaterial("woodLight", COLORS.woodLight, 0.54)
    CreateMaterial("woodCherry", COLORS.woodCherry, 0.37)
    CreateMaterial("interior", COLORS.interior, 0.80)
    CreateMaterial("barBase", Color(0.15, 0.075, 0.055, 1.0), 0.56)
    CreateMaterial("counterTop", Color(0.19, 0.21, 0.24, 1.0), 0.29, 0.12)
    CreateMaterial("grillBody", Color(0.075, 0.065, 0.065, 1.0), 0.38, 0.62)
    CreateMaterial("grillEmber", Color(0.20, 0.045, 0.016, 1.0), 0.70, 0.0,
        Color(2.5, 0.25, 0.035, 1.0))
    CreateMaterial("foodMeat", Color(0.40, 0.105, 0.045, 1.0), 0.56)
    CreateMaterial("foodSkewer", Color(0.73, 0.58, 0.36, 1.0), 0.52)
    CreateMaterial("signSkewer", Color(0.81, 0.37, 0.10, 1.0), 0.40, 0.0,
        Color(0.65, 0.13, 0.02, 1.0))
    CreateMaterial("signMeat", Color(0.22, 0.055, 0.028, 1.0), 0.52)
    CreateMaterial("bottleGreen", Color(0.10, 0.28, 0.17, 1.0), 0.24, 0.04)
    CreateMaterial("bottleAmber", Color(0.57, 0.25, 0.055, 1.0), 0.26, 0.04)
    CreateMaterial("glass", Color(0.52, 0.72, 0.82, 0.16), 0.13, 0.14, nil, true)
    CreateMaterial("pavement", COLORS.pavement, 0.27, 0.08)
    CreateMaterial("puddle", COLORS.puddle, 0.12, 0.16)
    CreateMaterial("warmGlow", COLORS.warmGlow, 0.32, 0.0, Color(2.6, 1.05, 0.23, 1.0))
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

local function AttachBuilder(name, builder)
    local node = scene_:CreateChild(name)
    PropBuilder.Attach(node, builder:Build(), materials_)
    return node
end

local function AddSideBrickwork(builder, x)
    local y = FLOOR_Y + 0.10
    local row = 0
    while y < ROOF_Y - 0.20 do
        local z = BUILDING_BACK_Z + 0.08 + (row % 2) * 0.27
        while z < FACADE_Z - 0.16 do
            local endZ = math.min(z + 0.48, FACADE_Z - 0.08)
            if endZ - z > 0.16 then
                local choice = (row + math.floor((z + 12.0) * 2.0)) % 3
                local mat = choice == 0 and "brickA" or (choice == 1 and "brickB" or "brickC")
                AddBox(builder, mat, x, y, (z + endZ) * 0.5, 0.07, 0.20, endZ - z)
            end
            z = z + 0.54
        end
        row = row + 1
        y = y + 0.265
    end
end

local function AddFrontBrickwork(builder, faceZ, minY)
    local y = minY
    local row = 0
    while y < ROOF_Y - 0.18 do
        local x = -6.23 - (row % 2) * 0.30
        while x < 6.23 do
            local left = math.max(x, -6.23)
            local right = math.min(x + 0.56, 6.23)
            if right - left > 0.18 then
                local choice = (row + math.floor((x + 7.0) * 3.0)) % 3
                local mat = choice == 0 and "brickA" or (choice == 1 and "brickB" or "brickC")
                AddBox(builder, mat, (left + right) * 0.5, y, faceZ,
                    right - left, 0.19, 0.065)
            end
            x = x + 0.61
        end
        row = row + 1
        y = y + 0.265
    end
end

local function AddSkewerSign(builder)
    AddBox(builder, "signSkewer", 4.55, 5.62, FACADE_Z + 0.90, 0.045, 0.78, 0.07)
    for i = 1, 4 do
        AddGeometry(builder, "foodMeat", SphereGeometry(1.0, 12, 8)
            :Scale(0.27, 0.095, 0.20)
            :Translate(4.38 + (i % 2) * 0.26, 5.46 + i * 0.085, FACADE_Z + 0.93))
    end
    AddBox(builder, "signMeat", 4.55, 5.38, FACADE_Z + 0.91, 1.36, 0.055, 0.26)
end

local function CreateArchitecture()
    local shell = PropBuilder.new()
    local facade = PropBuilder.new()
    local glass = PropBuilder.new()

    -- 室内约 12.5 m 深、11.8 m 宽；墙、地台和屋面共享同一进深边界。
    AddBox(shell, "pavement", 0.0, -0.20, 0.0, 24.0, 0.36, 30.0)
    AddBox(shell, "base", 0.0, FLOOR_Y - 0.25, BUILDING_CENTER_Z,
        13.55, 0.50, BUILDING_DEPTH)
    AddBox(shell, "mortar", 0.0, ROOM_CEILING * 0.5, REAR_WALL_Z,
        13.05, ROOM_CEILING, 0.44)
    AddBox(shell, "mortar", -6.34, ROOM_CEILING * 0.5, BUILDING_CENTER_Z,
        0.48, ROOM_CEILING, BUILDING_DEPTH)
    AddBox(shell, "mortar", 6.34, ROOM_CEILING * 0.5, BUILDING_CENTER_Z,
        0.48, ROOM_CEILING, BUILDING_DEPTH)
    AddBox(shell, "base", 0.0, ROOF_Y - 0.12, BUILDING_CENTER_Z,
        13.45, 0.24, BUILDING_DEPTH + 0.44)
    AddSideBrickwork(shell, 6.555)
    AddSideBrickwork(shell, -6.555)

    for _, x in ipairs({ -4.70, 4.70 }) do
        for i = 0, 2 do
            AddBox(shell, "base", x, 0.06 + i * 0.16, 5.57 - i * 0.82,
                4.15, 0.16, 0.82)
        end
        AddBox(shell, "base", x, FLOOR_Y - 0.07, 3.23, 4.15, 0.14, 0.58)
    end
    AddBox(shell, "base", 0.0, FLOOR_Y - 0.12, ROOM_FRONT_Z - 0.35,
        11.8, 0.24, 0.72)

    -- 前立面开玻璃窗与双开门洞，厚砖墙分别落在窗下、门侧和门楣。
    for _, x in ipairs({ -4.55, 4.55 }) do
        AddBox(facade, "mortar", x, (FLOOR_Y + WINDOW_SILL_Y) * 0.5,
            FACADE_Z + 0.30, 3.55, WINDOW_SILL_Y - FLOOR_Y, 0.72)
    end
    for _, x in ipairs({ -1.28, 1.28 }) do
        AddBox(facade, "mortar", x, DOOR_CENTER_Y, FACADE_Z + 0.30,
            0.40, DOOR_HEIGHT, 0.72)
    end
    AddBox(facade, "mortar", 0.0, (DOOR_SILL_Y + DOOR_HEIGHT + ROOM_CEILING) * 0.5,
        FACADE_Z + 0.30, 12.45, ROOM_CEILING - DOOR_SILL_Y - DOOR_HEIGHT, 0.72)
    AddFrontBrickwork(facade, FACADE_Z + 0.30, 4.50)

    for _, x in ipairs({ -5.75, -3.35, -1.28, 0.0, 1.28, 3.35, 5.75 }) do
        AddBox(facade, "frame", x, DOOR_CENTER_Y, FACADE_Z + 0.39,
            0.09, DOOR_HEIGHT, 0.16)
    end
    AddBox(facade, "frame", 0.0, FLOOR_Y + 0.035, FACADE_Z + 0.39,
        11.5, 0.07, 0.16)
    AddBox(facade, "frame", 0.0, DOOR_SILL_Y + DOOR_HEIGHT + 0.03,
        FACADE_Z + 0.39, 11.5, 0.08, 0.16)
    for _, x in ipairs({ -0.18, 0.18 }) do
        AddBox(facade, "woodLight", x, FLOOR_Y + 0.98, FACADE_Z + 0.49,
            0.055, 0.48, 0.06)
    end
    AddBox(glass, "glass", -4.55, (WINDOW_SILL_Y + WINDOW_HEAD_Y) * 0.5,
        FACADE_Z + 0.405, 3.42, WINDOW_HEAD_Y - WINDOW_SILL_Y, 0.035, nil, false)
    AddBox(glass, "glass", 4.55, (WINDOW_SILL_Y + WINDOW_HEAD_Y) * 0.5,
        FACADE_Z + 0.405, 3.42, WINDOW_HEAD_Y - WINDOW_SILL_Y, 0.035, nil, false)
    for _, x in ipairs({ -0.56, 0.56 }) do
        AddBox(glass, "glass", x, DOOR_CENTER_Y, FACADE_Z + 0.405,
            1.05, DOOR_HEIGHT - 0.06, 0.035, nil, false)
    end

    -- 无字红灯箱右侧放肉串徽记，不添加数字。
    AddBox(facade, "frame", -1.32, 5.38, FACADE_Z + 0.64, 8.58, 1.47, 0.22)
    AddBox(facade, "red", -1.32, 5.38, FACADE_Z + 0.78, 8.36, 1.25, 0.09)
    AddBox(facade, "frame", -1.32, 4.64, FACADE_Z + 0.70, 8.58, 0.06, 0.12)
    AddBox(facade, "redGlow", 0.0, 4.46, FACADE_Z + 0.84, 13.12, 0.075, 0.09)
    AddSkewerSign(facade)

    -- 红布雨棚有厚度、坡面与分色垂边。
    facade:Push(Vector3(0.0, 3.92, FACADE_Z + 0.78), Quaternion(15.0, Vector3.RIGHT))
    AddBox(facade, "red", 0.0, 0.0, 0.0, 13.72, 0.24, 1.86)
    for i = 1, 16 do
        local x = -6.43 + (i - 0.5) * 0.805
        AddBox(facade, i % 2 == 0 and "brickB" or "red", x, 0.132, 0.0,
            0.78, 0.045, 1.81)
    end
    AddBox(facade, "red", 0.0, -0.15, 0.89, 13.72, 0.31, 0.10)
    for i = 1, 16 do
        local x = -6.43 + (i - 0.5) * 0.805
        AddBox(facade, i % 2 == 0 and "brickB" or "red", x, -0.15, 0.951,
            0.78, 0.29, 0.045)
    end
    facade:Pop()
    for _, x in ipairs({ -4.8, -1.7, 1.7, 4.8 }) do
        AddBox(facade, "warmGlow", x, 3.62, FACADE_Z + 1.10, 0.42, 0.055, 0.26)
    end
    for i = 1, 5 do
        local x = -5.6 + i * 2.15
        local z = 4.55 + (i % 2) * 1.16
        AddGeometry(shell, "puddle", SphereGeometry(1.0, 16, 8):Scale(0.78, 0.018, 0.31)
            :Translate(x, 0.105, z), nil, false)
    end

    AttachBuilder("HouseExterior", shell)
    AttachBuilder("StorefrontFacade", facade)
    AttachBuilder("StorefrontGlass", glass)
end

local function AddRoundChair(builder, x, z, backX, backZ)
    local seatY = FLOOR_Y + 0.46
    AddGeometry(builder, "woodCherry", CylinderGeometry(0.28, 0.28, 0.09, 24)
        :Translate(x, seatY, z))
    for _, dx in ipairs({ -0.18, 0.18 }) do
        for _, dz in ipairs({ -0.18, 0.18 }) do
            AddBox(builder, "frame", x + dx, FLOOR_Y + 0.20, z + dz,
                0.05, 0.40, 0.05)
        end
    end
    AddBox(builder, "woodLight", x + backX * 0.18, seatY + 0.39, z + backZ * 0.18,
        0.46, 0.65, 0.065)
end

local function AddRoundTableSetting(builder, x, z)
    AddGeometry(builder, "woodCherry", CylinderGeometry(0.72, 0.72, 0.11, 32)
        :Translate(x, FLOOR_Y + 0.70, z))
    AddGeometry(builder, "wood", CylinderGeometry(0.68, 0.68, 0.035, 32)
        :Translate(x, FLOOR_Y + 0.7725, z))
    AddGeometry(builder, "barBase", CylinderGeometry(0.18, 0.22, 0.64, 20)
        :Translate(x, FLOOR_Y + 0.36, z))
    AddGeometry(builder, "frame", CylinderGeometry(0.39, 0.39, 0.07, 24)
        :Translate(x, FLOOR_Y + 0.035, z))
    local d = 1.12
    AddRoundChair(builder, x - d, z, -1.0, 0.0)
    AddRoundChair(builder, x + d, z, 1.0, 0.0)
    AddRoundChair(builder, x, z - d, 0.0, -1.0)
    AddRoundChair(builder, x, z + d, 0.0, 1.0)
    AddGeometry(builder, "frame", CylinderGeometry(0.13, 0.13, 0.025, 20)
        :Translate(x - 0.22, FLOOR_Y + 0.84, z - 0.12))
    AddBox(builder, "foodMeat", x + 0.24, FLOOR_Y + 0.845, z - 0.12, 0.48, 0.04, 0.18)
    -- 桌上小炭炉剪影：烤串店的灵魂。
    AddGeometry(builder, "grillEmber", CylinderGeometry(0.16, 0.16, 0.05, 16)
        :Translate(x + 0.02, FLOOR_Y + 0.83, z + 0.24), nil, false)
    AddGeometry(builder, "frame", CylinderGeometry(0.19, 0.19, 0.10, 16)
        :Translate(x + 0.02, FLOOR_Y + 0.775, z + 0.24), nil, false)
end

local function AddBarCounter(builder, x, z)
    AddBox(builder, "barBase", x, FLOOR_Y + 0.48, z, 1.38, 0.88, 0.78)
    AddBox(builder, "counterTop", x, FLOOR_Y + 0.955, z, 1.52, 0.10, 0.94)
    AddBox(builder, "woodCherry", x, FLOOR_Y + 0.92, z + 0.402, 1.35, 0.06, 0.035, nil, false)
end

local function AddBarStool(builder, x, z)
    AddGeometry(builder, "frame", CylinderGeometry(0.29, 0.29, 0.075, 20)
        :Translate(x, FLOOR_Y + 0.0375, z))
    AddGeometry(builder, "frame", CylinderGeometry(0.06, 0.06, 0.61, 12)
        :Translate(x, FLOOR_Y + 0.39, z))
    AddGeometry(builder, "frame", CylinderGeometry(0.22, 0.22, 0.035, 20)
        :Translate(x, FLOOR_Y + 0.34, z))
    AddGeometry(builder, "frame", CylinderGeometry(0.27, 0.27, 0.10, 20)
        :Translate(x, FLOOR_Y + 0.73, z))
    AddGeometry(builder, "woodCherry", CylinderGeometry(0.245, 0.245, 0.045, 20)
        :Translate(x, FLOOR_Y + 0.8025, z))
    AddBox(builder, "wood", x, FLOOR_Y + 1.04, z + 0.22, 0.42, 0.40, 0.07)
end

local function AddCharcoalGrill(builder, x, z)
    local top = FLOOR_Y + 1.05
    AddBox(builder, "grillBody", x, FLOOR_Y + 0.49, z, 2.35, 0.88, 1.02)
    AddBox(builder, "grillEmber", x, top - 0.06, z, 2.12, 0.08, 0.80)
    AddBox(builder, "frame", x, top, z, 2.26, 0.055, 0.92)
    for i = -5, 5 do
        AddBox(builder, "frame", x + i * 0.19, top + 0.035, z,
            0.035, 0.035, 0.88, nil, false)
    end
    for _, dx in ipairs({ -0.97, -0.32, 0.32, 0.97 }) do
        AddBox(builder, "frame", x + dx, FLOOR_Y + 0.28, z - 0.32, 0.065, 0.56, 0.065)
        AddBox(builder, "frame", x + dx, FLOOR_Y + 0.28, z + 0.32, 0.065, 0.56, 0.065)
    end
    AddBox(builder, "frame", x, FLOOR_Y + 0.10, z, 2.24, 0.06, 0.90)
    for i = -2, 2 do
        local sx = x + i * 0.34
        AddBox(builder, "foodSkewer", sx, top + 0.12, z, 0.026, 0.035, 0.70, nil, false)
        for j = -1, 1 do
            AddGeometry(builder, "foodMeat", SphereGeometry(1.0, 10, 8)
                :Scale(0.13, 0.085, 0.105)
                :Translate(sx, top + 0.14, z + j * 0.20), nil, false)
        end
    end
end

local function AddExhaustHood(builder, x, z)
    AddBox(builder, "grillBody", x, 2.45, z, 3.25, 0.18, 1.40)
    AddBox(builder, "frame", x, 2.63, z, 2.70, 0.20, 0.84)
    AddBox(builder, "grillBody", x, 2.88, z, 0.78, 0.36, 0.78)
    AddBox(builder, "grillBody", x, 3.12, z, 0.68, 0.16, 0.68)
    AddBox(builder, "grillBody", x, 4.75, z, 0.52, 3.18, 0.52)
    AddBox(builder, "grillBody", x, 6.42, z, 0.86, 0.16, 0.86)
end

local function AddPendantLamp(builder, x, y, z)
    AddBox(builder, "frame", x, y + 0.30, z, 0.035, 0.52, 0.035)
    AddGeometry(builder, "woodLight", ConeGeometry(0.34, 0.25, 20):Translate(x, y, z))
    AddBox(builder, "warmGlow", x, y - 0.16, z, 0.25, 0.06, 0.25, nil, false)
end

local function CreateInterior()
    local interior = PropBuilder.new()

    -- 木地板与顶板覆盖整个 12.5 m 进深，内壁衬板统一暖色调。
    AddBox(interior, "wood", 0.0, FLOOR_Y - 0.055, ROOM_CENTER_Z,
        11.85, 0.11, ROOM_DEPTH + 0.20)
    AddBox(interior, "interior", 0.0, ROOM_CEILING - 0.10, ROOM_CENTER_Z,
        11.85, 0.20, ROOM_DEPTH)
    AddBox(interior, "interior", 0.0, (FLOOR_Y + ROOM_CEILING) * 0.5, REAR_Z + 0.10,
        11.85, ROOM_CEILING - FLOOR_Y, 0.20)
    for _, x in ipairs({ -5.85, 5.85 }) do
        AddBox(interior, "interior", x, (FLOOR_Y + ROOM_CEILING) * 0.5, ROOM_CENTER_Z,
            0.20, ROOM_CEILING - FLOOR_Y, ROOM_DEPTH)
    end
    AddBox(interior, "wood", 0.0, ROOM_CEILING - 0.28, REAR_Z + 0.28,
        11.80, 0.12, 0.17)

    -- 后吧酒柜贴后墙：底柜 + 三层暖光层板 + 酒瓶陈列。
    AddBox(interior, "barBase", 0.0, FLOOR_Y + 0.59, SHELF_Z, 9.40, 1.18, 0.24)
    AddBox(interior, "wood", 0.0, FLOOR_Y + 1.25, SHELF_Z + 0.17, 9.62, 0.08, 0.42)
    AddBox(interior, "frame", 0.0, FLOOR_Y + 1.96, SHELF_Z, 9.70, 0.055, 0.32)
    AddBox(interior, "wood", 0.0, FLOOR_Y + 2.00, SHELF_Z + 0.17, 9.82, 0.075, 0.48)
    AddBox(interior, "frame", 0.0, FLOOR_Y + 2.61, SHELF_Z, 9.70, 0.055, 0.32)
    AddBox(interior, "wood", 0.0, FLOOR_Y + 2.65, SHELF_Z + 0.17, 9.82, 0.075, 0.48)
    for _, x in ipairs({ -4.40, -2.20, 0.0, 2.20, 4.40 }) do
        AddBox(interior, "woodLight", x, FLOOR_Y + 1.94, SHELF_Z + 0.10,
            0.045, 1.42, 0.035)
        AddBox(interior, "warmGlow", x, FLOOR_Y + 1.34, SHELF_Z + 0.36,
            0.40, 0.035, 0.035, nil, false)
        AddBox(interior, "warmGlow", x, FLOOR_Y + 2.09, SHELF_Z + 0.36,
            0.40, 0.035, 0.035, nil, false)
        for j = 0, 2 do
            local bottleZ = SHELF_Z + 0.28 + (j % 2) * 0.11
            AddGeometry(interior, j % 2 == 0 and "bottleGreen" or "bottleAmber",
                CylinderGeometry(0.065, 0.075, 0.26 + (j % 2) * 0.06, 10)
                    :Translate(x - 0.56 + j * 0.23, FLOOR_Y + 1.55 + (j % 2) * 0.03, bottleZ),
                nil, false)
            AddGeometry(interior, j % 2 == 0 and "bottleAmber" or "bottleGreen",
                CylinderGeometry(0.06, 0.07, 0.24, 10)
                    :Translate(x - 0.50 + j * 0.25, FLOOR_Y + 2.30, bottleZ),
                nil, false)
        end
    end

    -- 长吧台横跨店后，台面高约 1.0 m，顾客侧排吧凳。
    for i = 0, 6 do
        AddBarCounter(interior, -4.41 + i * 1.47, BAR_Z)
    end
    AddBox(interior, "red", 0.0, FLOOR_Y + 0.30, BAR_Z - 0.42, 10.40, 0.10, 0.05, nil, false)
    for _, x in ipairs({ -3.20, -1.60, 0.0, 1.60, 3.20 }) do
        AddBarStool(interior, x, STOOL_Z)
    end
    AddPendantLamp(interior, -3.00, 3.10, BAR_Z + 0.10)
    AddPendantLamp(interior, 0.0, 3.10, BAR_Z + 0.10)
    AddPendantLamp(interior, 3.00, 3.10, BAR_Z + 0.10)

    -- 开放烤炉区：三组炭火烤炉 + 独立排烟罩穿过屋顶。
    for _, x in ipairs({ -3.60, 0.0, 3.60 }) do
        AddCharcoalGrill(interior, x, GRILL_ROW_Z)
        AddExhaustHood(interior, x, GRILL_ROW_Z)
        AddBox(interior, "warmGlow", x, 2.34, GRILL_ROW_Z + 0.62,
            2.30, 0.05, 0.05, nil, false)
    end
    -- 烤炉旁的备料台与串盘。
    AddBox(interior, "counterTop", -5.10, FLOOR_Y + 0.88, GRILL_ROW_Z, 1.30, 0.09, 0.90)
    AddBox(interior, "barBase", -5.10, FLOOR_Y + 0.42, GRILL_ROW_Z, 1.10, 0.84, 0.70)
    for i = 1, 6 do
        AddBox(interior, "foodSkewer", -5.42 + (i - 0.5) * 0.18, FLOOR_Y + 0.945,
            GRILL_ROW_Z - 0.12, 0.026, 0.030, 0.60, nil, false)
    end

    -- 两排圆桌客席，每桌四椅，桌上带小炭炉。
    for _, z in ipairs({ GUEST_ROW_A_Z, GUEST_ROW_B_Z }) do
        for _, x in ipairs({ -4.20, 0.0, 4.20 }) do
            AddRoundTableSetting(interior, x, z)
            AddPendantLamp(interior, x, 3.30, z)
        end
    end

    AttachBuilder("WarmInterior", interior)
end

local function CreateLightingAndSky()
    local zoneNode = scene_:CreateChild("NightEnvironment")
    local zone = zoneNode:CreateComponent("Zone")
    zone.boundingBox = BoundingBox(-1000.0, 1000.0)
    zone.ambientSource = AMBIENT_COLOR
    zone.ambientColor = Color(0.40, 0.32, 0.25, 1.0)
    zone.ambientIntensity = 0.85
    zone.fogColor = Color(0.07, 0.09, 0.17, 1.0)
    zone.depthFogStart = 40.0
    zone.depthFogEnd = 100.0
    zone.bloomMode = BLOOM_MODE_UE
    zone.bloomUEIntensity = 0.58
    zone.bloomUEThreshold = 1.05
    zone.bloomUESizeScale = 3.2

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
    moonLight.brightness = 0.34
    moonLight.castShadows = true

    local streetFillNode = scene_:CreateChild("BlueStreetFill")
    streetFillNode.position = Vector3(-7.0, 5.5, 1.8)
    local streetFill = streetFillNode:CreateComponent("Light")
    streetFill.lightType = LIGHT_POINT
    streetFill.color = Color(0.24, 0.40, 0.95, 1.0)
    streetFill.brightness = 1.8
    streetFill.range = 15.0
    streetFill.castShadows = false

    ---@param name string
    ---@param pos Vector3
    ---@param color Color
    ---@param brightness number
    ---@param range number
    local function AddPointLight(name, pos, color, brightness, range)
        local node = scene_:CreateChild(name)
        node.position = pos
        local light = node:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = color
        light.brightness = brightness
        light.range = range
        light.castShadows = false
    end

    -- 烤炉上方的炭火暖光，压亮中央通道。
    for i, x in ipairs({ -3.6, 0.0, 3.6 }) do
        AddPointLight("GrillGlow" .. tostring(i),
            Vector3(x, 2.15, GRILL_ROW_Z), Color(1.0, 0.42, 0.13, 1.0), 4.6, 3.2)
    end
    -- 吧台区域暖光。
    AddPointLight("BarGlow", Vector3(0.0, 2.95, BAR_Z + 0.4),
        Color(1.0, 0.50, 0.18, 1.0), 3.6, 3.6)
    -- 后吧酒柜洗墙光。
    AddPointLight("ShelfGlow", Vector3(0.0, FLOOR_Y + 2.0, SHELF_Z + 0.7),
        Color(1.0, 0.55, 0.22, 1.0), 2.8, 2.8)
    -- 每张圆桌一盏吊灯。
    local tableIndex = 0
    for _, z in ipairs({ GUEST_ROW_A_Z, GUEST_ROW_B_Z }) do
        for _, x in ipairs({ -4.2, 0.0, 4.2 }) do
            tableIndex = tableIndex + 1
            AddPointLight("TablePendant" .. tostring(tableIndex),
                Vector3(x, 3.05, z), Color(1.0, 0.50, 0.19, 1.0), 3.8, 3.0)
        end
    end
    -- 雨棚下檐灯。
    for i, x in ipairs({ -4.8, -1.7, 1.7, 4.8 }) do
        AddPointLight("AwningLamp" .. tostring(i),
            Vector3(x, 3.48, FACADE_Z + 1.10), Color(1.0, 0.50, 0.18, 1.0), 3.3, 3.0)
    end
    -- 立面壁灯。
    for i, x in ipairs({ -6.0, 6.0 }) do
        AddPointLight("FacadeSconce" .. tostring(i),
            Vector3(x, 3.28, FACADE_Z + 0.61), Color(1.0, 0.35, 0.10, 1.0), 2.8, 2.8)
    end
end

local function SetupCamera()
    cameraNode_ = scene_:CreateChild("Camera")
    cameraNode_.position = Vector3(-1.60, 5.60, 15.50)
    cameraNode_:LookAt(Vector3(0.0, 2.70, ROOM_CENTER_Z + 1.55))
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
    -- 只跟踪第一个触点，避免双指误触造成视角跳变。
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
    yaw_ = yaw_ + eventData["DX"]:GetInt() * LOOK_SENSITIVITY
    pitch_ = Clamp(pitch_ + eventData["DY"]:GetInt() * LOOK_SENSITIVITY, -72.0, 50.0)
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
        yaw_ = yaw_ + input.mouseMoveX * LOOK_SENSITIVITY
        pitch_ = Clamp(pitch_ - input.mouseMoveY * LOOK_SENSITIVITY, -72.0, 50.0)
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
    graphics.windowTitle = "雨夜烧烤酒吧 · 3D 房屋"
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
    print("[HouseScene] 烧烤酒吧场景已创建：室内约 12.5 m 进深，含吧台/烤炉/圆桌；PC 移动鼠标、手机单指拖动旋转视角。")
end

return HouseScene
