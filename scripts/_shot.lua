-- 临时截图脚本（验证完删除）
local Restaurant = require("Game.Restaurant")
local SkyUtils = require("urhox-libs/Rendering/SkyUtils")

---@type Scene
scene_ = nil

function Start()
    local scene = Scene()
    scene:CreateComponent("Octree")
    scene:CreateComponent("DebugRenderer")

    local lg = scene:CreateChild("LightGroup")
    lg:LoadXML(cache:GetResource("XMLFile", "LightGroup/Daytime.xml"):GetRoot())
    local zone = lg:GetComponent("Zone", true)
    if zone ~= nil then
        zone.vignetteEnabled = true
        zone.vignetteIntensity = 0.8
    end
    SkyUtils.CreateGradientSky(scene, SkyUtils.Presets.Day)

    Restaurant.Build(scene)

    local camNode = scene:CreateChild("Camera")
    camNode.position = Vector3(2.2, 1.65, 3.35)
    camNode.rotation = Quaternion(-4, 90, 0)
    local cam = camNode:CreateComponent("Camera")
    cam.fov = 62.0
    cam.nearClip = 0.15
    cam.farClip = 300.0
    renderer:SetViewport(0, Viewport:new(scene, cam))

    scene_ = scene
end
