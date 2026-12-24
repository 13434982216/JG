function Start()
    local scene = Scene()
    scene:CreateComponent("Octree")
    local zn = scene:CreateChild("Zone")
    local zone = zn:CreateComponent("Zone")
    zone.backgroundColor = Color(0.35, 0.28, 0.22, 1)
    zone.ambientColor = Color(0.7, 0.65, 0.6, 1)
    zone.fogColor = Color(0.35, 0.28, 0.22, 1)
    zone.fogStart = 50.0
    zone.fogEnd = 100.0
    local ln = scene:CreateChild("Sun")
    ln.rotation = Quaternion(35, Vector3(1,0,0.4))
    local light = ln:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.color = Color(1.0, 0.92, 0.82, 1)
    light.castShadows = false
    local camNode = scene:CreateChild("Cam")
    camNode.position = Vector3(0, 1.1, 4.6)
    local cam = camNode:CreateComponent("Camera")
    cam.nearClip = 0.1; cam.farClip = 100; cam.fov = 36
    camNode:LookAt(Vector3(0, 0.95, 0))
    renderer:SetViewport(0, Viewport:new(scene, cam))
    local fn = scene:CreateChild("Floor"); fn.position = Vector3(0, -0.01, 0); fn.scale = Vector3(8, 0.02, 8)
    local fm = fn:CreateComponent("StaticModel"); fm:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
    local mat = Material:new(); mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    mat:SetShaderParameter("MatDiffColor", Variant(Color(0.30,0.22,0.16,1))); mat:SetShaderParameter("MatSpecColor", Variant(Color(0.2,0.2,0.2,1))); mat:SetShaderParameter("Roughness", Variant(0.85)); fm:SetMaterial(mat)
    -- red cube at y=1.5 center for reference
    local cn = scene:CreateChild("Cube"); cn.position = Vector3(0, 1.6, 1.0); cn.scale = Vector3(0.2,0.2,0.2)
    local cm = cn:CreateComponent("StaticModel"); cm:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
    local rmat = Material:new(); rmat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    rmat:SetShaderParameter("MatDiffColor", Variant(Color(0.9,0.1,0.1,1))); rmat:SetShaderParameter("Roughness", Variant(0.5)); cm:SetMaterial(rmat)
    local defs = {
        { "51c12deaac074882bdca9f4afcd0bd8d", -0.55, 1.75 },
        { "30c94588db7a4e5785ea51070113566e", 0.55, 1.62 },
    }
    for i, d in ipairs(defs) do
        local id, x, h = d[1], d[2], d[3]
        local holder = scene:CreateChild("Holder" .. i)
        holder.position = Vector3(x, 0, 0)
        local pr = holder:CreateComponent("PrefabReference")
        pr:SetPrefab("model/" .. id .. "/Prefabs/" .. id .. ".prefab")
        local inst = pr:GetInstanceNode()
        if inst then
            inst.position = Vector3(0, h * 0.5, 0)
            inst.rotation = Quaternion(-90, Vector3.UP)
            inst.scale = Vector3(h, h, h)
            local sm = inst:GetComponent("StaticModel")
            print("inst", i, "model=", sm and sm:GetModel() ~= nil, "mat=", sm and tostring(sm:GetMaterial(0)))
            if sm and sm:GetMaterial(0) then
                local tex = cache:GetResource("Texture2D", "model/" .. id .. "/Textures/" .. id .. "_00_D.jpg")
                local ntex = cache:GetResource("Texture2D", "model/" .. id .. "/Textures/" .. id .. "_00_N.png")
                print("  direct tex=", tex ~= nil, "ntex=", ntex ~= nil)
                local m = Material:new()
                m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
                m:SetTexture(TU_DIFFUSE, tex)
                m:SetShaderParameter("MatDiffColor", Variant(Color(1,1,1,1)))
                m:SetShaderParameter("Metallic", Variant(0.0))
                m:SetShaderParameter("Roughness", Variant(0.8))
                m:SetShaderParameter("MatSpecColor", Variant(Color(0.2,0.2,0.2,1)))
                sm:SetMaterial(m)
                m:SetShaderParameter("Roughness", Variant(0.8))
                m:SetShaderParameter("MatDiffColor", Variant(Color(1,1,1,1)))
                m:SetShaderParameter("MatSpecColor", Variant(Color(0.2,0.2,0.2,1)))
                print("  mat tech=", m:GetTechnique(0) ~= nil, "tex=", m:GetTexture(TU_DIFFUSE) ~= nil, "name=", m:GetTexture(TU_DIFFUSE) and m:GetTexture(TU_DIFFUSE):GetName())
            end
        end
    end
end
