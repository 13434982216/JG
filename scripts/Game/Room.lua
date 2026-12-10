-- 建筑主体：地面、墙体、窗格、木梁吊顶、坡屋顶、门头
local U = require("Game.Util")
local Decals = require("Game.Decals")
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local Room = {}

local HALF_X = 12.0
local HALF_Z = 8.0
local WALL_H = 4.5

--- 窗格：木框 + 格栅 + 玻璃（或纸背板）
---@param parent Node
---@param name string
---@param width number
---@param height number
---@param position Vector3
---@param rotation Quaternion|nil
---@param mats GameMaterials
---@param backing? Material 背板材质，nil 表示玻璃
function Room.Lattice(parent, name, width, height, position, rotation, mats, backing)
    local node = parent:CreateChild(name)
    node.position = position
    if rotation ~= nil then
        node.rotation = rotation
    end

    local backingModel = node:CreateChild("Backing")
    local backingStatic = backingModel:CreateComponent("StaticModel")
    backingStatic.model = ChamferBoxGeometry(width, height, 0.02, 0.003):Translate(0, 0, -0.03):ToModel()
    backingStatic.material = backing or mats.glass
    backingStatic.castShadows = false

    local builder = PropBuilder.new()
    local t = 0.07
    local d = 0.07
    builder:Add("wood", ChamferBoxGeometry(width, t, d, 0.006):Translate(0, height / 2 - t / 2, 0))
    builder:Add("wood", ChamferBoxGeometry(width, t, d, 0.006):Translate(0, -height / 2 + t / 2, 0))
    builder:Add("wood", ChamferBoxGeometry(t, height, d, 0.006):Translate(-width / 2 + t / 2, 0, 0))
    builder:Add("wood", ChamferBoxGeometry(t, height, d, 0.006):Translate(width / 2 - t / 2, 0, 0))

    local columns = math.max(2, math.floor(width / 0.9))
    for i = 1, columns - 1 do
        local x = -width / 2 + i * (width / columns)
        builder:Add("wood", ChamferBoxGeometry(0.035, height - 2 * t, 0.05, 0.004):Translate(x, 0, 0))
    end

    local rows = math.max(1, math.floor(height / 0.85))
    for j = 1, rows - 1 do
        local y = -height / 2 + j * (height / rows)
        builder:Add("wood", ChamferBoxGeometry(width - 2 * t, 0.035, 0.05, 0.004):Translate(0, y, 0))
    end

    local prop = builder:Build()
    PropBuilder.Attach(node, prop, { wood = mats.woodDark })
end

--- 南墙：入口门 + 两侧大玻璃窗
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildSouthWall(root, mats, atlas)
    local z = HALF_Z + 0.12
    -- 窗下矮墙
    U.Box(root, "SouthSillL", Vector3(8, 0.95, 0.24), mats.plaster, Vector3(-7, 0.475, z))
    U.Box(root, "SouthSillR", Vector3(8, 0.95, 0.24), mats.plaster, Vector3(7, 0.475, z))
    -- 窗上过梁
    U.Box(root, "SouthHeaderL", Vector3(8, 1.05, 0.24), mats.plaster, Vector3(-7, 3.975, z))
    U.Box(root, "SouthHeaderR", Vector3(8, 1.05, 0.24), mats.plaster, Vector3(7, 3.975, z))
    -- 墙垛
    U.Box(root, "SouthPier1", Vector3(1, WALL_H, 0.24), mats.plaster, Vector3(-11.5, WALL_H / 2, z))
    U.Box(root, "SouthPier2", Vector3(1, WALL_H, 0.24), mats.plaster, Vector3(-2.5, WALL_H / 2, z))
    U.Box(root, "SouthPier3", Vector3(1, WALL_H, 0.24), mats.plaster, Vector3(2.5, WALL_H / 2, z))
    U.Box(root, "SouthPier4", Vector3(1, WALL_H, 0.24), mats.plaster, Vector3(11.5, WALL_H / 2, z))
    -- 门头上方
    U.Box(root, "SouthDoorHeader", Vector3(4, 1.5, 0.24), mats.plaster, Vector3(0, 3.75, z))

    -- 两扇大玻璃窗
    Room.Lattice(root, "SouthWindowL", 8, 2.5, Vector3(-7, 2.2, HALF_Z), nil, mats)
    Room.Lattice(root, "SouthWindowR", 8, 2.5, Vector3(7, 2.2, HALF_Z), nil, mats)

    -- 窗下木裙板
    U.Box(root, "SouthWainscotL", Vector3(8, 0.88, 0.06), mats.woodDark, Vector3(-7, 0.44, HALF_Z - 0.04))
    U.Box(root, "SouthWainscotR", Vector3(8, 0.88, 0.06), mats.woodDark, Vector3(7, 0.44, HALF_Z - 0.04))

    -- 门框
    U.Box(root, "DoorPostL", Vector3(0.18, 3.0, 0.3), mats.woodDark, Vector3(-2, 1.5, HALF_Z + 0.02))
    U.Box(root, "DoorPostR", Vector3(0.18, 3.0, 0.3), mats.woodDark, Vector3(2, 1.5, HALF_Z + 0.02))
    U.Box(root, "DoorLintel", Vector3(4.2, 0.18, 0.3), mats.woodDark, Vector3(0, 3.0, HALF_Z + 0.02))
    U.Box(root, "Threshold", Vector3(4.0, 0.08, 0.34), mats.woodDark, Vector3(0, 0.04, HALF_Z))

    -- 两扇向内打开的木门
    local doorLeft = U.Pivot(root, "DoorLeft", Vector3(-2, 0, HALF_Z - 0.02), Quaternion(72, Vector3.UP))
    U.Box(doorLeft, "DoorPanelL", Vector3(0.94, 2.88, 0.06), mats.woodWarm, Vector3(0.48, 1.44, 0))
    local doorRight = U.Pivot(root, "DoorRight", Vector3(2, 0, HALF_Z - 0.02), Quaternion(-72, Vector3.UP))
    U.Box(doorRight, "DoorPanelR", Vector3(0.94, 2.88, 0.06), mats.woodWarm, Vector3(-0.48, 1.44, 0))

    -- 门头招牌木板
    U.Box(root, "SignBoard", Vector3(7.2, 1.25, 0.16), mats.woodDark, Vector3(0, 3.86, HALF_Z + 0.26))
    U.Box(root, "SignBoardTop", Vector3(7.4, 0.1, 0.24), mats.woodWarm, Vector3(0, 4.5, HALF_Z + 0.26))
    U.Box(root, "SignBoardBottom", Vector3(7.4, 0.1, 0.24), mats.woodWarm, Vector3(0, 3.22, HALF_Z + 0.26))
    Decals.Place(root, atlas, "sign", 0.95, Vector3(0, 3.86, HALF_Z + 0.345), Vector3(0, 0, 1))
    Decals.Place(root, atlas, "sign", 0.6, Vector3(0, 3.86, HALF_Z + 0.173), Vector3(0, 0, -1))
end

--- 西墙：两樘格栅窗
---@param root Node
---@param mats GameMaterials
local function BuildWestWall(root, mats)
    local x = -HALF_X - 0.12
    U.Box(root, "WestSeg1", Vector3(0.24, WALL_H, 1.5), mats.plaster, Vector3(x, WALL_H / 2, -7.25))
    U.Box(root, "WestSeg2", Vector3(0.24, WALL_H, 4.0), mats.plaster, Vector3(x, WALL_H / 2, -0.5))
    U.Box(root, "WestSeg3", Vector3(0.24, WALL_H, 2.5), mats.plaster, Vector3(x, WALL_H / 2, 6.75))

    U.Box(root, "WestSill1", Vector3(0.24, 0.95, 4), mats.plaster, Vector3(x, 0.475, -4.5))
    U.Box(root, "WestHeader1", Vector3(0.24, 1.05, 4), mats.plaster, Vector3(x, 3.975, -4.5))
    U.Box(root, "WestSill2", Vector3(0.24, 0.95, 4), mats.plaster, Vector3(x, 0.475, 3.5))
    U.Box(root, "WestHeader2", Vector3(0.24, 1.05, 4), mats.plaster, Vector3(x, 3.975, 3.5))

    Room.Lattice(root, "WestWindow1", 4, 2.5, Vector3(-HALF_X, 2.2, -4.5), Quaternion(90, Vector3.UP), mats)
    Room.Lattice(root, "WestWindow2", 4, 2.5, Vector3(-HALF_X, 2.2, 3.5), Quaternion(90, Vector3.UP), mats)

    U.Box(root, "WestWainscot", Vector3(0.06, 0.88, 16), mats.woodDark, Vector3(-HALF_X + 0.04, 0.44, 0))
end

--- 北墙 + 两侧假窗格 + 木裙板
---@param root Node
---@param mats GameMaterials
local function BuildNorthWall(root, mats)
    local z = -HALF_Z - 0.12
    U.Box(root, "NorthWall", Vector3(24.48, WALL_H, 0.24), mats.plaster, Vector3(0, WALL_H / 2, z))
    U.Box(root, "NorthWainscot", Vector3(24, 0.88, 0.06), mats.woodDark, Vector3(0, 0.44, -HALF_Z + 0.04))

    Room.Lattice(root, "NorthPanelL", 4, 2.4, Vector3(-7.5, 2.55, -HALF_Z + 0.06), nil, mats, mats.paper)
    Room.Lattice(root, "NorthPanelR", 4, 2.4, Vector3(7.5, 2.55, -HALF_Z + 0.06), nil, mats, mats.paper)
end

--- 东坡屋顶与吊顶
---@param root Node
---@param mats GameMaterials
local function BuildRoof(root, mats)
    U.Box(root, "Ceiling", Vector3(24.4, 0.12, 16.4), mats.woodDark, Vector3(0, 4.5, 0))

    -- 横向木梁
    for i = 0, 7 do
        local z = -7.0 + i * 2.0
        U.Box(root, "BeamX" .. i, Vector3(24.3, 0.3, 0.24), mats.woodDark, Vector3(0, 4.32, z))
    end
    -- 纵向大梁
    U.Box(root, "BeamZ0", Vector3(0.26, 0.3, 16.2), mats.woodDark, Vector3(-6, 4.24, 0))
    U.Box(root, "BeamZ1", Vector3(0.26, 0.3, 16.2), mats.woodDark, Vector3(0, 4.24, 0))
    U.Box(root, "BeamZ2", Vector3(0.26, 0.3, 16.2), mats.woodDark, Vector3(6, 4.24, 0))

    -- 两坡屋顶
    local angle = 15.2
    U.Box(root, "RoofSouth", Vector3(26, 0.16, 9.4), mats.roofTile,
        Vector3(0, 5.775, 4.5), Quaternion(angle, Vector3.RIGHT))
    U.Box(root, "RoofNorth", Vector3(26, 0.16, 9.4), mats.roofTile,
        Vector3(0, 5.775, -4.5), Quaternion(-angle, Vector3.RIGHT))
    U.Box(root, "RoofRidge", Vector3(26.4, 0.34, 0.42), mats.roofTile, Vector3(0, 7.06, 0))

    -- 檐口
    U.Box(root, "EaveSouth", Vector3(26, 0.22, 0.3), mats.woodDark, Vector3(0, 4.5, 9.42))
    U.Box(root, "EaveNorth", Vector3(26, 0.22, 0.3), mats.woodDark, Vector3(0, 4.5, -9.42))
    U.Box(root, "EaveWest", Vector3(0.3, 0.22, 18.6), mats.woodDark, Vector3(-12.9, 4.5, 0))
    U.Box(root, "EaveEast", Vector3(0.3, 0.22, 18.6), mats.woodDark, Vector3(12.9, 4.5, 0))

    -- 山墙三角
    local gableShape = ExtrudeGeometry({
        Vector2(-9.0, 0.0), Vector2(9.0, 0.0), Vector2(0.0, 2.45),
    }, 0.24)
    local gableModel = gableShape:ToModel()
    local gableWest = root:CreateChild("GableWest")
    gableWest.position = Vector3(-HALF_X + 0.06, 4.5, 0)
    gableWest.rotation = Quaternion(90, Vector3.UP)
    local gw = gableWest:CreateComponent("StaticModel")
    gw.model = gableModel
    gw.material = mats.plaster

    local gableEast = root:CreateChild("GableEast")
    gableEast.position = Vector3(HALF_X - 0.06, 4.5, 0)
    gableEast.rotation = Quaternion(90, Vector3.UP)
    local ge = gableEast:CreateComponent("StaticModel")
    ge.model = gableModel
    ge.material = mats.plaster
end

--- 门面立柱、台阶、广场
---@param root Node
---@param mats GameMaterials
local function BuildFacade(root, mats)
    U.Box(root, "FacadeBeam", Vector3(26, 0.3, 0.3), mats.woodDark, Vector3(0, 4.42, 9.05))
    for _, x in ipairs({ -11.5, -6.5, 6.5, 11.5 }) do
        U.Box(root, "FacadeColumn" .. tostring(x), Vector3(0.32, 4.4, 0.32), mats.woodDark,
            Vector3(x, 2.2, 9.0))
    end
    U.Box(root, "EntranceStep", Vector3(6.4, 0.12, 1.2), mats.plazaStone, Vector3(0, -0.04, 8.72))
    U.Box(root, "Plaza", Vector3(46, 0.5, 34), mats.plazaStone, Vector3(0, -0.35, 0))
end

--- 搭建建筑主体
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
function Room.Build(root, mats, atlas)
    -- 室内地面
    U.Box(root, "Floor", Vector3(24.6, 0.2, 16.6), mats.floorStone, Vector3(0, -0.1, 0))

    BuildSouthWall(root, mats, atlas)
    BuildWestWall(root, mats)
    BuildNorthWall(root, mats)
    -- 厨房后墙（青砖）
    U.Box(root, "KitchenBackWall", Vector3(0.24, WALL_H, 16.48), mats.brick,
        Vector3(HALF_X + 0.12, WALL_H / 2, 0))

    BuildRoof(root, mats)
    BuildFacade(root, mats)
end

return Room
