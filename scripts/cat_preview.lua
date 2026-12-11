-- 临时预览：单独渲染新蓝猫模型，标定骨骼旋转方向
local MODEL_PATH = "model/e10ba9bbfc7f427f9e5482ec3ca3c465/Meshes/rig-1-9eb4a631-c169-4a18-8702-a987cb7c1e62.mdl"
local MATERIAL_PATH = "model/e10ba9bbfc7f427f9e5482ec3ca3c465/Materials/rig-1-9eb4a631-c169-4a18-8702-a987cb7c1e62_00_tripo_material_909e9403-b0ad-4751-9158-db9e29e82cc0.xml"

---@type Scene
local scene_
---@type Node
local catNode_
---@type Node
local cameraNode_
local elapsed_ = 0.0
local posed_ = false
local sleepPrinted_ = false
local baseY_ = 0.0
local frame_ = 0

---@class BoneInfo
---@field node Node
---@field bind Quaternion
---@field axisX Vector3
---@field axisUp Vector3

---@type table<string, BoneInfo>
local bones_ = {}

---@param skel Skeleton
---@param name string
local function Capture(skel, name)
    local b = skel:GetBone(name)
    if b == nil or b.node == nil then
        return
    end
    local wr = b.node.worldRotation
    bones_[name] = {
        node = b.node,
        bind = b.initialRotation,
        axisX = (wr:Inverse() * Vector3(1, 0, 0)):Normalized(),
        axisUp = (wr:Inverse() * Vector3(0, 1, 0)):Normalized(),
    }
end

---@param name string
---@param axis Vector3
---@param deg number
local function SetRot(name, axis, deg)
    local b = bones_[name]
    if b == nil then
        return
    end
    b.node.rotation = b.bind * Quaternion(math.deg(deg), axis)
end

---@param name string
---@param axis1 Vector3
---@param deg1 number
---@param axis2 Vector3
---@param deg2 number
local function SetRot2(name, axis1, deg1, axis2, deg2)
    local b = bones_[name]
    if b == nil then
        return
    end
    b.node.rotation = b.bind * Quaternion(math.deg(deg1), axis1) * Quaternion(math.deg(deg2), axis2)
end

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
    if mesh == nil or material == nil then
        print("[CatPreview] 模型或材质加载失败")
        return
    end

    catNode_ = scene_:CreateChild("Cat")
    local animated = catNode_:CreateComponent("AnimatedModel")
    animated:SetModel(mesh)
    animated.material = material
    animated.castShadows = true

    local bb = mesh.boundingBox
    local s = 0.60 / bb.size.z
    catNode_.scale = Vector3(s, s, s)
    catNode_.position = Vector3(0, -bb.min.y * s, 0)
    catNode_.rotation = Quaternion()
    baseY_ = -bb.min.y * s

    cameraNode_ = scene_:CreateChild("Camera")
    -- 正侧视：从猫的右侧看，+Z（前进方向）在画面左边
    cameraNode_.position = Vector3(1.9, 0.50, 0.0)
    cameraNode_:LookAt(Vector3(0, 0.24, 0))
    local camera = cameraNode_:CreateComponent("Camera")
    camera.fov = 45.0
    camera.farClip = 100.0
    renderer:SetViewport(0, Viewport:new(scene_, camera))

    local skel = animated:GetSkeleton()
    if skel ~= nil then
        print(string.format("[CatPreview] bones=%d", skel.numBones))
        local names = {
            "Hip", "Pelvis", "Spine01", "Spine02", "NeckTwist01", "Head",
            "L_Thigh", "L_Calf", "L_Foot", "R_Thigh", "R_Calf", "R_Foot",
            "L_Upperarm", "L_Forearm", "L_Hand", "R_Upperarm", "R_Forearm", "R_Hand",
        }
        for _, name in ipairs(names) do
            Capture(skel, name)
        end
    end

    SubscribeToEvent("Update", "HandleUpdate")
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    elapsed_ = elapsed_ + dt
    frame_ = frame_ + 1
    local sleeping = frame_ <= 250
    if not posed_ and elapsed_ > 0.05 then
        posed_ = true
        print("[CatPreview] 标定姿势已应用")
    end

    if sleeping then
        -- 睡觉：四肢骨骼缩进身体，整体压低成猫饼，头压低侧转
        local p = catNode_.position
        catNode_.position = Vector3(p.x, baseY_ - 0.13, p.z)
        if not sleepPrinted_ then
            sleepPrinted_ = true
            print("[CatPreview] SLEEP_SCALE_V2")
        end
        for _, name in ipairs({ "R_Thigh", "L_Thigh" }) do
            local b = bones_[name]
            if b ~= nil then
                b.node.rotation = b.bind
                b.node.scale = Vector3(1.0, 0.16, 1.0)
            end
        end
        for _, name in ipairs({ "R_Upperarm", "L_Upperarm" }) do
            local b = bones_[name]
            if b ~= nil then
                b.node.rotation = b.bind
                b.node.scale = Vector3(1.0, 0.16, 1.0)
            end
        end
        SetRot("R_Calf", bones_["R_Calf"].axisX, 0.0)
        SetRot("L_Calf", bones_["L_Calf"].axisX, 0.0)
        SetRot("R_Foot", bones_["R_Foot"].axisX, 0.0)
        SetRot("L_Foot", bones_["L_Foot"].axisX, 0.0)
        SetRot("R_Forearm", bones_["R_Forearm"].axisX, 0.0)
        SetRot("L_Forearm", bones_["L_Forearm"].axisX, 0.0)
        SetRot("R_Hand", bones_["R_Hand"].axisX, 0.0)
        SetRot("L_Hand", bones_["L_Hand"].axisX, 0.0)
        SetRot("NeckTwist01", bones_["NeckTwist01"].axisX, 20.0)
        SetRot2("Head", bones_["Head"].axisX, 24.0, bones_["Head"].axisUp, 40.0)
    elseif not sleeping then
        -- 抬头看人：四腿站直，头颈上抬
        local p = catNode_.position
        catNode_.position = Vector3(p.x, baseY_, p.z)
        for _, name in ipairs({ "R_Thigh", "L_Thigh", "R_Upperarm", "L_Upperarm" }) do
            local b = bones_[name]
            if b ~= nil then
                b.node.rotation = b.bind
                b.node.scale = Vector3.ONE
            end
        end
        SetRot("R_Thigh", bones_["R_Thigh"].axisX, 0.0)
        SetRot("L_Thigh", bones_["L_Thigh"].axisX, 0.0)
        SetRot("R_Calf", bones_["R_Calf"].axisX, 0.0)
        SetRot("L_Calf", bones_["L_Calf"].axisX, 0.0)
        SetRot("R_Foot", bones_["R_Foot"].axisX, 0.0)
        SetRot("L_Foot", bones_["L_Foot"].axisX, 0.0)
        SetRot("R_Upperarm", bones_["R_Upperarm"].axisX, 0.0)
        SetRot("L_Upperarm", bones_["L_Upperarm"].axisX, 0.0)
        SetRot("R_Forearm", bones_["R_Forearm"].axisX, 0.0)
        SetRot("L_Forearm", bones_["L_Forearm"].axisX, 0.0)
        SetRot("R_Hand", bones_["R_Hand"].axisX, 0.0)
        SetRot("L_Hand", bones_["L_Hand"].axisX, 0.0)
        SetRot("NeckTwist01", bones_["NeckTwist01"].axisX, -16.0)
        SetRot("Head", bones_["Head"].axisX, -38.0)
    end
end
