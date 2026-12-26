-- Game/StaffUI.lua
-- Q 版萌系立体果冻风「员工招聘管理馆」弹窗（与食材采购/装修叠楼/店长账本 100% 统一视觉）：
--   · 按 G 键或点底栏【员工】按钮一键打开；
--   · 支持雇佣、Lv.1→Lv.3 升级提速加小费、随时安排员工上岗 / 休息，实时展示当前干活状态与累计协助单数！
local UI = require("urhox-libs/UI")
local AnimeUI = require("Game.AnimeUI")
local ShopEconomy = require("Game.ShopEconomy")
local RenovationState = require("Game.RenovationState")
local StaffState = require("Game.StaffState")
local StaffManager = require("Game.StaffManager")

local StaffUI = {}

local C = AnimeUI.C
local CREAM  = { 255, 250, 238, 255 }
local CREAM2 = { 248, 238, 218, 255 }
local CHOC   = { 74, 40, 22, 255 }
local INK2   = { 116, 78, 52, 255 }
local SUNNY  = { 255, 214, 88, 255 }
local SUNNY_DK = { 236, 174, 42, 255 }
local MINT   = { 126, 228, 176, 255 }
local MINT_DK = { 66, 186, 128, 255 }
local CORAL  = { 246, 118, 102, 255 }
local CORAL_DK = { 216, 78, 68, 255 }
local LOCK_PILL = { 126, 96, 146, 255 }
local LOCK_BTN  = { 226, 218, 228, 255 }
local LOCK_TXT  = { 116, 82, 134, 255 }
local WHITE  = { 255, 255, 255, 255 }

---@type Panel|nil
local overlay_
---@type Label|nil
local coinsLabel_
---@type Label|nil
local summaryLabel_
---@type Label|nil
local feedbackLabel_
---@type table<string, { badge: Label, badgePill: Panel, status: Label, statLine: Label, doneLine: Label, mainBtn: Button, toggleBtn: Button, card: Panel }>
local cardRefs_ = {}
local isOpen_ = false
local built_ = false
---@type (fun(open: boolean))|nil
local onToggleCb_

local function SetFeedback(text, isErr)
    if feedbackLabel_ == nil then
        return
    end
    feedbackLabel_:SetText(text or "")
    feedbackLabel_:SetStyle({
        fontColor = isErr and { 206, 56, 48, 255 } or { 46, 146, 86, 255 },
    })
end

local function RefreshUI()
    if not built_ then
        return
    end
    local coins = ShopEconomy.GetCoins()
    local hired, working, total = StaffState.GetCounts()
    local unlockedCnt = StaffState.GetUnlockedCount()
    local doneNights = RenovationState.GetCompletedNights()
    local runWork = StaffState.GetWorkingCountByRole("runner")
    if coinsLabel_ ~= nil then
        coinsLabel_:SetText(string.format("店长金币 ¥%d", coins))
    end
    if summaryLabel_ ~= nil then
        summaryLabel_:SetText(string.format("已营 %d 晚 · 已解锁 %d/%d · 在岗 %d/%d · 传菜员 %d/3 · 累计协助 %d 次",
            doneNights, unlockedCnt, total, working, total, runWork, StaffState.GetTotalTasksDone()))
    end
    for _, d in ipairs(StaffState.DEFS) do
        local ref = cardRefs_[d.id]
        if ref ~= nil then
            local e = StaffState.GetEntry(d.id)
            local speed, dur, tip = StaffState.GetStats(d.id)
            local live = StaffManager.GetLiveStatus(d.id)
            local bc = { d.badgeColor[1] or 240, d.badgeColor[2] or 140, d.badgeColor[3] or 56, 255 }
            if d.roleGroup == "runner" then
                ref.statLine:SetText(string.format("步速 %.1fm/s · 传餐小费 +¥%d", speed, tip))
            elseif d.roleGroup == "chef" then
                ref.statLine:SetText(string.format("出菜 %.1fs/道 · 主厨加成 +¥%d", dur, tip))
            elseif d.roleGroup == "busser" then
                ref.statLine:SetText(string.format("洗盘 %.1fs/只 · 洗盘奖励 +¥%d", dur, tip))
            else
                ref.statLine:SetText(string.format("接酒 %.1fs/杯 · 调酒小费 +¥%d", dur, tip))
            end

            if not e.hired then
                local unlocked, lockBadge, lockProg = StaffState.CheckUnlock(d.id)
                ref.toggleBtn:SetVisible(false)
                if not unlocked then
                    ref.badge:SetText(lockBadge)
                    ref.badgePill:SetStyle({ backgroundColor = LOCK_PILL })
                    ref.status:SetText("解锁：" .. lockProg)
                    ref.status:SetStyle({ fontColor = LOCK_TXT })
                    ref.doneLine:SetText(string.format("解锁后雇佣费：¥%d", d.hireCost))
                    ref.mainBtn:SetText("未解锁")
                    ref.mainBtn:SetStyle({
                        backgroundColor = LOCK_BTN,
                        textColor = LOCK_TXT,
                    })
                    ref.card:SetStyle({
                        backgroundColor = { 248, 243, 236, 255 },
                    })
                else
                    ref.badge:SetText("可招募")
                    ref.badgePill:SetStyle({ backgroundColor = bc })
                    ref.status:SetText("状态：已解锁 · 待雇佣")
                    ref.status:SetStyle({ fontColor = { 46, 134, 92, 255 } })
                    ref.doneLine:SetText("已协助完成：0 次")
                    ref.mainBtn:SetText(string.format("雇佣 ¥%d", d.hireCost))
                    ref.mainBtn:SetStyle({
                        backgroundColor = (coins >= d.hireCost) and SUNNY or { 214, 206, 196, 255 },
                        textColor = CHOC,
                    })
                    ref.card:SetStyle({
                        backgroundColor = CREAM,
                    })
                end
            else
                ref.badge:SetText(string.format("Lv.%d", e.level))
                ref.badgePill:SetStyle({ backgroundColor = bc })
                ref.status:SetText("状态：" .. live)
                ref.status:SetStyle({ fontColor = { 46, 134, 92, 255 } })
                ref.doneLine:SetText(string.format("已协助完成：%d 次", e.tasksDone or 0))
                ref.card:SetStyle({ backgroundColor = CREAM })
                ref.toggleBtn:SetVisible(true)
                if e.active then
                    ref.toggleBtn:SetText("休息")
                    ref.toggleBtn:SetStyle({
                        backgroundColor = CREAM2,
                        textColor = CHOC,
                    })
                else
                    ref.toggleBtn:SetText("上岗")
                    ref.toggleBtn:SetStyle({
                        backgroundColor = MINT,
                        textColor = CHOC,
                    })
                end
                if e.level >= d.maxLevel then
                    ref.mainBtn:SetText("已满级 ★")
                    ref.mainBtn:SetStyle({
                        backgroundColor = MINT,
                        textColor = CHOC,
                    })
                else
                    local upCost = d.upgradeCosts[e.level] or 999
                    ref.mainBtn:SetText(string.format("升 Lv.%d ¥%d", e.level + 1, upCost))
                    ref.mainBtn:SetStyle({
                        backgroundColor = (coins >= upCost) and SUNNY or { 214, 206, 196, 255 },
                        textColor = CHOC,
                    })
                end
            end
        end
    end
end

---@param d StaffRoleDef
---@return Panel
local function BuildStaffCard(d)
    local bc = { d.badgeColor[1] or 240, d.badgeColor[2] or 140, d.badgeColor[3] or 56, 255 }
    local badgeLbl = UI.Label {
        text = "未招募", fontSize = 9.8, fontWeight = "bold", fontColor = WHITE,
        pointerEvents = "none",
    }
    local badgePill = UI.Panel {
        paddingHorizontal = 6, paddingVertical = 1.5, borderRadius = 7,
        backgroundColor = bc, borderWidth = 1.5, borderColor = CHOC,
        pointerEvents = "none", children = { badgeLbl },
    }
    local nameLbl = UI.Label {
        text = d.name .. " · " .. d.roleTitle,
        fontSize = 12.2, fontWeight = "bold", fontColor = CHOC,
        pointerEvents = "none",
    }
    local tagCol = { d.hatColor[1] or 180, d.hatColor[2] or 80, d.hatColor[3] or 60, 255 }
    local tagLbl = UI.Label {
        text = d.tagline, fontSize = 9.6, fontWeight = "bold",
        fontColor = tagCol,
        marginTop = 2, whiteSpace = "normal", pointerEvents = "none",
    }

    ---@type Widget[]
    local dutyChildren = {}
    for _, line in ipairs(d.duties) do
        dutyChildren[#dutyChildren + 1] = UI.Label {
            text = "· " .. line, fontSize = 9.0, fontColor = INK2,
            marginTop = 1.5, whiteSpace = "normal", pointerEvents = "none",
        }
    end
    local dutyBox = UI.Panel {
        width = "100%", flexDirection = "column",
        paddingHorizontal = 7, paddingVertical = 4, marginTop = 4,
        backgroundColor = CREAM2, borderRadius = 8,
        borderWidth = 1.4, borderColor = { 184, 152, 118, 200 },
        pointerEvents = "none",
        children = dutyChildren,
    }

    local statLine = UI.Label {
        text = "", fontSize = 9.4, fontWeight = "bold", fontColor = CHOC,
        marginTop = 4, pointerEvents = "none",
    }
    local statusLbl = UI.Label {
        text = "状态：待招募", fontSize = 9.2, fontColor = { 46, 134, 92, 255 },
        marginTop = 1.5, pointerEvents = "none",
    }
    local doneLine = UI.Label {
        text = "已协助完成：0 次", fontSize = 8.8, fontColor = INK2,
        marginTop = 1, pointerEvents = "none",
    }

    local mainBtn = UI.Button {
        text = string.format("雇佣 ¥%d", d.hireCost),
        flexGrow = 1, flexShrink = 1, height = 26,
        fontSize = 10.6, borderRadius = 8,
        backgroundColor = SUNNY, hoverBackgroundColor = SUNNY_DK,
        pressedBackgroundColor = SUNNY_DK, textColor = CHOC,
        borderWidth = 1.8, borderColor = CHOC,
        onClick = function()
            local e = StaffState.GetEntry(d.id)
            local ok, msg
            if not e.hired then
                ok, msg = StaffState.Hire(d.id)
            else
                ok, msg = StaffState.Upgrade(d.id)
            end
            SetFeedback(msg, not ok)
            RefreshUI()
        end,
    }
    local toggleBtn = UI.Button {
        text = "休息", width = 46, height = 26,
        fontSize = 10.2, borderRadius = 8,
        backgroundColor = CREAM2, hoverBackgroundColor = MINT_DK,
        pressedBackgroundColor = MINT_DK, textColor = CHOC,
        borderWidth = 1.8, borderColor = CHOC,
        visible = false,
        onClick = function()
            local nowActive = StaffState.ToggleActive(d.id)
            SetFeedback(d.name .. (nowActive and " 已恢复上岗干活！" or " 已暂时安排休息"), false)
            RefreshUI()
        end,
    }

    local card = UI.Panel {
        flexGrow = 1, flexShrink = 1, flexBasis = 0,
        flexDirection = "column", justifyContent = "spaceBetween",
        paddingHorizontal = 8, paddingVertical = 7,
        backgroundColor = CREAM, borderRadius = 12,
        borderWidth = 2.0, borderColor = CHOC,
        boxShadow = AnimeUI.stickerShadow(2, 3, 90),
        children = {
            UI.Panel {
                width = "100%", flexDirection = "column", pointerEvents = "none",
                children = {
                    UI.Panel {
                        width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
                        pointerEvents = "none",
                        children = { nameLbl, badgePill },
                    },
                    tagLbl,
                    dutyBox,
                    statLine,
                    statusLbl,
                    doneLine,
                },
            },
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", gap = 5,
                marginTop = 5,
                children = { mainBtn, toggleBtn },
            },
        },
    }

    cardRefs_[d.id] = {
        badge = badgeLbl, badgePill = badgePill, status = statusLbl, statLine = statLine, doneLine = doneLine,
        mainBtn = mainBtn, toggleBtn = toggleBtn, card = card,
    }
    return card
end

---@param parentRoot Panel|nil
---@param onToggle? fun(open: boolean)
function StaffUI.Build(parentRoot, onToggle)
    onToggleCb_ = onToggle
    if parentRoot == nil or built_ then
        return
    end
    built_ = true
    StaffState.Init()

    coinsLabel_ = UI.Label {
        text = "店长金币 ¥0", fontSize = 12.5, fontWeight = "bold",
        fontColor = { 196, 108, 18, 255 }, pointerEvents = "none",
    }
    summaryLabel_ = UI.Label {
        text = "在岗 0/3", fontSize = 10.8, fontColor = INK2, pointerEvents = "none",
    }
    feedbackLabel_ = UI.Label {
        text = "提示：接待顾客、亲手洗盘、吧台打酒、后厨炒菜、提升魅力与加盖楼层均可解锁对应岗位员工！",
        fontSize = 9.6, fontWeight = "bold", fontColor = { 46, 134, 92, 255 },
        pointerEvents = "none",
    }

    local closeBtn = UI.Button {
        text = "✕ 关闭", height = 26, paddingHorizontal = 11,
        fontSize = 11.0, borderRadius = 9,
        backgroundColor = CORAL, hoverBackgroundColor = CORAL_DK,
        pressedBackgroundColor = CORAL_DK, textColor = WHITE,
        borderWidth = 2.0, borderColor = CHOC,
        onClick = function()
            StaffUI.Close()
        end,
    }

    local rowRunners = {} ---@type Widget[]
    local rowCore = {} ---@type Widget[]
    for _, d in ipairs(StaffState.DEFS) do
        if d.roleGroup == "runner" then
            rowRunners[#rowRunners + 1] = BuildStaffCard(d)
        else
            rowCore[#rowCore + 1] = BuildStaffCard(d)
        end
    end

    local modal = UI.Panel {
        width = "94%", maxWidth = 820,
        flexDirection = "column",
        paddingHorizontal = 12, paddingVertical = 9,
        backgroundColor = { 255, 246, 224, 255 },
        borderRadius = 18, borderWidth = 3.0, borderColor = CHOC,
        boxShadow = AnimeUI.stickerShadow(5, 7, 150),
        pointerEvents = "auto",
        children = {
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
                children = {
                    UI.Panel {
                        flexDirection = "column", pointerEvents = "none",
                        children = {
                            UI.Label {
                                text = "烧烤酒馆 · 员工招聘馆（最多 3 名传菜员 + 主厨 / 洗碗 / 调酒）",
                                fontSize = 14.2, fontWeight = "bold",
                                fontColor = CHOC, pointerEvents = "none",
                            },
                            summaryLabel_,
                        },
                    },
                    UI.Panel {
                        flexDirection = "row", alignItems = "center", gap = 8,
                        children = { coinsLabel_, closeBtn },
                    },
                },
            },
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "stretch", gap = 8,
                marginTop = 7,
                children = rowRunners,
            },
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "stretch", gap = 8,
                marginTop = 7,
                children = rowCore,
            },
            UI.Panel {
                width = "100%", marginTop = 6, paddingHorizontal = 9, paddingVertical = 4,
                backgroundColor = CREAM, borderRadius = 9, borderWidth = 1.5,
                borderColor = { 184, 152, 118, 200 }, pointerEvents = "none",
                children = { feedbackLabel_ },
            },
        },
    }

    overlay_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 18, 12, 26, 155 },
        pointerEvents = "auto",
        visible = false,
        children = { modal },
    }
    parentRoot:AddChild(overlay_)

    ShopEconomy.OnChange(function()
        if isOpen_ then RefreshUI() end
    end)
    RenovationState.OnChange(function()
        if isOpen_ then RefreshUI() end
    end)
    StaffState.OnChange(function()
        if isOpen_ then RefreshUI() end
    end)
    print("[StaffUI] Q 版「员工招聘管理馆」弹窗已挂载（快捷键 G）")
end

function StaffUI.Open()
    if overlay_ == nil or isOpen_ then
        return
    end
    isOpen_ = true
    overlay_:SetVisible(true)
    RefreshUI()
    if onToggleCb_ ~= nil then
        onToggleCb_(true)
    end
end

function StaffUI.Close()
    if overlay_ == nil or not isOpen_ then
        return
    end
    isOpen_ = false
    overlay_:SetVisible(false)
    if onToggleCb_ ~= nil then
        onToggleCb_(false)
    end
end

function StaffUI.Toggle()
    if isOpen_ then
        StaffUI.Close()
    else
        StaffUI.Open()
    end
end

---@return boolean
function StaffUI.IsOpen()
    return isOpen_
end

function StaffUI.RefreshLive()
    if isOpen_ then
        RefreshUI()
    end
end

return StaffUI
