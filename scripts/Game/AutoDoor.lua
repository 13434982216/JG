-- 店门自动平移玻璃门：玩家靠近时左右门扇沿外侧轨道平滑滑开，离开后自动关上。
-- 门扇是独立节点（不并入静态合批），PropBuilder 负责单扇门零件合并。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")

local AutoDoor = {}

---@class AutoDoorPanel
---@field node Node
---@field closedX number
---@field dir number  -1 左扇（向 -x 滑开）/ 1 右扇（向 +x 滑开）

---@type AutoDoorPanel[]
local panels_ = {}
local open_ = 0.0
local doorX_ = 0.0
local doorZ_ = 3.74

local TRIGGER_DIST = 2.3   -- 触发感应距离（米）
local SLIDE_DIST = 1.06    -- 单扇滑开行程（略大于门扇宽度，门洞全开）
local OPEN_THRESHOLD = 0.55

--- 单扇门几何：深色边框 + 玻璃 + 双侧竖拉手。原点在门扇底边中心，y 向上。
---@param width number
---@param height number
---@return PropBuilderProp
local function BuildPanelProp(width, height)
    local b = PropBuilder.new()
    local hw = width * 0.5
    local stile = 0.07
    local railTop = 0.085
    local railBot = 0.10
    local depth = 0.05
    local glassDepth = 0.02
    -- 四边框
    b:Add("frame", ChamferBoxGeometry(width, railTop, depth, 0.006):Translate(0, height - railTop * 0.5, 0))
    b:Add("frame", ChamferBoxGeometry(width, railBot, depth, 0.006):Translate(0, railBot * 0.5, 0))
    for _, sx in ipairs({ -1, 1 }) do
        b:Add("frame", ChamferBoxGeometry(stile, height - railTop - railBot, depth, 0.006)
            :Translate(sx * (hw - stile * 0.5), railBot + (height - railTop - railBot) * 0.5, 0))
    end
    -- 玻璃：顶到上下横框与左右竖框内缘，不留缝
    local glassW = width - stile * 2
    local glassH = height - railTop - railBot
    b:Add("glass", ChamferBoxGeometry(glassW, glassH, glassDepth, 0.003)
        :Translate(0, railBot + glassH * 0.5, 0), { castShadows = false })
    -- 中横档（略低于视线，增强门窗分格感）
    b:Add("frame", ChamferBoxGeometry(glassW, 0.045, depth * 0.9, 0.006)
        :Translate(0, height * 0.62, 0))
    -- 竖拉手：门缝侧，内外各一根（黄铜色木柄）
    local handleX = (hw - stile * 0.5) * 0.86
    for _, sz in ipairs({ -1, 1 }) do
        b:Add("woodLight", ChamferBoxGeometry(0.045, 0.46, 0.04, 0.01)
            :Translate(handleX, height * 0.46, sz * (depth * 0.5 + 0.025)))
    end
    -- 上下拉手连接座
    for _, sy in ipairs({ height * 0.46 - 0.19, height * 0.46 + 0.19 }) do
        b:Add("frame", ChamferBoxGeometry(0.06, 0.03, 0.03, 0.004):Translate(handleX, sy, 0))
    end
    return b:Build()
end

--- 创建两扇自动门。
---@param scene Scene
---@param materials table<string, Material>
---@param cfg { x: number, floorY: number, z: number, width: number, height: number }
---@return Node 门组节点
function AutoDoor.Build(scene, materials, cfg)
    panels_ = {}
    open_ = 0.0
    doorX_ = cfg.x
    doorZ_ = cfg.z
    local root = scene:CreateChild("AutoDoors")
    local prop = BuildPanelProp(cfg.width, cfg.height)
    ---@type number[]
    local dirs = { -1, 1 }
    for _, dir in ipairs(dirs) do
        local node = root:CreateChild(dir < 0 and "AutoDoorLeft" or "AutoDoorRight")
        local closedX = cfg.x + dir * cfg.width * 0.5
        node.position = Vector3(closedX, cfg.floorY, cfg.z)
        PropBuilder.Attach(node, prop, materials)
        local panel = { node = node, closedX = closedX, dir = dir } --[[@as AutoDoorPanel]]
        panels_[#panels_ + 1] = panel
    end
    return root
end

--- 门洞中心位置（供顾客自动感应判断）
---@return number x
---@return number z
function AutoDoor.GetDoorPos()
    return doorX_, doorZ_
end

--- 每帧由主循环调用：按玩家位置（或顾客靠近）驱动开门/关门。
---@param dt number
---@param px number
---@param pz number
---@param extraTrigger? boolean 除玩家外是否还有顾客需要进门/出门
function AutoDoor.Update(dt, px, pz, extraTrigger)
    if #panels_ == 0 then
        return
    end
    local dx = px - doorX_
    local dz = pz - doorZ_
    local near = (dx * dx + dz * dz < TRIGGER_DIST * TRIGGER_DIST) or extraTrigger
    local target = near and 1.0 or 0.0
    local k = math.min(1.0, dt * 4.5)
    open_ = open_ + (target - open_) * k
    if math.abs(target - open_) < 0.002 then
        open_ = target
    end
    for _, p in ipairs(panels_) do
        p.node.position = Vector3(p.closedX + p.dir * SLIDE_DIST * open_, p.node.position.y, doorZ_)
    end
end

--- 门洞是否已经足够打开、可供玩家通过。
---@return boolean
function AutoDoor.IsPassable()
    return open_ >= OPEN_THRESHOLD
end

--- 当前开门程度（0 关 ~ 1 全开），调试/测试用。
---@return number
function AutoDoor.GetOpen()
    return open_
end

return AutoDoor
