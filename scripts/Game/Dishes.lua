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
function Dishes.BuildMound(parent, texturePath)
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
            Dishes.BuildMound(node, entry.texture)
            Tray.MarkOccupied(entry.index, node, entry.label, entry.texture)
        end
    end
end

-- 托盘套餐整图：四个格子分别是一道菜/一碗饭（正俯视、透明背景）
local MEAL_TEXTURE = "image/meal_top.png"
-- 整图四格拆分（贴图 v=0 在图片顶边）：左上青椒炒肉、右上番茄滑蛋、左下招牌卤猪脚、右下米饭
---@type { u: number, v: number, slot: integer }[]
local MEAL_QUADS = {
    { u = 0.0, v = 0.0, slot = 1 },
    { u = 0.5, v = 0.0, slot = 2 },
    { u = 0.0, v = 0.5, slot = 3 },
    { u = 0.5, v = 0.5, slot = 4 },
}
---@type Model[]
local mealModels_ = {}
---@type Material|nil
local mealMaterial_ = nil

--- 托盘套餐贴图资源只建一次：每格裁成一张独立的小平面
local function EnsureMealResources()
    if #mealModels_ > 0 and mealMaterial_ ~= nil then
        return
    end
    local texture = cache:GetResource("Texture2D", MEAL_TEXTURE)
    if texture == nil then
        print("[清馨] 托盘套餐贴图加载失败")
        return
    end

    local size = Tray.ServePlateSize()
    ---@type Model[]
    local models = {}
    for i, quad in ipairs(MEAL_QUADS) do
        local geo = PlaneGeometry(size, size)
        geo:TransformUV(Vector2(0.5, 0.5), Vector2(quad.u, quad.v))
        geo:ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
        models[i] = geo:ToModel()
    end

    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlitAlpha.xml"))
    material:SetTexture(TU_DIFFUSE, texture)
    material:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    material.cullMode = CULL_NONE

    mealModels_ = models
    mealMaterial_ = material
end

-- 顾客要求饭上淋卤汁时的酱汁贴图
local SAUCE_TEXTURE = "image/braise_sauce.png"
local SAUCE_SIZE = 0.132
---@type Model|nil
local sauceModel_ = nil
---@type Material|nil
local sauceMaterial_ = nil

local function EnsureSauceResources()
    if sauceModel_ ~= nil and sauceMaterial_ ~= nil then
        return
    end
    local texture = cache:GetResource("Texture2D", SAUCE_TEXTURE)
    if texture == nil then
        print("[清馨] 卤汁贴图加载失败")
        return
    end
    local geo = PlaneGeometry(SAUCE_SIZE, SAUCE_SIZE)
    geo:ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
    sauceModel_ = geo:ToModel()

    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlitAlpha.xml"))
    material:SetTexture(TU_DIFFUSE, texture)
    material:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    material.cullMode = CULL_NONE
    sauceMaterial_ = material
end

--- 在顾客餐盘的米饭格上铺一层卤汁
---@param trayNode Node
function Dishes.BuildSauceOnRice(trayNode)
    EnsureSauceResources()
    if sauceModel_ == nil or sauceMaterial_ == nil then
        return
    end
    local slots = Tray.ServeSlots()
    local slot = slots[4]
    if slot == nil then
        return
    end
    local node = trayNode:CreateChild("RiceSauce")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")
    node.position = Vector3(slot.x, Tray.ServeFloorTop() + 0.004, slot.z)
    local comp = node:CreateComponent("StaticModel")
    comp.model = sauceModel_
    comp.material = sauceMaterial_
    comp.castShadows = false
end

--- 在托盘上摆好三菜一饭（每格一张菜图，按托盘的菜位落座）
---@param trayNode Node
---@param order string[]|nil 顾客点的菜（当前套餐图固定为点单内容）
function Dishes.BuildMealOnTray(trayNode, order)
    if order == nil then
        return
    end
    EnsureMealResources()
    if #mealModels_ == 0 or mealMaterial_ == nil then
        return
    end
    local slots = Tray.ServeSlots()
    for i, quad in ipairs(MEAL_QUADS) do
        local slot = slots[quad.slot]
        local model = mealModels_[i]
        if slot ~= nil and model ~= nil then
            local node = trayNode:CreateChild("MealPlate" .. tostring(i))
            node:AddTag("NoStaticMerge")
            node:AddTag("NoCollision")
            node.position = Vector3(slot.x, Tray.ServeFloorTop() + 0.002, slot.z)
            local comp = node:CreateComponent("StaticModel")
            comp.model = model
            comp.material = mealMaterial_
            comp.castShadows = false
        end
    end
end

return Dishes
