local Cat = require("Game.Cat")

function Start()
    local ok, err = pcall(function()
        local scene = Scene()
        scene:CreateComponent("Octree")
        local root = scene:CreateChild("Root")
        Cat.Build(root)

        local cam = scene:CreateChild("Cam")
        cam.position = Vector3(0, 1.6, 0)

        local dt = 1.0 / 60.0
        local catNode = root:GetChild("BlueCat", true)
        local BED_X, BED_Z = 10.0, 7.52
        for i = 1, 60 * 80 do
            Cat.Update(cam, dt)
            if i % 60 == 0 then
                local p = catNode.position
                local d = math.sqrt((BED_X - p.x) ^ 2 + (BED_Z - p.z) ^ 2)
                print(string.format("[sim] t=%5.1fs pos=(%6.2f,%6.2f) distToBed=%.3f", i * dt, p.x, p.z, d))
            end
        end
    end)
    if not ok then print("[sim] ERROR: " .. tostring(err)) end
    engine:Exit()
end
