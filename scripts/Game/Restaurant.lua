-- 清馨快餐店：场景总装
local Materials = require("Game.Materials")
local Decals = require("Game.Decals")
local Room = require("Game.Room")
local Furniture = require("Game.Furniture")
local Kitchen = require("Game.Kitchen")
local Decor = require("Game.Decor")
local Cat = require("Game.Cat")
local Customer = require("Game.Customer")
local Collision = require("Game.Collision")

local Restaurant = {}

--- 搭建整间快餐店
---@param scene Scene
function Restaurant.Build(scene)
    local mats = Materials.Create()
    local atlas = Decals.Create()

    local root = scene:CreateChild("Restaurant")

    Room.Build(root, mats, atlas)
    Furniture.Build(root, mats, atlas)
    Kitchen.Build(root, mats, atlas)
    Decor.Build(root, mats, atlas)
    -- 猫暂时不加入场景（Cat.lua 保留，需要时去掉注释即可）
    -- Cat.Build(root)

    -- 在静态合批前采集几何，此时每个实体仍是独立世界包围盒
    Collision.BuildFromScene(root)

    -- 外墙只到 z≈8，店外广场两侧目前是空的；封住这两条通道，
    -- 避免玩家从大门绕到建筑侧面/背面后从外面看穿室内
    Collision.AddBlock(-30.0, -11.7, 6.8, 18.0)
    Collision.AddBlock(11.7, 30.0, 6.8, 18.0)

    -- 2D 三视图顾客：必须在自动碰撞生成后创建，才能补上自己的落脚阻挡
    Customer.Build(root, mats)

    -- 静态合批：减少 draw call（玻璃等半透明材质会自动跳过）
    local merger = root:CreateComponent("StaticModelMerger")
    merger.cellSize = 16
    merger.instanceThreshold = 8
    merger:Merge()
    print(string.format("[清馨] 场景搭建完成：合并 %d 个模型为 %d 个批次，%d 个保持原样",
        merger.numSourceDrawables, merger.numMergedDrawables, merger.numSkipped))
end

--- 装修「加建二层」：显示 / 隐藏店铺二层
---@param enabled boolean
function Restaurant.SetSecondFloor(enabled)
    Room.SetSecondFloor(enabled)
end

--- 俯视浏览：临时隐藏 / 恢复屋顶与二层
---@param hidden boolean
function Restaurant.SetRoofHidden(hidden)
    Room.SetRoofHidden(hidden)
end

--- 每帧更新厨房挡板门
---@param position Vector3
---@param dt number
function Restaurant.UpdateDoors(position, dt)
    Room.UpdateDoors(position, dt)
    Kitchen.UpdateDoors(position, dt)
end

--- 用铁钩从锅里勾一只卤猪脚放到菜板上
function Restaurant.HookTrotter()
    Kitchen.HookTrotter()
end

--- 把菜板上的整只卤猪脚剁成几段
function Restaurant.ChopTrotter()
    Kitchen.ChopTrotter()
end

--- 玩家是否已经走到炖锅旁，可以勾取猪脚
---@param pos Vector3
---@return boolean
function Restaurant.IsNearTrotter(pos)
    return Kitchen.IsNearTrotter(pos)
end

--- 玩家是否站在前台餐槽旁（可以售卖/取餐）
---@param pos Vector3
---@return boolean
function Restaurant.IsNearCounter(pos)
    return Kitchen.IsNearCounter(pos)
end

--- 当前是否可以勾取猪脚
---@return boolean
function Restaurant.CanHookTrotter()
    return Kitchen.CanHookTrotter()
end

--- 菜板上还没装盘的切块数量
---@return integer
function Restaurant.ChoppedPieceCount()
    return Kitchen.ChoppedPieceCount()
end

--- 取消还没落刀的剁切
function Restaurant.CancelChop()
    Kitchen.CancelChop()
end

--- 把菜板上已经剁好的切块装进餐盘
---@return boolean
function Restaurant.PlateTrotter()
    return Kitchen.PlateTrotter()
end

--- 清理案板上没剁完的整只猪脚（没剁的放回锅里）
function Restaurant.ResetBoardTrotters()
    Kitchen.ResetBoardTrotters()
end

--- 当前剁切进度（已剁节数 / 总节数 / 是否有可剁的整只猪脚）
---@return integer filled
---@return integer total
---@return boolean active
function Restaurant.GetChopProgress()
    return Kitchen.GetChopProgress()
end

--- 是否有一只卤猪脚正被勾向菜板
---@return boolean
function Restaurant.IsHookingTrotter()
    return Kitchen.IsHookingTrotter()
end

--- 玩家是否站在后排灶台 / 共用菜板这一带（统一「炒菜」入口）
---@param pos Vector3
---@return boolean
function Restaurant.IsNearCooking(pos)
    return Kitchen.IsNearCooking(pos)
end

--- 手打牛肉丸是否正在进行
---@return boolean
function Restaurant.IsBeefBallsActive()
    return Kitchen.IsBeefBallsActive()
end

--- 番茄炒鸡蛋是否正在进行
---@return boolean
function Restaurant.IsTomatoEggActive()
    return Kitchen.IsTomatoEggActive()
end

--- 玩家是否站在手打牛肉丸操作台旁
---@param pos Vector3
---@return boolean
function Restaurant.IsNearBeefBalls(pos)
    return Kitchen.IsNearBeefBalls(pos)
end

--- 是否可以开始一板手打牛肉丸
---@return boolean
function Restaurant.CanStartBeefBalls()
    return Kitchen.CanStartBeefBalls()
end

--- 开始捶打牛肉
function Restaurant.StartBeefBalls()
    Kitchen.StartBeefBalls()
end

--- 捶打一次
function Restaurant.BeatBeef()
    Kitchen.BeatBeef()
end

--- 挤出一颗生丸
function Restaurant.SqueezeBeefBall()
    Kitchen.SqueezeBeefBall()
end

--- 勺子把丸子挖进温水
function Restaurant.ScoopBeefBalls()
    Kitchen.ScoopBeefBalls()
end

--- 在旁边的炒锅里颠一次锅
function Restaurant.TossBeefBalls()
    Kitchen.TossBeefBalls()
end

--- 手打牛肉丸当前阶段与进度
---@return string phase
---@return integer filled
---@return integer total
function Restaurant.GetBeefProgress()
    return Kitchen.GetBeefProgress()
end

--- 勺子下温水动画是否正在进行
---@return boolean
function Restaurant.IsBeefScooping()
    return Kitchen.IsBeefScooping()
end

--- 丸子是否正在飞进炒锅
---@return boolean
function Restaurant.IsBeefWokLoading()
    return Kitchen.IsBeefWokLoading()
end

--- 进锅/颠锅动画是否正在进行
---@return boolean
function Restaurant.IsBeefTossBusy()
    return Kitchen.IsBeefTossBusy()
end

--- 离开操作台：清掉没做完的半成品
function Restaurant.CancelBeefBalls()
    Kitchen.CancelBeefBalls()
end

--- 玩家是否站在番茄炒鸡蛋操作台旁
---@param pos Vector3
---@return boolean
function Restaurant.IsNearTomatoEgg(pos)
    return Kitchen.IsNearTomatoEgg(pos)
end

--- 离牛肉丸 / 番茄炒鸡蛋操作台的距离平方（用于两按钮重叠时择近）
---@param pos Vector3
---@return number
function Restaurant.BeefBallsSqrDistance(pos)
    return Kitchen.BeefBallsSqrDistance(pos)
end

---@param pos Vector3
---@return number
function Restaurant.TomatoEggSqrDistance(pos)
    return Kitchen.TomatoEggSqrDistance(pos)
end

--- 是否可以开始做番茄炒鸡蛋
---@return boolean
function Restaurant.CanStartTomatoEgg()
    return Kitchen.CanStartTomatoEgg()
end

--- 开始做番茄炒鸡蛋
---@return boolean
function Restaurant.StartTomatoEgg()
    return Kitchen.StartTomatoEgg()
end

--- 切一刀番茄
---@return boolean
function Restaurant.CutTomato()
    return Kitchen.CutTomato()
end

--- 在炒锅里颠一次锅
---@return boolean
function Restaurant.TossTomatoEgg()
    return Kitchen.TossTomatoEgg()
end

--- 番茄炒鸡蛋当前阶段与进度
---@return string phase
---@return integer filled
---@return integer total
function Restaurant.GetTomatoEggProgress()
    return Kitchen.GetTomatoEggProgress()
end

--- 切番茄动画是否正在进行
---@return boolean
function Restaurant.IsTomatoEggCutting()
    return Kitchen.IsTomatoEggCutting()
end

--- 食材是否正在飞进炒锅
---@return boolean
function Restaurant.IsTomatoEggLoading()
    return Kitchen.IsTomatoEggLoading()
end

--- 进锅/颠锅动画是否正在进行
---@return boolean
function Restaurant.IsTomatoEggTossBusy()
    return Kitchen.IsTomatoEggTossBusy()
end

--- 离开操作台：清掉没做完的半成品
function Restaurant.CancelTomatoEgg()
    Kitchen.CancelTomatoEgg()
end

--- 每帧推进厨房可动道具（猪脚勾取动画）
---@param dt number
function Restaurant.UpdateKitchenProps(dt)
    Kitchen.UpdateProps(dt)
end

--- 更新猫的巡逻与看人行为
---@param cameraNode Node
---@param dt number
function Restaurant.UpdateCat(cameraNode, dt)
    Cat.Update(cameraNode, dt)
end

--- 更新三视图顾客的行走、朝向与视角切换
---@param cameraNode Node
---@param dt number
function Restaurant.UpdateCustomer(cameraNode, dt)
    Customer.Update(cameraNode, dt)
end

--- 收银台前是否有顾客在等点单
---@return boolean
function Restaurant.HasOrderingCustomer()
    return Customer.HasOrderingCustomer()
end

--- 收银完成：顾客端盘去座位、队列前移
---@param order string[]|nil 顾客点的菜名
---@return boolean
function Restaurant.ServeCustomer(order, sauce)
    return Customer.ServeFront(order, sauce)
end

return Restaurant
