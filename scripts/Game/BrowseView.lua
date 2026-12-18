-- 店铺全景浏览：用斜向视角查看整栋店铺，可自由平移 / 旋转 / 缩放
local UI = require("urhox-libs/UI")
local PixelUI = require("Game.PixelUI")

local P = PixelUI.COL
local BrowseView = {}

-- 默认从店铺正前方以中低斜角观察，兼顾立面、屋顶和广场
local DEFAULT_YAW = 180.0
local DEFAULT_PITCH = 36.0
local DEFAULT_DIST = 34.0
local DEFAULT_TX = 0.0
local DEFAULT_TZ = 1.0

local MIN_DIST = 12.0
local MAX_DIST = 54.0
local MIN_PITCH = 22.0
local MAX_PITCH = 86.0
local MIN_TX = -18.0
local MAX_TX = 18.0
local MIN_TZ = -12.0
local MAX_TZ = 20.0

local ROTATE_KEY_SPEED = 75.0   -- Q/E 每秒转多少度
local PAN_KEY_SPEED = 0.55     -- WASD 平移速度（相对观察距离的比例/秒）

---@class BrowseViewState
---@field active boolean
---@field yaw number
---@field pitch number
---@field dist number
---@field tx number
---@field tz number
---@field dragMode "pan"|"orbit"|nil
---@field lastX number
---@field lastY number
---@field touches table<integer, BrowseTouch>
---@field pinchDist number|nil
---@field pinchX number|nil
---@field pinchY number|nil
---@field savedPos Vector3|nil
---@field savedYaw number
---@field savedPitch number

---@type BrowseViewState
local state_ = { --[[@as BrowseViewState]]
    active = false,
    yaw = DEFAULT_YAW,
    pitch = DEFAULT_PITCH,
    dist = DEFAULT_DIST,
    tx = DEFAULT_TX,
    tz = DEFAULT_TZ,
    dragMode = nil,
    lastX = 0,
    lastY = 0,
    touches = {},
    pinchDist = nil,
    pinchX = nil,
    pinchY = nil,
    savedPos = nil,
    savedYaw = 0.0,
    savedPitch = 0.0,
}

---@type Node|nil
local cameraNode_
---@type Widget|nil
local parentUI_
---@type Button|nil
local browseBtn_
---@type Button|nil
local exitBtn_
---@type Panel|nil
local hintBar_
---@type Panel|nil
local titleBar_
---@type (fun(active: boolean))|nil
local onModeChange_
---@type Node|nil
local eventNode_   -- 独立接收者：监听 ESC，避免和全局 KeyDown 订阅互相覆盖

--- 当前是否处于全景浏览模式
---@return boolean
function BrowseView.IsActive()
    return state_.active
end

--- 当前浏览视角状态（测试 / 外部读取用）
---@return number yaw
---@return number pitch
---@return number dist
---@return number tx
---@return number tz
function BrowseView.GetState()
    return state_.yaw, state_.pitch, state_.dist, state_.tx, state_.tz
end

---@param value number
---@param lo number
---@param hi number
---@return number
local function Clamp(value, lo, hi)
    if value < lo then
        return lo
    end
    if value > hi then
        return hi
    end
    return value
end

--- 按当前状态把相机摆到目标点上空
---@param cameraNode Node
local function ApplyCamera(cameraNode)
    local yawRad = math.rad(state_.yaw)
    local pitchRad = math.rad(state_.pitch)
    local cp = math.cos(pitchRad)
    local sp = math.sin(pitchRad)
    -- 视线方向（相机看向目标）的水平分量与竖直分量
    local fx = cp * math.sin(yawRad)
    local fy = -sp
    local fz = cp * math.cos(yawRad)
    cameraNode.position = Vector3(
        state_.tx - fx * state_.dist,
        -fy * state_.dist,
        state_.tz - fz * state_.dist)
    cameraNode.rotation = Quaternion(state_.pitch, state_.yaw, 0)
end

--- 重置为浏览模式的默认斜视角
local function ResetView()
    state_.yaw = DEFAULT_YAW
    state_.pitch = DEFAULT_PITCH
    state_.dist = DEFAULT_DIST
    state_.tx = DEFAULT_TX
    state_.tz = DEFAULT_TZ
    state_.dragMode = nil
    state_.lastX = 0
    state_.lastY = 0
    state_.touches = {}
    state_.pinchDist = nil
    state_.pinchX = nil
    state_.pinchY = nil
end

--- 刷新 UI 显隐
local function RefreshUI()
    if browseBtn_ ~= nil then
        browseBtn_:SetVisible(not state_.active)
    end
    if exitBtn_ ~= nil then
        exitBtn_:SetVisible(state_.active)
    end
    if hintBar_ ~= nil then
        hintBar_:SetVisible(state_.active)
    end
    if titleBar_ ~= nil then
        titleBar_:SetVisible(state_.active)
    end
end

--- 进入 / 退出全景浏览模式
---@param active boolean
function BrowseView.SetActive(active)
    active = active == true
    if active == state_.active then
        return
    end
    if active then
        ResetView()
    else
        state_.dragMode = nil
        state_.touches = {}
        state_.pinchDist = nil
        state_.pinchX = nil
        state_.pinchY = nil
    end
    state_.active = active
    RefreshUI()
    if onModeChange_ ~= nil then
        onModeChange_(active)
    end
end

--- 进入全景浏览：保存原镜头位置/朝向，并开始使用轨道相机
---@param cameraNode Node
---@param yaw number 进入前的水平角
---@param pitch number 进入前的俯仰角
function BrowseView.AttachCamera(cameraNode, yaw, pitch)
    if cameraNode == nil then
        return
    end
    cameraNode_ = cameraNode
    state_.savedPos = cameraNode.position
    state_.savedYaw = yaw or 0.0
    state_.savedPitch = pitch or 0.0
    ApplyCamera(cameraNode)
end

--- 退出浏览：恢复进入前的镜头
---@param cameraNode Node|nil
---@return Vector3|nil savedPos
---@return number savedYaw
---@return number savedPitch
function BrowseView.DetachCamera(cameraNode)
    local pos = state_.savedPos
    local savedYaw = state_.savedYaw
    local savedPitch = state_.savedPitch
    if cameraNode ~= nil then
        if pos ~= nil then
            cameraNode.position = pos
        end
        cameraNode.rotation = Quaternion(savedPitch, savedYaw, 0)
    end
    state_.savedPos = nil
    return pos, savedYaw, savedPitch
end

-- ===== 相机控制 =====
--- 沿屏幕方向平移观察目标：sx 向右为正，sy 向前（画面上方）为正，单位米
---@param sx number
---@param sy number
local function PanScreen(sx, sy)
    local yawRad = math.rad(state_.yaw)
    local rx, rz = math.cos(yawRad), -math.sin(yawRad)   -- 屏幕右方向
    local fx, fz = math.sin(yawRad), math.cos(yawRad)    -- 屏幕前方向（水平投影）
    state_.tx = Clamp(state_.tx + rx * sx + fx * sy, MIN_TX, MAX_TX)
    state_.tz = Clamp(state_.tz + rz * sx + fz * sy, MIN_TZ, MAX_TZ)
end

--- 拖拽/单指平移：内容跟手移动
---@param dx number 指针向右位移（像素）
---@param dy number 指针向下位移（像素）
local function DragPan(dx, dy)
    local viewH = math.max(1, graphics.height)
    local worldPerPx = 2.0 * state_.dist * math.tan(math.rad(35.0)) / viewH
    -- 指针右移 → 观察目标左移（画面内容跟着右移）；指针下移 → 目标前移（内容跟着下移）
    PanScreen(-dx * worldPerPx, dy * worldPerPx)
end

---@param dt number
local function HandleKeys(dt)
    local panStep = state_.dist * PAN_KEY_SPEED * dt
    -- WASD / 方向键平移（W 向前、S 向后、A 向左、D 向右）
    if input:GetKeyDown(KEY_W) or input:GetKeyDown(KEY_UP) then
        PanScreen(0, panStep)
    end
    if input:GetKeyDown(KEY_S) or input:GetKeyDown(KEY_DOWN) then
        PanScreen(0, -panStep)
    end
    if input:GetKeyDown(KEY_A) or input:GetKeyDown(KEY_LEFT) then
        PanScreen(-panStep, 0)
    end
    if input:GetKeyDown(KEY_D) or input:GetKeyDown(KEY_RIGHT) then
        PanScreen(panStep, 0)
    end
    -- Q/E 旋转
    if input:GetKeyDown(KEY_Q) then
        state_.yaw = state_.yaw - ROTATE_KEY_SPEED * dt
    end
    if input:GetKeyDown(KEY_E) then
        state_.yaw = state_.yaw + ROTATE_KEY_SPEED * dt
    end
    -- Z/X 缩放
    if input:GetKeyDown(KEY_Z) then
        state_.dist = Clamp(state_.dist * (1.0 - 1.2 * dt), MIN_DIST, MAX_DIST)
    end
    if input:GetKeyDown(KEY_X) then
        state_.dist = Clamp(state_.dist * (1.0 + 1.2 * dt), MIN_DIST, MAX_DIST)
    end
    -- 滚轮缩放
    local wheel = input.mouseMoveWheel
    if wheel ~= nil and wheel ~= 0 then
        local factor = wheel > 0 and 0.9 or 1.1
        state_.dist = Clamp(state_.dist * factor, MIN_DIST, MAX_DIST)
    end
end

--- 每帧更新浏览相机（仅浏览模式下调用）
---@param dt number
function BrowseView.Update(dt)
    if not state_.active then
        return
    end
    HandleKeys(dt)
    -- ESC 可能在 HandleKeys 里退出浏览，退出后不再覆盖已恢复的镜头
    if not BrowseView.IsActive() then
        return
    end
    if cameraNode_ ~= nil then
        ApplyCamera(cameraNode_)
    end
end

--- 旋转浏览相机
---@param dx number 指针向右位移（像素）
---@param dy number 指针向下位移（像素）
local function DragOrbit(dx, dy)
    state_.yaw = state_.yaw + dx * 0.25
    state_.pitch = Clamp(state_.pitch + dy * 0.18, MIN_PITCH, MAX_PITCH)
end

--- 鼠标左键拖动平移目标，右键拖动绕目标旋转
---@param button integer MOUSEB_LEFT / MOUSEB_RIGHT
---@param x number 物理像素
---@param y number 物理像素
function BrowseView.OnPointerDown(button, x, y)
    if not state_.active then
        return
    end
    state_.dragMode = (button == MOUSEB_RIGHT) and "orbit" or "pan"
    state_.lastX = x
    state_.lastY = y
end

--- 鼠标移动
---@param x number 物理像素
---@param y number 物理像素
function BrowseView.OnPointerMove(x, y)
    if not state_.active or state_.dragMode == nil then
        return
    end
    local dx = x - state_.lastX
    local dy = y - state_.lastY
    state_.lastX = x
    state_.lastY = y
    if state_.dragMode == "orbit" then
        DragOrbit(dx, dy)
    else
        DragPan(dx, dy)
    end
end

--- 鼠标抬起
function BrowseView.OnPointerUp()
    state_.dragMode = nil
end

-- ===== 触摸 =====
---@class BrowseTouch
---@field x number
---@field y number

--- 取双指距离和中心点（少于两指时返回 nil）
---@param touches table<integer, BrowseTouch>
---@return number|nil distance
---@return number|nil centerX
---@return number|nil centerY
local function TouchGestureState(touches)
    ---@type BrowseTouch|nil
    local first = nil
    for _, raw in pairs(touches) do
        local touch = raw --[[@as BrowseTouch]]
        if first == nil then
            first = touch
        else
            local dx = touch.x - first.x
            local dy = touch.y - first.y
            return math.sqrt(dx * dx + dy * dy),
                (touch.x + first.x) * 0.5, (touch.y + first.y) * 0.5
        end
    end
    return nil, nil, nil
end

---@param id integer
---@param x number
---@param y number
function BrowseView.OnTouchBegin(id, x, y)
    if not state_.active then
        return
    end
    state_.touches[id] = { x = x, y = y }
    state_.pinchDist, state_.pinchX, state_.pinchY = TouchGestureState(state_.touches)
end

---@param id integer
---@param x number
---@param y number
function BrowseView.OnTouchMove(id, x, y)
    if not state_.active then
        return
    end
    local t = state_.touches[id]
    if t == nil then
        return
    end
    local dx = x - t.x
    local dy = y - t.y
    t.x = x
    t.y = y
    local d, cx, cy = TouchGestureState(state_.touches)
    if d ~= nil then
        if state_.pinchDist ~= nil and state_.pinchDist > 1.0 and d > 1.0 then
            state_.dist = Clamp(state_.dist * (state_.pinchDist / d), MIN_DIST, MAX_DIST)
        end
        if state_.pinchX ~= nil and state_.pinchY ~= nil and cx ~= nil and cy ~= nil then
            -- 双指中心平移浏览目标
            DragPan(cx - state_.pinchX, cy - state_.pinchY)
        end
        state_.pinchDist = d
        state_.pinchX = cx
        state_.pinchY = cy
        return
    end
    state_.pinchDist = nil
    state_.pinchX = nil
    state_.pinchY = nil
    -- 单指拖动环绕店铺旋转
    DragOrbit(dx, dy)
end

---@param id integer
function BrowseView.OnTouchEnd(id)
    state_.touches[id] = nil
    state_.pinchDist, state_.pinchX, state_.pinchY = TouchGestureState(state_.touches)
end

-- ===== UI =====
--- 构建浏览入口、退出按钮与操作提示
---@param parentUI Widget
---@param onModeChange fun(active: boolean)
function BrowseView.Build(parentUI, onModeChange)
    if parentUI_ ~= nil then
        return
    end
    parentUI_ = parentUI
    onModeChange_ = onModeChange

    local compact = PixelUI.Compact == true
    local sa = UI.GetSafeAreaInsets() or { left = 0, top = 0, right = 0, bottom = 0 }
    local saRight = sa.right or 0
    local saTop = sa.top or 0
    local saBottom = sa.bottom or 0
    local saLeft = sa.left or 0

    -- 右上角快捷入口：账本、种树下方「浏览」按钮
    browseBtn_ = PixelUI.Button {
        id = "browseViewBtn",
        text = "浏览",
        fontSize = compact and 12 or 14,
        width = compact and 58 or 76,
        height = compact and 30 or 36,
        primary = false,
        position = "absolute",
        right = (compact and 12 or 16) + saRight,
        top = (compact and 84 or 104) + saTop,
        -- 位于首页按钮之上、账本浮层之下
        zIndex = 210,
        onClick = function()
            BrowseView.SetActive(true)
        end,
    }
    parentUI:AddChild(browseBtn_)

    -- 浏览模式：右上角退出按钮
    exitBtn_ = PixelUI.Button {
        id = "browseExitBtn",
        text = "退出浏览",
        fontSize = compact and 12 or 14,
        width = compact and 78 or 96,
        height = compact and 30 or 36,
        primary = true,
        position = "absolute",
        right = (compact and 12 or 16) + saRight,
        top = (compact and 12 or 16) + saTop,
        zIndex = 240,
        onClick = function()
            BrowseView.SetActive(false)
        end,
    }
    exitBtn_:SetVisible(false)
    parentUI:AddChild(exitBtn_)

    -- 浏览模式：左上角标题条
    titleBar_ = PixelUI.Panel(P.panel, {
        id = "browseTitleBar",
        position = "absolute",
        left = (compact and 12 or 16) + saLeft,
        top = (compact and 12 or 16) + saTop,
        paddingHorizontal = compact and 8 or 12,
        paddingVertical = compact and 5 or 7,
        alignItems = "center",
        justifyContent = "center",
        pointerEvents = "none",
        zIndex = 240,
        children = {
            PixelUI.Label("店铺全景浏览", compact and 12 or 14, P.amber, {
                whiteSpace = "nowrap",
                pointerEvents = "none",
            }),
        },
    })
    titleBar_:SetVisible(false)
    parentUI:AddChild(titleBar_)

    -- 浏览模式：底部操作提示条
    local hintText = compact
        and "单指旋转 · 双指平移/缩放 · 右上角退出"
        or "左键拖动平移 · 右键拖动旋转 · 滚轮缩放 · WASD 平移 · Q/E 旋转 · ESC 退出"
    hintBar_ = UI.Panel {
        id = "browseHintBar",
        position = "absolute",
        left = 0,
        right = 0,
        bottom = (compact and 10 or 16) + saBottom,
        alignItems = "center",
        pointerEvents = "none",
        zIndex = 240,
        children = {
            PixelUI.Panel(P.panel, {
                paddingHorizontal = compact and 10 or 14,
                paddingVertical = compact and 5 or 7,
                alignItems = "center",
                justifyContent = "center",
                pointerEvents = "none",
                children = {
                    PixelUI.Label(hintText, compact and 10 or 12, P.text, {
                        whiteSpace = "nowrap",
                        maxLines = 1,
                        pointerEvents = "none",
                    }),
                },
            }),
        },
    }
    hintBar_:SetVisible(false)
    parentUI:AddChild(hintBar_)

    RefreshUI()

    -- 独立接收者监听 ESC 退出浏览（全局 KeyDown 已被 HomePage 占用）
    eventNode_ = Node()
    local receiver = eventNode_:CreateScriptObject("LuaScriptObject")
    receiver:SubscribeToEvent("KeyDown", function(self, eventType, eventData)
        if state_.active and eventData["Key"]:GetInt() == KEY_ESCAPE then
            BrowseView.SetActive(false)
        end
    end)

    print("[清馨] 店铺全景浏览已就绪")
end

return BrowseView
