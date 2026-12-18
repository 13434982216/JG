-- 建筑主体（现代快餐店）：玻璃幕墙、平屋顶、白色墙面、线性灯带
local U = require("Game.Util")
local Decals = require("Game.Decals")

local Room = {}

---@class AutoDoorPanel
---@field node Node
---@field closedX number
---@field dir number
---@field current number

---@type AutoDoorPanel[]
local autoDoors_ = {}

-- 第二位接近门口的活物（例如进店点餐的顾客）
---@type Vector3|nil
local extraTrigger_ = nil

-- 二层加建（装修买下后显示）；屋顶盖板在加建后需要让位
---@type Node|nil
local floor2Group_
---@type Node[]
local roofCoverNodes_ = {}
local secondFloorEnabled_ = false

--- 同步屋顶与二层显隐（加建二层后一层屋顶盖板让位给二层屋顶）
local function ApplyRoofState()
    for _, node in ipairs(roofCoverNodes_) do
        node:SetEnabled(not secondFloorEnabled_)
    end
    if floor2Group_ ~= nil then
        floor2Group_:SetDeepEnabled(secondFloorEnabled_)
    end
end

local HALF_X = 12.0
local HALF_Z = 8.0
local WALL_H = 4.2

--- 现代玻璃窗：玻璃 + 黑色金属边框 + 一根中挺
---@param parent Node
---@param name string
---@param width number
---@param height number
---@param position Vector3
---@param rotation Quaternion|nil
---@param mats GameMaterials
function Room.Window(parent, name, width, height, position, rotation, mats)
    local node = parent:CreateChild(name)
    node.position = position
    if rotation ~= nil then
        node.rotation = rotation
    end

    local glassNode = node:CreateChild("Glass")
    local glassModel = glassNode:CreateComponent("StaticModel")
    glassModel.model = ChamferBoxGeometry(width, height, 0.02, 0.003):ToModel()
    glassModel.material = mats.glass
    glassModel.castShadows = false

    local t = 0.06
    local d = 0.1
    U.Box(node, "FrameTop", Vector3(width, t, d), mats.blackMetal, Vector3(0, height / 2 - t / 2, 0))
    U.Box(node, "FrameBottom", Vector3(width, t, d), mats.blackMetal, Vector3(0, -height / 2 + t / 2, 0))
    U.Box(node, "FrameLeft", Vector3(t, height, d), mats.blackMetal, Vector3(-width / 2 + t / 2, 0, 0))
    U.Box(node, "FrameRight", Vector3(t, height, d), mats.blackMetal, Vector3(width / 2 - t / 2, 0, 0))
    U.Box(node, "FrameMullion", Vector3(0.04, height - 2 * t, 0.06), mats.blackMetal, Vector3(0, 0, 0))
    return node
end

--- 一扇自动滑动玻璃门
---@param root Node
---@param mats GameMaterials
---@param closedX number
---@param dir number
---@param z number
local function BuildSlidingPanel(root, mats, closedX, dir, z)
    local node = root:CreateChild("AutoDoor")
    node:AddTag("NoStaticMerge")
    node.position = Vector3(closedX, 0, z + 0.06)

    U.Box(node, "FrameTop", Vector3(1.95, 0.1, 0.08), mats.blackMetal, Vector3(0, 2.5, 0))
    U.Box(node, "FrameBottom", Vector3(1.95, 0.12, 0.08), mats.blackMetal, Vector3(0, 0.06, 0))
    U.Box(node, "FrameLeft", Vector3(0.08, 2.5, 0.08), mats.blackMetal, Vector3(-0.94, 1.25, 0))
    U.Box(node, "FrameRight", Vector3(0.08, 2.5, 0.08), mats.blackMetal, Vector3(0.94, 1.25, 0))
    U.Box(node, "Glass", Vector3(1.86, 2.34, 0.02), mats.glass, Vector3(0, 1.29, 0), nil, false)

    autoDoors_[#autoDoors_ + 1] = { node = node, closedX = closedX, dir = dir, current = 0.0 }
end

--- 南立面：整面玻璃幕墙 + 自动滑动玻璃门 + 门头灯箱 + 雨棚
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
---@param extAtlas DecalAtlas 店外专用图集（橱窗海报 / 营业中霓虹）
local function BuildSouthWall(root, mats, atlas, extAtlas)
    local z = HALF_Z

    -- 落地黑色踢脚（门洞处断开）
    U.Box(root, "StoreBaseL", Vector3(10, 0.18, 0.34), mats.blackMetal, Vector3(-7, 0.09, z + 0.04))
    U.Box(root, "StoreBaseR", Vector3(10, 0.18, 0.34), mats.blackMetal, Vector3(7, 0.09, z + 0.04))

    -- 两端墙垛
    U.Box(root, "SouthPierL", Vector3(0.6, WALL_H, 0.36), mats.wallWhite, Vector3(-11.7, WALL_H / 2, z))
    U.Box(root, "SouthPierR", Vector3(0.6, WALL_H, 0.36), mats.wallWhite, Vector3(11.7, WALL_H / 2, z))

    -- 幕墙竖挺与玻璃（中间留出 4m 宽入口）
    ---@type number[]
    local mullions = { -11.5, -9.5, -7.5, -5.5, -3.5, -2.0, 2.0, 3.5, 5.5, 7.5, 9.5, 11.5 }
    for _, x in ipairs(mullions) do
        U.Box(root, "Mullion" .. tostring(math.floor(x * 10)), Vector3(0.09, 3.62, 0.16), mats.blackMetal,
            Vector3(x, 2.0, z + 0.02))
    end
    for i = 1, #mullions - 1 do
        local a = mullions[i] or 0
        local b = mullions[i + 1] or 0
        -- 中间大门洞口（-2 ~ 2）只留自动门，不补固定玻璃
        if not (a >= -2.0 and b <= 2.0) then
            local width = b - a - 0.12
            U.Box(root, "StoreGlass" .. tostring(i), Vector3(width, 3.6, 0.02), mats.glass,
                Vector3((a + b) / 2, 2.0, z + 0.02), nil, false)
        end
    end

    -- 入口：4m 宽常开门洞 + 门头横梁 + 上方玻璃 + 自动感应器
    U.Box(root, "DoorHeader", Vector3(4.1, 0.16, 0.2), mats.blackMetal, Vector3(0, 2.66, z + 0.02))
    U.Box(root, "DoorTransom", Vector3(3.9, 1.1, 0.02), mats.glass, Vector3(0, 3.24, z + 0.02), nil, false)
    U.Box(root, "DoorSensor", Vector3(0.5, 0.12, 0.14), mats.blackMetal, Vector3(0, 3.86, z + 0.1))
    U.Box(root, "DoorSensorEye", Vector3(0.3, 0.04, 0.02), mats.whiteGlow,
        Vector3(0, 3.86, z + 0.18), nil, false)

    -- 自动感应滑动玻璃门
    U.Box(root, "DoorTrack", Vector3(4.2, 0.05, 0.12), mats.blackMetal, Vector3(0, 2.57, z + 0.06))
    U.Box(root, "DoorFloorGuide", Vector3(4.0, 0.03, 0.08), mats.blackMetal, Vector3(0, 0.02, z + 0.06))
    BuildSlidingPanel(root, mats, -0.98, -1.0, z)
    BuildSlidingPanel(root, mats, 0.98, 1.0, z)

    -- 玻璃顶部的黑色檐口
    U.Box(root, "StoreFascia", Vector3(24.6, 0.5, 0.44), mats.blackMetal, Vector3(0, 4.0, z + 0.02))

    -- 门头灯箱：深红宽招牌 + 金黄发光 444 + 汉堡图标（霓虹雨夜门面）
    -- 招牌立在女儿墙外侧，避开屋檐遮挡；加建二层后让位给二层屋顶招牌
    local signW = 12.0
    U.Box(root, "SignBox", Vector3(signW, 1.35, 0.2), mats.signPanel, Vector3(0, 4.8, z + 0.78))
    U.Box(root, "SignBracketL", Vector3(0.12, 0.55, 0.14), mats.blackMetal, Vector3(-4.6, 4.55, z + 0.72))
    U.Box(root, "SignBracketR", Vector3(0.12, 0.55, 0.14), mats.blackMetal, Vector3(4.6, 4.55, z + 0.72))
    Decals.Place(root, atlas, "sign", 1.16, Vector3(0, 4.8, z + 0.887), Vector3(0, 0, 1))
    -- 招牌下缘两道霓虹管：橙红主线 + 上方细金线
    U.Box(root, "SignNeonRed", Vector3(signW + 0.45, 0.055, 0.06), mats.neonRed,
        Vector3(0, 4.08, z + 0.895), nil, false)
    U.Box(root, "SignNeonGold", Vector3(signW + 0.2, 0.022, 0.05), mats.neonGold,
        Vector3(0, 4.16, z + 0.895), nil, false)
    -- 招牌下的射灯，把红底招牌照亮
    for _, x in ipairs({ -3.6, 0.0, 3.6 }) do
        local lampNode = root:CreateChild("SignSpot" .. tostring(math.floor(x * 10)))
        lampNode.position = Vector3(x, 4.95, z + 1.15)
        local lamp = lampNode:CreateComponent("Light")
        lamp.lightType = LIGHT_POINT
        lamp.color = Color(1.0, 0.72, 0.42)
        lamp.brightness = 5.0
        lamp.range = 6.0
        lamp.castShadows = false
    end

    -- 红色坡檐雨棚 + 支撑柱 + 下沿暖白筒灯
    U.Box(root, "Canopy", Vector3(16.0, 0.14, 2.0), mats.signPanel, Vector3(0, 3.62, 9.0))
    U.Box(root, "CanopyLip", Vector3(16.0, 0.1, 0.12), mats.neonRed, Vector3(0, 3.56, 9.95), nil, false)
    U.Box(root, "CanopyPostL", Vector3(0.09, 3.5, 0.09), mats.blackMetal, Vector3(-7.4, 1.75, 9.6))
    U.Box(root, "CanopyPostR", Vector3(0.09, 3.5, 0.09), mats.blackMetal, Vector3(7.4, 1.75, 9.6))
    for _, x in ipairs({ -6.0, -3.0, 0.0, 3.0, 6.0 }) do
        U.Box(root, "CanopyDownlight" .. tostring(math.floor(x * 10)), Vector3(0.34, 0.03, 0.34),
            mats.neonWarm, Vector3(x, 3.53, 9.1), nil, false)
    end
    U.Box(root, "CanopyLight", Vector3(15.6, 0.03, 0.1), mats.neonWarm,
        Vector3(0, 3.53, 9.15), nil, false)

    -- 玻璃橱窗上的暖橙食物海报 + 营业中霓虹（贴在幕墙外侧）
    for _, x in ipairs({ -9.2, -6.2, 6.2, 9.2 }) do
        Decals.Place(root, extAtlas, "poster", 1.28, Vector3(x, 2.05, z + 0.115), Vector3(0, 0, 1))
    end
    Decals.Place(root, extAtlas, "business", 0.44, Vector3(8.9, 2.9, z + 0.115), Vector3(0, 0, 1))
    -- 从店内往外看的 OPEN 霓虹（背面）
    Decals.Place(root, atlas, "open", 0.32, Vector3(-6.0, 2.15, z - 0.015), Vector3(0, 0, -1))
end

--- 西墙：两扇现代玻璃窗
---@param root Node
---@param mats GameMaterials
local function BuildWestWall(root, mats)
    local x = -HALF_X - 0.12
    U.Box(root, "WestSeg1", Vector3(0.24, WALL_H, 2.5), mats.wallWhite, Vector3(x, WALL_H / 2, -6.75))
    U.Box(root, "WestSeg2", Vector3(0.24, WALL_H, 3.0), mats.wallWhite, Vector3(x, WALL_H / 2, 0))
    U.Box(root, "WestSeg3", Vector3(0.24, WALL_H, 2.5), mats.wallWhite, Vector3(x, WALL_H / 2, 6.75))

    U.Box(root, "WestSill1", Vector3(0.24, 0.8, 4), mats.wallWhite, Vector3(x, 0.4, -3.5))
    U.Box(root, "WestHeader1", Vector3(0.24, 1.0, 4), mats.wallWhite, Vector3(x, 3.7, -3.5))
    U.Box(root, "WestSill2", Vector3(0.24, 0.8, 4), mats.wallWhite, Vector3(x, 0.4, 3.5))
    U.Box(root, "WestHeader2", Vector3(0.24, 1.0, 4), mats.wallWhite, Vector3(x, 3.7, 3.5))

    Room.Window(root, "WestWindow1", 4, 2.4, Vector3(-HALF_X, 2.0, -3.5), Quaternion(90, Vector3.UP), mats)
    Room.Window(root, "WestWindow2", 4, 2.4, Vector3(-HALF_X, 2.0, 3.5), Quaternion(90, Vector3.UP), mats)

    U.Box(root, "WestBaseboard", Vector3(0.06, 0.1, 16), mats.blackMetal, Vector3(-HALF_X + 0.04, 0.05, 0))
end

--- 北墙：LOGO + 两块菜单灯箱
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildNorthWall(root, mats, atlas)
    local z = -HALF_Z - 0.12
    U.Box(root, "NorthWall", Vector3(24.48, WALL_H, 0.24), mats.wallWhite, Vector3(0, WALL_H / 2, z))
    U.Box(root, "NorthBaseboard", Vector3(24, 0.1, 0.06), mats.blackMetal, Vector3(0, 0.05, -HALF_Z + 0.04))

    U.Box(root, "LogoPanel", Vector3(1.75, 1.75, 0.08), mats.blackMetal, Vector3(0, 2.95, -HALF_Z + 0.045))
    Decals.Place(root, atlas, "logo", 1.25, Vector3(0, 2.95, -HALF_Z + 0.095), Vector3(0, 0, 1))

end

--- 屋顶空调外机：减震底座 + 机组箱体 + 正面百叶 + 顶部圆形风扇罩
---@param parent Node
---@param prefix string
---@param pos Vector3 机组落点（y 为屋面高度）
---@param mats GameMaterials
---@param track? Node[]
local function BuildRoofACUnit(parent, prefix, pos, mats, track)
    local roofY = pos.y

    ---@param name string
    ---@param size Vector3
    ---@param material Material
    ---@param position Vector3
    ---@param castShadows? boolean
    ---@return Node
    local function Box(name, size, material, position, castShadows)
        local node = U.Box(parent, prefix .. name, size, material, position, nil, castShadows)
        node:AddTag("NoStaticMerge")
        if track ~= nil then
            track[#track + 1] = node
        end
        return node
    end

    ---@param name string
    ---@param radius number
    ---@param height number
    ---@param material Material
    ---@param position Vector3
    ---@param castShadows boolean
    ---@return Node
    local function Cyl(name, radius, height, material, position, castShadows)
        local node = parent:CreateChild(prefix .. name)
        node:AddTag("NoStaticMerge")
        node.position = position
        local model = node:CreateComponent("StaticModel")
        model.model = CylinderGeometry(radius, radius, height, 20):ToModel()
        model.material = material
        model.castShadows = castShadows
        if track ~= nil then
            track[#track + 1] = node
        end
        return node
    end

    -- 减震底座
    Box("Base", Vector3(1.72, 0.12, 1.32), mats.darkSteel, Vector3(pos.x, roofY + 0.06, pos.z))
    -- 机组主体（外壳）与顶部 / 底部压边
    Box("Unit", Vector3(1.5, 0.82, 1.1), mats.wallGrey, Vector3(pos.x, roofY + 0.53, pos.z))
    Box("TopRim", Vector3(1.6, 0.07, 1.2), mats.steelDark, Vector3(pos.x, roofY + 0.97, pos.z))
    Box("BottomRim", Vector3(1.58, 0.06, 1.18), mats.steelDark, Vector3(pos.x, roofY + 0.15, pos.z))
    -- 正面百叶格栅（朝 +Z 店外方向）
    for i = 0, 4 do
        Box("Louver" .. i, Vector3(1.28, 0.06, 0.04), mats.darkSteel,
            Vector3(pos.x, roofY + 0.27 + i * 0.135, pos.z + 0.56), false)
    end
    -- 侧面检修板
    Box("Panel", Vector3(0.04, 0.58, 0.78), mats.steelDark, Vector3(pos.x + 0.77, roofY + 0.53, pos.z), false)
    -- 顶部圆形风扇罩：外圈圆盘（带深色扇叶内芯）+ 中心轴帽
    Cyl("FanDisc", 0.36, 0.05, mats.steelDark, Vector3(pos.x - 0.2, roofY + 1.02, pos.z), false)
    Cyl("FanBlades", 0.28, 0.06, mats.darkSteel, Vector3(pos.x - 0.2, roofY + 1.05, pos.z), false)
    Cyl("FanHub", 0.08, 0.09, mats.steel, Vector3(pos.x - 0.2, roofY + 1.08, pos.z), false)
    -- 顶部格栅筋（三根横条）
    for k = -1, 1 do
        Box("FanBar" .. k, Vector3(0.62, 0.02, 0.04), mats.steelDark,
            Vector3(pos.x - 0.2, roofY + 1.06, pos.z + k * 0.18), false)
    end
end

--- 平屋顶、吊顶、灯带、屋顶设备
---@param root Node
---@param mats GameMaterials
local function BuildRoof(root, mats)
    -- 屋顶设备单独挂在 RoofGroup 下并禁止静态合批，方便整组显隐
    local roof = U.Pivot(root, "RoofGroup", Vector3(0, 0, 0))
    roof:AddTag("NoStaticMerge")

    ---@param name string
    ---@param size Vector3
    ---@param material Material
    ---@param position Vector3
    ---@param castShadows? boolean
    ---@return Node
    local function RB(name, size, material, position, castShadows)
        local node = U.Box(roof, name, size, material, position, nil, castShadows)
        node:AddTag("NoStaticMerge")
        return node
    end

    RB("Ceiling", Vector3(24.5, 0.12, 16.5), mats.ceiling, Vector3(0, 4.2, 0))
    roofCoverNodes_[#roofCoverNodes_ + 1] = RB("RoofSlab", Vector3(25.4, 0.3, 17.4), mats.roofSlab, Vector3(0, 4.43, 0))

    -- 女儿墙
    roofCoverNodes_[#roofCoverNodes_ + 1] = RB("ParapetS", Vector3(25.4, 0.55, 0.3), mats.wallGrey, Vector3(0, 4.7, 8.55))
    roofCoverNodes_[#roofCoverNodes_ + 1] = RB("ParapetN", Vector3(25.4, 0.55, 0.3), mats.wallGrey, Vector3(0, 4.7, -8.55))
    roofCoverNodes_[#roofCoverNodes_ + 1] = RB("ParapetW", Vector3(0.3, 0.55, 17.4), mats.wallGrey, Vector3(-12.55, 4.7, 0))
    roofCoverNodes_[#roofCoverNodes_ + 1] = RB("ParapetE", Vector3(0.3, 0.55, 17.4), mats.wallGrey, Vector3(12.55, 4.7, 0))

    -- 屋顶空调外机（放在平屋顶上表面）
    local roofTop = 4.43 + 0.15
    for i, p in ipairs({ Vector3(-6.0, roofTop, -2.0), Vector3(6.0, roofTop, 3.0) }) do
        BuildRoofACUnit(roof, "AC" .. i .. "_", p, mats, roofCoverNodes_)
    end

    -- 大厅线性灯带
    for _, z in ipairs({ -5.0, -2.0, 1.0, 4.0 }) do
        RB("LightBarBody" .. tostring(z), Vector3(20, 0.06, 0.16), mats.blackMetal,
            Vector3(0, 4.08, z), false)
        RB("LightBarGlow" .. tostring(z), Vector3(19.7, 0.03, 0.1), mats.whiteGlow,
            Vector3(0, 4.045, z), false)
    end

    -- 厨房灯带
    for _, x in ipairs({ 7.8, 9.8 }) do
        RB("KitchenLightBar" .. tostring(x), Vector3(0.16, 0.06, 13), mats.blackMetal,
            Vector3(x, 4.08, 0), false)
        RB("KitchenLightGlow" .. tostring(x), Vector3(0.1, 0.03, 12.8), mats.whiteGlow,
            Vector3(x, 4.045, 0), false)
    end
end

--- 二层加建：白色外墙 + 暖光窗带 + 屋顶空调机组，默认隐藏，装修买下后显示
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
local function BuildSecondFloor(root, mats, atlas)
    local F2_BASE = 4.42
    local F2_H = 3.38
    local F2_TOP = F2_BASE + F2_H -- 7.8
    local midY = F2_BASE + F2_H / 2
    local winY = F2_BASE + 1.85
    local winH = 1.86

    local group = U.Pivot(root, "Floor2Group", Vector3(0, 0, 0))
    group:AddTag("NoStaticMerge")
    floor2Group_ = group

    ---@param name string
    ---@param size Vector3
    ---@param material Material
    ---@param position Vector3
    ---@param castShadows? boolean
    ---@return Node
    local function FB(name, size, material, position, castShadows)
        local node = U.Box(group, name, size, material, position, nil, castShadows)
        node:AddTag("NoStaticMerge")
        return node
    end

    ---@param node Node
    local function TagTree(node)
        node:AddTag("NoStaticMerge")
        for i = 0, node.numChildren - 1 do
            TagTree(node:GetChild(i))
        end
    end

    ---@param name string
    ---@param width number
    ---@param height number
    ---@param position Vector3
    ---@param rotation Quaternion|nil
    ---@param glowSize Vector3
    ---@param glowPos Vector3
    local function WindowWithGlow(name, width, height, position, rotation, glowSize, glowPos)
        local w = Room.Window(group, name, width, height, position, rotation, mats)
        TagTree(w)
        FB(name .. "Glow", glowSize, mats.windowGlow, glowPos, false)
    end

    -- 楼板：紧贴一层墙顶（4.2）
    FB("Floor2Slab", Vector3(24.9, 0.22, 16.9), mats.wallGrey, Vector3(0, 4.31, 0))
    FB("Floor2Ceiling", Vector3(24.5, 0.12, 16.5), mats.ceiling, Vector3(0, F2_TOP, 0), false)

    -- 南立面（正门上方）
    FB("F2SouthBandLow", Vector3(24.6, 1.0, 0.26), mats.wallWhite, Vector3(0, F2_BASE + 0.5, HALF_Z))
    FB("F2SouthBandTop", Vector3(24.6, 0.7, 0.26), mats.wallWhite, Vector3(0, F2_TOP - 0.35, HALF_Z))
    ---@type { x: number, w: number }[]
    local southPiers = {
        { x = -11.78, w = 1.0 }, { x = -6.975, w = 0.75 }, { x = -2.325, w = 0.75 },
        { x = 2.325, w = 0.75 }, { x = 6.975, w = 0.75 }, { x = 11.78, w = 1.0 },
    }
    for i, pier in ipairs(southPiers) do
        FB("F2SouthPier" .. i, Vector3(pier.w, F2_H, 0.26), mats.wallWhite, Vector3(pier.x, midY, HALF_Z))
    end
    for i, x in ipairs({ -9.3, -4.65, 0.0, 4.65, 9.3 }) do
        WindowWithGlow("F2SouthWin" .. i, 3.9, winH, Vector3(x, winY, HALF_Z + 0.02), nil,
            Vector3(3.4, winH - 0.5, 0.02), Vector3(x, winY, HALF_Z - 0.16))
    end

    -- 东立面（厨房外墙一侧）
    FB("F2EastBandLow", Vector3(0.26, 1.0, 16.6), mats.wallWhite, Vector3(HALF_X, F2_BASE + 0.5, 0))
    FB("F2EastBandTop", Vector3(0.26, 0.7, 16.6), mats.wallWhite, Vector3(HALF_X, F2_TOP - 0.35, 0))
    ---@type { z: number, w: number }[]
    local sidePiers = {
        { z = -7.75, w = 1.1 }, { z = -3.5, w = 0.6 }, { z = 0.0, w = 0.6 },
        { z = 3.5, w = 0.6 }, { z = 7.75, w = 1.1 },
    }
    for i, pier in ipairs(sidePiers) do
        FB("F2EastPier" .. i, Vector3(0.26, F2_H, pier.w), mats.wallWhite, Vector3(HALF_X, midY, pier.z))
    end
    for i, z in ipairs({ -5.25, -1.75, 1.75, 5.25 }) do
        WindowWithGlow("F2EastWin" .. i, 2.9, winH, Vector3(HALF_X + 0.02, winY, z), Quaternion(90, Vector3.UP),
            Vector3(0.02, winH - 0.4, 2.5), Vector3(HALF_X - 0.12, winY, z))
    end

    -- 西立面
    FB("F2WestBandLow", Vector3(0.26, 1.0, 16.6), mats.wallWhite, Vector3(-HALF_X, F2_BASE + 0.5, 0))
    FB("F2WestBandTop", Vector3(0.26, 0.7, 16.6), mats.wallWhite, Vector3(-HALF_X, F2_TOP - 0.35, 0))
    for i, pier in ipairs(sidePiers) do
        FB("F2WestPier" .. i, Vector3(0.26, F2_H, pier.w), mats.wallWhite, Vector3(-HALF_X, midY, pier.z))
    end
    for i, z in ipairs({ -5.25, -1.75, 1.75, 5.25 }) do
        WindowWithGlow("F2WestWin" .. i, 2.9, winH, Vector3(-HALF_X - 0.02, winY, z), Quaternion(90, Vector3.UP),
            Vector3(0.02, winH - 0.4, 2.5), Vector3(-HALF_X + 0.12, winY, z))
    end

    -- 北立面
    FB("F2NorthBandLow", Vector3(24.6, 1.0, 0.26), mats.wallWhite, Vector3(0, F2_BASE + 0.5, -HALF_Z))
    FB("F2NorthBandTop", Vector3(24.6, 0.7, 0.26), mats.wallWhite, Vector3(0, F2_TOP - 0.35, -HALF_Z))
    for i, pier in ipairs(southPiers) do
        FB("F2NorthPier" .. i, Vector3(pier.w, F2_H, 0.26), mats.wallWhite, Vector3(pier.x, midY, -HALF_Z))
    end
    for i, x in ipairs({ -9.3, -4.65, 0.0, 4.65, 9.3 }) do
        WindowWithGlow("F2NorthWin" .. i, 3.9, winH, Vector3(x, winY, -HALF_Z - 0.02), nil,
            Vector3(3.5, winH - 0.4, 0.02), Vector3(x, winY, -HALF_Z + 0.12))
    end

    -- 二层屋顶
    FB("F2RoofSlab", Vector3(25.4, 0.3, 17.4), mats.roofSlab, Vector3(0, F2_TOP + 0.27, 0))
    local parY = F2_TOP + 0.55
    FB("F2ParapetS", Vector3(25.4, 0.55, 0.3), mats.wallGrey, Vector3(0, parY, 8.55))
    FB("F2ParapetN", Vector3(25.4, 0.55, 0.3), mats.wallGrey, Vector3(0, parY, -8.55))
    FB("F2ParapetW", Vector3(0.3, 0.55, 17.4), mats.wallGrey, Vector3(-12.55, parY, 0))
    FB("F2ParapetE", Vector3(0.3, 0.55, 17.4), mats.wallGrey, Vector3(12.55, parY, 0))

    -- 屋顶空调外机：减震底座 + 机组箱体 + 正面百叶 + 顶部圆形风扇罩
    local roofY = F2_TOP + 0.42
    ---@param name string
    ---@param radius number
    ---@param height number
    ---@param material Material
    ---@param pos Vector3
    ---@param castShadows boolean
    ---@return Node
    local function FCyl(name, radius, height, material, pos, castShadows)
        local node = group:CreateChild(name)
        node:AddTag("NoStaticMerge")
        node.position = pos
        local model = node:CreateComponent("StaticModel")
        model.model = CylinderGeometry(radius, radius, height, 20):ToModel()
        model.material = material
        model.castShadows = castShadows
        return node
    end

    for _, p in ipairs({ Vector3(-6.0, 0, -2.0), Vector3(6.0, 0, 3.0) }) do
        -- 减震底座
        FB("F2ACBase", Vector3(1.72, 0.12, 1.32), mats.darkSteel, Vector3(p.x, roofY + 0.06, p.z))
        -- 机组主体（外壳）与顶部压边
        FB("F2ACUnit", Vector3(1.5, 0.82, 1.1), mats.wallGrey, Vector3(p.x, roofY + 0.12 + 0.41, p.z))
        FB("F2ACTopRim", Vector3(1.6, 0.07, 1.2), mats.steelDark, Vector3(p.x, roofY + 0.97, p.z))
        FB("F2ACBottomRim", Vector3(1.58, 0.06, 1.18), mats.steelDark, Vector3(p.x, roofY + 0.15, p.z))
        -- 正面百叶格栅（朝 +Z 店外方向）
        for i = 0, 4 do
            FB("F2ACLouver" .. i, Vector3(1.28, 0.06, 0.04), mats.darkSteel,
                Vector3(p.x, roofY + 0.27 + i * 0.135, p.z + 0.56), false)
        end
        -- 侧面检修板
        FB("F2ACPanel", Vector3(0.04, 0.58, 0.78), mats.steelDark, Vector3(p.x + 0.77, roofY + 0.53, p.z), false)
        -- 顶部圆形风扇罩：外圈圆盘（带深色扇叶内芯）+ 中心轴帽
        FCyl("F2ACFanDisc", 0.36, 0.05, mats.steelDark, Vector3(p.x - 0.2, roofY + 1.02, p.z), false)
        FCyl("F2ACFanBlades", 0.28, 0.06, mats.darkSteel, Vector3(p.x - 0.2, roofY + 1.05, p.z), false)
        FCyl("F2ACFanHub", 0.08, 0.09, mats.steel, Vector3(p.x - 0.2, roofY + 1.08, p.z), false)
        -- 顶部格栅筋（三根横条）
        for k = -1, 1 do
            FB("F2ACFanBar" .. k, Vector3(0.62, 0.02, 0.04), mats.steelDark,
                Vector3(p.x - 0.2, roofY + 1.06, p.z + k * 0.18), false)
        end
    end

    -- 默认隐藏，装修买下后由 Room.SetSecondFloor(true) 打开
    group:SetDeepEnabled(false)
end

--- 外墙与广场
---@param root Node
---@param mats GameMaterials
local function BuildExterior(root, mats)
    U.Box(root, "Plaza", Vector3(46, 0.5, 34), mats.plaza, Vector3(0, -0.29, 0))

    -- 外墙底部深色勒脚（南面大门洞口处断开）
    U.Box(root, "ExteriorBaseSL", Vector3(10.5, 0.5, 0.1), mats.wallGrey, Vector3(-7.25, 0.25, 8.26))
    U.Box(root, "ExteriorBaseSR", Vector3(10.5, 0.5, 0.1), mats.wallGrey, Vector3(7.25, 0.25, 8.26))
    U.Box(root, "ExteriorBaseW", Vector3(0.1, 0.5, 17.0), mats.wallGrey, Vector3(-12.24, 0.25, 0))
    U.Box(root, "ExteriorBaseN", Vector3(25.0, 0.5, 0.1), mats.wallGrey, Vector3(0, 0.25, -8.26))
    U.Box(root, "ExteriorBaseE", Vector3(0.1, 0.5, 17.0), mats.wallGrey, Vector3(12.24, 0.25, 0))
end

--- 搭建建筑主体
---@param root Node
---@param mats GameMaterials
---@param atlas DecalAtlas
---@param extAtlas DecalAtlas
function Room.Build(root, mats, atlas, extAtlas)
    autoDoors_ = {}
    floor2Group_ = nil
    roofCoverNodes_ = {}
    secondFloorEnabled_ = false
    U.Box(root, "Floor", Vector3(24.6, 0.2, 16.6), mats.floor, Vector3(0, -0.1, 0))

    BuildSouthWall(root, mats, atlas, extAtlas)
    BuildWestWall(root, mats)
    BuildNorthWall(root, mats, atlas)
    U.Box(root, "KitchenBackWall", Vector3(0.24, WALL_H, 16.48), mats.tileWhite, Vector3(HALF_X + 0.12, WALL_H / 2, 0))

    BuildRoof(root, mats)
    BuildSecondFloor(root, mats, atlas)
    BuildExterior(root, mats)
end

--- 注册随一层屋顶一起显隐的附加装饰节点（加建二层后一层屋顶让位时一起收起）
---@param node Node
function Room.AddRoofCover(node)
    roofCoverNodes_[#roofCoverNodes_ + 1] = node
end

--- 是否显示二层加建（装修买下「加建二层」后开启）
---@param enabled boolean
function Room.SetSecondFloor(enabled)
    secondFloorEnabled_ = enabled == true
    ApplyRoofState()
end

--- 设置第二位会触发自动门的角色位置（每帧由顾客更新）
---@param x number
---@param z number
function Room.SetExtraDoorTrigger(x, z)
    extraTrigger_ = Vector3(x, 0, z)
end

--- 玩家靠近大门时自动滑开（顾客靠近时也开）
---@param position Vector3
---@param dt number
function Room.UpdateDoors(position, dt)
    ---@param x number
    ---@param z number
    local function NearDoor(x, z)
        local dx = x
        local dz = z - HALF_Z
        return dx * dx + dz * dz < 20.25
    end

    local target = 0.0
    if NearDoor(position.x, position.z)
        or (extraTrigger_ ~= nil and NearDoor(extraTrigger_.x, extraTrigger_.z)) then
        target = 1.0
    end
    for _, door in ipairs(autoDoors_) do
        door.current = door.current + (target - door.current) * math.min(1.0, dt * 4.0)
        door.node.position = Vector3(door.closedX + door.dir * 1.95 * door.current, 0, HALF_Z + 0.06)
    end
end

return Room
