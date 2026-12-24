-- 临时探针：统计顾客模型手臂/躯干在 z 方向上的间隙
function Start()
    local ok, err = pcall(function()
        local paths = {
            "model/51c12deaac074882bdca9f4afcd0bd8d/Meshes/51c12deaac074882bdca9f4afcd0bd8d.mdl",
            "model/30c94588db7a4e5785ea51070113566e/Meshes/30c94588db7a4e5785ea51070113566e.mdl",
        }
        for _, path in ipairs(paths) do
            local model = cache:GetResource("Model", path)
            print("=== " .. path)
            local geo = model:GetGeometry(0, 0)
            local vb = geo:GetVertexBuffer(0)
            local vc = vb:GetVertexCount()
            local vs = vb:GetVertexSize()
            local buf = vb:GetData()
            -- 只统计右半侧 z>0，按 y 分层，对 |z| 做 0.02 分箱
            local layers = {}
            for i = 0, 4 do layers[i] = {} end
            for v = 0, vc - 1 do
                buf:Seek(v * vs)
                local x = buf:ReadFloat()
                local y = buf:ReadFloat()
                local z = buf:ReadFloat()
                if z > 0 then
                    local li = math.floor((y + 0.2) / 0.1)
                    if li >= 0 and li <= 4 then
                        local bi = math.floor(z / 0.02)
                        layers[li][bi] = (layers[li][bi] or 0) + 1
                    end
                end
            end
            for li = 4, 0, -1 do
                local parts = {}
                for bi = 0, 12 do
                    local c = layers[li][bi]
                    if c ~= nil then
                        parts[#parts + 1] = string.format("%.2f:%d", bi * 0.02, c)
                    end
                end
                print(string.format("y[%.1f..%.1f] %s", li * 0.1 - 0.2, (li + 1) * 0.1 - 0.2, table.concat(parts, " ")))
            end
        end
    end)
    if not ok then print("[inspect] ERR " .. tostring(err)) end
    engine:Exit()
end
