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
---@field blackMetal Material
---@field glass Material
---@field whitePaint Material
---@field accentYellow Material
---@field accentRed Material
---@field clothDark Material
---@field skin Material
---@field leaf Material
---@field potConcrete Material
---@field porcelain Material
---@field warmGlow Material
---@field whiteGlow Material
---@field fireGlow Material
---@field foodGreen Material
---@field foodRed Material
---@field foodYellow Material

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

    m.floor = TextureBaker.CreateMaterial("floor_epoxy", {
        color = Color(0.60, 0.59, 0.57),
        macro = false,
    })
    m.plaza = TextureBaker.CreateMaterial("concrete", {
        color = Color(0.62, 0.62, 0.61),
        macro = false,
    })
    m.roofSlab = TextureBaker.CreateMaterial("concrete_dirty", {
        color = Color(0.34, 0.35, 0.36),
        macro = false,
    })
    m.wallWhite = TextureBaker.CreateMaterial("concrete_painted", {
        color = Color(0.95, 0.95, 0.93),
        macro = false,
    })
    m.wallGrey = TextureBaker.CreateMaterial("concrete_painted", {
        color = Color(0.52, 0.53, 0.55),
        macro = false,
    })
    m.ceiling = TextureBaker.CreateMaterial("concrete_painted", {
        color = Color(0.96, 0.96, 0.95),
        macro = false,
    })
    m.tileWhite = TextureBaker.CreateMaterial("brick", {
        color = Color(0.93, 0.94, 0.93),
        macro = false,
    })
    m.woodLight = TextureBaker.CreateMaterial("wood_pallet", {
        color = Color(0.88, 0.71, 0.49),
        macro = false,
    })
    m.woodDark = TextureBaker.CreateMaterial("wood_dark", { macro = false })
    m.steel = TextureBaker.CreateMaterial("steel_galv", { macro = false })
    m.steelDark = TextureBaker.CreateMaterial("steel_dark", { macro = false })
    m.glass = TextureBaker.CreateMaterial("glass")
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
    m.skin = Solid(Color(0.84, 0.64, 0.49), 0.0, 0.7)
    m.leaf = Solid(Color(0.16, 0.38, 0.15), 0.0, 0.8)
    m.potConcrete = Solid(Color(0.55, 0.55, 0.54), 0.0, 0.9)
    m.porcelain = Solid(Color(0.95, 0.95, 0.93), 0.0, 0.3)

    m.warmGlow = Glow(Color(1.0, 0.80, 0.55), Color(2.2, 1.4, 0.7))
    m.whiteGlow = Glow(Color(1.0, 0.98, 0.94), Color(2.4, 2.3, 2.1))
    m.fireGlow = Glow(Color(1.0, 0.55, 0.15), Color(2.2, 0.9, 0.2))

    m.foodGreen = Solid(Color(0.25, 0.55, 0.20), 0.0, 0.6)
    m.foodRed = Solid(Color(0.75, 0.18, 0.12), 0.0, 0.6)
    m.foodYellow = Solid(Color(0.90, 0.72, 0.25), 0.0, 0.6)

    return m
end

return Materials
