// RoadSnow.shader — 全环屋马路写实冬夜积雪（PBR 真实吃路灯与圣诞灯暖光 + 逼真双车辙压痕 + 微观雪粒起伏法线与冰晶微闪）
shader_type spatial;
render_mode shading_model_pbr, blend_mix, depth_draw_never, cull_back;

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.x, p.y, p.x) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
        mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
        u.y
    );
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * vnoise(p);
        p = p * 2.04 + vec2(13.7, 7.9);
        a *= 0.5;
    }
    return v;
}

void fragment() {
    vec3 wp = VERTEX;
    vec2 xz = wp.xz;

    // 1. 大尺度自然风吹积雪起伏 + 细碎雪层厚度纹理
    float drift = fbm(xz * 0.28);
    float fine  = vnoise(xz * 2.60);
    float snowCov = 0.84 + drift * 0.22 + (fine - 0.5) * 0.08;

    // 2. 逼真的汽车双车辙压痕（正面主路双车道 z≈12.35 / 14.45；东西支路 x≈±11.65）
    //    车轮碾过处积雪略变薄、隐约透出底下暗湿沥青与斑马线，且压实雪面微带半融冰润光泽！
    float rut = 0.0;
    // 正面主路（z ∈ [10.7, 16.0]）
    if (xz.y > 10.65 && xz.y < 16.10) {
        float lane1A = exp(-pow((xz.y - 11.82) / 0.34, 2.0));
        float lane1B = exp(-pow((xz.y - 12.92) / 0.34, 2.0));
        float lane2A = exp(-pow((xz.y - 13.98) / 0.34, 2.0));
        float lane2B = exp(-pow((xz.y - 15.05) / 0.34, 2.0));
        rut = max(rut, max(max(lane1A, lane1B), max(lane2A, lane2B)));
    }
    // 东西两条支路（|x| ∈ [8.7, 15.0], z ∈ [-11.5, 10.8]）
    if (abs(xz.x) > 8.70 && xz.y > -11.60 && xz.y < 10.90) {
        float ax = abs(xz.x);
        float sideA = exp(-pow((ax - 10.95) / 0.36, 2.0));
        float sideB = exp(-pow((ax - 12.35) / 0.36, 2.0));
        rut = max(rut, max(sideA, sideB));
    }
    // 门前斑马线中央行人踩踏轻微变薄（让斑马线隐隐可见、极具生活真实感）
    float crossWalk = (1.0 - smoothstep(1.2, 2.6, abs(xz.x)))
                    * (1.0 - smoothstep(1.6, 2.8, abs(xz.y - 13.15)));
    rut = clamp(rut * (0.72 + 0.28 * fine) + crossWalk * 0.28, 0.0, 1.0);

    // 紧贴人行道与对面路缘石边缘积雪最厚（100% 实覆盖，无缝衔接人行道雪毯！）
    float nearCurbFront = 1.0 - smoothstep(0.0, 0.95, abs(xz.y - 10.75));
    float nearCurbFar   = 1.0 - smoothstep(0.0, 0.95, abs(xz.y - 15.98));
    float nearCurbSide  = (xz.y > -11.6 && xz.y < 10.9) ? (1.0 - smoothstep(0.0, 0.95, abs(abs(xz.x) - 8.78))) : 0.0;
    float curbThick = max(max(nearCurbFront, nearCurbFar), nearCurbSide);

    float finalAlpha = clamp(snowCov - rut * 0.44 + curbThick * 0.30, 0.34, 0.98);

    // 3. 世界空间雪坡微凹凸法线（让四盏暖黄路灯在积雪表面呈现出真实绵软的雪丘光影！）
    float h0 = fbm(xz * 0.65);
    float hx = fbm((xz + vec2(0.18, 0.0)) * 0.65);
    float hz = fbm((xz + vec2(0.0, 0.18)) * 0.65);
    vec3 snowN = normalize(vec3((h0 - hx) * 0.95, 1.0, (h0 - hz) * 0.95));
    NORMAL = snowN;

    // 4. 细腻圆润的冰晶微闪（2cm 级钻石细雪砂，杜绝大块方形亮格）
    vec2 spUV = xz * 42.0;
    vec2 spCell = floor(spUV);
    float spH = hash12(spCell);
    float spDot = smoothstep(0.42, 0.05, length(fract(spUV) - 0.5));
    float sparkle = step(0.988, spH) * spDot * (0.55 + 0.45 * sin(TIME * 2.4 + spH * 420.0));

    // 5. 积雪色彩与粗糙度（厚雪蓬松洁白粗糙 0.80；车辙压实处偏淡冰灰蓝、略带反光 0.42）
    vec3 thickCol = vec3(0.94, 0.96, 1.00);
    vec3 rutCol   = vec3(0.76, 0.82, 0.91);
    ALBEDO = mix(thickCol, rutCol, rut * 0.65);
    ROUGHNESS = mix(0.80, 0.40, rut * 0.72);
    METALLIC = 0.0;
    // 极克制冷蓝月光底色 + 细微冰晶微闪：暗处呈高级月光银蓝、路灯下绽放金黄暖光雪池！
    EMISSION = vec3(0.048, 0.066, 0.112) * (0.75 + 0.25 * finalAlpha) + vec3(0.55, 0.68, 0.90) * sparkle * 0.55;
    ALPHA = finalAlpha;
}
