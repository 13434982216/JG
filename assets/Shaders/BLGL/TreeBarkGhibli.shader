// 宫崎骏风格手绘树皮（暖棕水彩色调 + 青苔，无独立法线贴图）
shader_type spatial;
render_mode shading_model_pbr, cull_back;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 1.0;
uniform vec3 tint = vec3(1.0, 0.97, 0.9);

void fragment() {
    vec2 uv = UV * uv_scale;
    ALBEDO = texture(albedo_map, uv).rgb * tint;
    ROUGHNESS = 0.9;
    METALLIC = 0.0;
    AO = 0.85;
}
