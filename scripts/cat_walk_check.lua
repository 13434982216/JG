-- 临时预览：把猫固定在原点，侧面看走路循环，检查屁股是否上下跳
local Cat = require("Game.Cat")

---@type Scene
local scene_
---@type Node
local viewCamera_
---@type Node
local behaviorCamera_
---@type Node
local catNode_

function Start()
    graphics.windowTitle = "Cat Walk Check"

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
    ground.position = Vector3(0, -0.002, 0)
    local gsm = ground:CreateComponent("StaticModel")
    gsm.model = cache:GetResource("Model", "Models/Box.mdl")
    local gmat = Material()
    gmat:SetNumTechniques(1)
    gmat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"), 0, 0)
    gmat:SetShaderParameter("MatDiffColor", Variant(Color(0.42, 0.42, 0.45, 1.0)))
    gsm.material = gmat
    ground.scale = Vector3(10.0, 0.004, 10.0)

    viewCamera_ = scene_:CreateChild("ViewCamera")
    viewCamera_.position = Vector3(1.9, 0.48, 0.0)
    viewCamera_:LookAt(Vector3(0, 0.28, 0))
    local camera = viewCamera_:CreateComponent("Camera")
    camera.fov = 40.0
    camera.farClip = 100.0
    renderer:SetViewport(0, Viewport:new(scene_, camera))

    -- 行为相机放很远，让猫保持巡逻走路状态
    behaviorCamera_ = scene_:CreateChild("BehaviorCamera")
    behaviorCamera_.position = Vector3(60.0, 1.7, 60.0)

    Cat.Build(scene_)
    catNode_ = scene_:GetChild("BlueCat", true)
    SubscribeToEvent("Update", "HandleUpdate")
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    Cat.Update(behaviorCamera_, 1.0 / 30.0)
    if catNode_ ~= nil then
        catNode_.position = Vector3(0, 0, 0)
        catNode_.rotation = Quaternion()
    end
end
