-- 入口：先显示加载页，预下载并预加载全部图片、模型贴图与音效，完成后再搭建 3D 场景进入游戏。
local LoadingScreen = require("Game.LoadingScreen")
local HouseScene = require("HouseScene")

local entered_ = false

local function EnterGame()
    if entered_ then
        return
    end
    entered_ = true
    print("[main] 资源加载完成，开始搭建场景")
    HouseScene.Start()
    LoadingScreen.Hide()
end

function Start()
    LoadingScreen.Show(EnterGame)
    SubscribeToEvent("Update", "HandleLoadingUpdate")
end

---@param eventType string
---@param eventData UpdateEventData
function HandleLoadingUpdate(eventType, eventData)
    if entered_ then
        return
    end
    local dt = eventData["TimeStep"]:GetFloat()
    LoadingScreen.Update(dt)
end

function Stop()
    -- HouseScene 材质由场景组件持有；停止阶段无需手动释放资源。
end
