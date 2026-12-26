-- Game/LedgerUI.lua
-- 复古对开手账风「店长营业账本」弹窗（与烧烤酒馆暖木 × 奶油纸 × 绯红 × 琥珀金视觉完全统一）：
--   · 横屏左右对开手账结构，彻底告别头重脚轻：
--       - 左栏（31%）：累计净营收核心大卡 + 接待/好评精炼指标 + 下一晚客流与解锁里程碑卡（直达装修）；
--       - 右栏（69%）：宽阔饱满的「每晚营业流水账」主账页，一屏从容浏览多晚完整账单，未开张时完整呈现扉页与「立即开始营业」。
local UI = require("urhox-libs/UI")
local AnimeUI = require("Game.AnimeUI")
local ShopEconomy = require("Game.ShopEconomy")
local RenovationState = require("Game.RenovationState")
local StaffState = require("Game.StaffState")
local C = AnimeUI.C

local LedgerUI = {}

-- 统一烧烤酒馆复古暖木手账色系（柔和耐看、零刺眼撞色）
local PAPER      = { C.paper[1], C.paper[2], C.paper[3], 255 }        -- #FFFBF0 亮奶油纸
local PAPER2     = { C.paper2[1], C.paper2[2], C.paper2[3], 255 }     -- #F7EED8 暖手账纸
local PAPER_WARM = { 253, 241, 212, 255 }                              -- 浅琥珀羊皮底
local PAPER_MUTE = { 244, 232, 208, 255 }                              -- 次级轻茶底
local LINE_SOFT  = { 188, 152, 114, 210 }                              -- 温柔手账细线
local INK        = { 72, 38, 22, 255 }                                 -- 焦糖深棕墨色
local INK2       = { 118, 76, 50, 255 }
local INK3       = { 156, 116, 86, 255 }
local WHITE      = { 255, 255, 255, 255 }
local CORAL      = { 236, 88, 86, 255 }
local CORAL_DEEP = { 198, 52, 58, 255 }
local SUNNY      = { 248, 200, 84, 255 }
local SUNNY_DEEP = { 206, 132, 28, 255 }
local GREEN_DEEP = { 56, 148, 86, 255 }
local SKY_DEEP   = { 66, 132, 184, 255 }
local HEADER_BG  = { 104, 26, 34, 255 }                                -- 与装修设计馆同源复古酒红
local GOLD_ACC   = { 252, 206, 102, 255 }
local GOLD_TEXT  = { 255, 240, 198, 255 }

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
local headerCoinsLbl_
---@type Label|nil
local headerNightLbl_
---@type Label|nil
local kpiRevVal_
---@type Label|nil
local kpiRevSub_
---@type Label|nil
local kpiBestLine_
---@type Label|nil
local kpiCustVal_
---@type Label|nil
local kpiCustSub_
---@type Label|nil
local kpiNightsVal_
---@type Label|nil
local kpiNightsSub_
---@type Label|nil
local forecastQuotaLbl_
---@type Label|nil
local forecastBreakdownLbl_
---@type Label|nil
local milestoneLbl_
---@type Label|nil
local listCountLbl_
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
        return { 208, 120, 44, 255 }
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
        "接待 %d/%d 位 · 完美串 %d/%d · 出酒 %d 杯 · 用时 %s · %dF(魅力%d)",
        rec.served, rec.quota, rec.perfectSkewers, rec.totalSkewers,
        rec.drinksServed, FormatDuration(rec.durationSec), rec.floors, rec.charm
    )
    local rightSub = (rec.loss > 0)
        and string.format("损耗 -¥%d · %s", rec.loss, repStr)
        or ("零损耗 · " .. repStr)

    return UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center", gap = 11,
        paddingHorizontal = 13, paddingVertical = 10,
        backgroundColor = PAPER, borderRadius = 13,
        borderWidth = 1.8, borderColor = LINE_SOFT,
        boxShadow = AnimeUI.hardShadow(1, 2, 48),
        children = {
            -- 左侧复古评级圆章
            UI.Panel {
                width = 42, height = 42, borderRadius = 21,
                backgroundColor = badgeCol, borderWidth = 2.0, borderColor = INK,
                justifyContent = "center", alignItems = "center", flexShrink = 0,
                children = {
                    UI.Label {
                        text = rec.rating, fontSize = 18, fontWeight = "bold",
                        fontColor = WHITE,
                        textStroke = { width = 1.5, color = INK },
                        pointerEvents = "none",
                    },
                },
            },
            -- 中间详单
            UI.Panel {
                flexGrow = 1, flexShrink = 1, flexDirection = "column", gap = 3,
                children = {
                    UI.Panel {
                        width = "100%", flexDirection = "row", alignItems = "center", gap = 7,
                        children = {
                            UI.Label {
                                text = string.format("第 %d 晚 · %s", rec.night, rec.ratingText),
                                fontSize = 13.5, fontWeight = "bold", fontColor = INK,
                            },
                            UI.Panel {
                                paddingHorizontal = 7, paddingVertical = 1.5, borderRadius = 7,
                                backgroundColor = reasonCol,
                                children = {
                                    UI.Label {
                                        text = reasonTxt, fontSize = 9.8, fontWeight = "bold",
                                        fontColor = WHITE, pointerEvents = "none",
                                    },
                                },
                            },
                        },
                    },
                    UI.Label {
                        text = subLine, fontSize = 10.8, fontColor = INK2,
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
                        fontSize = 17, fontWeight = "bold", fontColor = CORAL_DEEP,
                    },
                    UI.Label {
                        text = rightSub, fontSize = 10, fontWeight = "bold", fontColor = INK3,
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
    local coins = ShopEconomy.GetCoins()
    local bd = RenovationState.GetCustomerBreakdown()
    local charm = RenovationState.GetCharmScore()
    local bonusPct = math.floor(RenovationState.GetBonusRate() * 100 + 0.5)

    -- 顶栏胶囊
    if headerNightLbl_ ~= nil then
        headerNightLbl_:SetText(string.format("第 %d 晚 · 魅力 %d · 收益 +%d%%", curNight, charm, bonusPct))
    end
    if headerCoinsLbl_ ~= nil then
        headerCoinsLbl_:SetText(string.format("¥%d", coins))
    end

    -- 左栏：累计核心数据
    if kpiRevVal_ ~= nil then
        kpiRevVal_:SetText(string.format("¥%d", sum.totalRevenue))
    end
    if kpiRevSub_ ~= nil then
        kpiRevSub_:SetText(string.format("晚均 ¥%d · 已营 %d 晚", sum.avgRevenue, sum.totalNights))
    end
    if kpiBestLine_ ~= nil then
        kpiBestLine_:SetText(sum.bestRevenue > 0
            and string.format("单晚最佳：¥%d（第 %d 晚）", sum.bestRevenue, sum.bestNight)
            or "单晚最佳：暂未刷新纪录")
    end
    if kpiCustVal_ ~= nil then
        kpiCustVal_:SetText(string.format("%d 位", sum.totalServed))
    end
    if kpiCustSub_ ~= nil then
        local ratePct = (sum.totalQuota > 0) and math.floor(sum.totalServed * 100 / sum.totalQuota + 0.5) or 0
        kpiCustSub_:SetText(sum.totalQuota > 0 and string.format("达成率 %d%%", ratePct) or "静候首批夜客")
    end
    if kpiNightsVal_ ~= nil then
        kpiNightsVal_:SetText(string.format("%d 次", sum.sCount))
    end
    if kpiNightsSub_ ~= nil then
        kpiNightsSub_:SetText(string.format("累计 %d 晚经营", sum.totalNights))
    end

    -- 左栏：下晚客流与下一解锁里程碑
    if forecastQuotaLbl_ ~= nil then
        forecastQuotaLbl_:SetText(string.format("第 %d 晚固定 %d 位夜客", curNight, bd.total))
    end
    if forecastBreakdownLbl_ ~= nil then
        local parts = { string.format("基础%d", bd.base) }
        if bd.outdoor > 0 then parts[#parts + 1] = string.format("庭院+%d", bd.outdoor) end
        if bd.floors > 0 then parts[#parts + 1] = string.format("叠楼+%d", bd.floors) end
        if bd.wholeStyles > 0 then parts[#parts + 1] = string.format("整栋+%d", bd.wholeStyles) end
        if bd.themes > 0 then parts[#parts + 1] = string.format("主题+%d", bd.themes) end
        if bd.furniture > 0 then parts[#parts + 1] = string.format("家具+%d", bd.furniture) end
        if bd.bonus == 0 then
            parts[#parts + 1] = "装修+0（可扩容）"
        end
        forecastBreakdownLbl_:SetText(table.concat(parts, " · "))
    end
    if milestoneLbl_ ~= nil then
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
        if bestN ~= nil and #mergedNames > 0 then
            local doneN = RenovationState.GetCompletedNights()
            local preview = table.concat(mergedNames, "、", 1, math.min(2, #mergedNames))
            milestoneLbl_:SetText(string.format("再营 %d 晚解锁：%s", math.max(1, bestN - doneN), preview))
        else
            milestoneLbl_:SetText("全部晚数里程碑均已达成！")
        end
    end

    -- 右栏主视图：每晚营业流水明细（占 69% 宽阔核心账页）
    local records = ShopEconomy.GetNightRecords()
    if listCountLbl_ ~= nil then
        listCountLbl_:SetText(#records > 0
            and string.format("共 %d 笔实录 · 最新在前", #records)
            or "每晚 30:00 · 打烊自动记账")
    end
    if recordListBox_ ~= nil then
        recordListBox_:ClearChildren()
        if #records == 0 then
            recordListBox_:AddChild(UI.Panel {
                width = "100%", paddingHorizontal = 28, paddingVertical = 44,
                flexDirection = "column", alignItems = "center", justifyContent = "center", gap = 12,
                backgroundColor = PAPER, borderRadius = 16,
                borderWidth = 1.8, borderColor = LINE_SOFT,
                children = {
                    UI.Panel {
                        paddingHorizontal = 12, paddingVertical = 4, borderRadius = 10,
                        backgroundColor = PAPER_WARM, borderWidth = 1.4, borderColor = LINE_SOFT,
                        children = {
                            UI.Label {
                                text = string.format("第 %d 晚 · 待开张扉页", curNight),
                                fontSize = 11.5, fontWeight = "bold", fontColor = SUNNY_DEEP,
                            },
                        },
                    },
                    UI.Label {
                        text = "账本还是崭新空白页哦~",
                        fontSize = 19, fontWeight = "bold", fontColor = INK,
                    },
                    UI.Label {
                        text = string.format(
                            "今晚预计迎来 %d 位夜客（限时 30 分钟）。\n完成接待或到点打烊后，每晚净营收、评级印章与出餐表现都会自动记录在这里！",
                            bd.total
                        ),
                        fontSize = 12.2, fontColor = INK2, textAlign = "center",
                        whiteSpace = "normal", lineHeight = 1.5,
                    },
                    UI.Button {
                        text = string.format("立即开始第 %d 晚营业", curNight),
                        height = 40, paddingHorizontal = 26,
                        fontSize = 14.5, fontWeight = "bold", borderRadius = 14,
                        backgroundColor = CORAL, hoverBackgroundColor = CORAL_DEEP,
                        pressedBackgroundColor = CORAL_DEEP, textColor = WHITE,
                        borderWidth = 2.4, borderColor = INK, marginTop = 6,
                        boxShadow = AnimeUI.hardShadow(2, 3, 95),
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

    -- 顶栏精简控件（与装修馆同源复古酒红金边，省出更多纵向空间给核心账页）
    headerNightLbl_ = UI.Label {
        text = "第 1 晚 · 魅力 45 · 收益 +0%",
        fontSize = 11, fontWeight = "bold", fontColor = INK,
    }
    headerCoinsLbl_ = UI.Label {
        text = "¥180", fontSize = 13.5, fontWeight = "bold", fontColor = GOLD_ACC,
    }

    local closeBtn = UI.Button {
        text = "关闭", height = 30, paddingHorizontal = 13,
        fontSize = 12.2, fontWeight = "bold", borderRadius = 10,
        backgroundColor = PAPER, hoverBackgroundColor = CORAL,
        pressedBackgroundColor = CORAL_DEEP, textColor = INK,
        borderWidth = 2.0, borderColor = INK,
        onClick = function()
            LedgerUI.Close()
        end,
    }

    local headerBar = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center",
        justifyContent = "space-between", flexShrink = 0,
        paddingHorizontal = 16, paddingVertical = 9,
        backgroundColor = HEADER_BG, borderRadius = 14,
        borderWidth = 2.4, borderColor = INK,
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 9,
                children = {
                    UI.Panel {
                        paddingHorizontal = 8, paddingVertical = 3, borderRadius = 8,
                        backgroundColor = GOLD_ACC, borderWidth = 1.8, borderColor = INK,
                        children = {
                            UI.Label { text = "账本", fontSize = 11.5, fontWeight = "bold", fontColor = INK },
                        },
                    },
                    UI.Label {
                        text = "烧烤酒馆 · 店长营业账本",
                        fontSize = 17.5, fontWeight = "bold", fontColor = GOLD_TEXT,
                    },
                    UI.Panel {
                        paddingHorizontal = 9, paddingVertical = 3, borderRadius = 9,
                        backgroundColor = PAPER, borderWidth = 1.5, borderColor = INK,
                        children = { headerNightLbl_ },
                    },
                },
            },
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 8,
                children = {
                    UI.Panel {
                        paddingHorizontal = 11, paddingVertical = 4, borderRadius = 10,
                        backgroundColor = { 54, 14, 22, 255 },
                        borderWidth = 1.8, borderColor = GOLD_ACC,
                        children = { headerCoinsLbl_ },
                    },
                    closeBtn,
                },
            },
        },
    }

    -- ===== 左栏（31%）：经营总览 + 下晚客流与成长里程碑（克制统一手账暖木色，绝不喧宾夺主） =====
    kpiRevVal_ = UI.Label { text = "¥0", fontSize = 24, fontWeight = "bold", fontColor = CORAL_DEEP }
    kpiRevSub_ = UI.Label { text = "晚均 ¥0 · 已营 0 晚", fontSize = 10.8, fontWeight = "bold", fontColor = INK2 }
    kpiBestLine_ = UI.Label { text = "单晚最佳：暂未刷新纪录", fontSize = 10.2, fontColor = INK3 }

    local mainRevCard = UI.Panel {
        width = "100%", flexDirection = "column", gap = 2,
        paddingHorizontal = 12, paddingVertical = 8,
        backgroundColor = PAPER_WARM, borderRadius = 13,
        borderWidth = 2.0, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(2, 2, 65),
        children = {
            UI.Label { text = "累计净营收", fontSize = 11, fontWeight = "bold", fontColor = INK2 },
            kpiRevVal_,
            kpiRevSub_,
            UI.Panel { width = "100%", height = 1, backgroundColor = LINE_SOFT, marginVertical = 2 },
            kpiBestLine_,
        },
    }

    kpiCustVal_ = UI.Label { text = "0 位", fontSize = 16, fontWeight = "bold", fontColor = INK }
    kpiCustSub_ = UI.Label { text = "静候首批夜客", fontSize = 9.8, fontColor = INK3 }
    kpiNightsVal_ = UI.Label { text = "0 次", fontSize = 16, fontWeight = "bold", fontColor = SUNNY_DEEP }
    kpiNightsSub_ = UI.Label { text = "累计 0 晚经营", fontSize = 9.8, fontColor = INK3 }

    local miniStatsRow = UI.Panel {
        width = "100%", flexDirection = "row", gap = 8,
        children = {
            UI.Panel {
                flexGrow = 1, flexBasis = 0, flexDirection = "column", gap = 2,
                paddingHorizontal = 10, paddingVertical = 8,
                backgroundColor = PAPER, borderRadius = 11,
                borderWidth = 1.6, borderColor = LINE_SOFT,
                children = {
                    UI.Label { text = "累计接待", fontSize = 10.2, fontWeight = "bold", fontColor = INK2 },
                    kpiCustVal_,
                    kpiCustSub_,
                },
            },
            UI.Panel {
                flexGrow = 1, flexBasis = 0, flexDirection = "column", gap = 2,
                paddingHorizontal = 10, paddingVertical = 8,
                backgroundColor = PAPER, borderRadius = 11,
                borderWidth = 1.6, borderColor = LINE_SOFT,
                children = {
                    UI.Label { text = "S级好评", fontSize = 10.2, fontWeight = "bold", fontColor = INK2 },
                    kpiNightsVal_,
                    kpiNightsSub_,
                },
            },
        },
    }

    forecastQuotaLbl_ = UI.Label {
        text = "第 1 晚固定 8 位夜客", fontSize = 13, fontWeight = "bold", fontColor = INK,
    }
    forecastBreakdownLbl_ = UI.Label {
        text = "基础8 · 装修+0（可扩容）", fontSize = 10.2, fontColor = INK2, whiteSpace = "normal",
    }
    milestoneLbl_ = UI.Label {
        text = "再营 1 晚解锁：西侧庭院雨伞雅座",
        fontSize = 10.2, fontWeight = "bold", fontColor = { 142, 74, 34, 255 },
        whiteSpace = "normal",
    }

    local gotoRenoBtn = UI.Button {
        text = "前往装修增客 →", width = "100%", height = 30,
        fontSize = 12, fontWeight = "bold", borderRadius = 10,
        backgroundColor = SUNNY, hoverBackgroundColor = SUNNY_DEEP,
        pressedBackgroundColor = SUNNY_DEEP, textColor = INK,
        borderWidth = 2.0, borderColor = INK,
        onClick = function()
            LedgerUI.Close()
            if onOpenRenovation_ ~= nil then
                onOpenRenovation_()
            end
        end,
    }

    local forecastCard = UI.Panel {
        width = "100%", flexGrow = 1, flexBasis = 0,
        flexDirection = "column", justifyContent = "space-between",
        paddingHorizontal = 12, paddingVertical = 8, gap = 4,
        backgroundColor = PAPER, borderRadius = 13,
        borderWidth = 1.8, borderColor = LINE_SOFT,
        children = {
            UI.Panel {
                width = "100%", flexDirection = "column", gap = 3,
                children = {
                    UI.Label { text = "下晚客流与解锁预告", fontSize = 10.5, fontWeight = "bold", fontColor = INK3 },
                    forecastQuotaLbl_,
                    forecastBreakdownLbl_,
                    UI.Panel {
                        width = "100%", paddingHorizontal = 8, paddingVertical = 4,
                        marginTop = 1, borderRadius = 8,
                        backgroundColor = PAPER_MUTE,
                        children = { milestoneLbl_ },
                    },
                },
            },
            gotoRenoBtn,
        },
    }

    local leftSummaryCol = UI.Panel {
        width = 272, height = "100%", flexShrink = 0,
        flexDirection = "column", gap = 7,
        children = { mainRevCard, miniStatsRow, forecastCard },
    }

    -- ===== 右栏（69%）：核心主角「每晚营业流水账」大画幅账页 =====
    listCountLbl_ = UI.Label {
        text = "每晚 30:00 · 打烊自动记账", fontSize = 10.8, fontColor = INK3,
    }
    recordListBox_ = UI.Panel {
        width = "100%", flexDirection = "column", gap = 8,
        paddingRight = 6, paddingBottom = 6,
    }

    local rightRecordsCol = UI.Panel {
        flexGrow = 1, flexShrink = 1, flexBasis = 0, height = "100%",
        flexDirection = "column", gap = 8,
        paddingHorizontal = 13, paddingVertical = 11,
        backgroundColor = PAPER_MUTE, borderRadius = 15,
        borderWidth = 2.0, borderColor = LINE_SOFT,
        children = {
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center",
                justifyContent = "space-between", flexShrink = 0,
                paddingBottom = 6,
                borderBottomWidth = 1.5, borderColor = LINE_SOFT,
                children = {
                    UI.Label {
                        text = "每晚营业流水账",
                        fontSize = 14.5, fontWeight = "bold", fontColor = INK,
                    },
                    listCountLbl_,
                },
            },
            UI.ScrollView {
                width = "100%", flexGrow = 1, flexBasis = 0,
                scrollY = true, showScrollbar = true, bounces = true,
                children = { recordListBox_ },
            },
        },
    }

    -- 弹窗总框架（与装修设计馆同款温暖奶油外框与尺寸比例，手机横屏全览零裁切）
    local modal = UI.Panel {
        width = 910, maxWidth = "94%", height = 508, maxHeight = "89%",
        flexDirection = "column", gap = 10, padding = 13,
        backgroundColor = PAPER2, borderRadius = 21,
        borderWidth = 3.2, borderColor = INK,
        overflow = "hidden", pointerEvents = "auto",
        boxShadow = AnimeUI.stickerShadow(6, 8, 165),
        children = {
            headerBar,
            UI.Panel {
                width = "100%", flexGrow = 1, flexBasis = 0,
                flexDirection = "row", gap = 11,
                children = { leftSummaryCol, rightRecordsCol },
            },
        },
    }

    overlay_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 18, 12, 22, 165 },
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
    print("[LedgerUI] 左右对开复古手账风「店长营业账本」弹窗已挂载")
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
