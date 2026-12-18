-- 客区家具（砖木酒馆）：圆角木桌、弯木靠背椅、长吧台、红色锥形吊灯底座、
-- 木制餐具柜与茶水台；保留顾客座位与桌面高度的交互契约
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

--- 深色实木方桌：厚木桌面 + 四根车木腿 + 木质围档
--- 桌面顶面必须保持 y=0.77（Customer.lua 的 TABLE_TOP_Y）
---@return PropBuilderProp
local function BuildTableProp()
    local builder = PropBuilder.new()
    builder:Add("wood", ChamferBoxGeometry(1.32, 0.09, 1.32, 0.02):Translate(0, 0.725, 0))
    builder:Add("trim", ChamferBoxGeometry(1.36, 0.035, 0.06, 0.01):Translate(0, 0.68, 0.60))
    builder:Add("trim", ChamferBoxGeometry(1.36, 0.035, 0.06, 0.01):Translate(0, 0.68, -0.60))
    builder:Add("trim", ChamferBoxGeometry(0.06, 0.035, 1.36, 0.01):Translate(0.60, 0.68, 0))
    builder:Add("trim", ChamferBoxGeometry(0.06, 0.035, 1.36, 0.01):Translate(-0.60, 0.68, 0))
    for _, x in ipairs({ -0.52, 0.52 }) do
        for _, z in ipairs({ -0.52, 0.52 }) do
            builder:Add("leg", ChamferBoxGeometry(0.10, 0.68, 0.10, 0.02):Translate(x, 0.34, z))
        end
    end
    return builder:Build()
end

--- 弯木靠背椅（椅背朝 -Z），椅面 y=0.45 与原来一致
---@return PropBuilderProp
local function BuildChairProp()
    local builder = PropBuilder.new()
    builder:Add("wood", ChamferBoxGeometry(0.46, 0.06, 0.46, 0.02):Translate(0, 0.45, 0))
    -- 弧形靠背用两根横档近似
    builder:Add("wood", ChamferBoxGeometry(0.46, 0.09, 0.05, 0.015):Translate(0, 0.78, -0.20))
    builder:Add("wood", ChamferBoxGeometry(0.46, 0.07, 0.05, 0.015):Translate(0, 0.66, -0.20))
    for _, x in ipairs({ -0.19, 0.19 }) do
        for _, z in ipairs({ -0.19, 0.19 }) do
            builder:Add("leg", ChamferBoxGeometry(0.05, 0.44, 0.05, 0.012):Translate(x, 0.22, z))
        end
        builder:Add("leg", ChamferBoxGeometry(0.05, 0.36, 0.05, 0.012):Translate(x, 0.63, -0.20))
    end
    return builder:Build()
end

--- 红色锥形吊灯（含黄铜吊杆），挂在天花下方不挡走位
---@param parent Node
---@param name string
---@param x number
---@param z number
---@param mats GameMaterials
local function Pendant(parent, name, x, z, mats)
    local node = U.Pivot(parent, name, Vector3(x, 0, z))
    U.Box(node, "Rod", Vector3(0.03, 0.85, 0.03), mats.brass, Vector3(0, 3.72, 0), nil, false)
    local shade = node:CreateChild("Shade")
    local model = shade:CreateComponent("StaticModel")
    model.model = ConeGeometry(0.30, 0.30, 16):ToModel()
    model.material = mats.lampShade
    model.castShadows = false
    shade.position = Vector3(0, 3.20, 0)
    U.Box(node, "Bulb", Vector3(0.12, 0.10, 0.12), mats.neonWarm, Vector3(0, 3.06, 0), nil, false)
    return node
end

---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
function Furniture.Build(root, mats, atlas)
    seats_ = {}
    local tableProp = BuildTableProp()
    local tableMaterials = {
        wood = mats.barTop,
        trim = mats.timberDark,
        leg = mats.timberDark,
    }
    local chairProp = BuildChairProp()
    local chairMaterials = {
        wood = mats.timberWarm,
        leg = mats.timberDark,
    }

    -- 布局、桌心坐标与椅距沿用原契约，保证顾客落座和餐盘落点不变
    local columnsLeft = { -10.0, -6.9, -3.8 }
    local rowsLeft = { -6.2, -2.9, 0.4, 3.7 }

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

    -- 木制餐具 / 酒水柜（替换原白色自助台）
    U.Box(root, "Sideboard", Vector3(3.4, 0.9, 0.62), mats.timberDark, Vector3(-8.6, 0.45, 6.9))
    U.Box(root, "SideboardKick", Vector3(3.42, 0.14, 0.64), mats.timberWarm, Vector3(-8.6, 0.07, 6.9))
    U.Box(root, "SideboardTop", Vector3(3.5, 0.06, 0.7), mats.barTop, Vector3(-8.6, 0.93, 6.9))
    for i = 0, 1 do
        U.Box(root, "SideboardDoor" .. i, Vector3(1.45, 0.66, 0.03), mats.timberWarm,
            Vector3(-9.4 + i * 1.6, 0.48, 6.59), nil, false)
        U.Box(root, "SideboardHandle" .. i, Vector3(0.06, 0.16, 0.03), mats.brass,
            Vector3(-8.75 + i * 1.6, 0.48, 6.56), nil, false)
    end
    for i = 0, 3 do
        U.Box(root, "PlateStack" .. i, Vector3(0.5, 0.02, 0.38), mats.porcelain,
            Vector3(-9.7, 0.97 + i * 0.025, 6.9))
    end
    U.Box(root, "Tankard", Vector3(0.16, 0.26, 0.16), mats.brass, Vector3(-8.9, 1.09, 6.9))
    U.Box(root, "NapkinHolder", Vector3(0.2, 0.18, 0.14), mats.timberWarm, Vector3(-8.5, 1.05, 6.9))

    -- 黄铜酒龙头（替换原不锈钢饮料机）
    U.Box(root, "TapBase", Vector3(0.46, 0.62, 0.4), mats.timberDark, Vector3(-7.5, 1.27, 6.9))
    for i, dx in ipairs({ -0.08, 0.08 }) do
        U.Box(root, "BeerTap" .. i, Vector3(0.05, 0.34, 0.05), mats.brass,
            Vector3(-7.5 + dx, 1.68, 6.9), nil, false)
    end

    -- 木质吧台角落（靠北墙，替换原茶水台，不影响收银与队列通道）
    U.Box(root, "BarCabinet", Vector3(2.6, 0.9, 0.5), mats.timberDark, Vector3(0.5, 0.45, -7.6))
    U.Box(root, "BarTop", Vector3(2.7, 0.08, 0.62), mats.barTop, Vector3(0.5, 0.94, -7.6))
    for i = 0, 2 do
        U.Box(root, "Bottle" .. i, Vector3(0.10, 0.34, 0.10), mats.brass,
            Vector3(-0.3 + i * 0.32, 1.16, -7.6), nil, false)
    end

    -- 红色锥形吊灯成排悬挂（对应参考图橱窗内的吊灯）
    for i, p in ipairs({ Vector3(-10.0, 0, -6.2), Vector3(-6.9, 0, -2.9),
        Vector3(-3.8, 0, 0.4), Vector3(-10.0, 0, 3.7), Vector3(-6.9, 0, 0.4) }) do
        Pendant(root, "BarPendant" .. i, p.x, p.z, mats)
    end

    -- 木制点餐牌（沿用原 Kiosk 位置与贴花，换成木框外观）
    local kiosk = U.Pivot(root, "Kiosk", Vector3(3.8, 0, 5.8), Quaternion(-85, Vector3.UP))
    U.Box(kiosk, "KioskBase", Vector3(0.55, 1.0, 0.45), mats.timberDark, Vector3(0, 0.5, 0))
    U.Box(kiosk, "KioskNeck", Vector3(0.16, 0.35, 0.16), mats.timberDark, Vector3(0, 1.17, 0))
    U.Box(kiosk, "KioskScreen", Vector3(0.6, 0.86, 0.08), mats.timberDark, Vector3(0, 1.62, 0))
    Decals.Place(kiosk, atlas, "kiosk", 0.68, Vector3(0, 1.62, 0.05), Vector3(0, 0, 1))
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
