-- Game/PlateStock.lua
-- 全店有限餐盘守恒管理系统（前台烧烤 + 后厨四大招牌菜 + 后厨双槽洗碗区统一闭环）：
--   · 全店仅有有限数量餐盘（默认 TOTAL_PLATES = 6 只），用光后无法再领盘/装盘，必须收脏盘进后厨洗净补充；
--   · 盘子守恒：可用干净盘（消毒柜备餐架 inCabinet + 东墙沥水架 onRack）+ 制作/上桌/用餐中 + 待收/手持/水槽脏盘 = 6；
--   · 洗净 1 只盘放上东墙沥水架时立刻计入可用干净盘（onRack + 1），收进消毒柜只做归位整理并发放整理奖励；
--   · 出餐消耗干净盘时优先取消毒柜备餐架，不足时直接从东墙沥水架取走并触发监听刷新 3D 盘架与全店 HUD。
local PlateStock = {}

PlateStock.TOTAL_PLATES = 6
PlateStock.INITIAL_DIRTY = 2 -- 开局后厨水槽预摆 2 只油盘，剩余 4 只为可用干净盘（4 + 2 = 6 守恒）

local total_ = PlateStock.TOTAL_PLATES
local inCabinet_ = PlateStock.TOTAL_PLATES - PlateStock.INITIAL_DIRTY
local onRack_ = 0

---@type (fun(clean: integer, total: integer, onRack: integer))[]
local listeners_ = {}

local function Notify()
    local clean = inCabinet_ + onRack_
    for i = 1, #listeners_ do
        local ok, err = pcall(listeners_[i], clean, total_, onRack_)
        if not ok then
            print("[PlateStock] listener error: " .. tostring(err))
        end
    end
end

--- 重置为开局默认配额（仅在场景启动初始化时调用）
function PlateStock.Reset()
    total_ = PlateStock.TOTAL_PLATES
    inCabinet_ = math.max(0, total_ - PlateStock.INITIAL_DIRTY)
    onRack_ = 0
    print(string.format("[PlateStock] 有限餐盘系统已初始化：全店共 %d 只（初始可用净盘 %d 只 · 后厨待洗 %d 只）",
        total_, inCabinet_, PlateStock.INITIAL_DIRTY))
    Notify()
end

---@return integer
function PlateStock.GetTotal()
    return total_
end

--- 全店当前立即可用的干净餐盘数量（消毒柜备餐架 + 东墙沥水架已洗净盘）
---@return integer
function PlateStock.GetCleanCount()
    return inCabinet_ + onRack_
end

---@return integer
function PlateStock.GetCabinetCount()
    return inCabinet_
end

---@return integer
function PlateStock.GetRackCount()
    return onRack_
end

---@return boolean
function PlateStock.HasClean()
    return (inCabinet_ + onRack_) > 0
end

--- 出餐/领盘消耗 1 只干净餐盘（优先取消毒柜/备餐架，不足时从东墙沥水架取走）
---@param source? string 日志来源（如 "bbq" / "kitchen"）
---@return boolean ok
function PlateStock.ConsumeClean(source)
    if inCabinet_ > 0 then
        inCabinet_ = inCabinet_ - 1
    elseif onRack_ > 0 then
        onRack_ = onRack_ - 1
    else
        print(string.format("[PlateStock] 领盘失败(%s)：干净盘已用完 (0/%d)，需要洗碗！",
            tostring(source or "unknown"), total_))
        return false
    end
    print(string.format("[PlateStock] 消耗 1 只干净盘(%s)：剩余可用净盘 %d/%d（柜内 %d · 沥水架 %d）",
        tostring(source or "unknown"), inCabinet_ + onRack_, total_, inCabinet_, onRack_))
    Notify()
    return true
end

--- 归还尚未弄脏的干净餐盘（用于退单未装菜、重置防丢盘等守恒兜底）
---@param count? integer
---@param source? string
function PlateStock.ReturnClean(count, source)
    local add = math.max(0, math.floor(count or 1))
    if add <= 0 then
        return
    end
    local room = math.max(0, total_ - (inCabinet_ + onRack_))
    local actual = math.min(add, room)
    if actual > 0 then
        inCabinet_ = inCabinet_ + actual
        print(string.format("[PlateStock] 归还 %d 只未用脏净盘(%s)：当前可用净盘 %d/%d",
            actual, tostring(source or "return"), inCabinet_ + onRack_, total_))
        Notify()
    end
end

--- 后厨洗碗池洗净 1 只盘并插上东墙沥水架（立刻转为可用干净盘！）
---@return boolean ok
function PlateStock.OnPlateWashed()
    if (inCabinet_ + onRack_) >= total_ then
        return false
    end
    onRack_ = onRack_ + 1
    print(string.format("[PlateStock] 洗净 1 只餐盘上沥水架：可用净盘 %d/%d（柜内 %d · 沥水架 %d）",
        inCabinet_ + onRack_, total_, inCabinet_, onRack_))
    Notify()
    return true
end

--- 将东墙沥水架上的全部干净盘收进商用消毒碗柜（净盘总数不变，仅整理归位释放卡槽）
---@return integer moved
function PlateStock.StoreRackToCabinet()
    local moved = onRack_
    if moved <= 0 then
        return 0
    end
    inCabinet_ = math.min(total_, inCabinet_ + moved)
    onRack_ = 0
    print(string.format("[PlateStock] 沥水架 %d 只净盘已收进消毒柜：当前可用净盘 %d/%d",
        moved, inCabinet_ + onRack_, total_))
    Notify()
    return moved
end

---@param fn fun(clean: integer, total: integer, onRack: integer)
function PlateStock.OnChange(fn)
    listeners_[#listeners_ + 1] = fn
end

return PlateStock
