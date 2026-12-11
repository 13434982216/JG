-- 临时验证脚本：看货架下的钢丝网盆猫窝，并模拟猫的行为
local Materials = require("Game.Materials")
local Decals = require("Game.Decals")
local Kitchen = require("Game.Kitchen")
local Cat = require("Game.Cat")

---@type Scene|nil
local scene_ = nil
---@type Node|nil
local cameraNode_ = nil
---@type Node|nil
local catNode_ = nil

local BED_X, BED_Z = 9.0, 7.60

function Start()
    scene_ = Scene()
    scene_:CreateComponent("Octree")

    local lightGroup = scene_:CreateChild("LightGroup")
    lightGroup:LoadXML(cache:GetResource("XMLFile", "LightGroup/Night.xml"):GetRoot())

    cameraNode_ = scene_:CreateChild("Camera")
    cameraNode_.position = Vector3(BED_X, 0.72, 6.35)
    cameraNode_.rotation = Quaternion(0, 0, 0)
    local camera = cameraNode_:CreateComponent("Camera")
    camera.fov = 70.0
    camera.nearClip = 0.1
    camera.farClip = 300.0
    audio.listener = cameraNode_:CreateComponent("SoundListener") --[[@as SoundListener]]
    renderer:SetViewport(0, Viewport:new(scene_, camera))

    -- 验证用补光，方便看清猫的睡姿（不进游戏）
    local inspectLightNode = scene_:CreateChild("InspectLight")
    inspectLightNode.position = Vector3(BED_X, 1.35, 6.5)
    local inspectLight = inspectLightNode:CreateComponent("Light")
    inspectLight.lightType = LIGHT_POINT
    inspectLight.color = Color(1.0, 0.94, 0.85)
    inspectLight.brightness = 2.0
    inspectLight.range = 2.0

    local mats = Materials.Create()
    local atlas = Decals.Create()
    local root = scene_:CreateChild("Restaurant")
    Kitchen.Build(root, mats, atlas)
    Cat.Build(root)

    catNode_ = scene_:GetChild("BlueCat", true)
    if catNode_ == nil then
        print("[验证] 找不到蓝猫节点")
        return
    end

    local src = catNode_:GetComponent("SoundSource3D")
    if src ~= nil then
        print(string.format("[验证] 猫叫声源=SoundSource3D near=%.1f far=%.1f",
            src:GetNearDistance(), src:GetFarDistance()))
    else
        print("[验证] 猫身上没有 SoundSource3D")
    end
    print(string.format("[验证] 音频监听器=%s", tostring(audio.listener ~= nil)))

    -- 玩家远离时模拟 4 分钟：猫应该大部分时间团在窝里，偶尔出去走
    local simCam = scene_:CreateChild("SimCamera")
    simCam.position = Vector3(0, 1.7, 0)
    local atBedSeconds = 0
    local awaySeconds = 0
    local trips = 0
    local wasAway = false
    local maxAway = 0.0
    local totalFrames = 4 * 60 * 20
    for i = 1, totalFrames do
        Cat.Update(simCam, 0.05)
        local p = catNode_.position
        local dx = p.x - BED_X
        local dz = p.z - BED_Z
        local d = math.sqrt(dx * dx + dz * dz)
        if d > 0.4 then
            awaySeconds = awaySeconds + 0.05
            maxAway = math.max(maxAway, d)
            if not wasAway then
                trips = trips + 1
                wasAway = true
            end
        else
            atBedSeconds = atBedSeconds + 0.05
            wasAway = false
        end
    end
    print(string.format("[验证] 模拟 240s：在窝 %.0fs，外出 %.0fs，出窝 %d 次，最远 %.2fm",
        atBedSeconds, awaySeconds, trips, maxAway))

    -- 若正走到一半，继续模拟到回窝再截图
    for _ = 1, 200 do
        local p = catNode_.position
        local dx = p.x - BED_X
        local dz = p.z - BED_Z
        if math.sqrt(dx * dx + dz * dz) <= 0.1 then
            break
        end
        for _ = 1, 20 do
            Cat.Update(simCam, 0.05)
        end
    end
    local p = catNode_.position
    print(string.format("[验证] 截图时猫位置：%.2f, %.2f, %.2f", p.x, p.y, p.z))
end
