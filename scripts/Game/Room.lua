-- 建筑主体（现代快餐店）：玻璃幕墙、平屋顶、白色墙面、线性灯带
local U = require("Game.Util")
local Decals = require("Game.Decals")

local Room = {}

local HALF_X = 12.0
local HALF_Z = 8.0
local WALL_H = 4.2

--- 现代玻璃窗：玻璃 + 黑色金属边框 + 一根中挺
---@param parent Node
---@param name string
---@param width number
---@param height number
---@param position Vector3
---@param rotation Quaternion|nil
---@param mats GameMaterials
function Room.Window(parent, name, width, height, position, rotation, mats)
    local node = parent:CreateChild(name)
    node.position = position
    if rotation ~= nil then
        node.rotation = rotation
    end

    local glassNode = node:CreateChild("Glass")
    local glassModel = glassNode:CreateComponent("StaticModel")
    glassModel.model = ChamferBoxGeometry(width, height, 0.02, 0.003):ToModel()
    glassModel.material = mats.glass
    glassModel.castShadows = false

    local t = 0.06
    local d = 0.1
    U.Box(node, "FrameTop", Vector3(width, t, d), mats.blackMetal, Vector3(0, height / 2 - t / 2, 0))
    U.Box(node, "FrameBottom", Vector3(width, t, d), mats.blackMetal, Vector3(0, -height / 2 + t / 2, 0))
    U.Box(node, "FrameLeft", Vector3(t, height, d), mats.blackMetal, Vector3(-width / 2 + t / 2, 0, 0))
    U.Box(node, "FrameRight", Vector3(t, height, d), mats.blackMetal, Vector3(width / 2 - t / 2, 0, 0))
    U.Box(node, "FrameMullion", Vector3(0.04, height - 2 * t, 0.06), mats.blackMetal, Vector3(0, 0, 0))
end

--- 一扇玻璃门
---@param parent Node
---@param name string
---@param centerX number
---@param mats GameMaterials
local function GlassDoorPanel(parent, name, centerX, mats)
    local node = parent:CreateChild(name)
    node.position = Vector3(centerX, 1.3, HALF_Z + 0.02)

    local glassNode = node:CreateChild("Glass")
    local glassModel = glassNode:CreateComponent("StaticModel")
    glassModel.model = ChamferBoxGeometry(1.34, 2.46, 0.02, 0.003):ToModel()
    glassModel.material = mats.glass
    glassModel.castShadows = false

    U.Box(node, "Top", Vector3(1.42, 0.09, 0.08), mats.blackMetal, Vector3(0, 1.255, 0))
    U.Box(node, "Bottom", Vector3(1.42, 0.12, 0.08), mats.blackMetal, Vector3(0, -1.19, 0))
    U.Box(node, "Left", Vector3(0.08, 2.55, 0.08), mats.blackMetal, Vector3(-0.67, 0, 0))
    U.Box(node, "Right", Vector3(0.08, 2.55, 0.08), mats.blackMetal, Vector3(0.67, 0, 0))
end

--- 南立面：整面玻璃幕墙 + 双开玻璃门 + 门头灯箱 + 雨棚
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildSouthWall(root, mats, atlas)
    local z = HALF_Z

    -- 落地黑色踢脚
    U.Box(root, "StoreBase", Vector3(24, 0.18, 0.34), mats.blackMetal, Vector3(0, 0.09, z + 0.04))

    -- 两端墙垛
    U.Box(root, "SouthPierL", Vector3(0.6, WALL_H, 0.36), mats.wallWhite, Vector3(-11.7, WALL_H / 2, z))
    U.Box(root, "SouthPierR", Vector3(0.6, WALL_H, 0.36), mats.wallWhite, Vector3(11.7, WALL_H / 2, z))

    -- 幕墙竖挺与玻璃
    ---@type number[]
    local mullions = {}
    for x = -11.5, 11.5, 2.0 do
        mullions[#mullions + 1] = x
        U.Box(root, "Mullion" .. tostring(math.floor(x * 10)), Vector3(0.09, 3.62, 0.16), mats.blackMetal,
            Vector3(x, 2.0, z + 0.02))
    end
    for i = 1, #mullions - 1 do
        local a = mullions[i] or 0
        local b = mullions[i + 1] or 0
        local cx = (a + b) / 2
        if math.abs(cx) > 1.5 then
            U.Box(root, "StoreGlass" .. tostring(i), Vector3(1.9, 3.6, 0.02), mats.glass,
                Vector3(cx, 2.0, z + 0.02), nil, false)
        end
    end

    -- 门区：玻璃门 + 门头横梁 + 上方玻璃
    U.Box(root, "DoorHeader", Vector3(3.2, 0.16, 0.2), mats.blackMetal, Vector3(0, 2.62, z + 0.02))
    U.Box(root, "DoorTransom", Vector3(2.9, 1.1, 0.02), mats.glass, Vector3(0, 3.22, z + 0.02), nil, false)
    GlassDoorPanel(root, "DoorLeft", -0.74, mats)
    GlassDoorPanel(root, "DoorRight", 0.74, mats)
    U.Box(root, "DoorHandleL", Vector3(0.035, 0.5, 0.05), mats.steel, Vector3(-0.13, 1.25, z - 0.04))
    U.Box(root, "DoorHandleR", Vector3(0.035, 0.5, 0.05), mats.steel, Vector3(0.13, 1.25, z - 0.04))

    -- 玻璃顶部的黑色檐口
    U.Box(root, "StoreFascia", Vector3(24.6, 0.5, 0.44), mats.blackMetal, Vector3(0, 4.0, z + 0.02))

    -- 门头灯箱
    U.Box(root, "SignBox", Vector3(7.0, 0.95, 0.2), mats.blackMetal, Vector3(0, 4.22, z + 0.36))
    U.Box(root, "SignLightFront", Vector3(6.8, 0.85, 0.02), mats.signGlow, Vector3(0, 4.22, z + 0.451), nil, false)
    U.Box(root, "SignLightBack", Vector3(6.8, 0.85, 0.02), mats.signGlow, Vector3(0, 4.22, z + 0.249), nil, false)
    Decals.Place(root, atlas, "sign", 0.68, Vector3(0, 4.22, z + 0.467), Vector3(0, 0, 1))
    Decals.Place(root, atlas, "sign", 0.4, Vector3(0, 4.22, z + 0.233), Vector3(0, 0, -1))

    -- 雨棚 + 支撑柱 + 灯带
    U.Box(root, "Canopy", Vector3(7.6, 0.12, 2.0), mats.blackMetal, Vector3(0, 3.5, 9.0))
    U.Box(root, "CanopyPostL", Vector3(0.09, 3.5, 0.09), mats.blackMetal, Vector3(-3.6, 1.75, 9.6))
    U.Box(root, "CanopyPostR", Vector3(0.09, 3.5, 0.09), mats.blackMetal, Vector3(3.6, 1.75, 9.6))
    U.Box(root, "CanopyLight", Vector3(7.2, 0.03, 0.1), mats.whiteGlow, Vector3(0, 3.43, 9.15), nil, false)

    -- 入口台阶
    U.Box(root, "EntranceStep", Vector3(6.4, 0.12, 1.2), mats.plaza, Vector3(0, -0.04, 8.72))

    -- 玻璃上的营业霓虹
    Decals.Place(root, atlas, "open", 0.32, Vector3(-6.0, 2.15, z - 0.015), Vector3(0, 0, -1))
end

--- 西墙：两扇现代玻璃窗
---@param root Node
---@param mats GameMaterials
local function BuildWestWall(root, mats)
    local x = -HALF_X - 0.12
    U.Box(root, "WestSeg1", Vector3(0.24, WALL_H, 2.5), mats.wallWhite, Vector3(x, WALL_H / 2, -6.75))
    U.Box(root, "WestSeg2", Vector3(0.24, WALL_H, 3.0), mats.wallWhite, Vector3(x, WALL_H / 2, 0))
    U.Box(root, "WestSeg3", Vector3(0.24, WALL_H, 2.5), mats.wallWhite, Vector3(x, WALL_H / 2, 6.75))

    U.Box(root, "WestSill1", Vector3(0.24, 0.8, 4), mats.wallWhite, Vector3(x, 0.4, -3.5))
    U.Box(root, "WestHeader1", Vector3(0.24, 1.0, 4), mats.wallWhite, Vector3(x, 3.7, -3.5))
    U.Box(root, "WestSill2", Vector3(0.24, 0.8, 4), mats.wallWhite, Vector3(x, 0.4, 3.5))
    U.Box(root, "WestHeader2", Vector3(0.24, 1.0, 4), mats.wallWhite, Vector3(x, 3.7, 3.5))

    Room.Window(root, "WestWindow1", 4, 2.4, Vector3(-HALF_X, 2.0, -3.5), Quaternion(90, Vector3.UP), mats)
    Room.Window(root, "WestWindow2", 4, 2.4, Vector3(-HALF_X, 2.0, 3.5), Quaternion(90, Vector3.UP), mats)

    U.Box(root, "WestBaseboard", Vector3(0.06, 0.1, 16), mats.blackMetal, Vector3(-HALF_X + 0.04, 0.05, 0))
end

--- 北墙：LOGO + 两块菜单灯箱
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildNorthWall(root, mats, atlas)
    local z = -HALF_Z - 0.12
    U.Box(root, "NorthWall", Vector3(24.48, WALL_H, 0.24), mats.wallWhite, Vector3(0, WALL_H / 2, z))
    U.Box(root, "NorthBaseboard", Vector3(24, 0.1, 0.06), mats.blackMetal, Vector3(0, 0.05, -HALF_Z + 0.04))

    U.Box(root, "LogoPanel", Vector3(1.75, 1.75, 0.08), mats.blackMetal, Vector3(0, 2.95, -HALF_Z + 0.045))
    Decals.Place(root, atlas, "logo", 1.25, Vector3(0, 2.95, -HALF_Z + 0.095), Vector3(0, 0, 1))

    for _, x in ipairs({ -4.8, 4.8 }) do
        U.Box(root, "MenuFrameTop" .. tostring(x), Vector3(2.0, 1.15, 0.06), mats.blackMetal,
            Vector3(x, 2.3, -HALF_Z + 0.05))
        Decals.Place(root, atlas, "menu", 0.95, Vector3(x, 2.3, -HALF_Z + 0.085), Vector3(0, 0, 1))
    end
end

--- 平屋顶、吊顶、灯带、屋顶设备
---@param root Node
---@param mats GameMaterials
local function BuildRoof(root, mats)
    U.Box(root, "Ceiling", Vector3(24.5, 0.12, 16.5), mats.ceiling, Vector3(0, 4.2, 0))
    U.Box(root, "RoofSlab", Vector3(25.4, 0.3, 17.4), mats.roofSlab, Vector3(0, 4.43, 0))

    -- 女儿墙
    U.Box(root, "ParapetS", Vector3(25.4, 0.55, 0.3), mats.wallGrey, Vector3(0, 4.7, 8.55))
    U.Box(root, "ParapetN", Vector3(25.4, 0.55, 0.3), mats.wallGrey, Vector3(0, 4.7, -8.55))
    U.Box(root, "ParapetW", Vector3(0.3, 0.55, 17.4), mats.wallGrey, Vector3(-12.55, 4.7, 0))
    U.Box(root, "ParapetE", Vector3(0.3, 0.55, 17.4), mats.wallGrey, Vector3(12.55, 4.7, 0))

    -- 屋顶空调外机
    for _, p in ipairs({ Vector3(-6, 5.0, -2.0), Vector3(6, 5.0, 3.0) }) do
        U.Box(root, "ACUnit", Vector3(1.4, 0.8, 1.0), mats.wallGrey, p)
        local fan = U.Box(root, "ACFan", Vector3(0.7, 0.05, 0.7), mats.steelDark,
            Vector3(p.x, p.y + 0.42, p.z))
        fan:Rotate(Quaternion(90, Vector3.RIGHT))
    end

    -- 大厅线性灯带
    for _, z in ipairs({ -5.0, -2.0, 1.0, 4.0 }) do
        U.Box(root, "LightBarBody" .. tostring(z), Vector3(20, 0.06, 0.16), mats.blackMetal,
            Vector3(0, 4.08, z), nil, false)
        U.Box(root, "LightBarGlow" .. tostring(z), Vector3(19.7, 0.03, 0.1), mats.whiteGlow,
            Vector3(0, 4.045, z), nil, false)
    end

    -- 厨房灯带
    for _, x in ipairs({ 9.6, 11.0 }) do
        U.Box(root, "KitchenLightBar" .. tostring(x), Vector3(0.16, 0.06, 13), mats.blackMetal,
            Vector3(x, 4.08, 0), nil, false)
        U.Box(root, "KitchenLightGlow" .. tostring(x), Vector3(0.1, 0.03, 12.8), mats.whiteGlow,
            Vector3(x, 4.045, 0), nil, false)
    end
end

--- 外墙与广场
---@param root Node
---@param mats GameMaterials
local function BuildExterior(root, mats)
    U.Box(root, "Plaza", Vector3(46, 0.5, 34), mats.plaza, Vector3(0, -0.35, 0))

    -- 外墙底部深色勒脚
    U.Box(root, "ExteriorBaseS", Vector3(25.0, 0.5, 0.1), mats.wallGrey, Vector3(0, 0.25, 8.26))
    U.Box(root, "ExteriorBaseW", Vector3(0.1, 0.5, 17.0), mats.wallGrey, Vector3(-12.24, 0.25, 0))
    U.Box(root, "ExteriorBaseN", Vector3(25.0, 0.5, 0.1), mats.wallGrey, Vector3(0, 0.25, -8.26))
    U.Box(root, "ExteriorBaseE", Vector3(0.1, 0.5, 17.0), mats.wallGrey, Vector3(12.24, 0.25, 0))
end

--- 搭建建筑主体
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
function Room.Build(root, mats, atlas)
    U.Box(root, "Floor", Vector3(24.6, 0.2, 16.6), mats.floor, Vector3(0, -0.1, 0))

    BuildSouthWall(root, mats, atlas)
    BuildWestWall(root, mats)
    BuildNorthWall(root, mats, atlas)
    U.Box(root, "KitchenBackWall", Vector3(0.24, WALL_H, 16.48), mats.tileWhite, Vector3(HALF_X + 0.12, WALL_H / 2, 0))

    BuildRoof(root, mats)
    BuildExterior(root, mats)
end

return Room
