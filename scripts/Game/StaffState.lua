-- Game/StaffState.lua
-- 员工系统核心档案、雇佣/升级经济结算、在岗开关与本地 JSON 持久化存档：
--   1. runner    传菜员「小满」：自动端送下方圆桌烧烤餐盘 + 后厨岛台热菜上桌；
--   2. busser    洗碗工「阿强」：全店自动收餐桌/吧台/门口脏餐盘 → 后厨水槽自动洗盘并收进消毒柜；
--   3. bartender 调酒师「小柚」：自动给前台烧烤单完美接酒 + 给点酒的堂食圆桌顾客端酒上桌！
local ShopEconomy = require("Game.ShopEconomy")
local RenovationState = require("Game.RenovationState")

local StaffState = {}

local SAVE_PATH = "staff_save_live_v2.json"

---@class StaffRoleDef
---@field id string
---@field roleGroup "runner"|"chef"|"busser"|"bartender"
---@field name string
---@field roleTitle string
---@field badgeColor number[]
---@field hatColor number[]
---@field apronColor number[]
---@field variant integer 1..7 3D 角色外观编号
---@field hireCost integer
---@field upgradeCosts integer[]  Lv1->Lv2, Lv2->Lv3
---@field maxLevel integer
---@field unlockNights? integer   需完成营业晚数
---@field unlockServed? integer   需累计服务顾客数
---@field unlockWashed? integer   需亲手洗净餐盘数
---@field unlockDrinks? integer   需累计出酒杯数
---@field unlockKitchen? integer  需后厨烹饪耗材份数
---@field unlockEarned? integer   需累计营业额（¥）
---@field unlockSGrade? integer   需累计 S 级好评晚数
---@field unlockCharm? integer    需店铺装修魅力分
---@field unlockFloor? integer    需已建成楼层数
---@field requireStaff? string    需先雇佣的前置员工 id
---@field tagline string
---@field duties string[]
---@field walkSpeeds number[]     Lv1..Lv3 步速 (m/s)
---@field workDurs number[]       Lv1..Lv3 干活耗时 (秒)
---@field bonusTips integer[]     Lv1..Lv3 每单额外小费 (¥)
---@field idlePos { x: number, z: number, yaw: number }

---@type StaffRoleDef[]
StaffState.DEFS = {
    {
        id = "runner",
        roleGroup = "runner",
        name = "小满",
        roleTitle = "传菜员 · 1号",
        badgeColor = { 246, 148, 56 },
        hatColor = { 232, 86, 62 },
        apronColor = { 188, 62, 48 },
        variant = 6,
        hireCost = 380,
        upgradeCosts = { 650, 1180 },
        maxLevel = 3,
        unlockServed = 12,
        tagline = "全店自动出餐 · 前台/圆桌/后厨",
        duties = {
            "自动端走前台与圆桌烧烤 + 后厨岛台热菜",
            "与其余传菜员智能分工，绝不重复抢单",
        },
        walkSpeeds = { 2.05, 2.55, 3.15 },
        workDurs = { 0.65, 0.48, 0.34 },
        bonusTips = { 0, 2, 5 },
        -- 靠 1F 东墙迎宾位（避开吧台出口与厨房门洞），面向西南开阔大厅，绝不面壁不挡路
        idlePos = { x = 5.20, z = -5.55, yaw = -55.0 },
    },
    {
        id = "runner2",
        roleGroup = "runner",
        name = "阿宁",
        roleTitle = "传菜员 · 2号",
        badgeColor = { 236, 118, 68 },
        hatColor = { 196, 56, 68 },
        apronColor = { 164, 38, 48 },
        variant = 3,
        hireCost = 780,
        upgradeCosts = { 1120, 1880 },
        maxLevel = 3,
        unlockFloor = 2,
        unlockServed = 32,
        requireStaff = "runner",
        tagline = "高峰加急传餐 · 预备多楼层扩建",
        duties = {
            "多线并行出餐：烧烤与招牌热菜全支持",
            "高峰期双人/三人齐头并进，顾客不等餐",
        },
        walkSpeeds = { 2.15, 2.65, 3.25 },
        workDurs = { 0.62, 0.46, 0.32 },
        bonusTips = { 1, 3, 6 },
        -- 靠 1F 西墙迎宾位（与小满左右呼应），面向东南开阔大厅，绝不面壁不挡路
        idlePos = { x = -5.15, z = -5.55, yaw = 55.0 },
    },
    {
        id = "runner3",
        roleGroup = "runner",
        name = "小晴",
        roleTitle = "传菜员 · 3号",
        badgeColor = { 244, 134, 96 },
        hatColor = { 214, 78, 72 },
        apronColor = { 184, 58, 52 },
        variant = 2,
        hireCost = 1380,
        upgradeCosts = { 1880, 2980 },
        maxLevel = 3,
        unlockFloor = 3,
        unlockSGrade = 2,
        requireStaff = "runner2",
        tagline = "大堂/楼上主力传餐 · 高额好评",
        duties = {
            "兼顾大门后排圆桌与后续楼上扩建客席",
            "步速轻快，升级自带丰厚服务好评小费",
        },
        walkSpeeds = { 2.25, 2.75, 3.35 },
        workDurs = { 0.58, 0.44, 0.30 },
        bonusTips = { 2, 4, 7 },
        -- 1F 东南门厅侧迎宾位，面向西北方客席大厅，远离门道绝不挡客
        idlePos = { x = 4.95, z = 0.85, yaw = -142.0 },
    },
    {
        id = "chef",
        roleGroup = "chef",
        name = "老陈",
        roleTitle = "后厨主厨",
        badgeColor = { 226, 78, 54 },
        hatColor = { 206, 62, 42 },
        apronColor = { 56, 52, 60 },
        variant = 7,
        hireCost = 1180,
        upgradeCosts = { 1650, 2680 },
        maxLevel = 3,
        unlockKitchen = 16,
        unlockEarned = 1200,
        tagline = "自动切配掌勺 · 4 大招牌菜全包",
        duties = {
            "按堂食订单自动切配开火炒菜/熬汤并装盘上岛台",
            "消耗真实食材与净盘，配传菜员实现全自动出餐",
        },
        walkSpeeds = { 1.75, 2.15, 2.60 },
        workDurs = { 7.20, 5.00, 3.40 },
        bonusTips = { 2, 5, 10 },
        -- 后厨西南侧空位（靠近储物架南侧、远离门洞/案板/灶台/岛台），面向东北开阔后厨中心
        idlePos = { x = 7.35, z = -5.10, yaw = 42.0 },
    },
    {
        id = "busser",
        roleGroup = "busser",
        name = "阿强",
        roleTitle = "全能洗碗工",
        badgeColor = { 62, 168, 226 },
        hatColor = { 48, 138, 198 },
        apronColor = { 38, 114, 164 },
        variant = 4,
        hireCost = 520,
        upgradeCosts = { 820, 1420 },
        maxLevel = 3,
        unlockWashed = 8,
        tagline = "全店自动收脏盘 · 水槽洗净保净盘",
        duties = {
            "自动巡店收走圆桌、吧台与门口回收台空脏盘",
            "后厨双槽自动洗净并收进消毒柜，不断净盘",
        },
        walkSpeeds = { 1.80, 2.28, 2.80 },
        workDurs = { 4.20, 2.80, 1.70 },
        bonusTips = { 1, 2, 4 },
        -- 退至后厨东南角空地（避开案板/灶台/门洞/水槽主通道），面向西北开阔后厨中心，绝不面壁
        idlePos = { x = 10.42, z = -4.95, yaw = -132.0 },
    },
    {
        id = "bartender",
        roleGroup = "bartender",
        name = "小柚",
        roleTitle = "吧台调酒师",
        badgeColor = { 166, 98, 232 },
        hatColor = { 126, 56, 178 },
        apronColor = { 92, 40, 128 },
        variant = 5,
        hireCost = 680,
        upgradeCosts = { 980, 1680 },
        maxLevel = 3,
        unlockDrinks = 10,
        unlockCharm = 80,
        tagline = "烧烤单完美接酒 · 堂食自动上酒",
        duties = {
            "吧台花式摇酒，自动为烧烤单完美接酒入盘",
            "自动为点酒的堂食圆桌顾客端酒上桌，零洒酒",
        },
        walkSpeeds = { 1.85, 2.35, 2.85 },
        workDurs = { 2.70, 1.85, 1.15 },
        bonusTips = { 0, 2, 5 },
        -- 靠吧台西端北后角酒架旁（把宽敞吧台操作通道完全留给玩家），面向东南方大厅，绝不面壁
        idlePos = { x = -4.75, z = -9.05, yaw = 36.0 },
    },
}

---@type table<string, StaffRoleDef>
local defById_ = {}
for _, d in ipairs(StaffState.DEFS) do
    defById_[d.id] = d
end

---@class StaffSaveEntry
---@field hired boolean
---@field level integer
---@field active boolean
---@field tasksDone integer

---@type table<string, StaffSaveEntry>
local staff_ = {}
---@type (fun())[]
local listeners_ = {}
local initialized_ = false

local function ResetDefaults()
    staff_ = {}
    for _, d in ipairs(StaffState.DEFS) do
        staff_[d.id] = {
            hired = false,
            level = 1,
            active = true,
            tasksDone = 0,
        }
    end
end

local function EmitChange()
    for _, fn in ipairs(listeners_) do
        fn()
    end
end

function StaffState.Save()
    if fileSystem == nil or cjson == nil then
        return
    end
    local ok, text = pcall(cjson.encode, { v = 1, staff = staff_ })
    if not ok or type(text) ~= "string" then
        return
    end
    local f = File(SAVE_PATH, FILE_WRITE)
    if f ~= nil and f:IsOpen() then
        f:WriteString(text)
        f:Close()
    end
end

function StaffState.Init()
    if initialized_ then
        return
    end
    initialized_ = true
    ResetDefaults()
    if fileSystem ~= nil and cjson ~= nil and fileSystem:FileExists(SAVE_PATH) then
        local f = File(SAVE_PATH, FILE_READ)
        if f ~= nil and f:IsOpen() then
            local raw = f:ReadString()
            f:Close()
            local ok, data = pcall(cjson.decode, raw)
            if ok and type(data) == "table" and type(data.staff) == "table" then
                for _, d in ipairs(StaffState.DEFS) do
                    local s = data.staff[d.id]
                    if type(s) == "table" then
                        staff_[d.id] = {
                            hired = s.hired == true,
                            level = math.max(1, math.min(d.maxLevel, math.floor(tonumber(s.level) or 1))),
                            active = (s.active ~= false),
                            tasksDone = math.max(0, math.floor(tonumber(s.tasksDone) or 0)),
                        }
                    end
                end
            end
        end
    end
end

---@param id string
---@return StaffRoleDef|nil
function StaffState.GetDef(id)
    return defById_[id]
end

---@param id string
---@return StaffSaveEntry
function StaffState.GetEntry(id)
    if not initialized_ then
        StaffState.Init()
    end
    return staff_[id] or { hired = false, level = 1, active = true, tasksDone = 0 }
end

---@param id string
---@return boolean
function StaffState.IsWorking(id)
    local e = StaffState.GetEntry(id)
    return e.hired and e.active
end

--- 查询某类岗位（如 "runner" / "chef" / "busser" / "bartender"）当前是否至少有 1 名员工在岗
---@param roleGroup "runner"|"chef"|"busser"|"bartender"
---@return boolean
function StaffState.HasWorkingRole(roleGroup)
    if not initialized_ then
        StaffState.Init()
    end
    for _, d in ipairs(StaffState.DEFS) do
        if d.roleGroup == roleGroup then
            local e = staff_[d.id]
            if e ~= nil and e.hired and e.active then
                return true
            end
        end
    end
    return false
end

--- 查询某类岗位当前在岗人数（例如已雇 3 名传菜员在岗时返回 3）
---@param roleGroup "runner"|"chef"|"busser"|"bartender"
---@return integer
function StaffState.GetWorkingCountByRole(roleGroup)
    if not initialized_ then
        StaffState.Init()
    end
    local n = 0
    for _, d in ipairs(StaffState.DEFS) do
        if d.roleGroup == roleGroup then
            local e = staff_[d.id]
            if e ~= nil and e.hired and e.active then
                n = n + 1
            end
        end
    end
    return n
end

---@param id string
---@return number walkSpeed
---@return number workDur
---@return integer bonusTip
function StaffState.GetStats(id)
    local d = defById_[id]
    local e = StaffState.GetEntry(id)
    if d == nil then
        return 1.8, 2.5, 0
    end
    local lv = math.max(1, math.min(d.maxLevel, e.level or 1))
    return d.walkSpeeds[lv] or 1.8, d.workDurs[lv] or 2.5, d.bonusTips[lv] or 0
end

---@return integer hiredCount
---@return integer workingCount
---@return integer totalCount
function StaffState.GetCounts()
    if not initialized_ then
        StaffState.Init()
    end
    local hired, working = 0, 0
    for _, d in ipairs(StaffState.DEFS) do
        local e = staff_[d.id]
        if e ~= nil and e.hired then
            hired = hired + 1
            if e.active then
                working = working + 1
            end
        end
    end
    return hired, working, #StaffState.DEFS
end

---@return integer
function StaffState.GetTotalTasksDone()
    local sum = 0
    for _, d in ipairs(StaffState.DEFS) do
        local e = staff_[d.id]
        if e ~= nil then
            sum = sum + (e.tasksDone or 0)
        end
    end
    return sum
end

--- 多元行为驱动校验指定员工的雇佣解锁条件（接待客数 / 亲手洗盘 / 出酒杯数 / 后厨炒菜 / 营收 / S级好评 / 魅力 / 楼层 / 前置员工）
---@param id string
---@return boolean unlocked
---@return string shortBadge   -- 如 "12客锁" / "洗8盘锁" / "酒10·魅80"
---@return string progressLine -- 卡片内简短进度提示
---@return string fullReason   -- 点击时的完整提示语
---@return number progress     -- 综合达成度 0..1
function StaffState.CheckUnlock(id)
    if not initialized_ then
        StaffState.Init()
    end
    local d = defById_[id]
    if d == nil then
        return false, "未知", "未知岗位", "未知岗位", 0.0
    end
    local e = staff_[id]
    if e ~= nil and e.hired then
        return true, "", "", "", 1.0
    end

    local doneN   = RenovationState.GetCompletedNights()
    local served  = ShopEconomy.GetTotalServed()
    local washed  = ShopEconomy.GetDishesWashed()
    local drinks  = ShopEconomy.GetCategoryUsed("drink")
    local kitchen = ShopEconomy.GetCategoryUsed("kitchen")
    local earned  = ShopEconomy.GetTotalEarned()
    local sGrades = ShopEconomy.GetSGradeCount()
    local charm   = RenovationState.GetCharmScore()
    local floors  = RenovationState.GetBuiltFloors()

    local badges = {} ---@type string[]
    local progs = {} ---@type string[]
    local fulls = {} ---@type string[]
    local reqSum = 0.0
    local reqCnt = 0

    local function CheckNum(req, cur, bTxt, pTxt, fTxt)
        local r = math.max(0, math.floor(req or 0))
        if r <= 0 then return end
        reqCnt = reqCnt + 1
        reqSum = reqSum + math.min(1.0, cur / r)
        if cur < r then
            badges[#badges + 1] = bTxt
            progs[#progs + 1] = pTxt
            fulls[#fulls + 1] = fTxt
        end
    end

    if d.unlockFloor then
        CheckNum(d.unlockFloor, floors,
            string.format("需%dF", d.unlockFloor),
            string.format("建成%dF", d.unlockFloor),
            string.format("建成 %dF（当前 %dF）", d.unlockFloor, floors))
    end
    if d.unlockNights then
        CheckNum(d.unlockNights, doneN,
            string.format("满%d晚", d.unlockNights),
            string.format("营业%d/%d晚", doneN, d.unlockNights),
            string.format("营业满 %d 晚（%d/%d）", d.unlockNights, doneN, d.unlockNights))
    end
    if d.unlockServed then
        CheckNum(d.unlockServed, served,
            string.format("%d客", d.unlockServed),
            string.format("接待%d/%d客", served, d.unlockServed),
            string.format("累计接待 %d 位顾客（%d/%d）", d.unlockServed, served, d.unlockServed))
    end
    if d.unlockWashed then
        CheckNum(d.unlockWashed, washed,
            string.format("洗%d盘", d.unlockWashed),
            string.format("亲手洗盘%d/%d", washed, d.unlockWashed),
            string.format("亲手洗净 %d 只餐盘（%d/%d）", d.unlockWashed, washed, d.unlockWashed))
    end
    if d.unlockDrinks then
        CheckNum(d.unlockDrinks, drinks,
            string.format("酒%d杯", d.unlockDrinks),
            string.format("出酒%d/%d杯", drinks, d.unlockDrinks),
            string.format("累计出酒 %d 杯（%d/%d）", d.unlockDrinks, drinks, d.unlockDrinks))
    end
    if d.unlockKitchen then
        CheckNum(d.unlockKitchen, kitchen,
            string.format("烹%d份", d.unlockKitchen),
            string.format("后厨耗材%d/%d", kitchen, d.unlockKitchen),
            string.format("后厨烹饪耗材 %d 份（%d/%d）", d.unlockKitchen, kitchen, d.unlockKitchen))
    end
    if d.unlockEarned then
        CheckNum(d.unlockEarned, earned,
            string.format("赚¥%d", d.unlockEarned),
            string.format("营收¥%d/%d", earned, d.unlockEarned),
            string.format("累计营业额 ¥%d（%d/%d）", d.unlockEarned, earned, d.unlockEarned))
    end
    if d.unlockSGrade then
        CheckNum(d.unlockSGrade, sGrades,
            string.format("S评%d次", d.unlockSGrade),
            string.format("S级好评%d/%d", sGrades, d.unlockSGrade),
            string.format("获 S 级好评 %d 次（%d/%d）", d.unlockSGrade, sGrades, d.unlockSGrade))
    end
    if d.unlockCharm then
        CheckNum(d.unlockCharm, charm,
            string.format("魅%d", d.unlockCharm),
            string.format("魅力%d/%d", charm, d.unlockCharm),
            string.format("店铺魅力达 %d（%d/%d）", d.unlockCharm, charm, d.unlockCharm))
    end
    if d.requireStaff ~= nil then
        reqCnt = reqCnt + 1
        local pre = staff_[d.requireStaff]
        local preDef = defById_[d.requireStaff]
        if pre ~= nil and pre.hired then
            reqSum = reqSum + 1.0
        else
            local pname = preDef ~= nil and preDef.name or d.requireStaff
            badges[#badges + 1] = "先雇" .. pname
            progs[#progs + 1] = "先雇" .. pname
            fulls[#fulls + 1] = "先雇佣「" .. pname .. "」"
        end
    end

    local prog = (reqCnt > 0) and (reqSum / reqCnt) or 1.0
    if #fulls == 0 then
        return true, "", "", "", 1.0
    end
    local b1 = badges[1] or ""
    local b2 = badges[2]
    local shortBadge = (b2 ~= nil) and (b1 .. "·" .. b2) or (b1 .. "锁")
    return false, shortBadge, table.concat(progs, " · "), "需 " .. table.concat(fulls, "、"), prog
end

--- 返回最接近解锁的一位员工目标提示（供店长账本动态预告）
---@return string|nil hint
---@return number bestProgress
function StaffState.GetNextGoalHint()
    if not initialized_ then
        StaffState.Init()
    end
    local bestHint = nil ---@type string|nil
    local bestProg = -1.0
    for _, d in ipairs(StaffState.DEFS) do
        local e = staff_[d.id]
        if e == nil or not e.hired then
            local ok, _, progLine, _, prog = StaffState.CheckUnlock(d.id)
            if not ok and progLine ~= "" and prog > bestProg then
                bestProg = prog
                bestHint = string.format("%s → 解锁「%s(%s)」", progLine, d.name, d.roleTitle)
            end
        end
    end
    return bestHint, bestProg
end

--- 当前已解锁可供雇佣（或已雇佣）的员工数量
---@return integer
function StaffState.GetUnlockedCount()
    if not initialized_ then
        StaffState.Init()
    end
    local n = 0
    for _, d in ipairs(StaffState.DEFS) do
        local ok = StaffState.CheckUnlock(d.id)
        if ok then
            n = n + 1
        end
    end
    return n
end

--- 返回下一个按营业晚数即将解锁的员工名单（供店长账本里程碑预告）
---@return integer|nil nextNight
---@return string[] names
function StaffState.GetNextUnlockMilestone()
    local done = RenovationState.GetCompletedNights()
    local best = nil ---@type integer|nil
    for _, d in ipairs(StaffState.DEFS) do
        local req = d.unlockNights or 0
        if req > done and (best == nil or req < best) then
            best = req
        end
    end
    if best == nil then
        return nil, {}
    end
    local names = {} ---@type string[]
    for _, d in ipairs(StaffState.DEFS) do
        if (d.unlockNights or 0) == best then
            names[#names + 1] = d.name .. "(" .. d.roleTitle .. ")"
        end
    end
    return best, names
end

---@param id string
---@return boolean ok
---@return string msg
function StaffState.Hire(id)
    if not initialized_ then
        StaffState.Init()
    end
    local d = defById_[id]
    if d == nil then
        return false, "未知岗位"
    end
    local e = staff_[id]
    if e.hired then
        return false, d.name .. "已经在店里啦"
    end
    local unlocked, _, _, reason = StaffState.CheckUnlock(id)
    if not unlocked then
        return false, string.format("尚未解锁%s（%s）", d.name, reason)
    end
    if not ShopEconomy.SpendCoins(d.hireCost) then
        return false, string.format("金币不足，雇佣%s需要 ¥%d", d.name, d.hireCost)
    end
    e.hired = true
    e.level = 1
    e.active = true
    StaffState.Save()
    EmitChange()
    print(string.format("[StaffState] 成功雇佣 %s（%s）花费 ¥%d", d.name, d.roleTitle, d.hireCost))
    return true, string.format("欢迎 %s（%s）上岗！", d.name, d.roleTitle)
end

---@param id string
---@return boolean ok
---@return string msg
function StaffState.Upgrade(id)
    if not initialized_ then
        StaffState.Init()
    end
    local d = defById_[id]
    if d == nil then
        return false, "未知岗位"
    end
    local e = staff_[id]
    if not e.hired then
        return false, "请先雇佣该员工"
    end
    if e.level >= d.maxLevel then
        return false, d.name .. "已达最高级！"
    end
    local cost = d.upgradeCosts[e.level] or 999
    if not ShopEconomy.SpendCoins(cost) then
        return false, string.format("金币不足，升到 Lv.%d 需要 ¥%d", e.level + 1, cost)
    end
    e.level = e.level + 1
    StaffState.Save()
    EmitChange()
    print(string.format("[StaffState] 升级 %s 至 Lv.%d（花费 ¥%d）", d.name, e.level, cost))
    return true, string.format("%s 升至 Lv.%d，干活更麻利啦！", d.name, e.level)
end

---@param id string
---@return boolean active
function StaffState.ToggleActive(id)
    if not initialized_ then
        StaffState.Init()
    end
    local e = staff_[id]
    if e == nil or not e.hired then
        return false
    end
    e.active = not e.active
    StaffState.Save()
    EmitChange()
    return e.active
end

---@param id string
function StaffState.RecordTaskDone(id)
    if not initialized_ then
        StaffState.Init()
    end
    local e = staff_[id]
    if e ~= nil then
        e.tasksDone = (e.tasksDone or 0) + 1
        StaffState.Save()
        EmitChange()
    end
end

---@param fn fun()
function StaffState.OnChange(fn)
    listeners_[#listeners_ + 1] = fn
end

return StaffState
