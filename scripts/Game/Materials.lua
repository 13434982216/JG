-- 全局材质表：TextureBaker 程序化 PBR + 纯色/自发光材质（现代快餐店风格）
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")

---@class GameMaterials
---@field floor Material
---@field plaza Material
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
---@field whiteGlow Material
---@field fireGlow Material
---@field foodGreen Material
---@field foodRed Material
---@field foodYellow Material
---@field rice Material
---@field pork Material
---@field cardboard Material
---@field fabricCream Material
---@field plasticCrate Material
---@field catFur Material
---@field catFurLight Material
---@field catEye Material
---@field catDark Material
---@field catNose Material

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
    m.plaza = Solid(Color(0.58, 0.58, 0.575), 0.0, 0.55)
    m.roofSlab = Solid(Color(0.30, 0.31, 0.32), 0.0, 0.8)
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
    m.whiteGlow = Glow(Color(1.0, 0.98, 0.94), Color(2.4, 2.3, 2.1))
    m.fireGlow = Glow(Color(1.0, 0.55, 0.15), Color(2.2, 0.9, 0.2))

    m.foodGreen = Solid(Color(0.25, 0.55, 0.20), 0.0, 0.6)
    m.foodRed = Solid(Color(0.75, 0.18, 0.12), 0.0, 0.6)
    m.foodYellow = Solid(Color(0.90, 0.72, 0.25), 0.0, 0.6)
    m.rice = Solid(Color(0.97, 0.94, 0.86), 0.0, 0.9)
    m.pork = Solid(Color(0.46, 0.27, 0.16), 0.0, 0.7)

    -- 储物区：纸箱、米袋布料、塑料周转箱
    m.cardboard = TextureBaker.CreateMaterial("cardboard", { macro = false })
    m.fabricCream = TextureBaker.CreateMaterial("glove_fabric", {
        color = Color(0.90, 0.84, 0.70),
        tint = "mask",
        macro = false,
    })
    m.plasticCrate = TextureBaker.CreateMaterial("plastic_grey", { macro = false })

    -- 蓝猫：布纹贴图做短毛质感
    m.catFur = TextureBaker.CreateMaterial("glove_fabric", {
        color = Color(0.56, 0.62, 0.69),
        tint = "mask",
        roughnessScale = 1.15,
        uvMeters = 0.22,
        macro = false,
    })
    m.catFurLight = TextureBaker.CreateMaterial("glove_fabric", {
        color = Color(0.74, 0.79, 0.84),
        tint = "mask",
        roughnessScale = 1.15,
        uvMeters = 0.22,
        macro = false,
    })
    m.catEye = Solid(Color(0.96, 0.74, 0.22), 0.0, 0.3)
    m.catDark = Solid(Color(0.07, 0.06, 0.07), 0.0, 0.35)
    m.catNose = Solid(Color(0.70, 0.52, 0.55), 0.0, 0.6)

    return m
end

return Materials
