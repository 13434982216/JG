// 烧烤 3D 木炭动态炽红余烬 Shader（支持 GPU Instancing 逐块独立呼吸热浪）
// 视觉层次：焦黑碳化表面 + 顶部细腻灰白炭灰 + 底部与裂纹深处 HDR 炽红/亮橘呼吸火光 + 真实法线凹凸。
shader_type spatial;
render_mode shading_model_pbr, cull_back;

uniform sampler2D albedo_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float srgb_decode = 0.0;
uniform float use_normal_map = 1.0;

// 炭槽高度区间（世界 Y），控制「底炽红、顶覆白灰」的自然物理温度梯度
uniform float bed_bottom_y = 1.260;
uniform float bed_top_y = 1.348;
uniform float ember_intensity : hint_range(0.0, 5.0, 0.05) = 2.65;
uniform float ash_amount : hint_range(0.0, 1.0, 0.02) = 0.42;

varying vec3 v_world_pos;
varying float v_seed;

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

void vertex() {
    vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
    v_world_pos = wp.xyz;
    // 用每个炭块实例的世界原点生成独立随机种子，合批后每块火候依然各不相同
    vec3 instOrigin = vec3(MODEL_MATRIX[3][0], MODEL_MATRIX[3][1], MODEL_MATRIX[3][2]);
    v_seed = hash31(instOrigin * 17.3);
}

void fragment() {
    vec3 raw = texture(albedo_map, UV).rgb;
    if (srgb_decode > 0.5) {
        raw = mix(raw / 12.92, pow((raw + vec3(0.055)) / 1.055, vec3(2.4)),
            step(vec3(0.04045), raw));
    }

    // 1. 提取原模型贴图中的红橘色炭缝（把死色块转化为真 HDR 炽热火光）
    float texRedness = raw.r - max(raw.g, raw.b) * 0.72;
    float texEmber = smoothstep(0.05, 0.34, texRedness) * smoothstep(0.08, 0.45, raw.r);

    // 2. 世界空间物理温度梯度：底部靠进风口最炽红，顶部朝上面覆灰白炭灰
    float heightT = clamp((v_world_pos.y - bed_bottom_y) / max(0.001, bed_top_y - bed_bottom_y), 0.0, 1.0);
    float upFactor = clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0);

    // 3. 3D 表面裂缝与热斑噪声
    float crackN = fbm3(v_world_pos * 24.0 + vec3(0.0, 0.0, v_seed * 7.0));
    float fineN = noise3(v_world_pos * 58.0 + vec3(v_seed * 11.0));
    // 裂纹线集中在噪声中谷处，形成真实烧焦龟裂红缝
    float crackLine = 1.0 - smoothstep(0.0, 0.16, abs(crackN - 0.47));
    float deepHeat = (1.0 - heightT * 0.82) * (1.0 - upFactor * 0.55);

    // 4. 热风吹拂的呼吸明暗波（沿烤炉 X 轴缓慢涌动 + 每块独立微闪）
    float breezeWave = 0.5 + 0.5 * sin(TIME * 1.65 + v_world_pos.x * 2.3 + v_seed * 6.2831);
    float flicker = 0.82 + 0.18 * sin(TIME * 4.3 + v_seed * 19.0 + v_world_pos.z * 9.0);
    float breath = (0.72 + 0.38 * breezeWave) * flicker;

    // 综合火候热度 0..1
    float heat = clamp(
        texEmber * 0.92
        + deepHeat * (0.55 + 0.45 * crackN)
        + crackLine * (0.68 - heightT * 0.32) * (0.65 + 0.35 * fineN),
        0.0, 1.0
    );
    // 压暗最冷处，保留清晰焦黑炭块轮廓，防止整块发红像塑料
    float glowMask = smoothstep(0.24, 0.92, heat);

    // 5. 黑体辐射色阶：暗血红 → 炽烈橘红 → 核心明黄白热
    vec3 colDarkRed = vec3(0.95, 0.07, 0.01);
    vec3 colOrange  = vec3(2.35, 0.48, 0.04);
    vec3 colHotGold = vec3(4.20, 1.65, 0.28);
    vec3 glowColor = mix(colDarkRed, colOrange, smoothstep(0.0, 0.62, glowMask));
    glowColor = mix(glowColor, colHotGold, smoothstep(0.68, 1.0, glowMask * breath));

    // 6. 焦黑木炭基底 + 顶部朝上面薄层银白木炭灰
    vec3 charBase = raw * vec3(0.32, 0.30, 0.30);
    float ashNoise = fbm3(v_world_pos * 34.0 + vec3(4.2, 1.7, 9.1));
    float ashMask = ash_amount * smoothstep(0.42, 0.88, upFactor)
        * smoothstep(0.25, 0.85, heightT)
        * smoothstep(0.32, 0.72, ashNoise)
        * (1.0 - glowMask * 0.80);
    vec3 ashColor = vec3(0.56, 0.54, 0.52);

    ALBEDO = mix(charBase, ashColor, ashMask);
    // 焦炭哑光带微弱碳晶丝光，覆灰处更干燥粗糙
    ROUGHNESS = mix(0.76, 0.95, ashMask);
    METALLIC = 0.04 * (1.0 - ashMask);
    AO = mix(0.55, 0.95, heightT * 0.65 + upFactor * 0.35);

    if (use_normal_map > 0.5) {
        NORMAL_MAP = texture(normal_map, UV).rgb;
        NORMAL_MAP_DEPTH = 1.25;
    }

    EMISSION = glowColor * glowMask * breath * ember_intensity;
}
