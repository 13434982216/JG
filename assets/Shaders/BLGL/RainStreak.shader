// RainStreak.shader — 3D 雨夜斜雨丝（程序化无贴图 + 精准建筑/雨棚/大伞遮挡 + 真实街灯受光染色）
shader_type spatial;
render_mode shading_model_particle_unlit, blend_add, depth_draw_never, cull_disabled;

uniform float rain_level : hint_range(0.0, 2.0, 0.02) = 0.85;
uniform float flash_level : hint_range(0.0, 2.0, 0.02) = 0.0;
uniform float main_roof_y : hint_range(4.0, 24.0, 0.05) = 6.08;
uniform float stair_roof_y : hint_range(0.0, 24.0, 0.05) = 0.0;
uniform vec2 umbrella_mask = vec2(0.0, 0.0);

// 盒体平滑遮挡（在 [bmin, bmax] 内部返回 1.0，外部返回 0.0）
float inside_box(vec3 p, vec3 bmin, vec3 bmax, float feather) {
    vec3 a = smoothstep(bmin - vec3(feather), bmin + vec3(feather), p);
    vec3 b = 1.0 - smoothstep(bmax - vec3(feather), bmax + vec3(feather), p);
    return a.x * a.y * a.z * b.x * b.y * b.z;
}

// 圆柱形雨伞遮挡
float inside_umbrella(vec3 p, vec2 center, float radius, float topY, float feather) {
    float d = length(p.xz - center);
    float inR = 1.0 - smoothstep(radius - feather, radius + feather, d);
    float inY = 1.0 - smoothstep(topY - feather, topY + feather, p.y);
    return inR * inY;
}

void fragment() {
    vec3 wp = VERTEX;

    // 1. 世界空间精准遮挡：滴雨不进主屋（随叠楼层动态升高）、西侧观景楼梯塔、后厨附楼、红雨棚下、两把八角大伞下及地下
    float occ = 0.0;
    occ = max(occ, inside_box(wp, vec3(-6.50, -1.0, -10.22), vec3(6.50, main_roof_y, 3.72), 0.08)); // 主店（含 2F~4F 叠楼）
    if (stair_roof_y > 0.5) {
        occ = max(occ, inside_box(wp, vec3(-9.02, -1.0, -10.92), vec3(-6.48, stair_roof_y, -4.06), 0.08)); // 西侧观景楼梯塔
    }
    occ = max(occ, inside_box(wp, vec3( 6.20, -1.0, -10.24), vec3(12.22, 5.65, -4.08), 0.08));      // 后厨附楼
    occ = max(occ, inside_box(wp, vec3(-6.88, -1.0,  3.65),  vec3(6.88, 3.76, 4.84), 0.06));        // 正门大红雨棚下
    occ = max(occ, inside_umbrella(wp, vec2(-3.20, 5.95), 1.15, 2.28, 0.06) * umbrella_mask.x);     // 左庭院八角伞下
    occ = max(occ, inside_umbrella(wp, vec2( 3.25, 6.05), 1.15, 2.28, 0.06) * umbrella_mask.y);     // 右庭院八角伞下

    float aboveGround = smoothstep(-0.04, 0.14, wp.y);
    float exposed = (1.0 - occ) * aboveGround;
    if (exposed < 0.01) {
        discard;
    }

    // 2. 镜头近距柔滑淡出（防止雨丝贴着第一人称相机糊脸）
    float camDist = length(CAMERA_POSITION_WORLD - wp);
    float camFade = smoothstep(0.65, 1.70, camDist) * (1.0 - smoothstep(22.0, 34.0, camDist));

    // 3. 饱满清透的雨滴运动模糊拉丝形态（两端柔尖、下落前端略亮）
    float u = (UV.x - 0.5) * 2.0;
    float radial = exp(-u * u * 2.5);
    float lengthwise = sin(clamp(UV.y, 0.0, 1.0) * 3.14159265) * (0.68 + 0.52 * UV.y);
    float streak = radial * lengthwise;
    if (streak < 0.015) {
        discard;
    }

    // 4. 真实街头灯光染色：掠过店门暖灯/西侧路灯/取暖炉呈暖琥珀金，掠过东侧冷蓝街灯呈清冽银蓝
    vec3 col = vec3(0.46, 0.58, 0.82);

    // 门面暖窗 & 雨棚串灯宽暖光带
    float shopX = 1.0 - smoothstep(4.6, 8.6, abs(wp.x));
    float shopZ = 1.0 - smoothstep(0.0, 5.8, abs(wp.z - 5.6));
    float shopY = 1.0 - smoothstep(1.4, 4.8, wp.y);
    float shopWarm = shopX * shopZ * shopY;
    col += vec3(0.95, 0.56, 0.22) * shopWarm * 0.90;

    // 西侧暖黄街灯 + 东侧取暖炉 + 西侧落地灯
    float dWestLamp = length(wp - vec3(-8.65, 3.50, 12.90));
    float dHeater   = length(wp - vec3( 5.20, 1.90,  7.20));
    float dFloor    = length(wp - vec3(-5.25, 2.00,  6.05));
    float warmPts = 1.0 / (1.0 + dWestLamp * dWestLamp * 0.05) * 0.95
                  + 1.0 / (1.0 + dHeater   * dHeater   * 0.14) * 0.85
                  + 1.0 / (1.0 + dFloor    * dFloor    * 0.16) * 0.75;
    col += vec3(1.05, 0.64, 0.26) * warmPts;

    // 东侧冷蓝街灯 + 左侧蓝白自动售货机
    float dEastLamp = length(wp - vec3( 8.85, 3.50, 12.90));
    float dVend     = length(wp - vec3(-10.15, 1.45, 12.15));
    float coolPts = 1.0 / (1.0 + dEastLamp * dEastLamp * 0.05) * 0.90
                  + 1.0 / (1.0 + dVend     * dVend     * 0.18) * 0.70;
    col += vec3(0.45, 0.74, 1.18) * coolPts;

    // 远空闪电微光瞬时提亮整片雨幕
    col += vec3(0.60, 0.74, 1.00) * flash_level * 0.75;

    // blend_add 为 ALBEDO * ALPHA + dst，仅在 ALPHA 处乘一次衰减，避免平方压黑
    ALBEDO = col * COLOR.rgb;
    ALPHA = clamp(streak * exposed * camFade * rain_level * COLOR.a, 0.0, 1.0);
}
