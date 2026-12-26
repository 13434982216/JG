-- Game/BuildingManager.lua
-- 叠楼层 + 西侧全景玻璃双跑楼梯塔 + 分层硬装/软装实时 3D 建筑管理器：
--   · 1F 实时换装（地板 / 护墙板 / 天花灯带）+ 1F 西墙楼梯门洞精致暖木门套与发光指示牌；
--   · 西侧雨夜观景楼梯塔（x∈[-9.00,-6.58], z∈[-10.90,-4.08]，与东侧厨房附楼对称，距电线杆安全净距 0.30 m）：
--       双跑 U 型悬浮实木钢构楼梯、黄铜防滑条、踏步下隐藏暖光灯带、连续斜向木扶手、
--       通高落地观景玻璃幕墙、半层休息平台工业壁灯、顶层防坠黄铜安全护栏（叠新楼时自动接长！）；
--   · 2F / 3F / 4F 叠建主楼：红砖外立面、大面积暖光落地景观窗、层间腰线、侧面竖条霓虹招牌、
--       4 套硬装主题独立切换 + 4 套软装设施（卡座 / 威士忌水吧 / 灯笼打卡墙 / 可走出雨夜观景阳台）；
--   · 可升降顶层屋顶与霓虹招牌框，自动跟随最高层高度；
--   · 提供多层物理碰撞与连续楼梯斜坡高度采样给 Player.lua，丝滑上楼下楼零穿帮。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")
local DecalAtlas = require("urhox-libs/Rendering/DecalAtlas")
local RenovationState = require("Game.RenovationState")
local BuildingFurniture = require("Game.BuildingFurniture")
local ShopSignage = require("Game.ShopSignage")
local ChristmasDecor = require("Game.ChristmasDecor")
local WinterNightDecor = require("Game.WinterNightDecor")
local RainWeather = require("Game.RainWeather")

local BuildingManager = {}

-- ===== 与 HouseScene / Player / RainWeather 共享的几何常量（单一真相源） =====
BuildingManager.FLOOR_1_Y = 0.57
BuildingManager.FLOOR_2_Y = 6.40
BuildingManager.STORY_H = 4.00

-- 主楼平面边界（与 HouseScene 严格一致）
local MAIN_X0 = -6.58
local MAIN_X1 =  6.58
local MAIN_IX0 = -5.75
local MAIN_IX1 =  5.75
local MAIN_Z0 = -10.24
local MAIN_Z1 =  3.72
local MAIN_IZ0 = -9.60
local MAIN_IZ1 =  2.69

-- 西侧全景玻璃观景楼梯塔坐标（对称东侧后厨附楼，避让 x=-9.30 架空电线与 z=-11.46 后路缘石）
BuildingManager.STAIR_X0 = -9.00
BuildingManager.STAIR_X1 = -6.58
BuildingManager.STAIR_IX0 = -8.76
BuildingManager.STAIR_IX1 = -6.58
BuildingManager.STAIR_Z0 = -10.90
BuildingManager.STAIR_Z1 = -4.08
BuildingManager.STAIR_IZ0 = -10.66
BuildingManager.STAIR_IZ1 = -4.32

-- 楼梯内部三段 Z 边界：南端楼层平台 [-5.64, -4.32]、双跑斜段 [-9.46, -5.64]、北端半层平台 [-10.66, -9.46]
local LAND_SOUTH_Z0 = -5.64
local LAND_SOUTH_Z1 = -4.32
local FLIGHT_Z0 = -9.46
local FLIGHT_Z1 = -5.64
local LAND_NORTH_Z0 = -10.66
local LAND_NORTH_Z1 = -9.46

-- 东跑（上行朝 -Z）与西跑（上行朝 +Z）X 区间
local EAST_RUN_X0 = -7.60
local EAST_RUN_X1 = -6.58
local MID_RAIL_X  = -7.67
local WEST_RUN_X0 = -8.76
local WEST_RUN_X1 = -7.74

-- 每层西墙楼梯门洞（严格落在南端平台 Z 范围内）
BuildingManager.STAIR_DOOR_Z0 = -5.58
BuildingManager.STAIR_DOOR_Z1 = -4.38
BuildingManager.STAIR_DOOR_H  = 2.45

local BALCONY_DOOR_X0 = -1.25
local BALCONY_DOOR_X1 =  1.25
local BALCONY_X0 = -5.18
local BALCONY_X1 =  5.18
local BALCONY_Z1 =  5.08

-- ===== 模块状态 =====
---@type Scene|nil
local scene_
---@type Node|nil
local rootNode_
---@type Node|nil
local floor1FloorNode_
---@type Node|nil
local floor1WallNode_
---@type Node|nil
local floor1GlowNode_
---@type (fun(topFloor: integer, mainRoofY: number, stairRoofY: number))|nil
local onStructureChange_

---@type DecalAtlas|nil
local signAtlas_
---@type table<string, Material>
local baseMats_ = {}
---@type table<string, Material>
local pinkOverrideMats_ = {}
---@type table<string, Material>
local xmasOverrideMats_ = {}
---@class ThemeMatSet
---@field floor Material
---@field wall Material
---@field glow Material
---@field ceiling Material
---@field lightColor Color
---@type table<string, ThemeMatSet>
local themeMats_ = {}

---@class LayerBlock
---@field minX number
---@field minZ number
---@field maxX number
---@field maxZ number
---@field minY number
---@field maxY number

---@type LayerBlock[]
local dynamicBlocks_ = {}

-- ===== 高度计算工具 =====

---@param floor integer
---@return number
function BuildingManager.GetFloorY(floor)
    if floor <= 1 then
        return BuildingManager.FLOOR_1_Y
    end
    return BuildingManager.FLOOR_2_Y + (floor - 2) * BuildingManager.STORY_H
end

---@param floor integer 起始层 k（1..topFloor-1）
---@return number 该层段北端半层休息平台高度
function BuildingManager.GetHalfY(floor)
    return (BuildingManager.GetFloorY(floor) + BuildingManager.GetFloorY(floor + 1)) * 0.5
end

---@param topFloor? integer
---@return number
function BuildingManager.GetMainRoofY(topFloor)
    local tf = topFloor or RenovationState.GetBuiltFloors()
    if tf <= 1 then
        return BuildingManager.FLOOR_2_Y
    end
    return BuildingManager.GetFloorY(tf) + BuildingManager.STORY_H
end

---@param topFloor? integer
---@return number
function BuildingManager.GetStairRoofY(topFloor)
    local tf = topFloor or RenovationState.GetBuiltFloors()
    if tf <= 1 then
        return 0.0
    end
    return BuildingManager.GetFloorY(tf) + 3.45
end

---@return integer
function BuildingManager.GetTopFloor()
    return RenovationState.GetBuiltFloors()
end

---@param feetY number
---@return integer
function BuildingManager.GetFloorAtY(feetY)
    local tf = RenovationState.GetBuiltFloors()
    local best = 1
    local bestD = math.abs(feetY - BuildingManager.GetFloorY(1))
    for f = 2, tf do
        local d = math.abs(feetY - BuildingManager.GetFloorY(f))
        if d < bestD then
            bestD = d
            best = f
        end
    end
    return best
end

---@param px number
---@param pz number
---@param feetY number
---@return string
function BuildingManager.GetLocationBadge(px, pz, feetY)
    if px < BuildingManager.STAIR_X1 + 0.05 and px > BuildingManager.STAIR_X0 - 0.1
        and pz >= BuildingManager.STAIR_Z0 and pz <= BuildingManager.STAIR_Z1 then
        local tf = RenovationState.GetBuiltFloors()
        if pz < LAND_SOUTH_Z0 + 0.05 then
            -- 位于双跑斜段或北端半层平台：始终明确显示所在楼层区间
            for k = 1, tf - 1 do
                local y0 = BuildingManager.GetFloorY(k)
                local y1 = BuildingManager.GetFloorY(k + 1)
                if feetY >= y0 - 0.20 and feetY <= y1 + 0.20 then
                    return string.format("%dF↔%dF 楼梯", k, k + 1)
                end
            end
        end
        local f = BuildingManager.GetFloorAtY(feetY)
        return string.format("%dF 楼梯口", f)
    end
    local f = BuildingManager.GetFloorAtY(feetY)
    if f >= 2 and pz > 3.65 and RenovationState.HasFurniture(f, "balcony") then
        return string.format("%dF 观景阳台", f)
    end
    local def = RenovationState.GetFloorDef(f)
    return def ~= nil and (def.short .. (f == 1 and " 主厅" or (f == 2 and " 雅座" or (f == 3 and " 阁楼" or " 顶层")))) or (tostring(f) .. "F")
end

--- 返回某楼层入口推荐传送站位（位于该层主楼西门洞内侧，朝向大厅内部）
---@param floor integer
---@return number x, number z, number y, number yaw
function BuildingManager.GetFloorSpawn(floor)
    local f = math.max(1, math.min(RenovationState.GetBuiltFloors(), floor))
    if f == 1 then
        return -4.65, -4.95, BuildingManager.FLOOR_1_Y, -math.pi * 0.5
    end
    return -4.65, -4.95, BuildingManager.GetFloorY(f), -math.pi * 0.5
end

-- ===== 几何构建辅助 =====

---@param b PropBuilder
---@param mat string
---@param x number
---@param y number
---@param z number
---@param w number
---@param h number
---@param d number
---@param castShadows? boolean
local function Box(b, mat, x, y, z, w, h, d, castShadows)
    b:Add(mat, BoxGeometry(w, h, d):Translate(x, y, z), {
        color = Color.WHITE, castShadows = castShadows ~= false,
    })
end

---@param b PropBuilder
---@param mat string
---@param x number
---@param y number
---@param z number
---@param w number
---@param h number
---@param d number
---@param chamfer? number
---@param castShadows? boolean
local function CBox(b, mat, x, y, z, w, h, d, chamfer, castShadows)
    b:Add(mat, ChamferBoxGeometry(w, h, d, chamfer or 0.010):Translate(x, y, z), {
        color = Color.WHITE, castShadows = castShadows ~= false,
    })
end

---@param b PropBuilder
---@param mat string
---@param geo ProceduralGeometry
---@param castShadows? boolean
local function Geo(b, mat, geo, castShadows)
    b:Add(mat, geo, { color = Color.WHITE, castShadows = castShadows ~= false })
end

---@param b PropBuilder
---@param mat string
---@param from Vector3
---@param to Vector3
---@param radius number
---@param sides? integer
local function Tube(b, mat, from, to, radius, sides)
    local dir = to - from
    local len = dir:Length()
    if len < 1e-4 then
        return
    end
    local mid = (from + to) * 0.5
    local rot = Quaternion(Vector3.UP, dir / len)
    Geo(b, mat, CylinderGeometry(radius, radius, len, sides or 10)
        :ApplyQuaternion(rot):Translate(mid.x, mid.y, mid.z))
end

--- 两点之间的矩形斜梁（供楼梯钢斜梁使用）
---@param b PropBuilder
---@param mat string
---@param from Vector3
---@param to Vector3
---@param width number
---@param height number
local function Beam(b, mat, from, to, width, height)
    local dir = to - from
    local len = dir:Length()
    if len < 1e-4 then
        return
    end
    local mid = (from + to) * 0.5
    local rot = Quaternion(Vector3(0, 0, 1), dir / len)
    Geo(b, mat, ChamferBoxGeometry(width, height, len, 0.006)
        :ApplyQuaternion(rot):Translate(mid.x, mid.y, mid.z))
end

---@param color Color
---@param roughness number
---@param metallic? number
---@param emissive? Color
---@param transparent? boolean
---@return Material
local function MakeSolidMat(color, roughness, metallic, emissive, transparent)
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", transparent
        and "Techniques/PBR/PBRNoTextureAlpha.xml" or "Techniques/PBR/PBRNoTexture.xml"))
    m:SetShaderParameter("MatDiffColor", Variant(color))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.42, 0.42, 0.48, 1.0)))
    m:SetShaderParameter("Metallic", Variant(metallic or 0.0))
    m:SetShaderParameter("Roughness", Variant(roughness))
    if emissive ~= nil then
        m:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    return m
end

---@param texPath string
---@param roughness number
---@param diffColor? Color
---@param tileU? number
---@param tileV? number
---@param emissive? Color
---@return Material
local function MakeTexturedMat(texPath, roughness, diffColor, tileU, tileV, emissive)
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    m:SetTexture(TU_DIFFUSE, cache:GetResource("Texture2D", texPath))
    m:SetShaderParameter("MatDiffColor", Variant(diffColor or Color(1, 1, 1, 1)))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.32, 0.32, 0.35, 1.0)))
    m:SetShaderParameter("Metallic", Variant(0.0))
    m:SetShaderParameter("Roughness", Variant(roughness))
    if tileU ~= nil or tileV ~= nil then
        m:SetShaderParameter("UOffset", Variant(Vector4(tileU or 1.0, 0.0, 0.0, 0.0)))
        m:SetShaderParameter("VOffset", Variant(Vector4(0.0, tileV or 1.0, 0.0, 0.0)))
    end
    if emissive ~= nil then
        m:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    return m
end

-- ===== 楼层标识贴花图集（高清暖木发光牌） =====
local function CreateSignAtlas()
    signAtlas_ = DecalAtlas.new({ size = 1024 })

    ---@param id string
    ---@param topText string
    ---@param subText string
    ---@param bgColor any
    ---@param borderColor any
    ---@param textColor any
    local function AddPlaque(id, topText, subText, bgColor, borderColor, textColor)
        signAtlas_:Add(id, 480, 180, function(vg, w, h)
            nvgBeginPath(vg)
            nvgRect(vg, 0, 0, w, h)
            nvgFillColor(vg, bgColor)
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgRect(vg, 9, 9, w - 18, h - 18)
            nvgStrokeColor(vg, borderColor)
            nvgStrokeWidth(vg, 5)
            nvgStroke(vg)
            DecalAtlas.Text(vg, topText, w * 0.5, h * 0.40,
                { size = 56, spacing = 4, color = textColor })
            DecalAtlas.Text(vg, subText, w * 0.5, h * 0.76,
                { size = 28, spacing = 6, color = borderColor })
        end)
    end

    local woodBg = nvgRGBA(44, 26, 16, 255)
    local gold = nvgRGBA(228, 178, 86, 255)
    local cream = nvgRGBA(255, 244, 212, 255)

    AddPlaque("stair_up", "楼上雅座  ↑", "UPSTAIRS · STAIRS", woodBg, gold, cream)
    AddPlaque("floor_1", "1F  烧烤主厅", "BBQ BAR & KITCHEN", woodBg, gold, cream)
    AddPlaque("floor_2", "2F  观景雅座", "RAINY VIEW LOUNGE", woodBg, gold, cream)
    AddPlaque("floor_3", "3F  空中阁楼", "NEON SKY LOFT", nvgRGBA(28, 32, 56, 255),
        nvgRGBA(120, 216, 255, 255), nvgRGBA(240, 248, 255, 255))
    AddPlaque("floor_4", "4F  星空顶层", "STARLIGHT ROOF CLUB", nvgRGBA(52, 22, 34, 255),
        nvgRGBA(255, 206, 112, 255), nvgRGBA(255, 246, 224, 255))
    AddPlaque("stair_guide", "↑ 上行  ·  下行 ↓", "WATCH YOUR STEP", woodBg, gold, cream)

    signAtlas_:Bake()
    local shared = signAtlas_:CreateSharedMaterial()
    -- 使用微发光或标准材质，保证室内暗光下文字依然清晰明亮
    local neon = Material:new()
    if neon:SetSurfaceShader("Shaders/BLGL/NeonDecal.shader") then
        neon:SetSurfaceTexture("atlas", shared:GetSurfaceTexture("atlas"))
        neon:SetSurfaceTexture("entry_table", shared:GetSurfaceTexture("entry_table"))
        neon:SetShaderParameter("atlas_size", Variant(Vector2(1024, 1024)))
        neon:SetShaderParameter("glow", Variant(1.25))
        neon:SetDepthBias(BiasParameters(-0.00001, -1.0))
        baseMats_["signDecal"] = neon
    else
        baseMats_["signDecal"] = shared
    end
end

-- ===== 共享建筑与 4 套硬装主题材质初始化 =====
local function InitMaterials()
    baseMats_["mortar"] = MakeSolidMat(Color(0.075, 0.055, 0.082, 1.0), 0.91)
    baseMats_["brickA"] = MakeSolidMat(Color(0.22, 0.075, 0.085, 1.0), 0.86)
    baseMats_["brickB"] = MakeSolidMat(Color(0.29, 0.09, 0.10, 1.0), 0.83)
    baseMats_["brickC"] = MakeSolidMat(Color(0.17, 0.065, 0.085, 1.0), 0.90)
    baseMats_["base"] = MakeSolidMat(Color(0.11, 0.12, 0.17, 1.0), 0.72)
    baseMats_["frame"] = MakeSolidMat(Color(0.035, 0.045, 0.07, 1.0), 0.36, 0.55)
    baseMats_["red"] = MakeSolidMat(Color(0.60, 0.075, 0.095, 1.0), 0.56, 0.0, Color(0.12, 0.012, 0.008, 1.0))
    baseMats_["redGlow"] = MakeSolidMat(Color(1.0, 0.18, 0.08, 1.0), 0.32, 0.0, Color(2.4, 0.18, 0.06, 1.0))
    baseMats_["warmGlow"] = MakeSolidMat(Color(1.0, 0.56, 0.20, 1.0), 0.30, 0.0, Color(2.6, 1.15, 0.28, 1.0))
    baseMats_["stepGlow"] = MakeSolidMat(Color(1.0, 0.62, 0.24, 1.0), 0.32, 0.0, Color(2.0, 0.92, 0.24, 1.0))
    baseMats_["cyanGlow"] = MakeSolidMat(Color(0.42, 0.86, 1.0, 1.0), 0.30, 0.0, Color(0.45, 1.65, 2.30, 1.0))
    baseMats_["glass"] = MakeSolidMat(Color(0.50, 0.72, 0.84, 0.18), 0.10, 0.16, nil, true)
    baseMats_["glassClear"] = MakeSolidMat(Color(0.66, 0.82, 0.88, 0.22), 0.08, 0.15, nil, true)
    baseMats_["glassWarm"] = MakeSolidMat(Color(1.0, 0.68, 0.32, 0.38), 0.16, 0.0, Color(0.85, 0.42, 0.12, 1.0), true)
    baseMats_["brass"] = TextureBaker.CreateMaterial("brass", { vertexColor = true })
    baseMats_["steel"] = TextureBaker.CreateMaterial("steel_bare", { vertexColor = true, roughnessScale = 0.65 })
    baseMats_["roof"] = TextureBaker.CreateMaterial("corrugated_roof", {
        vertexColor = true, uvMeters = Vector2(13.5, 13.75), color = Color(0.20, 0.21, 0.26, 1.0),
    })
    baseMats_["woodDark"] = TextureBaker.CreateMaterial("wood_dark", {
        vertexColor = true, color = Color(0.46, 0.27, 0.14, 1.0),
    })
    baseMats_["woodLight"] = TextureBaker.CreateMaterial("wood_pallet", {
        vertexColor = true, color = Color(0.72, 0.48, 0.26, 1.0),
    })
    baseMats_["stairTread"] = baseMats_["woodLight"]
    baseMats_["marbleTop"] = MakeSolidMat(Color(0.86, 0.84, 0.80, 1.0), 0.18, 0.08)
    baseMats_["cushion"] = MakeSolidMat(Color(0.56, 0.15, 0.15, 1.0), 0.78)
    baseMats_["porcelain"] = MakeSolidMat(Color(0.88, 0.85, 0.78, 1.0), 0.36)
    baseMats_["leaf"] = MakeSolidMat(Color(0.10, 0.26, 0.10, 1.0), 0.78)
    baseMats_["leafLight"] = MakeSolidMat(Color(0.18, 0.38, 0.14, 1.0), 0.76)
    baseMats_["bottleGreen"] = MakeSolidMat(Color(0.05, 0.16, 0.09, 1.0), 0.08)
    baseMats_["bottleAmber"] = MakeSolidMat(Color(0.32, 0.12, 0.02, 1.0), 0.08)
    baseMats_["bottleRed"] = MakeSolidMat(Color(0.22, 0.03, 0.04, 1.0), 0.08)
    baseMats_["bottleBlue"] = MakeSolidMat(Color(0.05, 0.12, 0.28, 1.0), 0.08)
    baseMats_["lanternRed"] = MakeSolidMat(Color(0.95, 0.24, 0.14, 1.0), 0.45, 0.0, Color(1.90, 0.34, 0.12, 1.0))
    baseMats_["lanternCream"] = MakeSolidMat(Color(1.0, 0.88, 0.68, 1.0), 0.45, 0.0, Color(1.65, 1.15, 0.56, 1.0))
    baseMats_["posterArt1"] = MakeTexturedMat("image/bbq_poster_food1.jpg", 0.62)
    baseMats_["posterArt2"] = MakeTexturedMat("image/bbq_poster_food2.jpg", 0.62)
    baseMats_["shopSign"] = ShopSignage.GetSignMaterial()

    -- 4 套硬装主题材质（地板 + 墙面 + 发光灯带 + 天花 + 室内光照色）
    themeMats_["warm_wood"] = {
        floor = TextureBaker.CreateMaterial("wood_dark", {
            vertexColor = true, uvMeters = Vector2(11.9, 12.7), color = Color(0.58, 0.36, 0.20, 1.0),
        }),
        wall = TextureBaker.CreateMaterial("wood_dark", {
            vertexColor = true, uvMeters = Vector2(12.0, 4.0), color = Color(0.46, 0.29, 0.16, 1.0),
        }),
        glow = MakeSolidMat(Color(1.0, 0.52, 0.16, 1.0), 0.32, 0.0, Color(2.6, 1.05, 0.24, 1.0)),
        ceiling = MakeSolidMat(Color(0.30, 0.19, 0.13, 1.0), 0.82),
        lightColor = Color(1.0, 0.54, 0.22, 1.0),
    }
    themeMats_["kyoto_izakaya"] = {
        floor = TextureBaker.CreateMaterial("wood_pallet", {
            vertexColor = true, uvMeters = Vector2(11.9, 12.7), color = Color(0.84, 0.66, 0.42, 1.0),
        }),
        wall = TextureBaker.CreateMaterial("concrete_dirty", {
            vertexColor = true, uvMeters = Vector2(12.0, 4.0), color = Color(0.86, 0.80, 0.68, 1.0), roughnessScale = 0.90,
        }),
        glow = MakeSolidMat(Color(1.0, 0.78, 0.42, 1.0), 0.32, 0.0, Color(2.4, 1.55, 0.62, 1.0)),
        ceiling = MakeSolidMat(Color(0.54, 0.38, 0.22, 1.0), 0.78),
        lightColor = Color(1.0, 0.74, 0.44, 1.0),
    }
    themeMats_["cyber_night"] = {
        floor = TextureBaker.CreateMaterial("concrete_dirty", {
            vertexColor = true, uvMeters = Vector2(11.9, 12.7), color = Color(0.24, 0.27, 0.36, 1.0), roughnessScale = 0.42,
        }),
        wall = TextureBaker.CreateMaterial("steel_dark", {
            vertexColor = true, uvMeters = Vector2(12.0, 4.0), color = Color(0.18, 0.22, 0.38, 1.0), roughnessScale = 0.55,
        }),
        glow = MakeSolidMat(Color(0.36, 0.88, 1.0, 1.0), 0.28, 0.0, Color(0.52, 1.95, 2.65, 1.0)),
        ceiling = MakeSolidMat(Color(0.10, 0.12, 0.22, 1.0), 0.70),
        lightColor = Color(0.66, 0.78, 1.0, 1.0),
    }
    themeMats_["luxury_brick"] = {
        floor = TextureBaker.CreateMaterial("wood_dark", {
            vertexColor = true, uvMeters = Vector2(11.9, 12.7), color = Color(0.46, 0.20, 0.15, 1.0), roughnessScale = 0.48,
        }),
        wall = TextureBaker.CreateMaterial("brick", {
            vertexColor = true, uvMeters = Vector2(12.0, 4.0), color = Color(0.54, 0.20, 0.20, 1.0), roughnessScale = 0.82,
        }),
        glow = MakeSolidMat(Color(1.0, 0.82, 0.44, 1.0), 0.28, 0.0, Color(2.65, 1.85, 0.65, 1.0)),
        ceiling = MakeSolidMat(Color(0.22, 0.11, 0.11, 1.0), 0.76),
        lightColor = Color(1.0, 0.76, 0.42, 1.0),
    }
    -- 整栋「樱花粉白甜梦」专属室内硬装（真实受室内暖灯光照亮，呈现层次光影）：
    themeMats_["sakura_pink"] = {
        floor = MakeTexturedMat("image/renovation/tex_sakura_wood_floor.png", 0.42,
            Color(1.0, 0.98, 0.96, 1.0), 6.0, 6.0, Color(0.05, 0.04, 0.03, 1.0)),
        wall = MakeTexturedMat("image/renovation/tex_white_stucco_wall.png", 0.66,
            Color(1.00, 0.64, 0.79, 1.0), 6.0, 2.0, Color(0.18, 0.075, 0.14, 1.0)),
        glow = MakeSolidMat(Color(1.0, 0.44, 0.74, 1.0), 0.25, 0.0, Color(2.55, 0.68, 1.52, 1.0)),
        ceiling = MakeSolidMat(Color(1.00, 1.00, 1.00, 1.0), 0.65, 0.0, Color(0.24, 0.28, 0.34, 1.0)),
        lightColor = Color(1.0, 0.88, 0.92, 1.0),
    }

    -- 整栋「樱花粉白甜梦」专属外墙与构件覆盖表（克制自发光，由黑夜洗墙灯与跨街灯串真实照出明暗层次！）
    pinkOverrideMats_["mortar"] = MakeTexturedMat("image/renovation/tex_white_stucco_wall.png", 0.62,
        Color(1.00, 0.62, 0.78, 1.0), 5.0, 2.0, Color(0.19, 0.075, 0.14, 1.0))
    pinkOverrideMats_["base"] = MakeTexturedMat("image/renovation/tex_cream_white_floor.png", 0.38,
        Color(1.00, 1.00, 1.00, 1.0), 3.0, 3.0, Color(0.14, 0.18, 0.24, 1.0))
    pinkOverrideMats_["roof"] = MakeSolidMat(Color(1.00, 0.50, 0.70, 1.0), 0.52, 0.0, Color(0.14, 0.05, 0.10, 1.0))
    pinkOverrideMats_["steel"] = MakeSolidMat(Color(1.00, 1.00, 1.00, 1.0), 0.36, 0.10, Color(0.24, 0.30, 0.38, 1.0))
    pinkOverrideMats_["woodLight"] = MakeSolidMat(Color(1.00, 1.00, 1.00, 1.0), 0.38, 0.0, Color(0.22, 0.27, 0.34, 1.0))
    pinkOverrideMats_["stairTread"] = MakeTexturedMat("image/renovation/tex_sakura_wood_floor.png", 0.42,
        Color(1.00, 0.98, 0.96, 1.0), 2.5, 2.5, Color(0.05, 0.04, 0.03, 1.0))
    pinkOverrideMats_["woodDark"] = MakeSolidMat(Color(1.00, 0.36, 0.62, 1.0), 0.48, 0.0, Color(0.12, 0.03, 0.08, 1.0))
    pinkOverrideMats_["glass"] = MakeSolidMat(Color(1.00, 0.97, 0.99, 0.13), 0.08, 0.14, nil, true)
    pinkOverrideMats_["glassClear"] = MakeSolidMat(Color(1.00, 0.97, 0.99, 0.17), 0.08, 0.14, nil, true)

    -- 整栋「圣诞冬日童话」专属室内硬装：
    -- 温润复古红杉暖木地板 × 北欧复古沉稳松林墨绿护墙板 × 初雪纯白天花 × 圣诞暖金氛围灯带
    themeMats_["christmas_wonder"] = {
        floor = MakeTexturedMat("image/renovation/tex_sakura_wood_floor.png", 0.44,
            Color(0.86, 0.60, 0.42, 1.0), 6.0, 6.0, Color(0.045, 0.025, 0.012, 1.0)),
        wall = MakeTexturedMat("image/renovation/tex_white_stucco_wall.png", 0.68,
            Color(0.06, 0.26, 0.145, 1.0), 6.0, 2.0, Color(0.012, 0.052, 0.028, 1.0)),
        glow = MakeSolidMat(Color(1.00, 0.84, 0.34, 1.0), 0.22, 0.0, Color(2.55, 1.82, 0.48, 1.0)),
        ceiling = MakeSolidMat(Color(1.00, 1.00, 1.00, 1.0), 0.62, 0.0, Color(0.24, 0.28, 0.34, 1.0)),
        lightColor = Color(1.00, 0.84, 0.56, 1.0),
    }

    -- 整栋「圣诞冬日童话」专属外墙与构件覆盖表（真实受黑夜洗墙暖光、圣诞树灯与跨街灯串照亮，戏剧明暗感拉满！）
    xmasOverrideMats_["mortar"] = MakeTexturedMat("image/renovation/tex_white_stucco_wall.png", 0.64,
        Color(0.72, 0.068, 0.078, 1.0), 5.0, 2.0, Color(0.10, 0.008, 0.010, 1.0))
    xmasOverrideMats_["base"] = MakeTexturedMat("image/renovation/tex_cream_white_floor.png", 0.38,
        Color(1.00, 1.00, 1.00, 1.0), 3.0, 3.0, Color(0.14, 0.18, 0.24, 1.0))
    xmasOverrideMats_["roof"] = MakeSolidMat(Color(1.00, 1.00, 1.00, 1.0), 0.56, 0.0, Color(0.20, 0.25, 0.32, 1.0))
    xmasOverrideMats_["steel"] = MakeSolidMat(Color(1.00, 1.00, 1.00, 1.0), 0.36, 0.10, Color(0.22, 0.28, 0.36, 1.0))
    xmasOverrideMats_["woodLight"] = MakeSolidMat(Color(1.00, 1.00, 1.00, 1.0), 0.38, 0.0, Color(0.20, 0.25, 0.32, 1.0))
    xmasOverrideMats_["stairTread"] = MakeTexturedMat("image/renovation/tex_sakura_wood_floor.png", 0.44,
        Color(0.86, 0.62, 0.42, 1.0), 2.5, 2.5, Color(0.045, 0.028, 0.014, 1.0))
    xmasOverrideMats_["woodDark"] = MakeSolidMat(Color(0.05, 0.24, 0.125, 1.0), 0.50, 0.0, Color(0.008, 0.036, 0.016, 1.0))
    xmasOverrideMats_["glass"] = MakeSolidMat(Color(0.95, 0.99, 1.00, 0.14), 0.08, 0.14, nil, true)
    xmasOverrideMats_["glassClear"] = MakeSolidMat(Color(0.95, 0.99, 1.00, 0.18), 0.08, 0.14, nil, true)
end

--- 返回当前整栋主题生效的建筑基础材质表（粉白 / 圣诞主题自动替换掉全部灰色/暗褐纹理材质！）
---@return table<string, Material>
local function GetActiveBaseMats()
    local style = RenovationState.GetWholeStyle()
    local overrides = nil
    if style == "sakura_pink" then
        overrides = pinkOverrideMats_
    elseif style == "christmas_wonder" then
        overrides = xmasOverrideMats_
    else
        return baseMats_
    end
    ---@type table<string, Material>
    local out = {}
    for k, v in pairs(baseMats_) do
        out[k] = v
    end
    for k, v in pairs(overrides) do
        out[k] = v
    end
    return out
end

--- 根据整栋外观主题（classic_red / sakura_pink / christmas_wonder）同步更新砖饰、窗框、雨棚、霓虹与软包配色
local function ApplyWholeStyleToBaseMats()
    local style = RenovationState.GetWholeStyle()
    ---@param key string
    ---@param diff Color
    ---@param em? Color
    local function SetMat(key, diff, em)
        local m = baseMats_[key]
        if m == nil then
            return
        end
        m:SetShaderParameter("MatDiffColor", Variant(diff))
        m:SetShaderParameter("MatEmissiveColor", Variant(em or Color(0.0, 0.0, 0.0, 1.0)))
    end

    if style == "sakura_pink" then
        -- 粉墙×纯雪白线脚体系（克制自发光，由真实黑夜灯光照出温柔立体明暗！）
        SetMat("brickA",       Color(1.00, 0.50, 0.70, 1.0), Color(0.16, 0.05, 0.11, 1.0))
        SetMat("brickB",       Color(1.00, 1.00, 1.00, 1.0), Color(0.28, 0.34, 0.42, 1.0))
        SetMat("brickC",       Color(1.00, 0.40, 0.64, 1.0), Color(0.13, 0.04, 0.09, 1.0))
        SetMat("frame",        Color(1.00, 1.00, 1.00, 1.0), Color(0.26, 0.32, 0.40, 1.0))
        SetMat("red",          Color(1.00, 0.32, 0.60, 1.0), Color(0.16, 0.03, 0.09, 1.0))
        SetMat("redGlow",      Color(1.00, 0.42, 0.74, 1.0), Color(2.55, 0.62, 1.48, 1.0))
        SetMat("stepGlow",     Color(1.00, 0.46, 0.76, 1.0), Color(2.35, 0.68, 1.42, 1.0))
        SetMat("cushion",      Color(1.00, 0.36, 0.64, 1.0), Color(0.12, 0.025, 0.07, 1.0))
        SetMat("lanternRed",   Color(1.00, 0.40, 0.68, 1.0), Color(2.25, 0.60, 1.30, 1.0))
        SetMat("lanternCream", Color(1.00, 0.99, 1.00, 1.0), Color(1.95, 1.88, 1.92, 1.0))
    elseif style == "christmas_wonder" then
        -- 圣诞冬日童话体系（克制自发光，靠真实暖金灯线与洗墙光勾勒立体暗影与圣诞暖光！）
        SetMat("brickA",       Color(0.055, 0.24, 0.125, 1.0), Color(0.008, 0.035, 0.016, 1.0))
        SetMat("brickB",       Color(1.00, 1.00, 1.00, 1.0),   Color(0.26, 0.32, 0.40, 1.0))
        SetMat("brickC",       Color(0.56, 0.05, 0.06, 1.0),   Color(0.07, 0.005, 0.006, 1.0))
        SetMat("frame",        Color(1.00, 1.00, 1.00, 1.0),   Color(0.25, 0.31, 0.39, 1.0))
        SetMat("red",          Color(0.80, 0.068, 0.082, 1.0), Color(0.12, 0.008, 0.010, 1.0))
        SetMat("redGlow",      Color(1.00, 0.82, 0.30, 1.0),   Color(2.65, 1.88, 0.46, 1.0))
        SetMat("stepGlow",     Color(1.00, 0.84, 0.34, 1.0),   Color(2.45, 1.72, 0.44, 1.0))
        SetMat("cushion",      Color(0.72, 0.075, 0.09, 1.0),  Color(0.09, 0.008, 0.010, 1.0))
        SetMat("lanternRed",   Color(0.96, 0.14, 0.14, 1.0),   Color(2.35, 0.22, 0.16, 1.0))
        SetMat("lanternCream", Color(1.00, 0.90, 0.56, 1.0),   Color(2.25, 1.65, 0.58, 1.0))
    else
        SetMat("mortar",       Color(0.075, 0.055, 0.082, 1.0))
        SetMat("brickA",       Color(0.22, 0.075, 0.085, 1.0))
        SetMat("brickB",       Color(0.29, 0.09, 0.10, 1.0))
        SetMat("brickC",       Color(0.17, 0.065, 0.085, 1.0))
        SetMat("frame",        Color(0.035, 0.045, 0.07, 1.0))
        SetMat("red",          Color(0.60, 0.075, 0.095, 1.0), Color(0.12, 0.012, 0.008, 1.0))
        SetMat("redGlow",      Color(1.0, 0.18, 0.08, 1.0),    Color(2.4, 0.18, 0.06, 1.0))
        SetMat("stepGlow",     Color(1.0, 0.62, 0.24, 1.0),    Color(2.0, 0.92, 0.24, 1.0))
        SetMat("cushion",      Color(0.56, 0.15, 0.15, 1.0))
        SetMat("lanternRed",   Color(0.95, 0.24, 0.14, 1.0),   Color(1.90, 0.34, 0.12, 1.0))
        SetMat("lanternCream", Color(1.0, 0.88, 0.68, 1.0),    Color(1.65, 1.15, 0.56, 1.0))
    end
end

--- 应用 1F 独立节点的硬装主题材质（实时无闪烁切换；遍历全部子几何体槽位，防止多材质合批遗漏侧墙！）
local function ApplyFloor1Theme()
    local tk = RenovationState.GetFloorTheme(1)
    local tset = themeMats_[tk] or themeMats_["warm_wood"]
    ---@param sm StaticModel|nil
    ---@param mat Material
    local function ApplyAllSlots(sm, mat)
        if sm == nil then
            return
        end
        local n = sm:GetNumGeometries()
        if n <= 0 then
            sm:SetMaterial(0, mat)
        else
            for g = 0, n - 1 do
                sm:SetMaterial(g, mat)
            end
        end
    end
    ---@param node Node|nil
    ---@param mat Material
    local function Swap(node, mat)
        if node == nil then
            return
        end
        ApplyAllSlots(node:GetComponent("StaticModel") --[[@as StaticModel|nil]], mat)
        local children = node:GetChildren(true)
        for i = 1, #children do
            ApplyAllSlots(children[i]:GetComponent("StaticModel") --[[@as StaticModel|nil]], mat)
        end
    end
    Swap(floor1FloorNode_, tset.floor)
    Swap(floor1WallNode_, tset.wall)
    Swap(floor1GlowNode_, tset.glow)
end

--- 为某块砖面补上立面错缝砖块装饰（带稀疏节奏，兼顾细节与性能）
---@param b PropBuilder
---@param x number
---@param y0 number
---@param y1 number
---@param z0 number
---@param z1 number
---@param alongX boolean true=正/背面(沿X铺,z为法线面), false=侧面(沿Z铺,x为法线面)
local function AddBrickAccentRows(b, x, y0, y1, z0, z1, alongX)
    local y = y0 + 0.16
    local row = 0
    while y < y1 - 0.14 do
        local mat = (row % 3 == 0) and "brickA" or ((row % 3 == 1) and "brickB" or "brickC")
        if alongX then
            local len = z1 - z0
            if len > 0.3 then
                Box(b, mat, (z0 + z1) * 0.5, y, x, len, 0.20, 0.055)
            end
        else
            local len = z1 - z0
            if len > 0.3 then
                Box(b, mat, x, y, (z0 + z1) * 0.5, 0.055, 0.20, len)
            end
        end
        row = row + 1
        y = y + 0.28
    end
end

--- 在西墙门洞处添加暖木门套 + 门槛平接板 + 内外两块高清发光门牌
---@param b PropBuilder
---@param floor integer
---@param floorY number
---@param innerPlaque string 店内侧牌名（1F 为 "stair_up"，2F+ 为 "floor_k"）
---@param stairPlaque string 楼梯间侧牌名（"floor_k"）
local function AddStairDoorTrim(b, floor, floorY, innerPlaque, stairPlaque)
    local dz0 = BuildingManager.STAIR_DOOR_Z0
    local dz1 = BuildingManager.STAIR_DOOR_Z1
    local dMidZ = (dz0 + dz1) * 0.5
    local dW = dz1 - dz0
    local dTop = floorY + BuildingManager.STAIR_DOOR_H

    -- 门槛通道平接地板（精准跨在西墙厚度 [-6.56, -5.76] 之间，顶面微凸 6mm 形成真实实木过门石，零共面闪烁）
    CBox(b, "stairTread", -6.16, floorY - 0.024, dMidZ, 0.80, 0.06, dW + 0.04, 0.006)
    -- 门洞两侧竖木门框与顶部横木门楣（跨通墙厚，视觉厚重高级）
    CBox(b, "woodDark", -6.16, floorY + BuildingManager.STAIR_DOOR_H * 0.5, dz0 - 0.04,
        0.94, BuildingManager.STAIR_DOOR_H + 0.06, 0.09, 0.008)
    CBox(b, "woodDark", -6.16, floorY + BuildingManager.STAIR_DOOR_H * 0.5, dz1 + 0.04,
        0.94, BuildingManager.STAIR_DOOR_H + 0.06, 0.09, 0.008)
    CBox(b, "woodDark", -6.16, dTop + 0.05, dMidZ, 0.94, 0.12, dW + 0.18, 0.010)
    -- 门楣内侧嵌一根精致暖光导引条
    Box(b, "stepGlow", -5.73, dTop - 0.02, dMidZ, 0.03, 0.035, dW - 0.10, false)

    -- 门洞上方发光木牌（店内侧朝 +X，楼梯间侧朝 -X）
    if signAtlas_ ~= nil then
        local da = signAtlas_ --[[@as any]]
        local signY = dTop + 0.34
        -- 店内侧牌
        CBox(b, "woodDark", -5.72, signY, dMidZ, 0.04, 0.42, 1.12, 0.006)
        Geo(b, "signDecal",
            da:MapUV(da:Plane(innerPlaque, 0.35), innerPlaque)
                :ApplyQuaternion(Quaternion(Vector3(0, 0, -1), Vector3(1, 0, 0)))
                :Translate(-5.695, signY, dMidZ), false)
        -- 楼梯间侧牌
        CBox(b, "woodDark", -6.61, signY, dMidZ, 0.04, 0.42, 1.12, 0.006)
        Geo(b, "signDecal",
            da:MapUV(da:Plane(stairPlaque, 0.35), stairPlaque)
                :ApplyQuaternion(Quaternion(Vector3(0, 0, -1), Vector3(-1, 0, 0)))
                :Translate(-6.635, signY, dMidZ), false)
    end
end

-- ===== 1. 西侧雨夜全景玻璃双跑楼梯塔 =====
---@param parent Node
---@param topFloor integer
local function BuildStairTower(parent, topFloor)
    local b = PropBuilder.new()
    local bGlass = PropBuilder.new()

    local x0 = BuildingManager.STAIR_X0     -- -9.00
    local x1 = BuildingManager.STAIR_X1     -- -6.58
    local ix0 = BuildingManager.STAIR_IX0   -- -8.76
    local ix1 = BuildingManager.STAIR_IX1   -- -6.58
    local z0 = BuildingManager.STAIR_Z0     -- -10.90
    local z1 = BuildingManager.STAIR_Z1     -- -4.08
    local iz0 = BuildingManager.STAIR_IZ0   -- -10.66
    local iz1 = BuildingManager.STAIR_IZ1   -- -4.32
    local wTotal = x1 - x0                  -- 2.42
    local dTotal = z1 - z0                  -- 6.82
    local cx = (x0 + x1) * 0.5
    local cz = (z0 + z1) * 0.5
    local towerTopY = BuildingManager.GetStairRoofY(topFloor)
    local baseY = 0.05

    -- (A) 混凝土台座（从人行道 0.05 接到 1F 地坪 0.57）
    Box(b, "base", cx, (baseY + BuildingManager.FLOOR_1_Y) * 0.5, cz,
        wTotal + 0.08, BuildingManager.FLOOR_1_Y - baseY, dTotal + 0.08)

    -- (B) 楼梯塔四根红砖角柱 + 顶屋顶女儿墙 + 层间腰线
    local colH = towerTopY - baseY
    local colMidY = baseY + colH * 0.5
    CBox(b, "brickA", x0 + 0.16, colMidY, z0 + 0.16, 0.34, colH, 0.34, 0.010)
    CBox(b, "brickA", x0 + 0.16, colMidY, z1 - 0.16, 0.34, colH, 0.34, 0.010)
    CBox(b, "brickB", x1 - 0.12, colMidY, z0 + 0.16, 0.28, colH, 0.34, 0.010)
    CBox(b, "brickB", x1 - 0.12, colMidY, z1 - 0.16, 0.28, colH, 0.34, 0.010)
    -- 西立面中间装饰黑钢竖框（把整面通高幕墙分成优雅的三格）
    for _, mz in ipairs({ -8.60, -6.36 }) do
        Box(b, "frame", x0 + 0.10, colMidY, mz, 0.12, colH, 0.10)
    end
    -- 南立面（朝正街方向）：底部矮砖墙 + 中央通高落地观景玻璃窗（从首页全景一眼看透内部发光双跑实木楼梯！）
    Box(b, "mortar", cx, 0.72, z1 - 0.12, wTotal - 0.40, 1.34, 0.24)
    AddBrickAccentRows(b, z1 + 0.015, 0.15, 1.30, x0 + 0.28, x1 - 0.20, true)
    Box(b, "frame", cx, (1.40 + towerTopY - 0.24) * 0.5, z1 - 0.11, 0.08, towerTopY - 1.64, 0.14)
    Box(bGlass, "glass", cx, (1.40 + towerTopY - 0.24) * 0.5, z1 - 0.11,
        wTotal - 0.64, towerTopY - 1.64, 0.04, false)
    -- 西立面通高观景幕墙：底部矮砖裙墙（0.05..1.35）+ 其余整面通透落地玻璃 + 各层水平横框
    Box(b, "mortar", x0 + 0.12, 0.72, cz, 0.24, 1.34, dTotal - 0.40)
    AddBrickAccentRows(b, x0 - 0.015, 0.15, 1.30, z0 + 0.28, z1 - 0.28, false)
    Box(bGlass, "glass", x0 + 0.11, (1.40 + towerTopY - 0.24) * 0.5, cz,
        0.04, towerTopY - 1.64, dTotal - 0.52, false)
    -- 北立面观景幕墙：底部矮墙 + 通高落地玻璃（转角休息平台正对雨夜星空！）
    Box(b, "mortar", cx, 0.72, z0 + 0.12, wTotal - 0.40, 1.34, 0.24)
    Box(bGlass, "glass", cx, (1.40 + towerTopY - 0.24) * 0.5, z0 + 0.11,
        wTotal - 0.52, towerTopY - 1.64, 0.04, false)
    -- 楼梯塔顶棚（带红砖围檐与黑钢收口）
    Box(b, "roof", cx, towerTopY - 0.12, cz, wTotal + 0.24, 0.24, dTotal + 0.24)
    Box(b, "brickB", cx, towerTopY + 0.16, z0 + 0.12, wTotal + 0.16, 0.32, 0.22)
    Box(b, "brickB", cx, towerTopY + 0.16, z1 - 0.12, wTotal + 0.16, 0.32, 0.22)
    Box(b, "brickA", x0 + 0.12, towerTopY + 0.16, cz, 0.22, 0.32, dTotal + 0.12)
    -- 每一层高度加一圈黑钢水平幕墙横梁腰线（西/北/南三面玻璃联动）
    for f = 1, topFloor do
        local fy = BuildingManager.GetFloorY(f)
        Box(b, "frame", x0 + 0.10, fy, cz, 0.16, 0.16, dTotal - 0.20)
        Box(b, "frame", cx, fy, z0 + 0.10, wTotal - 0.20, 0.16, 0.16)
        Box(b, "frame", cx, fy, z1 - 0.10, wTotal - 0.20, 0.16, 0.16)
        if f < topFloor then
            local hy = BuildingManager.GetHalfY(f)
            Box(b, "frame", x0 + 0.10, hy, cz, 0.12, 0.10, dTotal - 0.20)
            Box(b, "frame", cx, hy, z0 + 0.10, wTotal - 0.20, 0.10, 0.12)
            Box(b, "frame", cx, hy, z1 - 0.10, wTotal - 0.20, 0.10, 0.12)
        end
    end

    -- 1F 楼梯间南平台地面（完整铺满南平台，表层温润浅实木踏步面 + 底托）+ 西半侧绿植与防钻入护栏
    local y1 = BuildingManager.FLOOR_1_Y
    CBox(b, "woodDark", (ix0 + ix1) * 0.5, y1 - 0.065, (LAND_SOUTH_Z0 + LAND_SOUTH_Z1) * 0.5,
        ix1 - ix0, 0.07, LAND_SOUTH_Z1 - LAND_SOUTH_Z0, 0.008)
    CBox(b, "stairTread", (ix0 + ix1) * 0.5, y1 - 0.015, (LAND_SOUTH_Z0 + LAND_SOUTH_Z1) * 0.5,
        ix1 - ix0 - 0.02, 0.03, LAND_SOUTH_Z1 - LAND_SOUTH_Z0 - 0.02, 0.005)
    -- 1F 西侧小栏杆（隔开 1F→2F 西跑下方，防钻入并放一盆小绿植美化）
    CBox(b, "frame", -8.25, y1 + 0.48, LAND_SOUTH_Z0, 1.02, 0.04, 0.04, 0.004)
    CBox(b, "woodLight", -8.25, y1 + 0.92, LAND_SOUTH_Z0, 1.06, 0.055, 0.075, 0.008)
    for _, rx in ipairs({ -8.70, -8.25, -7.75 }) do
        CBox(b, "frame", rx, y1 + 0.46, LAND_SOUTH_Z0, 0.05, 0.92, 0.05, 0.005)
    end
    -- 1F 楼梯门洞精致暖木门套与发光指示牌
    AddStairDoorTrim(b, 1, y1, "stair_up", "floor_1")

    -- (C) 逐层生成双跑 U 型悬浮实木铁艺楼梯（k = 1 .. topFloor - 1）
    local runLen = FLIGHT_Z1 - FLIGHT_Z0 -- 3.82 m
    local eastW = EAST_RUN_X1 - EAST_RUN_X0
    local eastCX = (EAST_RUN_X0 + EAST_RUN_X1) * 0.5
    local westW = WEST_RUN_X1 - WEST_RUN_X0
    local westCX = (WEST_RUN_X0 + WEST_RUN_X1) * 0.5

    for k = 1, topFloor - 1 do
        local fy0 = BuildingManager.GetFloorY(k)
        local fy1 = BuildingManager.GetFloorY(k + 1)
        local hy = BuildingManager.GetHalfY(k)
        local halfRise = hy - fy0
        local steps = (k == 1) and 14 or 11
        local stepH = halfRise / steps
        local stepD = runLen / steps

        -- === 第 1 跑：东跑（朝 -Z 上行，fy0 → hy） ===
        -- 两侧黑钢倒角斜梁
        for _, ox in ipairs({ -eastW * 0.44, eastW * 0.44 }) do
            Beam(b, "frame",
                Vector3(eastCX + ox, fy0 - 0.08, FLIGHT_Z1),
                Vector3(eastCX + ox, hy - 0.08, FLIGHT_Z0),
                0.065, 0.20)
        end
        -- 逐级实木踏步 + 黄铜防滑前缘条 + 下沿隐藏暖光 LED 灯带
        for i = 1, steps do
            local zTop = FLIGHT_Z1 - (i - 0.5) * stepD
            local yTop = fy0 + i * stepH
            CBox(b, "stairTread", eastCX, yTop - 0.032, zTop,
                eastW - 0.04, 0.064, stepD + 0.025, 0.008)
            Box(b, "brass", eastCX, yTop - 0.003, zTop + stepD * 0.47,
                eastW - 0.08, 0.010, 0.024, false)
            Box(b, "stepGlow", eastCX, yTop - 0.072, zTop + stepD * 0.42,
                eastW - 0.16, 0.018, 0.018, false)
        end

        -- 东跑内侧（中隔栏杆 x = MID_RAIL_X）立柱 + 斜木扶手 + 细栏杆
        local railH = 0.92
        local pStartE = Vector3(MID_RAIL_X, fy0 + railH, FLIGHT_Z1)
        local pEndE   = Vector3(MID_RAIL_X, hy + railH, FLIGHT_Z0)
        Tube(b, "woodLight", pStartE, pEndE, 0.032, 12)
        Tube(b, "frame", Vector3(MID_RAIL_X, fy0 + 0.48, FLIGHT_Z1),
            Vector3(MID_RAIL_X, hy + 0.48, FLIGHT_Z0), 0.014, 8)
        -- 靠墙（东壁）暖木扶手
        Tube(b, "woodLight",
            Vector3(ix1 - 0.07, fy0 + railH, FLIGHT_Z1),
            Vector3(ix1 - 0.07, hy + railH, FLIGHT_Z0), 0.026, 10)
        for bi = 0, 7 do
            local t = bi / 7
            local bz = FLIGHT_Z1 - t * runLen
            local by = fy0 + t * halfRise
            local isPost = (bi == 0 or bi == 7)
            CBox(b, "frame", MID_RAIL_X, by + railH * 0.5, bz,
                isPost and 0.055 or 0.022, railH, isPost and 0.055 or 0.022, 0.004)
        end

        -- === 北端半层转角观景休息平台（y = hy，底托与面层严格分层无重叠） ===
        CBox(b, "woodDark", (ix0 + ix1) * 0.5, hy - 0.11, (LAND_NORTH_Z0 + LAND_NORTH_Z1) * 0.5,
            ix1 - ix0, 0.16, LAND_NORTH_Z1 - LAND_NORTH_Z0, 0.010)
        CBox(b, "stairTread", (ix0 + ix1) * 0.5, hy - 0.015, (LAND_NORTH_Z0 + LAND_NORTH_Z1) * 0.5,
            ix1 - ix0 - 0.02, 0.03, LAND_NORTH_Z1 - LAND_NORTH_Z0 - 0.02, 0.005)
        -- 转角中央黄铜球头新柱（视觉指引 180° 转向）
        CBox(b, "frame", MID_RAIL_X, hy + 0.49, FLIGHT_Z0, 0.068, 0.98, 0.068, 0.008)
        Geo(b, "brass", SphereGeometry(0.052, 14, 10):Translate(MID_RAIL_X, hy + 1.02, FLIGHT_Z0))
        -- 北墙转角复古工业壁灯 + 方向木牌（对准东跑正面视线居中，不被中隔栏杆遮挡）
        CBox(b, "frame", eastCX, hy + 2.08, iz0 + 0.05, 0.18, 0.24, 0.06, 0.008)
        Geo(b, "warmGlow", SphereGeometry(0.085, 12, 8):Translate(eastCX, hy + 2.08, iz0 + 0.14), false)
        if signAtlas_ ~= nil then
            local da = signAtlas_ --[[@as any]]
            local gy = hy + 1.56
            CBox(b, "woodDark", eastCX, gy, iz0 + 0.04, 0.88, 0.32, 0.04, 0.006)
            Geo(b, "signDecal",
                da:MapUV(da:Plane("stair_guide", 0.26), "stair_guide")
                    :ApplyQuaternion(Quaternion(180.0, Vector3.UP))
                    :Translate(eastCX, gy, iz0 + 0.065), false)
        end

        -- 每层段半平台放置 1 盏温暖点光源（黑夜中整座全景玻璃楼梯塔如温暖灯塔！）
        local ln = parent:CreateChild("StairLight_" .. tostring(k))
        ln.position = Vector3((ix0 + ix1) * 0.5, hy + 1.95, iz0 + 0.65)
        local lt = ln:CreateComponent("Light") --[[@as Light]]
        lt.lightType = LIGHT_POINT
        lt.color = Color(1.0, 0.68, 0.34, 1.0)
        lt.brightness = 5.6
        lt.range = 7.4
        lt.castShadows = false

        -- === 第 2 跑：西跑（朝 +Z 上行，hy → fy1） ===
        for _, ox in ipairs({ -westW * 0.44, westW * 0.44 }) do
            Beam(b, "frame",
                Vector3(westCX + ox, hy - 0.08, FLIGHT_Z0),
                Vector3(westCX + ox, fy1 - 0.08, FLIGHT_Z1),
                0.065, 0.20)
        end
        for i = 1, steps do
            local zTop = FLIGHT_Z0 + (i - 0.5) * stepD
            local yTop = hy + i * stepH
            CBox(b, "stairTread", westCX, yTop - 0.032, zTop,
                westW - 0.04, 0.064, stepD + 0.025, 0.008)
            Box(b, "brass", westCX, yTop - 0.003, zTop - stepD * 0.47,
                westW - 0.08, 0.010, 0.024, false)
            Box(b, "stepGlow", westCX, yTop - 0.072, zTop - stepD * 0.42,
                westW - 0.16, 0.018, 0.018, false)
        end
        -- 西跑内侧（中隔栏杆）+ 外侧（临窗护手）
        Tube(b, "woodLight",
            Vector3(MID_RAIL_X, hy + railH, FLIGHT_Z0),
            Vector3(MID_RAIL_X, fy1 + railH, FLIGHT_Z1), 0.032, 12)
        Tube(b, "frame",
            Vector3(MID_RAIL_X, hy + 0.48, FLIGHT_Z0),
            Vector3(MID_RAIL_X, fy1 + 0.48, FLIGHT_Z1), 0.014, 8)
        Tube(b, "woodLight",
            Vector3(ix0 + 0.09, hy + railH, FLIGHT_Z0),
            Vector3(ix0 + 0.09, fy1 + railH, FLIGHT_Z1), 0.026, 10)
        for bi = 1, 7 do
            local t = bi / 7
            local bz = FLIGHT_Z0 + t * runLen
            local by = hy + t * halfRise
            local isPost = (bi == 7)
            CBox(b, "frame", MID_RAIL_X, by + railH * 0.5, bz,
                isPost and 0.055 or 0.022, railH, isPost and 0.055 or 0.022, 0.004)
        end

        -- === 第 k+1 层南端全宽到达平台（y = fy1，底托与面层严格分层无重叠） ===
        CBox(b, "woodDark", (ix0 + ix1) * 0.5, fy1 - 0.11, (LAND_SOUTH_Z0 + LAND_SOUTH_Z1) * 0.5,
            ix1 - ix0, 0.16, LAND_SOUTH_Z1 - LAND_SOUTH_Z0, 0.010)
        CBox(b, "stairTread", (ix0 + ix1) * 0.5, fy1 - 0.015, (LAND_SOUTH_Z0 + LAND_SOUTH_Z1) * 0.5,
            ix1 - ix0 - 0.02, 0.03, LAND_SOUTH_Z1 - LAND_SOUTH_Z0 - 0.02, 0.005)
        -- 到达平台顶部壁灯
        CBox(b, "frame", (ix0 + ix1) * 0.5, fy1 + 2.35, iz1 - 0.05, 0.22, 0.18, 0.06, 0.008)
        Geo(b, "warmGlow", SphereGeometry(0.08, 12, 8):Translate((ix0 + ix1) * 0.5, fy1 + 2.35, iz1 - 0.14), false)

        -- 第 k+1 层楼梯门洞装饰与双面楼层牌
        local fKey = "floor_" .. tostring(k + 1)
        AddStairDoorTrim(b, k + 1, fy1, fKey, fKey)

        -- 若 k+1 是当前最高层，则在南平台东半侧北沿安装精致黄铜木扶手防坠围栏
        if (k + 1) == topFloor then
            CBox(b, "woodLight", eastCX, fy1 + 0.96, LAND_SOUTH_Z0, eastW + 0.12, 0.065, 0.095, 0.010)
            Box(b, "brass", eastCX, fy1 + 0.52, LAND_SOUTH_Z0, eastW + 0.04, 0.024, 0.024)
            Box(b, "brass", eastCX, fy1 + 0.22, LAND_SOUTH_Z0, eastW + 0.04, 0.024, 0.024)
            for bi = 0, 5 do
                local rx = MID_RAIL_X + (bi / 5) * (ix1 - MID_RAIL_X - 0.04)
                local isEnd = (bi == 0 or bi == 5)
                CBox(b, "frame", rx, fy1 + 0.48, LAND_SOUTH_Z0,
                    isEnd and 0.062 or 0.022, 0.96, isEnd and 0.062 or 0.022, 0.005)
            end
            Geo(b, "brass", SphereGeometry(0.052, 14, 10):Translate(MID_RAIL_X, fy1 + 1.02, LAND_SOUTH_Z0))
        end
    end

    local activeMats = GetActiveBaseMats()
    local towerNode = parent:CreateChild("StairTower")
    PropBuilder.Attach(towerNode, b:Build(), activeMats)
    local glassNode = parent:CreateChild("StairTowerGlass")
    PropBuilder.Attach(glassNode, bGlass:Build(), activeMats)

    -- === 注册楼梯塔碰撞块（覆盖全塔高度） ===
    local minTY = 0.0
    local maxTY = towerTopY + 1.0
    -- 西外墙、北外墙、南外墙 + 东壁（避开门洞）全高密闭防穿墙
    dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = x0 - 0.05, maxX = ix0, minZ = z0, maxZ = z1, minY = minTY, maxY = maxTY }
    dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = x0, maxX = x1, minZ = z0 - 0.05, maxZ = iz0, minY = minTY, maxY = maxTY }
    dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = x0, maxX = x1, minZ = iz1, maxZ = z1 + 0.05, minY = minTY, maxY = maxTY }
    dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = ix1, maxX = -6.08, minZ = z0, maxZ = BuildingManager.STAIR_DOOR_Z0, minY = minTY, maxY = maxTY }
    dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = ix1, maxX = -6.08, minZ = BuildingManager.STAIR_DOOR_Z1, maxZ = z1, minY = minTY, maxY = maxTY }
    -- 中央中隔栏杆（严防从高跑横向翻越落入低跑）
    dynamicBlocks_[#dynamicBlocks_ + 1] = {
        minX = MID_RAIL_X - 0.06, maxX = MID_RAIL_X + 0.06,
        minZ = FLIGHT_Z0 + 0.04, maxZ = FLIGHT_Z1 - 0.04,
        minY = minTY, maxY = maxTY,
    }
    -- 1F 平台西半侧防钻入斜板底护栏
    dynamicBlocks_[#dynamicBlocks_ + 1] = {
        minX = x0, maxX = MID_RAIL_X + 0.06,
        minZ = LAND_SOUTH_Z0 - 0.08, maxZ = LAND_SOUTH_Z0 + 0.06,
        minY = 0.0, maxY = 2.4,
    }
    -- 最高层平台东半侧北沿防坠安全围栏
    local topY = BuildingManager.GetFloorY(topFloor)
    dynamicBlocks_[#dynamicBlocks_ + 1] = {
        minX = MID_RAIL_X - 0.06, maxX = ix1 + 0.05,
        minZ = LAND_SOUTH_Z0 - 0.08, maxZ = LAND_SOUTH_Z0 + 0.06,
        minY = topY - 1.2, maxY = topY + 2.6,
    }
end

-- ===== 2. 单层叠建主楼（2F / 3F / 4F） =====
---@param parent Node
---@param floor integer
local function BuildUpperFloor(parent, floor)
    local fy = BuildingManager.GetFloorY(floor)
    local topY = fy + BuildingManager.STORY_H
    local ceilY = topY - 0.26
    local wallH = topY - fy
    local midY = fy + wallH * 0.5
    local hasBalcony = RenovationState.HasFurniture(floor, "balcony")

    local tk = RenovationState.GetFloorTheme(floor)
    local tset = themeMats_[tk] or themeMats_["warm_wood"]

    -- 合并本层专属材质表（基于当前整栋基础材质表叠加本层主题材质）
    ---@type table<string, Material>
    local floorMats = {}
    for k, v in pairs(GetActiveBaseMats()) do
        floorMats[k] = v
    end
    floorMats["themeFloor"] = tset.floor
    floorMats["themeWall"] = tset.wall
    floorMats["themeGlow"] = tset.glow
    floorMats["themeCeil"] = tset.ceiling

    local b = PropBuilder.new()
    local bGlass = PropBuilder.new()
    local furnBlocks = {} ---@type FloorBox[]

    -- (A) 室内主题地板 + 顶板天花 + 结构楼板（严格分层无共面 Z-Fighting）：
    --     本层地板 y∈[fy-0.06, fy]，本层天花 y∈[topY-0.26, topY-0.16]，
    --     层间结构板 y∈[topY-0.16, topY-0.06]（顶面低于上一层地板顶面 6cm，彻底杜绝 3F/4F 地板闪烁！）
    local roomCX = 0.0
    local roomCZ = (MAIN_IZ0 + MAIN_IZ1) * 0.5
    local roomW = MAIN_IX1 - MAIN_IX0
    local roomD = MAIN_IZ1 - MAIN_IZ0
    Box(b, "themeFloor", roomCX, fy - 0.03, roomCZ, roomW + 0.02, 0.06, roomD + 0.04)
    Box(b, "themeCeil", roomCX, topY - 0.21, roomCZ, roomW + 0.10, 0.10, roomD + 0.10)
    -- 层间结构楼板（稳托上一层地板，顶面止于 topY - 0.06）
    Box(b, "mortar", 0.0, topY - 0.11, (MAIN_Z0 + MAIN_Z1) * 0.5,
        MAIN_X1 - MAIN_X0 - 0.10, 0.10, MAIN_Z1 - MAIN_Z0 - 0.10)
    -- 天花主题氛围灯带
    for _, lx in ipairs({ -2.75, 2.75 }) do
        Box(b, "themeGlow", lx, ceilY - 0.04, roomCZ, 0.075, 0.045, roomD - 1.4, false)
    end
    -- 外立面层间金属砖腰线（一圈水平装饰线条，建筑分层立面质感立刻出来！）
    CBox(b, "frame", 0.0, fy + 0.04, MAIN_Z1 + 0.04, MAIN_X1 - MAIN_X0 + 0.30, 0.14, 0.12, 0.01)
    CBox(b, "frame", MAIN_X1 + 0.04, fy + 0.04, (MAIN_Z0 + MAIN_Z1) * 0.5, 0.12, 0.14, MAIN_Z1 - MAIN_Z0 + 0.20, 0.01)
    CBox(b, "frame", MAIN_X0 - 0.04, fy + 0.04, (MAIN_Z0 + MAIN_Z1) * 0.5, 0.12, 0.14, MAIN_Z1 - MAIN_Z0 + 0.20, 0.01)

    -- (B) 后墙（-Z）：实墙 + 室内主题护墙板 + 高窗带
    Box(b, "mortar", 0.0, midY, MAIN_Z0 + 0.22, MAIN_X1 - MAIN_X0, wallH, 0.44)
    Box(b, "themeWall", 0.0, (fy + ceilY) * 0.5, MAIN_IZ0 - 0.10, roomW + 0.10, ceilY - fy, 0.20)

    -- (C) 东墙（+X）：大面积暖光高窗（z∈[-7.8, -4.6] 与 [-2.6, 1.4]）+ 红砖窗间墙 + 室内主题墙
    local eastWinSill = fy + 0.85
    local eastWinHead = fy + 2.85
    -- 东墙内/外砖段与窗洞（简化为下墙裙 + 过梁 + 四根结构砖柱 + 两片通透落地窗）
    Box(b, "mortar", 6.34, (fy + eastWinSill) * 0.5, (MAIN_Z0 + MAIN_Z1) * 0.5, 0.48, eastWinSill - fy, MAIN_Z1 - MAIN_Z0)
    Box(b, "mortar", 6.34, (eastWinHead + topY) * 0.5, (MAIN_Z0 + MAIN_Z1) * 0.5, 0.48, topY - eastWinHead, MAIN_Z1 - MAIN_Z0)
    local eastPillars = {
        { z0 = MAIN_Z0, z1 = -7.80 },
        { z0 = -4.60,   z1 = -2.60 },
        { z0 =  1.40,   z1 = MAIN_Z1 },
    }
    for _, seg in ipairs(eastPillars) do
        local sc = (seg.z0 + seg.z1) * 0.5
        local sl = seg.z1 - seg.z0
        Box(b, "mortar", 6.34, (eastWinSill + eastWinHead) * 0.5, sc, 0.48, eastWinHead - eastWinSill, sl)
        AddBrickAccentRows(b, 6.57, fy, topY, seg.z0 + 0.08, seg.z1 - 0.08, false)
    end
    -- 东墙内侧主题墙裙 + 柱面 + 窗框 + 玻璃
    Box(b, "themeWall", 5.85, (fy + eastWinSill) * 0.5, roomCZ, 0.20, eastWinSill - fy, roomD)
    Box(b, "themeWall", 5.85, (eastWinHead + ceilY) * 0.5, roomCZ, 0.20, ceilY - eastWinHead, roomD)
    for _, seg in ipairs(eastPillars) do
        local zA = math.max(MAIN_IZ0, seg.z0)
        local zB = math.min(MAIN_IZ1, seg.z1)
        if zB > zA + 0.1 then
            Box(b, "themeWall", 5.85, (eastWinSill + eastWinHead) * 0.5, (zA + zB) * 0.5,
                0.20, eastWinHead - eastWinSill, zB - zA)
        end
    end
    for _, win in ipairs({ { z0 = -7.80, z1 = -4.60 }, { z0 = -2.60, z1 = 1.40 } }) do
        local wc = (win.z0 + win.z1) * 0.5
        local wl = win.z1 - win.z0
        local wh = eastWinHead - eastWinSill
        local wy = (eastWinSill + eastWinHead) * 0.5
        Box(b, "frame", 6.36, eastWinSill + 0.03, wc, 0.14, 0.06, wl)
        Box(b, "frame", 6.36, eastWinHead - 0.03, wc, 0.14, 0.06, wl)
        Box(b, "frame", 6.36, wy, wc, 0.10, wh, 0.06)
        Box(bGlass, "glass", 6.36, wy, wc, 0.035, wh - 0.08, wl - 0.06, false)
    end

    -- (D) 西墙（-X）：精准留出楼梯门洞（z∈[-5.58, -4.38], 高 2.45m）+ 前半段观景窗（z∈[-2.8, 1.4]）
    local dz0 = BuildingManager.STAIR_DOOR_Z0
    local dz1 = BuildingManager.STAIR_DOOR_Z1
    local dTop = fy + BuildingManager.STAIR_DOOR_H
    -- 门洞后段（z: -10.24 .. -5.58）实墙（紧贴楼梯塔）
    Box(b, "mortar", -6.34, midY, (MAIN_Z0 + dz0) * 0.5, 0.48, wallH, dz0 - MAIN_Z0)
    Box(b, "themeWall", -5.85, (fy + ceilY) * 0.5, (MAIN_IZ0 + dz0) * 0.5, 0.20, ceilY - fy, dz0 - MAIN_IZ0)
    -- 门洞过梁上段（z: -5.58 .. -4.38）
    Box(b, "mortar", -6.34, (dTop + topY) * 0.5, (dz0 + dz1) * 0.5, 0.48, topY - dTop, dz1 - dz0)
    Box(b, "themeWall", -5.85, (dTop + ceilY) * 0.5, (dz0 + dz1) * 0.5, 0.20, ceilY - dTop, dz1 - dz0)
    -- 门洞前段（z: -4.38 .. +3.72）：下裙墙 + 过梁 + 砖柱 + 观景大窗（z∈[-2.6, 1.4]）
    Box(b, "mortar", -6.34, (fy + eastWinSill) * 0.5, (dz1 + MAIN_Z1) * 0.5, 0.48, eastWinSill - fy, MAIN_Z1 - dz1)
    Box(b, "mortar", -6.34, (eastWinHead + topY) * 0.5, (dz1 + MAIN_Z1) * 0.5, 0.48, topY - eastWinHead, MAIN_Z1 - dz1)
    Box(b, "themeWall", -5.85, (fy + eastWinSill) * 0.5, (dz1 + MAIN_IZ1) * 0.5, 0.20, eastWinSill - fy, MAIN_IZ1 - dz1)
    Box(b, "themeWall", -5.85, (eastWinHead + ceilY) * 0.5, (dz1 + MAIN_IZ1) * 0.5, 0.20, ceilY - eastWinHead, MAIN_IZ1 - dz1)
    for _, seg in ipairs({ { z0 = dz1, z1 = -2.60 }, { z0 = 1.40, z1 = MAIN_Z1 } }) do
        local sc = (seg.z0 + seg.z1) * 0.5
        local sl = seg.z1 - seg.z0
        Box(b, "mortar", -6.34, (eastWinSill + eastWinHead) * 0.5, sc, 0.48, eastWinHead - eastWinSill, sl)
        AddBrickAccentRows(b, -6.57, fy, topY, seg.z0 + 0.08, seg.z1 - 0.08, false)
        local zB = math.min(MAIN_IZ1, seg.z1)
        if zB > seg.z0 + 0.08 then
            Box(b, "themeWall", -5.85, (eastWinSill + eastWinHead) * 0.5, (seg.z0 + zB) * 0.5,
                0.20, eastWinHead - eastWinSill, zB - seg.z0)
        end
    end
    -- 西侧前半段观景窗
    do
        local wc, wl = -0.60, 4.00
        local wh = eastWinHead - eastWinSill
        local wy = (eastWinSill + eastWinHead) * 0.5
        Box(b, "frame", -6.36, eastWinSill + 0.03, wc, 0.14, 0.06, wl)
        Box(b, "frame", -6.36, eastWinHead - 0.03, wc, 0.14, 0.06, wl)
        Box(b, "frame", -6.36, wy, wc, 0.10, wh, 0.06)
        Box(bGlass, "glass", -6.36, wy, wc, 0.035, wh - 0.08, wl - 0.06, false)
    end

    -- (E) 正立面（+Z 朝向街道）：左右超大落地观景窗 + 中央阳台玻璃推门
    local frontZ = 3.35
    local fWinSill = fy + 0.62
    local fWinHead = fy + 2.95
    local doorHead = fy + 2.55
    -- 顶部过梁 + 砖饰
    Box(b, "mortar", 0.0, (fWinHead + topY) * 0.5, frontZ, 12.60, topY - fWinHead, 0.70)
    AddBrickAccentRows(b, frontZ + 0.36, fWinHead + 0.05, topY - 0.08, -6.20, 6.20, true)
    -- 左右窗下矮墙 + 两侧外角砖柱 + 中央双门垛
    for _, sx in ipairs({ -1, 1 }) do
        Box(b, "mortar", sx * 3.80, (fy + fWinSill) * 0.5, frontZ, 4.55, fWinSill - fy, 0.70)
        Box(b, "themeWall", sx * 3.80, (fy + fWinSill) * 0.5, MAIN_IZ1 + 0.10, 4.50, fWinSill - fy, 0.20)
        Box(b, "mortar", sx * 6.28, midY, frontZ, 0.56, wallH, 0.70)
        Box(b, "mortar", sx * 1.44, (fy + fWinHead) * 0.5, frontZ, 0.38, fWinHead - fy, 0.70)
        -- 落地窗黑钢窗框 + 竖向分格 + 大块清透玻璃
        local wcx = sx * 3.80
        local ww = 4.38
        local wh = fWinHead - fWinSill
        local wy = (fWinSill + fWinHead) * 0.5
        Box(b, "frame", wcx, fWinSill + 0.03, frontZ + 0.12, ww, 0.06, 0.14)
        Box(b, "frame", wcx, fWinHead - 0.03, frontZ + 0.12, ww, 0.06, 0.14)
        for _, div in ipairs({ -1.45, 0.0, 1.45 }) do
            Box(b, "frame", wcx + div, wy, frontZ + 0.12, 0.065, wh, 0.14)
        end
        Box(bGlass, "glass", wcx, wy, frontZ + 0.13, ww - 0.06, wh - 0.08, 0.035, false)

        -- 未建阳台时在每扇正立面落地窗下挂精致欧式窗台花箱 + 绿植，并配一对暖光外墙复古壁灯，彻底告别空洞平板感！
        if not hasBalcony then
            local boxZ = frontZ + 0.46
            CBox(b, "woodDark", wcx, fWinSill - 0.08, boxZ, 2.30, 0.24, 0.28, 0.010)
            CBox(b, "brass", wcx, fWinSill + 0.04, boxZ, 2.34, 0.035, 0.30, 0.006)
            for bi = -3, 3 do
                local bx = wcx + bi * 0.30
                local leafMat = (bi % 2 == 0) and "leaf" or "leafLight"
                Geo(b, leafMat, SphereGeometry(0.14 + (math.abs(bi) % 2) * 0.03, 10, 8)
                    :Scale(1.1, 0.78, 0.85)
                    :Translate(bx, fWinSill + 0.13, boxZ), false)
                if bi % 2 == 0 then
                    Geo(b, "lanternRed", SphereGeometry(0.045, 8, 6)
                        :Translate(bx + 0.05, fWinSill + 0.21, boxZ + 0.06), false)
                end
            end
        end
        -- 正立面外角复古壁灯（每层左右各 1 盏，在夜色里拉出柔和高级的立面光点层次）
        local sconceX = sx * 6.14
        local sconceY = fy + 2.35
        CBox(b, "frame", sconceX, sconceY, frontZ + 0.38, 0.14, 0.28, 0.06, 0.008)
        CBox(b, "brass", sconceX, sconceY + 0.08, frontZ + 0.50, 0.18, 0.05, 0.18, 0.006)
        Geo(b, "glassWarm", CylinderGeometry(0.075, 0.095, 0.20, 8)
            :Translate(sconceX, sconceY - 0.04, frontZ + 0.50), false)
        Geo(b, "warmGlow", SphereGeometry(0.042, 10, 8)
            :Translate(sconceX, sconceY - 0.04, frontZ + 0.50), false)
    end
    -- 中央门洞上额
    Box(b, "mortar", 0.0, (doorHead + fWinHead) * 0.5, frontZ, 2.52, fWinHead - doorHead, 0.70)
    Box(b, "frame", 0.0, doorHead + 0.03, frontZ + 0.12, 2.52, 0.08, 0.16)
    -- 根据是否安装「雨夜观景阳台」决定中央是敞开阳台推门还是法式观景玻璃窗
    if hasBalcony then
        -- 敞开推拉门：精准衔接室内地板（z=2.71）与室外露台（z=3.68），无重叠零闪烁
        Box(b, "stairTread", 0.0, fy - 0.024, 3.195, 2.54, 0.048, 0.96)
        for _, sx in ipairs({ -1, 1 }) do
            Box(b, "frame", sx * 1.18, (fy + doorHead) * 0.5, frontZ + 0.14, 0.08, doorHead - fy, 0.14)
        end
    else
        -- 封闭法式安全观景窗 + 低矮外护栏
        Box(b, "frame", 0.0, (fy + doorHead) * 0.5, frontZ + 0.12, 0.07, doorHead - fy, 0.14)
        Box(b, "frame", 0.0, fy + 0.03, frontZ + 0.12, 2.52, 0.06, 0.14)
        Box(b, "brass", 0.0, fy + 0.96, frontZ + 0.30, 2.56, 0.05, 0.05)
        Box(bGlass, "glass", 0.0, (fy + doorHead) * 0.5, frontZ + 0.13, 2.44, doorHead - fy - 0.10, 0.035, false)
    end

    -- (F) 外立面精致日式竖排霓虹侧招牌（东南前角，随整栋风格切换樱花粉 / 圣诞 / 经典款！）
    local wholeStyle = RenovationState.GetWholeStyle()
    local sideEntry
    if wholeStyle == "sakura_pink" then
        sideEntry = (floor == 2) and "side_pink_2f" or ((floor == 3) and "side_pink_3f" or "side_pink_4f")
    elseif wholeStyle == "christmas_wonder" then
        sideEntry = (floor == 2) and "side_xmas_2f" or ((floor == 3) and "side_xmas_3f" or "side_xmas_4f")
    else
        sideEntry = (floor == 2) and "side_2f" or ((floor == 3) and "side_3f" or "side_4f")
    end
    local signMat = (wholeStyle == "sakura_pink" or wholeStyle == "christmas_wonder")
        and "redGlow" or ((floor % 2 == 0) and "redGlow" or "cyanGlow")
    CBox(b, "frame", 6.86, fy + 2.05, 2.65, 0.56, 2.45, 0.24, 0.012)
    Box(b, "frame", 6.58, fy + 2.95, 2.65, 0.24, 0.07, 0.07)
    Box(b, "frame", 6.58, fy + 1.15, 2.65, 0.24, 0.07, 0.07)
    Box(b, signMat, 7.15, fy + 2.05, 2.65, 0.035, 2.34, 0.16, false)
    -- 朝正街 (+Z) 竖排霓虹字（高 2.24m，宽 ≈ 0.64m → 用 1.88m 高对应 0.54m 宽严丝合缝）
    Geo(b, "shopSign",
        ShopSignage.BuildPlane(sideEntry, 1.92, Vector3(6.86, fy + 2.05, 2.785), Vector3(0, 0, 1)),
        false)

    -- (G) 挂接该层已购买安装的软装套组（真 3D 家具 + 碰撞块）
    if RenovationState.HasFurniture(floor, "booths") then
        BuildingFurniture.AddBooths(b, fy, ceilY, furnBlocks)
    end
    if RenovationState.HasFurniture(floor, "lounge_bar") then
        BuildingFurniture.AddLoungeBar(b, fy, ceilY, furnBlocks)
    end
    if RenovationState.HasFurniture(floor, "lantern_wall") then
        BuildingFurniture.AddLanternWall(b, fy, ceilY, furnBlocks)
    end
    if hasBalcony then
        BuildingFurniture.AddBalcony(b, fy, furnBlocks)
    end

    local fNode = parent:CreateChild("UpperFloor_" .. tostring(floor))
    PropBuilder.Attach(fNode, b:Build(), floorMats)
    local fgNode = parent:CreateChild("UpperFloorGlass_" .. tostring(floor))
    PropBuilder.Attach(fgNode, bGlass:Build(), floorMats)

    -- (H) 每层 2 盏饱满温暖的室内主灯 + 1 盏外立面洗墙暖光（黑夜中窗内金黄通透、外墙光影立体！）
    for i, lz in ipairs({ -0.85, -6.25 }) do
        local ln = fNode:CreateChild(string.format("Floor%dLight%d", floor, i))
        ln.position = Vector3(0.0, fy + 2.85, lz)
        local lt = ln:CreateComponent("Light") --[[@as Light]]
        lt.lightType = LIGHT_POINT
        lt.color = tset.lightColor
        lt.brightness = 13.5
        lt.range = 14.0
        lt.castShadows = false
    end
    local fw = fNode:CreateChild(string.format("Floor%dFacadeWash", floor))
    fw.position = Vector3(0.0, fy + 2.15, 6.80)
    local fwl = fw:CreateComponent("Light") --[[@as Light]]
    fwl.lightType = LIGHT_POINT
    fwl.color = Color(1.0, 0.78, 0.50, 1.0)
    fwl.brightness = 11.2
    fwl.range = 14.0
    fwl.castShadows = false

    -- (I) 注册本层专属碰撞块（只在玩家脚底接近本层高度时生效）
    local cMinY = fy - 1.35
    local cMaxY = fy + 2.80
    -- 后墙 & 东墙
    dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = -6.60, maxX = 6.60, minZ = -10.26, maxZ = MAIN_IZ0, minY = cMinY, maxY = cMaxY }
    dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = MAIN_IX1, maxX = 6.60, minZ = -10.26, maxZ = 3.74, minY = cMinY, maxY = cMaxY }
    -- 西墙（在楼梯门洞 dz0..dz1 断开）
    dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = -6.60, maxX = MAIN_IX0, minZ = -10.26, maxZ = dz0, minY = cMinY, maxY = cMaxY }
    dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = -6.60, maxX = MAIN_IX0, minZ = dz1, maxZ = 3.74, minY = cMinY, maxY = cMaxY }
    -- 前墙（未装阳台整面封堵；装了阳台在中央门洞断开并加三面阳台护栏碰撞）
    if hasBalcony then
        dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = -6.60, maxX = BALCONY_DOOR_X0, minZ = MAIN_IZ1, maxZ = 3.74, minY = cMinY, maxY = cMaxY }
        dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = BALCONY_DOOR_X1, maxX = 6.60, minZ = MAIN_IZ1, maxZ = 3.74, minY = cMinY, maxY = cMaxY }
        -- 阳台三面玻璃木护栏
        dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = -5.40, maxX = 5.40, minZ = BALCONY_Z1, maxZ = 5.40, minY = cMinY, maxY = cMaxY }
        dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = -5.45, maxX = BALCONY_X0, minZ = 3.65, maxZ = 5.35, minY = cMinY, maxY = cMaxY }
        dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = BALCONY_X1, maxX = 5.45, minZ = 3.65, maxZ = 5.35, minY = cMinY, maxY = cMaxY }
    else
        dynamicBlocks_[#dynamicBlocks_ + 1] = { minX = -6.60, maxX = 6.60, minZ = MAIN_IZ1, maxZ = 3.74, minY = cMinY, maxY = cMaxY }
    end
    -- 本层软装家具实体碰撞
    for _, fb in ipairs(furnBlocks) do
        dynamicBlocks_[#dynamicBlocks_ + 1] = {
            minX = fb.minX, maxX = fb.maxX, minZ = fb.minZ, maxZ = fb.maxZ,
            minY = cMinY, maxY = cMaxY,
        }
    end
end

-- ===== 3. 自动随最高层抬升的顶层屋顶 + 屋顶霓虹发光大招牌 =====
---@param parent Node
---@param topFloor integer
local function BuildDynamicRoof(parent, topFloor)
    local b = PropBuilder.new()
    local roofY = BuildingManager.GetMainRoofY(topFloor)
    local cx = 0.0
    local cz = (MAIN_Z0 + MAIN_Z1) * 0.5
    local rw = MAIN_X1 - MAIN_X0 + 0.36
    local rd = MAIN_Z1 - MAIN_Z0 + 0.44

    -- 波纹钢主屋顶板
    Box(b, "roof", cx, roofY + 0.12, cz, rw, 0.24, rd)

    -- 四周复古红砖女儿墙围檐 + 黑钢压顶（仅 2F 及以上加高，1F 保持原味）
    if topFloor >= 2 then
        local ph = 0.46
        local py = roofY + 0.24 + ph * 0.5
        Box(b, "brickB", 0.0, py, MAIN_Z1 - 0.12, rw - 0.20, ph, 0.28)
        Box(b, "brickB", 0.0, py, MAIN_Z0 + 0.12, rw - 0.20, ph, 0.28)
        Box(b, "brickA", MAIN_X0 + 0.14, py, cz, 0.28, ph, rd - 0.30)
        Box(b, "brickA", MAIN_X1 - 0.14, py, cz, 0.28, ph, rd - 0.30)
        -- 女儿墙黑钢压顶条
        CBox(b, "frame", 0.0, roofY + 0.24 + ph + 0.04, MAIN_Z1 - 0.12, rw - 0.12, 0.08, 0.36, 0.008)
        CBox(b, "frame", 0.0, roofY + 0.24 + ph + 0.04, MAIN_Z0 + 0.12, rw - 0.12, 0.08, 0.36, 0.008)
        CBox(b, "frame", MAIN_X0 + 0.14, roofY + 0.24 + ph + 0.04, cz, 0.36, 0.08, rd - 0.22, 0.008)
        CBox(b, "frame", MAIN_X1 - 0.14, roofY + 0.24 + ph + 0.04, cz, 0.36, 0.08, rd - 0.22, 0.008)

        -- 屋顶正面醒目暖红×琥珀金霓虹轮廓大看板框架（从首页全景极具地标辨识度！）
        local signZ = MAIN_Z1 - 0.25
        local signBase = roofY + 0.72
        for _, sx in ipairs({ -4.10, 0.0, 4.10 }) do
            CBox(b, "frame", sx, signBase + 0.60, signZ, 0.11, 1.35, 0.11, 0.008)
            Tube(b, "frame", Vector3(sx, signBase + 1.15, signZ),
                Vector3(sx, signBase - 0.25, signZ - 0.95), 0.036, 8)
        end
        CBox(b, "frame", 0.0, signBase + 0.78, signZ + 0.06, 9.20, 1.12, 0.16, 0.012)
        Box(b, "red", 0.0, signBase + 0.78, signZ + 0.15, 8.92, 0.88, 0.04)
        -- 屋顶超大自发光品牌招牌（随整栋主题自动切樱花粉 / 圣诞 / 经典红）
        local ws = RenovationState.GetWholeStyle()
        local roofEntry = (ws == "sakura_pink") and "roof_sign_pink"
            or ((ws == "christmas_wonder") and "roof_sign_xmas" or "roof_sign")
        Geo(b, "shopSign",
            ShopSignage.BuildPlane(roofEntry, 0.86, Vector3(0.0, signBase + 0.78, signZ + 0.182)),
            false)
        Box(b, "redGlow", 0.0, signBase + 1.30, signZ + 0.18, 9.24, 0.08, 0.08, false)
        Box(b, "warmGlow", 0.0, signBase + 0.26, signZ + 0.18, 9.24, 0.075, 0.08, false)
        -- 屋顶角落新风排烟设备细节
        CBox(b, "steel", 3.80, roofY + 0.66, -6.80, 1.40, 0.85, 1.10, 0.015)
        CBox(b, "frame", -3.40, roofY + 0.56, -7.20, 0.95, 0.65, 0.72, 0.012)
    end

    local rNode = parent:CreateChild("DynamicRoof")
    PropBuilder.Attach(rNode, b:Build(), GetActiveBaseMats())
end

-- ===== 1F 单层状态西墙封堵（未加盖 2F / 楼梯塔时，无缝封平西墙预留楼梯洞与外砖，并封堵碰撞防穿墙） =====
---@param parent Node
local function BuildFloor1WestSeal(parent)
    local dz0 = BuildingManager.STAIR_DOOR_Z0
    local dz1 = BuildingManager.STAIR_DOOR_Z1
    local dMidZ = (dz0 + dz1) * 0.5
    local dW = dz1 - dz0
    local dH = BuildingManager.STAIR_DOOR_H
    local dMidY = BuildingManager.FLOOR_1_Y + dH * 0.5

    -- 外侧厚砖墙填洞 + 补全原本给楼梯塔跳过的西侧外立面错缝砖饰条（自动同步整栋红砖/粉白/圣诞风格）
    local extB = PropBuilder.new()
    Box(extB, "mortar", -6.34, dMidY, dMidZ, 0.48, dH, dW)
    AddBrickAccentRows(extB, -6.555, BuildingManager.FLOOR_1_Y + 0.10, BuildingManager.FLOOR_2_Y - 0.20,
        math.max(MAIN_Z0 + 0.08, BuildingManager.STAIR_Z0), BuildingManager.STAIR_Z1, false)
    local extNode = parent:CreateChild("Floor1WestSealExt")
    PropBuilder.Attach(extNode, extB:Build(), GetActiveBaseMats())

    -- 内侧护墙板填洞（自动吃 1F 当前硬装主题墙面材质，零色差零穿帮）
    local tk1 = RenovationState.GetFloorTheme(1)
    local tset1 = themeMats_[tk1] or themeMats_["warm_wood"]
    local intB = PropBuilder.new()
    Box(intB, "wall", -5.85, dMidY, dMidZ, 0.20, dH, dW)
    local intNode = parent:CreateChild("Floor1WestSealInt")
    PropBuilder.Attach(intNode, intB:Build(), { wall = tset1.wall })

    -- 1F 西墙预留门洞实体碰撞封堵（建成 2F 后自动撤销，立即打通楼梯塔）
    dynamicBlocks_[#dynamicBlocks_ + 1] = {
        minX = -6.60, maxX = -5.75,
        minZ = dz0 - 0.04, maxZ = dz1 + 0.04,
        minY = -1.0, maxY = 4.2,
    }
end

-- ===== 对外生命周期 =====

--- 每次楼层或装修状态变动时，干净重建动态扩建建筑、楼梯塔、屋顶与碰撞数据
function BuildingManager.Rebuild()
    if scene_ == nil then
        return
    end
    if rootNode_ ~= nil then
        rootNode_:Remove()
        rootNode_ = nil
    end
    dynamicBlocks_ = {}

    local topFloor = RenovationState.GetBuiltFloors()
    ApplyWholeStyleToBaseMats()
    ApplyFloor1Theme()

    rootNode_ = scene_:CreateChild("DynamicBuildingRoot")
    if topFloor >= 2 then
        BuildStairTower(rootNode_, topFloor)
        for f = 2, topFloor do
            BuildUpperFloor(rootNode_, f)
        end
    else
        BuildFloor1WestSeal(rootNode_)
    end
    BuildDynamicRoof(rootNode_, topFloor)
    local wholeStyle = RenovationState.GetWholeStyle()
    local hasWestUmb = RenovationState.HasOutdoor("umbrella_west")
    local hasEastUmb = RenovationState.HasOutdoor("umbrella_east")
    local hasStrings = RenovationState.HasOutdoor("light_strings")
    -- 同步重建/显隐整栋圣诞节专属 3D 实体装饰（双迎宾发光圣诞树、花环、逐层彩灯、屋顶波浪雪檐）
    ChristmasDecor.Rebuild(scene_, topFloor, wholeStyle == "christmas_wonder")
    -- 同步重建全场 3D 梦幻灯线装饰（仅在店外装修安装「店外星空灯绳网」后点亮）与全场景 3D 立体积雪
    WinterNightDecor.RebuildLightStrings(scene_, topFloor, wholeStyle, hasStrings)
    WinterNightDecor.RebuildSnowCover(scene_, topFloor, RainWeather.IsSnowing(), hasWestUmb, hasEastUmb)

    local mainRoofY = BuildingManager.GetMainRoofY(topFloor)
    local stairRoofY = BuildingManager.GetStairRoofY(topFloor)
    if onStructureChange_ ~= nil then
        onStructureChange_(topFloor, mainRoofY, stairRoofY)
    end
    print(string.format("[BuildingManager] 3D 建筑重建完成：%d 层主楼（顶高 %.2fm）+ 全景玻璃楼梯塔（顶高 %.2fm），动态碰撞块 %d 个",
        topFloor, mainRoofY, stairRoofY, #dynamicBlocks_))
end

---@param scene Scene
---@param opts { floor1Floor?: Node, floor1Wall?: Node, floor1Glow?: Node, onStructureChange?: fun(topFloor: integer, mainRoofY: number, stairRoofY: number) }
function BuildingManager.Build(scene, opts)
    opts = opts or {}
    scene_ = scene
    floor1FloorNode_ = opts.floor1Floor
    floor1WallNode_ = opts.floor1Wall
    floor1GlowNode_ = opts.floor1Glow
    onStructureChange_ = opts.onStructureChange

    InitMaterials()
    CreateSignAtlas()
    BuildingManager.Rebuild()

    RenovationState.OnChange(function()
        BuildingManager.Rebuild()
    end)
end

-- ===== 多楼层 & 连续双跑楼梯地面高度与碰撞查询（供 Player.lua 调用） =====

--- 采样玩家在 (px, pz) 且当前脚高 curY 下的目标落脚高度；
--- 返回 nil 表示不在楼梯塔或 2F+ 区域，回落到 Player 原 1F/室外地形逻辑。
---@param px number
---@param pz number
---@param curY number
---@return number|nil
function BuildingManager.SampleTargetY(px, pz, curY)
    local topFloor = RenovationState.GetBuiltFloors()
    if topFloor < 2 then
        return nil
    end

    local candidates = {} ---@type number[]

    -- 1. 穿西墙楼梯门洞过渡通道（x ∈ [-6.62, -5.70], z ∈ [-5.64, -4.32]）
    if px >= -6.62 and px <= -5.70 and pz >= LAND_SOUTH_Z0 and pz <= LAND_SOUTH_Z1 then
        for f = 1, topFloor do
            candidates[#candidates + 1] = BuildingManager.GetFloorY(f)
        end
    end

    -- 2. 西侧全景玻璃楼梯塔内部（x ∈ [-8.86, -6.54], z ∈ [-10.74, -4.26]）
    if px >= BuildingManager.STAIR_IX0 - 0.10 and px <= BuildingManager.STAIR_IX1 + 0.04
        and pz >= BuildingManager.STAIR_IZ0 - 0.08 and pz <= BuildingManager.STAIR_IZ1 + 0.08 then
        -- (2a) 南端全宽楼层平台
        if pz >= LAND_SOUTH_Z0 - 0.02 then
            for f = 1, topFloor do
                candidates[#candidates + 1] = BuildingManager.GetFloorY(f)
            end
        -- (2b) 北端半层休息平台
        elseif pz <= LAND_NORTH_Z1 + 0.02 then
            for k = 1, topFloor - 1 do
                candidates[#candidates + 1] = BuildingManager.GetHalfY(k)
            end
        -- (2c) 双跑斜段
        else
            local runLen = FLIGHT_Z1 - FLIGHT_Z0
            if px >= MID_RAIL_X then
                -- 东跑：朝 -Z 上行（z 从 FLIGHT_Z1 到 FLIGHT_Z0）
                local t = (FLIGHT_Z1 - pz) / runLen
                if t < 0.0 then t = 0.0 elseif t > 1.0 then t = 1.0 end
                for k = 1, topFloor - 1 do
                    local y0 = BuildingManager.GetFloorY(k)
                    local hy = BuildingManager.GetHalfY(k)
                    candidates[#candidates + 1] = y0 + t * (hy - y0)
                end
            else
                -- 西跑：朝 +Z 上行（z 从 FLIGHT_Z0 到 FLIGHT_Z1）
                local t = (pz - FLIGHT_Z0) / runLen
                if t < 0.0 then t = 0.0 elseif t > 1.0 then t = 1.0 end
                for k = 1, topFloor - 1 do
                    local hy = BuildingManager.GetHalfY(k)
                    local y1 = BuildingManager.GetFloorY(k + 1)
                    candidates[#candidates + 1] = hy + t * (y1 - hy)
                end
            end
        end
    end

    -- 3. 2F~4F 主楼室内地板 & 已安装的室外雨夜观景阳台
    if curY > 2.2 then
        if px >= -6.10 and px <= 6.10 and pz >= -9.80 and pz <= 3.90 then
            for f = 2, topFloor do
                candidates[#candidates + 1] = BuildingManager.GetFloorY(f)
            end
        elseif px >= -5.35 and px <= 5.35 and pz > 3.60 and pz <= 5.25 then
            for f = 2, topFloor do
                if RenovationState.HasFurniture(f, "balcony") then
                    candidates[#candidates + 1] = BuildingManager.GetFloorY(f)
                end
            end
        end
    end

    if #candidates == 0 then
        return nil
    end

    -- 选择与当前脚高 curY 连续衔接（差值 <= 1.15m）且最近的支撑面
    local bestY = nil
    local bestDiff = 1.15
    for i = 1, #candidates do
        local d = math.abs(candidates[i] - curY)
        if d <= bestDiff then
            bestDiff = d
            bestY = candidates[i]
        end
    end
    return bestY
end

--- 把玩家圆从指定 AABB 推出
---@param px number
---@param pz number
---@param radius number
---@param b LayerBlock
---@return number, number
local function ResolveAABB(px, pz, radius, b)
    local cx = math.min(math.max(px, b.minX), b.maxX)
    local cz = math.min(math.max(pz, b.minZ), b.maxZ)
    local dx = px - cx
    local dz = pz - cz
    local d2 = dx * dx + dz * dz
    if d2 > radius * radius then
        return px, pz
    end
    if d2 > 1e-8 then
        local d = math.sqrt(d2)
        local push = radius - d
        return px + dx / d * push, pz + dz / d * push
    end
    local left = px - b.minX + radius
    local right = b.maxX - px + radius
    local near = pz - b.minZ + radius
    local far = b.maxZ - pz + radius
    local m = math.min(left, right, near, far)
    if m == left then
        return b.minX - radius, pz
    elseif m == right then
        return b.maxX + radius, pz
    elseif m == near then
        return px, b.minZ - radius
    end
    return px, b.maxZ + radius
end

--- 解析楼梯塔与 2F~4F 围墙/阳台护栏/软装家具碰撞
---@param px number
---@param pz number
---@param feetY number
---@param radius number
---@return number, number
function BuildingManager.ResolveCollisions(px, pz, feetY, radius)
    for i = 1, #dynamicBlocks_ do
        local b = dynamicBlocks_[i]
        if feetY >= b.minY and feetY <= b.maxY then
            px, pz = ResolveAABB(px, pz, radius, b)
        end
    end
    return px, pz
end

return BuildingManager
