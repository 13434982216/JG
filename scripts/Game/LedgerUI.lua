-- Game/LedgerUI.lua
-- Q 版复古手账风「店长账本」弹窗：
--   · 展示累计经营 4 大核心指标（累计晚数 / 累计净营收 / 累计接待顾客 / 历史最佳单晚）；
--   · 实时展示「下一晚固定客流预报」与各项装修增客明细（基础 8 + 叠楼 / 整栋 / 主题 / 家具），支持一键前往装修增客；
--   · 可滚动展示每一晚真实打烊营业明细（晚次、评级印章、结业方式、接待人数/配额、完美烤串与出酒、用时、楼层魅力、净营业额）。
local UI = require("urhox-libs/UI")
local AnimeUI = require("Game.AnimeUI")
local ShopEconomy = require("Game.ShopEconomy")
local RenovationState = require("Game.RenovationState")
local StaffState = require("Game.StaffState")
local C = AnimeUI.C

local LedgerUI = {}

local PAPER      = { C.paper[1], C.paper[2], C.paper[3], 255 }
local PAPER2     = { C.paper2[1], C.paper2[2], C.paper2[3], 255 }
local PAPER3     = { C.paper3[1], C.paper3[2], C.paper3[3], 255 }
local INK        = { 74, 40, 22, 255 }
local INK2       = { 118, 76, 52, 255 }
local INK3       = { 154, 114, 88, 255 }
local WHITE      = { 255, 255, 255, 255 }
local CORAL      = { 244, 96, 98, 255 }
local CORAL_DEEP = { 214, 58, 66, 255 }
local SUNNY      = { 255, 214, 92, 255 }
local SUNNY_DEEP = { 218, 134, 24, 255 }
local GREEN      = { 74, 198, 112, 255 }
local GREEN_DEEP = { 42, 156, 82, 255 }
local SKY        = { 108, 198, 248, 255 }
local SKY_DEEP   = { 48, 132, 206, 255 }
local PINK       = { 252, 152, 196, 255 }
local PINK_DEEP  = { 222, 86, 148, 255 }
local HEADER_BG  = { 132, 46, 36, 255 }
local GOLD_TEXT  = { 255, 232, 148, 255 }

local built_ = false
local isOpen_ = false

---@type (fun(open: boolean))|nil
local onOpenChange_ = nil
---@type (fun())|nil
local onOpenRenovation_ = nil
---@type (fun())|nil
local onStartBusiness_ = nil

---@type Panel|nil
local overlay_
---@type Label|nil
local kpiNightsVal_
---@type Label|nil
local kpiNightsSub_
---@type Label|nil
local kpiRevVal_
---@type Label|nil
local kpiRevSub_
---@type Label|nil
local kpiCustVal_
---@type Label|nil
local kpiCustSub_
---@type Label|nil
local kpiBestVal_
---@type Label|nil
local kpiBestSub_
---@type Label|nil
local forecastTitle_
---@type Label|nil
local forecastDetail_
---@type Panel|nil
local recordListBox_

---@param sec integer
---@return string
local function FormatDuration(sec)
    local s = math.max(0, math.floor(sec or 0))
    local mm = math.floor(s / 60)
    local ss = s % 60
    return string.format("%02d:%02d", mm, ss)
end

---@param rating string
---@return integer[]
local function RatingBadgeColor(rating)
    if rating == "S" then
        return SUNNY_DEEP
    elseif rating == "A" then
        return GREEN_DEEP
    elseif rating == "B" then
        return SKY_DEEP
    elseif rating == "C" then
        return { 224, 128, 42, 255 }
    end
    return CORAL_DEEP
end

---@param reason string
---@return string text
---@return integer[] color
local function EndReasonTag(reason)
    if reason == "timeout" then
        return "30分打烊", SUNNY_DEEP
    elseif reason == "reputation" then
        return "口碑耗尽", CORAL_DEEP
    end
    return "全员接待", GREEN_DEEP
end

---@param rec NightLedgerRecord
---@return Panel
local function BuildRecordRow(rec)
    local badgeCol = RatingBadgeColor(rec.rating)
    local reasonTxt, reasonCol = EndReasonTag(rec.endReason)
    local repStr = string.format("口碑 %d/3", rec.reputation)
    local subLine = string.format(
        "接待 %d/%d 位顾客 · 完美串 %d/%d · 酒水 %d 杯 · 用时 %s · %dF(魅力%d)",
        rec.served, rec.quota, rec.perfectSkewers, rec.totalSkewers,
        rec.drinksServed, FormatDuration(rec.durationSec), rec.floors, rec.charm
    )
    local rightSub = (rec.loss > 0)
        and string.format("损耗 -¥%d · %s", rec.loss, repStr)
        or ("零损耗 · " .. repStr)

    return UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center", gap = 12,
        paddingHorizontal = 14, paddingVertical = 10,
        backgroundColor = PAPER, borderRadius = 15,
        borderWidth = 2.4, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(2, 3, 75),
        children = {
            -- 左侧评级圆章
            UI.Panel {
                width = 46, height = 46, borderRadius = 23,
                backgroundColor = badgeCol, borderWidth = 2.6, borderColor = INK,
                justifyContent = "center", alignItems = "center", flexShrink = 0,
                children = {
                    UI.Label {
                        text = rec.rating, fontSize = 20, fontWeight = "bold",
                        fontColor = WHITE,
                        textStroke = { width = 1.8, color = INK },
                        pointerEvents = "none",
                    },
                },
            },
            -- 中间详单
            UI.Panel {
                flexGrow = 1, flexShrink = 1, flexDirection = "column", gap = 4,
                children = {
                    UI.Panel {
                        width = "100%", flexDirection = "row", alignItems = "center", gap = 8,
                        children = {
                            UI.Label {
                                text = string.format("第 %d 晚 · %s", rec.night, rec.ratingText),
                                fontSize = 14.5, fontWeight = "bold", fontColor = INK,
                            },
                            UI.Panel {
                                paddingHorizontal = 8, paddingVertical = 2, borderRadius = 9,
                                backgroundColor = reasonCol, borderWidth = 1.6, borderColor = INK,
                                children = {
                                    UI.Label {
                                        text = reasonTxt, fontSize = 10.5, fontWeight = "bold",
                                        fontColor = WHITE, pointerEvents = "none",
                                    },
                                },
                            },
                        },
                    },
                    UI.Label {
                        text = subLine, fontSize = 11.5, fontColor = INK2,
                        whiteSpace = "normal",
                    },
                },
            },
            -- 右侧净营收
            UI.Panel {
                flexDirection = "column", alignItems = "flex-end", gap = 2, flexShrink = 0,
                children = {
                    UI.Label {
                        text = string.format("+¥%d", rec.revenue),
                        fontSize = 18, fontWeight = "bold", fontColor = CORAL_DEEP,
                    },
                    UI.Label {
                        text = rightSub, fontSize = 10.5, fontWeight = "bold", fontColor = INK3,
                    },
                },
            },
        },
    }
end

local function RefreshUI()
    if not built_ then
        return
    end
    local sum = ShopEconomy.GetLedgerSummary()
    local curNight = ShopEconomy.GetDay()
    local bd = RenovationState.GetCustomerBreakdown()

    -- 1. 累计 4 枚 KPI 卡片
    if kpiNightsVal_ ~= nil then
        kpiNightsVal_:SetText(string.format("%d 晚", sum.totalNights))
    end
    if kpiNightsSub_ ~= nil then
        kpiNightsSub_:SetText(string.format("S级好评 %d 次", sum.sCount))
    end
    if kpiRevVal_ ~= nil then
        kpiRevVal_:SetText(string.format("¥%d", sum.totalRevenue))
    end
    if kpiRevSub_ ~= nil then
        kpiRevSub_:SetText(string.format("晚均 ¥%d", sum.avgRevenue))
    end
    if kpiCustVal_ ~= nil then
        kpiCustVal_:SetText(string.format("%d 位", sum.totalServed))
    end
    if kpiCustSub_ ~= nil then
        local ratePct = (sum.totalQuota > 0) and math.floor(sum.totalServed * 100 / sum.totalQuota + 0.5) or 0
        kpiCustSub_:SetText(sum.totalQuota > 0 and string.format("接待达成率 %d%%", ratePct) or "静候首批夜客")
    end
    if kpiBestVal_ ~= nil then
        kpiBestVal_:SetText(sum.bestRevenue > 0 and string.format("¥%d", sum.bestRevenue) or "¥0")
    end
    if kpiBestSub_ ~= nil then
        kpiBestSub_:SetText(sum.bestNight > 0 and string.format("第 %d 晚创纪录", sum.bestNight) or "等待刷新纪录")
    end

    -- 2. 下一晚固定客流预报条（基础 8 + 装修各项增客）
    if forecastTitle_ ~= nil then
        forecastTitle_:SetText(string.format("第 %d 晚预计客流：固定 %d 位顾客 · 每晚限时 30:00", curNight, bd.total))
    end
    if forecastDetail_ ~= nil then
        local nextN, nextNames = RenovationState.GetNextUnlockMilestone()
        local staffN, staffNames = StaffState.GetNextUnlockMilestone()
        local bestN = nextN
        local mergedNames = {} ---@type string[]
        if staffN ~= nil and (bestN == nil or staffN < bestN) then
            bestN = staffN
            for _, sn in ipairs(staffNames) do mergedNames[#mergedNames + 1] = sn end
        else
            for _, rn in ipairs(nextNames) do mergedNames[#mergedNames + 1] = rn end
            if staffN ~= nil and staffN == bestN then
                for _, sn in ipairs(staffNames) do mergedNames[#mergedNames + 1] = sn end
            end
        end
        local unlockHint = ""
        if bestN ~= nil and #mergedNames > 0 then
            local doneN = RenovationState.GetCompletedNights()
            local preview = table.concat(mergedNames, "、", 1, math.min(2, #mergedNames))
            unlockHint = string.format("  |  再营 %d 晚解锁：%s", math.max(1, bestN - doneN), preview)
        end
        forecastDetail_:SetText(string.format(
            "基础 %d 位 + 叠楼 +%d · 整栋 +%d · 庭院 +%d · 主题 +%d · 家具 +%d（装修 +%d 客）%s",
            bd.base, bd.floors, bd.wholeStyles, bd.outdoor, bd.themes, bd.furniture, bd.bonus, unlockHint
        ))
    end

    -- 3. 每晚营业流水明细列表（最新晚次排最前）
    if recordListBox_ ~= nil then
        recordListBox_:ClearChildren()
        local records = ShopEconomy.GetNightRecords()
        if #records == 0 then
            recordListBox_:AddChild(UI.Panel {
                width = "100%", paddingHorizontal = 24, paddingVertical = 36,
                flexDirection = "column", alignItems = "center", gap = 10,
                backgroundColor = PAPER2, borderRadius = 16,
                borderWidth = 2.2, borderColor = { 74, 40, 22, 110 },
                children = {
                    UI.Label {
                        text = "账本还是崭新空白页哦~",
                        fontSize = 17, fontWeight = "bold", fontColor = INK,
                    },
                    UI.Label {
                        text = string.format(
                            "点击首页【开始营业】接待第 %d 晚的 %d 位夜客（限时 30 分钟），\n每晚打烊后都会自动在此记下一笔完整营业账单！",
                            curNight, bd.total
                        ),
                        fontSize = 12.5, fontColor = INK2, textAlign = "center",
                        whiteSpace = "normal", lineHeight = 1.45,
                    },
                    UI.Button {
                        text = "立即开始营业", height = 38, paddingHorizontal = 22,
                        fontSize = 14, fontWeight = "bold", borderRadius = 14,
                        backgroundColor = CORAL, hoverBackgroundColor = CORAL_DEEP,
                        pressedBackgroundColor = CORAL_DEEP, textColor = WHITE,
                        borderWidth = 2.6, borderColor = INK, marginTop = 6,
                        onClick = function()
                            LedgerUI.Close()
                            if onStartBusiness_ ~= nil then
                                onStartBusiness_()
                            end
                        end,
                    },
                },
            })
        else
            for i = #records, 1, -1 do
                recordListBox_:AddChild(BuildRecordRow(records[i]))
            end
        end
    end
end

---@param title string
---@param bg integer[]
---@return Panel card
---@return Label valLabel
---@return Label subLabel
local function MakeKpiCard(title, bg)
    local valLbl = UI.Label {
        text = "0", fontSize = 19, fontWeight = "bold", fontColor = INK,
    }
    local subLbl = UI.Label {
        text = "", fontSize = 10.5, fontWeight = "bold", fontColor = INK2,
    }
    local card = UI.Panel {
        flexGrow = 1, flexBasis = 0, flexDirection = "column",
        paddingHorizontal = 12, paddingVertical = 8, gap = 2,
        backgroundColor = bg, borderRadius = 14,
        borderWidth = 2.4, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(2, 3, 80),
        children = {
            UI.Label {
                text = title, fontSize = 11, fontWeight = "bold", fontColor = INK2,
            },
            valLbl,
            subLbl,
        },
    }
    return card, valLbl, subLbl
end

---@param parentRoot Panel
---@param opts? { onOpenChange?: fun(open: boolean), onOpenRenovation?: fun(), onStartBusiness?: fun() }
function LedgerUI.Build(parentRoot, opts)
    if built_ then
        return
    end
    built_ = true
    onOpenChange_ = opts and opts.onOpenChange or nil
    onOpenRenovation_ = opts and opts.onOpenRenovation or nil
    onStartBusiness_ = opts and opts.onStartBusiness or nil

    local c1, v1, s1 = MakeKpiCard("累计营业", { 255, 240, 200, 255 })
    local c2, v2, s2 = MakeKpiCard("累计净营收", { 255, 224, 218, 255 })
    local c3, v3, s3 = MakeKpiCard("累计接待顾客", { 218, 248, 226, 255 })
    local c4, v4, s4 = MakeKpiCard("单晚最高营收", { 222, 242, 255, 255 })
    kpiNightsVal_, kpiNightsSub_ = v1, s1
    kpiRevVal_, kpiRevSub_ = v2, s2
    kpiCustVal_, kpiCustSub_ = v3, s3
    kpiBestVal_, kpiBestSub_ = v4, s4

    forecastTitle_ = UI.Label {
        text = "第 1 晚预计客流：固定 8 位顾客 · 每晚限时 30:00",
        fontSize = 13.5, fontWeight = "bold", fontColor = INK,
    }
    forecastDetail_ = UI.Label {
        text = "基础 8 位 + 装修总增客 +0 位",
        fontSize = 11, fontWeight = "bold", fontColor = INK2, whiteSpace = "normal",
    }

    recordListBox_ = UI.Panel {
        width = "100%", flexDirection = "column", gap = 9,
        paddingRight = 6, paddingBottom = 8,
    }

    local closeBtn = UI.Button {
        text = "× 关闭", height = 34, paddingHorizontal = 14,
        fontSize = 13, fontWeight = "bold", borderRadius = 12,
        backgroundColor = PAPER, hoverBackgroundColor = SUNNY,
        pressedBackgroundColor = SUNNY_DEEP, textColor = INK,
        borderWidth = 2.4, borderColor = INK,
        onClick = function()
            LedgerUI.Close()
        end,
    }

    local gotoRenoBtn = UI.Button {
        text = "去装修增客", height = 34, paddingHorizontal = 14,
        fontSize = 12.5, fontWeight = "bold", borderRadius = 12,
        backgroundColor = PINK, hoverBackgroundColor = PINK_DEEP,
        pressedBackgroundColor = PINK_DEEP, textColor = INK,
        borderWidth = 2.4, borderColor = INK, flexShrink = 0,
        onClick = function()
            LedgerUI.Close()
            if onOpenRenovation_ ~= nil then
                onOpenRenovation_()
            end
        end,
    }

    local modal = UI.Panel {
        width = 860, maxWidth = "93%", height = 530, maxHeight = "90%",
        flexDirection = "column",
        backgroundColor = PAPER2, borderRadius = 24,
        borderWidth = 3.5, borderColor = INK,
        overflow = "hidden", pointerEvents = "auto",
        boxShadow = AnimeUI.stickerShadow(6, 8, 160),
        children = {
            -- 顶部复古焦糖红账本书脊栏
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center",
                justifyContent = "space-between",
                paddingHorizontal = 20, paddingVertical = 12,
                backgroundColor = HEADER_BG,
                borderBottomWidth = 3, borderColor = INK,
                children = {
                    UI.Panel {
                        flexDirection = "column", gap = 2,
                        children = {
                            UI.Label {
                                text = "店长营业账本 · 夜宵经营实录",
                                fontSize = 19, fontWeight = "bold", fontColor = GOLD_TEXT,
                                textStroke = { width = 2, color = INK },
                            },
                            UI.Label {
                                text = "完整记录每晚营收、顾客接待与口碑表现 · 装修叠楼可解锁更多每晚客流",
                                fontSize = 11.2, fontColor = { 255, 236, 214, 230 },
                            },
                        },
                    },
                    closeBtn,
                },
            },
            -- 内容主体区
            UI.Panel {
                width = "100%", flexGrow = 1, flexBasis = 0,
                flexDirection = "column", gap = 10,
                paddingHorizontal = 18, paddingVertical = 12,
                children = {
                    -- 4 枚累计经营 KPI 卡
                    UI.Panel {
                        width = "100%", flexDirection = "row", gap = 10, flexShrink = 0,
                        children = { c1, c2, c3, c4 },
                    },
                    -- 下一晚客流预报条（联动装修扩容）
                    UI.Panel {
                        width = "100%", flexDirection = "row", alignItems = "center",
                        justifyContent = "space-between", gap = 12, flexShrink = 0,
                        paddingHorizontal = 14, paddingVertical = 9,
                        backgroundColor = { 255, 246, 210, 255 }, borderRadius = 14,
                        borderWidth = 2.4, borderColor = INK,
                        children = {
                            UI.Panel {
                                flexGrow = 1, flexShrink = 1, flexDirection = "column", gap = 2,
                                children = { forecastTitle_, forecastDetail_ },
                            },
                            gotoRenoBtn,
                        },
                    },
                    -- 每晚账单明细区标题
                    UI.Panel {
                        width = "100%", flexDirection = "row", alignItems = "center",
                        justifyContent = "space-between", flexShrink = 0,
                        children = {
                            UI.Label {
                                text = "每晚营业流水账（最新在最前）",
                                fontSize = 13, fontWeight = "bold", fontColor = INK,
                            },
                            UI.Label {
                                text = "每晚限时 30 分钟 · 接待完固定客流或到点自动入账",
                                fontSize = 11, fontColor = INK3,
                            },
                        },
                    },
                    -- 可滚动账单列表
                    UI.ScrollView {
                        width = "100%", flexGrow = 1, flexBasis = 0,
                        scrollY = true, showScrollbar = true, bounces = true,
                        children = { recordListBox_ },
                    },
                },
            },
        },
    }

    overlay_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 24, 14, 12, 170 },
        pointerEvents = "auto", visible = false,
        children = { modal },
    }
    parentRoot:AddChild(overlay_)

    ShopEconomy.OnChange(function()
        if isOpen_ then
            RefreshUI()
        end
    end)
    RenovationState.OnChange(function()
        if isOpen_ then
            RefreshUI()
        end
    end)
    RefreshUI()
    print("[LedgerUI] Q 版复古手账风「店长营业账本」弹窗已挂载")
end

function LedgerUI.Open()
    if not built_ or overlay_ == nil then
        return
    end
    isOpen_ = true
    RefreshUI()
    overlay_:SetVisible(true)
    if onOpenChange_ ~= nil then
        onOpenChange_(true)
    end
end

function LedgerUI.Close()
    if not isOpen_ then
        return
    end
    isOpen_ = false
    if overlay_ ~= nil then
        overlay_:SetVisible(false)
    end
    if onOpenChange_ ~= nil then
        onOpenChange_(false)
    end
end

---@return boolean
function LedgerUI.IsOpen()
    return isOpen_
end

return LedgerUI
