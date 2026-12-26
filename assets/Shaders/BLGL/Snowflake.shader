// Snowflake.shader — 3D 冬夜晶莹六瓣鹅毛飘雪（程序化无贴图 + 精准建筑/楼梯塔/雨棚/大伞遮挡 + 街灯/圣诞灯暖冷染色）
shader_type spatial;
render_mode shading_model_particle_unlit, blend_add, depth_draw_never, cull_disabled;

uniform float snow_level : hint_range(0.0, 2.0, 0.02) = 0.0;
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
    if (snow_level < 0.005) {
        discard;
    }
    vec3 wp = VERTEX;

    // 1. 世界空间精准遮挡：滴雪不进主楼室内（自动随 1F~4F 叠建升高）、西侧玻璃楼梯塔、后厨附楼、门前雨棚下与庭院双伞下
    float occ = 0.0;
    occ = max(occ, inside_box(wp, vec3(-6.50, -1.0, -10.22), vec3(6.50, main_roof_y, 3.72), 0.12));
    if (stair_roof_y > 0.5) {
        occ = max(occ, inside_box(wp, vec3(-9.02, -1.0, -10.92), vec3(-6.48, stair_roof_y, -4.06), 0.12));
    }
    occ = max(occ, inside_box(wp, vec3( 6.20, -1.0, -10.24), vec3(12.22, 5.65, -4.08), 0.12));
    occ = max(occ, inside_box(wp, vec3(-6.88, -1.0,  3.65),  vec3(6.88, 3.76, 4.84), 0.08));
    occ = max(occ, inside_umbrella(wp, vec2(-3.20, 5.95), 1.15, 2.28, 0.08) * umbrella_mask.x);
    occ = max(occ, inside_umbrella(wp, vec2( 3.25, 6.05), 1.15, 2.28, 0.08) * umbrella_mask.y);

    float aboveGround = smoothstep(-0.02, 0.22, wp.y);
    float exposed = (1.0 - occ) * aboveGround;
    if (exposed < 0.01) {
        discard;
    }

    // 2. 镜头近距柔滑淡出（防第一人称雪花贴脸）+ 远距柔和融入冬夜雪雾（全景 36m 仍清晰可见）
    float camDist = length(CAMERA_POSITION_WORLD - wp);
    float camFade = smoothstep(0.55, 1.55, camDist) * (1.0 - smoothstep(38.0, 58.0, camDist));

    // 3. 精致程序化雪花：蓬松雪芯 + 细腻六瓣星芒冰晶 + 柔和外光晕
    vec2 p = (UV - 0.5) * 2.0;
    float r = length(p);
    if (r > 1.0) {
        discard;
    }
    float ang = atan(p.y, p.x);
    // 6 瓣对称冰晶星芒轮廓
    float petals = 0.5 + 0.5 * cos(ang * 6.0);
    float crystalMask = smoothstep(0.68, 0.14, r - petals * 0.22 * (1.0 - r * 0.5));
    float softFluff = exp(-r * r * 3.8);
    float coreGlow = exp(-r * r * 14.0);
    float flake = clamp(softFluff * 0.62 + crystalMask * 0.48 + coreGlow * 0.35, 0.0, 1.0);
    if (flake < 0.02) {
        discard;
    }

    // 4. 浪漫冬夜街灯与圣诞暖光受光着色（夜空清冽冰雪白蓝 + 店门/双圣诞树/暖灯镀上微暖奶油金）
    vec3 col = vec3(0.84, 0.91, 1.00);

    // 店面暖窗 & 雨棚灯带微暖染色
    float shopX = 1.0 - smoothstep(5.0, 9.5, abs(wp.x));
    float shopZ = 1.0 - smoothstep(0.0, 6.4, abs(wp.z - 5.6));
    float shopY = 1.0 - smoothstep(1.2, 5.2, wp.y);
    float shopWarm = shopX * shopZ * shopY;
    col = mix(col, vec3(1.00, 0.90, 0.72), shopWarm * 0.48);

    // 两侧圣诞树 + 街灯点光微闪晶莹感
    float dTreeL = length(wp - vec3(-7.45, 2.55, 7.65));
    float dTreeR = length(wp - vec3( 7.45, 2.55, 7.65));
    float dWestLamp = length(wp - vec3(-8.65, 3.50, 12.90));
    float warmBoost = 1.0 / (1.0 + dTreeL * dTreeL * 0.08) * 0.38
                    + 1.0 / (1.0 + dTreeR * dTreeR * 0.08) * 0.38
                    + 1.0 / (1.0 + dWestLamp * dWestLamp * 0.06) * 0.30;
    col += vec3(0.32, 0.22, 0.08) * warmBoost;

    // 轻微闪烁冰晶光泽（按世界坐标缓动闪烁）+ 轻柔提亮确保雪花在红墙与夜空前晶莹清晰
    float twinkle = 0.88 + 0.12 * sin(TIME * 2.8 + wp.x * 1.7 + wp.y * 2.3 + wp.z * 1.3);

    ALBEDO = col * 1.35 * COLOR.rgb * twinkle;
    ALPHA = clamp(flake * exposed * camFade * snow_level * COLOR.a, 0.0, 1.0);
}
