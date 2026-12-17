// 宫崎骏风格树冠 / 柳帘（双面镂空卡片）：alpha scissor 裁剪 + 微风摆动 + 顶点色明暗
shader_type spatial;
render_mode shading_model_pbr, cull_disabled;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0, 0.01) = 0.38;
uniform float sway_strength = 0.0;       // 顶点摆动幅度（米）
uniform float sway_speed = 1.2;
uniform float sway_height = 4.6;         // 树体局部高度：越低摆动越大（柳条末端）
uniform vec3 tint = vec3(1.0, 1.0, 1.0);

void vertex() {
    if (sway_strength > 0.0) {
        float k = clamp((sway_height - VERTEX.y) / max(sway_height, 0.001), 0.0, 1.0);
        k = k * k;
        float w = sin(TIME * sway_speed + VERTEX.x * 0.9 + VERTEX.z * 0.7);
        VERTEX.x += w * sway_strength * k;
        VERTEX.z += cos(TIME * sway_speed * 0.75 + VERTEX.z * 1.1) * sway_strength * 0.55 * k;
    }
}

void fragment() {
    vec4 tex = texture(albedo_map, UV);
    // COLOR：每个卡片的顶点色（PropBuilder 默认白色，可用于树冠上亮下暗的层次）
    ALBEDO = tex.rgb * tint * COLOR.rgb;
    ALPHA = tex.a;
    ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
    ROUGHNESS = 0.82;
    METALLIC = 0.0;
}
