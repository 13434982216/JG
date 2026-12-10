-- 碰撞断言：墙面、玻璃、前台/柜台、桌椅都要挡住；大门与厨房门洞要能通过
local Collision = require("Game.Collision")

local function Walk(fx, fz, tx, tz)
    return Collision.SweepMove(Vector3(fx, 1.7, fz), Vector3(tx, 1.7, tz))
end

V.atFrame(4, function()
    local rects = Collision.GetRects()
    V.assert(#rects > 0, "碰撞体为空，说明没有从场景采集到几何")

    -- 西墙：从餐厅内往西冲
    local p = Walk(-9.0, -4.0, -14.0, -4.0)
    V.assert(p.x > -12.1, string.format("穿过西墙: x=%.2f", p.x))

    -- 北墙：从餐厅内往北冲
    p = Walk(0.0, -5.0, 0.0, -11.0)
    V.assert(p.z > -8.2, string.format("穿过北墙: z=%.2f", p.z))

    -- 东墙：厨房内往东冲
    p = Walk(9.0, 0.0, 14.0, 0.0)
    V.assert(p.x < 12.1, string.format("厨房穿过东墙: x=%.2f", p.x))

    -- 南玻璃（餐厅侧偏西，x=-6）
    p = Walk(-6.0, 6.0, -6.0, 11.0)
    V.assert(p.z < 8.0, string.format("餐厅内穿过南玻璃: z=%.2f", p.z))

    -- 南玻璃（厨房侧 x=9）
    p = Walk(9.0, 5.0, 9.0, 11.0)
    V.assert(p.z < 8.0, string.format("厨房内穿过南玻璃: z=%.2f", p.z))

    -- 大步长也不穿南玻璃
    p = Walk(-5.0, 5.0, -5.0, 12.0)
    V.assert(p.z < 8.0, string.format("大步长穿过南玻璃: z=%.2f", p.z))

    -- 前台（点餐收银台 x≈5.3~6.0, z -0.05~4.05）：从餐厅侧撞过去
    p = Walk(4.0, 2.0, 8.0, 2.0)
    V.assert(p.x < 5.35, string.format("穿过前台/点餐台: x=%.2f", p.x))

    -- 厨房玻璃隔断
    p = Walk(3.0, -3.0, 8.0, -3.0)
    V.assert(p.x < 5.75, string.format("穿过厨房隔断: x=%.2f", p.x))

    -- 自助餐具台（x -10.30~-6.90, z 6.59~7.21）：从北侧撞
    p = Walk(-8.6, 5.0, -8.6, 8.0)
    V.assert(p.z < 6.6, string.format("穿过自助餐具台: z=%.2f", p.z))

    -- 点餐机（x 3.52~4.07, z 5.58~6.03）
    p = Walk(3.8, 4.0, 3.8, 7.0)
    V.assert(p.z < 5.6, string.format("穿过自助点餐机: z=%.2f", p.z))

    -- 桌子（x -10.65~-9.35, z -6.85~-5.55）
    p = Walk(-10.0, -8.5, -10.0, -5.0)
    V.assert(p.z < -5.6, string.format("穿过餐桌: z=%.2f", p.z))

    -- 大门可通行（x=0）
    p = Walk(0.0, 6.0, 0.0, 10.0)
    V.assert(p.z > 9.0, string.format("大门无法出去: z=%.2f", p.z))
    p = Walk(0.0, 12.0, 0.0, 4.0)
    V.assert(p.z < 5.0, string.format("大门无法进入: z=%.2f", p.z))

    -- 厨房挡板门洞可通行（z=7）
    p = Walk(3.0, 7.0, 8.0, 7.0)
    V.assert(p.x > 7.5, string.format("厨房挡板门无法通过: x=%.2f", p.x))
end)
