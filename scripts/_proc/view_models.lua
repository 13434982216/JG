function Start()
    local scene = Scene()
    scene:CreateComponent("Octree")
    local zn = scene:CreateChild("Zone")
    local zone = zn:CreateComponent("Zone")
    zone.backgroundColor = Color(0.06, 0.05, 0.045, 1)
    zone.ambientColor = Color(0.55, 0.5, 0.46, 1)
    local ln = scene:CreateChild("Sun")
    ln.rotation = Quaternion(35, Vector3(1,0,0.4))
    local light = ln:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.color = Color(1.0, 0.92, 0.82, 1)
    local camNode = scene:CreateChild("Cam")
    camNode.position = Vector3(0, 1.1, 3.1)
    local cam = camNode:CreateComponent("Camera")
    cam.nearClip = 0.1; cam.farClip = 100; cam.fov = 38
    camNode:LookAt(Vector3(0, 0.95, 0))
    renderer:SetViewport(0, Viewport:new(scene, cam))
    local fn = scene:CreateChild("Floor"); fn.position = Vector3(0, -0.01, 0); fn.scale = Vector3(6, 0.02, 6)
    local fm = fn:CreateComponent("StaticModel"); fm:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
    local mat = Material:new(); mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    mat:SetShaderParameter("MatDiffColor", Variant(Color(0.3,0.22,0.16,1))); mat:SetShaderParameter("Roughness", Variant(0.85)); fm:SetMaterial(mat)
    local defs = {
        { "51c12deaac074882bdca9f4afcd0bd8d", -0.55, 1.75 },
        { "30c94588db7a4e5785ea51070113566e", 0.55, 1.62 },
    }
    for i, d in ipairs(defs) do
        local id, x, h = d[1], d[2], d[3]
        local node = scene:CreateChild("Char" .. i)
        node.position = Vector3(x, h * 0.5, 0)
        node.rotation = Quaternion(90, Vector3.UP)
        node.scale = Vector3(h, h, h)
        local sm = node:CreateComponent("StaticModel")
        sm:SetModel(cache:GetResource("Model", "model/" .. id .. "/Meshes/" .. id .. ".mdl"))
        local m = Material:new()
        m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiffNormal.xml"))
        m:SetTexture(TU_DIFFUSE, cache:GetResource("Texture2D", "model/" .. id .. "/Textures/" .. id .. "_00_D.jpg"))
        m:SetTexture(TU_NORMAL, cache:GetResource("Texture2D", "model/" .. id .. "/Textures/" .. id .. "_00_N.png"))
        m:SetShaderParameter("MatDiffColor", Variant(Color(1,1,1,1)))
        m:SetShaderParameter("MatSpecColor", Variant(Color(0.25,0.25,0.25,1)))
        m:SetShaderParameter("Metallic", Variant(0.0))
        m:SetShaderParameter("Roughness", Variant(0.78))
        sm:SetMaterial(m)
    end
end
