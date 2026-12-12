-- 三视图 2D 顾客：billboard 始终面向玩家，按玩家相对顾客的方位切换正视 / 侧视 / 后视
local Collision = require("Game.Collision")

local Customer = {}

local TEX_FRONT = "image/customer_front_hd.png"
local TEX_SIDE = "image/customer_side_hd.png"
local TEX_BACK = "image/customer_back_hd.png"
local TEX_SHADOW = "image/customer_shadow.png"

-- 立绘 1024x2048，人物高约 1.8m
local HEIGHT = 1.85
local ASPECT = 1024.0 / 2048.0
-- 图底部约 1% 留白，抬一点让鞋底踩在地上
local FLOOR_LIFT = 0.02
-- 脚下柔和阴影，避免 2D 立绘像浮在半空
local SHADOW_SIZE = 1.02
local SHADOW_Y = 0.012

local POS_X, POS_Z = -1.5, 3.2
-- 顾客面向 +Z（大门方向）：玩家从门口进来先看到正脸
local FACING_YAW = 0.0
local BODY_BLOCK_RADIUS = 0.28

local VIEW_FRONT = 1
local VIEW_SIDE = 2
local VIEW_BACK = 3

-- 正 / 后视的判定半角，其余区间显示侧视
local FRONT_HALF_ANGLE = 45.0
local BACK_HALF_ANGLE = 45.0

---@class CustomerRuntime
---@field node Node
---@field model StaticModel
---@field matFront Material
---@field matSide Material
---@field matBack Material
---@field view integer
---@field mirror boolean
---@field facing number
---@field x number
---@field z number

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

--- 脚下柔和的圆形投影
---@param root Node
local function BuildShadow(root)
    local texture = cache:GetResource("Texture2D", TEX_SHADOW)
    if texture == nil then
        return
    end

    local geo = PlaneGeometry(1, 1)
    -- 平面默认竖直，转到水平并让正面朝上
    geo:ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))

    local node = root:CreateChild("CustomerShadow")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")
    node.position = Vector3(POS_X, SHADOW_Y, POS_Z)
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
end

---@param root Node
function Customer.Build(root)
    local geo = PlaneGeometry(1, 1)
    -- 旋转中心移到脚底：平面整体上移半格，节点绕脚底对准相机
    geo:Translate(0.0, 0.5, 0.0)
    -- 平面默认正面朝 -Z，先转 180° 让正面朝 +Z
    geo:ApplyQuaternion(Quaternion(180.0, Vector3.UP))
    local model = geo:ToModel()

    local matFront = MakeMaterial(TEX_FRONT)
    local matSide = MakeMaterial(TEX_SIDE)
    local matBack = MakeMaterial(TEX_BACK)
    if matFront == nil or matSide == nil or matBack == nil then
        print("[清馨] 顾客三视图贴图加载失败")
        return
    end

    local node = root:CreateChild("Customer")
    node:AddTag("NoStaticMerge")
    node:AddTag("NoCollision")
    node.position = Vector3(POS_X, -FLOOR_LIFT, POS_Z)
    node.scale = Vector3(HEIGHT * ASPECT, HEIGHT, 1.0)
    node.rotation = Quaternion(FACING_YAW + 180.0, Vector3.UP)

    local modelComp = node:CreateComponent("StaticModel")
    modelComp.model = model
    modelComp.material = matFront
    modelComp.castShadows = false

    BuildShadow(root)

    -- 薄片不参与自动碰撞，单独给一个圆形落脚阻挡，玩家不会穿过顾客身体
    Collision.AddBlock(
        POS_X - BODY_BLOCK_RADIUS, POS_X + BODY_BLOCK_RADIUS,
        POS_Z - BODY_BLOCK_RADIUS, POS_Z + BODY_BLOCK_RADIUS)

    runtime_ = {
        node = node,
        model = modelComp,
        matFront = matFront,
        matSide = matSide,
        matBack = matBack,
        view = VIEW_FRONT,
        mirror = false,
        facing = FACING_YAW,
        x = POS_X,
        z = POS_Z,
    }

    print("[清馨] 顾客三视图已就位")
end

--- 每帧：平面绕 Y 轴对准相机，并按方位切换三视图
---@param cameraNode Node
---@param dt number
function Customer.Update(cameraNode, dt)
    local c = runtime_
    if c == nil then
        return
    end

    local camPos = cameraNode.position
    local dx = camPos.x - c.x
    local dz = camPos.z - c.z
    if dx * dx + dz * dz < 0.0004 then
        return
    end
    local yawToCam = math.atan2(dx, dz)

    -- 屏幕对齐：平面与相机视平面平行，绕脚底旋转，镜头俯仰时立绘不会跟着倾斜
    c.node.rotation = cameraNode_.rotation * Quaternion(180.0, Vector3.UP)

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

    if view ~= c.view then
        c.view = view
        if view == VIEW_FRONT then
            c.model.material = c.matFront
        elseif view == VIEW_BACK then
            c.model.material = c.matBack
        else
            c.model.material = c.matSide
        end
    end

    -- 侧视左右：节点 X 轴取负实现水平镜像，不依赖材质 UV 变换
    if mirror ~= c.mirror then
        c.mirror = mirror
        local width = HEIGHT * ASPECT
        c.node.scale = Vector3(mirror and -width or width, HEIGHT, 1.0)
    end
end

return Customer
