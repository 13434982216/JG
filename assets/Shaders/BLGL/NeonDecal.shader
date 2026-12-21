shader_type spatial;
render_mode shading_model_pbr, cull_back;

// 发光贴花:直接用 DecalAtlas 的 MapUV UV(共享材质的 UV 编码),采样图集后
// 把字/图案作为自发光输出。用于门头字、营业中霓虹、菜单牌。
uniform sampler2D atlas : filter_linear_mipmap_anisotropic;
uniform highp sampler2D entry_table : filter_nearest, repeat_disable;
uniform vec2 atlas_size = vec2(1.0, 1.0);
uniform float glow = 2.4;

#define DECAL_TABLE_ROW 64
#define DECAL_TABLE_TEXELS 5

vec3 decal_srgb_to_linear(vec3 c) {
    return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

varying vec4 decal_uv;

float decal_u16(vec2 bytes) {
    vec2 b = floor(bytes * 255.0 + 0.5);
    return b.x + b.y * 256.0;
}

vec4 decal_entry_texel(int entry, int index) {
    vec2 table_size = vec2(textureSize(entry_table, 0));
    int column = (entry % DECAL_TABLE_ROW) * DECAL_TABLE_TEXELS + index;
    int row = entry / DECAL_TABLE_ROW;
    return textureLod(entry_table, (vec2(float(column), float(row)) + 0.5) / table_size, 0.0);
}

void vertex() {
    vec2 cell = floor(UV * 0.5 + 0.25);
    vec2 local = UV - 2.0 * cell;
    local.y = 1.0 - local.y;
    int entry = int(cell.x + cell.y * 256.0 + 0.5);
    vec4 corner = decal_entry_texel(entry, 0);
    vec4 extent = decal_entry_texel(entry, 1);
    vec2 origin = vec2(decal_u16(corner.rg), decal_u16(corner.ba));
    vec2 size = vec2(decal_u16(extent.rg), decal_u16(extent.ba));
    decal_uv = vec4((origin + local * size) / atlas_size, local);
}

void fragment() {
    vec4 texel = texture(atlas, decal_uv.xy);
    vec3 color = texel.a > 0.004 ? decal_srgb_to_linear(texel.rgb / texel.a) : vec3(0.0);
    ALBEDO = color;
    ROUGHNESS = 0.55;
    METALLIC = 0.0;
    EMISSION = color * glow;
    ALPHA = texel.a;
    ALPHA_SCISSOR_THRESHOLD = 0.5;
}
