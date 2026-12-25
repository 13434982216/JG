// 雨夜天空：深蓝渐变 + 星空（含闪烁）+ 带光晕与环形山的月亮 + 薄云
shader_type sky;

uniform vec3 zenith_color = vec3(0.018, 0.030, 0.075);
uniform vec3 horizon_color = vec3(0.085, 0.110, 0.200);
uniform vec3 moon_direction = vec3(-0.42, 0.68, 0.60);
uniform float sky_time = 0.0;
uniform float star_strength = 1.0;
uniform float cloud_cover = 0.30;
uniform float flash_level = 0.0;

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.x, p.y, p.x) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
float hash13(vec3 p) {
    vec3 p3 = fract(p * 0.1031);
    p3 += dot(p3, p3.zyx + 31.32);
    return fract((p3.x + p3.y) * p3.z);
}
float value_noise(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash12(i), hash12(i + vec2(1, 0)), u.x),
               mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) { v += a * value_noise(p); p = p * 2.03 + vec2(17.1, 9.2); a *= 0.5; }
    return v;
}

void sky() {
    vec3 d = normalize(EYEDIR);
    float up = max(d.y, 0.0);
    vec3 col = mix(horizon_color, zenith_color, pow(up, 0.42));
    if (d.y < 0.0) col = horizon_color * mix(1.0, 0.35, clamp(-d.y * 4.0, 0.0, 1.0));

    // 薄云：投影到上空平面，随天空时间缓慢漂移；遮住部分星光但留缝隙
    float cloud = 0.0;
    if (d.y > 0.0) {
        vec2 cp = d.xz / (d.y + 0.09) * 0.85 + vec2(sky_time * 0.003, sky_time * 0.001);
        float n = fbm(cp);
        cloud = smoothstep(mix(0.72, 0.44, cloud_cover), mix(0.92, 0.64, cloud_cover), n);
        col = mix(col, vec3(0.055, 0.070, 0.115), cloud * 0.62 * smoothstep(0.0, 0.12, d.y));
        // 远空闪电掠过雨云底层时的冷蓝柔光
        col += vec3(0.32, 0.42, 0.68) * flash_level * (0.28 + 0.72 * cloud) * smoothstep(0.0, 0.20, d.y);
    }
    float clear = 1.0 - cloud * 0.78;

    // 星星：网格哈希选点，大小与亮度随机，随时间轻微闪烁
    if (d.y > 0.0) {
        vec3 sp = d * 210.0;
        vec3 cell = floor(sp);
        float h = hash13(cell);
        float star = step(0.9945, h) * smoothstep(0.42, 0.03, length(fract(sp) - 0.5));
        float bright = 0.6 + 0.9 * hash13(cell + vec3(7.3, 1.9, 4.1));
        float twinkle = 0.72 + 0.28 * sin(sky_time * 2.2 + h * 517.0);
        vec3 starColor = mix(vec3(0.78, 0.86, 1.0), vec3(1.0, 0.92, 0.78), hash13(cell + vec3(3.0)));
        col += starColor * star * bright * twinkle * star_strength * 3.4 * clear * smoothstep(0.0, 0.16, d.y);
    }

    // 月亮：白色圆盘 + 内部环形山斑驳 + 外圈柔光
    vec3 md = normalize(moon_direction);
    float mu = max(dot(d, md), 0.0);
    float disc = smoothstep(0.99955, 0.99973, mu);
    vec2 muv = (d - md).xz * 900.0;
    float crater = fbm(muv * 0.9 + vec2(4.2, 1.7));
    float shade = 0.78 + 0.22 * crater;
    col += vec3(0.92, 0.95, 1.0) * disc * 5.2 * shade * clear;
    col += vec3(0.52, 0.66, 1.0) * pow(mu, 90.0) * 0.16 * clear;
    col += vec3(0.38, 0.50, 0.86) * pow(mu, 900.0) * 0.35 * clear;

    COLOR = col;
    ALPHA = 1.0;
}
