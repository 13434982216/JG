-- 单场景入口：直接加载按用户参考图新建的独立 3D 房屋场景。
-- 房屋场景不加载原餐厅的模块、玩法、UI 或现有布景。
local HouseScene = require("HouseScene")

function Start()
    HouseScene.Start()
end

function Stop()
    -- HouseScene 材质由场景组件持有；停止阶段无需手动释放资源。
end
