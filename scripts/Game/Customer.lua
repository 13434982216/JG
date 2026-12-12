-- 三视图 2D 顾客：billboard 始终面向玩家，按玩家相对顾客的方位切换正视 / 侧视 / 后视
-- 从门外穿过自动门走到前台点餐，行走时播放对应朝向的走路序列帧
local Collision = require("Game.Collision")
local Room = require("Game.Room")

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

-- 立绘人物高约 1.8m；静止图 1024x2048，走路帧 480x768（比例 0.625）
local HEIGHT = 1.85
local ASPECT_IDLE = 1024.0 / 2048.0
local ASPECT_WALK = 480.0 / 768.0
-- 图底部约 1% 留白，抬一点让鞋底踩在地上
local FLOOR_LIFT = 0.02
-- 脚下柔和阴影，避免 2D 立绘像浮在半空
local SHADOW_SIZE = 1.02
local SHADOW_Y = 0.012
local BODY_BLOCK_RADIUS = 0.28

-- 从门外广场穿门进店，绕开自助点餐机，停到前台点餐窗口前
---@type { x: number, z: number }[]
local PATH = {
    { x = 0.0, z = 12.8 },
    { x = 0.0, z = 10.4 },
    { x = 0.0, z = 7.0 },
    { x = 1.6, z = 5.6 },
    { x = 3.7, z = 3.7 },
    { x = 4.62, z = 2.05 },
}
local WALK_SPEED = 1.25
local TURN_SPEED = 7.0

-- 到柜台后转身面向 +X（点餐台方向）
local ORDER_YAW = math.pi * 0.5
local START_YAW = math.pi

-- 正 / 后视的判定半角，其余区间显示侧视
local FRONT_HALF_ANGLE = 45.0
local BACK_HALF_ANGLE = 45.0

---@class CustomerViewMats
---@field idle Material
---@field frames Material[]

---@class CustomerRuntime
---@field node Node
---@field model StaticModel
---@field shadow Node|nil
---@field mats table<integer, CustomerViewMats>
---@field view integer
---@field mirror boolean
---@field moving boolean
---@field frame integer
---@field frameTimer number
---@field matKey string
---@field facing number
---@field x number
---@field z number
---@field pathIndex integer
---@field ordering boolean
---@field orderEvent boolean

---@type CustomerRuntime|nil
local runtime_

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

--- 脚下柔和的圆形投影（跟顾客一起移动，不参与静态合批）
---@param root Node
---@param x number
---@param z number
---@return Node|nil
local function BuildShadow(root, x, z)
    local texture = cache:GetResource("Texture2D", "image/customer_shadow.png")
    if texture == nil then
        return nil
    end

    local geo = PlaneGeometry(1, 1)
    -- 平面默认竖直，转到水平并让正面朝上
    geo:ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))

    local node = root:CreateChild("CustomerShadow")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")
    node.position = Vector3(x, SHADOW_Y, z)
    node.scale = Vector3(SHADOW_SIZE, 1.0, SHADOW_SIZE)

    local mat = Material:new()
    mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlitAlpha.xml"))
    mat:SetTexture(TU_DIFFUSE, texture)
    mat:SetShaderParameter("MatDiffColor", Variant(Color(0.0, 0.0, 0.0, 1.0)))
    mat.cullMode = CULL_NONE

    local comp = node:CreateComponent("StaticModel")
    comp.model = geo:ToModel()
    comp.material = mat
    comp.castShadows = false
    return node
end

--- 逐帧转向目标朝向，避免瞬移式扭头
---@param c CustomerRuntime
---@param desired number
---@param dt number
local function TurnToward(c, desired, dt)
    local delta = ShortestAngle(c.facing, desired)
    local maxStep = TURN_SPEED * dt
    if delta > maxStep then
        delta = maxStep
    elseif delta < -maxStep then
        delta = -maxStep
    end
    c.facing = (c.facing + delta + math.pi) % (2.0 * math.pi) - math.pi
end

---@param root Node
function Customer.Build(root)
    local geo = PlaneGeometry(1, 1)
    -- 旋转中心移到脚底：平面整体上移半格，节点绕脚底对准相机
    geo:Translate(0.0, 0.5, 0.0)
    -- 平面默认正面朝 -Z，先转 180° 让正面朝 +Z
    geo:ApplyQuaternion(Quaternion(180.0, Vector3.UP))
    local model = geo:ToModel()

    ---@type table<integer, CustomerViewMats>
    local mats = {}
    for view = 1, 3 do
        local idlePath = TEX_IDLE[view]
        local walkTex = TEX_WALK[view]
        if idlePath == nil or walkTex == nil then
            print("[清馨] 顾客贴图配置缺失")
            return
        end
        local idle = MakeMaterial(idlePath)
        local frames = {}
        for i = 1, FRAME_COUNT do
            local framePath = walkTex[i]
            if framePath == nil then
                print("[清馨] 顾客走路帧配置缺失")
                return
            end
            frames[i] = MakeMaterial(framePath)
        end
        if idle == nil then
            print(string.format("[清馨] 顾客静止贴图加载失败：%s", idlePath))
            return
        end
        for i = 1, FRAME_COUNT do
            if frames[i] == nil then
                print(string.format("[清馨] 顾客走路贴图加载失败：%s", walkTex[i]))
                return
            end
        end
        mats[view] = { idle = idle, frames = frames }
    end

    local first = PATH[1]
    local frontMats = mats[VIEW_FRONT]
    if first == nil or frontMats == nil then
        print("[清馨] 顾客初始化失败")
        return
    end
    local node = root:CreateChild("Customer")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")
    node.position = Vector3(first.x, -FLOOR_LIFT, first.z)
    node.scale = Vector3(HEIGHT * ASPECT_IDLE, HEIGHT, 1.0)
    node.rotation = Quaternion(math.deg(START_YAW), Vector3.UP)

    local modelComp = node:CreateComponent("StaticModel")
    modelComp.model = model
    modelComp.material = frontMats.idle
    modelComp.castShadows = false

    runtime_ = {
        node = node,
        model = modelComp,
        shadow = BuildShadow(root, first.x, first.z),
        mats = mats,
        view = VIEW_FRONT,
        mirror = false,
        moving = true,
        frame = 1,
        frameTimer = 0.0,
        matKey = "1_i",
        facing = START_YAW,
        x = first.x,
        z = first.z,
        pathIndex = 1,
        ordering = false,
        orderEvent = false,
    }

    Collision.UpsertBlock("customer",
        first.x - BODY_BLOCK_RADIUS, first.x + BODY_BLOCK_RADIUS,
        first.z - BODY_BLOCK_RADIUS, first.z + BODY_BLOCK_RADIUS)

    print("[清馨] 顾客已从门外走向前台")
end

--- 每帧：沿路点移动、播放走路帧，平面绕 Y 轴对准相机并切换三视图
---@param cameraNode Node
---@param dt number
function Customer.Update(cameraNode, dt)
    local c = runtime_
    if c == nil then
        return
    end

    -- 沿路点行走
    if not c.ordering then
        ---@type { x: number, z: number }|nil
        local target = PATH[c.pathIndex + 1]
        if target == nil then
            c.ordering = true
            c.moving = false
            c.orderEvent = true
        else
            local dx = target.x - c.x
            local dz = target.z - c.z
            local dist = math.sqrt(dx * dx + dz * dz)
            if dist <= 0.06 then
                c.x = target.x
                c.z = target.z
                c.pathIndex = c.pathIndex + 1
                if PATH[c.pathIndex + 1] == nil then
                    c.ordering = true
                    c.moving = false
                    c.orderEvent = true
                    print("[清馨] 顾客走到前台，开始点菜")
                end
            else
                local step = math.min(WALK_SPEED * dt, dist)
                c.x = c.x + dx / dist * step
                c.z = c.z + dz / dist * step
                c.moving = true
                TurnToward(c, math.atan2(dx, dz), dt)
            end
        end
    else
        c.moving = false
        TurnToward(c, ORDER_YAW, dt)
    end

    -- 走路帧推进；停下时回到静止立绘
    if c.moving then
        c.frameTimer = c.frameTimer + dt
        while c.frameTimer >= FRAME_TIME do
            c.frameTimer = c.frameTimer - FRAME_TIME
            c.frame = (c.frame % FRAME_COUNT) + 1
        end
    else
        c.frameTimer = 0.0
    end

    c.node.position = Vector3(c.x, -FLOOR_LIFT, c.z)
    if c.shadow ~= nil then
        c.shadow.position = Vector3(c.x, SHADOW_Y, c.z)
    end

    -- 只做水平朝向：立绘保持竖直，绕 Y 轴转向玩家
    local camPos = cameraNode.position
    local dx = camPos.x - c.x
    local dz = camPos.z - c.z
    if dx * dx + dz * dz >= 0.0004 then
        local yawToCam = math.atan2(dx, dz)
        c.node.rotation = Quaternion(math.deg(yawToCam), Vector3.UP)

        -- 相机方位相对顾客自身朝向的角度
        local relDeg = math.deg(ShortestAngle(c.facing, yawToCam))
        local absDeg = math.abs(relDeg)

        local view
        local mirror = false
        if absDeg <= FRONT_HALF_ANGLE then
            view = VIEW_FRONT
        elseif absDeg >= 180.0 - BACK_HALF_ANGLE then
            view = VIEW_BACK
        else
            view = VIEW_SIDE
            -- 顾客面向 +Z 时，玩家在其左侧（-X，rel<0）才需要水平镜像
            mirror = relDeg < 0.0
        end
        c.view = view
        c.mirror = mirror
    end

    local viewMats = c.mats[c.view]
    local matKey
    local mat
    if c.moving then
        matKey = string.format("%d_w%d", c.view, c.frame)
        mat = viewMats.frames[c.frame]
    else
        matKey = string.format("%d_i", c.view)
        mat = viewMats.idle
    end
    if matKey ~= c.matKey then
        c.matKey = matKey
        c.model.material = mat
    end

    -- 静止图与走路帧画布比例不同，切换时同步调整平面宽度
    local aspect = c.moving and ASPECT_WALK or ASPECT_IDLE
    local width = HEIGHT * aspect
    c.node.scale = Vector3(c.mirror and -width or width, HEIGHT, 1.0)

    -- 身体阻挡跟随移动，门口感应也为顾客开门
    Collision.UpsertBlock("customer",
        c.x - BODY_BLOCK_RADIUS, c.x + BODY_BLOCK_RADIUS,
        c.z - BODY_BLOCK_RADIUS, c.z + BODY_BLOCK_RADIUS)
    Room.SetExtraDoorTrigger(c.x, c.z)
end

--- 顾客刚走到前台时返回一次 true，供 UI 弹出点菜对白
---@return boolean
function Customer.ConsumeOrderEvent()
    local c = runtime_
    if c ~= nil and c.orderEvent then
        c.orderEvent = false
        return true
    end
    return false
end

return Customer
