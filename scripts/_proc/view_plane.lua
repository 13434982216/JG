function Start()
    local scene = Scene()
    scene:CreateComponent("Octree")
    local zn = scene:CreateChild("Zone"); local zone = zn:CreateComponent("Zone")
    zone.backgroundColor = Color(0.08,0.06,0.05,1); zone.ambientColor = Color(0.9,0.85,0.8,1)
    local ln = scene:CreateChild("Sun"); ln.rotation = Quaternion(30, Vector3(1,0,0.2))
    local light = ln:CreateComponent("Light"); light.lightType = LIGHT_DIRECTIONAL; light.color = Color(1,1,1,1)
    local camNode = scene:CreateChild("Cam"); camNode.position = Vector3(0, 1.0, -3.2)
    local cam = camNode:CreateComponent("Camera"); cam.fov = 45; cam.nearClip = 0.1; cam.farClip = 100
    camNode:LookAt(Vector3(0, 1.0, 0))
    renderer:SetViewport(0, Viewport:new(scene, cam))
    local function sign(path, x, rot180, tint)
        local node = scene:CreateChild("Sign")
        node.position = Vector3(x, 1.0, 0)
        if rot180 then node.rotation = Quaternion(180, Vector3.UP) end
        local sm = node:CreateComponent("StaticModel")
        sm:SetModel(PlaneGeometry(1.4, 0.875):ToModel())
        local m = Material:new()
        m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
        m:SetTexture(TU_DIFFUSE, cache:GetResource("Texture2D", path))
        m:SetShaderParameter("MatDiffColor", Variant(tint or Color(1,1,1,1)))
        m:SetShaderParameter("MatEmissiveColor", Variant(Color(0.2,0.2,0.2,1)))
        m.cullMode = CULL_NONE
        sm:SetMaterial(m)
    end
    sign("image/front_bbq/bbq_sign_A_flipv.png", -1.6, false, Color(1,0.5,0.5,1))       -- 左：原图 不旋转
    sign("image/front_bbq/bbq_sign_A_rot180.png", 0.0, true, Color(0.5,1,0.5,1))    -- 中：翻转图 不旋转
    sign("image/front_bbq/bbq_sign_A.png", 1.6, false, Color(0.5,0.6,1,1))         -- 右：原图 转180
end
