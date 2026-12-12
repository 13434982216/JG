-- 临时验证：自动勾猪脚→剁→装盘→端起→放进已有展示菜的餐槽（合并）
local Materials = require("Game.Materials")
local Decals = require("Game.Decals")
local Kitchen = require("Game.Kitchen")
local Tray = require("Game.Tray")

local frame_ = 0
local plated_ = false
local grabbed_ = false
local placed_ = false
---@type Node|nil
local cameraNode_ = nil

function Start()
    local scene_ = Scene()
    scene_:CreateComponent("Octree")

    local zoneNode = scene_:CreateChild("Zone")
    local zone = zoneNode:CreateComponent("Zone")
    zone.boundingBox = BoundingBox(Vector3(-50, -50, -50), Vector3(50, 50, 50))
    zone.ambientColor = Color(0.6, 0.6, 0.62)
    zone.fogEnabled = false

    local lightNode = scene_:CreateChild("KeyLight")
    lightNode.rotation = Quaternion(-60, 15, 0)
    local light = lightNode:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.brightness = 1.2

    local mats = Materials.Create()
    local atlas = Decals.Create()
    local root = scene_:CreateChild("KitchenRoot")
    Kitchen.Build(root, mats, atlas)

    local cameraNode = scene_:CreateChild("ProbeCamera")
    cameraNode.position = Vector3(7.15, 1.62, 0.52)
    cameraNode:LookAt(Vector3(6.45, 1.06, 0.52), Vector3.UP)
    local camera = cameraNode:CreateComponent("Camera")
    camera.fov = 50.0
    camera.nearClip = 0.05
    cameraNode_ = cameraNode
    renderer:SetViewport(0, Viewport:new(scene_, camera))

    SubscribeToEvent("Update", "HandleUpdate")
end

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    frame_ = frame_ + 1
    Kitchen.UpdateProps(dt)
    if cameraNode_ ~= nil then
        Tray.Update(dt, cameraNode_)
    end
    if frame_ == 2 then
        Kitchen.HookTrotter()
    end
    if frame_ % 8 == 0 and frame_ <= 220 then
        Kitchen.ChopTrotter()
    end
    if frame_ > 50 and not plated_ and not Tray.IsBusy() and not Tray.IsOnBoard()
        and Kitchen.ChoppedPieceCount() > 0 then
        plated_ = Kitchen.PlateTrotter()
    end
    if plated_ and not grabbed_ and Tray.IsOnBoard() and Tray.PieceCount() > 0 then
        grabbed_ = Tray.Grab()
    end
    if grabbed_ and not placed_ and Tray.IsCarried() then
        placed_ = Tray.Place(2)
    end
end
