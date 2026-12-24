// 烤串贴图材质：用生成的生串 / 熟串照片贴图做镂空平面串，
// cook 在 0（生）~1（熟）之间混合两张贴图，tint/emission 继续驱动烤焦与油亮变化。
shader_type spatial;
render_mode shading_model_pbr, cull_disabled;

uniform sampler2D raw_map : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D cooked_map : source_color, filter_linear_mipmap, repeat_disable;
uniform float cook = 0.0;
uniform vec4 tint = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec3 emission = vec3(0.0);
uniform float roughness_value : hint_range(0.0, 1.0, 0.01) = 0.55;
uniform float alpha_threshold : hint_range(0.0, 1.0, 0.01) = 0.35;

void fragment() {
    vec4 rawC = texture(raw_map, UV);
    vec4 cookedC = texture(cooked_map, UV);
    vec4 c = mix(rawC, cookedC, clamp(cook, 0.0, 1.0));
    ALBEDO = c.rgb * tint.rgb;
    ALPHA = c.a * tint.a;
    ALPHA_SCISSOR_THRESHOLD = alpha_threshold;
    ROUGHNESS = roughness_value;
    METALLIC = 0.0;
    EMISSION = emission;
    AO = 0.85;
}
