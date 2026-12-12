-- 临时验证：自动勾一只猪脚到菜板并连剁，检查刀数与切块效果
local Materials = require("Game.Materials")
local Decals = require("Game.Decals")
local Kitchen = require("Game.Kitchen")

local frame_ = 0

function Start()
    local scene_ = Scene()
    scene_:CreateComponent("Octree")

    local zoneNode = scene_:CreateChild("Zone")
    local zone = zoneNode:CreateComponent("Zone")
    zone.boundingBox = BoundingBox(Vector3(-50, -50, -50), Vector3(50, 50, 50))
    zone.ambientColor = Color(0.6, 0.6, 0.62)
    zone.fogEnabled = false

    local lightNode = scene_:CreateChild("KeyLight")
    lightNode.rotation = Quaternion(-60, 15, 0)
    local light = lightNode:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.brightness = 1.2

    local mats = Materials.Create()
    local atlas = Decals.Create()
    local root = scene_:CreateChild("KitchenRoot")
    Kitchen.Build(root, mats, atlas)

    local cameraNode = scene_:CreateChild("ProbeCamera")
    cameraNode.position = Vector3(10.55, 1.72, 3.92)
    cameraNode:LookAt(Vector3(11.5, 1.02, 3.88), Vector3.UP)
    local camera = cameraNode:CreateComponent("Camera")
    camera.fov = 48.0
    camera.nearClip = 0.05
    renderer:SetViewport(0, Viewport:new(scene_, camera))

    SubscribeToEvent("Update", "HandleUpdate")
end

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    frame_ = frame_ + 1
    Kitchen.UpdateProps(dt)
    if frame_ == 2 then
        Kitchen.HookTrotter()
    end
    if frame_ >= 8 and frame_ <= 210 and frame_ % 8 == 0 then
        Kitchen.ChopTrotter()
    end
end
