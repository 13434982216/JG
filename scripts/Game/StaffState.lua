-- Game/StaffState.lua
-- 员工系统核心档案、雇佣/升级经济结算、在岗开关与本地 JSON 持久化存档：
--   1. runner    传菜员「小满」：自动端送下方圆桌烧烤餐盘 + 后厨岛台热菜上桌；
--   2. busser    洗碗工「阿强」：全店自动收餐桌/吧台/门口脏餐盘 → 后厨水槽自动洗盘并收进消毒柜；
--   3. bartender 调酒师「小柚」：自动给前台烧烤单完美接酒 + 给点酒的堂食圆桌顾客端酒上桌！
local ShopEconomy = require("Game.ShopEconomy")

local StaffState = {}

local SAVE_PATH = "staff_save_live_v1.json"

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
        upgradeCosts = { 600, 980 },
        maxLevel = 3,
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
        hireCost = 450,
        upgradeCosts = { 680, 1080 },
        maxLevel = 3,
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
        hireCost = 520,
        upgradeCosts = { 760, 1180 },
        maxLevel = 3,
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
        hireCost = 680,
        upgradeCosts = { 960, 1500 },
        maxLevel = 3,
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
        hireCost = 460,
        upgradeCosts = { 720, 1150 },
        maxLevel = 3,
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
        hireCost = 580,
        upgradeCosts = { 860, 1320 },
        maxLevel = 3,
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
