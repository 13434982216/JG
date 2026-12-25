// 厨房布艺暖帘材质：粗麻织纹 PBR + 边缘棉麻绒光 sheen + 后厨透光 BACKLIGHT + 顶点 AO
shader_type spatial;
render_mode shading_model_pbr, cull_back;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint = vec3(1.0, 1.0, 1.0);
uniform float roughness_value : hint_range(0.0, 1.0, 0.01) = 0.88;
uniform float backlight_strength : hint_range(0.0, 1.0, 0.01) = 0.30;
uniform float sheen_strength : hint_range(0.0, 0.5, 0.01) = 0.14;
uniform float ambient_lift : hint_range(0.0, 0.3, 0.01) = 0.055;

void fragment() {
    vec3 tex = texture(albedo_map, UV).rgb * tint;
    float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
    float sheen = pow(1.0 - ndotv, 2.6) * sheen_strength;
    ALBEDO = tex + vec3(sheen * 0.72, sheen * 0.76, sheen * 0.88);
    ROUGHNESS = roughness_value;
    METALLIC = 0.0;
    AO = clamp(COLOR.r, 0.45, 1.0);
    BACKLIGHT = tex * backlight_strength;
    EMISSION = tex * vec3(ambient_lift * 1.15, ambient_lift * 1.05, ambient_lift * 0.90);
}
