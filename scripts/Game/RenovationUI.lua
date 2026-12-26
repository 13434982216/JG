-- Game/RenovationUI.lua
-- 双栏画册风（Lookbook）「店铺装修设计馆」弹窗：
--   · 全部 12 项装修（4 个楼层叠建 / 4 套硬装风格 / 4 套软装设施）均配备 100% 真实 3D 实景参考图；
--   · 顶部复古酒红金边招牌横幅 + 三个糖果色经营增益徽章（楼层 / 魅力 / 收益加成）+ 钱包与关闭键；
--   · 左栏：2×2 精致 16:9 实景缩略图画册卡片（无需滚动一屏尽览，点击任意项即在右侧放大精览）；
--   · 右栏：「实景效果图 · 详情与施工」专属大画框预览区（336×189 大图、卖点增益、3 色材质色票、
--     一键施工购买 + 一键「前往该层实景参观」直达体验）。
local UI = require("urhox-libs/UI")
local AnimeUI = require("Game.AnimeUI")
local ShopEconomy = require("Game.ShopEconomy")
local RenovationState = require("Game.RenovationState")
local BuildingManager = require("Game.BuildingManager")
local Player = require("Game.Player")
local C = AnimeUI.C

local RenovationUI = {}

-- 统一漫画画册配色体系
local PAPER      = { C.paper[1], C.paper[2], C.paper[3], 255 }
local PAPER2     = { C.paper2[1], C.paper2[2], C.paper2[3], 255 }
local PAPER3     = { C.paper3[1], C.paper3[2], C.paper3[3], 255 }
local INK        = { C.ink[1], C.ink[2], C.ink[3], 255 }
local INK2       = { C.ink2[1], C.ink2[2], C.ink2[3], 255 }
local INK3       = { C.ink3[1], C.ink3[2], C.ink3[3], 255 }
local WHITE      = { 255, 255, 255, 255 }
local CORAL      = { C.coral[1], C.coral[2], C.coral[3], 255 }
local CORAL_DEEP = { C.coralDeep[1], C.coralDeep[2], C.coralDeep[3], 255 }
local SUNNY      = { C.sunny[1], C.sunny[2], C.sunny[3], 255 }
local SUNNY_DEEP = { C.sunnyDeep[1], C.sunnyDeep[2], C.sunnyDeep[3], 255 }
local GREEN      = { C.green[1], C.green[2], C.green[3], 255 }
local GREEN_DEEP = { C.greenDeep[1], C.greenDeep[2], C.greenDeep[3], 255 }
local SKY        = { C.sky[1], C.sky[2], C.sky[3], 255 }
local SKY_DEEP   = { C.skyDeep[1], C.skyDeep[2], C.skyDeep[3], 255 }

-- 复古酒红金边招牌主题强调色（呼应门店 3D 招牌配色）
local HEADER_BG   = { 104, 24, 34, 255 }
local GOLD_ACCENT = { 252, 206, 102, 255 }
local CARD_SEL_BG = { 255, 244, 218, 255 }
local MUTED_BADGE = { 118, 112, 132, 255 }

---@class GalleryCardRef
---@field root Panel
---@field imgBox Panel
---@field statusBadge Panel
---@field statusText Label
---@field tagBadge Panel
---@field tagText Label
---@field titleLabel Label
---@field priceLabel Label

local built_ = false
local isOpen_ = false
---@type "floors"|"whole"|"outdoor"|"themes"|"furniture"
local activeTab_ = "floors"
local targetFloor_ = 2          -- 硬装/软装当前选中的目标楼层
local selectedIndex_ = 3        -- 当前在右侧大画框聚焦预览的卡片序号（1..4）

---@type (fun(open: boolean))|nil
local onOpenChange_
---@type (fun(floor: integer))|nil
local onVisitFloor_
---@type (fun())|nil
local onShowHome_
---@type SoundSource|nil
local dingSrc_

---@type Panel|nil
local overlay_
---@type Label|nil
local statFloorsLabel_
---@type Label|nil
local statCharmLabel_
---@type Label|nil
local statBonusLabel_
---@type Label|nil
local coinsLabel_
---@type Panel|nil
local toastBox_
---@type Label|nil
local toastLabel_
local toastTimer_ = 0.0

---@type table<string, Button>
local tabBtns_ = {}
---@type Panel|nil
local floorSelectorBar_
---@type table<integer, Button>
local floorSelectorBtns_ = {}
---@type GalleryCardRef[]
local galleryCards_ = {}
---@type Panel|nil
local wholeScopeCard_
---@type Panel|nil
local outdoorScopeCard_
---@type Label|nil
local outdoorProgressBadgeLbl_
---@type Label[]
local outdoorChecklistLbls_ = {}
---@type Label|nil
local swatchFloorLbl_
---@type Label|nil
local swatchWallLbl_
---@type Label|nil
local swatchGlowLbl_

-- 右侧大画框实景预览区控件
---@type Panel|nil
local previewImage_
---@type Label|nil
local previewCaption_
---@type Panel|nil
local previewStatusBadge_
---@type Label|nil
local previewStatusText_
---@type Label|nil
local previewTitle_
---@type Label|nil
local previewBonusChip_
---@type Label|nil
local previewCharmChip_
---@type Label|nil
local previewDesc_
---@type Label|nil
local previewMeta_
---@type Panel|nil
local swatchRow_
---@type Panel|nil
local swatchFloorBox_
---@type Panel|nil
local swatchWallBox_
---@type Panel|nil
local swatchGlowBox_
---@type Button|nil
local primaryActionBtn_
---@type Button|nil
local visitActionBtn_

local function PlayDing()
    if dingSrc_ == nil then
        return
    end
    local snd = cache:GetResource("Sound", "audio/sfx/bell_ding.mp3") --[[@as Sound|nil]]
    if snd ~= nil then
        dingSrc_:Play(snd, 0, 0.60)
    end
end

---@param text string
---@param ok boolean
local function ShowToast(text, ok)
    if toastBox_ == nil or toastLabel_ == nil then
        return
    end
    toastLabel_:SetText(text)
    toastBox_:SetStyle({
        backgroundColor = ok and GREEN_DEEP or CORAL_DEEP,
    })
    toastBox_:SetVisible(true)
    toastTimer_ = 2.6
end

--- 返回当前 Tab 下第 idx 项的统一展示数据（用于同步渲染左侧画册卡与右侧大预览区）
---@param idx integer
---@return { key?: string, floorNum?: integer, title: string, shortTitle: string, desc: string, meta: string, image: string, tag: string, tagColor: integer[], statusText: string, statusColor: integer[], priceText: string, bonusPct: integer, charm: integer, actionText: string, actionBg: integer[], actionFg: integer[], actionEnabled: boolean, canVisitFloor: integer|nil, canShowHome?: boolean, swatchLabels?: string[], swatch?: { floor: integer[], wall: integer[], glow: integer[] } }
local function ResolveItemData(idx)
    local coins = ShopEconomy.GetCoins()
    local builtFloors = RenovationState.GetBuiltFloors()
    local LOCK_COL = { 126, 98, 138, 255 }

    if activeTab_ == "whole" then
        local def = (RenovationState.WHOLE_STYLES[idx] or RenovationState.WHOLE_STYLES[1]) --[[@as WholeStyleDef]]
        local owned = RenovationState.IsWholeStyleOwned(def.key)
        local using = (RenovationState.GetWholeStyle() == def.key)
        local unlocked, doneNights, remainNights = RenovationState.IsUnlockedByNight(def.unlockNights)
        local bonusPct = math.floor(def.bonus * 100 + 0.5)
        local okMoney = coins >= def.cost
        local isPink = (def.key == "sakura_pink")

        local stText, stCol, prText, actText, actBg, actFg, actEn
        if using then
            stText, stCol = "整栋生效中", GREEN_DEEP
            prText = "全楼已焕新"
            actText, actBg, actFg, actEn = "重新同步全楼此风格", GREEN, INK, true
        elseif owned then
            stText, stCol = "已拥有", SKY_DEEP
            prText = "整栋免费切换"
            actText = "一键换装整栋大楼"
            actBg = isPink and { 238, 114, 162, 255 } or GREEN
            actFg = isPink and WHITE or INK
            actEn = true
        elseif not unlocked then
            stText, stCol = string.format("满%d晚锁", def.unlockNights), LOCK_COL
            prText = string.format("营业满 %d 晚解锁（已营%d晚）", def.unlockNights, doneNights)
            actText = string.format("还差 %d 晚营业解锁（%d/%d 晚）", remainNights, doneNights, def.unlockNights)
            actBg, actFg, actEn = PAPER3, INK3, false
        else
            stText, stCol = "整栋可购", isPink and { 236, 96, 150, 255 } or SUNNY_DEEP
            prText = string.format("¥%d · 整栋换装", def.cost)
            actText = string.format("解锁整栋「%s」 (¥%d)", def.short, def.cost)
            actBg = okMoney and (isPink and { 236, 96, 150, 255 } or CORAL) or PAPER3
            actFg = okMoney and WHITE or INK3
            actEn = okMoney
        end
        return {
            key = def.key,
            title = def.name .. "（整栋）",
            shortTitle = def.name,
            desc = def.desc,
            meta = (not owned and not unlocked)
                and string.format("需营业满 %d 晚解锁（当前 %d/%d 晚）· 造价 ¥%d", def.unlockNights, doneNights, def.unlockNights, def.cost)
                or def.scope,
            image = def.image,
            tag = def.short,
            tagColor = { def.badgeColor[1], def.badgeColor[2], def.badgeColor[3], 255 },
            statusText = stText,
            statusColor = stCol,
            priceText = prText,
            bonusPct = bonusPct,
            charm = def.charm,
            actionText = actText,
            actionBg = actBg,
            actionFg = actFg,
            actionEnabled = actEn,
            canVisitFloor = nil,
            canShowHome = true,
            swatchLabels = { "外墙砖", "条纹雨棚", "霓虹光" },
            swatch = { floor = def.swatchBrick, wall = def.swatchAwning, glow = def.swatchNeon },
        }
    elseif activeTab_ == "outdoor" then
        local def = (RenovationState.OUTDOOR_SETS[idx] or RenovationState.OUTDOOR_SETS[1]) --[[@as OutdoorDef]]
        local installed = RenovationState.HasOutdoor(def.key)
        local unlocked, doneNights, remainNights = RenovationState.IsUnlockedByNight(def.unlockNights)
        local bonusPct = math.floor(def.bonus * 100 + 0.5)
        local okMoney = coins >= def.cost

        local stText, stCol, prText, actText, actBg, actFg, actEn
        if installed then
            stText, stCol = "已布置", GREEN_DEEP
            prText = "门前庭院已落成"
            actText, actBg, actFg, actEn = "店外已完成此项装修", PAPER3, INK3, false
        elseif not unlocked then
            stText, stCol = string.format("满%d晚锁", def.unlockNights), LOCK_COL
            prText = string.format("营业满 %d 晚解锁（已营%d晚）", def.unlockNights, doneNights)
            actText = string.format("还差 %d 晚营业解锁（%d/%d 晚）", remainNights, doneNights, def.unlockNights)
            actBg, actFg, actEn = PAPER3, INK3, false
        else
            stText, stCol = "可添置", CORAL_DEEP
            prText = string.format("¥%d · +%d%% 收益", def.cost, bonusPct)
            actText = string.format("立即装修「%s」  (¥%d)", def.tag, def.cost)
            actBg = okMoney and CORAL or PAPER3
            actFg = okMoney and WHITE or INK3
            actEn = okMoney
        end
        return {
            key = def.key,
            title = def.name,
            shortTitle = def.name,
            desc = def.desc,
            meta = (not installed and not unlocked)
                and string.format("需营业满 %d 晚解锁（当前 %d/%d 晚）· 造价 ¥%d", def.unlockNights, doneNights, def.unlockNights, def.cost)
                or def.scope,
            image = def.image,
            tag = def.tag,
            tagColor = { def.badgeColor[1], def.badgeColor[2], def.badgeColor[3], 255 },
            statusText = stText,
            statusColor = stCol,
            priceText = prText,
            bonusPct = bonusPct,
            charm = def.charm,
            actionText = actText,
            actionBg = actBg,
            actionFg = actFg,
            actionEnabled = actEn,
            canVisitFloor = nil,
            canShowHome = true,
        }
    elseif activeTab_ == "floors" then
        local f = math.max(1, math.min(4, idx))
        local def = RenovationState.GetFloorDef(f) --[[@as FloorDef]]
        local isBuilt = (f <= builtFloors)
        local isNext = (f == builtFloors + 1)
        local unlocked, doneNights, remainNights = RenovationState.IsUnlockedByNight(def.unlockNights)
        local bonusPct = math.floor(def.bonus * 100 + 0.5)
        local tk = RenovationState.GetFloorTheme(f)
        local tdef = RenovationState.GetThemeDef(tk)
        local tname = tdef ~= nil and tdef.name or "暖木复古酒馆"

        if isBuilt then
            local extra = (f == 1)
                and "主厅炭火烧烤 · 后厨双槽洗碗"
                or string.format("软装已布置 %d/%d 项", RenovationState.CountFloorFurniture(f), #RenovationState.FURNITURE_SETS)
            return {
                floorNum = f,
                title = def.title,
                shortTitle = def.title,
                desc = def.subtitle,
                meta = string.format("当前硬装：%s  ·  %s", tname, extra),
                image = def.image,
                tag = def.short,
                tagColor = (f == 1) and CORAL_DEEP or ((f == 2) and SUNNY_DEEP or ((f == 3) and SKY_DEEP or GREEN_DEEP)),
                statusText = "已建成",
                statusColor = GREEN_DEEP,
                priceText = string.format("已启用 · +%d%% 收益", bonusPct),
                bonusPct = bonusPct,
                charm = def.charm,
                actionText = string.format("前往 %dF 实景参观", f),
                actionBg = SKY,
                actionFg = INK,
                actionEnabled = true,
                canVisitFloor = nil, -- 主按钮本身就是前往参观
            }
        elseif not unlocked then
            return {
                floorNum = f,
                title = def.title,
                shortTitle = def.title,
                desc = def.subtitle,
                meta = string.format("解锁条件：需完成营业满 %d 晚（当前已营 %d 晚，还差 %d 晚）· 造价 ¥%d",
                    def.unlockNights, doneNights, remainNights, def.cost),
                image = def.image,
                tag = def.short,
                tagColor = LOCK_COL,
                statusText = string.format("满%d晚锁", def.unlockNights),
                statusColor = LOCK_COL,
                priceText = string.format("营业满 %d 晚解锁（已营%d晚）", def.unlockNights, doneNights),
                bonusPct = bonusPct,
                charm = def.charm,
                actionText = string.format("还差 %d 晚营业解锁（%d/%d 晚）", remainNights, doneNights, def.unlockNights),
                actionBg = PAPER3,
                actionFg = INK3,
                actionEnabled = false,
                canVisitFloor = nil,
            }
        elseif isNext then
            local okMoney = coins >= def.cost
            return {
                floorNum = f,
                title = def.title,
                shortTitle = def.title,
                desc = def.subtitle,
                meta = "已满足晚数条件！落成后西侧玻璃楼梯塔与屋顶招牌自动长高一层！",
                image = def.image,
                tag = def.short,
                tagColor = CORAL,
                statusText = "可加盖",
                statusColor = CORAL_DEEP,
                priceText = string.format("造价 ¥%d · +%d%% 收益", def.cost, bonusPct),
                bonusPct = bonusPct,
                charm = def.charm,
                actionText = string.format("立即加盖 %dF  (¥%d)", f, def.cost),
                actionBg = okMoney and CORAL or PAPER3,
                actionFg = okMoney and WHITE or INK3,
                actionEnabled = okMoney,
                canVisitFloor = nil,
            }
        else
            return {
                floorNum = f,
                title = def.title,
                shortTitle = def.title,
                desc = def.subtitle,
                meta = string.format("请先建成 %dF，即可继续向上叠建本层。", f - 1),
                image = def.image,
                tag = def.short,
                tagColor = MUTED_BADGE,
                statusText = "待建下层",
                statusColor = MUTED_BADGE,
                priceText = string.format("造价 ¥%d · 需先建 %dF", def.cost, f - 1),
                bonusPct = bonusPct,
                charm = def.charm,
                actionText = string.format("需先加盖 %dF", f - 1),
                actionBg = PAPER3,
                actionFg = INK3,
                actionEnabled = false,
                canVisitFloor = nil,
            }
        end
    elseif activeTab_ == "themes" then
        local def = (RenovationState.THEMES[idx] or RenovationState.THEMES[1]) --[[@as ThemeDef]]
        local floor = math.max(1, math.min(builtFloors, targetFloor_))
        local owned = RenovationState.IsThemeOwned(def.key)
        local using = (RenovationState.GetFloorTheme(floor) == def.key)
        local unlocked, doneNights, remainNights = RenovationState.IsUnlockedByNight(def.unlockNights)
        local bonusPct = math.floor(def.bonus * 100 + 0.5)
        local okMoney = coins >= def.cost

        local stText, stCol, prText, actText, actBg, actFg, actEn
        if using then
            stText, stCol = string.format("%dF使用中", floor), GREEN_DEEP
            prText = "当前风格"
            actText, actBg, actFg, actEn = string.format("%dF 正在使用此风格", floor), PAPER3, INK3, false
        elseif owned then
            stText, stCol = "已拥有", SKY_DEEP
            prText = "全楼层免费切换"
            actText, actBg, actFg, actEn = string.format("免费应用到 %dF", floor), GREEN, INK, true
        elseif not unlocked then
            stText, stCol = string.format("满%d晚锁", def.unlockNights), LOCK_COL
            prText = string.format("营业满 %d 晚解锁（已营%d晚）", def.unlockNights, doneNights)
            actText = string.format("还差 %d 晚营业解锁（%d/%d 晚）", remainNights, doneNights, def.unlockNights)
            actBg, actFg, actEn = PAPER3, INK3, false
        else
            stText, stCol = "可解锁", SUNNY_DEEP
            prText = string.format("¥%d · 永久解锁", def.cost)
            actText = string.format("购买并应用到 %dF  (¥%d)", floor, def.cost)
            actBg = okMoney and SUNNY or PAPER3
            actFg = okMoney and INK or INK3
            actEn = okMoney
        end
        return {
            key = def.key,
            title = def.name,
            shortTitle = def.name,
            desc = def.desc,
            meta = (not owned and not unlocked)
                and string.format("解锁条件：需完成营业满 %d 晚（当前 %d/%d 晚）· 造价 ¥%d", def.unlockNights, doneNights, def.unlockNights, def.cost)
                or string.format("目标：%dF · 解锁后全楼层免费切换", floor),
            image = def.image,
            tag = string.format("%dF", floor),
            tagColor = HEADER_BG,
            statusText = stText,
            statusColor = stCol,
            priceText = prText,
            bonusPct = bonusPct,
            charm = def.charm,
            actionText = actText,
            actionBg = actBg,
            actionFg = actFg,
            actionEnabled = actEn,
            canVisitFloor = floor,
            swatch = { floor = def.swatchFloor, wall = def.swatchWall, glow = def.swatchGlow },
        }
    else
        local def = (RenovationState.FURNITURE_SETS[idx] or RenovationState.FURNITURE_SETS[1]) --[[@as FurnitureDef]]
        local floor = math.max(2, math.min(builtFloors, targetFloor_ >= 2 and targetFloor_ or 2))
        local installed = RenovationState.HasFurniture(floor, def.key)
        local unlocked, doneNights, remainNights = RenovationState.IsUnlockedByNight(def.unlockNights)
        local bonusPct = math.floor(def.bonus * 100 + 0.5)
        local okMoney = coins >= def.cost

        local stText, stCol, prText, actText, actBg, actFg, actEn
        if installed then
            stText, stCol = "已安装", GREEN_DEEP
            prText = string.format("%dF 实景已落位", floor)
            actText, actBg, actFg, actEn = string.format("%dF 已完成安装", floor), PAPER3, INK3, false
        elseif not unlocked then
            stText, stCol = string.format("满%d晚锁", def.unlockNights), LOCK_COL
            prText = string.format("营业满 %d 晚解锁（已营%d晚）", def.unlockNights, doneNights)
            actText = string.format("还差 %d 晚营业解锁（%d/%d 晚）", remainNights, doneNights, def.unlockNights)
            actBg, actFg, actEn = PAPER3, INK3, false
        else
            stText, stCol = "可布置", CORAL_DEEP
            prText = string.format("¥%d · +%d%% 收益", def.cost, bonusPct)
            actText = string.format("布置到 %dF  (¥%d)", floor, def.cost)
            actBg = okMoney and CORAL or PAPER3
            actFg = okMoney and WHITE or INK3
            actEn = okMoney
        end
        return {
            key = def.key,
            title = def.name,
            shortTitle = def.name,
            desc = def.desc,
            meta = (not installed and not unlocked)
                and string.format("解锁条件：需完成营业满 %d 晚（当前 %d/%d 晚）· 造价 ¥%d", def.unlockNights, doneNights, def.unlockNights, def.cost)
                or string.format("目标：%dF · 施工后立即 3D 落成可参观", floor),
            image = def.image,
            tag = def.tag,
            tagColor = { def.badgeColor[1], def.badgeColor[2], def.badgeColor[3], 255 },
            statusText = stText,
            statusColor = stCol,
            priceText = prText,
            bonusPct = bonusPct,
            charm = def.charm,
            actionText = actText,
            actionBg = actBg,
            actionFg = actFg,
            actionEnabled = actEn,
            canVisitFloor = floor,
        }
    end
end

local function RefreshUI()
    if not built_ then
        return
    end
    local coins = ShopEconomy.GetCoins()
    local builtFloors = RenovationState.GetBuiltFloors()
    local charm = RenovationState.GetCharmScore()
    local bonusPct = math.floor(RenovationState.GetBonusRate() * 100 + 0.5)

    if targetFloor_ > builtFloors then
        targetFloor_ = builtFloors
    end
    if activeTab_ == "furniture" and targetFloor_ < 2 then
        targetFloor_ = 2
    end

    -- 顶部统计与钱包（含已营业晚数与装修带来的每晚固定客流展示）
    local nightQuota = RenovationState.GetNightCustomerQuota()
    local doneNights = RenovationState.GetCompletedNights()
    if statFloorsLabel_ ~= nil then
        statFloorsLabel_:SetText(string.format("已营%d晚 · %d/%d层", doneNights, builtFloors, RenovationState.MAX_FLOORS))
    end
    if statCharmLabel_ ~= nil then
        statCharmLabel_:SetText(string.format("每晚%d客 · 魅力%d", nightQuota, charm))
    end
    if statBonusLabel_ ~= nil then
        statBonusLabel_:SetText(string.format("营业 +%d%%", bonusPct))
    end
    if coinsLabel_ ~= nil then
        coinsLabel_:SetText(string.format("¥%d", coins))
    end

    -- 主分类 Tab 样式
    for _, key in ipairs({ "floors", "whole", "outdoor", "themes", "furniture" }) do
        local btn = tabBtns_[key]
        if btn ~= nil then
            local active = (activeTab_ == key)
            local activeBg = (key == "whole") and { 236, 98, 152, 255 }
                or ((key == "outdoor") and { 230, 122, 38, 255 } or CORAL)
            btn:SetStyle({
                backgroundColor = active and activeBg or WHITE,
                textColor = active and WHITE or INK,
            })
        end
    end

    -- 目标楼层选择条（单层硬装支持 1F~built，软装支持 2F~built，叠楼/整栋/庭院外摆隐藏）
    if floorSelectorBar_ ~= nil then
        floorSelectorBar_:SetVisible(activeTab_ == "themes" or activeTab_ == "furniture")
    end
    for f = 1, RenovationState.MAX_FLOORS do
        local btn = floorSelectorBtns_[f]
        if btn ~= nil then
            local show = (f <= builtFloors) and (activeTab_ == "themes" or (activeTab_ == "furniture" and f >= 2))
            btn:SetVisible(show)
            local sel = (f == targetFloor_)
            btn:SetStyle({
                backgroundColor = sel and SUNNY or PAPER2,
                textColor = INK,
            })
        end
    end

    -- 左侧画册卡片刷新（整栋/庭院外摆页显示 3 张大卡 + 右下角第 4 格说明卡；其余模式显示 2×2 四卡）
    local count = (activeTab_ == "whole") and #RenovationState.WHOLE_STYLES
        or ((activeTab_ == "outdoor") and #RenovationState.OUTDOOR_SETS or 4)
    if selectedIndex_ > count then
        selectedIndex_ = count
    end
    if wholeScopeCard_ ~= nil then
        wholeScopeCard_:SetVisible(activeTab_ == "whole")
    end
    if outdoorScopeCard_ ~= nil then
        outdoorScopeCard_:SetVisible(activeTab_ == "outdoor")
        if activeTab_ == "outdoor" then
            local doneCnt = RenovationState.CountOutdoorInstalled()
            local totalCnt = #RenovationState.OUTDOOR_SETS
            if outdoorProgressBadgeLbl_ ~= nil then
                outdoorProgressBadgeLbl_:SetText(string.format("已布置 %d/%d", doneCnt, totalCnt))
            end
            for oi, od in ipairs(RenovationState.OUTDOOR_SETS) do
                local lbl = outdoorChecklistLbls_[oi]
                if lbl ~= nil then
                    local okDone = RenovationState.HasOutdoor(od.key)
                    lbl:SetText(string.format("%s %s（+%d%% 收益）",
                        okDone and "✓" or "○", od.name, math.floor(od.bonus * 100 + 0.5)))
                    lbl:SetStyle({
                        fontColor = okDone and GREEN_DEEP or INK,
                    })
                end
            end
        end
    end
    for i = 1, 4 do
        local card = galleryCards_[i]
        if card ~= nil then
            if i <= count then
                card.root:SetVisible(true)
                local item = ResolveItemData(i)
                local isSel = (i == selectedIndex_)
                card.root:SetStyle({
                    backgroundColor = isSel and CARD_SEL_BG or WHITE,
                    borderColor = isSel and CORAL_DEEP or INK,
                    borderWidth = isSel and 3.5 or 2.2,
                })
                card.imgBox:SetBackgroundImage(item.image)
                card.statusText:SetText(item.statusText)
                card.statusBadge:SetStyle({ backgroundColor = item.statusColor })
                card.tagText:SetText(item.tag)
                card.tagBadge:SetStyle({ backgroundColor = item.tagColor })
                card.titleLabel:SetText(item.shortTitle)
                card.priceLabel:SetText(item.priceText)
            else
                card.root:SetVisible(false)
            end
        end
    end

    -- 右侧超大实景参考预览区刷新
    local cur = ResolveItemData(selectedIndex_)
    if previewImage_ ~= nil then
        previewImage_:SetBackgroundImage(cur.image)
    end
    if previewCaption_ ~= nil then
        previewCaption_:SetText(activeTab_ == "whole"
            and "整栋 3D 实景参考 · 内外招牌庭院全同步"
            or (activeTab_ == "outdoor"
                and "门前庭院 3D 实景参考 · 装后立即室外落成"
                or (activeTab_ == "floors"
                    and "3D 建筑外观实景参考 · 叠楼后自动生效"
                    or "3D 实景装修参考图 · 装后所见即所得")))
    end
    if previewStatusBadge_ ~= nil and previewStatusText_ ~= nil then
        previewStatusText_:SetText(cur.statusText)
        previewStatusBadge_:SetStyle({ backgroundColor = cur.statusColor })
    end
    if previewTitle_ ~= nil then
        previewTitle_:SetText(cur.title)
    end
    if previewBonusChip_ ~= nil then
        previewBonusChip_:SetText(string.format("营业收益 +%d%%", cur.bonusPct))
    end
    if previewCharmChip_ ~= nil then
        local extraCust = 0
        if activeTab_ == "floors" and (cur.floorNum or 0) > RenovationState.DEFAULT_FLOORS then
            extraCust = RenovationState.CUSTOMERS_PER_EXTRA_FLOOR
        elseif activeTab_ == "whole" and cur.key ~= "classic_red" then
            extraCust = RenovationState.CUSTOMERS_PER_WHOLE_STYLE
        elseif activeTab_ == "outdoor" then
            extraCust = RenovationState.CUSTOMERS_PER_OUTDOOR
        elseif activeTab_ == "themes" and cur.key ~= "warm_wood" then
            extraCust = RenovationState.CUSTOMERS_PER_THEME
        elseif activeTab_ == "furniture" and not (targetFloor_ == 2 and cur.key == "booths") then
            extraCust = RenovationState.CUSTOMERS_PER_FURNITURE
        end
        if extraCust > 0 then
            previewCharmChip_:SetText(string.format("每晚 +%d 客 · 魅力 +%d", extraCust, cur.charm))
        else
            previewCharmChip_:SetText(string.format("店铺魅力 +%d", cur.charm))
        end
    end
    if previewDesc_ ~= nil then
        previewDesc_:SetText(cur.desc)
    end
    if previewMeta_ ~= nil then
        previewMeta_:SetText(cur.meta)
    end

    if swatchRow_ ~= nil then
        if cur.swatch ~= nil then
            swatchRow_:SetVisible(true)
            local lbls = cur.swatchLabels or { "地板色", "墙面色", "氛围灯" }
            local function ContrastText(rgb)
                local lum = rgb[1] * 0.30 + rgb[2] * 0.59 + rgb[3] * 0.11
                return lum > 170 and INK or WHITE
            end
            if swatchFloorLbl_ ~= nil then
                swatchFloorLbl_:SetText(lbls[1] or "地板色")
                swatchFloorLbl_:SetStyle({ fontColor = ContrastText(cur.swatch.floor) })
            end
            if swatchWallLbl_ ~= nil then
                swatchWallLbl_:SetText(lbls[2] or "墙面色")
                swatchWallLbl_:SetStyle({ fontColor = ContrastText(cur.swatch.wall) })
            end
            if swatchGlowLbl_ ~= nil then
                swatchGlowLbl_:SetText(lbls[3] or "氛围灯")
                swatchGlowLbl_:SetStyle({ fontColor = ContrastText(cur.swatch.glow) })
            end
            if swatchFloorBox_ ~= nil then
                swatchFloorBox_:SetStyle({ backgroundColor = { cur.swatch.floor[1], cur.swatch.floor[2], cur.swatch.floor[3], 255 } })
            end
            if swatchWallBox_ ~= nil then
                swatchWallBox_:SetStyle({ backgroundColor = { cur.swatch.wall[1], cur.swatch.wall[2], cur.swatch.wall[3], 255 } })
            end
            if swatchGlowBox_ ~= nil then
                swatchGlowBox_:SetStyle({ backgroundColor = { cur.swatch.glow[1], cur.swatch.glow[2], cur.swatch.glow[3], 255 } })
            end
        else
            swatchRow_:SetVisible(false)
        end
    end

    if primaryActionBtn_ ~= nil then
        primaryActionBtn_:SetText(cur.actionText)
        primaryActionBtn_:SetStyle({
            backgroundColor = cur.actionBg,
            textColor = cur.actionFg,
        })
    end
    if visitActionBtn_ ~= nil then
        if cur.canShowHome then
            visitActionBtn_:SetVisible(true)
            visitActionBtn_:SetText(activeTab_ == "outdoor"
                and "回到全景首页欣赏门前庭院"
                or "回到全景首页欣赏整栋大楼")
        elseif cur.canVisitFloor ~= nil then
            visitActionBtn_:SetVisible(true)
            visitActionBtn_:SetText(string.format("前往 %dF 看实景", cur.canVisitFloor))
        else
            visitActionBtn_:SetVisible(false)
        end
    end
end

--- 执行右侧主行动按钮（加盖楼层 / 整栋换装 / 店外庭院装修 / 前往参观 / 购买并切换硬装 / 布置软装）
local function ExecutePrimaryAction()
    local builtFloors = RenovationState.GetBuiltFloors()
    if activeTab_ == "whole" then
        local def = RenovationState.WHOLE_STYLES[selectedIndex_]
        if def == nil then
            return
        end
        local ok, msg = RenovationState.ApplyWholeStyle(def.key)
        if ok then
            PlayDing()
        end
        ShowToast(msg, ok)
        RefreshUI()
    elseif activeTab_ == "outdoor" then
        local def = RenovationState.OUTDOOR_SETS[selectedIndex_]
        if def == nil then
            return
        end
        local ok, msg = RenovationState.InstallOutdoor(def.key)
        if ok then
            PlayDing()
        end
        ShowToast(msg, ok)
        RefreshUI()
    elseif activeTab_ == "floors" then
        local f = selectedIndex_
        if f <= builtFloors then
            RenovationUI.Close()
            if onVisitFloor_ ~= nil then
                onVisitFloor_(f)
            end
            return
        end
        local ok, msg = RenovationState.BuildNextFloor(f)
        if ok then
            PlayDing()
            targetFloor_ = f
            -- 加盖完自动指向下一个可建层（或留在顶层方便点前往参观）
            selectedIndex_ = f
        end
        ShowToast(msg, ok)
        RefreshUI()
    elseif activeTab_ == "themes" then
        local def = RenovationState.THEMES[selectedIndex_]
        if def == nil then
            return
        end
        local floor = math.max(1, math.min(builtFloors, targetFloor_))
        local ok, msg = RenovationState.ApplyTheme(floor, def.key)
        if ok then
            PlayDing()
        end
        ShowToast(msg, ok)
        RefreshUI()
    else
        local def = RenovationState.FURNITURE_SETS[selectedIndex_]
        if def == nil then
            return
        end
        local floor = math.max(2, math.min(builtFloors, targetFloor_ >= 2 and targetFloor_ or 2))
        local ok, msg = RenovationState.InstallFurniture(floor, def.key)
        if ok then
            PlayDing()
        end
        ShowToast(msg, ok)
        RefreshUI()
    end
end

---@param tab? "floors"|"whole"|"outdoor"|"themes"|"furniture"
function RenovationUI.Open(tab)
    if not built_ then
        return
    end
    if tab == "floors" or tab == "whole" or tab == "outdoor" or tab == "themes" or tab == "furniture" then
        activeTab_ = tab --[[@as "floors"|"whole"|"outdoor"|"themes"|"furniture"]]
    end
    local curF = BuildingManager.GetFloorAtY(Player.GetFeetY())
    local builtFloors = RenovationState.GetBuiltFloors()
    targetFloor_ = math.max(1, math.min(builtFloors, curF))
    if activeTab_ == "floors" then
        selectedIndex_ = math.min(RenovationState.MAX_FLOORS, builtFloors + 1)
    elseif activeTab_ == "whole" then
        selectedIndex_ = 2 -- 默认精选展示「樱花甜梦粉红」整栋主题！
    else
        selectedIndex_ = 1
    end

    isOpen_ = true
    if overlay_ ~= nil then
        overlay_:SetVisible(true)
    end
    RefreshUI()
    if onOpenChange_ ~= nil then
        onOpenChange_(true)
    end
end

function RenovationUI.Close()
    if not built_ or not isOpen_ then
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
function RenovationUI.IsOpen()
    return isOpen_
end

---@param dt number
function RenovationUI.Update(dt)
    if toastTimer_ > 0.0 then
        toastTimer_ = toastTimer_ - dt
        if toastTimer_ <= 0.0 and toastBox_ ~= nil then
            toastBox_:SetVisible(false)
        end
    end
end

--- 创建单张画册实景缩略图卡片（左栏 2×2 之一）
---@param idx integer
---@return Panel
local function CreateGalleryCard(idx)
    local statusText = UI.Label {
        text = "可加盖", fontSize = 10, fontWeight = "bold", fontColor = WHITE,
        pointerEvents = "none",
    }
    local statusBadge = UI.Panel {
        position = "absolute", top = 6, right = 6,
        paddingHorizontal = 7, paddingVertical = 2, borderRadius = 8,
        backgroundColor = CORAL_DEEP,
        borderWidth = 1.5, borderColor = INK,
        pointerEvents = "none",
        children = { statusText },
    }
    local tagText = UI.Label {
        text = "2F", fontSize = 10, fontWeight = "bold", fontColor = WHITE,
        pointerEvents = "none",
    }
    local tagBadge = UI.Panel {
        position = "absolute", top = 6, left = 6,
        paddingHorizontal = 7, paddingVertical = 2, borderRadius = 8,
        backgroundColor = HEADER_BG,
        borderWidth = 1.5, borderColor = GOLD_ACCENT,
        pointerEvents = "none",
        children = { tagText },
    }
    local imgBox = UI.Panel {
        width = "100%", height = 136,
        borderRadius = 10, borderWidth = 2, borderColor = INK,
        backgroundColor = { 28, 24, 42, 255 },
        backgroundImage = "image/renovation/floor_2f.png",
        backgroundFit = "cover",
        overflow = "hidden",
        pointerEvents = "none",
        children = { tagBadge, statusBadge },
    }
    local titleLabel = UI.Label {
        text = "标题", fontSize = 13, fontWeight = "bold", fontColor = INK,
        pointerEvents = "none",
    }
    local priceLabel = UI.Label {
        text = "¥120", fontSize = 11, fontWeight = "bold", fontColor = INK2,
        pointerEvents = "none",
    }

    local root = UI.Panel {
        width = 274, height = 204,
        flexDirection = "column", justifyContent = "space-between",
        padding = 7, gap = 5,
        backgroundColor = WHITE, borderRadius = 14,
        borderWidth = 2.2, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(2, 3, 95),
        onClick = function()
            selectedIndex_ = idx
            RefreshUI()
        end,
        children = {
            imgBox,
            UI.Panel {
                width = "100%", flexDirection = "column", gap = 1,
                paddingHorizontal = 3, pointerEvents = "none",
                children = { titleLabel, priceLabel },
            },
        },
    }

    galleryCards_[idx] = {
        root = root,
        imgBox = imgBox,
        statusBadge = statusBadge,
        statusText = statusText,
        tagBadge = tagBadge,
        tagText = tagText,
        titleLabel = titleLabel,
        priceLabel = priceLabel,
    }
    return root
end

---@param scene Scene
---@param parentRoot Panel
---@param opts { onOpenChange?: fun(open: boolean), onVisitFloor?: fun(floor: integer), onShowHome?: fun() }
function RenovationUI.Build(scene, parentRoot, opts)
    if built_ then
        return
    end
    built_ = true
    opts = opts or {}
    onOpenChange_ = opts.onOpenChange
    onVisitFloor_ = opts.onVisitFloor
    onShowHome_ = opts.onShowHome

    local sndNode = scene:CreateChild("RenovationUISound")
    dingSrc_ = sndNode:CreateComponent("SoundSource") --[[@as SoundSource]]
    dingSrc_.soundType = SOUND_EFFECT

    -- ===== 1. 顶部复古酒红金边杂志招牌横幅 =====
    statFloorsLabel_ = UI.Label { text = "2/4 层", fontSize = 11, fontWeight = "bold", fontColor = INK }
    statCharmLabel_  = UI.Label { text = "魅力 95", fontSize = 11, fontWeight = "bold", fontColor = INK }
    statBonusLabel_  = UI.Label { text = "营业 +11%", fontSize = 11, fontWeight = "bold", fontColor = WHITE }
    coinsLabel_      = UI.Label { text = "¥999999", fontSize = 14, fontWeight = "bold", fontColor = GOLD_ACCENT }

    local headerBar = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center",
        justifyContent = "space-between",
        paddingHorizontal = 16, paddingVertical = 10,
        backgroundColor = HEADER_BG, borderRadius = 15,
        borderWidth = 2.5, borderColor = INK,
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 10,
                children = {
                    UI.Panel {
                        paddingHorizontal = 9, paddingVertical = 4, borderRadius = 9,
                        backgroundColor = GOLD_ACCENT, borderWidth = 2, borderColor = INK,
                        children = {
                            UI.Label { text = "装潢", fontSize = 12, fontWeight = "bold", fontColor = INK },
                        },
                    },
                    UI.Label {
                        text = "店铺装修设计馆", fontSize = 20, fontWeight = "bold",
                        fontColor = { 255, 246, 224, 255 },
                    },
                    UI.Panel {
                        paddingHorizontal = 8, paddingVertical = 3, borderRadius = 9,
                        backgroundColor = PAPER, borderWidth = 1.5, borderColor = INK,
                        children = { statFloorsLabel_ },
                    },
                    UI.Panel {
                        paddingHorizontal = 8, paddingVertical = 3, borderRadius = 9,
                        backgroundColor = SUNNY, borderWidth = 1.5, borderColor = INK,
                        children = { statCharmLabel_ },
                    },
                    UI.Panel {
                        paddingHorizontal = 8, paddingVertical = 3, borderRadius = 9,
                        backgroundColor = GREEN_DEEP, borderWidth = 1.5, borderColor = INK,
                        children = { statBonusLabel_ },
                    },
                },
            },
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 8,
                children = {
                    UI.Panel {
                        paddingHorizontal = 12, paddingVertical = 5, borderRadius = 11,
                        backgroundColor = { 54, 14, 22, 255 },
                        borderWidth = 2, borderColor = GOLD_ACCENT,
                        children = { coinsLabel_ },
                    },
                    UI.Button {
                        text = "关闭", height = 34, paddingHorizontal = 14,
                        fontSize = 13, borderRadius = 11,
                        backgroundColor = PAPER, hoverBackgroundColor = CORAL,
                        pressedBackgroundColor = CORAL_DEEP, textColor = INK,
                        borderWidth = 2, borderColor = INK,
                        onClick = function()
                            RenovationUI.Close()
                        end,
                    },
                },
            },
        },
    }

    -- ===== 2. 二级导航行（左侧 5 大分类 Tab + 右侧目标楼层胶囊选择器） =====
    local tabDefs = {
        { key = "floors", label = "叠建楼层" },
        { key = "whole", label = "整栋风格" },
        { key = "outdoor", label = "庭院外摆" },
        { key = "themes", label = "单层硬装" },
        { key = "furniture", label = "楼层软装" },
    }
    local tabRow = {} ---@type any[]
    for _, td in ipairs(tabDefs) do
        local btn = UI.Button {
            text = td.label, height = 34, paddingHorizontal = 12,
            fontSize = 13, borderRadius = 11,
            backgroundColor = WHITE, hoverBackgroundColor = CORAL,
            pressedBackgroundColor = CORAL_DEEP, textColor = INK,
            borderWidth = 2.2, borderColor = INK,
            onClick = function()
                activeTab_ = td.key
                if td.key == "floors" then
                    selectedIndex_ = math.min(RenovationState.MAX_FLOORS, RenovationState.GetBuiltFloors() + 1)
                elseif td.key == "whole" then
                    selectedIndex_ = 2
                else
                    selectedIndex_ = 1
                end
                RefreshUI()
            end,
        }
        tabBtns_[td.key] = btn
        tabRow[#tabRow + 1] = btn
    end

    local fSelChildren = {
        UI.Label { text = "目标楼层：", fontSize = 12, fontWeight = "bold", fontColor = INK2 },
    } ---@type any[]
    for f = 1, RenovationState.MAX_FLOORS do
        local fBtn = UI.Button {
            text = string.format("%dF", f), height = 30, paddingHorizontal = 12,
            fontSize = 12, borderRadius = 9,
            backgroundColor = PAPER2, hoverBackgroundColor = SUNNY,
            pressedBackgroundColor = SUNNY_DEEP, textColor = INK,
            borderWidth = 2, borderColor = INK,
            onClick = function()
                targetFloor_ = f
                RefreshUI()
            end,
        }
        floorSelectorBtns_[f] = fBtn
        fSelChildren[#fSelChildren + 1] = fBtn
    end
    floorSelectorBar_ = UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 6,
        paddingHorizontal = 10, paddingVertical = 3, borderRadius = 11,
        backgroundColor = PAPER2, borderWidth = 2, borderColor = { C.ink[1], C.ink[2], C.ink[3], 65 },
        visible = false,
        children = fSelChildren,
    }

    local navRow = UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center",
        justifyContent = "space-between",
        children = {
            UI.Panel { flexDirection = "row", alignItems = "center", gap = 6, children = tabRow },
            floorSelectorBar_,
        },
    }

    -- ===== 3. 左栏：2×2 实景参考图画册网格（整栋风格页 3 张整栋卡 + 右下角第 4 格「整栋覆盖亮点卡」） =====
    local scopePills = {
        "1F~4F 外墙与雪檐", "糖果/条纹雨棚", "门头与屋顶大招牌",
        "圆形霓虹 Logo", "庭院八角双伞", "玻璃楼梯踏步",
        "专属节日 3D 装饰", "全楼室内同步",
    }
    local pillNodes = {} ---@type any[]
    for _, txt in ipairs(scopePills) do
        pillNodes[#pillNodes + 1] = UI.Panel {
            paddingHorizontal = 6, paddingVertical = 2, borderRadius = 6,
            backgroundColor = WHITE, borderWidth = 1.2, borderColor = { 216, 108, 152, 210 },
            children = {
                UI.Label { text = "· " .. txt, fontSize = 9.5, fontWeight = "bold", fontColor = INK },
            },
        }
    end
    wholeScopeCard_ = UI.Panel {
        width = 274, height = 204,
        flexDirection = "column", justifyContent = "space-between",
        padding = 9, gap = 4,
        backgroundColor = { 255, 242, 246, 255 }, borderRadius = 14,
        borderWidth = 2.2, borderColor = { 218, 92, 146, 255 },
        boxShadow = AnimeUI.hardShadow(2, 3, 95),
        overflow = "hidden",
        visible = false,
        children = {
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
                children = {
                    UI.Label {
                        text = "整栋一键焕新范围",
                        fontSize = 12, fontWeight = "bold", fontColor = { 172, 38, 94, 255 },
                    },
                    UI.Panel {
                        paddingHorizontal = 6, paddingVertical = 1.5, borderRadius = 7,
                        backgroundColor = { 236, 98, 152, 255 },
                        children = {
                            UI.Label { text = "可随时切换", fontSize = 9, fontWeight = "bold", fontColor = WHITE },
                        },
                    },
                },
            },
            UI.Panel {
                width = "100%", flexDirection = "row", flexWrap = "wrap", gap = 4,
                children = pillNodes,
            },
            UI.Label {
                text = "切换整栋风格后，仍可在「单层硬装」中为任意楼层自由混搭。",
                fontSize = 9.5, fontColor = INK2, width = "100%", whiteSpace = "normal",
            },
        },
    }

    -- 庭院外摆页右下角第 4 格「店外庭院新增位置进度卡」
    outdoorProgressBadgeLbl_ = UI.Label {
        text = "已布置 0/3", fontSize = 9.5, fontWeight = "bold", fontColor = WHITE,
    }
    outdoorChecklistLbls_ = {}
    local outdoorCheckRows = {} ---@type any[]
    for oi, od in ipairs(RenovationState.OUTDOOR_SETS) do
        local rowLbl = UI.Label {
            text = "○ " .. od.name,
            fontSize = 11, fontWeight = "bold", fontColor = INK,
            width = "100%",
        }
        outdoorChecklistLbls_[oi] = rowLbl
        outdoorCheckRows[#outdoorCheckRows + 1] = UI.Panel {
            width = "100%", paddingHorizontal = 8, paddingVertical = 4, borderRadius = 8,
            backgroundColor = WHITE, borderWidth = 1.4, borderColor = { 214, 148, 66, 200 },
            children = { rowLbl },
        }
    end
    outdoorScopeCard_ = UI.Panel {
        width = 274, height = 204,
        flexDirection = "column", justifyContent = "space-between",
        padding = 9, gap = 5,
        backgroundColor = { 255, 248, 232, 255 }, borderRadius = 14,
        borderWidth = 2.2, borderColor = { 222, 132, 46, 255 },
        boxShadow = AnimeUI.hardShadow(2, 3, 95),
        overflow = "hidden",
        visible = false,
        children = {
            UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", justifyContent = "space-between",
                children = {
                    UI.Label {
                        text = "店外庭院新增装修位",
                        fontSize = 12, fontWeight = "bold", fontColor = { 168, 76, 18, 255 },
                    },
                    UI.Panel {
                        paddingHorizontal = 7, paddingVertical = 1.5, borderRadius = 7,
                        backgroundColor = { 230, 122, 38, 255 },
                        children = { outdoorProgressBadgeLbl_ },
                    },
                },
            },
            UI.Panel {
                width = "100%", flexDirection = "column", gap = 4,
                children = outdoorCheckRows,
            },
            UI.Label {
                text = "双伞与灯绳安装后立即在门前落成，且随整栋红砖/粉白/圣诞风格自动换色。",
                fontSize = 9.5, fontColor = INK2, width = "100%", whiteSpace = "normal",
            },
        },
    }

    local leftGrid = UI.Panel {
        width = 562, height = 420,
        flexDirection = "row", flexWrap = "wrap", gap = 12,
        children = {
            CreateGalleryCard(1),
            CreateGalleryCard(2),
            CreateGalleryCard(3),
            CreateGalleryCard(4),
            wholeScopeCard_,
            outdoorScopeCard_,
        },
    }

    -- ===== 4. 右栏：沉浸式「实景效果图 · 详情与施工」大画框面板 =====
    previewCaption_ = UI.Label {
        text = "3D 实景装修参考图 · 装后所见即所得",
        fontSize = 10, fontWeight = "bold", fontColor = { 255, 246, 224, 240 },
        pointerEvents = "none",
    }
    previewStatusText_ = UI.Label {
        text = "可加盖", fontSize = 11, fontWeight = "bold", fontColor = WHITE,
        pointerEvents = "none",
    }
    previewStatusBadge_ = UI.Panel {
        position = "absolute", top = 8, right = 8,
        paddingHorizontal = 9, paddingVertical = 3, borderRadius = 9,
        backgroundColor = CORAL_DEEP, borderWidth = 1.8, borderColor = INK,
        pointerEvents = "none",
        children = { previewStatusText_ },
    }
    previewImage_ = UI.Panel {
        width = "100%", height = 158,
        borderRadius = 11, borderWidth = 2.5, borderColor = INK,
        backgroundColor = { 26, 22, 40, 255 },
        backgroundImage = "image/renovation/floor_3f.png",
        backgroundFit = "cover",
        overflow = "hidden",
        children = {
            previewStatusBadge_,
            UI.Panel {
                position = "absolute", bottom = 6, left = 6,
                paddingHorizontal = 8, paddingVertical = 2, borderRadius = 7,
                backgroundColor = { 20, 14, 34, 185 },
                pointerEvents = "none",
                children = { previewCaption_ },
            },
        },
    }

    previewTitle_ = UI.Label {
        text = "三楼 · 空中霓虹阁楼", fontSize = 16, fontWeight = "bold", fontColor = INK,
        width = "100%",
    }
    previewBonusChip_ = UI.Label {
        text = "营业收益 +12%", fontSize = 11, fontWeight = "bold", fontColor = WHITE,
    }
    previewCharmChip_ = UI.Label {
        text = "店铺魅力 +55", fontSize = 11, fontWeight = "bold", fontColor = INK,
    }
    previewDesc_ = UI.Label {
        text = "", fontSize = 11.5, fontColor = INK2,
        width = "100%", whiteSpace = "normal", maxLines = 2, lineHeight = 1.32,
    }
    previewMeta_ = UI.Label {
        text = "", fontSize = 10.5, fontColor = INK3,
        width = "100%", whiteSpace = "normal", maxLines = 1,
    }

    swatchFloorLbl_ = UI.Label { text = "地板色", fontSize = 10, fontWeight = "bold", fontColor = WHITE }
    swatchWallLbl_  = UI.Label { text = "墙面色", fontSize = 10, fontWeight = "bold", fontColor = WHITE }
    swatchGlowLbl_  = UI.Label { text = "氛围灯", fontSize = 10, fontWeight = "bold", fontColor = INK }
    swatchFloorBox_ = UI.Panel {
        flexGrow = 1, height = 21, borderRadius = 6, borderWidth = 1.5, borderColor = INK,
        justifyContent = "center", alignItems = "center",
        children = { swatchFloorLbl_ },
    }
    swatchWallBox_ = UI.Panel {
        flexGrow = 1, height = 21, borderRadius = 6, borderWidth = 1.5, borderColor = INK,
        justifyContent = "center", alignItems = "center",
        children = { swatchWallLbl_ },
    }
    swatchGlowBox_ = UI.Panel {
        flexGrow = 1, height = 21, borderRadius = 6, borderWidth = 1.5, borderColor = INK,
        justifyContent = "center", alignItems = "center",
        children = { swatchGlowLbl_ },
    }
    swatchRow_ = UI.Panel {
        width = "100%", flexDirection = "row", gap = 6, visible = false,
        children = { swatchFloorBox_, swatchWallBox_, swatchGlowBox_ },
    }

    primaryActionBtn_ = UI.Button {
        text = "立即加盖 3F (¥120)", width = "100%", height = 38,
        fontSize = 14, borderRadius = 12,
        backgroundColor = CORAL, hoverBackgroundColor = CORAL_DEEP,
        pressedBackgroundColor = CORAL_DEEP, textColor = WHITE,
        borderWidth = 2.5, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(2, 3, 115),
        onClick = function()
            ExecutePrimaryAction()
        end,
    }
    visitActionBtn_ = UI.Button {
        text = "前往 2F 看实景", width = "100%", height = 30,
        fontSize = 12, borderRadius = 10,
        backgroundColor = SKY, hoverBackgroundColor = SKY_DEEP,
        pressedBackgroundColor = SKY_DEEP, textColor = INK,
        borderWidth = 2, borderColor = INK,
        visible = false,
        onClick = function()
            local cur = ResolveItemData(selectedIndex_)
            if cur.canShowHome then
                RenovationUI.Close()
                if onShowHome_ ~= nil then
                    onShowHome_()
                end
            elseif cur.canVisitFloor ~= nil then
                RenovationUI.Close()
                if onVisitFloor_ ~= nil then
                    onVisitFloor_(cur.canVisitFloor)
                end
            end
        end,
    }

    local rightShowcase = UI.Panel {
        width = 362, height = 420, flexShrink = 0, overflow = "hidden",
        flexDirection = "column", justifyContent = "space-between",
        padding = 10, gap = 6,
        backgroundColor = WHITE, borderRadius = 16,
        borderWidth = 2.5, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(3, 4, 110),
        children = {
            UI.Panel {
                width = "100%", flexDirection = "column", gap = 6,
                children = {
                    previewImage_,
                    previewTitle_,
                    UI.Panel {
                        flexDirection = "row", alignItems = "center", gap = 7,
                        children = {
                            UI.Panel {
                                paddingHorizontal = 8, paddingVertical = 2, borderRadius = 8,
                                backgroundColor = GREEN_DEEP,
                                children = { previewBonusChip_ },
                            },
                            UI.Panel {
                                paddingHorizontal = 8, paddingVertical = 2, borderRadius = 8,
                                backgroundColor = SUNNY, borderWidth = 1.5, borderColor = INK,
                                children = { previewCharmChip_ },
                            },
                        },
                    },
                    swatchRow_,
                    previewDesc_,
                    previewMeta_,
                },
            },
            UI.Panel {
                width = "100%", flexDirection = "column", gap = 5,
                children = { primaryActionBtn_, visitActionBtn_ },
            },
        },
    }

    -- 顶部浮层施工反馈提示条（不挤压内容高度）
    toastLabel_ = UI.Label {
        text = "", fontSize = 13, fontWeight = "bold", fontColor = WHITE,
    }
    toastBox_ = UI.Panel {
        position = "absolute", top = 66, left = 220, right = 220,
        paddingHorizontal = 16, paddingVertical = 8, borderRadius = 12,
        backgroundColor = GREEN_DEEP, borderWidth = 2.5, borderColor = INK,
        boxShadow = AnimeUI.hardShadow(2, 3, 130),
        alignItems = "center", visible = false,
        children = { toastLabel_ },
    }

    local modal = UI.Panel {
        width = 964, height = 562,
        flexDirection = "column", gap = 10, padding = 14,
        backgroundColor = PAPER, borderRadius = 22,
        borderWidth = 3.5, borderColor = INK,
        boxShadow = AnimeUI.stickerShadow(6, 8, 170),
        children = {
            headerBar,
            navRow,
            UI.Panel {
                width = "100%", flexDirection = "row", gap = 12,
                children = { leftGrid, rightShowcase },
            },
            toastBox_,
        },
    }

    overlay_ = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        backgroundColor = { 14, 10, 30, 162 },
        justifyContent = "center", alignItems = "center",
        visible = false,
        children = { modal },
    }
    parentRoot:AddChild(overlay_)

    ShopEconomy.OnChange(RefreshUI)
    RenovationState.OnChange(function()
        RefreshUI()
    end)
    RefreshUI()
    print("[RenovationUI] 双栏画册风「店铺装修设计馆」已挂载（18 张实景参考图 · 含店外双伞位与星空灯绳）")
end

return RenovationUI
