// 树干树皮（写实 PBR + 法线贴图）
shader_type spatial;
render_mode shading_model_pbr, cull_back;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_strength : hint_range(0.0, 3.0, 0.05) = 1.25;
uniform float uv_scale = 1.0;
uniform vec3 tint = vec3(1.0, 1.0, 1.0);

void fragment() {
    vec2 uv = UV * uv_scale;
    ALBEDO = texture(albedo_map, uv).rgb * tint;
    NORMAL_MAP = texture(normal_map, uv).rgb;
    NORMAL_MAP_DEPTH = normal_strength;
    ROUGHNESS = 0.86;
    METALLIC = 0.0;
    AO = 0.85;
}
