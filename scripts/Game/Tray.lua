-- 快餐盘：装剁好的猪脚，端到前台餐槽并套入槽口
local U = require("Game.Util")

local Tray = {}

-- 一盘菜能分出几份餐（顾客一次吃 1 份）
local PORTIONS_PER_PLATE = 5

-- 玩家自己摆下的招牌卤猪脚：售卖弹窗里按名字匹配顾客点单
Tray.PLAYER_DISH_NAME = "招牌卤猪脚"
Tray.PLAYER_DISH_IMAGE = "image/ingredient_trotter_20261211111422.png"

-- 方形快餐盘：比方形槽内腔（0.51 x 0.51）窄 1cm 左右，落槽时四壁与槽壁留缝
local TRAY_W = 0.49
local TRAY_L = 0.49
local WALL_T = 0.018
local FLOOR_H = 0.008
local WALL_H = 0.052
-- 盘沿外廓：大过槽口，落在台面上
local LIP_W = 0.60
local LIP_L = 0.60
local LIP_H = 0.014
-- 台面高度：盘沿底面压在这里
local COUNTER_TOP_Y = 1.11

-- 端在手里的姿态：只跟随水平朝向，高度固定，不随低头/抬头俯仰；
-- 否则低头看盘子时盘子会一起沉下去，直接插进台面
local HAND_FORWARD = 0.70
local HAND_HEIGHT = -0.34
local HAND_TILT = Quaternion(-16, Vector3.RIGHT)
local PLACE_TIME = 0.45
-- 落槽动画：前 62% 平移到槽口正上方，后 38% 垂直落下
local PLACE_GLIDE = 0.62

local STATE_NONE = 0
local STATE_BOARD = 1
local STATE_GRABBING = 2
local STATE_CARRIED = 3
local STATE_PLACING = 4
local STATE_PLACED = 5

local state_ = STATE_NONE
---@type Node|nil
local tray_
-- 当前这盘装的菜：不同菜不能混在同一盘里
local dishName_ = Tray.PLAYER_DISH_NAME
local dishImage_ = Tray.PLAYER_DISH_IMAGE
---@type Node|nil
local root_
---@type GameMaterials|nil
local mats_
---@type { x: number, z: number }[]
local slots_ = {}
-- 槽位占用：true 为不可合并的占位；SlotEntry 为一道菜，
-- display 为 true 表示摆着的展示菜，false 表示玩家自己放下的盘；portions 是该菜现有份数
---@class SlotEntry
---@field node Node
---@field display boolean
---@field name string
---@field image string
---@field portions integer
---@type table<integer, boolean|SlotEntry>
local occupied_ = {}
local generation_ = 0
local animT_ = 0.0
---@type Vector3
local startPos_ = Vector3(0, 0, 0)
---@type Quaternion
local startRot_ = Quaternion()
local placingIndex_ = 0
---@type Node|nil
local mergeTarget_ = nil
-- 合并到同菜品的玩家盘时，份数也要累加到这条记录上
---@type SlotEntry|nil
local mergeTargetEntry_ = nil
-- 落到同名展示菜槽时，份数要累加到这条记录上（展示盘继续摆着）
---@type SlotEntry|nil
local addPortionEntry_ = nil
-- 盘内切块网格（与 BraisedPork.PlatePieces 的排布一致）：合并时所有切块重新铺开，不往上叠
local MERGE_COL_STEP = 0.094
local MERGE_ROW_STEP = 0.100
local MERGE_MAX_COLS = 5
local MERGE_PIECE_Y = 0.054
-- 盘内切块统一朝向：长度轴朝 X、断面朝前后，整齐平铺
local MERGE_PIECE_ROT = Quaternion(-90.0, Vector3.UP) * Quaternion(90.0, Vector3.RIGHT)

--- 把端来的切块并到目标盘上：两批切块一起在盘里重新排成网格，不叠高
---@param from Node
---@param to Node
local function MergePieces(from, to)
    ---@type Node[]
    local pieces = {}
    for i = 0, to.numChildren - 1 do
        local child = to:GetChild(i)
        if child.name:sub(1, 12) == "ChoppedPiece" then
            pieces[#pieces + 1] = child
        end
    end
    ---@type Node[]
    local incoming = {}
    for i = 0, from.numChildren - 1 do
        local child = from:GetChild(i)
        if child.name:sub(1, 12) == "ChoppedPiece" then
            incoming[#incoming + 1] = child
        end
    end
    for _, piece in ipairs(incoming) do
        piece:SetParent(to)
        pieces[#pieces + 1] = piece
    end
    local count = #pieces
    if count == 0 then
        return
    end
    local cols = math.min(count, MERGE_MAX_COLS)
    local rows = math.ceil(count / cols)
    for i, piece in ipairs(pieces) do
        local row = (i - 1) // cols
        local col = (i - 1) % cols
        local rowCount = math.min(cols, count - row * cols)
        piece.rotation = MERGE_PIECE_ROT
        piece.position = Vector3(
            (col - (rowCount - 1) * 0.5) * MERGE_COL_STEP,
            MERGE_PIECE_Y,
            (row - (rows - 1) * 0.5) * MERGE_ROW_STEP)
    end
end

--- 盘底 + 四壁 + 盘沿
---@param node Node
---@param mats GameMaterials
local function BuildTray(node, mats)
    local mat = mats.silverPlate
    U.Box(node, "TrayFloor", Vector3(TRAY_W, FLOOR_H, TRAY_L), mat,
        Vector3(0, FLOOR_H * 0.5, 0))

    local wx = TRAY_W * 0.5 - WALL_T * 0.5
    local wz = TRAY_L * 0.5 - WALL_T * 0.5
    local wallY = FLOOR_H + WALL_H * 0.5
    U.Box(node, "TrayWallL", Vector3(WALL_T, WALL_H, TRAY_L), mat, Vector3(-wx, wallY, 0))
    U.Box(node, "TrayWallR", Vector3(WALL_T, WALL_H, TRAY_L), mat, Vector3(wx, wallY, 0))
    U.Box(node, "TrayWallF", Vector3(TRAY_W - 2 * WALL_T, WALL_H, WALL_T), mat,
        Vector3(0, wallY, wz))
    U.Box(node, "TrayWallB", Vector3(TRAY_W - 2 * WALL_T, WALL_H, WALL_T), mat,
        Vector3(0, wallY, -wz))

    local openW = TRAY_W - 2 * WALL_T
    local openL = TRAY_L - 2 * WALL_T
    local lipX = (LIP_W - openW) * 0.5
    local lipZ = (LIP_L - openL) * 0.5
    local lipY = FLOOR_H + WALL_H + LIP_H * 0.5
    U.Box(node, "TrayLipF", Vector3(LIP_W, LIP_H, lipZ), mat,
        Vector3(0, lipY, (openL + lipZ) * 0.5))
    U.Box(node, "TrayLipB", Vector3(LIP_W, LIP_H, lipZ), mat,
        Vector3(0, lipY, -(openL + lipZ) * 0.5))
    U.Box(node, "TrayLipL", Vector3(lipX, LIP_H, openL), mat,
        Vector3(-(openW + lipX) * 0.5, lipY, 0))
    U.Box(node, "TrayLipR", Vector3(lipX, LIP_H, openL), mat,
        Vector3((openW + lipX) * 0.5, lipY, 0))
end

--- 盘子放进餐槽后的节点高度（盘沿压在台面上，留 2mm 避免共面闪烁）
---@return number
local function SlotRestY()
    return COUNTER_TOP_Y - (FLOOR_H + WALL_H) + 0.002
end

--- 端盘目标位姿：水平朝前、固定高度，视角俯仰不参与
---@param cameraNode Node
---@return Vector3
---@return Quaternion
local function CarryPose(cameraNode)
    local fwd = cameraNode.rotation * Vector3(0, 0, 1)
    local len = math.sqrt(fwd.x * fwd.x + fwd.z * fwd.z)
    ---@type Quaternion
    local yawRot
    if len < 0.0001 then
        fwd = Vector3(0, 0, 1)
        yawRot = Quaternion()
    else
        fwd = Vector3(fwd.x / len, 0, fwd.z / len)
        yawRot = Quaternion(math.deg(math.atan2(fwd.x, fwd.z)), Vector3.UP)
    end
    local pos = Vector3(
        cameraNode.position.x + fwd.x * HAND_FORWARD,
        cameraNode.position.y + HAND_HEIGHT,
        cameraNode.position.z + fwd.z * HAND_FORWARD)
    return pos, yawRot * HAND_TILT
end

--- 初始化：root 为盘子挂载节点（位于原点），slots 为餐槽的 x/z 坐标
---@param root Node
---@param mats GameMaterials
---@param slots { x: number, z: number }[]
function Tray.Init(root, mats, slots)
    root_ = root
    mats_ = mats
    slots_ = slots
    occupied_ = {}
    state_ = STATE_NONE
    tray_ = nil
    mergeTarget_ = nil
end

--- 在指定节点上搭一只空餐盘（与玩家端的一致），供成品展示用
---@param node Node
---@param mats GameMaterials
function Tray.BuildEmpty(node, mats)
    BuildTray(node, mats)
end

-- 顾客套餐托盘：长方形不锈钢食堂盘（长边沿 X）。上排三个菜位、下方正中一个饭位，
-- 内盘面略低、两端有握把，四张菜图分别贴在内盘面上
local SERVE_W = 0.62
local SERVE_D = 0.44
local SERVE_BASE_T = 0.010
local SERVE_FLOOR_T = 0.003
local SERVE_RIM_T = 0.028
local SERVE_RIM_H = 0.020
-- 内盘面上表面（菜贴着这层）
local SERVE_FLOOR_TOP = SERVE_BASE_T + SERVE_FLOOR_T
local SERVE_HANDLE_Y = 0.024
local SERVE_HANDLE_LEN = 0.18

-- 菜位：盘子大小固定，上排三个菜横向排开，米饭放在下方正中
local SERVE_PLATE = 0.176
local SERVE_WELL_R = 0.090
---@type { x: number, z: number }[]
local SERVE_SLOTS = {
    { x = -0.185, z = 0.098 }, -- 上排左：青椒炒肉
    { x = 0.0, z = 0.098 },    -- 上排中：番茄滑蛋
    { x = 0.185, z = 0.098 },  -- 上排右：招牌卤猪脚
    { x = 0.0, z = -0.098 },   -- 下方正中：米饭
}

--- 独立倒角的静态盒体（U.Box 固定 1cm 倒角，薄件会鼓成枕头）
---@param parent Node
---@param name string
---@param size Vector3
---@param mat Material
---@param pos Vector3
---@param chamfer number
local function ChamferBox(parent, name, size, mat, pos, chamfer)
    local model = ChamferBoxGeometry(size.x, size.y, size.z, chamfer):ToModel()
    U.Model(parent, name, model, mat, pos)
end

--- 顾客套餐托盘：盘底 + 内盘面 + 四周立沿 + 两端握把
---@param node Node
---@param mats GameMaterials
local function BuildServeTray(node, mats)
    local steel = mats.traySteel
    local inner = mats.trayFloor

    ChamferBox(node, "ServeTrayBase",
        Vector3(SERVE_W, SERVE_BASE_T, SERVE_D), steel,
        Vector3(0, SERVE_BASE_T * 0.5, 0), 0.004)
    ChamferBox(node, "ServeTrayFloor",
        Vector3(SERVE_W - SERVE_RIM_T * 2 + 0.004, SERVE_FLOOR_T,
            SERVE_D - SERVE_RIM_T * 2 + 0.004), inner,
        Vector3(0, SERVE_BASE_T + SERVE_FLOOR_T * 0.5, 0), 0.002)

    -- 每个菜位垫一层比盘子略大的暗色圆台，菜放上去不显得悬在盘面上
    local wellModel = CylinderGeometry(SERVE_WELL_R, SERVE_WELL_R, 0.0012, 28):ToModel()
    for _, slot in ipairs(SERVE_SLOTS) do
        U.Model(node, "ServeTrayWell", wellModel, mats.trayWell,
            Vector3(slot.x, SERVE_FLOOR_TOP + 0.0006, slot.z))
    end

    local wallY = SERVE_BASE_T + SERVE_RIM_H * 0.5
    local sideX = SERVE_W * 0.5 - SERVE_RIM_T * 0.5
    local sideZ = SERVE_D * 0.5 - SERVE_RIM_T * 0.5
    ChamferBox(node, "ServeTrayRimL",
        Vector3(SERVE_RIM_T, SERVE_RIM_H, SERVE_D), steel,
        Vector3(-sideX, wallY, 0), 0.005)
    ChamferBox(node, "ServeTrayRimR",
        Vector3(SERVE_RIM_T, SERVE_RIM_H, SERVE_D), steel,
        Vector3(sideX, wallY, 0), 0.005)
    ChamferBox(node, "ServeTrayRimF",
        Vector3(SERVE_W - SERVE_RIM_T * 2, SERVE_RIM_H, SERVE_RIM_T), steel,
        Vector3(0, wallY, sideZ), 0.005)
    ChamferBox(node, "ServeTrayRimB",
        Vector3(SERVE_W - SERVE_RIM_T * 2, SERVE_RIM_H, SERVE_RIM_T), steel,
        Vector3(0, wallY, -sideZ), 0.005)

    -- 四角补一块略凸的圆角柱：两段直沿在转角处各自倒角，会留下一条 V 形缺口
    for _, sx in ipairs({ -1.0, 1.0 }) do
        for _, sz in ipairs({ -1.0, 1.0 }) do
            ChamferBox(node, "ServeTrayCorner",
                Vector3(SERVE_RIM_T + 0.002, SERVE_RIM_H, SERVE_RIM_T + 0.002), steel,
                Vector3(sx * sideX, wallY, sz * sideZ), 0.008)
        end
    end

    -- 两端握把：贴在外沿上的窄条 + 两段短臂，看起来像能上手端起的盘沿
    for _, sx in ipairs({ -1.0, 1.0 }) do
        local barX = sx * (SERVE_W * 0.5 + 0.016)
        ChamferBox(node, "ServeTrayGrip",
            Vector3(0.012, 0.016, SERVE_HANDLE_LEN), steel,
            Vector3(barX, SERVE_HANDLE_Y, 0), 0.004)
        for _, sz in ipairs({ -1.0, 1.0 }) do
            ChamferBox(node, "ServeTrayGripArm",
                Vector3(0.020, 0.014, 0.014), mats.trayWell,
                Vector3(sx * (SERVE_W * 0.5 + 0.004), SERVE_HANDLE_Y,
                    sz * SERVE_HANDLE_LEN * 0.5), 0.003)
        end
    end
end

--- 在指定节点上搭一只顾客套餐托盘（空盘，菜由 Dishes 铺上去）
---@param node Node
---@param mats GameMaterials
function Tray.BuildServeTray(node, mats)
    BuildServeTray(node, mats)
end

--- 顾客套餐托盘内盘面上表面高度（菜贴着这里）
---@return number
function Tray.ServeFloorTop()
    return SERVE_FLOOR_TOP
end

--- 顾客套餐托盘的菜位（托盘局部坐标）
---@return { x: number, z: number }[]
function Tray.ServeSlots()
    return SERVE_SLOTS
end

--- 顾客套餐托盘上每张菜图的边长
---@return number
function Tray.ServePlateSize()
    return SERVE_PLATE
end

--- 餐盘落进槽位后的节点高度（盘沿压在台面上）
---@return number
function Tray.RestY()
    return SlotRestY()
end

--- 盘底上表面在盘子局部坐标里的高度
---@return number
function Tray.FloorTop()
    return FLOOR_H
end

--- 标记槽位已被占用；传入展示盘节点时，玩家可以把新盘合并进来
---@param index integer
---@param node? Node
---@param name? string 菜品名（售卖弹窗展示用）
---@param image? string 菜品图（售卖弹窗展示用）
---@param portions? integer 初始可出餐份数
function Tray.MarkOccupied(index, node, name, image, portions)
    if slots_[index] ~= nil then
        if node ~= nil then
            occupied_[index] = {
                node = node,
                display = true,
                name = name or "",
                image = image or "",
                portions = portions or PORTIONS_PER_PLATE,
            }
        else
            occupied_[index] = true
        end
    end
end

--- 在菜板上准备一只盘子；已有盘子在菜板上时复用（必须装同一道菜）
---@param pos Vector3
---@param dishName? string 菜品名，默认招牌卤猪脚
---@param dishImage? string 菜品图
---@param withSauce? boolean 是否铺一层卤汁，默认 true
---@return Node|nil
function Tray.BeginOnBoard(pos, dishName, dishImage, withSauce)
    local name = dishName or Tray.PLAYER_DISH_NAME
    if state_ == STATE_BOARD and tray_ ~= nil then
        if dishName_ ~= name then
            return nil
        end
        return tray_
    end
    if root_ == nil or mats_ == nil then
        return nil
    end
    if state_ == STATE_GRABBING or state_ == STATE_CARRIED or state_ == STATE_PLACING then
        return nil
    end
    dishName_ = name
    dishImage_ = dishImage or Tray.PLAYER_DISH_IMAGE
    local node = root_:CreateChild("FastFoodTray")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")
    BuildTray(node, mats_)
    if withSauce ~= false then
        -- 盘底一层卤汁：剁好的猪脚泡在汁里，端到前台也带着
        local sauceGeo = CircleGeometry(0.19, 36)
        sauceGeo:ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
        local sauceNode = node:CreateChild("BraiseSauce")
        sauceNode:AddTag("NoStaticMerge")
        sauceNode:AddTag("NoCollision")
        sauceNode.position = Vector3(0, FLOOR_H + 0.002, 0)
        local sauceModel = sauceNode:CreateComponent("StaticModel")
        sauceModel.model = sauceGeo:ToModel()
        sauceModel.material = mats_.braiseSauce
        sauceModel.castShadows = false
    end
    node.position = pos
    node.rotation = Quaternion()
    tray_ = node
    state_ = STATE_BOARD
    generation_ = generation_ + 1
    return node
end

--- 盘子里已经装了几件（猪脚切块或牛肉丸）
---@return integer
function Tray.PieceCount()
    if tray_ == nil then
        return 0
    end
    local count = 0
    for i = 0, tray_.numChildren - 1 do
        local child = tray_:GetChild(i)
        local childName = child.name
        if childName:sub(1, 12) == "ChoppedPiece" or childName:sub(1, 8) == "BeefBall"
            or childName:sub(1, 12) == "TomatoEggDis" then
            count = count + 1
        end
    end
    return count
end

--- 前台槽里是否已经有玩家摆好的菜（可售卖）
---@return boolean
function Tray.HasPlayerDish()
    for _, target in pairs(occupied_) do
        if type(target) == "table" then
            local entry = target --[[@as { node: Node, display: boolean }]]
            if not entry.display then
                return true
            end
        end
    end
    return false
end

---@class TrayDishInfo
---@field index integer
---@field name string
---@field image string
---@field portions integer

--- 列出前台各餐槽里摆着的菜（空槽跳过），供售卖弹窗陈列
---@return TrayDishInfo[]
function Tray.GetSlotDishes()
    ---@type TrayDishInfo[]
    local dishes = {}
    for i = 1, #slots_ do
        local target = occupied_[i]
        if type(target) == "table" then
            local entry = target --[[@as SlotEntry]]
            dishes[#dishes + 1] = {
                index = i,
                name = entry.name or "",
                image = entry.image or "",
                portions = entry.portions or 1,
            }
        end
    end
    return dishes
end

--- 某种菜当前是否还有可出餐的份数
---@param name string
---@return boolean
function Tray.HasDishPortion(name)
    for i = 1, #slots_ do
        local target = occupied_[i]
        if type(target) == "table" then
            local entry = target --[[@as SlotEntry]]
            if entry.name == name and (entry.portions or 0) > 0 then
                return true
            end
        end
    end
    return false
end

--- 卖出一份：从该菜里扣 1 份
---@param name string
---@return boolean
function Tray.TakeDishPortion(name)
    for i = 1, #slots_ do
        local target = occupied_[i]
        if type(target) == "table" then
            local entry = target --[[@as SlotEntry]]
            if entry.name == name and (entry.portions or 0) > 0 then
                entry.portions = entry.portions - 1
                return true
            end
        end
    end
    return false
end

--- 新的一天把展示菜的份数补满；skipNames 里是玩家自己做的菜，不重置
---@param skipNames? table<string, boolean>
function Tray.RestockDisplayDishes(skipNames)
    for i = 1, #slots_ do
        local target = occupied_[i]
        if type(target) == "table" then
            local entry = target --[[@as SlotEntry]]
            if entry.display and not (skipNames ~= nil and skipNames[entry.name] == true) then
                entry.portions = PORTIONS_PER_PLATE
            end
        end
    end
end

--- 端起菜板上的盘子
---@return boolean
function Tray.Grab()
    if state_ ~= STATE_BOARD or tray_ == nil then
        return false
    end
    state_ = STATE_GRABBING
    return true
end

--- 把菜板上装好切块的盘子挪到暂存位（继续勾下一只时用，不端起）。
--- 盘子仍归菜板这一批，点「离开」时才端走。
---@param pos Vector3
function Tray.MoveOnBoard(pos)
    if state_ ~= STATE_BOARD or tray_ == nil then
        return
    end
    tray_.position = pos
end

--- 找一个够得着的槽位：优先同菜品的展示槽，其次空槽，最后同菜品的玩家盘（合并）；
--- 展示菜盘里只有同名的才能被打下来替换，别的菜不能覆盖
---@param pos Vector3
---@return integer|nil
function Tray.FindSlotNear(pos)
    if state_ ~= STATE_CARRIED then
        return nil
    end
    ---@type integer|nil
    local bestDisplay
    local bestDisplayDist = 2.2
    -- 这道菜有专属展示槽时，只能补到展示槽，不能占用玩家自己的空槽
    local displayExists = false
    ---@type integer|nil
    local bestEmpty
    local bestEmptyDist = 1.75
    ---@type integer|nil
    local bestPlayer
    local bestPlayerDist = 1.75
    for i, slot in ipairs(slots_) do
        local dx = pos.x - slot.x
        local dz = pos.z - slot.z
        local dist = math.sqrt(dx * dx + dz * dz)
        local target = occupied_[i]
        if target == nil then
            if dist < bestEmptyDist then
                bestEmptyDist = dist
                bestEmpty = i
            end
        elseif type(target) == "table" then
            local entry = target --[[@as { node: Node, display: boolean, name: string }]]
            if (entry.name or "") == dishName_ then
                if entry.display then
                    displayExists = true
                    if dist < bestDisplayDist then
                        bestDisplayDist = dist
                        bestDisplay = i
                    end
                elseif dist < bestPlayerDist then
                    bestPlayerDist = dist
                    bestPlayer = i
                end
            end
        end
    end
    if displayExists then
        return bestDisplay
    end
    if bestEmpty ~= nil then
        return bestEmpty
    end
    return bestPlayer
end

--- 把端着的盘子放进指定槽位
---@param index integer
---@return boolean
function Tray.Place(index)
    if state_ ~= STATE_CARRIED or tray_ == nil then
        return false
    end
    if slots_[index] == nil then
        return false
    end
    local target = occupied_[index]
    if target == true then
        return false
    end
    mergeTarget_ = nil
    mergeTargetEntry_ = nil
    addPortionEntry_ = nil
    if type(target) == "table" then
        local entry = target --[[@as SlotEntry]]
        if (entry.name or "") ~= dishName_ then
            return false
        end
        if entry.display then
            -- 同名展示菜：展示盘继续摆着，只累加份数
            addPortionEntry_ = entry
        else
            mergeTarget_ = entry.node
            mergeTargetEntry_ = entry
        end
    end
    placingIndex_ = index
    animT_ = 0.0
    startPos_ = tray_.position
    startRot_ = tray_.rotation
    state_ = STATE_PLACING
    return true
end

--- 每帧更新：端盘跟随相机 / 落槽动画
---@param dt number
---@param cameraNode Node
function Tray.Update(dt, cameraNode)
    if tray_ == nil then
        return
    end
    if state_ == STATE_GRABBING or state_ == STATE_CARRIED then
        local targetPos, targetRot = CarryPose(cameraNode)
        if state_ == STATE_CARRIED then
            tray_.position = targetPos
            tray_.rotation = targetRot
        else
            local k = 1.0 - math.exp(-dt * 12.0)
            local pos = tray_.position:Lerp(targetPos, k)
            tray_.position = pos
            tray_.rotation = tray_.rotation:Slerp(targetRot, k)
            if (pos - targetPos):Length() < 0.02 then
                tray_.position = targetPos
                tray_.rotation = targetRot
                state_ = STATE_CARRIED
            end
        end
    elseif state_ == STATE_PLACING then
        animT_ = animT_ + dt
        local k = math.min(animT_ / PLACE_TIME, 1.0)
        local slot = slots_[placingIndex_]
        if slot == nil then
            return
        end
        -- 合并到已有盘子时停在它上方，避免新盘和旧盘在同一位置重叠
        local targetY = SlotRestY()
        if mergeTarget_ ~= nil or addPortionEntry_ ~= nil then
            targetY = targetY + 0.16
        end
        local target = Vector3(slot.x, targetY, slot.z)
        -- 先水平对到槽口正上方，再垂直落下；斜线插槽会让盘身扫过台面洞沿
        local hk = math.min(k / PLACE_GLIDE, 1.0)
        local h = hk * hk * (3.0 - 2.0 * hk)
        local vk = math.max((k - PLACE_GLIDE) / (1.0 - PLACE_GLIDE), 0.0)
        local v = vk * vk * (3.0 - 2.0 * vk)
        tray_.position = Vector3(
            startPos_.x + (target.x - startPos_.x) * h,
            startPos_.y + (target.y - startPos_.y) * v,
            startPos_.z + (target.z - startPos_.z) * h)
        tray_.rotation = startRot_:Slerp(Quaternion(), h)
        if k >= 1.0 then
            tray_.position = target
            tray_.rotation = Quaternion()
            if addPortionEntry_ ~= nil then
                -- 同菜品的展示槽：展示盘不动，这一盘折成 5 份餐后收走空盘
                addPortionEntry_.portions = (addPortionEntry_.portions or 0) + PORTIONS_PER_PLATE
                tray_:Remove()
                tray_ = nil
                addPortionEntry_ = nil
            elseif mergeTarget_ ~= nil then
                -- 目标槽已经有同菜品的玩家盘：把盘里的件并上去，这一盘也折成 5 份
                MergePieces(tray_, mergeTarget_)
                if mergeTargetEntry_ ~= nil then
                    mergeTargetEntry_.portions = (mergeTargetEntry_.portions or 0) + PORTIONS_PER_PLATE
                    mergeTargetEntry_ = nil
                end
                tray_:Remove()
                tray_ = nil
                mergeTarget_ = nil
            else
                occupied_[placingIndex_] = {
                    node = tray_,
                    display = false,
                    name = dishName_,
                    image = dishImage_,
                    portions = PORTIONS_PER_PLATE,
                }
            end
            state_ = STATE_PLACED
        end
    end
end

---@return boolean
function Tray.IsOnBoard()
    return state_ == STATE_BOARD
end

---@return boolean
function Tray.IsCarried()
    return state_ == STATE_GRABBING or state_ == STATE_CARRIED
end

---@return boolean
function Tray.IsPlacing()
    return state_ == STATE_PLACING
end

---@return boolean
function Tray.IsPlaced()
    return state_ == STATE_PLACED
end

--- 端盘 / 落槽途中，不能再去勾猪脚
---@return boolean
function Tray.IsBusy()
    return state_ == STATE_GRABBING or state_ == STATE_CARRIED or state_ == STATE_PLACING
end

--- 当前盘子批次号，用来判断"新一盘"
---@return integer
function Tray.Generation()
    return generation_
end

return Tray
