-- 全局材质表：TextureBaker 程序化 PBR + 纯色/自发光材质（现代快餐店风格）
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")

---@class GameMaterials
---@field floor Material
---@field plaza Material
---@field terraceStone Material
---@field palaceRed Material
---@field palaceRedDark Material
---@field glazedGold Material
---@field glazedGoldDark Material
---@field marbleWhite Material
---@field marbleShade Material
---@field waterDark Material
---@field amberStrip Material
---@field lampWarm Material
---@field roofSlab Material
---@field wallWhite Material
---@field wallGrey Material
---@field ceiling Material
---@field tileWhite Material
---@field woodLight Material
---@field woodDark Material
---@field steel Material
---@field steelDark Material
---@field steelPanel Material
---@field stainless Material
---@field silverPlate Material
---@field traySteel Material
---@field trayFloor Material
---@field trayWell Material
---@field darkSteel Material
---@field blackMetal Material
---@field glass Material
---@field whitePaint Material
---@field accentYellow Material
---@field accentRed Material
---@field clothDark Material
---@field leaf Material
---@field potConcrete Material
---@field porcelain Material
---@field warmGlow Material
---@field windowGlow Material
---@field whiteGlow Material
---@field fireGlow Material
---@field gasFlame Material
---@field braiseSauce Material
---@field brothBubble Material
---@field foodGreen Material
---@field foodRed Material
---@field foodYellow Material
---@field rice Material
---@field pork Material
---@field beefRaw Material
---@field beefPaste Material
---@field beefBall Material
---@field handSkin Material
---@field chefSleeve Material
---@field waterWarm Material
---@field steam Material
---@field cardboard Material
---@field fabricCream Material
---@field plasticCrate Material
---@field pavingDark Material
---@field neonGold Material
---@field neonRed Material
---@field neonWarm Material
---@field signPanel Material
---@field posterWarm Material
---@field brickDark Material
---@field brickWarm Material
---@field timberDark Material
---@field timberWarm Material
---@field roofTile Material
---@field brass Material
---@field barTop Material
---@field lampShade Material

local Materials = {}

--- 纯色 PBR 材质
---@param color Color
---@param metallic number
---@param roughness number
---@return Material
local function Solid(color, metallic, roughness)
    local material = Material:new()
    material:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    material:SetShaderParameter("MatDiffColor", Variant(color))
    material:SetShaderParameter("MatSpecColor", Variant(Color(0.35, 0.35, 0.35, 1.0)))
    material:SetShaderParameter("Metallic", Variant(metallic))
    material:SetShaderParameter("Roughness", Variant(roughness))
    return material
end

--- 自发光纯色材质
---@param color Color
---@param emissive Color
---@return Material
local function Glow(color, emissive)
    local material = Solid(color, 0.0, 0.5)
    material:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    return material
end

--- 创建整套材质。所有场景几何体都用 ChamferBoxGeometry，UV 是 1 单位 = 1 米，
--- 所以 TextureBaker 用默认 uvMeters = 1 即可。
---@return GameMaterials
function Materials.Create()
    ---@diagnostic disable-next-line: missing-fields
    local m = {} --[[@as GameMaterials]]

    m.floor = Solid(Color(0.38, 0.375, 0.36), 0.0, 0.72)
    -- 门前广场：雨夜微湿的蓝灰石铺地
    m.plaza = Solid(Color(0.20, 0.23, 0.29), 0.0, 0.42)
    -- 故宫风外围：汉白玉栏杆 / 台面石 / 宫墙红 / 琉璃瓦黄 / 暗色水面
    m.terraceStone = Solid(Color(0.20, 0.23, 0.28), 0.0, 0.55)
    m.palaceRed = Solid(Color(0.46, 0.07, 0.055), 0.0, 0.72)
    m.palaceRedDark = Solid(Color(0.33, 0.045, 0.04), 0.0, 0.78)
    m.glazedGold = Solid(Color(0.82, 0.60, 0.16), 0.0, 0.28)
    m.glazedGoldDark = Solid(Color(0.52, 0.36, 0.09), 0.0, 0.35)
    m.marbleWhite = Solid(Color(0.60, 0.63, 0.67), 0.0, 0.48)
    m.marbleShade = Solid(Color(0.40, 0.43, 0.48), 0.0, 0.62)
    m.amberStrip = Glow(Color(1.0, 0.74, 0.36), Color(1.5, 0.9, 0.32))
    m.lampWarm = Glow(Color(1.0, 0.82, 0.55), Color(3.2, 2.0, 0.9))
    do
        local water = Material:new()
        water:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
        water:SetShaderParameter("MatDiffColor", Variant(Color(0.02, 0.04, 0.07)))
        water:SetShaderParameter("MatSpecColor", Variant(Color(0.9, 0.95, 1.0, 1.0)))
        water:SetShaderParameter("Metallic", Variant(0.15))
        water:SetShaderParameter("Roughness", Variant(0.06))
        water:SetShaderParameter("MatEmissiveColor", Variant(Color(0.01, 0.015, 0.025)))
        m.waterDark = water
    end
    m.roofSlab = Solid(Color(0.24, 0.27, 0.33), 0.0, 0.6)
    m.wallWhite = Solid(Color(0.92, 0.92, 0.90), 0.0, 0.75)
    m.wallGrey = Solid(Color(0.50, 0.51, 0.53), 0.0, 0.7)
    m.ceiling = Solid(Color(0.94, 0.94, 0.93), 0.0, 0.85)
    m.tileWhite = Solid(Color(0.90, 0.91, 0.90), 0.0, 0.45)
    m.woodLight = TextureBaker.CreateMaterial("wood_pallet", {
        color = Color(0.88, 0.71, 0.49),
        macro = false,
    })
    m.woodDark = TextureBaker.CreateMaterial("wood_dark", { macro = false })
    m.steel = TextureBaker.CreateMaterial("steel_galv", { macro = false })
    m.steelDark = TextureBaker.CreateMaterial("steel_dark", { macro = false })
    -- 操作台柜门：拉丝不锈钢
    m.steelPanel = TextureBaker.CreateMaterial("steel_bare", { macro = false })
    m.stainless = Solid(Color(0.64, 0.65, 0.66), 0.08, 0.52)
    -- 快餐盘：银色不锈钢，略带金属反光
    m.silverPlate = Solid(Color(0.80, 0.82, 0.85), 0.35, 0.30)
    -- 顾客套餐托盘：亚光不锈钢，比银盘暗一档，室内灯下是金属灰而不是一块白塑料
    m.traySteel = Solid(Color(0.52, 0.54, 0.57), 0.10, 0.40)
    m.trayFloor = Solid(Color(0.30, 0.31, 0.33), 0.08, 0.55)
    m.trayWell = Solid(Color(0.22, 0.23, 0.25), 0.05, 0.62)
    m.darkSteel = Solid(Color(0.16, 0.16, 0.17), 0.55, 0.42)
    m.glass = Material:new()
    m.glass:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTextureAlpha.xml"))
    m.glass:SetShaderParameter("MatDiffColor", Variant(Color(0.74, 0.84, 0.88, 0.16)))
    m.glass:SetShaderParameter("MatSpecColor", Variant(Color(1.0, 1.0, 1.0, 1.0)))
    m.glass:SetShaderParameter("Metallic", Variant(0.0))
    m.glass:SetShaderParameter("Roughness", Variant(0.04))
    m.whitePaint = TextureBaker.CreateMaterial("paint_white", { macro = false })
    m.accentYellow = TextureBaker.CreateMaterial("paint_yellow", {
        color = Color(0.95, 0.68, 0.10),
        macro = false,
    })
    m.accentRed = TextureBaker.CreateMaterial("paint_red", {
        color = Color(0.72, 0.10, 0.08),
        macro = false,
    })
    m.blackMetal = TextureBaker.CreateMaterial("paint_grey", {
        color = Color(0.10, 0.10, 0.11),
        macro = false,
    })

    m.clothDark = Solid(Color(0.06, 0.06, 0.07), 0.0, 0.85)
    m.leaf = Solid(Color(0.16, 0.38, 0.15), 0.0, 0.8)
    m.potConcrete = Solid(Color(0.55, 0.55, 0.54), 0.0, 0.9)
    m.porcelain = Solid(Color(0.95, 0.95, 0.93), 0.0, 0.3)

    m.warmGlow = Glow(Color(1.0, 0.80, 0.55), Color(2.2, 1.4, 0.7))
    -- 二层窗带：暖黄但不过曝的窗光
    m.windowGlow = Glow(Color(0.92, 0.74, 0.46), Color(0.95, 0.66, 0.32))
    m.whiteGlow = Glow(Color(1.0, 0.98, 0.94), Color(2.4, 2.3, 2.1))
    m.fireGlow = Glow(Color(1.0, 0.55, 0.15), Color(2.2, 0.9, 0.2))
    -- 燃气灶：偏蓝的火环
    m.gasFlame = Glow(Color(0.35, 0.62, 1.0), Color(0.35, 1.15, 2.6))
    -- 卤汁：深棕油亮 / 锅里冒的油泡
    m.braiseSauce = Solid(Color(0.18, 0.07, 0.02), 0.02, 0.12)
    m.brothBubble = Glow(Color(0.72, 0.55, 0.36), Color(0.38, 0.24, 0.09))

    m.foodGreen = Solid(Color(0.25, 0.55, 0.20), 0.0, 0.6)
    m.foodRed = Solid(Color(0.75, 0.18, 0.12), 0.0, 0.6)
    m.foodYellow = Solid(Color(0.90, 0.72, 0.25), 0.0, 0.6)
    m.rice = Solid(Color(0.97, 0.94, 0.86), 0.0, 0.9)
    m.pork = Solid(Color(0.46, 0.27, 0.16), 0.0, 0.7)

    -- 手打牛肉丸：鲜牛肉 → 捶打成浆 → 挤出的生丸 → 温水里定型
    m.beefRaw = Solid(Color(0.50, 0.07, 0.05), 0.0, 0.42)
    m.beefPaste = Solid(Color(0.74, 0.34, 0.31), 0.0, 0.32)
    m.beefBall = Solid(Color(0.72, 0.52, 0.45), 0.0, 0.46)
    m.handSkin = Solid(Color(0.72, 0.53, 0.40), 0.0, 0.55)
    m.chefSleeve = Solid(Color(0.93, 0.92, 0.89), 0.0, 0.85)
    m.waterWarm = Material:new()
    m.waterWarm:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTextureAlpha.xml"))
    m.waterWarm:SetShaderParameter("MatDiffColor", Variant(Color(0.46, 0.72, 0.74, 0.58)))
    m.waterWarm:SetShaderParameter("MatSpecColor", Variant(Color(1.0, 1.0, 1.0, 1.0)))
    m.waterWarm:SetShaderParameter("Metallic", Variant(0.0))
    m.waterWarm:SetShaderParameter("Roughness", Variant(0.06))
    m.waterWarm:SetShaderParameter("MatEmissiveColor", Variant(Color(0.04, 0.08, 0.08)))
    m.steam = Material:new()
    m.steam:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTextureAlpha.xml"))
    m.steam:SetShaderParameter("MatDiffColor", Variant(Color(0.92, 0.94, 0.95, 0.10)))
    m.steam:SetShaderParameter("MatSpecColor", Variant(Color(0.2, 0.2, 0.2, 1.0)))
    m.steam:SetShaderParameter("Metallic", Variant(0.0))
    m.steam:SetShaderParameter("Roughness", Variant(1.0))
    m.steam:SetShaderParameter("MatEmissiveColor", Variant(Color(0.10, 0.10, 0.10)))

    -- 储物区：纸箱、米袋布料、塑料周转箱
    m.cardboard = TextureBaker.CreateMaterial("cardboard", { macro = false })
    m.fabricCream = TextureBaker.CreateMaterial("glove_fabric", {
        color = Color(0.90, 0.84, 0.70),
        tint = "mask",
        macro = false,
    })
    m.plasticCrate = TextureBaker.CreateMaterial("plastic_grey", { macro = false })
    -- 店前广场正门引导步道 / 门口脚垫：深色石板
    m.pavingDark = Solid(Color(0.16, 0.18, 0.21), 0.0, 0.72)

    -- 444 霓虹门头：金黄发光字 / 红橙霓虹管 / 雨棚下暖白筒灯
    m.neonGold = Glow(Color(1.0, 0.82, 0.32), Color(4.2, 2.9, 0.7))
    m.neonRed = Glow(Color(1.0, 0.24, 0.12), Color(4.0, 0.55, 0.22))
    m.neonWarm = Glow(Color(1.0, 0.92, 0.72), Color(2.6, 1.9, 1.1))
    -- 深红招牌底板与暖橙海报底
    m.signPanel = Solid(Color(0.22, 0.045, 0.055), 0.0, 0.62)
    m.posterWarm = Solid(Color(0.78, 0.30, 0.10), 0.0, 0.75)

    -- 两层砖木街角酒馆：暗红砖墙 / 深木梁柱 / 灰瓦坡顶 / 黄铜五金
    m.brickDark = TextureBaker.CreateMaterial("brick", {
        color = Color(0.30, 0.13, 0.11), macro = false,
    })
    m.brickWarm = TextureBaker.CreateMaterial("brick", {
        color = Color(0.46, 0.22, 0.15), macro = false,
    })
    m.timberDark = Solid(Color(0.20, 0.115, 0.085), 0.0, 0.78)
    m.timberWarm = TextureBaker.CreateMaterial("wood_dark", {
        color = Color(0.50, 0.28, 0.16), macro = false,
    })
    m.roofTile = TextureBaker.CreateMaterial("concrete", {
        color = Color(0.16, 0.16, 0.20), macro = false,
    })
    m.brass = Solid(Color(0.62, 0.44, 0.16), 0.65, 0.36)
    m.barTop = TextureBaker.CreateMaterial("wood_dark", {
        color = Color(0.62, 0.34, 0.18), macro = false,
    })
    m.lampShade = Glow(Color(0.72, 0.13, 0.10), Color(1.4, 0.22, 0.12))

    return m
end

return Materials
