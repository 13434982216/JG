-- Game/Player.lua
-- 不可见玩家控制器:虚拟摇杆/键盘移动 + 第一人称相机(眼睛高度,视角可拖动)。
-- 场景是 PropBuilder 静态网格(无物理碰撞体),碰撞规则:只有前台(吧台+台阶+
-- 烤炉)和围墙阻挡玩家,其余家具可穿过。移动方向跟随视线水平朝向。
-- 视角:手机右半屏拖动(VirtualControls TouchLookArea),桌面按住左键拖动。

require "urhox-libs.UI.VirtualControls" -- 设置全局 VirtualControls

local UI = require("urhox-libs/UI")
local AutoDoor = require("Game.AutoDoor")
local BarKitchen = require("Game.BarKitchen")
local AnimeUI = require("Game.AnimeUI")
local C = AnimeUI.C

local Player = {}

-- 与 HouseScene 的布局常量保持一致(不反向 require,避免循环依赖)。
local FLOOR_Y = 0.57
local REAR_Z = -9.80

-- 玩家体型:肩宽约 0.44 m,行走速度按现实步速;出生在吧凳前的客人区。
local RADIUS = 0.22
local WALK_SPEED = 2.6
local SPAWN_X = 0.0
local SPAWN_Z = -4.90

-- 相机:第一人称,位于玩家眼睛高度(1.62 m),朝向由拖动控制。
-- camYaw_ 0 = 朝店内(-z);camPitch_ 是视线仰角(弧度,正 = 抬头),可上下拖动。
local EYE_HEIGHT = 1.62
local PITCH_MIN = -1.2
local PITCH_MAX = 1.2
local MOUSE_SENSITIVITY = 0.12 -- 度/物理像素,桌面左键拖动(与触摸灵敏度一致)

local camYaw_ = 0.0
local camPitch_ = 0.0
-- 视角平滑:拖动先累积到目标角,相机每帧向目标插值,消除触摸拖动的抖动(防晕)。
local targetYaw_ = 0.0
local targetPitch_ = 0.0
local LOOK_SMOOTH = 18.0

--- 安全读环境变量:真机 WASM 沙箱里 os.getenv 不存在,不能直接调用。
local function HasEnv(name)
    if os == nil or os.getenv == nil then
        return false
    end
    local ok, value = pcall(os.getenv, name)
    return ok and value ~= nil
end

-- 碰撞块调试显示:置 true 在游戏里显示红色碰撞盒(家具禁入区)与青绿色圆柱
-- (玩家碰撞体);平时保持 false。
local debugBlocks_ = false

-- 可活动范围:店内 + 外摆区 + 环绕房屋的日式马路(外沿留玩家半径)
local BOUNDS = {
    minX = -14.4, maxX = 14.4,
    minZ = -17.4, maxZ = 16.0,
}

-- 室外地面高度:人行道顶面 / 沥青路面
local SIDEWALK_Y = 0.05
local ROAD_Y = -0.02
local SIDEWALK = { minX = -8.6, maxX = 8.6, minZ = -11.4, maxZ = 10.6 }

-- 门洞阻挡块(自动门未打开时生效),与 HouseScene 门洞坐标一致
local DOOR_BLOCK = { minX = -1.08, minZ = 3.36, maxX = 1.08, maxZ = 3.76 }

local playerX_ = SPAWN_X
local playerZ_ = SPAWN_Z
local feetY_ = FLOOR_Y
-- 做菜聚焦目标（nil = 自由视角）：设置后相机会自动转向该点并暂时锁定拖动视角
---@type Vector3|nil
local focusTarget_ = nil
-- 软聚焦：玩家拖动视角时自动取消（前台烧烤用）；硬聚焦（后厨）锁定拖动
local focusSoft_ = false
---@type (fun())[]
local focusClearedListeners_ = {}
---@type Node
local cameraNode_
---@type Node 玩家碰撞体可视化节点(仅调试模式)
local debugPlayerNode_
---@type Octree 场景八叉树(相机遮挡拉近用)
local octree_
---@type any
local joystick_
---@type any
local touchLookArea_
local controlEnabled_ = true
---@type { SampleTargetY: (fun(px: number, pz: number, curY: number): number|nil), ResolveCollisions: (fun(px: number, pz: number, feetY: number, radius: number): number, number) }|nil
local floorProvider_ = nil

--- 注入多楼层与楼梯塔高度/碰撞提供器（由 HouseScene 接入 BuildingManager）
---@param provider { SampleTargetY: (fun(px: number, pz: number, curY: number): number|nil), ResolveCollisions: (fun(px: number, pz: number, feetY: number, radius: number): number, number) }|nil
function Player.SetFloorProvider(provider)
    floorProvider_ = provider
end

--- 家具禁入区列表(真实轮廓,块外缘=家具外缘,无额外留白)
---@type {minX: number, minZ: number, maxX: number, maxZ: number}[]
local blocks_ = {}

local function AddBlock(minX, minZ, maxX, maxZ)
    blocks_[#blocks_ + 1] = { minX = minX, minZ = minZ, maxX = maxX, maxZ = maxZ }
end

--- 把玩家圆从 AABB 推出;圆心在盒内时沿穿透最小的轴推出。
---@param px number
---@param pz number
---@param b {minX: number, minZ: number, maxX: number, maxZ: number}
---@return number, number
local function ResolveBlock(px, pz, b)
    local cx = math.min(math.max(px, b.minX), b.maxX)
    local cz = math.min(math.max(pz, b.minZ), b.maxZ)
    local dx = px - cx
    local dz = pz - cz
    local d2 = dx * dx + dz * dz
    if d2 > RADIUS * RADIUS then
        return px, pz
    end
    if d2 > 1e-8 then
        local d = math.sqrt(d2)
        local push = RADIUS - d
        return px + dx / d * push, pz + dz / d * push
    end
    local left = px - b.minX + RADIUS
    local right = b.maxX - px + RADIUS
    local near = pz - b.minZ + RADIUS
    local far = b.maxZ - pz + RADIUS
    local m = math.min(left, right, near, far)
    if m == left then
        return b.minX - RADIUS, pz
    elseif m == right then
        return b.maxX + RADIUS, pz
    elseif m == near then
        return px, b.minZ - RADIUS
    end
    return px, b.maxZ + RADIUS
end

--- 当前位置的落脚地面高度:优先查询多层楼板与双跑楼梯曲面，再回落 1F 室内/台阶/人行道/马路。
---@param px number
---@param pz number
---@return number targetY
---@return boolean onStairOrUpper
local function TargetFloorY(px, pz)
    if floorProvider_ ~= nil then
        local multiY = floorProvider_.SampleTargetY(px, pz, feetY_)
        if multiY ~= nil then
            return multiY, true
        end
    end
    -- 室内与门内门槛(自动门打开后可从门洞走出)
    if px > -6.10 and px < 6.10 and pz > -9.80 and pz <= 3.99 then
        return FLOOR_Y, false
    end
    -- 左侧墙厨房附楼（含门洞）：地坪与店内一致
    if px > 6.10 and px < BarKitchen.X1 and pz > BarKitchen.Z0 and pz < BarKitchen.Z1 then
        return FLOOR_Y, false
    end
    -- 门前整宽贯通三级台阶（与 HouseScene 几何严格一致）
    local ax = math.abs(px)
    if ax <= 6.14 and pz > 3.99 then
        if pz <= 4.64 then
            return 0.46, false
        elseif pz <= 5.44 then
            return 0.30, false
        elseif pz <= 6.24 then
            return 0.14, false
        end
    end
    -- 人行道环(房屋四周)
    if px >= SIDEWALK.minX and px <= SIDEWALK.maxX
        and pz >= SIDEWALK.minZ and pz <= SIDEWALK.maxZ then
        return SIDEWALK_Y, false
    end
    return ROAD_Y, false
end

local function NotifyFocusCleared()
    for _, fn in ipairs(focusClearedListeners_) do
        fn()
    end
end

--- 视角回调:TouchLookArea/鼠标拖动统一入口,delta 单位是度。
--- 第一人称语义:拖上(deltaPitch<0)= 视线上抬,拖右(deltaYaw>0)= 视线向右转。
--- 只累积目标角,实际朝向由 Update 平滑逼近。
local function OnLook(deltaYaw, deltaPitch)
    if focusTarget_ ~= nil then
        if not focusSoft_ then
            return -- 硬聚焦（后厨做菜）锁定视角，点击「离开」或离开操作台后恢复
        end
        -- 软聚焦（前台操作）：玩家主动拖动视角即取消聚焦，以当前朝向为起点继续拖
        focusTarget_ = nil
        focusSoft_ = false
        targetYaw_ = camYaw_
        targetPitch_ = camPitch_
        NotifyFocusCleared()
    end
    targetYaw_ = targetYaw_ + math.rad(deltaYaw)
    targetPitch_ = math.min(math.max(targetPitch_ - math.rad(deltaPitch), PITCH_MIN), PITCH_MAX)
end

--- 聚焦：传入操作台上的观察目标点，相机自动转向；传 nil 恢复自由视角。
---@param target Vector3|nil
---@param soft? boolean true = 玩家拖动视角时自动取消（前台烧烤）；默认硬聚焦
function Player.SetFocus(target, soft)
    if target == nil and focusTarget_ ~= nil then
        -- 退出聚焦：以当前朝向作为自由视角起点，避免跳变
        targetYaw_ = camYaw_
        targetPitch_ = camPitch_
    end
    focusTarget_ = target
    focusSoft_ = (target ~= nil) and (soft == true)
end

--- 主动解除当前视角锁定/聚焦，恢复自由拖动视角，并通知各玩法模块同步释放聚焦占用
function Player.ClearFocus()
    if focusTarget_ == nil then
        return
    end
    focusTarget_ = nil
    focusSoft_ = false
    targetYaw_ = camYaw_
    targetPitch_ = camPitch_
    NotifyFocusCleared()
end

--- 注册视角锁定被玩家主动解除（点「离开」/按 ESC / 拖动取消）时的回调
---@param fn fun()
function Player.OnFocusCleared(fn)
    focusClearedListeners_[#focusClearedListeners_ + 1] = fn
end

--- 当前是否处于聚焦状态（含软聚焦与硬锁定）
---@return boolean
function Player.HasFocus()
    return focusTarget_ ~= nil
end

--- 当前是否处于硬锁定视角状态（拖动被禁）
---@return boolean
function Player.IsFocusLocked()
    return focusTarget_ ~= nil and not focusSoft_
end

--- 动漫画风虚拟摇杆 / WASD 键帽（覆盖默认渲染）
---@param joy VirtualJoystick
local function StyleJoystick(joy)
    joy.render = function(self, ctx)
        if not self._shouldShow then
            return
        end
        local alpha = math.floor(self.currentOpacity * 255)
        local scale = self.currentScale
        local isMobile = VirtualControls.IsMobile()
        local showGraphics = isMobile or not self.keyBindingMap
        local baseX, baseY
        if self.isActive then
            baseX, baseY = self.pressStartX, self.pressStartY
        else
            baseX, baseY = self:getCenter()
        end
        local baseR = self.baseRadius * scale
        local knobR = self.knobRadius * scale
        if showGraphics then
            -- 漫画硬投影 + 深靛粗描边 + 奶白底盘
            nvgBeginPath(ctx)
            nvgCircle(ctx, baseX + 4, baseY + 5, baseR + 5)
            nvgFillColor(ctx, AnimeUI.rgba(C.ink, math.floor(alpha * 0.35)))
            nvgFill(ctx)
            nvgBeginPath(ctx)
            nvgCircle(ctx, baseX, baseY, baseR + 5)
            nvgFillColor(ctx, AnimeUI.rgba(C.ink, math.floor(alpha * 0.85)))
            nvgFill(ctx)
            nvgBeginPath(ctx)
            nvgCircle(ctx, baseX, baseY, baseR)
            nvgFillColor(ctx, nvgRGBA(255, 251, 240, math.floor(alpha * 0.55)))
            nvgFill(ctx)
            nvgBeginPath(ctx)
            nvgCircle(ctx, baseX, baseY, baseR * 0.5)
            nvgStrokeColor(ctx, AnimeUI.rgba(C.ink, math.floor(alpha * 0.35)))
            nvgStrokeWidth(ctx, 2)
            nvgStroke(ctx)
        end
        if self.keyLabels and self.showKeyHints and not isMobile then
            -- 键帽位置与内置布局一致：左下角 W / A S D
            local sw, sh = VirtualControls.GetScreenSize()
            local dw, dh = VirtualControls.GetDesignSize()
            local sf = VirtualControls.GetScaleFactor()
            local offX = (sw - dw * sf) / 2
            local offY = (sh - dh * sf) / 2
            local screenLeft = -offX / sf
            local screenBottom = (sh - offY) / sf
            local keySize = self.baseRadius * 0.26
            local rowGap = keySize * 1.15
            local colGap = keySize * 1.1
            local fontSize = keySize * 0.58
            local keyAlpha = math.floor(self.opacity * 255)
            local keysCenterX = screenLeft + 150
            local row2Y = screenBottom - 100
            local row1Y = row2Y - rowGap
            local keys = {
                { key = "up", x = keysCenterX, y = row1Y, label = self.keyLabels.up or "W" },
                { key = "left", x = keysCenterX - colGap, y = row2Y, label = self.keyLabels.left or "A" },
                { key = "down", x = keysCenterX, y = row2Y, label = self.keyLabels.down or "S" },
                { key = "right", x = keysCenterX + colGap, y = row2Y, label = self.keyLabels.right or "D" },
            }
            for _, k in ipairs(keys) do
                local pressed = self.keyStates[k.key]
                local hs = keySize * 0.5
                -- 硬投影
                nvgBeginPath(ctx)
                nvgRoundedRect(ctx, k.x - hs + 2.5, k.y - hs + 3, keySize, keySize, keySize * 0.24)
                nvgFillColor(ctx, AnimeUI.rgba(C.ink, math.floor(keyAlpha * 0.45)))
                nvgFill(ctx)
                -- 键帽
                nvgBeginPath(ctx)
                nvgRoundedRect(ctx, k.x - hs, k.y - hs, keySize, keySize, keySize * 0.24)
                nvgFillColor(ctx, pressed and AnimeUI.rgba(C.sunny, math.floor(keyAlpha * 0.95))
                    or nvgRGBA(255, 251, 240, math.floor(keyAlpha * 0.78)))
                nvgFill(ctx)
                nvgStrokeColor(ctx, AnimeUI.rgba(C.ink, math.floor(keyAlpha * 0.95)))
                nvgStrokeWidth(ctx, 2.2)
                nvgStroke(ctx)
                nvgFontFace(ctx, "vcfont")
                nvgFontSize(ctx, fontSize)
                nvgTextAlign(ctx, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
                nvgFillColor(ctx, AnimeUI.rgba(C.ink, keyAlpha))
                nvgText(ctx, k.x, k.y, k.label)
            end
        end
        if showGraphics then
            local active = self.isActive or self.isKeyboardActive or self.isAccelActive
            local knobX = active and self.knobX or baseX
            local knobY = active and self.knobY or baseY
            nvgBeginPath(ctx)
            nvgCircle(ctx, knobX + 3, knobY + 4, knobR)
            nvgFillColor(ctx, AnimeUI.rgba(C.ink, math.floor(alpha * 0.35)))
            nvgFill(ctx)
            nvgBeginPath(ctx)
            nvgCircle(ctx, knobX, knobY, knobR + 3)
            nvgFillColor(ctx, AnimeUI.rgba(C.ink, alpha))
            nvgFill(ctx)
            local kg = nvgLinearGradient(ctx, knobX, knobY - knobR, knobX, knobY + knobR,
                AnimeUI.rgba(C.sunny, alpha), AnimeUI.rgba(C.sunnyDeep, alpha))
            nvgBeginPath(ctx)
            nvgCircle(ctx, knobX, knobY, knobR)
            nvgFillPaint(ctx, kg)
            nvgFill(ctx)
            nvgBeginPath(ctx)
            nvgCircle(ctx, knobX - knobR * 0.3, knobY - knobR * 0.35, knobR * 0.24)
            nvgFillColor(ctx, nvgRGBA(255, 255, 255, math.floor(alpha * 0.7)))
            nvgFill(ctx)
        end
    end
end

---@param camNode Node 场景相机节点(由 HouseScene 创建)
function Player.Start(camNode)
    cameraNode_ = camNode
    playerX_ = SPAWN_X
    playerZ_ = SPAWN_Z
    focusTarget_ = nil
    focusSoft_ = false
    ---@type Octree
    octree_ = cameraNode_.scene:GetComponent("Octree")

    -- 碰撞规则:前台(吧台+内侧台阶+烤炉)、围墙、墙上酒柜阻挡玩家,
    -- 其余家具(吧凳/圆桌/工作台等)可穿过。
    -- 前台:吧台 + 内侧台阶 + 烤炉,整块;块边=台阶后缘与吧台台面外飘前缘。
    AddBlock(-4.44, REAR_Z + 1.95, 4.44, REAR_Z + 2.88 + 0.47)
    -- 墙上酒柜:三层满排酒瓶,瓶身最前缘约 z=-9.18,块挡在瓶前,玩家贴着看但不穿层板。
    AddBlock(-4.95, REAR_Z - 0.05, 4.95, REAR_Z + 0.75)
    -- 建筑外墙(前门洞 x∈[-1.08,1.08] 留给自动门，西墙门洞 z∈[-5.58,-4.38] 留给楼梯塔):
    AddBlock(-6.60, 2.99, -1.08, 3.74)
    AddBlock(1.08, 2.99, 6.60, 3.74)
    AddBlock(-6.60, -10.26, -6.08, -5.58)
    AddBlock(-6.60, -4.38, -6.08, 3.74)
    -- 左侧外墙在厨房门洞（z∈[DOOR_Z0, DOOR_Z1]）处断开，玩家可经此进出厨房
    AddBlock(6.08, -10.26, 6.60, BarKitchen.DOOR_Z0)
    AddBlock(6.08, BarKitchen.DOOR_Z1, 6.60, 3.74)
    AddBlock(-6.60, -10.26, 6.60, -9.78)
    -- 厨房附楼（左侧外墙外）：三面外墙 + 靠墙操作台/东墙 L 型洗碗区/岛台/冰箱/货架/垃圾桶
    AddBlock(11.92, -10.24, 12.20, -4.10)
    AddBlock(6.58, -10.24, 12.20, -9.96)
    AddBlock(6.58, -4.38, 12.20, -4.10)
    AddBlock(6.98, -9.98, 11.88, -9.29)
    AddBlock(11.24, -9.29, 11.92, -7.84) -- 东墙 L 型不锈钢沥水台
    AddBlock(11.36, -7.72, 11.92, -7.32) -- 厨余残渣滤水桶
    AddBlock(11.28, -7.12, 11.92, -6.02) -- 商用消毒碗柜
    AddBlock(7.96, -7.24, 10.24, -6.36)
    AddBlock(11.16, -5.59, 11.92, -4.41)
    AddBlock(6.62, -7.34, 7.06, -4.66)
    AddBlock(7.20, -4.80, 7.56, -4.44)
    -- 店外:外摆区花箱围栏与取暖炉（取暖炉位于东侧外摆区角位 (5.20, 7.20)，正门走道畅通）
    AddBlock(-6.20, 8.02, -1.70, 8.68)
    AddBlock(1.70, 8.02, 6.20, 8.68)
    AddBlock(-6.58, 5.28, -5.92, 8.20)
    AddBlock(5.92, 5.28, 6.58, 8.20)
    AddBlock(4.86, 6.86, 5.54, 7.54)
    feetY_ = FLOOR_Y
    -- 临时验证:站走道朝南低头看烤炉炭床(验证后删除)
    if HasEnv("VALIDATE_GRILL") then
        playerX_ = 0.3
        playerZ_ = REAR_Z + 1.60
        targetYaw_ = math.pi
        camYaw_ = targetYaw_
        targetPitch_ = -1.05
        camPitch_ = targetPitch_
    end

    -- 调试:碰撞块调试模式画红色半透明盒(家具禁入区)+ 青绿色圆柱(玩家碰撞体)。
    if debugBlocks_ then
        local mat = Material:new()
        mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTextureAlpha.xml"))
        mat:SetShaderParameter("MatDiffColor", Variant(Color(1.0, 0.05, 0.05, 0.45)))
        mat:SetShaderParameter("Roughness", Variant(0.5))
        for i, b in ipairs(blocks_) do
            local node = cameraNode_.scene:CreateChild("DebugBlock" .. i)
            node.position = Vector3((b.minX + b.maxX) * 0.5,
                FLOOR_Y + 0.9, (b.minZ + b.maxZ) * 0.5)
            local sm = node:CreateComponent("StaticModel")
            sm.model = BoxGeometry(b.maxX - b.minX, 1.8, b.maxZ - b.minZ):ToModel()
            sm.material = mat
        end
        -- 玩家碰撞体:圆柱半径 = 实际碰撞半径 RADIUS,随玩家每帧移动。
        local playerMat = Material:new()
        playerMat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTextureAlpha.xml"))
        playerMat:SetShaderParameter("MatDiffColor", Variant(Color(0.1, 0.85, 0.35, 0.5)))
        playerMat:SetShaderParameter("Roughness", Variant(0.5))
        debugPlayerNode_ = cameraNode_.scene:CreateChild("DebugPlayerBody")
        debugPlayerNode_.position = Vector3(playerX_, FLOOR_Y + 0.875, playerZ_)
        local psm = debugPlayerNode_:CreateComponent("StaticModel")
        psm.model = CylinderGeometry(RADIUS, RADIUS, 1.75, 16):ToModel()
        psm.material = playerMat
    end

    -- 虚拟摇杆:TapTap 手机预览是 WASM(Web)平台,不在库的 Android/iOS/HarmonyOS
    -- 移动端名单里,带键绑定的摇杆会被当桌面控件隐藏;alwaysShow 强制全平台显示。
    -- 尺寸按拇指操作加大(默认底座 80/帽 30 在手机上不到 1.5 cm,太小)。
    VirtualControls.Initialize(1920, 1080)
    joystick_ = VirtualControls.CreateJoystick({
        position = Vector2(270, -270),
        alignment = { HA_LEFT, VA_BOTTOM },
        baseRadius = 135,
        knobRadius = 62,
        moveRadius = 100,
        pressRegionRadius = 220,
        keyBinding = "WASD",
        alwaysShow = true,
    })
    StyleJoystick(joystick_)
    -- 视角:手机右半屏拖动;灵敏度 0.12 度/设计像素(FPS 常规值,过高会晕)。
    touchLookArea_ = VirtualControls.CreateTouchLookArea({
        regionPreset = "right_half",
        sensitivity = 0.12,
        on_look = OnLook,
    })
    -- 桌面:按住左键拖动旋转视角(见 Update 里读 MouseMove 的 Buttons 位)。
    SubscribeToEvent("MouseMove", "PlayerHandleMouseMove")

    -- 相机直接摆到位:第一人称眼睛位置,平视前方(朝店内)。
    cameraNode_.position = Vector3(playerX_, feetY_ + EYE_HEIGHT, playerZ_)
    cameraNode_:LookAt(Vector3(playerX_, feetY_ + EYE_HEIGHT, playerZ_ - 1.0))
end

--- 桌面鼠标拖拽(全局回调,由 Player.Start 订阅):按住左键拖动旋转视角。
---@param eventType string
---@param eventData MouseMoveEventData
function PlayerHandleMouseMove(eventType, eventData)
    if not controlEnabled_ then
        return
    end
    -- 指针落在可交互 UI（如底部按钮、弹窗）上时不转动第一人称视角
    local mp = input:GetMousePosition()
    local sc = UI.GetScale()
    if sc > 0 and UI.FindWidgetAt(mp.x / sc, mp.y / sc) ~= nil then
        return
    end
    -- 触屏模拟器把 TouchMove 适配成 MouseMove 时可能不带 Buttons，缺省按 0 处理
    local buttons = eventData["Buttons"] and eventData["Buttons"]:GetInt() or 0
    local dx = eventData["DX"] and eventData["DX"]:GetInt() or 0
    local dy = eventData["DY"] and eventData["DY"]:GetInt() or 0
    if buttons % 2 >= 1 then -- 左键按住
        OnLook(dx * MOUSE_SENSITIVITY, dy * MOUSE_SENSITIVITY)
    end
end

--- 启停玩家第一人称控制与虚拟摇杆（首页全景展示、采购弹窗开启时调用 false）
---@param enabled boolean
function Player.SetControlEnabled(enabled)
    controlEnabled_ = enabled and true or false
    if joystick_ ~= nil then
        joystick_:setVisible(controlEnabled_)
        joystick_:setEnabled(controlEnabled_)
    end
    if touchLookArea_ ~= nil and touchLookArea_.setEnabled ~= nil then
        touchLookArea_:setEnabled(controlEnabled_)
    end
end

---@return boolean
function Player.IsControlEnabled()
    return controlEnabled_
end

---@param dt number
function Player.Update(dt)
    if cameraNode_ == nil then
        return
    end

    -- 先驱动 VirtualControls 的按键/触摸队列,再读摇杆值。
    VirtualControls.Update()
    if not controlEnabled_ then
        return
    end

    -- 做菜聚焦：自动把视线转向操作台目标点（平滑插值在下方统一处理）
    if focusTarget_ ~= nil then
        local eyeY = feetY_ + EYE_HEIGHT
        local dx = focusTarget_.x - playerX_
        local dz = focusTarget_.z - playerZ_
        local dy = focusTarget_.y - eyeY
        local h = math.sqrt(dx * dx + dz * dz)
        if h > 0.05 then
            local desiredYaw = math.atan2(-dx, -dz)
            local diff = desiredYaw - camYaw_
            while diff > math.pi do
                desiredYaw = desiredYaw - math.pi * 2.0
                diff = diff - math.pi * 2.0
            end
            while diff < -math.pi do
                desiredYaw = desiredYaw + math.pi * 2.0
                diff = diff + math.pi * 2.0
            end
            targetYaw_ = desiredYaw
            targetPitch_ = math.min(math.max(math.atan2(dy, h), PITCH_MIN), PITCH_MAX)
        end
    end

    -- 视线朝向向拖动目标平滑逼近(指数插值,帧率无关),拖动不抖、转头不晕。
    local lookK = math.min(1.0, LOOK_SMOOTH * dt)
    camYaw_ = camYaw_ + (targetYaw_ - camYaw_) * lookK
    camPitch_ = camPitch_ + (targetPitch_ - camPitch_) * lookK

    -- 摇杆/键盘输入:屏幕上推 my < 0 = 向相机前方走。
    local mx, my = joystick_:getMovement(false)
    -- 相机朝向玩家:前向 = -(sin(yaw), cos(yaw))。屏幕"右"方向由相机朝向决定,
    -- 通式 right = (forward_z, -forward_x) → 右 = (-cos(yaw), sin(yaw)),
    -- 推右即向屏幕右走(前版把右向 z 分量符号写反,视角一转左右就颠倒)。
    local fx, fz = -math.sin(camYaw_), -math.cos(camYaw_)
    local rx, rz = -math.cos(camYaw_), math.sin(camYaw_)
    local vx = fx * (-my) + rx * mx
    local vz = fz * (-my) + rz * mx
    local len = math.sqrt(vx * vx + vz * vz)
    if len > 1.0 then
        vx = vx / len
        vz = vz / len
    end
    if len > 0.05 then
        playerX_ = playerX_ + vx * WALK_SPEED * dt
        playerZ_ = playerZ_ + vz * WALK_SPEED * dt

        -- 场景活动大边界
        playerX_ = math.min(math.max(playerX_, BOUNDS.minX), BOUNDS.maxX)
        playerZ_ = math.min(math.max(playerZ_, BOUNDS.minZ), BOUNDS.maxZ)
        -- 1F 家具/围墙碰撞仅在玩家处于 1F 高度层时生效，避免在 2F~4F 形成空气墙
        if feetY_ < 2.2 then
            for i = 1, #blocks_ do
                playerX_, playerZ_ = ResolveBlock(playerX_, playerZ_, blocks_[i])
            end
        end
        -- 楼梯塔围墙/中隔栏杆/顶层防坠栏 + 2F~4F 外墙、阳台与软装家具碰撞
        if floorProvider_ ~= nil then
            playerX_, playerZ_ = floorProvider_.ResolveCollisions(playerX_, playerZ_, feetY_, RADIUS)
        end
    end

    -- 自动门未打开时,门洞作为 1F 动态阻挡(靠近后门滑开即可通过)
    if feetY_ < 2.2 and not AutoDoor.IsPassable() then
        playerX_, playerZ_ = ResolveBlock(playerX_, playerZ_, DOOR_BLOCK)
    end

    -- 落脚高度随位置平滑变化(楼梯斜坡追踪更紧贴跟脚,上下楼丝滑无漂浮感)
    local targetY, onStairOrUpper = TargetFloorY(playerX_, playerZ_)
    local ySmooth = onStairOrUpper and 22.0 or 10.0
    feetY_ = feetY_ + (targetY - feetY_) * math.min(1.0, dt * ySmooth)

    -- 玩家碰撞体可视化跟随实际位置(被推出后的最终位置)。
    if debugPlayerNode_ ~= nil then
        debugPlayerNode_.position = Vector3(playerX_, feetY_ + 0.875, playerZ_)
    end

    -- 第一人称:相机放在玩家眼睛位置,朝向 = 视线方向(拖动已更新 camYaw_/camPitch_)。
    cameraNode_.position = Vector3(playerX_, feetY_ + EYE_HEIGHT, playerZ_)
    local cosPitch = math.cos(camPitch_)
    local viewDir = Vector3(
        -math.sin(camYaw_) * cosPitch,
        math.sin(camPitch_),
        -math.cos(camYaw_) * cosPitch)
    cameraNode_:LookAt(cameraNode_.position + viewDir)
end

--- 玩家当前平面位置(供自动门感应、调试用)
---@return number, number
function Player.GetPosition()
    return playerX_, playerZ_
end

--- 相机节点（前台烧烤把端在手里的餐盘挂到相机下做第一人称手持视角）
---@return Node
function Player.GetCameraNode()
    return cameraNode_
end

--- 玩家当前脚底高度（米，用于多楼层交互与声学定位）
---@return number
function Player.GetFeetY()
    return feetY_
end

--- 直接传送并设置视角（支持指定目标楼层高度 y，供「前往参观」按钮与自动化验证使用）
---@param x number
---@param z number
---@param yaw number 弧度：0 朝 -Z，pi 朝 +Z
---@param pitch number 弧度：正抬头、负低头
---@param y? number 可选目标脚底高度（传入时以该高度采样落脚面）
function Player.Teleport(x, z, yaw, pitch, y)
    playerX_ = x
    playerZ_ = z
    if y ~= nil then
        feetY_ = y
    end
    local ty = TargetFloorY(x, z)
    feetY_ = ty
    camYaw_ = yaw
    targetYaw_ = yaw
    camPitch_ = pitch
    targetPitch_ = pitch
    focusTarget_ = nil
    focusSoft_ = false
    if cameraNode_ ~= nil then
        cameraNode_.position = Vector3(playerX_, feetY_ + EYE_HEIGHT, playerZ_)
        local cp = math.cos(camPitch_)
        local viewDir = Vector3(
            -math.sin(camYaw_) * cp,
            math.sin(camPitch_),
            -math.cos(camYaw_) * cp)
        cameraNode_:LookAt(cameraNode_.position + viewDir)
    end
end

--- 当前视线水平朝向（弧度，0 = 朝 -Z），供 HUD 方向指引计算相对方位
---@return number
function Player.GetYaw()
    return camYaw_
end

--- 当前视线俯仰角（弧度，正 = 抬头）
---@return number
function Player.GetPitch()
    return camPitch_
end

--- 第一人称相机世界位置（眼睛位置），供 HUD 世界坐标投影使用
---@return Vector3
function Player.GetCameraPosition()
    if cameraNode_ == nil then
        return Vector3(playerX_, feetY_ + EYE_HEIGHT, playerZ_)
    end
    return cameraNode_.position
end

--- 玩家逻辑眼睛世界位置（不受首页全景借用相机影响，供飞镜精确落点使用）
---@return Vector3
function Player.GetEyePosition()
    return Vector3(playerX_, feetY_ + EYE_HEIGHT, playerZ_)
end

return Player
