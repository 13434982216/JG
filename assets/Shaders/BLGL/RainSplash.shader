// RainSplash.shader — 室外地面落雨微溅水花（同源室内/雨棚/大伞遮挡 + 街灯微光染色）
shader_type spatial;
render_mode shading_model_particle_unlit, blend_add, depth_draw_never, cull_disabled;

uniform float rain_level : hint_range(0.0, 2.0, 0.02) = 0.85;
uniform vec2 umbrella_mask = vec2(0.0, 0.0);

float inside_box_xz(vec2 p, vec2 bmin, vec2 bmax) {
    vec2 a = step(bmin, p);
    vec2 b = step(p, bmax);
    return a.x * a.y * b.x * b.y;
}

void fragment() {
    vec3 wp = VERTEX;

    // 仅在真正露天淋雨的室外地面显示水花，彻底排除室内、西侧楼梯塔、后厨、雨棚与两把大伞下
    float occ = 0.0;
    occ = max(occ, inside_box_xz(wp.xz, vec2(-6.55, -10.25), vec2(6.55, 4.86)));   // 主店 + 正门雨棚
    occ = max(occ, inside_box_xz(wp.xz, vec2(-9.05, -10.95), vec2(-6.45, -4.02))); // 西侧全景玻璃楼梯塔
    occ = max(occ, inside_box_xz(wp.xz, vec2( 6.20, -10.25), vec2(12.25, -4.05))); // 后厨附楼
    if (umbrella_mask.x > 0.5 && length(wp.xz - vec2(-3.20, 5.95)) < 1.18) { occ = 1.0; }          // 左伞下
    if (umbrella_mask.y > 0.5 && length(wp.xz - vec2( 3.25, 6.05)) < 1.18) { occ = 1.0; }          // 右伞下
    if (occ > 0.5) {
        discard;
    }

    float camDist = length(CAMERA_POSITION_WORLD - wp);
    float camFade = smoothstep(0.55, 1.35, camDist) * (1.0 - smoothstep(14.0, 22.0, camDist));

    // 小水花冠形状：底部起溅的细微半圆弧冠 + 中央一粒跳起小水珠
    vec2 uv = vec2((UV.x - 0.5) * 2.0, UV.y);
    float r = length(vec2(uv.x, (uv.y - 0.12) * 1.35));
    float crown = exp(-pow(r - 0.52, 2.0) * 26.0) * smoothstep(0.04, 0.22, uv.y) * (1.0 - smoothstep(0.55, 0.92, uv.y));
    float bead = exp(-dot(vec2(uv.x * 1.7, (uv.y - 0.42) * 1.5), vec2(uv.x * 1.7, (uv.y - 0.42) * 1.5)) * 16.0);
    float shape = clamp(crown * 0.90 + bead * 0.65, 0.0, 1.0);
    if (shape < 0.02) {
        discard;
    }

    // 随周围街灯自动染色
    vec3 col = vec3(0.45, 0.56, 0.80);
    float shopWarm = (1.0 - smoothstep(4.5, 8.2, abs(wp.x))) * (1.0 - smoothstep(0.0, 5.5, abs(wp.z - 6.0)));
    col += vec3(0.85, 0.50, 0.20) * shopWarm * 0.80;
    float dEast = length(wp.xz - vec2(8.85, 12.90));
    col += vec3(0.40, 0.68, 1.12) / (1.0 + dEast * dEast * 0.08) * 0.70;

    // blend_add 为 ALBEDO * ALPHA + dst，仅在 ALPHA 乘一次衰减
    ALBEDO = col * COLOR.rgb;
    ALPHA = clamp(shape * camFade * rain_level * COLOR.a, 0.0, 1.0);
}
