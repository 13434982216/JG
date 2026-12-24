function Start()
    local models = {
        { "m", "model/51c12deaac074882bdca9f4afcd0bd8d/Meshes/51c12deaac074882bdca9f4afcd0bd8d.mdl" },
        { "f", "model/30c94588db7a4e5785ea51070113566e/Meshes/30c94588db7a4e5785ea51070113566e.mdl" },
    }
    for _, m in ipairs(models) do
        local mdl = cache:GetResource("Model", m[2])
        print(m[1], "model=", mdl ~= nil)
        if mdl then
            local bb = mdl.boundingBox
            print("  bbox min=" .. tostring(bb.min) .. " max=" .. tostring(bb.max) .. " size=" .. tostring(bb.size))
            print("  geoms=", mdl:GetNumGeometries())
        end
    end
    engine:Exit()
end
