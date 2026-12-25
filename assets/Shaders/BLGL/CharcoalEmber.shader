// 烧烤 3D 木炭动态炽红余烬 Shader（零自定义 varying / 完美兼容 GPU Instancing）
// 视觉层次：清晰焦黑木炭裂纹质感 + 顶面细腻银白炭灰 + 底部/侧缘/龟裂缝隙 HDR 炽红橘光热浪呼吸。
shader_type spatial;
render_mode shading_model_pbr, cull_back;

uniform sampler2D albedo_map : filter_linear_mipmap, repeat_enable;
uniform float srgb_decode = 0.0;

// 炭槽高度区间（世界 Y），控制「底炽红、顶覆白灰」的自然物理温度梯度
uniform float bed_bottom_y = 1.260;
uniform float bed_top_y = 1.348;
uniform float ember_intensity : hint_range(0.0, 5.0, 0.05) = 2.45;
uniform float ash_amount : hint_range(0.0, 1.0, 0.02) = 0.48;
uniform float is_underbed = 0.0;

float hash31(vec3 p) {
    p = fract(p * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
    float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
    float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
    float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
    float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
    float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
    float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
    float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
    float nx00 = mix(n000, n100, f.x);
    float nx10 = mix(n010, n110, f.x);
    float nx01 = mix(n001, n101, f.x);
    float nx11 = mix(n011, n111, f.x);
    return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float fbm3(vec3 p) {
    float v = 0.0;
    float a = 0.55;
    for (int i = 0; i < 3; i++) {
        v += a * noise3(p);
        p = p * 2.07 + vec3(13.1, 7.7, 5.3);
        a *= 0.48;
    }
    return v;
}

void fragment() {
    vec3 raw = max(texture(albedo_map, UV).rgb, vec3(0.0));
    if (srgb_decode > 0.5) {
        raw = mix(raw / 12.92, pow((raw + vec3(0.055)) / 1.055, vec3(2.4)),
            step(vec3(0.04045), raw));
    }

    // fragment 中的 VERTEX 与 NORMAL 已经是世界空间坐标与归一化法线
    vec3 wp = VERTEX;
    vec3 wn = normalize(NORMAL);
    float heightT = clamp((wp.y - bed_bottom_y) / max(0.001, bed_top_y - bed_bottom_y), 0.0, 1.0);
    float upFactor = clamp(wn.y * 0.5 + 0.5, 0.0, 1.0);
    float luma = dot(raw, vec3(0.2126, 0.7152, 0.0722));

    // 1. 提取原 3D 木炭贴图里画好的橘红炭缝，升级成真正的 HDR 炽热火光
    float texRedness = raw.r - max(raw.g, raw.b) * 0.72;
    float texEmber = smoothstep(0.04, 0.24, texRedness) * smoothstep(0.05, 0.35, raw.r);

    // 2. 沿烤炉长度方向涌动的热气流呼吸脉动（每块炭随世界坐标自然错峰）
    float chunkPhase = noise3(wp * 8.5);
    float breeze = 0.5 + 0.5 * sin(TIME * 1.65 + wp.x * 2.35 + chunkPhase * 5.0);
    float flicker = 0.86 + 0.14 * sin(TIME * 4.2 + chunkPhase * 17.0 + wp.z * 11.0);
    float breath = (0.76 + 0.34 * breeze) * flicker;

    // 3. 3D 表面热裂纹与凹缝余烬（利用贴图暗沟壑 + 世界 3D 噪声，让红光顺着真实木炭裂纹透出）
    float crackN = fbm3(wp * 28.0);
    float crackLine = 1.0 - smoothstep(0.0, 0.15, abs(crackN - 0.48));
    float crevice = 1.0 - smoothstep(0.02, 0.16, luma);

    float heat;
    if (is_underbed > 0.5) {
        // 底层余烬灰床：沉稳暗血红为主，深处透出少量赤橘火眼，稳稳衬托 3D 炭块
        heat = clamp(texEmber * 0.78 + crackN * 0.38, 0.0, 1.0);
    } else {
        // 3D 立体木炭块：保留大面积焦黑炭体与白灰棱脊，红光聚焦在底缘、侧缝与龟裂深沟
        float lowerAndSide = (1.0 - heightT * 0.72) * (1.0 - upFactor * 0.56);
        float topFissure = crackLine * (0.36 + 0.48 * crevice) * (0.64 - heightT * 0.24);
        heat = clamp(
            texEmber * 0.96
            + lowerAndSide * (0.44 + 0.40 * crackN)
            + topFissure,
            0.0, 1.0
        );
    }

    // 提高起亮门槛：保证 60%+ 表面呈现深焦黑木炭与细腻炭灰，裂缝与底火才红得浓烈通透
    float glowMask = smoothstep(0.42, 0.94, heat);

    // 4. 真实木炭黑体辐射色阶（控低 G/B 防 ACES 过曝泛白）：深血红 → 浓赤橘 → 缝芯亮橘红
    vec3 colDarkRed = vec3(0.95, 0.028, 0.002);
    vec3 colOrange  = vec3(2.25, 0.220, 0.010);
    vec3 colHotGold = vec3(3.15, 0.580, 0.040);
    vec3 glowColor = mix(colDarkRed, colOrange, smoothstep(0.0, 0.62, glowMask));
    glowColor = mix(glowColor, colHotGold, smoothstep(0.74, 1.0, glowMask * breath));

    // 5. 保留真实焦炭木纹固有色 + 顶面朝上棱脊薄覆银灰木炭灰
    vec3 neutralChar = mix(raw, vec3(luma * 0.36), texEmber * 0.88);
    vec3 charBase = neutralChar * 0.88 + vec3(0.012, 0.011, 0.011);
    float ashN = fbm3(wp * 32.0 + vec3(4.2, 1.7, 9.1));
    float ashMask = ash_amount
        * smoothstep(0.32, 0.84, upFactor)
        * smoothstep(0.22, 0.76, heightT)
        * smoothstep(0.30, 0.70, ashN)
        * (1.0 - glowMask * 0.85)
        * (1.0 - is_underbed);
    vec3 ashColor = vec3(0.42, 0.40, 0.39);

    ALBEDO = mix(charBase, ashColor, ashMask);
    // 焦炭带细微碳晶哑光反光，覆灰处更干燥粗糙
    ROUGHNESS = mix(0.64, 0.94, ashMask);
    METALLIC = 0.05 * (1.0 - ashMask);
    AO = mix(0.58, 0.98, heightT * 0.55 + upFactor * 0.45);

    // 底部深红炭火烘托炭块下缘与侧面的微妙暖反光 + 炽热裂纹自发光
    vec3 bounceWarm = vec3(0.11, 0.014, 0.002) * (1.0 - upFactor * 0.70) * (1.0 - is_underbed);
    EMISSION = glowColor * glowMask * breath * ember_intensity + bounceWarm;
}
