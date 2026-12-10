-- 场景搭建的通用小工具：节点 + 程序化几何体 + 材质
local Util = {}

--- 创建一个静态模型节点
---@param parent Node
---@param name string
---@param size Vector3
---@param material Material
---@param position Vector3
---@param rotation? Quaternion
---@param castShadows? boolean
---@return Node
function Util.Box(parent, name, size, material, position, rotation, castShadows)
    local node = parent:CreateChild(name)
    node.position = position
    if rotation ~= nil then
        node.rotation = rotation
    end
    local model = node:CreateComponent("StaticModel")
    model.model = ChamferBoxGeometry(size.x, size.y, size.z, 0.01):ToModel()
    model.material = material
    model.castShadows = castShadows ~= false
    return node
end

--- 用现成 Model 创建节点（用于共享几何体）
---@param parent Node
---@param name string
---@param model Model
---@param material Material
---@param position Vector3
---@param rotation? Quaternion
---@param castShadows? boolean
---@return Node
function Util.Model(parent, name, model, material, position, rotation, castShadows)
    local node = parent:CreateChild(name)
    node.position = position
    if rotation ~= nil then
        node.rotation = rotation
    end
    local staticModel = node:CreateComponent("StaticModel")
    staticModel.model = model
    staticModel.material = material
    staticModel.castShadows = castShadows ~= false
    return node
end

--- 创建一个空节点（当枢轴用）
---@param parent Node
---@param name string
---@param position Vector3
---@param rotation? Quaternion
---@return Node
function Util.Pivot(parent, name, position, rotation)
    local node = parent:CreateChild(name)
    node.position = position
    if rotation ~= nil then
        node.rotation = rotation
    end
    return node
end

return Util
