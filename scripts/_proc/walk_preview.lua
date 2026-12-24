-- 临时预览：独立小场景，4 个走路相位并排展示 CustomerWalk 顶点动画
local CUSTOMER_IDS = {
    "51c12deaac074882bdca9f4afcd0bd8d",
    "30c94588db7a4e5785ea51070113566e",
}

local scene_
local phaseTime_ = 0.0

function Start()
    scene_ = Scene()
    scene_:CreateComponent("Octree")

    local zoneNode = scene_:CreateChild("Zone")
    local zone = zoneNode:CreateComponent("Zone")
    zone.ambientColor = Color(0.35, 0.36, 0.42)
    zone.fogColor = Color(0.05, 0.06, 0.09)
    zone.fogStart = 20.0
    zone.fogEnd = 60.0

    local lightNode = scene_:CreateChild("Light")
    lightNode.position = Vector3(2.0, 5.0, 4.0)
    local light = lightNode:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.color = Color(1.0, 0.95, 0.88)
    light.brightness = 1.1
    lightNode.rotation = Quaternion(55.0, 25.0, 0.0)

    local ground = scene_:CreateChild("Ground")
    ground.position = Vector3(0.0, -0.05, 0.0)
    local gsm = ground:CreateComponent("StaticModel")
    gsm.model = cache:GetResource("Model", "Models/Box.mdl")
    ground.scale = Vector3(10.0, 0.1, 10.0)
    local gmat = Material:new()
    gmat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    gmat:SetShaderParameter("MatDiffColor", Variant(Color(0.22, 0.24, 0.28, 1.0)))
    gmat:SetShaderParameter("Roughness", Variant(0.9))
    gsm:SetMaterial(gmat)

    local camNode = scene_:CreateChild("Camera")
    camNode.position = Vector3(0.0, 1.15, 4.2)
    camNode:LookAt(Vector3(0.0, 0.95, 0.0))
    local camera = camNode:CreateComponent("Camera")
    camera.fov = 40.0
    camera.nearClip = 0.1
    camera.farClip = 60.0
    renderer:SetViewport(0, Viewport:new(scene_, camera))

    local phases = { 0.0, math.pi * 0.5, math.pi, math.pi * 1.5 }
    for i = 1, 4 do
        local gi = (i % 2 == 0) and 2 or 1
        local id = CUSTOMER_IDS[gi]
        local node = scene_:CreateChild("Customer" .. i)
        local h = (gi == 2) and 1.62 or 1.76
        node.position = Vector3(-2.4 + (i - 1) * 1.6, h * 0.5, 0.0)
        node.scale = Vector3(h, h, h)
        -- 模型默认朝 -X；绕 Y 转 180° 让侧面朝向相机
        node.rotation = Quaternion(180.0, Vector3.UP)
        local sm = node:CreateComponent("StaticModel")
        sm.model = cache:GetResource("Model", "model/" .. id .. "/Meshes/" .. id .. ".mdl")
        sm.castShadows = true
        local mat = Material:new()
        local ok = mat:SetSurfaceShader("Shaders/BLGL/CustomerWalk.shader")
        local texOk = mat:SetSurfaceTexture("albedo_map",
            cache:GetResource("Texture2D", "model/" .. id .. "/Textures/" .. id .. "_00_D.jpg"))
        print(string.format("[walkpreview] i=%d shader=%s tex=%s", i, tostring(ok), tostring(texOk)))
        mat:SetShaderParameter("roughness_value", Variant(0.82))
        mat:SetShaderParameter("walk_phase", Variant(phases[i]))
        mat:SetShaderParameter("walk_amount", Variant(1.0))
        sm:SetMaterial(mat)
    end

    SubscribeToEvent("Update", "HandleUpdate")
end

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    phaseTime_ = phaseTime_ + dt
end
