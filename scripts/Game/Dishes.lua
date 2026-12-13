-- 前台餐槽里预先摆好的七道成品菜：把成品贴图俯视投影到一块微拱的“菜堆”网格上
local Tray = require("Game.Tray")

local Dishes = {}

-- 方形内腔 0.454 x 0.454：贴图 1:1 完整铺满，不裁切、不拉伸
local FOOD_W = 0.448
local FOOD_L = 0.448
-- 整体堆高：盘壁高 0.052，菜面顶到盘口附近
local FOOD_H = 0.046
-- 菜面保持满高的范围（归一化半径），之后快速落到盘底
local PLATEAU = 0.90
-- 边缘离盘底的最小高度，避免与盘底共面闪烁
local EDGE_LIFT = 0.006
local GRID = 14

--- 菜名 -> 菜面贴图（桌面摆菜 / 展示盘共用）
---@type table<string, string>
local DISH_TEXTURES = {
    ["招牌卤猪脚"] = "image/ingredient_trotter_20261211111422.png",
    ["青椒炒肉"] = "image/dish_fill_pepper_pork.png",
    ["番茄滑蛋"] = "image/dish_fill_tomato_egg.png",
    ["香辣鱼"] = "image/dish_fill_spicy_fish.png",
    ["白切鸡"] = "image/dish_fill_white_chicken.png",
    ["酸菜鱼"] = "image/dish_fill_pickled_fish.png",
    ["白灼虾"] = "image/dish_fill_steamed_shrimp.png",
    ["牛肉丸"] = "image/dish_fill_beef_balls.png",
}

---@class DishSlot
---@field x number
---@field z number

---@class DishEntry
---@field index integer
---@field name string
---@field label string
---@field texture string

--- 无光照 + 不透明，把满盘照片原样铺满方形托盘
---@param texturePath string
---@return Material
local function DishMaterial(texturePath)
    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlit.xml"))
    material:SetTexture(TU_DIFFUSE, cache:GetResource("Texture2D", texturePath))
    material:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    material.cullMode = CULL_NONE
    return material
end

--- 菜堆高度：菜面在托盘里保持满高，贴着盘壁再快速落到盘底
---@param u number 归一化横坐标 [-1, 1]
---@param v number 归一化纵坐标 [-1, 1]
---@return number
local function MoundHeight(u, v)
    local m = math.max(math.abs(u), math.abs(v))
    local taper = 0.0
    if m < PLATEAU then
        taper = 1.0
    elseif m < 1.0 then
        local k = (1.0 - m) / (1.0 - PLATEAU)
        taper = k * k * (3.0 - 2.0 * k)
    end
    -- 一点起伏，避免整个菜面像一张绷平的图
    local ripple = 1.0 + 0.10 * math.sin(5.7 * u + 0.9) * math.cos(4.9 * v - 0.4)
    return Tray.FloorTop() + EDGE_LIFT + FOOD_H * taper * ripple
end

--- 把菜品贴图俯视投影到微拱网格上，看起来像堆满一整盘菜
---@param parent Node
---@param texturePath string
local function BuildMound(parent, texturePath)
    local node = parent:CreateChild("DishMound")
    local geometry = node:CreateComponent("CustomGeometry")
    geometry.castShadows = false
    geometry.material = DishMaterial(texturePath)
    geometry:BeginGeometry(0, TRIANGLE_LIST)

    local halfW = FOOD_W * 0.5
    local halfL = FOOD_L * 0.5
    ---@param ix integer
    ---@param iz integer
    local function Vertex(ix, iz)
        local u = ix / GRID * 2.0 - 1.0
        local v = iz / GRID * 2.0 - 1.0
        geometry:DefineVertex(Vector3(u * halfW, MoundHeight(u, v), v * halfL))
        geometry:DefineNormal(Vector3.UP)
        geometry:DefineTexCoord(Vector2(u * 0.5 + 0.5, v * 0.5 + 0.5))
    end

    -- 非索引三角列表：每个格子按 (左下, 左上, 右下) / (右下, 左上, 右上) 保证正面朝 +Y
    for iz = 0, GRID - 1 do
        for ix = 0, GRID - 1 do
            Vertex(ix, iz); Vertex(ix, iz + 1); Vertex(ix + 1, iz)
            Vertex(ix + 1, iz); Vertex(ix, iz + 1); Vertex(ix + 1, iz + 1)
        end
    end
    geometry:Commit()
end

--- 在前台七个空槽里摆好成品菜（占用槽位，避免玩家再往这些槽里放托盘）
---@param root Node
---@param mats GameMaterials
---@param slots DishSlot[]
function Dishes.Build(root, mats, slots)
    ---@type DishEntry[]
    local entries = {
        { index = 2, name = "PepperPork", label = "青椒炒肉", texture = "image/dish_fill_pepper_pork.png" },
        { index = 3, name = "TomatoEgg", label = "番茄滑蛋", texture = "image/dish_fill_tomato_egg.png" },
        { index = 4, name = "SpicyFish", label = "香辣鱼", texture = "image/dish_fill_spicy_fish.png" },
        { index = 5, name = "WhiteChicken", label = "白切鸡", texture = "image/dish_fill_white_chicken.png" },
        { index = 6, name = "PickledFish", label = "酸菜鱼", texture = "image/dish_fill_pickled_fish.png" },
        { index = 7, name = "SteamedShrimp", label = "白灼虾", texture = "image/dish_fill_steamed_shrimp.png" },
        { index = 8, name = "BeefBalls", label = "牛肉丸", texture = "image/dish_fill_beef_balls.png" },
    }

    for _, entry in ipairs(entries) do
        local slot = slots[entry.index]
        if slot ~= nil then
            local node = root:CreateChild("DisplayDish" .. entry.name)
            node:AddTag("NoStaticMerge")
            node.position = Vector3(slot.x, Tray.RestY(), slot.z)
            node.rotation = Quaternion()
            Tray.BuildEmpty(node, mats)
            BuildMound(node, entry.texture)
            Tray.MarkOccupied(entry.index, node, entry.label, entry.texture)
        end
    end
end

--- 桌上的一碗米饭
---@param parent Node
---@param mats GameMaterials
---@param x number
---@param tableY number 桌面高度
---@param z number
---@return Node
function Dishes.BuildRiceBowl(parent, mats, x, tableY, z)
    local node = parent:CreateChild("TableRice")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")
    node.position = Vector3(x, tableY + 0.035, z)

    local bowl = node:CreateComponent("StaticModel")
    bowl.model = CylinderGeometry(0.09, 0.065, 0.07, 24):ToModel()
    bowl.material = mats.porcelain
    bowl.castShadows = false

    local riceNode = node:CreateChild("RiceTop")
    riceNode.position = Vector3(0, 0.03, 0)
    riceNode.scale = Vector3(1.0, 0.55, 1.0)
    local rice = riceNode:CreateComponent("StaticModel")
    rice.model = SphereGeometry(0.082, 20, 12):ToModel()
    rice.material = mats.porcelain
    rice.castShadows = false
    return node
end

--- 白色小盘 + 盘里的菜
---@param parent Node
---@param mats GameMaterials
---@param texture string
---@param x number
---@param floorY number 托盘底面高度
---@param z number
local function BuildWhitePlate(parent, mats, texture, x, floorY, z)
    local plateNode = parent:CreateChild("WhitePlate")
    plateNode.position = Vector3(x, floorY + 0.008, z)

    local plate = plateNode:CreateComponent("StaticModel")
    plate.model = CylinderGeometry(0.10, 0.088, 0.016, 28):ToModel()
    plate.material = mats.porcelain
    plate.castShadows = false

    local foodNode = plateNode:CreateChild("Food")
    foodNode.position = Vector3(0, 0.012, 0)
    local food = foodNode:CreateComponent("StaticModel")
    food.model = CylinderGeometry(0.072, 0.072, 0.016, 24):ToModel()
    food.material = DishMaterial(texture)
    food.castShadows = false
end

--- 在托盘上摆好三菜一饭
---@param trayNode Node
---@param mats GameMaterials
---@param order string[]|nil
function Dishes.BuildMealOnTray(trayNode, mats, order)
    if order == nil then
        return
    end
    local floorY = Tray.FloorTop()
    local spots = {
        { x = -0.115, z = -0.115 },
        { x = 0.115, z = -0.115 },
        { x = -0.115, z = 0.115 },
    }
    for i, name in ipairs(order) do
        local texture = DISH_TEXTURES[name]
        local spot = spots[i]
        if texture ~= nil and spot ~= nil then
            BuildWhitePlate(trayNode, mats, texture, spot.x, floorY, spot.z)
        end
    end
    Dishes.BuildRiceBowl(trayNode, mats, 0.115, floorY, 0.115)
end

return Dishes
