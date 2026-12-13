-- 用餐家具（现代快餐）：方桌、餐椅、收银台、自助点餐机
local U = require("Game.Util")
local Decals = require("Game.Decals")
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local Furniture = {}

--- 一把可以坐的餐椅：世界坐标、面朝餐桌的朝向、所属桌子中心
---@class FurnitureSeat
---@field x number
---@field z number
---@field yaw number
---@field tableX number
---@field tableZ number
---@field occupied boolean

---@type FurnitureSeat[]
local seats_ = {}

--- 现代方桌
---@return PropBuilderProp
local function BuildTableProp()
    local builder = PropBuilder.new()
    builder:Add("wood", ChamferBoxGeometry(1.3, 0.05, 1.3, 0.008):Translate(0, 0.745, 0))
    builder:Add("black", ChamferBoxGeometry(1.1, 0.05, 0.05, 0.005):Translate(0, 0.7, 0.56))
    builder:Add("black", ChamferBoxGeometry(1.1, 0.05, 0.05, 0.005):Translate(0, 0.7, -0.56))
    builder:Add("black", ChamferBoxGeometry(0.05, 0.05, 1.1, 0.005):Translate(0.56, 0.7, 0))
    builder:Add("black", ChamferBoxGeometry(0.05, 0.05, 1.1, 0.005):Translate(-0.56, 0.7, 0))

    for _, x in ipairs({ -0.53, 0.53 }) do
        for _, z in ipairs({ -0.53, 0.53 }) do
            builder:Add("black", ChamferBoxGeometry(0.06, 0.72, 0.06, 0.005):Translate(x, 0.36, z))
        end
    end

    -- 桌面调味托盘
    builder:Add("accent", ChamferBoxGeometry(0.32, 0.02, 0.24, 0.005):Translate(0, 0.78, 0))
    builder:Add("porcelain", CylinderGeometry(0.045, 0.045, 0.11, 12):Translate(-0.08, 0.85, 0))
    builder:Add("porcelain", CylinderGeometry(0.045, 0.045, 0.11, 12):Translate(0.08, 0.85, 0))

    return builder:Build()
end

--- 现代餐椅（椅背朝 -Z）
---@return PropBuilderProp
local function BuildChairProp()
    local builder = PropBuilder.new()
    builder:Add("wood", ChamferBoxGeometry(0.44, 0.05, 0.44, 0.008):Translate(0, 0.45, 0))
    builder:Add("wood", ChamferBoxGeometry(0.44, 0.42, 0.05, 0.008):Translate(0, 0.69, -0.2))
    for _, x in ipairs({ -0.18, 0.18 }) do
        for _, z in ipairs({ -0.18, 0.18 }) do
            builder:Add("black", ChamferBoxGeometry(0.035, 0.44, 0.035, 0.004):Translate(x, 0.22, z))
        end
        builder:Add("black", ChamferBoxGeometry(0.035, 0.48, 0.035, 0.004):Translate(x, 0.66, -0.2))
    end
    return builder:Build()
end

---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
function Furniture.Build(root, mats, atlas)
    seats_ = {}
    local tableProp = BuildTableProp()
    local tableMaterials = {
        wood = mats.woodLight,
        black = mats.blackMetal,
        accent = mats.accentYellow,
        porcelain = mats.porcelain,
    }

    local chairProp = BuildChairProp()
    local chairMaterials = {
        wood = mats.woodLight,
        black = mats.blackMetal,
    }

    local columnsLeft = { -10.0, -6.9, -3.8 }
    -- 靠厨房前台的这一片整体后移，给取餐口前留出通道
    local columnsRight = { 0.2, 2.6 }
    local rowsLeft = { -6.2, -2.9, 0.4, 3.7 }
    local rowsRight = { -4.4, -1.8 }

    local index = 0
    local function addTable(x, z)
        index = index + 1
        local node = root:CreateChild("TableSet" .. tostring(index))
        node.position = Vector3(x, 0, z)
        PropBuilder.Attach(node, tableProp, tableMaterials)

        local chairs = {
            { 0, 0.98, 180 },
            { 0, -0.98, 0 },
            { 0.98, 0, -90 },
            { -0.98, 0, 90 },
        }
        for _, c in ipairs(chairs) do
            local chairNode = node:CreateChild("Chair")
            chairNode.position = Vector3(c[1], 0, c[2])
            chairNode.rotation = Quaternion(c[3], Vector3.UP)
            PropBuilder.Attach(chairNode, chairProp, chairMaterials)

            -- 记录座位：世界坐标 + 面朝餐桌的朝向
            local seatX = x + c[1]
            local seatZ = z + c[2]
            seats_[#seats_ + 1] = {
                x = seatX,
                z = seatZ,
                yaw = math.atan2(x - seatX, z - seatZ),
                tableX = x,
                tableZ = z,
                occupied = false,
            }
        end
    end

    for _, x in ipairs(columnsLeft) do
        for _, z in ipairs(rowsLeft) do
            addTable(x, z)
        end
    end
    for _, x in ipairs(columnsRight) do
        for _, z in ipairs(rowsRight) do
            addTable(x, z)
        end
    end

    -- 原收银位置改为自助餐具 / 饮料台
    U.Box(root, "SelfServeCabinet", Vector3(3.4, 0.9, 0.62), mats.wallWhite, Vector3(-8.6, 0.45, 6.9))
    U.Box(root, "SelfServeKick", Vector3(3.42, 0.14, 0.64), mats.blackMetal, Vector3(-8.6, 0.07, 6.9))
    U.Box(root, "SelfServeTop", Vector3(3.5, 0.06, 0.7), mats.woodLight, Vector3(-8.6, 0.93, 6.9))

    for i = 0, 3 do
        U.Box(root, "TrayStack" .. i, Vector3(0.5, 0.02, 0.38), mats.porcelain,
            Vector3(-9.7, 0.97 + i * 0.025, 6.9))
    end
    U.Box(root, "CutleryHolder", Vector3(0.16, 0.24, 0.16), mats.stainless, Vector3(-8.9, 1.08, 6.9))
    U.Box(root, "NapkinHolder", Vector3(0.2, 0.18, 0.14), mats.porcelain, Vector3(-8.5, 1.05, 6.9))

    U.Box(root, "DrinkMachine", Vector3(0.46, 0.62, 0.4), mats.stainless, Vector3(-7.5, 1.27, 6.9))
    U.Box(root, "DrinkPanel", Vector3(0.4, 0.26, 0.02), mats.blackMetal, Vector3(-7.5, 1.4, 6.67))
    U.Box(root, "DrinkNozzle1", Vector3(0.05, 0.1, 0.05), mats.steelDark, Vector3(-7.58, 1.04, 6.74))
    U.Box(root, "DrinkNozzle2", Vector3(0.05, 0.1, 0.05), mats.steelDark, Vector3(-7.42, 1.04, 6.74))

    -- 自助点餐机（靠近厨房点餐台，屏幕朝向餐厅/玩家）
    local kiosk = U.Pivot(root, "Kiosk", Vector3(3.8, 0, 5.8), Quaternion(-85, Vector3.UP))
    U.Box(kiosk, "KioskBase", Vector3(0.55, 1.0, 0.45), mats.blackMetal, Vector3(0, 0.5, 0))
    U.Box(kiosk, "KioskNeck", Vector3(0.16, 0.35, 0.16), mats.blackMetal, Vector3(0, 1.17, 0))
    U.Box(kiosk, "KioskScreen", Vector3(0.6, 0.86, 0.08), mats.blackMetal, Vector3(0, 1.62, 0))
    Decals.Place(kiosk, atlas, "kiosk", 0.68, Vector3(0, 1.62, 0.05), Vector3(0, 0, 1))

    -- 靠北墙的自助茶水台
    U.Box(root, "WaterCabinet", Vector3(2.6, 0.9, 0.5), mats.stainless, Vector3(0.5, 0.45, -7.6))
    U.Box(root, "WaterTop", Vector3(2.7, 0.06, 0.55), mats.woodLight, Vector3(0.5, 0.93, -7.6))
    U.Box(root, "WaterDispenser", Vector3(0.32, 0.55, 0.3), mats.wallWhite, Vector3(-0.3, 1.23, -7.6))
    U.Box(root, "Cup1", Vector3(0.07, 0.09, 0.07), mats.porcelain, Vector3(0.4, 1.0, -7.58))
    U.Box(root, "Cup2", Vector3(0.07, 0.09, 0.07), mats.porcelain, Vector3(0.62, 1.0, -7.58))
    U.Box(root, "Cup3", Vector3(0.07, 0.09, 0.07), mats.porcelain, Vector3(0.84, 1.0, -7.58))
end

--- 找离 (px,pz) 最近的空座位并占用；优先没人坐的桌子，避免多人挤一桌
---@param px number
---@param pz number
---@return FurnitureSeat|nil
function Furniture.ClaimSeat(px, pz)
    ---@param requireFreeTable boolean
    ---@return FurnitureSeat|nil
    local function Pick(requireFreeTable)
        ---@type FurnitureSeat|nil
        local best = nil
        local bestDist = math.huge
        for _, seat in ipairs(seats_) do
            if not seat.occupied then
                local tableBusy = false
                if requireFreeTable then
                    for _, other in ipairs(seats_) do
                        if other.occupied
                            and other.tableX == seat.tableX
                            and other.tableZ == seat.tableZ then
                            tableBusy = true
                            break
                        end
                    end
                end
                if not tableBusy then
                    local dx = seat.x - px
                    local dz = seat.z - pz
                    local d = dx * dx + dz * dz
                    if d < bestDist then
                        bestDist = d
                        best = seat
                    end
                end
            end
        end
        return best
    end

    local seat = Pick(true) or Pick(false)
    if seat ~= nil then
        seat.occupied = true
    end
    return seat
end

--- 释放座位
---@param seat FurnitureSeat
function Furniture.ReleaseSeat(seat)
    seat.occupied = false
end

return Furniture
