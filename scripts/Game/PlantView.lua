-- 种树视角：进入种树模式时把相机切到店门口广场俯视并补暖光，退出时恢复原镜头
local PlantView = {}

-- 大树树冠最高约 9~10m、冠幅约 8m：镜头再高一点、退远一点，整棵和草坪都在画面里
local CAM_POS = Vector3(0.0, 16.5, 25.5)
local CAM_PITCH = 40.0
local CAM_YAW = 180.0

---@class PlantViewState
---@field pos Vector3|nil
---@field yaw number
---@field pitch number
---@field lightNode Node|nil
---@field on boolean

---@type PlantViewState
local state_ = {
    pos = nil,
    yaw = 0.0,
    pitch = 0.0,
    lightNode = nil,
    on = false,
}

--- 当前是否处于种树视角
---@return boolean
function PlantView.IsOn()
    return state_.on
end

--- 进入种树视角：保存当前镜头位置与朝向，切到广场俯视
---@param cameraNode Node
---@param scene Scene
---@param yaw number 主相机的水平角（退出时原样恢复）
---@param pitch number 主相机的俯仰角（退出时原样恢复）
function PlantView.Enter(cameraNode, scene, yaw, pitch)
    if cameraNode == nil or state_.on then
        return
    end
    state_.pos = cameraNode.position
    state_.yaw = yaw
    state_.pitch = pitch
    cameraNode.position = CAM_POS
    cameraNode.rotation = Quaternion(CAM_PITCH, CAM_YAW, 0)

    -- 店外雨夜偏暗：补一盏方向光 + 门头两盏暖光，方便看清广场和落点
    local lightRoot = scene:CreateChild("PlantViewLights")
    local dirLight = lightRoot:CreateComponent("Light")
    dirLight.lightType = LIGHT_DIRECTIONAL
    dirLight.direction = Vector3(-0.3, -1.0, -0.55)
    dirLight.color = Color(1.0, 0.93, 0.82)
    dirLight.brightness = 6.2
    dirLight.castShadows = false
    for _, x in ipairs({ -6.0, 6.0 }) do
        local lampNode = lightRoot:CreateChild("PlantViewLamp")
        lampNode.position = Vector3(x, 4.2, 10.0)
        local lamp = lampNode:CreateComponent("Light")
        lamp.lightType = LIGHT_POINT
        lamp.color = Color(1.0, 0.87, 0.68)
        lamp.brightness = 14.0
        lamp.range = 18.0
        lamp.castShadows = false
    end
    state_.lightNode = lightRoot
    state_.on = true
    print("[清馨] 进入种树视角")
end

--- 退出种树视角：移除补光，恢复进入前的镜头
---@param cameraNode Node
---@return Vector3|nil savedPos 进入前的位置（无则 nil）
---@return number savedYaw
---@return number savedPitch
function PlantView.Exit(cameraNode)
    if not state_.on then
        return nil, state_.yaw, state_.pitch
    end
    if state_.lightNode ~= nil then
        state_.lightNode:Remove()
        state_.lightNode = nil
    end
    local pos = state_.pos
    if cameraNode ~= nil then
        if pos ~= nil then
            cameraNode.position = pos
        end
        cameraNode.rotation = Quaternion(state_.pitch, state_.yaw, 0)
    end
    state_.on = false
    print("[清馨] 退出种树视角")
    return pos, state_.yaw, state_.pitch
end

return PlantView
