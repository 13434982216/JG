-- 临时截图：动漫画风结账单
local FrontBBQ = require("Game.FrontBBQ")
local FrontBBQHUD = require("Game.FrontBBQHUD")
local Player = require("Game.Player")

V.atFrame(55, function()
    Player.Teleport(0.0, -5.2, math.pi, -0.1)
    FrontBBQ.Update(1 / 60, 0.0, -5.2)
    FrontBBQHUD.SetVisible(true)
    FrontBBQHUD.ShowSummary({
        success = true,
        subtitle = "8 单全部出餐，烤串配酒顾客都自己端走了",
        body = "出餐 8 / 8 单    营业额 ¥541\n完美串 46    普通串 0    焦串 0\n酒水 12 杯（完美 12）  洒酒 0 次\n剩余口碑 ♥♥♥    放错口 0 次    损耗 -¥0",
        rating = "评级 S · 炭火一哥",
    })
end)

V.atFrame(56, function()
    local img = Image()
    if graphics:TakeScreenShot(img) then
        img:SavePNG("/workspace/screenshots/anime_ui_summary_v1.png")
        print("[shot] saved anime_ui_summary_v1")
    end
end)
