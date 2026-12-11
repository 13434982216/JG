-- 临时预览入口：三只卤猪脚摆在不同姿态，近距离看造型
local BraisedPork = require("Game.BraisedPork")

---@type Scene
local scene_

function Start()
    scene_ = Scene()
    scene_:CreateComponent("Octree")

    local lightGroup = scene_:CreateChild("LightGroup")
    lightGroup:LoadXML(cache:GetResource("XMLFile", "LightGroup/Daytime.xml"):GetRoot())

    local ground = scene_:CreateChild("Ground")
    ground.position = Vector3(0, 0, 0)
    ground.rotation = Quaternion(90, Vector3.RIGHT)
    local gm = ground:CreateComponent("StaticModel")
    gm.model = PlaneGeometry(4, 4, 1, 1):ToModel()
    local mat = Material:new()
    mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    mat:SetShaderParameter("MatDiffColor", Variant(Color(0.38, 0.38, 0.40)))
    mat:SetShaderParameter("Roughness", Variant(0.8))
    gm.material = mat

    local root = scene_:CreateChild("Props")

    -- 平躺，侧面轮廓 + 分瓣蹄
    BraisedPork.Spawn(root, "TrotterLie", Vector3(-0.30, 0.095, -0.12), Quaternion(90, Vector3.RIGHT), 1.0)
    -- 立起，整体比例与脚踝褶皱
    BraisedPork.Spawn(root, "TrotterStand", Vector3(0.00, 0.0, 0.02), Quaternion(18, Vector3.RIGHT), 1.0)
    -- 切面朝向镜头
    BraisedPork.Spawn(root, "TrotterCut", Vector3(0.27, 0.15, 0.06),
        Quaternion(-90, Vector3.RIGHT) * Quaternion(18, Vector3.UP), 1.0)

    local camNode = scene_:CreateChild("Camera")
    camNode.position = Vector3(0.46, 0.42, 0.70)
    camNode:LookAt(Vector3(-0.02, 0.10, 0.05), Vector3.UP)
    local cam = camNode:CreateComponent("Camera")
    cam.fov = 40.0
    cam.nearClip = 0.02
    renderer:SetViewport(0, Viewport:new(scene_, cam))
    print("[预览] 卤猪脚模型预览场景")
end
