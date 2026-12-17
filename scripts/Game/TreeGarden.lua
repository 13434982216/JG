-- 店门口种树：账本里选树种 -> 进院子后拖拽摆位 -> 点「种下」/ 点已种的树可挪动或收走
local UI = require("urhox-libs/UI")
local Trees = require("Game.Trees")
local Ledger = require("Game.Ledger")
local PixelUI = require("Game.PixelUI")
local PlatformUtils = require("urhox-libs/Platform/PlatformUtils")

local P = PixelUI.COL
local TreeGarden = {}

---@class TreeKindCard
---@field key string
---@field name string
---@field icon string
---@field max integer
---@field card Button|nil
---@field stockLabel Label|nil

---@type TreeKindCard[]
local KINDS = {
    { key = "willow", name = "垂柳", icon = "image/pixel_icon_willow.png", max = 6 },
    { key = "sakura", name = "樱花树", icon = "image/pixel_icon_sakura.png", max = 6 },
}

-- 地面高度（门口广场表面 y=0）
local GROUND_Y = 0.0
local PLACE_RADIUS = 24.0

---@type Scene|nil
local scene_
---@type Node|nil
local cameraNode_
---@type Camera|nil
local camera_
---@type Widget|nil
local parentUI_
---@type Widget|nil
local panel_          -- 底部种植模式面板
---@type Label|nil
local hintLabel_
---@type Button|nil
local confirmBtn_
---@type Button|nil
local cancelBtn_
---@type Button|nil
local moveBtn_
---@type Button|nil
local uprootBtn_
---@type Panel|nil
local topBar_         -- 种树模式快捷入口（平时显示在右上角）
---@type Button|nil
local bagBtn_

---@type "idle"|"choose"|"place"|"moving"
local mode_ = "idle"
---@type string|nil
local placingKind_
---@type TreeRecord|nil
local movingRec_
---@type number
local ghostX_ = 0
---@type number
local ghostZ_ = 0
---@type boolean
local ghostValid_ = false
---@type string
local ghostReason_ = ""
---@type boolean
local pointerDown_ = false
---@type number
local downX_ = 0
---@type number
local downY_ = 0
---@type boolean
local dragging_ = false
local dragArmed_ = false
---@type boolean
local built_ = false
---@type fun()
local RefreshUI_
---@type (fun(active: boolean))|nil
local onModeChange_

local compact_ = false

--- 屏幕坐标（物理像素）→ 地面 (x, z) 射线交点
---@param sx number
---@param sy number
---@return number|nil x
---@return number|nil z
local function ScreenToGround(sx, sy)
    if camera_ == nil then
        return nil, nil
    end
    local w = graphics.width
    local h = graphics.height
    if w <= 0 or h <= 0 then
        return nil, nil
    end
    local nx = math.max(0, math.min(1, sx / w))
    local ny = math.max(0, math.min(1, sy / h))
    local ray = camera_:GetScreenRay(nx, ny)
    local o = ray.origin
    local d = ray.direction
    if math.abs(d.y) < 1e-5 then
        return nil, nil
    end
    local t = (GROUND_Y - o.y) / d.y
    if t <= 0.0 or t > 80.0 then
        return nil, nil
    end
    local x = o.x + d.x * t
    local z = o.z + d.z * t
    if math.abs(x) > PLACE_RADIUS or math.abs(z) > PLACE_RADIUS then
        return nil, nil
    end
    return x, z
end

--- 在允许区域内找一个合法落点（给默认预览位置兜底，避免开局就卡在「挡住进店通道」）
---@param centerX number 期望靠近的 x
---@param ignoreId? integer
---@return number x
---@return number z
local function FindFallbackSpot(centerX, ignoreId)
    local bestX, bestZ = 6.5, 11.5
    local bestScore = math.huge
    -- 沿可种植区域的三条带采样合法点，挑离期望 x 最近的一个
    for _, rect in ipairs({
        { minX = -10.2, maxX = 10.2, minZ = 10.7, maxZ = 13.2 },
        { minX = -10.2, maxX = -4.6, minZ = 9.1, maxZ = 10.4 },
        { minX = 4.6, maxX = 10.2, minZ = 9.1, maxZ = 10.4 },
    }) do
        for zi = 0, 4 do
            local z = rect.minZ + (rect.maxZ - rect.minZ) * zi / 4
            for xi = 0, 8 do
                local x = rect.minX + (rect.maxX - rect.minX) * xi / 8
                local ok = Trees.CheckSpot(x, z, ignoreId)
                if ok then
                    local d = math.abs(x - centerX) + math.abs(z - 11.5) * 0.2
                    if d < bestScore then
                        bestScore = d
                        bestX, bestZ = x, z
                    end
                end
            end
        end
    end
    return bestX, bestZ
end

---@param x number
---@param z number
---@param ignoreId? integer
local function UpdateGhost(x, z, ignoreId)
    local cx, cz = Trees.ClampToPlacement(x, z)
    ghostX_ = cx
    ghostZ_ = cz
    local ok, reason = Trees.CheckSpot(cx, cz, ignoreId)
    -- 若贴边后被夹到不合理的位置（如通道内 / 障碍物旁），提示原因
    ghostValid_ = ok
    ghostReason_ = reason
    Trees.SetGhost(placingKind_, cx, cz, true, ok)
    -- 位置或合法性变了要立刻刷新底部面板：提示文字与「种下」按钮的可点状态
    if RefreshUI_ ~= nil then
        RefreshUI_()
    end
end

--- 当前是否处于种树/摆位模式
---@return boolean
function TreeGarden.IsActive()
    return mode_ == "choose" or mode_ == "place" or mode_ == "moving"
end

---@return boolean
function TreeGarden.IsPlacing()
    return mode_ == "place" or mode_ == "moving"
end

---@param visible boolean
local function SetConfirmEnabled(visible, text, enabled)
    if confirmBtn_ == nil then
        return
    end
    confirmBtn_:SetVisible(visible)
    if text ~= nil then
        confirmBtn_:SetText(text)
        confirmBtn_:SetDisabled(enabled ~= true)
    end
end

---@param visible boolean
local function SetCancelVisible(visible, text)
    if cancelBtn_ == nil then
        return
    end
    cancelBtn_:SetVisible(visible)
    if text ~= nil then
        cancelBtn_:SetText(text)
    end
end

--- 进入选树种面板
function TreeGarden.OpenChoose()
    if mode_ == "place" or mode_ == "moving" then
        return
    end
    mode_ = "choose"
    RefreshUI_()
    if onModeChange_ ~= nil then
        onModeChange_(true)
    end
end

--- 选择树种后进入摆位
---@param kind string
function TreeGarden.BeginPlace(kind)
    local def = Ledger.FindTree(kind)
    if def == nil then
        return
    end
    if def.planted + def.stock >= def.max then
        if UI.Toast ~= nil then
            UI.Toast.InfoGlobal(string.format("「%s」最多养 %d 棵，已经够了", def.name, def.max), 2.0)
        end
        return
    end
    if def.stock <= 0 then
        -- 没库存：提示去账本买树苗
        if UI.Toast ~= nil then
            UI.Toast.WarningGlobal(string.format("还没有「%s」树苗，先在账本里买一棵吧", def.name), 2.2)
        end
        return
    end
    mode_ = "place"
    placingKind_ = kind
    movingRec_ = nil
    dragArmed_ = true
    -- 默认预览：优先落在当前镜头正前方的店门口广场；落在通道/障碍上则就近找一个合法空位
    local dx, dz = 6.5, 11.5
    if cameraNode_ ~= nil then
        local p = cameraNode_.position
        dx = p.x
        local fz = p.z - 2.5
        if fz < 9.4 or fz > 13.4 then
            fz = 11.5
        end
        dz = fz
    end
    local cx, cz = Trees.ClampToPlacement(dx, dz)
    local ok = Trees.CheckSpot(cx, cz, nil)
    if not ok then
        cx, cz = FindFallbackSpot(dx, nil)
    end
    UpdateGhost(cx, cz, nil)
    RefreshUI_()
    if onModeChange_ ~= nil then
        onModeChange_(true)
    end
end

--- 拿起一棵已种的树开始挪
---@param rec TreeRecord
function TreeGarden.BeginMove(rec)
    if rec == nil or rec.moving then
        return
    end
    mode_ = "moving"
    placingKind_ = rec.kind
    movingRec_ = rec
    dragArmed_ = true
    -- 从点击选中进入时，本次按住即可继续拖动
    pointerDown_ = true
    dragging_ = true
    Trees.BeginMove(rec)
    UpdateGhost(rec.x, rec.z, rec.id)
    RefreshUI_()
    if onModeChange_ ~= nil then
        onModeChange_(true)
    end
end

--- 退出种树 / 摆位模式
function TreeGarden.Exit()
    if mode_ == "idle" then
        return
    end
    if mode_ == "moving" and movingRec_ ~= nil then
        Trees.CancelMove(movingRec_)
        movingRec_ = nil
    end
    placingKind_ = nil
    ghostValid_ = false
    ghostReason_ = ""
    pointerDown_ = false
    dragging_ = false
    Trees.HideGhost()
    mode_ = "idle"
    RefreshUI_()
    if onModeChange_ ~= nil then
        onModeChange_(false)
    end
end

--- 确认种下 / 落地
function TreeGarden.Confirm()
    if mode_ ~= "place" and mode_ ~= "moving" then
        return
    end
    if not ghostValid_ then
        if UI.Toast ~= nil and ghostReason_ ~= "" then
            UI.Toast.WarningGlobal(ghostReason_, 1.8)
        end
        return
    end
    if mode_ == "moving" and movingRec_ ~= nil then
        Trees.FinishMove(movingRec_, ghostX_, ghostZ_)
        movingRec_ = nil
    else
        local kind = placingKind_
        if kind == nil then
            TreeGarden.Exit()
            return
        end
        if not Ledger.UseTreeSapling(kind) then
            if UI.Toast ~= nil then
                UI.Toast.WarningGlobal("树苗不够了", 1.8)
            end
            TreeGarden.Exit()
            return
        end
        local rec = Trees.Spawn(kind, ghostX_, ghostZ_, true)
        if rec == nil then
            -- 种植失败：退还树苗
            local def = Ledger.FindTree(kind)
            if def ~= nil then
                def.stock = def.stock + 1
            end
            TreeGarden.Exit()
            return
        end
        Ledger.MarkTreePlanted(kind)
        if UI.Toast ~= nil then
            UI.Toast.SuccessGlobal(string.format("种下了一棵%s苗，会慢慢长成%s", Trees.GetName(kind), Trees.GetName(kind)), 1.8)
        end
    end
    Trees.HideGhost()
    placingKind_ = nil
    mode_ = "idle"
    RefreshUI_()
    if onModeChange_ ~= nil then
        onModeChange_(false)
    end
end

--- 收走一棵已种的树（退回到树苗库存）
---@param rec TreeRecord
function TreeGarden.Uproot(rec)
    if rec == nil then
        return
    end
    -- 不允许在 moving 状态调用（由面板的收走按钮处理）
    if mode_ == "moving" and rec == movingRec_ then
        movingRec_ = nil
    end
    Trees.Remove(rec)
    Ledger.MarkTreeUprooted(rec.kind)
    if UI.Toast ~= nil then
        UI.Toast.InfoGlobal(string.format("收回了%s，树苗已退回账本", Trees.GetName(rec.kind)), 1.8)
    end
    Trees.HideGhost()
    placingKind_ = nil
    mode_ = "idle"
    RefreshUI_()
    if onModeChange_ ~= nil then
        onModeChange_(false)
    end
end

--- 玩家点了农田/空地（尝试选中一棵已种的树进行挪动）
---@return boolean handled
function TreeGarden.TrySelectAt(sx, sy)
    local x, z = ScreenToGround(sx, sy)
    if x == nil or z == nil then
        return false
    end
    local rec = Trees.FindAt(x, z, 1.7)
    if rec == nil then
        return false
    end
    TreeGarden.BeginMove(rec)
    return true
end

--- 处理鼠标 / 触屏按下（按下即开始拖动预览）
---@param sx number
---@param sy number
---@return boolean consumed
function TreeGarden.OnPointerDown(sx, sy)
    if mode_ ~= "place" and mode_ ~= "moving" then
        return false
    end
    pointerDown_ = true
    downX_ = sx
    downY_ = sy
    dragging_ = false
    return true
end

---@param sx number
---@param sy number
---@param dx number
---@param dy number
---@return boolean consumed
function TreeGarden.OnPointerMove(sx, sy, dx, dy)
    if mode_ ~= "place" and mode_ ~= "moving" then
        return false
    end
    local moved = 0.0
    if pointerDown_ then
        local mdx = sx - downX_
        local mdy = sy - downY_
        moved = math.sqrt(mdx * mdx + mdy * mdy)
        if not dragging_ and moved > 8.0 then
            dragging_ = true
        end
        if dragging_ then
            local x, z = ScreenToGround(sx, sy)
            if x ~= nil and z ~= nil then
                UpdateGhost(x, z, movingRec_ ~= nil and movingRec_.id or nil)
            end
        end
    end
    return true
end

---@param sx number
---@param sy number
---@return boolean consumed
function TreeGarden.OnPointerUp(sx, sy)
    if mode_ ~= "place" and mode_ ~= "moving" then
        pointerDown_ = false
        dragging_ = false
        return false
    end
    local wasClick = pointerDown_ and not dragging_
    pointerDown_ = false
    dragging_ = false
    if wasClick then
        -- 轻点哪就放哪
        local x, z = ScreenToGround(sx, sy)
        if x ~= nil and z ~= nil then
            UpdateGhost(x, z, movingRec_ ~= nil and movingRec_.id or nil)
        end
    end
    return true
end

--- 每帧更新：处理相机切换 / 退出时隐藏鬼影
---@param dt number
function TreeGarden.Update(dt)
end

--- 构建 UI：右上角「种树」按钮 + 底部种植面板
---@param parentUI Widget
---@param scene Scene
---@param cameraNode Node
---@param onModeChange? fun(active: boolean)
function TreeGarden.Build(parentUI, scene, cameraNode, onModeChange)
    if built_ then
        return
    end
    built_ = true
    parentUI_ = parentUI
    scene_ = scene
    cameraNode_ = cameraNode
    camera_ = cameraNode:GetComponent("Camera")
    onModeChange_ = onModeChange
    compact_ = PixelUI.Compact == true

    local sa = UI.GetSafeAreaInsets() or { left = 0, top = 0, right = 0, bottom = 0 }
    local saRight = sa.right or 0
    local saBottom = sa.bottom or 0

    -- 右上角快捷入口：账本下方「种树」按钮
    bagBtn_ = PixelUI.Button {
        id = "treeGardenBtn",
        text = "种树",
        fontSize = compact_ and 12 or 14,
        width = compact_ and 58 or 76,
        height = compact_ and 30 or 36,
        primary = false,
        position = "absolute",
        right = (compact_ and 12 or 16) + saRight,
        top = (compact_ and 48 or 60) + (sa.top or 0),
        -- 位于首页按钮之上、账本浮层之下：首页/种树被账本盖住，不会串点
        zIndex = 210,
        onClick = function()
            if TreeGarden.IsActive() then
                TreeGarden.Exit()
            else
                TreeGarden.OpenChoose()
            end
        end,
    }
    parentUI:AddChild(bagBtn_)

    -- 底部操作面板
    local cardW = compact_ and 124 or 150
    local cardH = compact_ and 64 or 78
    local iconSize = compact_ and 42 or 54
    local cards = {}
    for i, item in ipairs(KINDS) do
        local nameLabel = UI.Label {
            text = item.name,
            fontSize = compact_ and 12 or 14,
            fontColor = P.text,
            fontFamily = "pixel",
            whiteSpace = "nowrap",
            maxLines = 1,
            pointerEvents = "none",
        }
        local stockLabel = UI.Label {
            text = "",
            fontSize = compact_ and 9 or 10,
            fontColor = P.dim,
            fontFamily = "pixel",
            pointerEvents = "none",
        }
        local icon = UI.Panel {
            width = iconSize,
            height = iconSize,
            borderRadius = math.floor(iconSize * 0.5),
            backgroundImage = item.icon,
            backgroundFit = "contain",
            backgroundColor = P.panelDark,
            borderWidth = 2,
            borderColor = P.amber,
            pointerEvents = "none",
        }
        local card = UI.Button {
            id = "treeKind_" .. item.key,
            width = cardW,
            height = cardH,
            borderRadius = compact_ and 12 or 16,
            flexDirection = "row",
            alignItems = "center",
            justifyContent = "center",
            gap = 6,
            padding = 4,
            backgroundColor = P.panel,
            hoverBackgroundColor = P.panelHi,
            pressedBackgroundColor = P.panelDark,
            borderWidth = 2,
            borderColor = P.border,
            boxShadow = PixelUI.BEVEL,
            children = {
                icon,
                UI.Panel {
                    flexDirection = "column",
                    gap = 2,
                    children = { nameLabel, stockLabel },
                },
            },
            onClick = function()
                TreeGarden.BeginPlace(item.key)
            end,
        }
        cards[#cards + 1] = card
        -- 记录到 KINDS 以便刷新库存文字
        item.card = card
        item.stockLabel = stockLabel
    end

    hintLabel_ = UI.Label {
        id = "treeHint",
        text = "",
        fontSize = compact_ and 11 or 13,
        fontColor = P.text,
        fontFamily = "pixel",
        whiteSpace = "nowrap",
        maxLines = 1,
        textAlign = "center",
        pointerEvents = "none",
    }

    confirmBtn_ = PixelUI.Button {
        id = "treeConfirmBtn",
        text = "种下",
        fontSize = compact_ and 12 or 14,
        width = compact_ and 88 or 112,
        height = compact_ and 34 or 40,
        primary = true,
        onClick = function()
            TreeGarden.Confirm()
        end,
    }
    cancelBtn_ = PixelUI.Button {
        id = "treeCancelBtn",
        text = "取消",
        fontSize = compact_ and 12 or 14,
        width = compact_ and 80 or 100,
        height = compact_ and 34 or 40,
        primary = false,
        onClick = function()
            TreeGarden.Exit()
        end,
    }
    moveBtn_ = PixelUI.Button {
        id = "treeMoveBtn",
        text = "挪位置",
        fontSize = compact_ and 11 or 13,
        width = compact_ and 84 or 104,
        height = compact_ and 34 or 40,
        primary = false,
        onClick = function()
            -- 选中模式下若点到了树则进入 moving；这里只是提示
            if UI.Toast ~= nil then
                UI.Toast.InfoGlobal("点击院子里的一棵树来挪动它，再拖到新位置", 2.0)
            end
        end,
    }
    uprootBtn_ = PixelUI.Button {
        id = "treeUprootBtn",
        text = "收走",
        fontSize = compact_ and 11 or 13,
        width = compact_ and 70 or 88,
        height = compact_ and 34 or 40,
        primary = false,
        onClick = function()
            -- 收走当前选中的树（需要先点树选中）；否则提示
            if movingRec_ ~= nil then
                TreeGarden.Uproot(movingRec_)
            elseif UI.Toast ~= nil then
                UI.Toast.InfoGlobal("先点一棵已种的树，再点「收走」", 2.0)
            end
        end,
    }

    local panelContent = UI.Panel {
        width = "100%",
        flexDirection = "column",
        alignItems = "center",
        gap = compact_ and 6 or 8,
        padding = compact_ and 8 or 12,
        backgroundColor = { 20, 24, 32, 232 },
        borderWidth = 2,
        borderColor = P.border,
        boxShadow = PixelUI.BEVEL,
        children = {
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                gap = compact_ and 8 or 12,
                children = cards,
            },
            hintLabel_,
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                gap = compact_ and 8 or 12,
                children = { moveBtn_, uprootBtn_, cancelBtn_, confirmBtn_ },
            },
        },
    }

    panel_ = UI.Panel {
        id = "treeGardenPanel",
        position = "absolute",
        left = 0,
        right = 0,
        bottom = (compact_ and 14 or 22) + saBottom,
        alignItems = "center",
        pointerEvents = "box-none",
        zIndex = 220,
        children = { panelContent },
    }
    panel_:SetVisible(false)
    parentUI:AddChild(panel_)

    RefreshUI_ = function()
        local active = mode_ ~= "idle"
        if bagBtn_ ~= nil then
            bagBtn_:SetText(active and "结束种树" or "种树")
        end
        if panel_ ~= nil then
            panel_:SetVisible(active)
        end
        -- 同步各树种的库存文案
        for _, item in ipairs(KINDS) do
            local def = Ledger.FindTree(item.key)
            if def ~= nil and item.stockLabel ~= nil then
                item.stockLabel:SetText(string.format("树苗 %d · 已种 %d/%d", def.stock, def.planted, def.max))
                item.stockLabel:SetStyle({ fontColor = (def.stock > 0) and P.amber or P.dim })
            end
            if item.card ~= nil then
                item.card:SetVisible(mode_ == "choose")
            end
        end
        if hintLabel_ ~= nil then
            if mode_ == "choose" then
                if #Trees.GetPlaced() > 0 then
                    hintLabel_:SetText("选一株树苗去种；点院子里已种的树可以挪位置或收走")
                else
                    hintLabel_:SetText("选一株树苗，在门口广场上点/拖选位置，再点「种下」")
                end
                hintLabel_:SetStyle({ fontColor = P.text })
            elseif mode_ == "place" then
                local def = Ledger.FindTree(placingKind_ or "")
                local name = def ~= nil and def.name or ""
                if ghostValid_ then
                    hintLabel_:SetText(string.format("把%s拖到合适位置，点「种下」确认", name))
                    hintLabel_:SetStyle({ fontColor = P.text })
                else
                    hintLabel_:SetText(string.format("这里不能种：%s", ghostReason_))
                    hintLabel_:SetStyle({ fontColor = { 255, 120, 110, 255 } })
                end
            elseif mode_ == "moving" then
                local name = movingRec_ ~= nil and Trees.GetName(movingRec_.kind) or "树"
                if ghostValid_ then
                    hintLabel_:SetText(string.format("拖到新位置，点「落地」确认", name))
                    hintLabel_:SetStyle({ fontColor = P.text })
                else
                    hintLabel_:SetText(string.format("这里不能放：%s", ghostReason_))
                    hintLabel_:SetStyle({ fontColor = { 255, 120, 110, 255 } })
                end
            else
                hintLabel_:SetText("")
            end
        end
        if confirmBtn_ ~= nil then
            confirmBtn_:SetVisible(mode_ == "place" or mode_ == "moving")
            confirmBtn_:SetText(mode_ == "moving" and "落地" or "种下")
            confirmBtn_:SetDisabled(not ghostValid_)
        end
        if cancelBtn_ ~= nil then
            cancelBtn_:SetVisible(active)
            cancelBtn_:SetText(mode_ == "choose" and "收起" or "取消")
        end
        if moveBtn_ ~= nil then
            moveBtn_:SetVisible(false)
        end
        if uprootBtn_ ~= nil then
            uprootBtn_:SetVisible(mode_ == "moving")
        end
    end
    RefreshUI_()
    print("[清馨] 种树界面已就绪")
end

--- 刷新面板（比如账本买完树苗后）
function TreeGarden.Refresh()
    if RefreshUI_ ~= nil then
        RefreshUI_()
    end
end

--- 当前摆位预览状态
---@return number x
---@return number z
---@return boolean valid
---@return string reason
function TreeGarden.GetGhostState()
    return ghostX_, ghostZ_, ghostValid_, ghostReason_
end

--- 种植模式下屏蔽相机拖拽移动等（外部读取）
---@return boolean
function TreeGarden.BlocksCamera()
    return mode_ == "place" or mode_ == "moving" or mode_ == "choose"
end

--- 选择模式下的点击：点中已种的树 → 拿起挪动
---@param sx number
---@param sy number
---@return boolean consumed
function TreeGarden.OnClickAt(sx, sy)
    if mode_ == "choose" then
        if TreeGarden.TrySelectAt(sx, sy) then
            return true
        end
    end
    return false
end

return TreeGarden
