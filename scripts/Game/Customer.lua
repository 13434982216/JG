-- 三视图 2D 顾客：billboard 始终面向玩家，按玩家相对顾客的方位切换正视 / 侧视 / 后视
-- 顾客依次从门外进店，在收银台前排成一队；行走时播放对应朝向的走路序列帧
local Collision = require("Game.Collision")
local Room = require("Game.Room")
local Furniture = require("Game.Furniture")
local Tray = require("Game.Tray")
local Dishes = require("Game.Dishes")

local Customer = {}

local VIEW_FRONT = 1
local VIEW_SIDE = 2
local VIEW_BACK = 3

local TEX_IDLE = {
    "image/customer_front_hd.png",
    "image/customer_side_hd.png",
    "image/customer_back_hd.png",
}

-- 三个朝向各 4 帧走路循环（正视 / 侧视 / 后视）
---@type string[][]
local TEX_WALK = {
    {
        "image/customer_walk_front_0.png",
        "image/customer_walk_front_1.png",
        "image/customer_walk_front_2.png",
        "image/customer_walk_front_3.png",
    },
    {
        "image/customer_walk_side_0.png",
        "image/customer_walk_side_1.png",
        "image/customer_walk_side_2.png",
        "image/customer_walk_side_3.png",
    },
    {
        "image/customer_walk_back_0.png",
        "image/customer_walk_back_1.png",
        "image/customer_walk_back_2.png",
        "image/customer_walk_back_3.png",
    },
}

local FRAME_COUNT = 4
local FRAME_TIME = 0.13

-- 坐姿三视图（正视 / 侧视 / 后视）
---@type string[]
local TEX_SIT = {
    "image/customer_sit_front.png",
    "image/customer_sit_side.png",
    "image/customer_sit_back.png",
}

-- 立绘人物高约 1.8m；静止图 1024x2048，走路帧 480x768（比例 0.625）
local HEIGHT = 1.85
local ASPECT_IDLE = 1024.0 / 2048.0
local ASPECT_WALK = 480.0 / 768.0
-- 坐姿立绘：人物在椅子上，脚踩地
local HEIGHT_SIT = 1.32
local ASPECT_SIT = 512.0 / 1024.0

-- 职业顾客：每种职业一套独立的脸和装扮（站立三视图 + 坐姿三视图）
-- 没有逐帧走路图时，用静止立绘加轻微起伏模拟走路
---@class CustomerLookDef
---@field name string
---@field avatar string
---@field idle string[]
---@field walk string[][]|nil
---@field sit string[]
---@field height number
---@field aspectIdle number
---@field aspectWalk number
---@field aspectSit number
---@type CustomerLookDef[]
local LOOK_DEFS = {
    {
        name = "普通顾客",
        avatar = "image/customer_avatar.png",
        idle = TEX_IDLE,
        walk = TEX_WALK,
        sit = TEX_SIT,
        height = HEIGHT,
        aspectIdle = ASPECT_IDLE,
        aspectWalk = ASPECT_WALK,
        aspectSit = ASPECT_SIT,
    },
    {
        name = "外卖骑手",
        avatar = "image/customer_avatar_rider.png",
        idle = {
            "image/customer_rider_front.png",
            "image/customer_rider_side.png",
            "image/customer_rider_back.png",
        },
        walk = {
            {
                "image/customer_rider_walk_front_0.png",
                "image/customer_rider_walk_front_1.png",
                "image/customer_rider_walk_front_2.png",
                "image/customer_rider_walk_front_3.png",
            },
            {
                "image/customer_rider_walk_side_0.png",
                "image/customer_rider_walk_side_1.png",
                "image/customer_rider_walk_side_2.png",
                "image/customer_rider_walk_side_3.png",
            },
            {
                "image/customer_rider_walk_back_0.png",
                "image/customer_rider_walk_back_1.png",
                "image/customer_rider_walk_back_2.png",
                "image/customer_rider_walk_back_3.png",
            },
        },
        sit = {
            "image/customer_rider_sit_front.png",
            "image/customer_rider_sit_side.png",
            "image/customer_rider_sit_back.png",
        },
        height = 1.80,
        aspectIdle = 0.4821,
        aspectWalk = 0.4823,
        aspectSit = 0.4742,
    },
    {
        name = "建筑工人",
        avatar = "image/customer_avatar_worker.png",
        idle = {
            "image/customer_worker_front.png",
            "image/customer_worker_side.png",
            "image/customer_worker_back.png",
        },
        walk = {
            {
                "image/customer_worker_walk_front_0.png",
                "image/customer_worker_walk_front_1.png",
                "image/customer_worker_walk_front_2.png",
                "image/customer_worker_walk_front_3.png",
            },
            {
                "image/customer_worker_walk_side_0.png",
                "image/customer_worker_walk_side_1.png",
                "image/customer_worker_walk_side_2.png",
                "image/customer_worker_walk_side_3.png",
            },
            {
                "image/customer_worker_walk_back_0.png",
                "image/customer_worker_walk_back_1.png",
                "image/customer_worker_walk_back_2.png",
                "image/customer_worker_walk_back_3.png",
            },
        },
        sit = {
            "image/customer_worker_sit_front.png",
            "image/customer_worker_sit_side.png",
            "image/customer_worker_sit_back.png",
        },
        height = 1.88,
        aspectIdle = 0.4976,
        aspectWalk = 0.5109,
        aspectSit = 0.5013,
    },
    {
        name = "上班族",
        avatar = "image/customer_avatar_office.png",
        idle = {
            "image/customer_office_front.png",
            "image/customer_office_side.png",
            "image/customer_office_back.png",
        },
        walk = {
            {
                "image/customer_office_walk_front_0.png",
                "image/customer_office_walk_front_1.png",
                "image/customer_office_walk_front_2.png",
                "image/customer_office_walk_front_3.png",
            },
            {
                "image/customer_office_walk_side_0.png",
                "image/customer_office_walk_side_1.png",
                "image/customer_office_walk_side_2.png",
                "image/customer_office_walk_side_3.png",
            },
            {
                "image/customer_office_walk_back_0.png",
                "image/customer_office_walk_back_1.png",
                "image/customer_office_walk_back_2.png",
                "image/customer_office_walk_back_3.png",
            },
        },
        sit = {
            "image/customer_office_sit_front.png",
            "image/customer_office_sit_side.png",
            "image/customer_office_sit_back.png",
        },
        height = 1.80,
        aspectIdle = 0.4988,
        aspectWalk = 0.4986,
        aspectSit = 0.4716,
    },
    {
        name = "学生",
        avatar = "image/customer_avatar_student.png",
        idle = {
            "image/customer_student_front.png",
            "image/customer_student_side.png",
            "image/customer_student_back.png",
        },
        walk = {
            {
                "image/customer_student_walk_front_0.png",
                "image/customer_student_walk_front_1.png",
                "image/customer_student_walk_front_2.png",
                "image/customer_student_walk_front_3.png",
            },
            {
                "image/customer_student_walk_side_0.png",
                "image/customer_student_walk_side_1.png",
                "image/customer_student_walk_side_2.png",
                "image/customer_student_walk_side_3.png",
            },
            {
                "image/customer_student_walk_back_0.png",
                "image/customer_student_walk_back_1.png",
                "image/customer_student_walk_back_2.png",
                "image/customer_student_walk_back_3.png",
            },
        },
        sit = {
            "image/customer_student_sit_front.png",
            "image/customer_student_sit_side.png",
            "image/customer_student_sit_back.png",
        },
        height = 1.82,
        aspectIdle = 0.4486,
        aspectWalk = 0.4484,
        aspectSit = 0.5941,
    },
}
-- 坐下吃一会儿再离店（秒）
local SIT_EAT_TIME = 16.0
-- 顾客耐心：从进店排队开始计时，耗尽后生气离店（秒）
local PATIENCE_SECONDS = 50.0
-- 坐下时身体略向桌边前移，避免和椅背/椅面穿插
local SIT_FORWARD = 0.10
-- 端着的餐盘在身体前方的高度与距离
local TRAY_CARRY_FORWARD = 0.34
local TRAY_CARRY_HEIGHT = 1.02
-- 餐桌桌面高度（桌面盒厚 0.05、中心 0.745，上表面在 0.77）
local TABLE_TOP_Y = 0.77
local TABLE_FOOD_OFFSET = 0.36
-- 图底部约 1% 留白，抬一点让鞋底踩在地上
local FLOOR_LIFT = 0.02
-- 脚下柔和阴影，避免 2D 立绘像浮在半空
local SHADOW_SIZE = 1.02
local SHADOW_Y = 0.012
local BODY_BLOCK_RADIUS = 0.28

-- 收银台前的队伍：队首正对刷卡机 / 收银机，队尾沿 +z 排开
---@type { x: number, z: number }[]
local QUEUE = {
    { x = 4.62, z = -1.15 },
    { x = 4.62, z = 0.10 },
    { x = 4.62, z = 1.35 },
}
local SPAWN_DELAY = 1.0
local SPAWN_INTERVAL = 4.0

local WALK_SPEED = 1.25
local TURN_SPEED = 7.0

-- 队首面向 +X（收银台方向），排队的人面向队首（-Z）
local ORDER_YAW = math.pi * 0.5
local WAIT_YAW = math.pi
local START_YAW = math.pi

-- 正 / 后视的判定半角，其余区间显示侧视
local FRONT_HALF_ANGLE = 45.0
local BACK_HALF_ANGLE = 45.0

---@class CustomerViewMats
---@field idle Material
---@field frames Material[]

---@class CustomerLook
---@field name string
---@field avatar string
---@field mats table<integer, CustomerViewMats>
---@field sitMats table<integer, Material>
---@field height number
---@field heightSit number
---@field aspectIdle number
---@field aspectWalk number
---@field aspectSit number
---@field hasWalkFrames boolean

---@class CustomerShared
---@field root Node
---@field model Model
---@field looks CustomerLook[]
---@field gameMats GameMaterials
---@field shadowModel Model
---@field shadowMat Material

---@class CustomerUnit
---@field node Node
---@field model StaticModel
---@field shadow Node|nil
---@field look CustomerLook
---@field view integer
---@field mirror boolean
---@field moving boolean
---@field frame integer
---@field frameTimer number
---@field walkClock number
---@field matKey string
---@field facing number
---@field x number
---@field z number
---@field path { x: number, z: number }[]
---@field pathIndex integer
---@field slot integer
---@field state string -- "walking" | "ordering" | "waiting" | "to_seat" | "sitting" | "leaving"
---@field queued boolean -- 是否已站到队列位置（到队后才开始消耗耐心）
---@field patience number -- 剩余耐心 0..1
---@field blockKey string
---@field done boolean
---@field seat FurnitureSeat|nil
---@field seatYaw number|nil
---@field eatTimer number
---@field tray Node|nil
---@field order string[]|nil

---@type CustomerShared|nil
local shared_
---@type CustomerUnit[]
local units_ = {}
-- 端盘去座位 / 正在用餐的顾客，不占队列位置
---@type CustomerUnit[]
local seatedUnits_ = {}
-- 付完钱往门外走的顾客，不再占队列位置
---@type CustomerUnit[]
local leavingUnits_ = {}
local spawnClock_ = 0.0
local spawnedCount_ = 0
local spawnSerial_ = 0

---@param from number
---@param to number
---@return number
local function ShortestAngle(from, to)
    return (to - from + math.pi) % (2.0 * math.pi) - math.pi
end

--- 带透明通道的无光照贴图材质
---@param texPath string
---@return Material|nil
local function MakeMaterial(texPath)
    local texture = cache:GetResource("Texture2D", texPath)
    if texture == nil then
        return nil
    end
    texture:SetFilterMode(FILTER_ANISOTROPIC)
    texture:SetAnisotropy(8)
    local mat = Material:new()
    mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlitAlpha.xml"))
    mat:SetTexture(TU_DIFFUSE, texture)
    -- Technique 默认 0.6 会压暗贴图；这里进一步压暗并偏冷，融进雨夜店内的灯光
    mat:SetShaderParameter("MatDiffColor", Variant(Color(0.45, 0.47, 0.53, 1.0)))
    mat.cullMode = CULL_NONE
    return mat
end

--- 每个顾客脚下的圆形投影（跟人一起移动，不参与静态合批）
---@param x number
---@param z number
---@return Node|nil
local function BuildShadow(x, z)
    local s = shared_
    if s == nil then
        return nil
    end

    local node = s.root:CreateChild("CustomerShadow")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")
    node.position = Vector3(x, SHADOW_Y, z)
    node.scale = Vector3(SHADOW_SIZE, 1.0, SHADOW_SIZE)

    local comp = node:CreateComponent("StaticModel")
    comp.model = s.shadowModel
    comp.material = s.shadowMat
    comp.castShadows = false
    return node
end

--- 逐帧转向目标朝向，避免瞬移式扭头
---@param u CustomerUnit
---@param desired number
---@param dt number
local function TurnToward(u, desired, dt)
    local delta = ShortestAngle(u.facing, desired)
    local maxStep = TURN_SPEED * dt
    if delta > maxStep then
        delta = maxStep
    elseif delta < -maxStep then
        delta = -maxStep
    end
    u.facing = (u.facing + delta + math.pi) % (2.0 * math.pi) - math.pi
end

--- 从门外进店，走到自己的队列位置
---@param slot integer
---@return { x: number, z: number }[]
local function BuildPath(slot)
    local place = QUEUE[slot]
    if place == nil then
        return {}
    end
    -- 先沿大门内沿走到柜台前，再顺着队列线走到自己的位置
    local approachZ = place.z + 1.5
    return {
        { x = 0.0, z = 12.8 },
        { x = 0.0, z = 10.4 },
        { x = 0.0, z = 7.0 },
        { x = 1.6, z = 5.6 },
        { x = 3.9, z = 3.2 },
        { x = 4.62, z = approachZ },
        { x = place.x, z = place.z },
    }
end

--- 生成一位顾客，排到指定队列位置
---@param slot integer
local function SpawnUnit(slot)
    local s = shared_
    if s == nil then
        return
    end
    local path = BuildPath(slot)
    ---@type { x: number, z: number }|nil
    local start = path[1]
    if start == nil then
        return
    end

    -- 按入门顺序轮换职业，保证不会一直是同一个人
    spawnSerial_ = spawnSerial_ + 1
    local look = s.looks[((spawnSerial_ - 1) % #s.looks) + 1]
    if look == nil then
        return
    end

    local node = s.root:CreateChild("Customer" .. tostring(slot))
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")
    node.position = Vector3(start.x, -FLOOR_LIFT, start.z)
    node.scale = Vector3(look.height * look.aspectIdle, look.height, 1.0)
    node.rotation = Quaternion(math.deg(START_YAW), Vector3.UP)

    local modelComp = node:CreateComponent("StaticModel")
    modelComp.model = s.model
    modelComp.material = look.mats[VIEW_FRONT].idle
    modelComp.castShadows = false

    local blockKey = "customer_" .. tostring(spawnSerial_)

    units_[slot] = {
        node = node,
        model = modelComp,
        shadow = BuildShadow(start.x, start.z),
        look = look,
        view = VIEW_FRONT,
        mirror = false,
        moving = true,
        frame = 1,
        frameTimer = 0.0,
        walkClock = 0.0,
        matKey = "1_i",
        facing = START_YAW,
        x = start.x,
        z = start.z,
        path = path,
        pathIndex = 1,
        slot = slot,
        state = "walking",
        queued = false,
        patience = 1.0,
        blockKey = blockKey,
        done = false,
        seat = nil,
        seatYaw = nil,
        eatTimer = 0.0,
        tray = nil,
        order = nil,
    }

    Collision.UpsertBlock(blockKey,
        start.x - BODY_BLOCK_RADIUS, start.x + BODY_BLOCK_RADIUS,
        start.z - BODY_BLOCK_RADIUS, start.z + BODY_BLOCK_RADIUS)

    print(string.format("[清馨] 第 %d 位顾客（%s）从门外走向收银台", spawnSerial_, look.name))
end

---@param root Node
---@param gameMats GameMaterials
function Customer.Build(root, gameMats)
    local geo = PlaneGeometry(1, 1)
    -- 旋转中心移到脚底：平面整体上移半格，节点绕脚底对准相机
    geo:Translate(0.0, 0.5, 0.0)
    -- 平面默认正面朝 -Z，先转 180° 让正面朝 +Z
    geo:ApplyQuaternion(Quaternion(180.0, Vector3.UP))
    local model = geo:ToModel()

    --- 每种职业各建一套材质；某套立绘缺失时只跳过该职业，至少保留普通顾客
    ---@type CustomerLook[]
    local looks = {}
    for _, def in ipairs(LOOK_DEFS) do
        ---@type table<integer, CustomerViewMats>
        local mats = {}
        local ok = true
        for view = 1, 3 do
            local idlePath = def.idle[view]
            local idle = idlePath and MakeMaterial(idlePath) or nil
            if idle == nil then
                print(string.format("[清馨] 顾客立绘加载失败(%s)：%s", def.name, tostring(idlePath)))
                ok = false
                break
            end
            ---@type Material[]
            local frames = {}
            local walk = def.walk
            if walk ~= nil then
                local walkTex = walk[view]
                for i = 1, FRAME_COUNT do
                    local framePath = walkTex and walkTex[i] or nil
                    frames[i] = framePath and MakeMaterial(framePath) or nil
                    if frames[i] == nil then
                        print(string.format("[清馨] 顾客走路帧加载失败(%s)：%s", def.name, tostring(framePath)))
                        ok = false
                    end
                end
            else
                for i = 1, FRAME_COUNT do
                    frames[i] = idle
                end
            end
            if not ok then
                break
            end
            mats[view] = { idle = idle, frames = frames }
        end
        if ok then
            ---@type table<integer, Material>
            local sitMats = {}
            for view = 1, 3 do
                local sitPath = def.sit[view]
                sitMats[view] = sitPath and MakeMaterial(sitPath) or nil
                if sitMats[view] == nil then
                    print(string.format("[清馨] 顾客坐姿加载失败(%s)：%s", def.name, tostring(sitPath)))
                    ok = false
                end
            end
            if ok then
                looks[#looks + 1] = {
                    name = def.name,
                    avatar = def.avatar,
                    mats = mats,
                    sitMats = sitMats,
                    height = def.height,
                    heightSit = HEIGHT_SIT * def.height / HEIGHT,
                    aspectIdle = def.aspectIdle,
                    aspectWalk = def.aspectWalk,
                    aspectSit = def.aspectSit,
                    hasWalkFrames = (def.walk ~= nil),
                }
            end
        end
    end

    local shadowGeo = PlaneGeometry(1, 1)
    -- 平面默认竖直，转到水平并让正面朝上
    shadowGeo:ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
    local shadowModel = shadowGeo:ToModel()

    local shadowTexture = cache:GetResource("Texture2D", "image/customer_shadow.png")
    local shadowMat = nil
    if shadowTexture ~= nil then
        shadowMat = Material:new()
        shadowMat:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlitAlpha.xml"))
        shadowMat:SetTexture(TU_DIFFUSE, shadowTexture)
        shadowMat:SetShaderParameter("MatDiffColor", Variant(Color(0.0, 0.0, 0.0, 1.0)))
        shadowMat.cullMode = CULL_NONE
    end

    if #looks == 0 or shadowMat == nil then
        print("[清馨] 顾客初始化失败")
        return
    end

    shared_ = {
        root = root,
        model = model,
        looks = looks,
        gameMats = gameMats,
        shadowModel = shadowModel,
        shadowMat = shadowMat,
    }
    units_ = {}
    seatedUnits_ = {}
    leavingUnits_ = {}
    spawnClock_ = 0.0
    spawnedCount_ = 0
    spawnSerial_ = 0
    print("[清馨] 顾客队列已就位（收银台前）")
end

--- 走到路点终点后的状态切换；离店的顾客标记为完成
---@param u CustomerUnit
local function FinishWalk(u)
    u.moving = false
    if u.state == "leaving" then
        u.done = true
        return
    end
    if u.state == "to_seat" then
        u.state = "sitting"
        if u.seatYaw ~= nil then
            u.facing = u.seatYaw
        end
        u.eatTimer = SIT_EAT_TIME
        -- 把端着的整份套餐托盘直接放到桌面上
        if u.tray ~= nil and u.seat ~= nil then
            local seat = u.seat
            local yaw = seat.yaw
            local fx = math.sin(yaw)
            local fz = math.cos(yaw)
            u.tray.position = Vector3(
                seat.tableX - fx * TABLE_FOOD_OFFSET,
                TABLE_TOP_Y + 0.002,
                seat.tableZ - fz * TABLE_FOOD_OFFSET)
            u.tray.rotation = Quaternion(math.deg(yaw), Vector3.UP)
        end
        print("[清馨] 顾客把餐盘放到桌上，开始用餐")
        return
    end
    -- 站进队列后才开始消耗耐心；入场走路和补位前不算等待
    u.queued = true
    u.state = (u.slot == 1) and "ordering" or "waiting"
    if u.slot == 1 then
        print("[清馨] 队首顾客走到收银台，开始点菜")
    end
end

--- 更新一位顾客的行走、朝向与动画
---@param u CustomerUnit
---@param cameraNode Node
---@param dt number
local function UpdateUnit(u, cameraNode, dt)
    -- 沿路点行走（进店排队 / 端盘去座位 / 付完钱离店）
    if u.state == "walking" or u.state == "leaving" or u.state == "to_seat" then
        ---@type { x: number, z: number }|nil
        local target = u.path[u.pathIndex + 1]
        if target == nil then
            FinishWalk(u)
        else
            local dx = target.x - u.x
            local dz = target.z - u.z
            local dist = math.sqrt(dx * dx + dz * dz)
            if dist <= 0.06 then
                u.x = target.x
                u.z = target.z
                u.pathIndex = u.pathIndex + 1
                if u.path[u.pathIndex + 1] == nil then
                    FinishWalk(u)
                end
            else
                local step = math.min(WALK_SPEED * dt, dist)
                u.x = u.x + dx / dist * step
                u.z = u.z + dz / dist * step
                u.moving = true
                TurnToward(u, math.atan2(dx, dz), dt)
            end
        end
    end

    if u.state == "ordering" then
        u.moving = false
        TurnToward(u, ORDER_YAW, dt)
    elseif u.state == "waiting" then
        u.moving = false
        TurnToward(u, WAIT_YAW, dt)
    end

    -- 走路帧推进；停下时回到静止立绘
    if u.moving then
        u.frameTimer = u.frameTimer + dt
        u.walkClock = u.walkClock + dt
        while u.frameTimer >= FRAME_TIME do
            u.frameTimer = u.frameTimer - FRAME_TIME
            u.frame = (u.frame % FRAME_COUNT) + 1
        end
    else
        u.frameTimer = 0.0
        u.walkClock = 0.0
    end

    -- 没有逐帧走路图的职业用轻微上下起伏代替迈步
    local bobY = 0.0
    if u.moving and not u.look.hasWalkFrames then
        bobY = math.abs(math.sin(u.walkClock * 7.0)) * 0.022
    end
    u.node.position = Vector3(u.x, -FLOOR_LIFT + bobY, u.z)
    if u.shadow ~= nil then
        u.shadow.position = Vector3(u.x, SHADOW_Y, u.z)
    end
    -- 端着的餐盘跟着人走，停在身前（放到桌上后不再跟随）
    if u.tray ~= nil and (u.state == "to_seat" or u.state == "leaving") then
        local fx = math.sin(u.facing)
        local fz = math.cos(u.facing)
        u.tray.position = Vector3(
            u.x + fx * TRAY_CARRY_FORWARD,
            TRAY_CARRY_HEIGHT,
            u.z + fz * TRAY_CARRY_FORWARD)
        u.tray.rotation = Quaternion(math.deg(u.facing), Vector3.UP)
    end

    -- 只做水平朝向：立绘保持竖直，绕 Y 轴转向玩家
    local camPos = cameraNode.position
    local dx = camPos.x - u.x
    local dz = camPos.z - u.z
    if dx * dx + dz * dz >= 0.0004 then
        local yawToCam = math.atan2(dx, dz)
        u.node.rotation = Quaternion(math.deg(yawToCam), Vector3.UP)

        -- 相机方位相对顾客自身朝向的角度
        local relDeg = math.deg(ShortestAngle(u.facing, yawToCam))
        local absDeg = math.abs(relDeg)

        local view
        local mirror = false
        if absDeg <= FRONT_HALF_ANGLE then
            view = VIEW_FRONT
        elseif absDeg >= 180.0 - BACK_HALF_ANGLE then
            view = VIEW_BACK
        else
            view = VIEW_SIDE
            -- 站立侧视素材看向 +X 一侧；坐姿素材朝向相反，镜像条件也要取反
            if u.state == "sitting" then
                mirror = relDeg > 0.0
            else
                mirror = relDeg < 0.0
            end
        end
        u.view = view
        u.mirror = mirror
    end

    local viewMats = u.look.mats[u.view]
    local matKey
    local mat
    if u.state == "sitting" then
        matKey = string.format("%d_sit", u.view)
        mat = u.look.sitMats[u.view]
    elseif u.moving then
        matKey = string.format("%d_w%d", u.view, u.frame)
        mat = viewMats.frames[u.frame]
    else
        matKey = string.format("%d_i", u.view)
        mat = viewMats.idle
    end
    if matKey ~= u.matKey then
        u.matKey = matKey
        u.model.material = mat
    end

    -- 站立 / 走路 / 坐姿的画布比例不同，切换时同步调整平面尺寸
    local aspect
    local height
    if u.state == "sitting" then
        aspect = u.look.aspectSit
        height = u.look.heightSit
    else
        aspect = u.moving and u.look.aspectWalk or u.look.aspectIdle
        height = u.look.height
    end
    local width = height * aspect
    u.node.scale = Vector3(u.mirror and -width or width, height, 1.0)

    -- 身体阻挡跟随移动
    Collision.UpsertBlock(u.blockKey,
        u.x - BODY_BLOCK_RADIUS, u.x + BODY_BLOCK_RADIUS,
        u.z - BODY_BLOCK_RADIUS, u.z + BODY_BLOCK_RADIUS)
end

--- 当前是否有顾客站在收银台前等着点单
---@return boolean
function Customer.HasOrderingCustomer()
    for _, u in ipairs(units_) do
        if u.state == "ordering" then
            return true
        end
    end
    return false
end

--- 离店路线：从当前位置走到门外
---@param x number
---@param z number
---@return { x: number, z: number }[]
local function LeavePath(x, z)
    return {
        { x = x, z = z },
        { x = 4.0, z = 3.2 },
        { x = 1.2, z = 6.4 },
        { x = 0.0, z = 9.8 },
        { x = 0.0, z = 13.5 },
    }
end

--- 队列往前补位：fromSlot 之后的顾客依次前移一格
---@param fromSlot integer
local function ShiftQueue(fromSlot)
    for slot = fromSlot + 1, #QUEUE do
        local u = units_[slot]
        ---@type { x: number, z: number }|nil
        local place = QUEUE[slot - 1]
        if u ~= nil and place ~= nil then
            units_[slot - 1] = u
            units_[slot] = nil
            u.slot = slot - 1
            u.path = {
                { x = u.x, z = u.z },
                { x = place.x, z = place.z },
            }
            u.pathIndex = 1
            u.state = "walking"
            u.moving = true
        end
    end
end

--- 顾客耐心耗尽，生气离店；后面的人往前补位
---@param u CustomerUnit
local function AbandonQueue(u)
    local slot = u.slot
    if units_[slot] == u then
        units_[slot] = nil
    end
    u.state = "leaving"
    u.moving = true
    u.path = LeavePath(u.x, u.z)
    u.pathIndex = 1
    leavingUnits_[#leavingUnits_ + 1] = u
    print(string.format("[清馨] %s 等太久，生气离店了", u.look.name))
    ShiftQueue(slot)
end

---@class CustomerWaitInfo
---@field name string
---@field avatar string
---@field patience number
---@field ordering boolean
---@field walking boolean
---@field slot integer

--- 队列长度（顶部同时显示几组耐心环）
---@return integer
function Customer.GetQueueSize()
    return #QUEUE
end

--- 队列里每位顾客的等待信息，按从队首到队尾排列（顶部头像与耐心环的数据源）
---@return CustomerWaitInfo[]
function Customer.GetWaitInfos()
    ---@type CustomerWaitInfo[]
    local infos = {}
    for slot = 1, #QUEUE do
        local u = units_[slot]
        if u ~= nil then
            infos[#infos + 1] = {
                name = u.look.name,
                avatar = u.look.avatar,
                patience = u.patience,
                ordering = u.state == "ordering",
                walking = not u.queued,
                slot = slot,
            }
        end
    end
    return infos
end

--- 收银完成：队首顾客端盘去座位，后面的顾客向前补位
---@param order string[]|nil 顾客点的菜名
---@param sauce? boolean 是否在饭上淋了卤汁
---@return boolean
function Customer.ServeFront(order, sauce)
    local front = units_[1]
    if front == nil or front.state ~= "ordering" then
        return false
    end
    units_[1] = nil
    front.order = order

    -- 就近找一张空椅子；没有空位就直接离店
    local seat = Furniture.ClaimSeat(front.x, front.z)
    if seat ~= nil then
        front.seat = seat
        front.seatYaw = seat.yaw
        front.state = "to_seat"
        front.moving = true
        front.path = {
            { x = front.x, z = front.z },
            {
                x = seat.x + math.sin(seat.yaw) * SIT_FORWARD,
                z = seat.z + math.cos(seat.yaw) * SIT_FORWARD,
            },
        }
        front.pathIndex = 1

        -- 端着的餐盘：3D 餐盘跟着顾客走
        if shared_ ~= nil and shared_.root ~= nil and shared_.gameMats ~= nil then
            local trayNode = shared_.root:CreateChild("CustomerCarryTray")
            trayNode:AddTag("NoStaticMerge")
            trayNode:AddTag("NoCollision")
            Tray.BuildServeTray(trayNode, shared_.gameMats)
            Dishes.BuildMealOnTray(trayNode, front.order)
            if sauce then
                Dishes.BuildSauceOnRice(trayNode)
            end
            trayNode.position = Vector3(front.x, TRAY_CARRY_HEIGHT, front.z)
            front.tray = trayNode
        end
        seatedUnits_[#seatedUnits_ + 1] = front
        print("[清馨] 顾客端着餐盘去座位")
    else
        front.state = "leaving"
        front.moving = true
        front.path = LeavePath(front.x, front.z)
        front.pathIndex = 1
        leavingUnits_[#leavingUnits_ + 1] = front
        print("[清馨] 没有空座位，顾客直接离店")
    end

    -- 后面的顾客依次前移一个队位
    ShiftQueue(1)
    return true
end

--- 离店顾客走到门外后清理节点与碰撞
---@param u CustomerUnit
local function RemoveLeavingUnit(u)
    if u.tray ~= nil then
        u.tray:Remove()
        u.tray = nil
    end
    u.node:Remove()
    if u.shadow ~= nil then
        u.shadow:Remove()
    end
    Collision.RemoveBlock(u.blockKey)
end

--- 每帧：按时间放顾客进店，依次走到收银台前排队
---@param cameraNode Node
---@param dt number
function Customer.Update(cameraNode, dt)
    if shared_ == nil then
        return
    end

    spawnClock_ = spawnClock_ + dt
    local due = SPAWN_DELAY + spawnedCount_ * SPAWN_INTERVAL
    while spawnClock_ >= due do
        ---@type integer|nil
        local freeSlot = nil
        for slot = 1, #QUEUE do
            if units_[slot] == nil then
                freeSlot = slot
                break
            end
        end
        if freeSlot == nil then
            break
        end
        SpawnUnit(freeSlot)
        spawnedCount_ = spawnedCount_ + 1
        due = SPAWN_DELAY + spawnedCount_ * SPAWN_INTERVAL
    end

    for _, u in ipairs(units_) do
        UpdateUnit(u, cameraNode, dt)
    end

    -- 耐心随时间消耗：站到队列位置后越等越没耐心，耗尽后生气离店
    for slot = #QUEUE, 1, -1 do
        local u = units_[slot]
        if u ~= nil and u.queued then
            u.patience = u.patience - dt / PATIENCE_SECONDS
            if u.patience <= 0.0 then
                u.patience = 0.0
                AbandonQueue(u)
            end
        end
    end

    -- 端盘去座位 / 正在用餐的顾客
    for i = #seatedUnits_, 1, -1 do
        local u = seatedUnits_[i]
        UpdateUnit(u, cameraNode, dt)
        if u.state == "sitting" then
            u.eatTimer = u.eatTimer - dt
            if u.eatTimer <= 0.0 then
                if u.seat ~= nil then
                    Furniture.ReleaseSeat(u.seat)
                    u.seat = nil
                end
                if u.tray ~= nil then
                    u.tray:Remove()
                    u.tray = nil
                end
                u.state = "leaving"
                u.moving = true
                u.path = LeavePath(u.x, u.z)
                u.pathIndex = 1
                table.remove(seatedUnits_, i)
                leavingUnits_[#leavingUnits_ + 1] = u
                print("[清馨] 顾客吃完离店")
            end
        end
    end

    -- 离店的顾客继续走向门外，到门口后移除
    for i = #leavingUnits_, 1, -1 do
        local u = leavingUnits_[i]
        UpdateUnit(u, cameraNode, dt)
        if u.done then
            RemoveLeavingUnit(u)
            table.remove(leavingUnits_, i)
        end
    end

    -- 离大门最近的一位负责触发自动门（含正在离店的顾客）
    local bestX = 0.0
    local bestZ = -100.0
    local bestDist = math.huge
    ---@param u CustomerUnit
    local function Consider(u)
        local dz = u.z - 8.0
        local d2 = u.x * u.x + dz * dz
        if d2 < bestDist then
            bestDist = d2
            bestX = u.x
            bestZ = u.z
        end
    end
    for _, u in ipairs(units_) do
        Consider(u)
    end
    for _, u in ipairs(leavingUnits_) do
        Consider(u)
    end
    Room.SetExtraDoorTrigger(bestX, bestZ)
end

return Customer
