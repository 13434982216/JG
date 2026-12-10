-- 全局材质表：TextureBaker 程序化 PBR + 纯色/自发光材质
local TextureBaker = require("urhox-libs/Rendering/TextureBaker")

---@class GameMaterials
---@field floorStone Material
---@field plazaStone Material
---@field roofTile Material
---@field woodDark Material
---@field woodWarm Material
---@field woodPale Material
---@field bamboo Material
---@field plaster Material
---@field brick Material
---@field steel Material
---@field steelDark Material
---@field brass Material
---@field glass Material
---@field whitePaint Material
---@field clothDark Material
---@field skin Material
---@field leaf Material
---@field potCeramic Material
---@field porcelain Material
---@field paper Material
---@field lanternRed Material
---@field warmGlow Material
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

--- 创建整套材质。注意：所有场景几何体都用 ChamferBoxGeometry，UV 是 1 单位 = 1 米，
--- 所以 TextureBaker 用默认 uvMeters = 1 即可。
---@return GameMaterials
function Materials.Create()
    ---@diagnostic disable-next-line: missing-fields
    local m = {} --[[@as GameMaterials]]

    m.floorStone = TextureBaker.CreateMaterial("concrete_dirty", {
        color = Color(0.30, 0.285, 0.275),
        macro = { frequency = 0.16, grime = 0.12 },
    })
    m.plazaStone = TextureBaker.CreateMaterial("concrete_dirty", {
        color = Color(0.42, 0.41, 0.39),
        macro = { frequency = 0.1, grime = 0.2 },
    })
    m.roofTile = TextureBaker.CreateMaterial("corrugated_roof", {
        color = Color(0.24, 0.25, 0.27),
        roughnessScale = 1.1,
    })
    m.woodDark = TextureBaker.CreateMaterial("wood_dark")
    m.woodWarm = TextureBaker.CreateMaterial("wood_pallet", {
        color = Color(0.74, 0.48, 0.29),
    })
    m.woodPale = TextureBaker.CreateMaterial("wood_pallet", {
        color = Color(0.96, 0.82, 0.56),
    })
    m.bamboo = TextureBaker.CreateMaterial("wood_pallet", {
        color = Color(0.98, 0.86, 0.62),
    })
    m.plaster = TextureBaker.CreateMaterial("concrete_painted", {
        color = Color(0.93, 0.86, 0.74),
    })
    m.brick = TextureBaker.CreateMaterial("brick", {
        color = Color(0.80, 0.82, 0.78),
    })
    m.steel = TextureBaker.CreateMaterial("steel_galv")
    m.steelDark = TextureBaker.CreateMaterial("steel_dark")
    m.brass = TextureBaker.CreateMaterial("brass")
    m.glass = TextureBaker.CreateMaterial("glass")
    m.whitePaint = TextureBaker.CreateMaterial("paint_white")

    m.clothDark = Solid(Color(0.055, 0.055, 0.065), 0.0, 0.85)
    m.skin = Solid(Color(0.84, 0.64, 0.49), 0.0, 0.7)
    m.leaf = Solid(Color(0.16, 0.38, 0.15), 0.0, 0.8)
    m.potCeramic = Solid(Color(0.88, 0.89, 0.87), 0.05, 0.35)
    m.porcelain = Solid(Color(0.95, 0.95, 0.93), 0.0, 0.3)
    m.paper = Solid(Color(0.94, 0.87, 0.70), 0.0, 0.9)

    m.lanternRed = Glow(Color(0.78, 0.08, 0.05), Color(1.9, 0.28, 0.10))
    m.warmGlow = Glow(Color(1.0, 0.76, 0.42), Color(2.0, 1.2, 0.5))
    m.fireGlow = Glow(Color(1.0, 0.55, 0.15), Color(2.2, 0.9, 0.2))

    m.foodGreen = Solid(Color(0.25, 0.55, 0.20), 0.0, 0.6)
    m.foodRed = Solid(Color(0.75, 0.18, 0.12), 0.0, 0.6)
    m.foodYellow = Solid(Color(0.90, 0.72, 0.25), 0.0, 0.6)

    return m
end

return Materials
