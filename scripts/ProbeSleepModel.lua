-- 临时探查：查看生成的蜷睡猫模型
local MODEL_PATH = "model/705fb17ffe304228b313101b940c990d/Meshes/705fb17ffe304228b313101b940c990d.mdl"
local MATERIAL_PATH = "model/705fb17ffe304228b313101b940c990d/Materials/705fb17ffe304228b313101b940c990d_00_tripo_material_cd0bc5bb-784b-4e6c-be13-e0e9c588eb03.xml"

---@type Scene|nil
local scene_ = nil

function Start()
    local model = cache:GetResource("Model", MODEL_PATH)
    local material = cache:GetResource("Material", MATERIAL_PATH)
    print(string.format("[睡猫] model=%s material=%s", tostring(model ~= nil), tostring(material ~= nil)))
    if model == nil then
        return
    end
    local bb = model:GetBoundingBox()
    print(string.format("[睡猫] bbox min=(%.2f,%.2f,%.2f) max=(%.2f,%.2f,%.2f)",
        bb.min.x, bb.min.y, bb.min.z, bb.max.x, bb.max.y, bb.max.z))

    scene_ = Scene()
    scene_:CreateComponent("Octree")
    local zone = scene_:CreateComponent("Zone")
    zone.ambientColor = Color(0.75, 0.75, 0.8)
    zone.ambientSource = AMBIENT_COLOR

    local ln = scene_:CreateChild("Sun")
    ln.rotation = Quaternion(45, 30, 0)
    local light = ln:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.brightness = 1.5

    local yaws = { 0, 90, 180, 270 }
    for i, yaw in ipairs(yaws) do
        local node = scene_:CreateChild("SleepCat" .. i)
        node.position = Vector3((i - 2.5) * 1.1, 0, 0)
        node.rotation = Quaternion(yaw, Vector3.UP)
        local sm = node:CreateComponent("StaticModel")
        sm.model = model
        sm.material = material
    end

    local cameraNode = scene_:CreateChild("Camera")
    cameraNode.position = Vector3(0, 1.0, 3.2)
    cameraNode.rotation = Quaternion(25, 180, 0)
    local camera = cameraNode:CreateComponent("Camera")
    camera.fov = 60.0
    camera.nearClip = 0.05
    renderer:SetViewport(0, Viewport:new(scene_, camera))
end
