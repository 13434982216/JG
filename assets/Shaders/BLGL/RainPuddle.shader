// RainPuddle.shader — 雨夜写实路面积水（Forward/Deferred 通用）
//
// 视觉层次：
//   1. 零厚度平面贴地，用世界坐标双级域扭曲 FBM 雕刻有机不规则水洼轮廓与浅滩水汊；
//   2. 外圈多孔吸水湿润暗边（Wet Rim）平滑浸入石板/沥青，无硬边贴纸感；
//   3. 通过 screen_texture + depth_texture 透出被水浸湿变深的真实水底石板缝/沥青/斑马线白漆（带前景防污染折射）；
//   4. 真实水体 Schlick Fresnel（IOR 1.333）：俯视清澈见底、斜看化作深邃波光镜面；
//   5. 双引擎无缝倒影：高精度近景 SSR（22 步指数步进 + 4 次二分精化 + 垂向微湿拉丝）
//      + 压深至真实夜色的场景解析回退（深靛夜空/月光/暖橙店窗/红雨棚/东西冷暖路灯拉丝）；
//   6. 晚风细波 + 稀疏雨后屋檐残滴涟漪实时扰动世界法线，叠加真实点光源 GGX 碎闪。
shader_type spatial;
render_mode shading_model_pbr, blend_mix, cull_back, depth_draw_never;

uniform sampler2D screen_texture : hint_screen_texture;
uniform highp sampler2D depth_texture : hint_depth_texture;

// 平台全局常量（GL/GLES/WebGL 纹理原点左下 = 0.0；D3D/Metal/Vulkan/WebGPU 原点左上 = 1.0），由 Lua 按后端下发。
uniform float ssr_y_flip : hint_range(0.0, 1.0, 1.0) = 0.0;
uniform float ssr_strength : hint_range(0.0, 2.0, 0.05) = 1.08;
uniform float ripple_strength : hint_range(0.0, 2.0, 0.05) = 1.0;
uniform float rain_intensity : hint_range(0.0, 1.5, 0.05) = 0.85;
uniform float wetness_darken : hint_range(0.0, 1.0, 0.02) = 0.56;
uniform float water_clarity : hint_range(0.0, 1.0, 0.02) = 0.56;

// ============================ 噪声与涟漪 ============================
float hash21(vec2 p) {
    vec3 p3 = fract(vec3(p.x, p.y, p.x) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
    vec3 p3 = fract(vec3(p.x, p.y, p.x) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
    float v = 0.0;
    float a = 0.52;
    for (int i = 0; i < 4; i++) {
        v += a * noise2(p);
        p = p * 2.04 + vec2(13.7, 7.3);
        a *= 0.48;
    }
    return v;
}

// 雨滴同心圆涟漪：随 rain_intensity 动态调整落滴密度与波纹活跃度
vec2 rain_drop_layer(vec2 wp, float t, float cellScale, float rate, float seed, float threshold) {
    vec2 p = wp * cellScale;
    vec2 cell = floor(p);
    vec2 local = fract(p);
    vec2 grad = vec2(0.0);

    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            vec2 nb = cell + vec2(float(dx), float(dy));
            vec2 rnd = hash22(nb + vec2(seed * 19.3, seed * 7.1));
            float cycle = t * rate + rnd.x * 11.7;
            float idx = floor(cycle);
            float age = fract(cycle);
            float chance = hash21(nb + vec2(idx * 3.17, seed * 13.7));
            if (chance > threshold) {
                vec2 center = hash22(nb + vec2(idx * 7.91, seed * 5.3)) * 0.68 + vec2(0.16);
                vec2 diff = (local - vec2(float(dx), float(dy))) - center;
                float dist = length(diff);
                float radius = age * 0.48;
                float ringDist = dist - radius;
                float env = exp(-ringDist * ringDist * 105.0) * (1.0 - age) * (1.0 - age) * smoothstep(0.0, 0.06, age);
                float wave = sin(ringDist * 40.0) * env;
                vec2 dir = diff / max(dist, 0.002);
                grad += dir * wave;
            }
        }
    }
    return grad;
}

// 三频晚风微漪 + 路面极细微张力起伏（打破化妆镜般的死直反射，做出真实的液态柔颤感）
vec2 wind_ripple_grad(vec2 wp, float t) {
    vec2 p1 = wp * 2.4 + vec2(t * 0.17, -t * 0.11);
    vec2 p2 = wp * 5.8 + vec2(-t * 0.14, t * 0.21);
    vec2 p3 = wp * 11.5 + vec2(t * 0.09, t * 0.15);
    float eps = 0.045;
    float h0 = noise2(p1) * 0.50 + noise2(p2) * 0.34 + noise2(p3) * 0.16;
    float hx = noise2(p1 + vec2(eps, 0.0)) * 0.50 + noise2(p2 + vec2(eps, 0.0)) * 0.34 + noise2(p3 + vec2(eps, 0.0)) * 0.16;
    float hz = noise2(p1 + vec2(0.0, eps)) * 0.50 + noise2(p2 + vec2(0.0, eps)) * 0.34 + noise2(p3 + vec2(0.0, eps)) * 0.16;
    return vec2(hx - h0, hz - h0) / eps;
}

// ============================ 深度与 SSR ============================
float linearize_depth(float raw_depth, vec2 screen_uv, mat4 inv_proj) {
    vec3 ndc = vec3(screen_uv * 2.0 - 1.0, raw_depth);
    vec4 view = inv_proj * vec4(ndc, 1.0);
    return abs(view.z / max(abs(view.w), 1e-5));
}

// 近景街面 SSR：22 步指数步进 + 4 次二分精化 + 垂向微湿拉丝柔化
vec3 ssr_trace(vec3 vs_pos, vec3 vs_dir, float y_flip, mat4 proj, mat4 inv_proj,
               sampler2D depth_tex, sampler2D color_tex, out float confidence) {
    confidence = 0.0;
    float step_len = 0.15;
    vec3 prev_p = vs_pos;
    vec3 p = vs_pos;
    float self_z = abs(vs_pos.z);

    for (int i = 0; i < 22; i++) {
        prev_p = p;
        p += vs_dir * step_len;
        step_len *= 1.19;
        vec4 cp = proj * vec4(p, 1.0);
        if (cp.w <= 0.05) { return vec3(0.0); }
        vec2 uv = cp.xy / cp.w * 0.5 + vec2(0.5);
        uv.y = mix(uv.y, 1.0 - uv.y, y_flip);
        if (uv.x < 0.002 || uv.x > 0.998 || uv.y < 0.002 || uv.y > 0.998) {
            return vec3(0.0);
        }

        float scene_z = linearize_depth(texture(depth_tex, uv).r, uv, inv_proj);
        float ray_z = abs(p.z);
        float thickness = mix(0.50, 2.6, float(i) / 22.0);
        if (scene_z > self_z - 0.12 && ray_z > scene_z + 0.025 && ray_z < scene_z + thickness) {
            vec3 lo = prev_p;
            vec3 hi = p;
            vec2 hit_uv = uv;
            for (int b = 0; b < 4; b++) {
                vec3 mid = (lo + hi) * 0.5;
                vec4 mcp = proj * vec4(mid, 1.0);
                vec2 muv = mcp.xy / max(mcp.w, 0.05) * 0.5 + vec2(0.5);
                muv.y = mix(muv.y, 1.0 - muv.y, y_flip);
                float mz = linearize_depth(texture(depth_tex, muv).r, muv, inv_proj);
                if (abs(mid.z) > mz + 0.015) {
                    hi = mid;
                    hit_uv = muv;
                } else {
                    lo = mid;
                }
            }

            vec2 edge = min(hit_uv, vec2(1.0) - hit_uv);
            float edge_fade = smoothstep(0.008, 0.15, min(edge.x, edge.y));
            float dist_fade = 1.0 - smoothstep(13.0, 22.0, float(i)) * 0.45;
            confidence = edge_fade * dist_fade;

            // 轻微 3-tap 垂向湿面拉丝滤波，消除生硬锯齿并呈现自然水波纵拖
            float dy = 0.0038;
            vec3 c0 = texture(color_tex, hit_uv).rgb;
            vec3 c1 = texture(color_tex, clamp(hit_uv + vec2(0.0, dy), vec2(0.002), vec2(0.998))).rgb;
            vec3 c2 = texture(color_tex, clamp(hit_uv - vec2(0.0, dy), vec2(0.002), vec2(0.998))).rgb;
            return c0 * 0.52 + (c1 + c2) * 0.24;
        }
    }
    return vec3(0.0);
}

// 场景精准解析倒影回退：深邃真实的雨夜靛蓝天空 + 店面橱窗/红雨棚/串灯/冷暖路灯拉丝
vec3 scene_fallback_reflection(vec3 wp, vec3 refl) {
    float up = clamp(refl.y, 0.0, 1.0);
    // 1. 压深至真实线性夜空反射色（避免在屏幕边界外发灰发蓝）
    vec3 horizon = vec3(0.020, 0.028, 0.056);
    vec3 zenith  = vec3(0.006, 0.010, 0.024);
    vec3 col = mix(horizon, zenith, pow(up, 0.48));

    // 2. 月光柔和反光晕
    vec3 moonDir = normalize(vec3(-0.42, 0.68, 0.60));
    float mu = max(dot(refl, moonDir), 0.0);
    col += vec3(0.28, 0.38, 0.68) * pow(mu, 48.0) * 0.16;
    col += vec3(0.75, 0.84, 1.00) * pow(mu, 380.0) * 0.85;

    // 3. 店面立面（z = 3.05）暖黄玻璃窗 + 红色雨棚 + 暖光串灯反射带
    if (refl.z < -0.04 && wp.z > 3.2) {
        float tHit = (3.05 - wp.z) / refl.z;
        if (tHit > 0.0 && tHit < 36.0) {
            vec3 hit = wp + refl * tHit;
            float inShopX = 1.0 - smoothstep(5.6, 7.2, abs(hit.x));
            float winBand = smoothstep(0.65, 1.35, hit.y) * (1.0 - smoothstep(2.90, 3.65, hit.y));
            float awningBand = smoothstep(3.25, 3.60, hit.y) * (1.0 - smoothstep(4.05, 4.55, hit.y));
            float atten = 1.0 / (1.0 + tHit * 0.085);
            // 店内暖黄橱窗光
            col = mix(col, vec3(0.46, 0.25, 0.10) * atten, inShopX * winBand * 0.68);
            // 红色雨棚 + 串灯暖晕
            col += vec3(0.44, 0.15, 0.06) * inShopX * awningBand * atten * 0.62;
        }
    }

    // 4. 关键街灯垂向光柱拉丝（西侧暖黄 / 东侧冷蓝 / 取暖炉暖橘 / 售货机蓝白）
    vec3 l0 = normalize(vec3(-8.65, 3.50, 12.90) - wp);
    vec3 l1 = normalize(vec3( 8.85, 3.50, 12.90) - wp);
    vec3 l2 = normalize(vec3( 5.20, 1.90,  7.20) - wp);
    vec3 l3 = normalize(vec3(-10.15, 1.45, 12.15) - wp);

    float g0 = pow(max(dot(refl, l0), 0.0), 54.0) / (1.0 + length(vec3(-8.65, 3.50, 12.90) - wp) * 0.11);
    float g1 = pow(max(dot(refl, l1), 0.0), 54.0) / (1.0 + length(vec3( 8.85, 3.50, 12.90) - wp) * 0.11);
    float g2 = pow(max(dot(refl, l2), 0.0), 42.0) / (1.0 + length(vec3( 5.20, 1.90,  7.20) - wp) * 0.14);
    float g3 = pow(max(dot(refl, l3), 0.0), 46.0) / (1.0 + length(vec3(-10.15, 1.45, 12.15) - wp) * 0.13);

    col += vec3(1.10, 0.62, 0.24) * g0 * 1.05;
    col += vec3(0.40, 0.64, 1.10) * g1 * 0.90;
    col += vec3(1.15, 0.44, 0.12) * g2 * 0.85;
    col += vec3(0.58, 0.76, 1.05) * g3 * 0.60;

    return col;
}

void fragment() {
    vec3 wp = VERTEX;
    vec2 p = UV * 2.0 - vec2(1.0);

    // 1. 世界坐标双级域扭曲 FBM：雕刻自然弯曲的水洼岸线与浅水汊
    vec2 w1 = vec2(
        fbm2(wp.xz * 0.70 + vec2(3.1, 7.4)),
        fbm2(wp.xz * 0.70 + vec2(15.7, 2.9))
    ) - vec2(0.5);
    vec2 w2 = vec2(
        fbm2(wp.xz * 1.95 + w1 * 1.35 + vec2(9.2, 4.1)),
        fbm2(wp.xz * 1.95 + w1 * 1.35 + vec2(1.8, 12.6))
    ) - vec2(0.5);

    float radial = length(p + w1 * 0.52 + w2 * 0.22);
    float coastDetail = fbm2(wp.xz * 3.2 + w1 * 1.6) - 0.5;
    float rectGuard = smoothstep(1.0, 0.78, max(abs(p.x), abs(p.y)));
    float field = (1.0 - radial + coastDetail * 0.28) * rectGuard;

    // 外圈多孔吸水潮湿暗边 → 内侧清亮水体主面
    float dampMask   = smoothstep(0.03, 0.24, field);
    float puddleMask = smoothstep(0.21, 0.30, field);
    float waterDepth = smoothstep(0.22, 0.68, field);

    if (dampMask < 0.005) {
        discard;
    }

    // 2. 晚风微漪 + 三层雨滴同心圆涟漪（随 rain_intensity 动态提升密度与活跃度）
    float t = TIME;
    float rainAmt = clamp(rain_intensity, 0.0, 1.5);
    vec2 windGrad = wind_ripple_grad(wp.xz, t) * (0.018 + 0.012 * rainAmt);
    float thr1 = mix(0.62, 0.16, clamp(rainAmt, 0.0, 1.0));
    float thr2 = mix(0.72, 0.22, clamp(rainAmt, 0.0, 1.0));
    vec2 dropGrad = (
        rain_drop_layer(wp.xz, t, 1.35, 0.55 + 0.35 * rainAmt, 1.0, thr1) * (0.036 + 0.030 * rainAmt)
        + rain_drop_layer(wp.xz + vec2(4.7, 2.3), t, 2.25, 0.72 + 0.42 * rainAmt, 2.0, thr2) * (0.024 + 0.026 * rainAmt)
    );
    if (rainAmt > 0.12) {
        dropGrad += rain_drop_layer(wp.xz + vec2(8.3, 6.1), t, 3.40, 1.15, 3.0, 0.36) * (0.024 * rainAmt);
    }
    float rippleEnv = smoothstep(0.0, 0.28, waterDepth) * ripple_strength;
    vec2 slopeXZ = (windGrad + dropGrad) * rippleEnv;
    vec3 worldN = normalize(vec3(-slopeXZ.x, 1.0, -slopeXZ.y));

    // 将扰动后的世界法线写给 PBR 管线，使真实点光源高光随水波颤动
    NORMAL = mix(vec3(0.0, 1.0, 0.0), worldN, puddleMask);

    // 3. 真实水底透射（读取已光照路面 + 水波微折射 + 前景保护）
    vec2 screen_uv = SCREEN_UV;
    float self_z = abs((VIEW_MATRIX * vec4(wp, 1.0)).z);
    vec2 refract_uv = clamp(screen_uv + slopeXZ * (0.20 * waterDepth), vec2(0.002), vec2(0.998));
    float refr_z = linearize_depth(texture(depth_texture, refract_uv).r, refract_uv, INV_PROJECTION_MATRIX);
    if (refr_z < self_z - 0.06) {
        refract_uv = screen_uv;
    }
    vec3 bgOrig = texture(screen_texture, screen_uv).rgb;
    vec3 bgRefr = texture(screen_texture, refract_uv).rgb;
    vec3 bgBase = mix(bgOrig, bgRefr, puddleMask);

    // 物理多孔吸水暗化：水泥砖/沥青/斑马线遇水显著变深且饱和度微升，保留全部纹理细节
    vec3 porousDark = pow(max(bgBase, vec3(0.0001)), vec3(1.14)) * mix(1.0, 1.0 - wetness_darken, dampMask);
    // 积水区水底深沉清透，无发灰蓝雾
    vec3 underwater = mix(
        porousDark,
        porousDark * water_clarity + vec3(0.002, 0.004, 0.008),
        puddleMask * (0.50 + 0.50 * waterDepth)
    );

    // 4. 忠于真实水体 IOR 1.333 的 Schlick Fresnel：俯看清澈见底、斜看深邃镜面
    vec3 V = normalize(CAMERA_POSITION_WORLD - wp);
    float ndotv = clamp(dot(worldN, V), 0.0, 1.0);
    float fresnel = clamp(0.024 + 0.92 * pow(1.0 - ndotv, 4.4), 0.024, 0.92);
    vec3 reflDir = reflect(-V, worldN);

    vec3 reflColor = vec3(0.0);
    if (puddleMask > 0.01 && reflDir.y > 0.002) {
        vec3 fallback = scene_fallback_reflection(wp, reflDir);
        vec3 ssrCol = vec3(0.0);
        float ssrConf = 0.0;
        if (ssr_strength > 0.01) {
            vec3 vs_pos = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
            vec3 vs_dir = normalize((VIEW_MATRIX * vec4(reflDir, 0.0)).xyz);
            ssrCol = ssr_trace(vs_pos, vs_dir, ssr_y_flip, PROJECTION_MATRIX, INV_PROJECTION_MATRIX,
                depth_texture, screen_texture, ssrConf);
        }
        ssrCol = ssrCol / (vec3(1.0) + ssrCol * 0.14);
        reflColor = mix(fallback, ssrCol * ssr_strength, ssrConf * clamp(ssr_strength, 0.0, 1.0));
    }

    // 极细腻的水洼岸线表面张力微光（meniscus），克制不泛白
    float shoreRing = puddleMask * (1.0 - smoothstep(0.27, 0.36, field));
    vec3 meniscus = vec3(0.012, 0.015, 0.020) * shoreRing * (0.25 + 0.75 * fresnel);

    // 最终水体色：水底真实纹理透射 × 菲涅尔镜面反射（岸边极浅处略透底、中心镜面饱满）
    float reflWeight = fresnel * puddleMask * mix(0.62, 1.0, waterDepth);
    vec3 puddleColor = mix(underwater, reflColor, reflWeight) + meniscus;

    // 湿边最外缘与原始地面平滑无缝融合
    float outerEdge = smoothstep(0.005, 0.10, dampMask);
    ALBEDO = vec3(0.0);
    // 关闭重复环境 IBL（避免天空叠两遍），保留真实点光源的波纹 GGX 高光碎闪
    RADIANCE = vec4(0.0, 0.0, 0.0, 1.0);
    IRRADIANCE = vec4(0.0, 0.0, 0.0, 1.0);
    EMISSION = mix(bgOrig, puddleColor, outerEdge);
    METALLIC = 0.0;
    SPECULAR = mix(0.06 * dampMask, 0.45, puddleMask) * outerEdge;
    ROUGHNESS = mix(0.28, 0.032, puddleMask);
    AO = 1.0;
    ALPHA = outerEdge;
}
