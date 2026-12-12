-- 临时验证：勾猪脚 → 剁四刀 → 装盘，停在装盘后截图
local Materials = require("Game.Materials")
local Decals = require("Game.Decals")
local Kitchen = require("Game.Kitchen")
local Tray = require("Game.Tray")

local frame_ = 0
local plated_ = false
local FREEZE_AT = 320
local frozen_ = false
---@type Node|nil
local cameraNode_ = nil

function Start()
    local scene_ = Scene()
    scene_:CreateComponent("Octree")

    local zoneNode = scene_:CreateChild("Zone")
    local zone = zoneNode:CreateComponent("Zone")
    zone.boundingBox = BoundingBox(Vector3(-50, -50, -50), Vector3(50, 50, 50))
    zone.ambientColor = Color(0.75, 0.75, 0.78)
    zone.fogEnabled = false

    local lightNode = scene_:CreateChild("KeyLight")
    lightNode.rotation = Quaternion(-60, 15, 0)
    local light = lightNode:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.brightness = 1.25

    local mats = Materials.Create()
    local atlas = Decals.Create()
    local root = scene_:CreateChild("KitchenRoot")
    Kitchen.Build(root, mats, atlas)

    local cameraNode = scene_:CreateChild("ProbeCamera")
    cameraNode.position = Vector3(10.95, 1.40, 3.86)
    cameraNode.rotation = Quaternion(30, 90, 0)
    local camera = cameraNode:CreateComponent("Camera")
    camera.fov = 55.0
    camera.nearClip = 0.03
    cameraNode_ = cameraNode
    renderer:SetViewport(0, Viewport:new(scene_, camera))

    SubscribeToEvent("Update", "HandleUpdate")
end

function HandleUpdate(eventType, eventData)
    frame_ = frame_ + 1
    if frozen_ then
        return
    end
    if frame_ >= FREEZE_AT then
        frozen_ = true
        print(string.format("[Probe] freeze at %d, pieces=%d, onBoard=%s",
            frame_, Kitchen.ChoppedPieceCount(), tostring(Tray.IsOnBoard())))
        return
    end
    local dt = 1.0 / 60.0
    Kitchen.UpdateProps(dt)
    if cameraNode_ ~= nil then
        Tray.Update(dt, cameraNode_)
    end
    if frame_ == 2 then
        Kitchen.HookTrotter()
    end
    if frame_ > 20 and not plated_ then
        Kitchen.ChopTrotter()
    end
    if not plated_ and frame_ > 260 and Kitchen.ChoppedPieceCount() >= 4 then
        plated_ = Kitchen.PlateTrotter()
        if plated_ then
            print(string.format("[Probe] plate at %d", frame_))
        end
    end
end
