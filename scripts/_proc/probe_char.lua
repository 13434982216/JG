function Start()
    local ok, err = pcall(function()
        local scene = Scene()
        local n = scene:CreateChild("Holder")
        local pr = n:CreateComponent("PrefabReference")
        local okSet, setErr = pcall(function() pr:SetPrefab("uuid://DEkZaUTQvLlCdjdIzpnHa4n-") end)
        print("SetPrefab ok=", okSet, setErr)
        local inst = pr:GetInstanceNode()
        print("inst=", inst, "children=", inst and inst:GetNumChildren() or -1)
        local function dump(node, depth)
            print(string.rep("  ", depth) .. "node " .. node.name .. " pos=" .. tostring(node.position) .. " scl=" .. tostring(node.scale))
            local am = node:GetComponent("AnimatedModel")
            if am then
                local m = am.model
                print("    AnimatedModel model=", m ~= nil, "numGeoms=", m and m:GetNumGeometries() or -1)
                if m then
                    local bb = m.boundingBox
                    print("    bbox min=" .. tostring(bb.min) .. " max=" .. tostring(bb.max) .. " size=" .. tostring(bb.size))
                end
                local skel = am.skeleton
                print("    skeleton=", skel ~= nil, "numBones=", skel and skel.numBones or -1)
                if skel then
                    for i = 0, math.min(skel.numBones - 1, 80) do
                        local b = skel:GetBone(i)
                        if b then print("      bone " .. i .. " name=" .. tostring(b.name) .. " node=" .. tostring(b.node and b.node.name)) end
                    end
                end
            end
            for i = 0, node:GetNumChildren() - 1 do dump(node:GetChild(i), depth + 1) end
        end
        if inst then dump(inst, 0) end
    end)
    print("probe done ok=", ok, err)
    engine:Exit()
end
