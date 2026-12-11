-- 临时验证：只搭三只快餐盘，快速看成品菜贴图摆盘
local Tray = require("Game.Tray")
local Dishes = require("Game.Dishes")

function Start()
    local scene_ = Scene()
    scene_:CreateComponent("Octree")

    local zoneNode = scene_:CreateChild("Zone")
    local zone = zoneNode:CreateComponent("Zone")
    zone.boundingBox = BoundingBox(Vector3(-100, -100, -100), Vector3(100, 100, 100))
    zone.ambientColor = Color(0.55, 0.55, 0.58)
    zone.fogEnabled = false

    local lightNode = scene_:CreateChild("KeyLight")
    lightNode.rotation = Quaternion(-55, 25, 0)
    local light = lightNode:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.brightness = 1.1

    local trayMat = Material:new()
    trayMat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    trayMat:SetShaderParameter("MatDiffColor", Variant(Color(0.85, 0.55, 0.12, 1.0)))
    trayMat:SetShaderParameter("Metallic", Variant(0.0))
    trayMat:SetShaderParameter("Roughness", Variant(0.45))
    local mats = { accentYellow = trayMat } --[[@as GameMaterials]]

    local root = scene_:CreateChild("DishRoot")
    ---@type { x: number, z: number }[]
    local slots = {}
    for i = 1, 4 do
        slots[i] = { x = 0, z = -0.62 + (i - 1) * 0.62 }
    end
    Tray.Init(root, mats, slots)
    Dishes.Build(root, mats, slots)

    local cameraNode = scene_:CreateChild("ProbeCamera")
    cameraNode.position = Vector3(1.15, 1.38, 0.31)
    cameraNode:LookAt(Vector3(0, 1.06, 0.31), Vector3.UP)
    local camera = cameraNode:CreateComponent("Camera")
    camera.fov = 55.0
    camera.nearClip = 0.05
    renderer:SetViewport(0, Viewport:new(scene_, camera))
    print("[ProbeFast] 场景已就绪")
end
