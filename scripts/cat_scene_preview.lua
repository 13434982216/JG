-- 临时预览：直接驱动真实 Cat 模块，检查看人 / 走路 / 睡觉三种状态
local Cat = require("Game.Cat")

---@type Scene
local scene_
---@type Node
local cameraNode_
---@type Camera
local camera_
local frame_ = 0

local LOOK_POS = Vector3(7.3, 1.30, 6.4)
local LOOK_AT = Vector3(9.9, 0.35, 6.9)
local WALK_POS = Vector3(5.6, 1.60, 5.7)
local WALK_AT = Vector3(9.2, 0.35, 6.2)
local SLEEP_POS = Vector3(7.0, 0.80, 4.9)
local SLEEP_AT = Vector3(10.0, 0.28, 7.6)
local FAR_POS = Vector3(0.0, 1.70, 0.0)
local FAR_AT = Vector3(10.0, 0.30, 6.0)

function Start()
    graphics.windowTitle = "Cat Scene Preview"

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
    lightNode.direction = Vector3(0.4, -1.0, 0.6)
    local light = lightNode:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.brightness = 1.15
    light.castShadows = true

    local ground = scene_:CreateChild("Ground")
    ground.position = Vector3(8.0, -0.002, 3.0)
    local gsm = ground:CreateComponent("StaticModel")
    gsm.model = cache:GetResource("Model", "Models/Box.mdl")
    local gmat = Material()
    gmat:SetNumTechniques(1)
    gmat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"), 0, 0)
    gmat:SetShaderParameter("MatDiffColor", Variant(Color(0.42, 0.42, 0.45, 1.0)))
    gsm.material = gmat
    ground.scale = Vector3(20.0, 0.004, 20.0)

    -- 复刻餐厅里的猫窝，检查趴卧贴合
    local bedNode = scene_:CreateChild("CatBed")
    bedNode.position = Vector3(10.0, 0.04, 7.52)
    local bedModel = bedNode:CreateComponent("StaticModel")
    bedModel.model = CylinderGeometry(0.44, 0.40, 0.08, 24):ToModel()
    local bedMat = Material()
    bedMat:SetNumTechniques(1)
    bedMat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"), 0, 0)
    bedMat:SetShaderParameter("MatDiffColor", Variant(Color(0.12, 0.12, 0.13, 1.0)))
    bedModel.material = bedMat

    local cushionNode = scene_:CreateChild("CatCushion")
    cushionNode.position = Vector3(10.0, 0.075, 7.52)
    local cushionModel = cushionNode:CreateComponent("StaticModel")
    cushionModel.model = CylinderGeometry(0.38, 0.38, 0.05, 24):ToModel()
    local cushionMat = Material()
    cushionMat:SetNumTechniques(1)
    cushionMat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"), 0, 0)
    cushionMat:SetShaderParameter("MatDiffColor", Variant(Color(0.86, 0.82, 0.70, 1.0)))
    cushionModel.material = cushionMat

    cameraNode_ = scene_:CreateChild("Camera")
    cameraNode_.position = LOOK_POS
    cameraNode_:LookAt(LOOK_AT)
    local camera = cameraNode_:CreateComponent("Camera")
    camera_ = camera
    camera.fov = 40.0
    camera.farClip = 100.0
    renderer:SetViewport(0, Viewport:new(scene_, camera))

    Cat.Build(scene_)
    SubscribeToEvent("Update", "HandleUpdate")
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    frame_ = frame_ + 1

    if frame_ < 120 then
        camera_.fov = 40.0
        cameraNode_.position = LOOK_POS
        cameraNode_:LookAt(LOOK_AT)
        Cat.Update(cameraNode_, math.max(dt, 1.0 / 30.0))
    elseif frame_ < 300 then
        if frame_ == 120 then
            print("[CatScenePreview] 进入 WALK 阶段")
        end
        camera_.fov = 38.0
        cameraNode_.position = WALK_POS
        cameraNode_:LookAt(WALK_AT)
        Cat.Update(cameraNode_, math.max(dt, 1.0 / 30.0))
    else
        if frame_ == 300 then
            print("[CatScenePreview] 进入 SLEEP 阶段，快进 60 秒")
            cameraNode_.position = FAR_POS
            cameraNode_:LookAt(FAR_AT)
            for _ = 1, 60 * 60 do
                Cat.Update(cameraNode_, 1.0 / 60.0)
            end
        end
        camera_.fov = 30.0
        cameraNode_.position = SLEEP_POS
        cameraNode_:LookAt(SLEEP_AT)
        Cat.Update(cameraNode_, math.max(dt, 1.0 / 30.0))
    end
end
