-- 临时验证：只搭厨房，检查台面菜篮与灶台墙面的调料架
local Materials = require("Game.Materials")
local Decals = require("Game.Decals")
local Kitchen = require("Game.Kitchen")

function Start()
    local scene_ = Scene()
    scene_:CreateComponent("Octree")

    local zoneNode = scene_:CreateChild("Zone")
    local zone = zoneNode:CreateComponent("Zone")
    zone.boundingBox = BoundingBox(Vector3(-50, -50, -50), Vector3(50, 50, 50))
    zone.ambientColor = Color(0.55, 0.55, 0.58)
    zone.fogEnabled = false

    local lightNode = scene_:CreateChild("KeyLight")
    lightNode.rotation = Quaternion(-50, 20, 0)
    local light = lightNode:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.brightness = 1.1

    local mats = Materials.Create()
    local atlas = Decals.Create()
    local root = scene_:CreateChild("KitchenRoot")
    Kitchen.Build(root, mats, atlas)

    local cameraNode = scene_:CreateChild("ProbeCamera")
    cameraNode.position = Vector3(10.55, 1.68, 5.92)
    cameraNode:LookAt(Vector3(11.45, 1.04, 5.92), Vector3.UP)
    local camera = cameraNode:CreateComponent("Camera")
    camera.fov = 52.0
    camera.nearClip = 0.05
    renderer:SetViewport(0, Viewport:new(scene_, camera))
    print("[ProbeKitchen] 场景已就绪")
end
