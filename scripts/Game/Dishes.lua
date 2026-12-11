-- 前台餐槽里预先摆好的三道成品菜：直接用成品贴图铺在快餐盘底，不再拼几何模型
local Tray = require("Game.Tray")

local Dishes = {}

-- 贴图里白盘直径约占画面 92%，铺到槽内腔（0.454 x 0.524）里留一点边
local PLATE_SIZE = 0.44
-- 高出盘底一点点，避免与盘底共面闪烁
local PLATE_LIFT = 0.004
-- 鱼是横向出片的，转 90° 让鱼身顺着托盘长边（z 方向）摆
local PLATE_YAW = 90.0

---@class DishSlot
---@field x number
---@field z number

---@class DishEntry
---@field index integer
---@field name string
---@field texture string

--- 无光照 + 透明通道，把照片原样显示出来
---@param texturePath string
---@return Material
local function DishMaterial(texturePath)
    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlitAlpha.xml"))
    material:SetTexture(TU_DIFFUSE, cache:GetResource("Texture2D", texturePath))
    material:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    material.cullMode = CULL_NONE
    return material
end

--- 在盘底铺一张菜品贴图
---@param parent Node
---@param texturePath string
local function BuildTexture(parent, texturePath)
    local node = parent:CreateChild("DishPlate")
    node.position = Vector3(0, Tray.FloorTop() + PLATE_LIFT, 0)
    node.rotation = Quaternion(PLATE_YAW, Vector3.UP)
    node.scale = Vector3(PLATE_SIZE, 1, PLATE_SIZE)
    local model = node:CreateComponent("StaticModel")
    model.model = cache:GetResource("Model", "Models/Plane.mdl")
    model.material = DishMaterial(texturePath)
    model.castShadows = false
end

--- 在前台三个空槽里摆好成品菜（占用槽位，避免玩家再往这些槽里放托盘）
---@param root Node
---@param mats GameMaterials
---@param slots DishSlot[]
function Dishes.Build(root, mats, slots)
    ---@type DishEntry[]
    local entries = {
        { index = 2, name = "PepperPork", texture = "image/dish_pepper_pork_20261211184206.png" },
        { index = 3, name = "TomatoEgg", texture = "image/dish_tomato_egg_20261211184207.png" },
        { index = 4, name = "SpicyFish", texture = "image/dish_spicy_fish_20261211184207.png" },
    }

    for _, entry in ipairs(entries) do
        local slot = slots[entry.index]
        if slot ~= nil then
            local node = root:CreateChild("DisplayDish" .. entry.name)
            node:AddTag("NoStaticMerge")
            node.position = Vector3(slot.x, Tray.RestY(), slot.z)
            node.rotation = Quaternion()
            Tray.BuildEmpty(node, mats)
            BuildTexture(node, entry.texture)
            Tray.MarkOccupied(entry.index)
        end
    end
end

return Dishes
