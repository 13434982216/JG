-- 临时验证：前台槽里三道成品菜的摆盘效果
local Restaurant = require("Game.Restaurant")

function Start()
    local scene_ = Scene()
    scene_:CreateComponent("Octree")

    local lightGroup = scene_:CreateChild("LightGroup")
    lightGroup:LoadXML(cache:GetResource("XMLFile", "LightGroup/Night.xml"):GetRoot())
    local zone = lightGroup:GetComponent("Zone", true)
    if zone ~= nil then
        zone.ambientColor = Color(0.18, 0.19, 0.22)
        zone.ambientSource = AMBIENT_COLOR
        zone.fogEnabled = false
    end

    local lightNode = scene_:CreateChild("ProbeFill")
    lightNode.rotation = Quaternion(60, 20, 0)
    local light = lightNode:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.brightness = 0.55

    Restaurant.Build(scene_)

    local cameraNode = scene_:CreateChild("ProbeCamera")
    cameraNode.position = Vector3(4.96, 1.72, 1.24)
    cameraNode:LookAt(Vector3(6.45, 1.10, 1.24), Vector3.UP)
    local camera = cameraNode:CreateComponent("Camera")
    camera.fov = 60.0
    camera.nearClip = 0.05
    renderer:SetViewport(0, Viewport:new(scene_, camera))
end
