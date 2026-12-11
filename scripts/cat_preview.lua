-- 临时预览：单独渲染新蓝猫模型，检查朝向、绑定姿势与腿长
local MODEL_PATH = "model/e10ba9bbfc7f427f9e5482ec3ca3c465/Meshes/rig-1-9eb4a631-c169-4a18-8702-a987cb7c1e62.mdl"
local MATERIAL_PATH = "model/e10ba9bbfc7f427f9e5482ec3ca3c465/Materials/rig-1-9eb4a631-c169-4a18-8702-a987cb7c1e62_00_tripo_material_909e9403-b0ad-4751-9158-db9e29e82cc0.xml"

---@type Scene
local scene_
---@type Node
local catNode_
---@type Node
local cameraNode_
local elapsed_ = 0.0
local printed_ = false
---@type AnimatedModel
local animated_
---@type table<string, Quaternion>
local bindRot_ = {}

function Start()
    graphics.windowTitle = "Cat Preview"

    scene_ = Scene()
    scene_:CreateComponent("Octree")

    local zoneNode = scene_:CreateChild("Zone")
    local zone = zoneNode:CreateComponent("Zone")
    zone.boundingBox = BoundingBox(-100.0, 100.0)
    zone.ambientColor = Color(0.55, 0.57, 0.62)
    zone.fogColor = Color(0.7, 0.78, 0.9)
    zone.depthFogStart = 50.0
    zone.depthFogEnd = 100.0

    local lightNode = scene_:CreateChild("Sun")
    lightNode.direction = Vector3(0.5, -1.0, 0.7)
    local light = lightNode:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.brightness = 1.1
    light.castShadows = true

    -- 地面参照
    local ground = scene_:CreateChild("Ground")
    ground.position = Vector3(0, -0.002, 0)
    local gsm = ground:CreateComponent("StaticModel")
    gsm.model = cache:GetResource("Model", "Models/Box.mdl")
    local gmat = Material()
    gmat:SetNumTechniques(1)
    gmat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"), 0, 0)
    gmat:SetShaderParameter("MatDiffColor", Variant(Color(0.42, 0.42, 0.45, 1.0)))
    gsm.material = gmat
    ground.scale = Vector3(6.0, 0.004, 6.0)

    ---@type Model
    local mesh = cache:GetResource("Model", MODEL_PATH)
    ---@type Material
    local material = cache:GetResource("Material", MATERIAL_PATH)
    if mesh == nil then
        print("[CatPreview] 模型加载失败: " .. MODEL_PATH)
    end
    if material == nil then
        print("[CatPreview] 材质加载失败: " .. MATERIAL_PATH)
    end
    if mesh == nil or material == nil then
        return
    end

    catNode_ = scene_:CreateChild("Cat")
    local animated = catNode_:CreateComponent("AnimatedModel")
    animated_ = animated
    animated:SetModel(mesh)
    animated.material = material
    animated.castShadows = true

    local bb = mesh.boundingBox
    print(string.format("[CatPreview] bbox min=(%.3f,%.3f,%.3f) max=(%.3f,%.3f,%.3f) size=(%.3f,%.3f,%.3f)",
        bb.min.x, bb.min.y, bb.min.z, bb.max.x, bb.max.y, bb.max.z, bb.size.x, bb.size.y, bb.size.z))
    local s = 0.62 / bb.size.x
    catNode_.scale = Vector3(s, s, s)
    catNode_.position = Vector3(0, -bb.min.y * s, 0)
    catNode_.rotation = Quaternion()

    cameraNode_ = scene_:CreateChild("Camera")
    cameraNode_.position = Vector3(1.35, 0.85, 1.55)
    cameraNode_:LookAt(Vector3(0, 0.26, 0))
    local camera = cameraNode_:CreateComponent("Camera")
    camera.fov = 55.0
    camera.farClip = 100.0
    renderer:SetViewport(0, Viewport:new(scene_, camera))

    local skel = animated:GetSkeleton()
    if skel ~= nil then
        print(string.format("[CatPreview] bones=%d", skel.numBones))
        local names = {
            "Hip", "Pelvis", "Spine01", "Spine02", "NeckTwist01", "Head",
            "L_Thigh", "L_Calf", "L_Foot",
            "R_Thigh", "R_Calf", "R_Foot",
            "L_Upperarm", "L_Forearm", "L_Hand",
            "R_Upperarm", "R_Forearm", "R_Hand",
        }
        for _, name in ipairs(names) do
            local bone = skel:GetBone(name)
            if bone ~= nil and bone.node ~= nil then
                bindRot_[name] = bone.initialRotation
            end
        end
    end

    SubscribeToEvent("Update", "HandleUpdate")
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    elapsed_ = elapsed_ + dt
    -- 缓慢自转，方便多帧截图看不同朝向
    catNode_.rotation = Quaternion(math.deg(elapsed_ * 25.0), Vector3.UP)
    if not printed_ and elapsed_ > 0.15 then
        printed_ = true
        local skel = animated_:GetSkeleton()
        local names = {
            "Hip", "Pelvis", "Spine01", "Spine02", "NeckTwist01", "Head",
            "L_Thigh", "L_Calf", "L_Foot", "R_Thigh", "R_Calf", "R_Foot",
            "L_Upperarm", "L_Forearm", "L_Hand", "R_Upperarm", "R_Forearm", "R_Hand",
        }
        for _, name in ipairs(names) do
            local bone = skel:GetBone(name)
            if bone ~= nil and bone.node ~= nil then
                local worldRot = bone.node.worldRotation
                local xLocal = (worldRot:Inverse() * (catNode_.worldRotation * Vector3(1, 0, 0))):Normalized()
                local yLocal = (worldRot:Inverse() * (catNode_.worldRotation * Vector3(0, 1, 0))):Normalized()
                print(string.format("[CatPreviewAxis] %-14s x=(%.2f,%.2f,%.2f) up=(%.2f,%.2f,%.2f)",
                    name, xLocal.x, xLocal.y, xLocal.z, yLocal.x, yLocal.y, yLocal.z))
            end
        end
        print(string.format("[CatPreview] 旋转开始，yaw=%.1f", elapsed_ * 25.0))
    end
end
