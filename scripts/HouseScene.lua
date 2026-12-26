-- 独立夜间烧烤酒吧场景：参考图的砖面、红雨棚、玻璃店面与冷暖光。
-- 以 1.75 m 成人尺度建模；布局按用户提供的原型俯视图：中央大站立区、靠窗圆桌、
-- 酒吧前台（外侧台面干净无烤炉），内侧矮台阶放空烧烤架，后部工作台与墙上酒柜。
-- 家具使用 TextureBaker 程序化贴图（木纹、钢板、沥青、波纹屋面）提升质感。
-- 玩家不可见,用虚拟摇杆/键盘在店内移动,固定俯视角跟随相机(Game/Player.lua)。
local PropBuilder = require("urhox-libs/Geometry/PropBuilder")
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")
local DecalAtlas = require("urhox-libs/Rendering/DecalAtlas")
local Player = require("Game.Player")
local Patio = require("Game.ExteriorPatio")
local ExteriorDecals = require("Game.Decals")
local AutoDoor = require("Game.AutoDoor")
local Fireworks = require("Game.Fireworks")
local BarKitchen = require("Game.BarKitchen")
local KitchenCurtain = require("Game.KitchenCurtain")
local Cooking = require("Game.FriedRice")
local Dishwash = require("Game.Dishwash")
local CharcoalBed = require("Game.CharcoalBed")
local FrontBBQ = require("Game.FrontBBQ")
local FrontBBQHUD = require("Game.FrontBBQHUD")
local UI = require("urhox-libs/UI")
local CookingHUD = require("Game.CookingHUD")
local KitchenMenu = require("Game.KitchenMenu")
local RainWeather = require("Game.RainWeather")
local ShopEconomy = require("Game.ShopEconomy")
local PlateStock = require("Game.PlateStock")
local RenovationState = require("Game.RenovationState")
local BuildingManager = require("Game.BuildingManager")
local ShopSignage = require("Game.ShopSignage")
local WinterNightDecor = require("Game.WinterNightDecor")
local MarketUI = require("Game.MarketUI")
local RenovationUI = require("Game.RenovationUI")
local LedgerUI = require("Game.LedgerUI")
local StaffState = require("Game.StaffState")
local StaffManager = require("Game.StaffManager")
local StaffUI = require("Game.StaffUI")
local MainHomeUI = require("Game.MainHomeUI")

---@type Scene
local scene_
---@type Node
local cameraNode_
---@type table<string, Material>
local materials_ = {}
---@type Node|nil
local floor1FloorNode_
---@type Node|nil
local floor1WallNode_
---@type Node|nil
local floor1GlowNode_
---@type Node|nil
local frontStepTreadNode_
---@type Node|nil
local signClassicNode_
---@type Node|nil
local signPinkNode_
---@type Node|nil
local signXmasNode_
local atlas_ -- 酒标贴花图集（DecalAtlas）
---@type DecalAtlas|nil
local extAtlas_ -- 店外菜单牌贴花图集（强引用，防止被 GC 后贴花消失）
---@type Material|nil
local skyMaterial_ -- 夜空材质强引用，每帧推进星空闪烁与薄云
---@type Zone|nil
local zone_
---@type Light|nil
local moonLight_
local skyTime_ = 0.0

local HUMAN_HEIGHT = 1.75
local FLOOR_Y = 0.57
local FACADE_Z = 3.05
local ROOM_FRONT_Z = FACADE_Z - 0.36
local REAR_Z = -9.80
local REAR_WALL_Z = REAR_Z - 0.22
local ROOM_DEPTH = ROOM_FRONT_Z - REAR_Z
local ROOM_CENTER_Z = (ROOM_FRONT_Z + REAR_Z) * 0.5
local BUILDING_BACK_Z = REAR_WALL_Z - 0.22
local BUILDING_CENTER_Z = (FACADE_Z + BUILDING_BACK_Z) * 0.5
local BUILDING_DEPTH = FACADE_Z - BUILDING_BACK_Z
local ROOM_CEILING = 6.15
local ROOF_Y = 6.4
local DOOR_HEIGHT = HUMAN_HEIGHT * 1.38
local DOOR_SILL_Y = FLOOR_Y
local DOOR_CENTER_Y = DOOR_SILL_Y + DOOR_HEIGHT * 0.5
local WINDOW_SILL_Y = 1.02
local WINDOW_HEAD_Y = 3.02
-- 店内布局（由后至前）：贴墙酒柜与后部工作台 → 玩家操作通道（约 1.5 m）→
-- 烤架矮台阶 → 前吧台 → 吧凳 → 靠窗圆桌；吧台不贴墙，吧凳与圆桌间留出过人空隙。
local SHELF_Z = REAR_Z + 0.28
local BACKCOUNTER_Z = REAR_Z + 0.34
-- 矮台阶加深做宽烤炉操作台,后部工作台贴墙回移,台阶后缘到工作台前缘仍留 1.5 m 玩家走道。
local TIER_Z = REAR_Z + 2.30
local BAR_Z = REAR_Z + 2.88
local STOOL_Z = BAR_Z + 1.10
local GUEST_ROW_A_Z = REAR_Z + 6.20
local GUEST_ROW_B_Z = REAR_Z + 9.60
local GRILL_X = 0.0

local COLORS = {
    mortar = Color(0.075, 0.055, 0.082, 1.0),
    brickA = Color(0.22, 0.075, 0.085, 1.0),
    brickB = Color(0.29, 0.09, 0.10, 1.0),
    brickC = Color(0.17, 0.065, 0.085, 1.0),
    base = Color(0.11, 0.12, 0.17, 1.0),
    frame = Color(0.035, 0.045, 0.07, 1.0),
    red = Color(0.60, 0.075, 0.095, 1.0),
    redGlow = Color(1.0, 0.16, 0.055, 1.0),
    wood = Color(0.34, 0.16, 0.09, 1.0),
    woodLight = Color(0.62, 0.34, 0.13, 1.0),
    interior = Color(0.30, 0.19, 0.13, 1.0),
    warmGlow = Color(1.0, 0.49, 0.14, 1.0),
}

local function CreateMaterial(name, color, roughness, metallic, emissive, transparent)
    local material = Material:new()
    local technique = transparent
        and "Techniques/PBR/PBRNoTextureAlpha.xml"
        or "Techniques/PBR/PBRNoTexture.xml"
    material:SetTechnique(0, cache:GetResource("Technique", technique))
    material:SetShaderParameter("MatDiffColor", Variant(color))
    material:SetShaderParameter("MatSpecColor", Variant(Color(0.42, 0.42, 0.48, 1.0)))
    material:SetShaderParameter("Metallic", Variant(metallic or 0.0))
    material:SetShaderParameter("Roughness", Variant(roughness or 0.65))
    if emissive ~= nil then
        material:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    materials_[name] = material
    return material
end

-- PropBuilder 道具的着色存在顶点色里，烘焙贴图材质必须开 vertexColor 才能显示。
---@param name string
---@param preset string
---@param opts table
local function BakeMaterial(name, preset, opts)
    opts = opts or {}
    opts.vertexColor = true
    materials_[name] = TextureBaker.CreateMaterial(preset, opts)
end

local function CreateMaterials()
    CreateMaterial("mortar", COLORS.mortar, 0.91)
    CreateMaterial("brickA", COLORS.brickA, 0.86)
    CreateMaterial("brickB", COLORS.brickB, 0.83)
    CreateMaterial("brickC", COLORS.brickC, 0.90)
    CreateMaterial("base", COLORS.base, 0.72)
    CreateMaterial("posterFrame", Color(0.76, 0.58, 0.30, 1.0), 0.28, 0.62, Color(0.10, 0.07, 0.025, 1.0))
    CreateMaterial("posterMat", Color(0.94, 0.90, 0.82, 1.0), 0.78, 0.0, Color(0.16, 0.14, 0.11, 1.0))
    CreateMaterial("stepRiser", Color(0.095, 0.105, 0.15, 1.0), 0.76)
    CreateMaterial("stepNose", Color(0.42, 0.34, 0.22, 1.0), 0.32, 0.55)
    CreateMaterial("stepTreadClassic", Color(0.15, 0.16, 0.21, 1.0), 0.68)
    do
        local stPink = Material:new()
        stPink:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
        local tex = cache:GetResource("Texture2D", "image/renovation/tex_sakura_wood_floor.png")
        if tex ~= nil then
            stPink:SetTexture(TU_DIFFUSE, tex)
        end
        stPink:SetShaderParameter("MatDiffColor", Variant(Color(0.98, 0.94, 0.90, 1.0)))
        stPink:SetShaderParameter("MatSpecColor", Variant(Color(0.28, 0.28, 0.28, 1.0)))
        stPink:SetShaderParameter("MatEmissiveColor", Variant(Color(0.08, 0.06, 0.04, 1.0)))
        stPink:SetShaderParameter("Roughness", Variant(0.46))
        stPink:SetShaderParameter("Metallic", Variant(0.0))
        stPink:SetShaderParameter("UOffset", Variant(Vector4(7.0, 0.0, 0.0, 0.0)))
        stPink:SetShaderParameter("VOffset", Variant(Vector4(0.0, 0.65, 0.0, 0.0)))
        materials_["stepTreadPink"] = stPink

        -- 圣诞冬日童话门前台阶踏面：温润复古红杉暖木地板，与 1F 圣诞红杉室内无缝衔接
        local stXmas = Material:new()
        stXmas:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
        if tex ~= nil then
            stXmas:SetTexture(TU_DIFFUSE, tex)
        end
        stXmas:SetShaderParameter("MatDiffColor", Variant(Color(0.88, 0.64, 0.46, 1.0)))
        stXmas:SetShaderParameter("MatSpecColor", Variant(Color(0.28, 0.28, 0.28, 1.0)))
        stXmas:SetShaderParameter("MatEmissiveColor", Variant(Color(0.08, 0.05, 0.025, 1.0)))
        stXmas:SetShaderParameter("Roughness", Variant(0.46))
        stXmas:SetShaderParameter("Metallic", Variant(0.0))
        stXmas:SetShaderParameter("UOffset", Variant(Vector4(7.0, 0.0, 0.0, 0.0)))
        stXmas:SetShaderParameter("VOffset", Variant(Vector4(0.0, 0.65, 0.0, 0.0)))
        materials_["stepTreadXmas"] = stXmas
    end
    CreateMaterial("kitchenRoof", Color(0.20, 0.21, 0.26, 1.0), 0.72)
    CreateMaterial("frame", COLORS.frame, 0.36, 0.55)
    CreateMaterial("red", COLORS.red, 0.56, 0.0, Color(0.12, 0.012, 0.008, 1.0))
    CreateMaterial("redGlow", COLORS.redGlow, 0.35, 0.0, Color(2.2, 0.11, 0.025, 1.0))
    CreateMaterial("wood", COLORS.wood, 0.60)
    CreateMaterial("woodLight", COLORS.woodLight, 0.50)
    CreateMaterial("interior", COLORS.interior, 0.82)
    CreateMaterial("barBase", Color(0.15, 0.075, 0.055, 1.0), 0.56)
    CreateMaterial("counterTop", Color(0.19, 0.21, 0.24, 1.0), 0.29, 0.12)
    CreateMaterial("grillBody", Color(0.075, 0.065, 0.065, 1.0), 0.38, 0.62)
    CreateMaterial("foodMeat", Color(0.40, 0.105, 0.045, 1.0), 0.56)
    CreateMaterial("signSkewer", Color(0.81, 0.37, 0.10, 1.0), 0.40, 0.0,
        Color(0.65, 0.13, 0.02, 1.0))
    CreateMaterial("signMeat", Color(0.22, 0.055, 0.028, 1.0), 0.52)
    -- 酒瓶玻璃:深色低粗糙度才有锐利镜面高光;roughness 一高就成塑料瓶。
    CreateMaterial("bottleGreen", Color(0.05, 0.13, 0.08, 1.0), 0.07)
    CreateMaterial("bottleAmber", Color(0.26, 0.10, 0.02, 1.0), 0.07)
    CreateMaterial("bottleBrown", Color(0.14, 0.055, 0.016, 1.0), 0.07)
    CreateMaterial("bottleDark", Color(0.014, 0.022, 0.018, 1.0), 0.06)
    CreateMaterial("bottlePale", Color(0.42, 0.55, 0.60, 1.0), 0.08)
    CreateMaterial("bottleNavy", Color(0.04, 0.08, 0.18, 1.0), 0.08)
    CreateMaterial("bottleClear", Color(0.72, 0.80, 0.76, 0.30), 0.06, 0.0, nil, true)
    CreateMaterial("porcelainW", Color(0.88, 0.86, 0.80, 1.0), 0.35)
    -- 锡帽/瓶盖:红酒用暗酒红(亮红配深瓶就是农药瓶配色),干邑金、伏特加银
    CreateMaterial("foilWine", Color(0.20, 0.03, 0.04, 1.0), 0.40)
    CreateMaterial("foilGold", Color(0.72, 0.55, 0.22, 1.0), 0.30)
    CreateMaterial("foilSilver", Color(0.70, 0.72, 0.74, 1.0), 0.25)
    -- 炭火:烧红炭块、炭缝透出的暗红光、表面白灰
    CreateMaterial("ember", Color(0.10, 0.045, 0.03, 1.0), 0.70, 0.0,
        Color(2.6, 0.55, 0.08, 1.0))
    CreateMaterial("emberDim", Color(0.05, 0.02, 0.015, 1.0), 0.80, 0.0,
        Color(0.85, 0.13, 0.02, 1.0))
    CreateMaterial("ash", Color(0.44, 0.43, 0.42, 1.0), 0.85)
    -- 火苗:半透明自发光橙锥,叠在炭床上方。
    CreateMaterial("flame", Color(1.0, 0.42, 0.08, 0.55), 0.5, 0.0,
        Color(2.4, 0.9, 0.18, 1.0), true)
    CreateMaterial("leafGreen", Color(0.14, 0.30, 0.12, 1.0), 0.72)
    CreateMaterial("glass", Color(0.52, 0.72, 0.82, 0.16), 0.13, 0.14, nil, true)
    CreateMaterial("warmGlow", COLORS.warmGlow, 0.32, 0.0, Color(2.6, 1.05, 0.23, 1.0))

    -- 程序化烘焙贴图：大面用 uvMeters 对齐网格面尺寸，家具件用默认 1 UV = 1 m。
    BakeMaterial("bkAsphalt", "asphalt", { uvMeters = Vector2(24.0, 30.0) })
    BakeMaterial("bkConcrete", "concrete_dirty", { uvMeters = Vector2(13.6, 13.3) })
    BakeMaterial("bkRoof", "corrugated_roof",
        { uvMeters = Vector2(13.5, 13.75), color = Color(0.20, 0.21, 0.26, 1.0) })
    BakeMaterial("bkWoodFloor", "wood_dark",
        { uvMeters = Vector2(11.9, 12.7), color = Color(0.58, 0.36, 0.20, 1.0) })
    BakeMaterial("bkPanelRear", "wood_dark",
        { uvMeters = Vector2(11.85, 5.58), color = Color(0.48, 0.30, 0.17, 1.0) })
    BakeMaterial("bkPanelSide", "wood_dark",
        { uvMeters = Vector2(12.5, 5.58), color = Color(0.44, 0.27, 0.15, 1.0) })
    BakeMaterial("bkWoodFurn", "wood_dark", { color = Color(0.52, 0.31, 0.16, 1.0) })
    BakeMaterial("bkWoodLight", "wood_pallet", { color = Color(0.66, 0.44, 0.24, 1.0) })
    BakeMaterial("bkSteel", "steel_dark", {})
    BakeMaterial("brass", "brass", {})
    materials_["shopSign"] = ShopSignage.GetSignMaterial()
    materials_["shopLogo"] = ShopSignage.GetLogoMaterial()
end

-- 酒标贴花图集：用 NanoVG 画三款酒标（文字 + 图案），包在瓶身上。
local function CreateLabelAtlas()
    atlas_ = DecalAtlas.new({ size = 2048 })
    atlas_:Add("labelWhiskey", 448, 320, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(238, 226, 200, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, 10, 10, w - 20, h - 20)
        nvgStrokeColor(vg, nvgRGBA(96, 48, 18, 255))
        nvgStrokeWidth(vg, 6)
        nvgStroke(vg)
        DecalAtlas.Text(vg, "WHISKY", w / 2, h * 0.32,
            { size = 84, color = nvgRGBA(72, 34, 12, 255) })
        DecalAtlas.Text(vg, "SCOTCH  750ml", w / 2, h * 0.60,
            { size = 44, color = nvgRGBA(120, 74, 30, 255) })
        DecalAtlas.Text(vg, "EST. 1962", w / 2, h * 0.82,
            { size = 34, spacing = 6, color = nvgRGBA(120, 74, 30, 255) })
    end)
    atlas_:Add("labelWine", 384, 320, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(24, 42, 30, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "RESERVE", w / 2, h * 0.28,
            { size = 66, spacing = 8, color = nvgRGBA(212, 176, 106, 255) })
        nvgBeginPath(vg)
        nvgRect(vg, w * 0.2, h * 0.50, w * 0.6, 4)
        nvgFillColor(vg, nvgRGBA(212, 176, 106, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "干红葡萄酒", w / 2, h * 0.68,
            { size = 52, color = nvgRGBA(226, 198, 132, 255) })
        DecalAtlas.Text(vg, "2018", w / 2, h * 0.87,
            { size = 40, color = nvgRGBA(212, 176, 106, 255) })
    end)
    atlas_:Add("labelGin", 448, 320, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(232, 238, 240, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, w / 2, h * 0.34, 62)
        nvgStrokeColor(vg, nvgRGBA(38, 84, 124, 255))
        nvgStrokeWidth(vg, 8)
        nvgStroke(vg)
        DecalAtlas.Text(vg, "G", w / 2, h * 0.34,
            { size = 76, color = nvgRGBA(38, 84, 124, 255) })
        DecalAtlas.Text(vg, "DRY GIN", w / 2, h * 0.66,
            { size = 62, spacing = 10, color = nvgRGBA(38, 84, 124, 255) })
        DecalAtlas.Text(vg, "LONDON DRY", w / 2, h * 0.85,
            { size = 36, spacing = 4, color = nvgRGBA(84, 110, 130, 255) })
    end)
    -- 红酒标:米白底酒红框,经典酒庄风
    atlas_:Add("labelRed", 384, 320, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(244, 238, 224, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, 12, 12, w - 24, h - 24)
        nvgStrokeColor(vg, nvgRGBA(110, 22, 30, 255))
        nvgStrokeWidth(vg, 7)
        nvgStroke(vg)
        -- 中央纹章:菱形 + 内嵌年份
        nvgBeginPath(vg)
        nvgMoveTo(vg, w / 2, h * 0.16)
        nvgLineTo(vg, w * 0.68, h * 0.36)
        nvgLineTo(vg, w / 2, h * 0.56)
        nvgLineTo(vg, w * 0.32, h * 0.36)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(110, 22, 30, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "16", w / 2, h * 0.335,
            { size = 44, color = nvgRGBA(244, 238, 224, 255) })
        DecalAtlas.Text(vg, "GRAND VIN", w / 2, h * 0.70,
            { size = 56, spacing = 8, color = nvgRGBA(60, 30, 22, 255) })
        DecalAtlas.Text(vg, "BORDEAUX", w / 2, h * 0.87,
            { size = 38, spacing = 6, color = nvgRGBA(110, 22, 30, 255) })
    end)
    -- 干邑标:深棕底金框金字
    atlas_:Add("labelBrandy", 448, 320, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(56, 33, 16, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, 12, 12, w - 24, h - 24)
        nvgStrokeColor(vg, nvgRGBA(206, 162, 84, 255))
        nvgStrokeWidth(vg, 6)
        nvgStroke(vg)
        DecalAtlas.Text(vg, "COGNAC", w / 2, h * 0.30,
            { size = 68, spacing = 8, color = nvgRGBA(226, 186, 112, 255) })
        DecalAtlas.Text(vg, "V · S · O · P", w / 2, h * 0.58,
            { size = 48, spacing = 6, color = nvgRGBA(206, 162, 84, 255) })
        DecalAtlas.Text(vg, "GRANDE CHAMPAGNE", w / 2, h * 0.82,
            { size = 30, spacing = 4, color = nvgRGBA(168, 130, 70, 255) })
    end)
    -- 伏特加标:纯白极简,黑字蓝条
    atlas_:Add("labelVodka", 384, 320, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(248, 248, 246, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, 0, h * 0.72, w, 26)
        nvgFillColor(vg, nvgRGBA(36, 62, 110, 255))
        nvgFill(vg)
        DecalAtlas.Text(vg, "VODKA", w / 2, h * 0.34,
            { size = 82, spacing = 12, color = nvgRGBA(28, 28, 30, 255) })
        DecalAtlas.Text(vg, "TRIPLE DISTILLED", w / 2, h * 0.56,
            { size = 34, spacing = 6, color = nvgRGBA(96, 96, 102, 255) })
        DecalAtlas.Text(vg, "40% VOL", w / 2, h * 0.90,
            { size = 40, color = nvgRGBA(248, 248, 246, 255) })
    end)
    -- 厨房门牌:深木底 + 暖金字（挂在左墙厨房门洞上方）
    atlas_:Add("kitchenSign", 640, 200, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(42, 26, 16, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, 10, 10, w - 20, h - 20)
        nvgStrokeColor(vg, nvgRGBA(206, 162, 84, 255))
        nvgStrokeWidth(vg, 5)
        nvgStroke(vg)
        DecalAtlas.Text(vg, "厨 房", w / 2, h * 0.40,
            { size = 78, spacing = 10, color = nvgRGBA(232, 198, 128, 255) })
        DecalAtlas.Text(vg, "KITCHEN", w / 2, h * 0.76,
            { size = 42, spacing = 12, color = nvgRGBA(206, 162, 84, 255) })
    end)
    -- 洗碗区挂牌:深海钢蓝底 + 清爽水蓝双框 + 盘子水花小图标（挂在后厨东墙 L 型洗碗区上方）
    atlas_:Add("dishwashSign", 640, 200, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(24, 44, 62, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, 10, 10, w - 20, h - 20)
        nvgStrokeColor(vg, nvgRGBA(112, 214, 232, 255))
        nvgStrokeWidth(vg, 5)
        nvgStroke(vg)
        -- 左侧盘子与泡泡小图标
        nvgBeginPath(vg)
        nvgCircle(vg, 86, h * 0.50, 44)
        nvgStrokeColor(vg, nvgRGBA(232, 248, 252, 235))
        nvgStrokeWidth(vg, 5)
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, 86, h * 0.50, 26)
        nvgStrokeColor(vg, nvgRGBA(112, 214, 232, 200))
        nvgStrokeWidth(vg, 3)
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, 122, h * 0.28, 9)
        nvgCircle(vg, 136, h * 0.44, 6)
        nvgFillColor(vg, nvgRGBA(168, 238, 248, 240))
        nvgFill(vg)
        DecalAtlas.Text(vg, "洗 碗 区", w * 0.58, h * 0.40,
            { size = 76, spacing = 10, color = nvgRGBA(240, 250, 255, 255) })
        DecalAtlas.Text(vg, "DISHWASH", w * 0.58, h * 0.76,
            { size = 40, spacing = 10, color = nvgRGBA(126, 220, 238, 255) })
    end)
    -- 白酒标:白底红字红框
    atlas_:Add("labelBaijiu", 384, 320, function(vg, w, h)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, w, h)
        nvgFillColor(vg, nvgRGBA(250, 246, 238, 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, 12, 12, w - 24, h - 24)
        nvgStrokeColor(vg, nvgRGBA(186, 32, 28, 255))
        nvgStrokeWidth(vg, 8)
        nvgStroke(vg)
        DecalAtlas.Text(vg, "二锅头", w / 2, h * 0.34,
            { size = 88, color = nvgRGBA(186, 32, 28, 255) })
        DecalAtlas.Text(vg, "清香型白酒", w / 2, h * 0.60,
            { size = 44, color = nvgRGBA(60, 44, 34, 255) })
        DecalAtlas.Text(vg, "56%vol  500ml", w / 2, h * 0.84,
            { size = 36, color = nvgRGBA(120, 40, 36, 255) })
    end)
    atlas_:Bake()
    materials_["decal"] = atlas_:CreateSharedMaterial()
end

local function AddBox(builder, materialName, x, y, z, width, height, depth, color, castShadows)
    builder:Add(materialName, BoxGeometry(width, height, depth):Translate(x, y, z), {
        color = color or Color.WHITE,
        castShadows = castShadows ~= false,
    })
end

-- 倒角盒：UV 按米、棱边有柔和高光，是贴图家具的主力零件。
local function AddChamferBox(builder, materialName, x, y, z, w, h, d, chamfer, castShadows)
    builder:Add(materialName,
        ChamferBoxGeometry(w, h, d, chamfer or 0.012):Translate(x, y, z), {
            color = Color.WHITE,
            castShadows = castShadows ~= false,
        })
end

local function AddGeometry(builder, materialName, geometry, color, castShadows)
    builder:Add(materialName, geometry, {
        color = color or Color.WHITE,
        castShadows = castShadows ~= false,
    })
end

-- 贴图圆柱按米平铺，避免 0..1 UV 拉伸。
local function AddWoodCylinder(builder, materialName, rt, rb, h, seg, x, y, z)
    AddGeometry(builder, materialName,
        CylinderGeometry(rt, rb, h, seg):ScaleUVToMeters():Translate(x, y, z))
end

-- 水平放置的圆环（脚蹬、桌沿）。
local function AddFlatTorus(builder, materialName, radius, tube, x, y, z)
    AddGeometry(builder, materialName,
        TorusGeometry(radius, tube, 8, 32)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
            :Translate(x, y, z))
end

-- 贴图材质(海报等装饰面):PBR 漫反射贴图,按路径缓存。
---@type table<string, Material>
local texturedMats_ = {}
local function TexturedMaterial(texturePath, roughness)
    local key = texturePath .. "|" .. string.format("%.2f", roughness)
    local cached = texturedMats_[key]
    if cached ~= nil then
        return cached
    end
    local m = Material:new()
    m:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRDiff.xml"))
    m:SetTexture(TU_DIFFUSE, cache:GetResource("Texture2D", texturePath))
    m:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    m:SetShaderParameter("MatSpecColor", Variant(Color(0.3, 0.3, 0.3, 1.0)))
    m:SetShaderParameter("Metallic", Variant(0.0))
    m:SetShaderParameter("Roughness", Variant(roughness))
    texturedMats_[key] = m
    return m
end

-- 侧墙画廊级双层立体相框：完整四边闭合香槟金/古铜深框 + 凹入式奶油白艺术卡纸画垫 + 细金内边 + 高清美食画芯 + 顶部极简画灯。
-- 尺寸：外框高 1.40 m × 宽 1.00 m；画芯 1.14 × 0.76（竖版 2:3 美食特写），零缺口、零 Z-Fighting。
---@param sideDir number -1 = 西墙(内表面 -5.75, 朝 +X), 1 = 东墙(内表面 +5.75, 朝 -X)
---@param matName string materials_ 中的贴图材质名
local function AddWallPoster(builder, sideDir, y, z, matName)
    local outW, outH = 1.00, 1.40
    local bar = 0.048
    local innerW, innerH = outW - bar * 2, outH - bar * 2
    local frameX = sideDir * 5.722 -- 紧贴墙面 ±5.75，向室内立体凸出 5.6 cm

    -- 1. 外框四边严丝合缝闭合（上下满宽，左右严卡上下之间，彻底杜绝四角缺口/叠面）
    AddChamferBox(builder, "posterFrame", frameX, y + (outH - bar) * 0.5, z,
        0.056, bar, outW, 0.006)
    AddChamferBox(builder, "posterFrame", frameX, y - (outH - bar) * 0.5, z,
        0.056, bar, outW, 0.006)
    AddChamferBox(builder, "posterFrame", frameX, y, z + (outW - bar) * 0.5,
        0.056, innerH, bar, 0.006)
    AddChamferBox(builder, "posterFrame", frameX, y, z - (outW - bar) * 0.5,
        0.056, innerH, bar, 0.006)

    -- 2. 博物馆奶油白艺术卡纸画垫（凹进外框 3.3 cm，四周呈现高级装裱白边与立体框影）
    AddBox(builder, "posterMat", sideDir * 5.736, y, z, 0.018, innerH, innerW, nil, false)

    -- 3. 画芯外圈极细金线内衬（宽 1.2 cm，微凸出卡纸 4 mm）
    local artW, artH = 0.76, 1.14
    local inBar = 0.012
    local lineX = sideDir * 5.724
    AddBox(builder, "posterFrame", lineX, y + (artH + inBar) * 0.5, z,
        0.008, inBar, artW + inBar * 2, nil, false)
    AddBox(builder, "posterFrame", lineX, y - (artH + inBar) * 0.5, z,
        0.008, inBar, artW + inBar * 2, nil, false)
    AddBox(builder, "posterFrame", lineX, y, z + (artW + inBar) * 0.5,
        0.008, artH, inBar, nil, false)
    AddBox(builder, "posterFrame", lineX, y, z - (artW + inBar) * 0.5,
        0.008, artH, inBar, nil, false)

    -- 4. 高清美食海报画芯（稳浮于卡纸前方 6 mm，绝不闪烁）
    AddGeometry(builder, matName,
        BoxGeometry(0.003, artH, artW):Translate(sideDir * 5.721, y, z), nil, false)

    -- 5. 顶部极简画廊小射灯（墙座 + 细悬臂 + 精致灯管）
    local lampY = y + outH * 0.5 + 0.085
    AddChamferBox(builder, "posterFrame", sideDir * 5.735, lampY, z,
        0.030, 0.042, 0.12, 0.004, false)
    AddBox(builder, "posterFrame", sideDir * 5.665, lampY + 0.012, z,
        0.13, 0.014, 0.016, nil, false)
    AddChamferBox(builder, "posterFrame", sideDir * 5.595, lampY, z,
        0.036, 0.026, 0.42, 0.006, false)
    AddBox(builder, "warmGlow", sideDir * 5.598, lampY - 0.015, z,
        0.016, 0.008, 0.36, nil, false)
end

-- 啤酒瓶:绿玻璃长颈瓶(330 ml,总高 0.245)+ 金色瓶盖。
local function AddBeerBottle(builder, x, baseY, z)
    AddGeometry(builder, "bottleGreen",
        LatheGeometry({
            Vector2(0, 0), Vector2(0.028, 0), Vector2(0.0335, 0.008),
            Vector2(0.0335, 0.15), Vector2(0.030, 0.17), Vector2(0.019, 0.19),
            Vector2(0.0135, 0.205), Vector2(0.013, 0.222), Vector2(0.0155, 0.228),
            Vector2(0.0155, 0.242), Vector2(0, 0.247),
        }, 16):Translate(x, baseY, z))
    AddWoodCylinder(builder, "foilGold", 0.017, 0.017, 0.018, 10,
        x, baseY + 0.242, z)
end

-- 扎啤杯:透明玻璃杯 + 琥珀酒液 + 白色泡沫顶。
local function AddBeerGlass(builder, x, baseY, z)
    AddGeometry(builder, "glass",
        CylinderGeometry(0.038, 0.033, 0.14, 14):Translate(x, baseY + 0.07, z))
    AddGeometry(builder, "bottleAmber",
        CylinderGeometry(0.034, 0.034, 0.085, 14):Translate(x, baseY + 0.045, z))
    AddGeometry(builder, "porcelainW",
        SphereGeometry(1.0, 12, 8):Scale(0.036, 0.02, 0.036):Translate(x, baseY + 0.095, z))
end

local function AttachBuilder(name, builder)
    local node = scene_:CreateChild(name)
    PropBuilder.Attach(node, builder:Build(), materials_)
    return node
end

---@param builder PropBuilder
---@param x number
---@param skipKitchen boolean 左侧墙（+X）在厨房附楼覆盖范围内跳过外砖（附楼屋顶以上仍保留）
---@param skipStair? boolean 右侧墙（-X）在西侧观景楼梯塔覆盖范围内跳过外砖
local function AddSideBrickwork(builder, x, skipKitchen, skipStair)
    local y = FLOOR_Y + 0.10
    local row = 0
    while y < ROOF_Y - 0.20 do
        local z = BUILDING_BACK_Z + 0.08 + (row % 2) * 0.27
        while z < FACADE_Z - 0.16 do
            local endZ = math.min(z + 0.48, FACADE_Z - 0.08)
            if endZ - z > 0.16 then
                local zc = (z + endZ) * 0.5
                local inKitchen = skipKitchen and y < 3.95
                    and zc > BarKitchen.Z0 and zc < BarKitchen.Z1
                local inStair = skipStair
                    and zc > BuildingManager.STAIR_Z0 and zc < BuildingManager.STAIR_Z1
                if not inKitchen and not inStair then
                    local choice = (row + math.floor((z + 12.0) * 2.0)) % 3
                    local mat = choice == 0 and "brickA" or (choice == 1 and "brickB" or "brickC")
                    AddBox(builder, mat, x, y, zc, 0.07, 0.20, endZ - z)
                end
            end
            z = z + 0.54
        end
        row = row + 1
        y = y + 0.265
    end
end

local function AddFrontBrickwork(builder, faceZ, minY)
    local y = minY
    local row = 0
    while y < ROOF_Y - 0.18 do
        local x = -6.23 - (row % 2) * 0.30
        while x < 6.23 do
            local left = math.max(x, -6.23)
            local right = math.min(x + 0.56, 6.23)
            if right - left > 0.18 then
                local choice = (row + math.floor((x + 7.0) * 3.0)) % 3
                local mat = choice == 0 and "brickA" or (choice == 1 and "brickB" or "brickC")
                AddBox(builder, mat, (left + right) * 0.5, y, faceZ,
                    right - left, 0.19, 0.065)
            end
            x = x + 0.61
        end
        row = row + 1
        y = y + 0.265
    end
end

-- 全新 3D 圆形霓虹品牌 Logo 灯箱（替代旧棕色肉球串）：
-- 铸铁圆筒外壳 + 砖墙承重托臂 + 黄铜外圈 + 3D 发光琥珀金霓虹环 + 正面 512px 炭火月夜双串品牌徽章
local function AddSkewerSign(builder)
    local lx = 4.58
    local ly = 5.38
    local lz = FACADE_Z + 0.72
    local R = 0.76

    -- 后背固定托座与上下左右 4 根铸铁承重支腿（锚入前立面红砖墙）
    AddBox(builder, "frame", lx, ly, FACADE_Z + 0.56, 0.90, 0.90, 0.16)
    for _, ang in ipairs({ 45, 135, 225, 315 }) do
        local rad = math.rad(ang)
        AddBox(builder, "frame", lx + math.cos(rad) * 0.56, ly + math.sin(rad) * 0.56,
            FACADE_Z + 0.58, 0.10, 0.10, 0.26)
    end

    -- 铸铁圆形灯箱机身（圆柱旋转使圆形端面朝 +Z 街道）
    AddGeometry(builder, "frame",
        CylinderGeometry(R, R, 0.22, 40)
            :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
            :Translate(lx, ly, lz))
    -- 精致黄铜压边装饰外圈
    AddGeometry(builder, "brass",
        TorusGeometry(R - 0.015, 0.028, 12, 40)
            :Translate(lx, ly, lz + 0.105))
    -- 外围 3D 发光霓虹光环（复用 redGlow，切整栋粉红时同步变梦幻樱花粉光环！）
    AddGeometry(builder, "redGlow",
        TorusGeometry(R + 0.045, 0.020, 10, 40)
            :Translate(lx, ly, lz + 0.075), nil, false)
end

local function CreateArchitecture()
    local shell = PropBuilder.new()
    local facade = PropBuilder.new()
    local glass = PropBuilder.new()

    -- 室内约 12.5 m 深、11.8 m 宽；墙、地台和屋面共享同一进深边界（地台与台阶共享 base 材质便于整栋换装同步洁白）。
    AddBox(shell, "bkAsphalt", 0.0, -0.20, 0.0, 24.0, 0.36, 30.0)
    AddBox(shell, "base", 0.0, FLOOR_Y - 0.27, BUILDING_CENTER_Z,
        13.55, 0.50, BUILDING_DEPTH)
    AddBox(shell, "mortar", 0.0, ROOM_CEILING * 0.5, REAR_WALL_Z,
        13.05, ROOM_CEILING, 0.44)
    -- 西侧外墙（-X）留出通往西侧全景玻璃楼梯塔的拱门洞（z∈[STAIR_DOOR_Z0, STAIR_DOOR_Z1]）
    local sDoorZ0 = BuildingManager.STAIR_DOOR_Z0
    local sDoorZ1 = BuildingManager.STAIR_DOOR_Z1
    local sDoorTop = FLOOR_Y + BuildingManager.STAIR_DOOR_H
    local sDoorMidZ = (sDoorZ0 + sDoorZ1) * 0.5
    local sDoorW = sDoorZ1 - sDoorZ0
    AddBox(shell, "mortar", -6.34, ROOM_CEILING * 0.5, (BUILDING_BACK_Z + sDoorZ0) * 0.5,
        0.48, ROOM_CEILING, sDoorZ0 - BUILDING_BACK_Z)
    AddBox(shell, "mortar", -6.34, ROOM_CEILING * 0.5, (sDoorZ1 + FACADE_Z) * 0.5,
        0.48, ROOM_CEILING, FACADE_Z - sDoorZ1)
    AddBox(shell, "mortar", -6.34, (sDoorTop + ROOM_CEILING) * 0.5, sDoorMidZ,
        0.48, ROOM_CEILING - sDoorTop, sDoorW)
    AddBox(shell, "mortar", -6.34, FLOOR_Y * 0.5, sDoorMidZ,
        0.48, FLOOR_Y, sDoorW)
    -- 左侧墙（+X）在酒柜左侧开厨房门洞（z∈[DOOR_Z0, DOOR_Z1]，高 DOOR_TOP）：
    -- 厚砖墙拆成门后段、门前段、门楣上段和门槛下段四块。
    local kDoorZ0 = BarKitchen.DOOR_Z0
    local kDoorZ1 = BarKitchen.DOOR_Z1
    local kDoorTop = BarKitchen.DOOR_TOP
    local kDoorMidZ = (kDoorZ0 + kDoorZ1) * 0.5
    local kDoorW = kDoorZ1 - kDoorZ0
    AddBox(shell, "mortar", 6.34, ROOM_CEILING * 0.5, (BUILDING_BACK_Z + kDoorZ0) * 0.5,
        0.48, ROOM_CEILING, kDoorZ0 - BUILDING_BACK_Z)
    AddBox(shell, "mortar", 6.34, ROOM_CEILING * 0.5, (kDoorZ1 + FACADE_Z) * 0.5,
        0.48, ROOM_CEILING, FACADE_Z - kDoorZ1)
    AddBox(shell, "mortar", 6.34, (kDoorTop + ROOM_CEILING) * 0.5, kDoorMidZ,
        0.48, ROOM_CEILING - kDoorTop, kDoorW)
    AddBox(shell, "mortar", 6.34, FLOOR_Y * 0.5, kDoorMidZ,
        0.48, FLOOR_Y, kDoorW)
    -- 1F 顶结构板（2F 叠建时正好作为 2F 楼板底托；顶层最终屋顶与女儿墙由 BuildingManager 动态升高）
    AddBox(shell, "mortar", 0.0, ROOF_Y - 0.14, BUILDING_CENTER_Z,
        13.15, 0.20, BUILDING_DEPTH + 0.10)
    AddSideBrickwork(shell, 6.555, true, false)
    AddSideBrickwork(shell, -6.555, false, true)

    -- 门前整宽贯通欧式四级台阶（x∈[-6.14, +6.14]，彻底消除中间两条黑缝）：
    -- 室内地坪 0.57 顺畅降到人行道 0.05（0.57 / 0.46 / 0.30 / 0.14），
    -- 每级采用「下部立面基层 stepRiser + 顶部 3.6cm 微挑沿踏面板 stepTread + 前缘防滑压条 stepNose」三层立体分色，零 Z-Fighting、级差清晰！
    local stepTreadBuilder = PropBuilder.new()
    local FULL_STEP_W = 12.28
    local TREAD_H = 0.036
    ---@type { h: number, z: number, d: number }[]
    local frontSteps = {
        { h = FLOOR_Y, z = 3.73, d = 0.52 },
        { h = 0.46,    z = 4.31, d = 0.66 },
        { h = 0.30,    z = 5.04, d = 0.80 },
        { h = 0.14,    z = 5.84, d = 0.80 },
    }
    for _, st in ipairs(frontSteps) do
        local riserH = st.h - TREAD_H
        if riserH > 0.005 then
            -- 立面基层微内收 1.2cm，在踏面板下沿形成自然立体挑沿阴影
            AddBox(shell, "stepRiser", 0.0, riserH * 0.5, st.z - 0.006,
                FULL_STEP_W - 0.04, riserH, st.d - 0.012)
        end
        -- 独立踏面板（经典红=深青石踏面 / 樱花粉白=温润蜂蜜浅实木，无缝延伸进 1F 室内地板）
        AddBox(stepTreadBuilder, "stepTreadClassic", 0.0, st.h - TREAD_H * 0.5, st.z,
            FULL_STEP_W, TREAD_H, st.d)
        -- 每级前缘精致防滑收口条（高 1.8cm，勾勒清晰级差线条）
        AddBox(shell, "stepNose", 0.0, st.h - 0.010, st.z + st.d * 0.5 + 0.005,
            FULL_STEP_W + 0.01, 0.020, 0.022)
    end
    AddBox(shell, "base", 0.0, FLOOR_Y - 0.14, ROOM_FRONT_Z - 0.35,
        11.8, 0.24, 0.72)

    -- 前立面开玻璃窗与双开门洞，厚砖墙分别落在窗下、门侧和门楣。
    -- 窗下矮墙覆盖整段 |x| 1.48..6.10（原 3.55 宽只盖到 2.775，门垛与窗之间漏空）。
    for _, x in ipairs({ -3.79, 3.79 }) do
        AddBox(facade, "mortar", x, (FLOOR_Y + WINDOW_SILL_Y) * 0.5,
            FACADE_Z + 0.30, 4.62, WINDOW_SILL_Y - FLOOR_Y, 0.72)
    end
    for _, x in ipairs({ -1.28, 1.28 }) do
        AddBox(facade, "mortar", x, DOOR_CENTER_Y, FACADE_Z + 0.30,
            0.40, DOOR_HEIGHT, 0.72)
    end
    AddBox(facade, "mortar", 0.0, (DOOR_SILL_Y + DOOR_HEIGHT + ROOM_CEILING) * 0.5,
        FACADE_Z + 0.30, 12.45, ROOM_CEILING - DOOR_SILL_Y - DOOR_HEIGHT, 0.72)
    AddFrontBrickwork(facade, FACADE_Z + 0.30, 4.50)

    -- 竖向窗框：门垛两侧、窗中挺、外侧收口（左右镜像）。
    for _, sx in ipairs({ -1, 1 }) do
        for _, px in ipairs({ 1.505, 3.79, 6.06 }) do
            AddBox(facade, "frame", sx * px, DOOR_CENTER_Y, FACADE_Z + 0.39,
                px == 6.06 and 0.08 or 0.07, DOOR_HEIGHT, 0.16)
        end
    end
    -- 窗下横框 + 门楣横框（不再横跨门洞，门槛保持平整）
    for _, sx in ipairs({ -1, 1 }) do
        AddBox(facade, "frame", sx * 3.79, WINDOW_SILL_Y + 0.03, FACADE_Z + 0.39,
            4.50, 0.06, 0.16)
    end
    AddBox(facade, "frame", 0.0, DOOR_SILL_Y + DOOR_HEIGHT + 0.03,
        FACADE_Z + 0.39, 12.24, 0.08, 0.16)
    -- 门框上槛与地轨收边（门槛与室内地面齐平）
    AddBox(facade, "frame", 0.0, FLOOR_Y + 0.012, FACADE_Z + 0.39,
        2.24, 0.024, 0.18)
    -- 固定玻璃：覆盖整段窗洞 |x| 1.48..6.10，上下顶到窗台与过梁，不留缺口
    for _, sx in ipairs({ -1, 1 }) do
        AddBox(glass, "glass", sx * 3.79, (WINDOW_SILL_Y + WINDOW_HEAD_Y) * 0.5,
            FACADE_Z + 0.405, 4.50, WINDOW_HEAD_Y - WINDOW_SILL_Y, 0.035, nil, false)
    end
    -- 双开门改为独立可滑动门扇（CreateAutoDoor 创建），不再并入静态玻璃合批。

    -- 1F 门头复古自发光主灯箱招牌（经典红 / 樱花粉红双节点瞬间切换）+ 顶部 4 盏复古招牌射灯 + 右侧圆形品牌 Logo 灯箱
    AddBox(facade, "frame", -1.32, 5.38, FACADE_Z + 0.64, 8.58, 1.47, 0.22)
    AddBox(facade, "red", -1.32, 5.38, FACADE_Z + 0.78, 8.36, 1.25, 0.09)
    -- 顶部 4 盏复古黑铁弯臂招牌射灯（增加真实商业门头立体层次）
    for _, sx in ipairs({ -4.55, -2.40, -0.24, 1.92 }) do
        local sy = 6.18
        AddBox(facade, "frame", sx, sy, FACADE_Z + 0.64, 0.08, 0.08, 0.14)
        AddBox(facade, "frame", sx, sy + 0.04, FACADE_Z + 0.96, 0.032, 0.032, 0.56)
        AddGeometry(facade, "frame", ConeGeometry(0.11, 0.12, 14)
            :ApplyQuaternion(Quaternion(-24.0, Vector3.RIGHT))
            :Translate(sx, sy - 0.02, FACADE_Z + 1.22))
        AddGeometry(facade, "warmGlow", SphereGeometry(0.038, 10, 8)
            :Translate(sx, sy - 0.08, FACADE_Z + 1.20), nil, false)
    end
    AddBox(facade, "frame", -1.32, 4.64, FACADE_Z + 0.70, 8.58, 0.06, 0.12)
    AddBox(facade, "redGlow", 0.0, 4.46, FACADE_Z + 0.84, 13.12, 0.075, 0.09)
    AddSkewerSign(facade)

    -- 经典红 & 樱花粉两套门头招牌 + 圆形 Logo 贴花独立挂载，切整栋外观时 0ms 秒切
    local signClassic = PropBuilder.new()
    AddGeometry(signClassic, "shopSign",
        ShopSignage.BuildPlane("main_sign", 1.24, Vector3(-1.32, 5.38, FACADE_Z + 0.838)),
        nil, false)
    AddGeometry(signClassic, "shopLogo",
        ShopSignage.BuildPlane("brand_logo", 1.42, Vector3(4.58, 5.38, FACADE_Z + 0.842)),
        nil, false)
    signClassicNode_ = AttachBuilder("StorefrontSignClassic", signClassic)

    local signPink = PropBuilder.new()
    AddGeometry(signPink, "shopSign",
        ShopSignage.BuildPlane("main_sign_pink", 1.24, Vector3(-1.32, 5.38, FACADE_Z + 0.838)),
        nil, false)
    AddGeometry(signPink, "shopLogo",
        ShopSignage.BuildPlane("brand_logo_pink", 1.42, Vector3(4.58, 5.38, FACADE_Z + 0.842)),
        nil, false)
    signPinkNode_ = AttachBuilder("StorefrontSignPink", signPink)
    signPinkNode_:SetDeepEnabled(false)

    local signXmas = PropBuilder.new()
    AddGeometry(signXmas, "shopSign",
        ShopSignage.BuildPlane("main_sign_xmas", 1.24, Vector3(-1.32, 5.38, FACADE_Z + 0.838)),
        nil, false)
    AddGeometry(signXmas, "shopLogo",
        ShopSignage.BuildPlane("brand_logo_xmas", 1.42, Vector3(4.58, 5.38, FACADE_Z + 0.842)),
        nil, false)
    signXmasNode_ = AttachBuilder("StorefrontSignXmas", signXmas)
    signXmasNode_:SetDeepEnabled(false)

    -- 红布雨棚有厚度、坡面与分色垂边。
    facade:Push(Vector3(0.0, 3.92, FACADE_Z + 0.78), Quaternion(15.0, Vector3.RIGHT))
    AddBox(facade, "red", 0.0, 0.0, 0.0, 13.72, 0.24, 1.86)
    for i = 1, 16 do
        local x = -6.43 + (i - 0.5) * 0.805
        AddBox(facade, i % 2 == 0 and "brickB" or "red", x, 0.132, 0.0,
            0.78, 0.045, 1.81)
    end
    AddBox(facade, "red", 0.0, -0.15, 0.89, 13.72, 0.31, 0.10)
    for i = 1, 16 do
        local x = -6.43 + (i - 0.5) * 0.805
        AddBox(facade, i % 2 == 0 and "brickB" or "red", x, -0.15, 0.951,
            0.78, 0.29, 0.045)
    end
    facade:Pop()
    for _, x in ipairs({ -4.8, -1.7, 1.7, 4.8 }) do
        AddBox(facade, "warmGlow", x, 3.62, FACADE_Z + 1.10, 0.42, 0.055, 0.26)
    end

    AttachBuilder("HouseExterior", shell)
    frontStepTreadNode_ = AttachBuilder("FrontStepTreads", stepTreadBuilder)
    AttachBuilder("StorefrontFacade", facade)
    AttachBuilder("StorefrontGlass", glass)
end

-- === 家具 ===

local function AddPendantLamp(builder, x, y, z)
    -- 吊杆从灯罩顶一直伸到天花板顶板,顶端法兰盘收口固定,不悬空。
    local rodTop = ROOM_CEILING - 0.17
    AddBox(builder, "frame", x, (y + 0.10 + rodTop) * 0.5, z,
        0.03, rodTop - y - 0.10, 0.03)
    AddWoodCylinder(builder, "frame", 0.055, 0.065, 0.05, 10, x, rodTop - 0.02, z)
    AddGeometry(builder, "woodLight", ConeGeometry(0.36, 0.28, 20):Translate(x, y, z))
    AddFlatTorus(builder, "wood", 0.345, 0.018, x, y - 0.13, z)
    AddGeometry(builder, "warmGlow", SphereGeometry(0.07, 12, 8)
        :Translate(x, y - 0.20, z), nil, false)
end

local function AddBarStool(builder, x, z)
    AddGeometry(builder, "frame", CylinderGeometry(0.30, 0.30, 0.06, 20)
        :Translate(x, FLOOR_Y + 0.03, z))
    AddGeometry(builder, "frame", CylinderGeometry(0.055, 0.055, 0.64, 12)
        :Translate(x, FLOOR_Y + 0.37, z))
    AddFlatTorus(builder, "frame", 0.19, 0.018, x, FLOOR_Y + 0.24, z)
    AddWoodCylinder(builder, "bkWoodLight", 0.27, 0.27, 0.075, 20,
        x, FLOOR_Y + 0.73, z)
    AddBox(builder, "frame", x - 0.14, FLOOR_Y + 0.95, z + 0.20, 0.035, 0.42, 0.035)
    AddBox(builder, "frame", x + 0.14, FLOOR_Y + 0.95, z + 0.20, 0.035, 0.42, 0.035)
    AddChamferBox(builder, "bkWoodLight", x, FLOOR_Y + 1.18, z + 0.20,
        0.44, 0.10, 0.05, 0.015)
end

---@param dirX number 椅面朝向桌心的单位向量 X
---@param dirZ number 椅面朝向桌心的单位向量 Z
local function AddRoundChair(builder, x, z, dirX, dirZ)
    local seatY = FLOOR_Y + 0.46
    AddChamferBox(builder, "bkWoodLight", x, seatY, z, 0.46, 0.055, 0.44, 0.015)
    for _, lx in ipairs({ -0.19, 0.19 }) do
        for _, lz in ipairs({ -0.18, 0.18 }) do
            AddChamferBox(builder, "bkWoodFurn", x + lx, FLOOR_Y + 0.21, z + lz,
                0.05, 0.34, 0.05, 0.008)
        end
    end
    AddChamferBox(builder, "bkWoodFurn", x, FLOOR_Y + 0.16, z - 0.18,
        0.40, 0.03, 0.03, 0.006)
    AddChamferBox(builder, "bkWoodFurn", x, FLOOR_Y + 0.16, z + 0.18,
        0.40, 0.03, 0.03, 0.006)
    -- 椅背位于朝向的反侧，横档沿椅面宽度方向展开。
    local bx = -dirX
    local bz = -dirZ
    local cx = x + bx * 0.20
    local cz = z + bz * 0.20
    if bz == 0 then
        AddChamferBox(builder, "bkWoodFurn", cx, FLOOR_Y + 0.62, cz - 0.19,
            0.045, 0.42, 0.045, 0.008)
        AddChamferBox(builder, "bkWoodFurn", cx, FLOOR_Y + 0.62, cz + 0.19,
            0.045, 0.42, 0.045, 0.008)
        AddChamferBox(builder, "bkWoodLight", cx, FLOOR_Y + 0.84, cz,
            0.05, 0.09, 0.48, 0.015)
    else
        AddChamferBox(builder, "bkWoodFurn", cx - 0.19, FLOOR_Y + 0.62, cz,
            0.045, 0.42, 0.045, 0.008)
        AddChamferBox(builder, "bkWoodFurn", cx + 0.19, FLOOR_Y + 0.62, cz,
            0.045, 0.42, 0.045, 0.008)
        AddChamferBox(builder, "bkWoodLight", cx, FLOOR_Y + 0.84, cz,
            0.48, 0.09, 0.05, 0.015)
    end
end

-- 小盆绿植（原型图桌面与后部工作台都用它）。
local function AddPottedPlant(builder, x, y, z)
    AddWoodCylinder(builder, "barBase", 0.09, 0.11, 0.16, 12, x, y + 0.08, z)
    AddGeometry(builder, "leafGreen", SphereGeometry(1.0, 10, 8)
        :Scale(0.11, 0.09, 0.11):Translate(x, y + 0.21, z))
    AddGeometry(builder, "leafGreen", SphereGeometry(1.0, 10, 8)
        :Scale(0.08, 0.10, 0.08):Translate(x + 0.05, y + 0.27, z - 0.02))
    AddGeometry(builder, "leafGreen", SphereGeometry(1.0, 10, 8)
        :Scale(0.07, 0.07, 0.07):Translate(x - 0.06, y + 0.25, z + 0.03))
end

local function AddRoundTableSetting(builder, x, z)
    -- 桌面 + 圆沿 + 外撇裙板 + 独柱 + 十字脚，全部走木纹贴图。
    AddWoodCylinder(builder, "bkWoodFurn", 0.72, 0.72, 0.07, 32,
        x, FLOOR_Y + 0.745, z)
    AddFlatTorus(builder, "wood", 0.70, 0.02, x, FLOOR_Y + 0.78, z)
    AddWoodCylinder(builder, "bkWoodFurn", 0.60, 0.50, 0.12, 24,
        x, FLOOR_Y + 0.68, z)
    AddWoodCylinder(builder, "bkWoodFurn", 0.13, 0.20, 0.60, 16,
        x, FLOOR_Y + 0.36, z)
    AddChamferBox(builder, "bkWoodFurn", x, FLOOR_Y + 0.035, z - 0.18,
        0.44, 0.05, 0.07, 0.008)
    AddChamferBox(builder, "bkWoodFurn", x, FLOOR_Y + 0.035, z + 0.18,
        0.44, 0.05, 0.07, 0.008)
    AddChamferBox(builder, "bkWoodFurn", x - 0.18, FLOOR_Y + 0.035, z,
        0.07, 0.05, 0.44, 0.008)
    AddChamferBox(builder, "bkWoodFurn", x + 0.18, FLOOR_Y + 0.035, z,
        0.07, 0.05, 0.44, 0.008)
    local d = 1.12
    AddRoundChair(builder, x - d, z, 1.0, 0.0)
    AddRoundChair(builder, x + d, z, -1.0, 0.0)
    AddRoundChair(builder, x, z - d, 0.0, 1.0)
    AddRoundChair(builder, x, z + d, 0.0, -1.0)
    -- 桌面中心绿植 + 紧贴绿植聚拢的装饰酒瓶/酒杯（收在 r<=0.19m 核心圈，外圈完整留白给上菜餐盘，零穿模）
    AddPottedPlant(builder, x, FLOOR_Y + 0.785, z)
    AddBeerBottle(builder, x + 0.16, FLOOR_Y + 0.78, z + 0.08)
    AddBeerBottle(builder, x - 0.15, FLOOR_Y + 0.78, z + 0.11)
    AddBeerGlass(builder, x + 0.04, FLOOR_Y + 0.78, z - 0.17)
end

-- 酒吧式前台（按原型图）：外侧台面干净无烤炉；内侧矮台阶放空烧烤架；后部工作台带水池、杯架、绿植。
local function AddBBQCounter(builder)
    local z = BAR_Z
    -- 前吧台：柜身 + 整条木台面 + 黄铜脚踏杆，台面上不放任何东西。
    -- 柜身收浅,给内侧加深的烤炉矮台阶让位(台阶前缘不穿柜身)。
    AddBox(builder, "barBase", 0.0, FLOOR_Y + 0.07, z, 8.60, 0.14, 0.44)
    AddChamferBox(builder, "bkWoodFurn", 0.0, FLOOR_Y + 0.47, z,
        8.88, 0.78, 0.52, 0.02)
    AddChamferBox(builder, "bkWoodFurn", 0.0, FLOOR_Y + 0.955, z,
        8.88, 0.10, 0.94, 0.015)
    AddGeometry(builder, "frame", CylinderGeometry(0.03, 0.03, 8.8, 12)
        :ApplyQuaternion(Quaternion(90.0, Vector3.FORWARD))
        :Translate(0.0, FLOOR_Y + 0.22, z + 0.42))
    -- 内侧矮台阶:比台面低一层,台面加深给烤炉与备料留足空间,
    -- 玩家站台阶与后工作台之间操作(走道 1.5 m)。
    AddChamferBox(builder, "bkWoodFurn", 0.0, FLOOR_Y + 0.31, TIER_Z,
        8.88, 0.62, 0.70, 0.015)

    -- 商用水排炭烤炉(按现实烧烤店尺寸):炉长 3.0 m,炭槽内宽 0.30 m、槽深约
    -- 0.10 m,炉沿高 ≈0.76 m(站立操作高度),底部进风口,上方不锈钢排烟罩。
    local gx = GRILL_X
    local gz = TIER_Z
    local base = FLOOR_Y + 0.62            -- 台阶顶面
    local rimY = base + 0.14               -- 炉沿顶 ≈0.76 m

    -- 炉体:底箱 + 前后搁串沿板 + 两端头板 + 炭槽底板
    AddChamferBox(builder, "bkSteel", gx, base + 0.03, gz,
        2.96, 0.06, 0.44, 0.006)
    AddChamferBox(builder, "bkSteel", gx, base + 0.07, gz - 0.19,
        3.00, 0.14, 0.10, 0.006)
    AddChamferBox(builder, "bkSteel", gx, base + 0.07, gz + 0.19,
        3.00, 0.14, 0.10, 0.006)
    AddChamferBox(builder, "bkSteel", gx - 1.47, base + 0.07, gz,
        0.06, 0.14, 0.48, 0.006)
    AddChamferBox(builder, "bkSteel", gx + 1.47, base + 0.07, gz,
        0.06, 0.14, 0.48, 0.006)
    AddBox(builder, "grillBody", gx, base + 0.055, gz, 2.94, 0.03, 0.28)
    -- 3D 燃烧木炭床（双层真实 3D 木炭模型 + 炽热余烬底床 + 点炭桶木炭）由 Game/CharcoalBed.lua 创建。

    -- 烤网:细钢条横跨炭槽架在沿上,间距 3.5 cm(现实烤网密度),两根纵条固定。
    for i = -40, 40 do
        AddBox(builder, "frame", gx + i * 0.035, rimY + 0.04, gz,
            0.008, 0.012, 0.36, nil, false)
    end
    AddBox(builder, "frame", gx, rimY + 0.04, gz - 0.15, 2.80, 0.012, 0.016, nil, false)
    AddBox(builder, "frame", gx, rimY + 0.04, gz + 0.15, 2.80, 0.012, 0.016, nil, false)

    -- 炉底进风口:前后沿板下部一排风孔;两端横置手柄(两侧各留 15 cm)
    for i = -5, 5 do
        for _, side in ipairs({ -1.0, 1.0 }) do
            AddGeometry(builder, "frame",
                CylinderGeometry(0.017, 0.017, 0.014, 10)
                    :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
                    :Translate(gx + i * 0.25, base + 0.02, gz + side * 0.244))
        end
    end
    for _, side in ipairs({ -1.0, 1.0 }) do
        AddGeometry(builder, "frame", CylinderGeometry(0.014, 0.014, 0.16, 8)
            :ApplyQuaternion(Quaternion(90.0, Vector3.FORWARD))
            :Translate(gx + side * 1.57, rimY - 0.02, gz))
        AddChamferBox(builder, "frame", gx + side * 1.52, rimY - 0.02, gz,
            0.06, 0.02, 0.03, 0.005)
    end

    -- 点炭桶(竖直圆筒)+ 桶口箍,摆在后方工作台空位,避免挡住装盘台和取餐区;
    -- 火钳留在炉沿左侧。
    local bucketX, bucketZ = 2.05, BACKCOUNTER_Z
    local bucketBaseY = FLOOR_Y + 0.95
    AddWoodCylinder(builder, "bkSteel", 0.145, 0.15, 0.34, 16,
        bucketX, bucketBaseY + 0.17, bucketZ)
    AddFlatTorus(builder, "frame", 0.145, 0.012, bucketX, bucketBaseY + 0.34, bucketZ)
    AddChamferBox(builder, "frame", gx - 0.85, rimY + 0.015, gz - 0.23,
        0.40, 0.014, 0.02, 0.004)
    AddChamferBox(builder, "frame", gx - 0.85, rimY + 0.015, gz - 0.26,
        0.40, 0.014, 0.02, 0.004)

    -- 不锈钢排烟罩:罩底高 ≈2.45 m 贴顶悬挂,远高于玩家视线;钢纹贴图,
    -- 裙边外扩错层避免与罩体底面共面 z-fighting(之前的闪烁根源)。
    local hoodY = rimY + 1.69
    AddChamferBox(builder, "bkSteel", gx, hoodY + 0.24, gz,
        3.50, 0.48, 0.80, 0.01)
    AddChamferBox(builder, "bkSteel", gx, hoodY - 0.01, gz,
        3.58, 0.06, 0.88, 0.008)
    AddBox(builder, "bkSteel", gx, hoodY + 0.10, gz, 3.30, 0.02, 0.58)
    AddBox(builder, "bkSteel", gx, hoodY + 0.20, gz, 3.30, 0.02, 0.58)
    AddChamferBox(builder, "bkSteel", gx, hoodY + 0.58, gz,
        1.10, 0.16, 0.42, 0.01)
    -- 排烟管一直伸到天花板顶板,顶端法兰盘收口固定。
    AddWoodCylinder(builder, "bkSteel", 0.19, 0.20, 3.0, 14, gx, 4.50, gz)
    AddWoodCylinder(builder, "bkSteel", 0.26, 0.24, 0.06, 14, gx, 5.97, gz)
    -- 后部工作台：水池（左）、倒扣杯架（右）、小绿植。
    local bz = BACKCOUNTER_Z
    AddChamferBox(builder, "bkWoodFurn", 0.0, FLOOR_Y + 0.45, bz,
        8.88, 0.90, 0.28, 0.012)
    -- 水池：台面开缺口露出下凹盆体，四边凸沿 + 盆心下水口。
    AddChamferBox(builder, "bkWoodFurn", -4.18, FLOOR_Y + 0.915, bz,
        0.52, 0.07, 0.36, 0.008)
    AddChamferBox(builder, "bkWoodFurn", 0.58, FLOOR_Y + 0.915, bz,
        7.72, 0.07, 0.36, 0.008)
    AddBox(builder, "barBase", -3.60, FLOOR_Y + 0.86, bz, 0.60, 0.12, 0.40)
    AddChamferBox(builder, "counterTop", -3.60, FLOOR_Y + 0.955, bz - 0.205,
        0.68, 0.05, 0.05, 0.008)
    AddChamferBox(builder, "counterTop", -3.60, FLOOR_Y + 0.955, bz + 0.205,
        0.68, 0.05, 0.05, 0.008)
    AddChamferBox(builder, "counterTop", -3.94, FLOOR_Y + 0.955, bz,
        0.05, 0.05, 0.46, 0.008)
    AddChamferBox(builder, "counterTop", -3.26, FLOOR_Y + 0.955, bz,
        0.05, 0.05, 0.46, 0.008)
    AddGeometry(builder, "frame", CylinderGeometry(0.028, 0.028, 0.012, 12)
        :Translate(-3.60, FLOOR_Y + 0.925, bz))
    -- 高抛水龙头：底座法兰 + 立管 + 45° 弯头 + 横管 + 下垂出水嘴 + 侧把手。
    AddGeometry(builder, "counterTop", CylinderGeometry(0.042, 0.048, 0.025, 12)
        :Translate(-3.60, FLOOR_Y + 0.9625, bz - 0.14))
    AddGeometry(builder, "counterTop", CylinderGeometry(0.022, 0.022, 0.25, 10)
        :Translate(-3.60, FLOOR_Y + 1.09, bz - 0.14))
    AddGeometry(builder, "counterTop", CylinderGeometry(0.021, 0.021, 0.12, 10)
        :ApplyQuaternion(Quaternion(45.0, Vector3.RIGHT))
        :Translate(-3.60, FLOOR_Y + 1.25, bz - 0.10))
    AddGeometry(builder, "counterTop", CylinderGeometry(0.02, 0.02, 0.15, 10)
        :ApplyQuaternion(Quaternion(90.0, Vector3.RIGHT))
        :Translate(-3.60, FLOOR_Y + 1.29, bz - 0.025))
    AddGeometry(builder, "counterTop", CylinderGeometry(0.024, 0.024, 0.07, 10)
        :Translate(-3.60, FLOOR_Y + 1.255, bz + 0.05))
    AddBox(builder, "counterTop", -3.555, FLOOR_Y + 1.03, bz - 0.14,
        0.09, 0.02, 0.03)
    AddChamferBox(builder, "counterTop", 3.50, FLOOR_Y + 0.935, bz,
        0.55, 0.04, 0.34, 0.008)
    for i = 0, 2 do
        for j = 0, 1 do
            AddWoodCylinder(builder, "glass", 0.042, 0.048, 0.10, 10,
                3.32 + i * 0.16, FLOOR_Y + 1.005, bz - 0.08 + j * 0.16)
        end
    end
    AddPottedPlant(builder, 4.15, FLOOR_Y + 0.95, bz)
end

-- 酒瓶造型定义:LatheGeometry 剖面点(x=半径, y=高度,自瓶底到瓶口)绕 Y 轴旋转成型,
-- 一次旋出瓶底、直身、溜肩、细颈、口缘,按 750ml 真实尺寸建模(总高 0.24–0.32 m)。
---@class BottleDef
---@field points Vector2[]
---@field bodyR number    -- 最大瓶身半径(排瓶间距用)
---@field mat string       -- 瓶身材质(深色玻璃)
---@field cap string       -- 颈顶锡箔帽/瓶盖材质
---@field capR number      -- 锡帽半径
---@field capTop number    -- 锡帽顶面高度
---@field label string     -- 酒标贴花名
---@field labelRadius number -- 酒标包瓶半径(瓶身半径 + 3 mm)
---@field labelHeight number
---@field labelY number    -- 酒标中心高度
---@type table<string, BottleDef>
local BOTTLE_KINDS = {
    -- 红酒波尔多黑瓶:近黑墨绿玻璃,直身突溜肩,暗酒红锡帽
    red = {
        points = {
            Vector2(0, 0), Vector2(0.030, 0), Vector2(0.037, 0.005),
            Vector2(0.038, 0.014), Vector2(0.038, 0.19),
            Vector2(0.037, 0.208), Vector2(0.033, 0.228), Vector2(0.026, 0.246),
            Vector2(0.018, 0.26), Vector2(0.014, 0.272), Vector2(0.0135, 0.282),
            Vector2(0.0135, 0.296),
            Vector2(0.017, 0.301), Vector2(0.017, 0.317), Vector2(0.015, 0.323),
            Vector2(0, 0.323),
        },
        bodyR = 0.038,
        mat = "bottleDark", cap = "foilWine", capR = 0.0185, capTop = 0.323,
        label = "labelRed", labelRadius = 0.041, labelHeight = 0.10, labelY = 0.10,
    },
    -- 勃艮第绿瓶:缓溜肩,深色锡帽
    wine = {
        points = {
            Vector2(0, 0), Vector2(0.030, 0), Vector2(0.036, 0.005),
            Vector2(0.0375, 0.014), Vector2(0.0375, 0.185),
            Vector2(0.036, 0.205), Vector2(0.031, 0.226), Vector2(0.024, 0.244),
            Vector2(0.016, 0.258), Vector2(0.013, 0.27), Vector2(0.0125, 0.28),
            Vector2(0.0125, 0.296),
            Vector2(0.0155, 0.301), Vector2(0.0155, 0.317), Vector2(0.0135, 0.323),
            Vector2(0, 0.323),
        },
        bodyR = 0.0375,
        mat = "bottleGreen", cap = "frame", capR = 0.017, capTop = 0.323,
        label = "labelWine", labelRadius = 0.0405, labelHeight = 0.09, labelY = 0.10,
    },
    -- 威士忌:矮壮琥珀棕圆肩瓶,黑盖
    whiskey = {
        points = {
            Vector2(0, 0), Vector2(0.033, 0), Vector2(0.043, 0.006),
            Vector2(0.046, 0.02), Vector2(0.046, 0.155),
            Vector2(0.044, 0.18), Vector2(0.038, 0.205), Vector2(0.028, 0.225),
            Vector2(0.019, 0.238), Vector2(0.0155, 0.25), Vector2(0.0155, 0.272),
            Vector2(0.0185, 0.277), Vector2(0.0185, 0.294), Vector2(0, 0.30),
        },
        bodyR = 0.046,
        mat = "bottleBrown", cap = "grillBody", capR = 0.02, capTop = 0.30,
        label = "labelWhiskey", labelRadius = 0.049, labelHeight = 0.10, labelY = 0.10,
    },
    -- 金酒:矮圆瓶,淡青磨砂玻璃(Bombay 式矮圆瓶)
    gin = {
        points = {
            Vector2(0, 0), Vector2(0.034, 0), Vector2(0.046, 0.012),
            Vector2(0.048, 0.045), Vector2(0.047, 0.09), Vector2(0.042, 0.115),
            Vector2(0.03, 0.135), Vector2(0.017, 0.148), Vector2(0.013, 0.158),
            Vector2(0.013, 0.19),
            Vector2(0.016, 0.195), Vector2(0.016, 0.216), Vector2(0, 0.22),
        },
        bodyR = 0.048,
        mat = "bottlePale", cap = "frame", capR = 0.0175, capTop = 0.22,
        label = "labelGin", labelRadius = 0.051, labelHeight = 0.07, labelY = 0.065,
    },
    -- 干邑/白兰地:宽肚圆肩瓶,琥珀色,金锡帽
    brandy = {
        points = {
            Vector2(0, 0), Vector2(0.032, 0), Vector2(0.046, 0.008),
            Vector2(0.052, 0.03), Vector2(0.052, 0.075), Vector2(0.048, 0.105),
            Vector2(0.038, 0.13), Vector2(0.024, 0.15), Vector2(0.016, 0.163),
            Vector2(0.014, 0.175), Vector2(0.014, 0.21),
            Vector2(0.017, 0.215), Vector2(0.017, 0.238), Vector2(0, 0.243),
        },
        bodyR = 0.052,
        mat = "bottleAmber", cap = "foilGold", capR = 0.019, capTop = 0.243,
        label = "labelBrandy", labelRadius = 0.055, labelHeight = 0.08, labelY = 0.075,
    },
    -- 伏特加:高瘦直肩瓶,深蓝玻璃,银盖
    vodka = {
        points = {
            Vector2(0, 0), Vector2(0.026, 0), Vector2(0.034, 0.004),
            Vector2(0.036, 0.014), Vector2(0.036, 0.21),
            Vector2(0.033, 0.225), Vector2(0.026, 0.24), Vector2(0.017, 0.252),
            Vector2(0.013, 0.262), Vector2(0.0125, 0.282),
            Vector2(0.0155, 0.287), Vector2(0.0155, 0.298), Vector2(0.012, 0.30),
            Vector2(0, 0.30),
        },
        bodyR = 0.036,
        mat = "bottleNavy", cap = "foilSilver", capR = 0.017, capTop = 0.30,
        label = "labelVodka", labelRadius = 0.039, labelHeight = 0.09, labelY = 0.11,
    },
    -- 白酒:透明玻璃瓶微鼓肚,金盖,红标
    baijiu = {
        points = {
            Vector2(0, 0), Vector2(0.028, 0), Vector2(0.037, 0.006),
            Vector2(0.039, 0.025), Vector2(0.038, 0.06), Vector2(0.036, 0.10),
            Vector2(0.032, 0.14), Vector2(0.024, 0.17), Vector2(0.015, 0.195),
            Vector2(0.013, 0.21), Vector2(0.013, 0.235),
            Vector2(0.016, 0.24), Vector2(0.016, 0.255), Vector2(0, 0.26),
        },
        bodyR = 0.039,
        mat = "bottleClear", cap = "foilGold", capR = 0.018, capTop = 0.26,
        label = "labelBaijiu", labelRadius = 0.042, labelHeight = 0.08, labelY = 0.085,
    },
}

-- 酒瓶:剖面旋转成型 + 锡帽 + 环绕酒标贴花。
---@param def BottleDef BOTTLE_KINDS 中的一款
---@param yawDeg? number 酒标正面朝向（绕 Y 轴角度，默认 180 = 朝 +Z 店内/顾客侧；0 = 朝 -Z 吧内玩家侧）
local function AddLiquorBottle(builder, x, baseY, z, def, yawDeg)
    AddGeometry(builder, def.mat,
        LatheGeometry(def.points, 24):Translate(x, baseY, z))
    AddWoodCylinder(builder, def.cap, def.capR, def.capR, 0.034, 12,
        x, baseY + def.capTop - 0.017, z)
    -- 瓶身环绕酒标:Wrap 半径比瓶身大 3 mm 防深度冲突,正面转向指定方向。满排时隔一瓶贴。
    if atlas_ ~= nil then
        local decalAtlas = atlas_ --[[@as any]]
        AddGeometry(builder, "decal",
            decalAtlas:MapUV(decalAtlas:Wrap(def.label, def.labelRadius, def.labelHeight)
                :ApplyQuaternion(Quaternion(yawDeg or 180.0, Vector3.UP))
                :Translate(x, baseY + def.labelY, z), def.label),
            nil, false)
    end
end

-- 墙上酒柜：三层壁挂层板 + 暖光条。底层与中层按"品牌格"摆酒——每格一款酒连排
-- 挤满到隔板为止,瓶距、前后错落与格宽都带随机,像真实酒馆的格子酒架;
-- 顶层倒扣杯,间距与深浅随机。
local function AddBackBar(builder)
    local z = SHELF_Z
    local rows = { FLOOR_Y + 1.45, FLOOR_Y + 2.10, FLOOR_Y + 2.75 }
    for _, ry in ipairs(rows) do
        AddChamferBox(builder, "bkWoodFurn", 0.0, ry, z + 0.10, 9.90, 0.07, 0.34, 0.008)
        AddBox(builder, "warmGlow", 0.0, ry - 0.075, z + 0.25, 9.40, 0.03, 0.03, nil, false)
    end

    -- 确定性小随机:固定种子的 Lehmer 生成器,构建可复现,也不干扰全局 math.random
    local rng = 20260119
    local function Rand()
        rng = rng * 48271 % 2147483647
        return rng / 2147483647
    end

    -- 底层、中层:每格一款酒(与左邻格不同),连排 6~8 瓶自然挤满
    local kinds = { BOTTLE_KINDS.red, BOTTLE_KINDS.wine, BOTTLE_KINDS.whiskey,
        BOTTLE_KINDS.gin, BOTTLE_KINDS.brandy, BOTTLE_KINDS.vodka, BOTTLE_KINDS.baijiu }
    for row = 1, 2 do
        local baseY = rows[row] + 0.035
        local x = -4.78
        ---@type BottleDef
        local lastKind
        while x < 4.50 do
            local divider = x + 0.86 + Rand() * 0.16
            -- 竖隔板:薄条贴墙,只分隔本层
            AddBox(builder, "woodLight", divider, rows[row] + 0.325, z + 0.015,
                0.04, 0.58, 0.025)
            ---@type BottleDef
            local k = kinds[math.floor(Rand() * #kinds) + 1]
            while k == lastKind do
                k = kinds[math.floor(Rand() * #kinds) + 1] --[[@as BottleDef]]
            end
            lastKind = k
            -- 格内连排:按格宽算瓶数,剩余空隙均分进瓶距,挤满到隔板为止
            local bx0 = x + 0.045 + k.bodyR
            local span = divider - 0.03 - k.bodyR - bx0
            local step = k.bodyR * 2 + 0.02 + Rand() * 0.03
            local n = math.floor(span / step) + 1
            if n >= 2 then
                local actual = span / (n - 1)
                for i = 0, n - 1 do
                    AddLiquorBottle(builder, bx0 + actual * i, baseY,
                        z + 0.09 + Rand() * 0.10, k)
                end
            end
            x = divider + 0.02
        end
    end

    -- 顶层倒扣杯:间距、杯径、深浅随机,少数后排错落
    local cx = -4.55
    while cx < 4.50 do
        AddWoodCylinder(builder, "glass", 0.043 + Rand() * 0.006, 0.048 + Rand() * 0.006,
            0.11, 10, cx, FLOOR_Y + 2.84, z + 0.10 + (Rand() < 0.3 and 0.10 or 0))
        cx = cx + 0.13 + Rand() * 0.06
    end
end

local function CreateInterior()
    local interior = PropBuilder.new()
    local floor1Floor = PropBuilder.new()
    local floor1Walls = PropBuilder.new()
    local floor1Glow = PropBuilder.new()

    -- 1F 地板、内衬护墙板、天花灯带拆为独立合批，供装修系统秒级实时切换硬装主题
    AddBox(floor1Floor, "bkWoodFloor", 0.0, FLOOR_Y - 0.055, ROOM_CENTER_Z,
        11.85, 0.11, ROOM_DEPTH + 0.20)
    AddBox(interior, "interior", 0.0, ROOM_CEILING - 0.10, ROOM_CENTER_Z,
        11.85, 0.20, ROOM_DEPTH)
    AddBox(floor1Walls, "bkPanelRear", 0.0, (FLOOR_Y + ROOM_CEILING) * 0.5, REAR_Z + 0.10,
        11.85, ROOM_CEILING - FLOOR_Y, 0.20)
    -- 西墙内衬板在楼梯门洞（z∈[STAIR_DOOR_Z0, STAIR_DOOR_Z1]）处精准留洞
    local sDoorZ0 = BuildingManager.STAIR_DOOR_Z0
    local sDoorZ1 = BuildingManager.STAIR_DOOR_Z1
    local sDoorTop = FLOOR_Y + BuildingManager.STAIR_DOOR_H
    AddBox(floor1Walls, "bkPanelSide", -5.85, (FLOOR_Y + ROOM_CEILING) * 0.5,
        (REAR_Z + sDoorZ0) * 0.5, 0.20, ROOM_CEILING - FLOOR_Y, sDoorZ0 - REAR_Z)
    AddBox(floor1Walls, "bkPanelSide", -5.85, (FLOOR_Y + ROOM_CEILING) * 0.5,
        (sDoorZ1 + ROOM_FRONT_Z) * 0.5, 0.20, ROOM_CEILING - FLOOR_Y, ROOM_FRONT_Z - sDoorZ1)
    AddBox(floor1Walls, "bkPanelSide", -5.85, (sDoorTop + ROOM_CEILING) * 0.5,
        (sDoorZ0 + sDoorZ1) * 0.5, 0.20, ROOM_CEILING - sDoorTop, sDoorZ1 - sDoorZ0)
    -- 左墙内衬板在厨房门洞处留洞（门后段、门前段、门楣上段）
    local kDoorZ0 = BarKitchen.DOOR_Z0
    local kDoorZ1 = BarKitchen.DOOR_Z1
    local kDoorTop = BarKitchen.DOOR_TOP
    AddBox(floor1Walls, "bkPanelSide", 5.85, (FLOOR_Y + ROOM_CEILING) * 0.5,
        (REAR_Z + kDoorZ0) * 0.5, 0.20, ROOM_CEILING - FLOOR_Y, kDoorZ0 - REAR_Z)
    AddBox(floor1Walls, "bkPanelSide", 5.85, (FLOOR_Y + ROOM_CEILING) * 0.5,
        (kDoorZ1 + ROOM_FRONT_Z) * 0.5, 0.20, ROOM_CEILING - FLOOR_Y, ROOM_FRONT_Z - kDoorZ1)
    AddBox(floor1Walls, "bkPanelSide", 5.85, (kDoorTop + ROOM_CEILING) * 0.5,
        (kDoorZ0 + kDoorZ1) * 0.5, 0.20, ROOM_CEILING - kDoorTop, kDoorZ1 - kDoorZ0)
    AddChamferBox(interior, "bkWoodFurn", 0.0, ROOM_CEILING - 0.28, REAR_Z + 0.28,
        11.80, 0.12, 0.17, 0.01)

    AddBackBar(interior)
    -- 侧墙海报画框:竖版美食特写海报(炭火烤串 / 蜜汁烤串拼盘)；西墙原 -5.10 移至 +1.70 避开楼梯拱门。
    materials_["posterFood1"] = TexturedMaterial("image/bbq_poster_food1.jpg", 0.65)
    materials_["posterFood2"] = TexturedMaterial("image/bbq_poster_food2.jpg", 0.65)
    -- 炭槽贴图:燃烧木炭横条原样显示(无自发光、无调色,靠场景光照)。
    local emberBedMat = TexturedMaterial("image/tex_grill_bed.jpg", 0.70)
    materials_["emberBed"] = emberBedMat
    AddWallPoster(interior, 1, FLOOR_Y + 1.78, -1.90, "posterFood1")
    AddWallPoster(interior, 1, FLOOR_Y + 1.78, -5.10, "posterFood2")
    AddWallPoster(interior, -1, FLOOR_Y + 1.78, -1.90, "posterFood2")
    AddWallPoster(interior, -1, FLOOR_Y + 1.78, 1.70, "posterFood1")
    -- 后部工作台台面一排冰镇啤酒。
    for i = 0, 3 do
        AddBeerBottle(interior, 0.45 + i * 0.30, FLOOR_Y + 0.95, BACKCOUNTER_Z)
    end
    AddBBQCounter(interior)
    -- 前台自取烧烤：撤掉左端 1 张（点单位）与右端 2 张（A/B/C 取餐位）吧凳，保留 5 张。
    for _, x in ipairs({ -2.50, -1.50, -0.50, 0.50, 1.50 }) do
        AddBarStool(interior, x, STOOL_Z)
    end
    for _, x in ipairs({ -3.00, 0.0, 3.00 }) do
        AddPendantLamp(interior, x, 3.10, BAR_Z + 0.10)
    end

    -- 圆桌靠窗摆两排，店面中央整片留空给玩家走动站位，双开门通道畅通。
    -- 圆桌两排:内移到 ±3.55,给吧台两端与侧墙之间留出约 0.9 m 真实绕行通道
    -- (桌椅原本贴墙只留 0.3 m,玩家过不去),桌仍靠侧窗一侧。
    for _, z in ipairs({ GUEST_ROW_A_Z, GUEST_ROW_B_Z }) do
        for _, x in ipairs({ -3.55, 3.55 }) do
            AddRoundTableSetting(interior, x, z)
            AddPendantLamp(interior, x, 3.30, z)
        end
    end

    -- 天花暖光灯带:两条纵贯自发光灯槽,视觉上把整间店包进暖光,不增加实际光源。
    for _, lx in ipairs({ -2.60, 2.60 }) do
        AddBox(floor1Glow, "warmGlow", lx, ROOM_CEILING - 0.26, ROOM_CENTER_Z,
            0.07, 0.05, ROOM_DEPTH - 1.6, nil, false)
    end

    floor1FloorNode_ = AttachBuilder("WarmInteriorFloor1F", floor1Floor)
    floor1WallNode_ = AttachBuilder("WarmInteriorWalls1F", floor1Walls)
    floor1GlowNode_ = AttachBuilder("WarmInteriorGlow1F", floor1Glow)
    AttachBuilder("WarmInterior", interior)
end

local function CreateLightingAndSky()
    local zoneNode = scene_:CreateChild("NightEnvironment")
    local zone = zoneNode:CreateComponent("Zone") --[[@as Zone]]
    zone_ = zone
    zone.boundingBox = BoundingBox(-1000.0, 1000.0)
    zone.ambientSource = AMBIENT_COLOR
    -- 真正深邃沉静的黑夜环境光（午夜暗靛蓝，告别灰蒙蒙的伪黑夜；由路灯、跨街灯线、外立面洗墙光与室内暖灯真实照亮世界！）
    zone.ambientColor = Color(0.105, 0.132, 0.225, 1.0)
    zone.ambientIntensity = 1.0
    zone.fogColor = Color(0.015, 0.022, 0.054, 1.0)
    zone.depthFogStart = 36.0
    zone.depthFogEnd = 96.0
    zone.bloomMode = BLOOM_MODE_UE
    zone.bloomUEIntensity = 0.68
    zone.bloomUEThreshold = 1.06
    zone.bloomUESizeScale = 3.5
    -- 锁死曝光：目标 EV 固定为 0，视角在亮室内与暗夜街之间切换时亮度不"呼吸"。
    zone.autoExposureEnabled = true
    zone.autoExposurePlusEnabled = true
    zone.autoExposureMinBrightness = 0.0
    zone.autoExposureMaxBrightness = 0.0
    zone.autoExposureBias = 0.0
    zone.autoExposureForceTarget = true
    -- 漫画风顾客的 Zone 级 Toon 配置（确保前向与延迟渲染管线下暗部色调与暖边缘光一致）
    local toon = zone:GetToonShadingParams()
    toon.shadowHSV = Vector3(-0.02, 0.24, 0.72)
    toon.skinShadowTint = Color(0.95, 0.68, 0.60, 1.0)
    toon.rimTint = Color(1.0, 0.82, 0.56, 1.0)
    toon.rimIntensity = 3.2
    zone:SetToonShadingParams(toon)

    -- 夜空：深邃繁星午夜天空（深墨靛蓝天顶 + 低暗夜地平线，衬出满天星光、皎月、雪花与温暖灯火）
    local skyNode = scene_:CreateChild("RainyNightSky")
    skyNode:SetScale(500)
    local skybox = skyNode:CreateComponent("Skybox")
    skybox.model = cache:GetResource("Model", "Models/Box.mdl")
    local skyMaterial = Material:new()
    if skyMaterial:SetSurfaceShader("Shaders/BLGL/NightSky.shader") then
        skyMaterial:SetShaderParameter("zenith_color", Variant(Vector3(0.004, 0.008, 0.026)))
        skyMaterial:SetShaderParameter("horizon_color", Variant(Vector3(0.018, 0.028, 0.068)))
        skyMaterial:SetShaderParameter("moon_direction", Variant(Vector3(-0.42, 0.68, 0.60)))
        skyMaterial:SetShaderParameter("star_strength", Variant(1.15))
        skyMaterial:SetShaderParameter("cloud_cover", Variant(0.32))
        skybox:SetMaterial(skyMaterial)
        skyMaterial_ = skyMaterial
    else
        print("[HouseScene] NightSky.shader 加载失败，使用程序化渐变天空")
        local sky = skyNode:CreateComponent("ProceduralSky")
        sky.skyTopColor = Color(0.008, 0.014, 0.045, 1.0)
        sky.skyHorizonColor = Color(0.032, 0.045, 0.095, 1.0)
        sky.skyCurve = 0.42
    end
    local capture = zoneNode:CreateComponent("SkyLightCapture")
    capture.timeSliced = true
    capture.resolution = 128

    local moonNode = scene_:CreateChild("CoolNightFill")
    moonNode.direction = Vector3(-0.35, -1.0, 0.24)
    local moonLight = moonNode:CreateComponent("Light") --[[@as Light]]
    moonLight_ = moonLight
    moonLight.lightType = LIGHT_DIRECTIONAL
    moonLight.color = Color(0.45, 0.62, 1.00, 1.0)
    moonLight.brightness = 0.24
    moonLight.castShadows = true

    local streetFillNode = scene_:CreateChild("BlueStreetFill")
    streetFillNode.position = Vector3(-7.0, 5.5, 1.8)
    local streetFill = streetFillNode:CreateComponent("Light")
    streetFill.lightType = LIGHT_POINT
    streetFill.color = Color(0.24, 0.40, 0.95, 1.0)
    streetFill.brightness = 0.85
    streetFill.range = 14.0
    streetFill.castShadows = false

    ---@param name string
    ---@param pos Vector3
    ---@param color Color
    ---@param brightness number
    ---@param range number
    local function AddPointLight(name, pos, color, brightness, range)
        local node = scene_:CreateChild(name)
        node.position = pos
        local light = node:CreateComponent("Light")
        light.lightType = LIGHT_POINT
        light.color = color
        light.brightness = brightness
        light.range = range
        light.castShadows = false
    end

    -- 1F 室内饱满温暖灯光（与漆黑深邃的室外夜色形成治愈强烈的“深夜灯火”对比！）
    AddPointLight("MainHallWarm", Vector3(0.0, 4.95, -2.50),
        Color(1.0, 0.74, 0.44, 1.0), 8.5, 14.5)
    AddPointLight("BackGlow", Vector3(GRILL_X, 1.85, TIER_Z),
        Color(1.0, 0.56, 0.24, 1.0), 5.6, 6.2)
    AddPointLight("BarGlow", Vector3(0.0, 2.90, BAR_Z),
        Color(1.0, 0.58, 0.26, 1.0), 7.6, 7.8)
    local tableIndex = 0
    for _, z in ipairs({ GUEST_ROW_A_Z, GUEST_ROW_B_Z }) do
        for _, x in ipairs({ -3.55, 3.55 }) do
            tableIndex = tableIndex + 1
            AddPointLight("TablePendant" .. tostring(tableIndex),
                Vector3(x, 3.05, z), Color(1.0, 0.62, 0.28, 1.0), 7.8, 7.0)
        end
    end
    -- 1F 门前雨棚檐下双主暖灯 + 门头招牌上方洗墙暖光：在深沉黑夜里温柔照亮整片门头、台阶与庭院！
    for i, x in ipairs({ -3.3, 3.3 }) do
        AddPointLight("AwningLamp" .. tostring(i),
            Vector3(x, 3.48, FACADE_Z + 1.15), Color(1.0, 0.64, 0.28, 1.0), 11.5, 9.2)
    end
    AddPointLight("FacadeSignWash", Vector3(0.0, 5.85, FACADE_Z + 2.95),
        Color(1.0, 0.76, 0.48, 1.0), 8.5, 12.0)
end

local function SetupCamera()
    cameraNode_ = scene_:CreateChild("Camera")
    -- 位置与朝向由 Player.Start 按玩家出生点摆好,这里只配相机参数。
    local camera = cameraNode_:CreateComponent("Camera")
    camera.nearClip = 0.1
    camera.farClip = 180.0
    camera.fov = 45.0
    renderer:SetViewport(0, Viewport:new(scene_, camera))
    Player.Start(cameraNode_)
end

--- 同步首页全景 / 采购弹窗 / 装修弹窗状态到玩家控制、HUD 与各玩法模块（彻底零重叠、零误触）
local function SyncOverlayMode()
    local homeActive = MainHomeUI.IsHomeActive()
    local modalOpen = MarketUI.IsOpen() or RenovationUI.IsOpen() or LedgerUI.IsOpen() or StaffUI.IsOpen()
    local blocked = homeActive or modalOpen

    MainHomeUI.SetModalOpen(modalOpen)
    Player.SetControlEnabled(not blocked)
    FrontBBQ.SetPaused(blocked)
    if blocked then
        CookingHUD.SetGroupVisible(false)
        FrontBBQHUD.SetOverlayVisible(false)
    else
        local onGround = Player.GetFeetY() < 2.2
        FrontBBQHUD.SetOverlayVisible(onGround)
    end
end

---@param eventType string
---@param eventData UpdateEventData
local function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    Player.Update(dt)
    local px, pz = Player.GetPosition()
    local py = Player.GetFeetY()
    local inStairTower = (px < BuildingManager.STAIR_X1 + 0.15 and px > BuildingManager.STAIR_X0 - 0.15
        and pz >= BuildingManager.STAIR_Z0 and pz <= BuildingManager.STAIR_Z1)
    local onGround = (py < 1.8) and (not inStairTower)

    if onGround then
        KitchenCurtain.Update(dt, px, pz)
    else
        KitchenCurtain.Update(dt, 0.0, 50.0)
    end

    -- 桌面端快捷键：R 三态切换雨夜/飘雪/晴夜；B 开关食材采购；V 开关装修叠楼；H 切换全景首页；ESC 关闭弹窗
    if input:GetKeyPress(KEY_R) then
        RainWeather.CycleMode()
        MainHomeUI.RefreshStatus()
    end
    if input:GetKeyPress(KEY_ESCAPE) then
        if StaffUI.IsOpen() then
            StaffUI.Close()
        elseif LedgerUI.IsOpen() then
            LedgerUI.Close()
        elseif RenovationUI.IsOpen() then
            RenovationUI.Close()
        elseif MarketUI.IsOpen() then
            MarketUI.Close()
        elseif not MainHomeUI.IsHomeActive() and Player.HasFocus() then
            Player.ClearFocus()
            CookingHUD.Toast("已解除视角锁定，可自由转动视角", 1.2)
        end
    elseif input:GetKeyPress(KEY_Q) and not MainHomeUI.IsHomeActive()
        and not MarketUI.IsOpen() and not RenovationUI.IsOpen() and not LedgerUI.IsOpen() and not StaffUI.IsOpen()
        and Player.HasFocus() then
        Player.ClearFocus()
        CookingHUD.Toast("已解除视角锁定，可自由转动视角", 1.2)
    elseif input:GetKeyPress(KEY_B) then
        if MarketUI.IsOpen() then
            MarketUI.Close()
        else
            if RenovationUI.IsOpen() then RenovationUI.Close() end
            if LedgerUI.IsOpen() then LedgerUI.Close() end
            if StaffUI.IsOpen() then StaffUI.Close() end
            MarketUI.Open()
        end
    elseif input:GetKeyPress(KEY_V) then
        if RenovationUI.IsOpen() then
            RenovationUI.Close()
        else
            if MarketUI.IsOpen() then MarketUI.Close() end
            if LedgerUI.IsOpen() then LedgerUI.Close() end
            if StaffUI.IsOpen() then StaffUI.Close() end
            RenovationUI.Open()
        end
    elseif input:GetKeyPress(KEY_L) then
        if LedgerUI.IsOpen() then
            LedgerUI.Close()
        else
            if MarketUI.IsOpen() then MarketUI.Close() end
            if RenovationUI.IsOpen() then RenovationUI.Close() end
            if StaffUI.IsOpen() then StaffUI.Close() end
            LedgerUI.Open()
        end
    elseif input:GetKeyPress(KEY_G) then
        if StaffUI.IsOpen() then
            StaffUI.Close()
        else
            if MarketUI.IsOpen() then MarketUI.Close() end
            if RenovationUI.IsOpen() then RenovationUI.Close() end
            if LedgerUI.IsOpen() then LedgerUI.Close() end
            StaffUI.Open()
        end
    elseif input:GetKeyPress(KEY_H) and not MarketUI.IsOpen() and not RenovationUI.IsOpen() and not LedgerUI.IsOpen() and not StaffUI.IsOpen() then
        if MainHomeUI.IsHomeActive() then
            MainHomeUI.EnterGameplay()
        else
            MainHomeUI.ShowHome()
        end
    end

    local blocked = MainHomeUI.IsHomeActive() or MarketUI.IsOpen() or RenovationUI.IsOpen() or LedgerUI.IsOpen() or StaffUI.IsOpen()
    -- 只要不是首页或弹窗遮挡，右侧纸质订单小票随时保持可显示状态，且动态避让右上倒计时/烧烤卡/手机胶囊
    CookingHUD.SetOrderTicketOverlayVisible(not blocked)
    if blocked then
        -- 首页全景或采购/装修弹窗打开时：隐藏游戏内 HUD、浮标与动作按钮，保持 3D 雨夜/烟花/木炭实时运转
        CookingHUD.SetGroupVisible(false)
        FrontBBQHUD.SetOverlayVisible(false)
        FrontBBQ.Update(dt, px, pz)
        Dishwash.Update(dt, px, pz, { bbqActive = false, bbqHudShown = false, riceBusy = false, paused = true })
        Cooking.Update(dt, px, pz, true, false)
    elseif not onGround then
        -- 玩家正在上楼梯或处于 2F~4F 包厢/观景阳台：静默避让 1F 操作台按钮与聚焦，楼下顾客继续正常用餐
        CookingHUD.SetGroupVisible(false)
        FrontBBQHUD.SetOverlayVisible(false)
        FrontBBQ.Update(dt, 0.0, 50.0)
        Dishwash.Update(dt, 0.0, 50.0, { bbqActive = false, bbqHudShown = false, riceBusy = false, paused = true })
        Cooking.Update(dt, 0.0, 50.0, true, false)
    else
        FrontBBQHUD.SetOverlayVisible(true)
        local inKitchen = px > 6.2 and px < 12.3 and pz > -10.1 and pz < -4.1
        local inBarBehind = px > -4.85 and px < 5.9 and pz < -7.78 and pz > -9.45
        local bbqActiveNow = FrontBBQ.IsShiftActive()
        local bbqCarrying = FrontBBQ.IsCarryingTray()
        -- 只要手里没端烧烤盘，且当前酒水台不是正在给前台烧烤单倒酒，无论站在吧台内侧还是外侧都可以直接端堂食酒水！
        local bbqNeedsDrinkHere = bbqActiveNow and inBarBehind and FrontBBQ.NeedsDrinkAtStation(px)
        local allowBarDrink = (not bbqCarrying) and (not bbqNeedsDrinkHere)
        local cookingCarrying = Cooking.IsCarrying()
        -- 吧台内侧仅当有「堂食顾客真正点了该酒水」或「手里已端着堂食热菜/酒水」时接管按钮，绝不误挡日常烤串！
        local wantsTableAct = (not bbqCarrying) and Cooking.WantsTableAction(px, pz, allowBarDrink, inBarBehind)
        -- 回到吧台内侧操作烧烤（取串/烤串/端盘/递餐）时，即使手里刚收了脏餐盘也绝不藏掉前台烧烤按钮与订单卡！
        -- 只有站在吧台外端着脏盘去洗碗、端着后厨热菜、或在桌边收空盘/端堂食酒时才让前台礼貌避让。
        local dirtyBlocksBBQ = Dishwash.IsCarrying() and (not inBarBehind)
        FrontBBQ.SetExternalCarry((not bbqCarrying) and (dirtyBlocksBBQ or cookingCarrying or wantsTableAct))
        FrontBBQ.Update(dt, px, pz)
        local bbqActive = FrontBBQ.IsShiftActive()
        local bbqHudShown = FrontBBQ.IsHudVisible()
        bbqCarrying = FrontBBQ.IsCarryingTray()
        if not bbqHudShown then
            CookingHUD.SetGroupVisible(true)
        end
        local riceBusy = Cooking.IsBusy() or cookingCarrying or wantsTableAct
        Dishwash.Update(dt, px, pz, {
            bbqActive = bbqActive,
            bbqHudShown = bbqHudShown or bbqCarrying,
            riceBusy = riceBusy or bbqCarrying,
            paused = false,
        })
        -- 端着烧烤餐盘送下方圆桌时暂压后厨按钮免误触；站在岛台旁有待端热菜时也不被脏盘锁死
        local suppressCooking = bbqCarrying or ((not cookingCarrying) and (not wantsTableAct)
            and ((Dishwash.WantsCookingHUD() and not (inKitchen and Cooking.HasPendingTray() and not Dishwash.IsCarrying()))
                or (bbqHudShown and not inKitchen and not Cooking.IsBusy())))
        Cooking.Update(dt, px, pz, suppressCooking, allowBarDrink)
    end

    if not blocked then
        local ticketTop, ticketRight, safeLeft, safeTop, ticketCompact = FrontBBQHUD.GetRightOrderSlot()
        CookingHUD.ApplySafeInsets(safeLeft, safeTop)
        CookingHUD.SetOrderTicketLayout(ticketTop, ticketRight, ticketCompact)
        local menuTop = math.max(58, safeTop + 50)
        local reserveRight = CookingHUD.IsOrderTicketVisible()
            and (ticketRight + CookingHUD.GetOrderTicketWidth() + 12) or 10
        -- 宽屏且居中有富余空间时保持自然全屏居中；手机横屏/窄屏时自动向左退让避开右侧纸质小票，零像素穿插！
        local screenW = UI.GetWidth() or 960
        if screenW * 0.5 + 170 <= screenW - reserveRight then
            KitchenMenu.SetLayoutBounds(menuTop, 0, 0)
        else
            KitchenMenu.SetLayoutBounds(menuTop, safeLeft, reserveRight)
        end
    end
    -- 员工系统全天候自主巡店、传餐、收脏盘洗碗、吧台调酒（传入玩家坐标，支持智能侧身礼让不挡路！）
    if not blocked then
        StaffManager.Update(dt, onGround and px or nil, onGround and pz or nil)
    end
    StaffUI.RefreshLive()
    -- 顾客进出店经过自动门时也感应开门（楼上/首页待机不误触 1F 自动门；营业态开门清脆响起「叮当」风铃！）
    local doorX, doorZ = AutoDoor.GetDoorPos()
    local allowDoor = onGround and not blocked
    local doorPx = allowDoor and px or 0.0
    local doorPz = allowDoor and pz or 50.0
    local custNearDoor = FrontBBQ.IsCustomerNearPoint(doorX, doorZ, 2.3)
        or Cooking.IsAmbientCustomerNearPoint(doorX, doorZ, 2.3)
        or StaffManager.IsAnyNearPoint(doorX, doorZ, 1.8)
    AutoDoor.Update(dt, doorPx, doorPz, custNearDoor, not MainHomeUI.IsHomeActive())
    MainHomeUI.Update(dt)
    MarketUI.Update(dt)
    CookingHUD.SetLeaveFocusVisible(not blocked and Player.IsControlEnabled() and Player.HasFocus())
    RenovationUI.Update(dt)
    RainWeather.Update(dt, px, pz, AutoDoor.GetOpen(), py)
    CharcoalBed.Update(dt)
    Fireworks.Update(dt)
    if skyMaterial_ ~= nil then
        skyTime_ = skyTime_ + dt
        skyMaterial_:SetShaderParameter("sky_time", Variant(skyTime_))
    end
end

local HouseScene = {}

function HouseScene.Start()
    -- 使用当前系统时间播种并预热随机数，避免每次重启游戏的顾客造型、座位与随机点餐顺序重复
    math.randomseed(os.time())
    math.random()
    math.random()
    math.random()

    graphics.windowTitle = "烧烤酒馆"
    renderer.hdrRendering = true

    scene_ = Scene()
    scene_:CreateComponent("Octree")
    ShopEconomy.Init()
    PlateStock.Reset()
    RenovationState.Init()
    StaffState.Init()

    CreateMaterials()
    CreateLabelAtlas()
    CreateArchitecture()
    CreateInterior()
    CharcoalBed.Build(scene_)
    BarKitchen.Build(scene_, materials_, atlas_)
    KitchenCurtain.Build(scene_)
    CreateLightingAndSky()
    extAtlas_ = ExteriorDecals.CreateExterior()
    Patio.Build(scene_, extAtlas_ --[[@as DecalAtlas]])
    -- 自动平移玻璃门：门扇独立节点，玩家靠近时滑开
    AutoDoor.Build(scene_, {
        frame = materials_["frame"],
        glass = materials_["glass"],
        woodLight = materials_["woodLight"],
    }, {
        x = 0.0, floorY = FLOOR_Y, z = FACADE_Z + 0.69,
        width = 1.07, height = DOOR_HEIGHT - 0.01,
    })
    SetupCamera()
    Player.SetFloorProvider(BuildingManager)
    Cooking.Build(scene_, materials_)
    -- 前台酒水台直接复用墙上酒架的酒瓶造型与酒标贴花（与酒柜同款）
    FrontBBQ.Build(scene_, materials_, {
        decalMaterial = materials_["decal"],
        addBottle = function(builder, x, baseY, z, kind, yawDeg)
            local def = BOTTLE_KINDS[kind]
            if def ~= nil then
                AddLiquorBottle(builder, x, baseY, z, def, yawDeg)
            end
        end,
    })
    Dishwash.Build(scene_)
    Dishwash.SetTableDirtyCountProvider(Cooking.GetDirtyTrayCount)
    FrontBBQ.SetDishwashHooks(Dishwash.AddReturnedTray, Dishwash.GetReturnedCount)
    FrontBBQ.SetPlateHooks(Dishwash.AddDirtyPlateToSink, Dishwash.GetDirtySummary, function()
        return Dishwash.StashCarriedToSinkOrReturn(false)
    end)
    FrontBBQ.SetTableDirtyHook(Cooking.AddTableDirtyTray)
    FrontBBQ.SetExtraEatingMarkersProvider(Cooking.GetEatingMarkers)
    FrontBBQ.SetStaffMarkersProvider(StaffManager.GetMarkers)
    StaffManager.Build(scene_, {
        frontBBQ = FrontBBQ,
        dishwash = Dishwash,
        getDelivery = Cooking.GetDeliveryModule,
        getPlayerCookingRecipe = function() return Cooking.GetState().recipe end,
        toastFn = CookingHUD.Toast,
    })
    Cooking.SetDeliveryHooks(FrontBBQ.GetSeatedDiners, Dishwash.CanCarryMore, Dishwash.AddCarriedPlate, function()
        return Dishwash.StashCarriedToSinkOrReturn(true)
    end)
    Cooking.SetDiscardDirtyPlateHook(Dishwash.AddDirtyPlateToSink)
    local function RingEnterBell()
        if not MainHomeUI.IsHomeActive() then
            AutoDoor.RingBell(1.0)
        end
    end
    FrontBBQ.SetCustomerEnterHook(RingEnterBell)
    Cooking.SetCustomerEnterHook(RingEnterBell)
    FrontBBQ.SetEconomy(ShopEconomy, function(tab)
        -- 缺货时若当前未打开采购弹窗，自动呼出对应分类方便老板秒补货
        if not MarketUI.IsOpen() then
            if RenovationUI.IsOpen() then
                RenovationUI.Close()
            end
            if LedgerUI.IsOpen() then
                LedgerUI.Close()
            end
            MarketUI.Open(tab)
        end
    end)
    FrontBBQ.SetNightConfigHooks(
        RenovationState.GetNightCustomerQuota,
        function()
            return RenovationState.GetBuiltFloors(), RenovationState.GetCharmScore()
        end
    )
    Fireworks.Build(scene_)
    RainWeather.Build(scene_, {
        zone = zone_,
        skyMaterial = skyMaterial_,
        moonLight = moonLight_,
        puddleMaterial = Patio.GetPuddleMaterial(),
        cameraNode = cameraNode_,
    })
--- 切换 1F 主楼外立面、门前条纹雨棚、后厨附楼砖墙、门头大招牌与庭院双伞的整栋配色主题
---@param styleKey string
local function ApplyHouseWholeStyle(styleKey)
    local isPink = (styleKey == "sakura_pink")
    local isXmas = (styleKey == "christmas_wonder")
    ---@param key string
    ---@param diff Color
    ---@param em? Color
    local function SetMat(key, diff, em)
        local m = materials_[key]
        if m == nil then
            return
        end
        m:SetShaderParameter("MatDiffColor", Variant(diff))
        m:SetShaderParameter("MatEmissiveColor", Variant(em or Color(0.0, 0.0, 0.0, 1.0)))
    end

    if isPink then
        -- 樱花粉红主墙 × 纯雪白欧式线脚（大幅克制自发光，由真实黑夜洗墙灯与灯串照出立体柔和光影！）
        SetMat("mortar",      Color(1.00, 0.62, 0.78, 1.0), Color(0.19, 0.075, 0.14, 1.0))
        SetMat("base",        Color(1.00, 1.00, 1.00, 1.0), Color(0.14, 0.18, 0.24, 1.0))
        SetMat("stepRiser",   Color(0.98, 0.62, 0.78, 1.0), Color(0.10, 0.04, 0.08, 1.0))
        SetMat("stepNose",    Color(0.96, 0.82, 0.58, 1.0), Color(0.18, 0.12, 0.06, 1.0))
        SetMat("posterFrame", Color(0.84, 0.62, 0.30, 1.0), Color(0.10, 0.06, 0.02, 1.0))
        SetMat("posterMat",   Color(1.00, 0.99, 0.98, 1.0), Color(0.24, 0.26, 0.30, 1.0))
        SetMat("brickA",      Color(1.00, 0.50, 0.70, 1.0), Color(0.16, 0.05, 0.11, 1.0))
        SetMat("brickB",      Color(1.00, 1.00, 1.00, 1.0), Color(0.28, 0.34, 0.42, 1.0))
        SetMat("brickC",      Color(1.00, 0.40, 0.64, 1.0), Color(0.13, 0.04, 0.09, 1.0))
        SetMat("frame",       Color(1.00, 1.00, 1.00, 1.0), Color(0.26, 0.32, 0.40, 1.0))
        SetMat("red",         Color(1.00, 0.32, 0.60, 1.0), Color(0.16, 0.03, 0.09, 1.0))
        SetMat("redGlow",     Color(1.00, 0.42, 0.74, 1.0), Color(2.55, 0.62, 1.48, 1.0))
        SetMat("glass",       Color(1.00, 0.97, 0.99, 0.13))
        SetMat("interior",    Color(1.00, 1.00, 1.00, 1.0), Color(0.26, 0.30, 0.36, 1.0))
        SetMat("kitchenRoof", Color(1.00, 0.50, 0.70, 1.0), Color(0.14, 0.05, 0.10, 1.0))
    elseif isXmas then
        -- 圣诞冬日童话：醇厚丝绒圣诞红 × 复古深松绿 × 纯白雪框（克制自发光，让黑夜暖灯与灯串在墙面投出电影级光影！）
        SetMat("mortar",      Color(0.72, 0.068, 0.078, 1.0), Color(0.10, 0.008, 0.010, 1.0))
        SetMat("base",        Color(1.00, 1.00, 1.00, 1.0),   Color(0.14, 0.18, 0.24, 1.0))
        SetMat("stepRiser",   Color(0.055, 0.24, 0.125, 1.0), Color(0.008, 0.035, 0.016, 1.0))
        SetMat("stepNose",    Color(0.96, 0.76, 0.28, 1.0),   Color(0.22, 0.14, 0.03, 1.0))
        SetMat("posterFrame", Color(0.88, 0.66, 0.26, 1.0),   Color(0.12, 0.075, 0.02, 1.0))
        SetMat("posterMat",   Color(1.00, 0.98, 0.94, 1.0),   Color(0.22, 0.25, 0.28, 1.0))
        SetMat("brickA",      Color(0.055, 0.24, 0.125, 1.0), Color(0.008, 0.035, 0.016, 1.0))
        SetMat("brickB",      Color(1.00, 1.00, 1.00, 1.0),   Color(0.26, 0.32, 0.40, 1.0))
        SetMat("brickC",      Color(0.56, 0.05, 0.06, 1.0),   Color(0.07, 0.005, 0.006, 1.0))
        SetMat("frame",       Color(1.00, 1.00, 1.00, 1.0),   Color(0.25, 0.31, 0.39, 1.0))
        SetMat("red",         Color(0.80, 0.068, 0.082, 1.0), Color(0.12, 0.008, 0.010, 1.0))
        SetMat("redGlow",     Color(1.00, 0.82, 0.30, 1.0),   Color(2.65, 1.88, 0.46, 1.0))
        SetMat("glass",       Color(0.95, 0.99, 1.00, 0.14))
        SetMat("interior",    Color(1.00, 1.00, 1.00, 1.0),   Color(0.24, 0.28, 0.34, 1.0))
        SetMat("kitchenRoof", Color(1.00, 1.00, 1.00, 1.0),   Color(0.20, 0.25, 0.32, 1.0))
    else
        SetMat("mortar",    COLORS.mortar)
        SetMat("base",      COLORS.base)
        SetMat("stepRiser", Color(0.095, 0.105, 0.15, 1.0))
        SetMat("stepNose",  Color(0.42, 0.34, 0.22, 1.0))
        SetMat("posterFrame", Color(0.76, 0.58, 0.30, 1.0), Color(0.10, 0.07, 0.025, 1.0))
        SetMat("posterMat",   Color(0.94, 0.90, 0.82, 1.0), Color(0.16, 0.14, 0.11, 1.0))
        SetMat("brickA",    COLORS.brickA)
        SetMat("brickB",    COLORS.brickB)
        SetMat("brickC",    COLORS.brickC)
        SetMat("frame",     COLORS.frame)
        SetMat("red",       COLORS.red, Color(0.12, 0.012, 0.008, 1.0))
        SetMat("redGlow",   COLORS.redGlow, Color(2.2, 0.11, 0.025, 1.0))
        SetMat("glass",     Color(0.52, 0.72, 0.82, 0.16))
        SetMat("interior",  COLORS.interior)
        SetMat("kitchenRoof", Color(0.20, 0.21, 0.26, 1.0))
    end

    if frontStepTreadNode_ ~= nil then
        local treadMat = isPink and materials_["stepTreadPink"]
            or (isXmas and materials_["stepTreadXmas"] or materials_["stepTreadClassic"])
        local sm = frontStepTreadNode_:GetComponent("StaticModel") --[[@as StaticModel|nil]]
        if sm ~= nil and treadMat ~= nil then
            for g = 0, math.max(0, sm:GetNumGeometries() - 1) do
                sm:SetMaterial(g, treadMat)
            end
        end
    end

    if signClassicNode_ ~= nil then
        signClassicNode_:SetDeepEnabled(not isPink and not isXmas)
    end
    if signPinkNode_ ~= nil then
        signPinkNode_:SetDeepEnabled(isPink)
    end
    if signXmasNode_ ~= nil then
        signXmasNode_:SetDeepEnabled(isXmas)
    end
    local hasWestUmb = RenovationState.HasOutdoor("umbrella_west")
    local hasEastUmb = RenovationState.HasOutdoor("umbrella_east")
    local hasStrings = RenovationState.HasOutdoor("light_strings")
    local hasMenuBoard = RenovationState.HasOutdoor("menu_board")
    local hasFireworks = RenovationState.HasOutdoor("fireworks")
    Patio.SyncOutdoorDecor(hasWestUmb, hasEastUmb, hasStrings, hasMenuBoard)
    Patio.ApplyWholeStyle(styleKey)
    RainWeather.SetOutdoorUmbrellas(hasWestUmb, hasEastUmb)
    Fireworks.SetEnabled(hasFireworks, hasFireworks and not Fireworks.IsEnabled())
    -- 切换至「圣诞冬日童话」整栋主题时自动开启漫天飘雪氛围（玩家仍可随时手动切回雨夜/晴夜）
    if isXmas and not RainWeather.IsSnowing() then
        RainWeather.SetMode("snow")
        MainHomeUI.RefreshStatus()
    end
end

    -- 构建 2F~4F 叠建楼层、西侧全景玻璃双跑楼梯塔、可升降屋顶与 1F 实时换装联动
    BuildingManager.Build(scene_, {
        floor1Floor = floor1FloorNode_,
        floor1Wall = floor1WallNode_,
        floor1Glow = floor1GlowNode_,
        onStructureChange = function(topFloor, mainRoofY, stairRoofY)
            ApplyHouseWholeStyle(RenovationState.GetWholeStyle())
            RainWeather.SetBuildingBounds(mainRoofY, stairRoofY)
            MainHomeUI.SetBuildingFloors(topFloor)
        end,
    })
    -- 天气切入/切出飘雪模式时，实时显隐全场景 3D 立体积雪覆盖
    RainWeather.OnModeChange(function(newMode)
        WinterNightDecor.RebuildSnowCover(
            scene_,
            RenovationState.GetBuiltFloors(),
            newMode == "snow",
            RenovationState.HasOutdoor("umbrella_west"),
            RenovationState.HasOutdoor("umbrella_east")
        )
    end)

    -- 挂载 3D 全景首页（底）与食材采购 / 店铺装修弹窗（顶），共享 CookingHUD 唯一 UI 根节点
    CookingHUD.SetOnLeaveFocus(function()
        if Player.HasFocus() then
            Player.ClearFocus()
            CookingHUD.Toast("已解除视角锁定，可自由转动视角", 1.2)
        end
    end)
    local baseRoot = CookingHUD.GetRoot()
    if baseRoot ~= nil then
        MainHomeUI.Build(baseRoot, {
            cameraNode = cameraNode_,
            onOpenMarket = function()
                if RenovationUI.IsOpen() then RenovationUI.Close() end
                if LedgerUI.IsOpen() then LedgerUI.Close() end
                if StaffUI.IsOpen() then StaffUI.Close() end
                MarketUI.Open()
            end,
            onOpenRenovation = function()
                if MarketUI.IsOpen() then MarketUI.Close() end
                if LedgerUI.IsOpen() then LedgerUI.Close() end
                if StaffUI.IsOpen() then StaffUI.Close() end
                RenovationUI.Open()
            end,
            onOpenLedger = function()
                if MarketUI.IsOpen() then MarketUI.Close() end
                if RenovationUI.IsOpen() then RenovationUI.Close() end
                if StaffUI.IsOpen() then StaffUI.Close() end
                LedgerUI.Open()
            end,
            onOpenStaff = function()
                if MarketUI.IsOpen() then MarketUI.Close() end
                if RenovationUI.IsOpen() then RenovationUI.Close() end
                if LedgerUI.IsOpen() then LedgerUI.Close() end
                StaffUI.Open()
            end,
            onHomeActiveChange = function()
                SyncOverlayMode()
            end,
        })
        MarketUI.Build(scene_, baseRoot, {
            onOpenChange = function()
                SyncOverlayMode()
            end,
        })
        Cooking.SetOpenMarketCallback(function()
            if RenovationUI.IsOpen() then RenovationUI.Close() end
            if LedgerUI.IsOpen() then LedgerUI.Close() end
            MarketUI.Open("kitchen")
        end)
        RenovationUI.Build(scene_, baseRoot, {
            onOpenChange = function()
                SyncOverlayMode()
            end,
            onVisitFloor = function(floor)
                local sx, sz, sy, syaw = BuildingManager.GetFloorSpawn(floor)
                Player.Teleport(sx, sz, syaw, -0.05, sy)
                MainHomeUI.ExitHomeInstant()
                SyncOverlayMode()
            end,
            onShowHome = function()
                MainHomeUI.ShowHome()
                SyncOverlayMode()
            end,
        })
        LedgerUI.Build(baseRoot, {
            onOpenChange = function()
                SyncOverlayMode()
            end,
            onOpenRenovation = function()
                RenovationUI.Open()
            end,
            onStartBusiness = function()
                MainHomeUI.EnterGameplay()
            end,
        })
        StaffUI.Build(baseRoot, function()
            SyncOverlayMode()
        end)
    end
    -- 开局默认展示 3D 雨夜烧烤店全景首页
    SyncOverlayMode()

    SubscribeToEvent("Update", HandleUpdate)
    print("[HouseScene] 场景已就绪：1F 炭火烧烤与后厨双槽洗碗 + 叠楼扩建与全楼层装修系统（默认 1F 起步，可逐层加盖至 4F 并连通西侧全景玻璃楼梯塔）。")
end

return HouseScene
