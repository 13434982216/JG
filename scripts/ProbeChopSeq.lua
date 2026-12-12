-- 临时验证：自动勾一只猪脚到菜板并连剁，用固定步长推进，便于按帧截图
local Materials = require("Game.Materials")
local Decals = require("Game.Decals")
local Kitchen = require("Game.Kitchen")

local frame_ = 0
local lastCount_ = 0
-- 停在指定帧，便于在任意绝对帧截图（启动耗时每次不同）
local FREEZE_AT = 212
local frozen_ = false
---@type Node|nil
local root_ = nil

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
    root_ = root
    Kitchen.Build(root, mats, atlas)

    local cameraNode = scene_:CreateChild("ProbeCamera")
    cameraNode.position = Vector3(10.72, 1.62, 3.98)
    cameraNode:LookAt(Vector3(11.5, 1.03, 3.9), Vector3.UP)
    local camera = cameraNode:CreateComponent("Camera")
    camera.fov = 52.0
    camera.nearClip = 0.03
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
        if root_ ~= nil then
            for i = 0, root_.numChildren - 1 do
                local child = root_:GetChild(i)
                local n = child.name
                if n:sub(1, 12) == "ChoppedPiece" or n:find("^BraisedPork") or n:find("Trotter") then
                    local p = child.worldPosition
                    print(string.format("[Probe] node=%s enabled=%s pos=%.3f,%.3f,%.3f scale=%s",
                        n, tostring(child.enabled), p.x, p.y, p.z, tostring(child.scale)))
                end
            end
        end
        return
    end
    local dt = 1.0 / 60.0
    Kitchen.UpdateProps(dt)
    if frame_ == 2 then
        Kitchen.HookTrotter()
        print("[Probe] hook")
    end
    if frame_ > 20 and Kitchen.ChopTrotter() then
        local filled, total = Kitchen.GetChopProgress()
        print(string.format("[Probe] frame=%d chop start %d/%d", frame_, filled, total))
    end
    local count = Kitchen.ChoppedPieceCount()
    if count ~= lastCount_ then
        lastCount_ = count
        print(string.format("[Probe] frame=%d pieces=%d", frame_, count))
    end
end
