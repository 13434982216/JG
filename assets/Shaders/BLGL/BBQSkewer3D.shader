// 3D 立体低模烤串专属 PBR 材质：
// - COLOR.rgb 存各零件高饱和生食材本色（经 sRGB->Linear 转换，彻底杜绝发白发灰！）
// - COLOR.a 作为烤熟遮罩（竹签 0.06 保持原木色，肉/虾/菜 1.0 随 cook 平滑焦香上色并泛油亮高光！）
// - EMISSION 按自身色相微柔提亮，在夜间暖光下保持红肉鲜红、韭菜翠绿、大虾青透/熟红、馒头雪白/金黄！
shader_type spatial;
render_mode shading_model_pbr;

uniform float cook = 0.0;
uniform vec4 tint = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec3 cooked_color = vec3(0.76, 0.34, 0.12);
uniform float cooked_mix = 0.72;
uniform vec3 emission = vec3(0.0);
uniform float roughness_value : hint_range(0.0, 1.0, 0.01) = 0.54;

void fragment() {
    vec3 rawLin = pow(max(COLOR.rgb, vec3(0.002)), vec3(2.2));
    float mask = clamp(COLOR.a, 0.0, 1.0);
    float c = clamp(cook, 0.0, 1.0) * mask;

    // 保留零件间明暗与噪声肌理，将生色平滑烘烤到专属熟烤色
    float lum = dot(rawLin, vec3(0.299, 0.587, 0.114));
    vec3 cookedLin = pow(max(cooked_color, vec3(0.002)), vec3(2.2)) * (0.45 + lum * 0.95);
    vec3 baseCol = mix(rawLin, cookedLin, c * cooked_mix);

    // 烤焦（tint 变暗时）自然压深焦黑；正常态 tint = (1,1,1)
    vec3 tintLin = pow(max(tint.rgb, vec3(0.002)), vec3(1.6));
    vec3 finalCol = baseCol * tintLin;

    ALBEDO = finalCol;
    ROUGHNESS = clamp(mix(roughness_value, max(0.22, roughness_value - 0.24), c), 0.18, 0.92);
    METALLIC = 0.0;
    // 仅沿自身饱和色相做柔和微补光（严禁叠加灰白常量雾！）
    float boost = 0.09 + max(emission.r, max(emission.g, emission.b)) * 0.90;
    EMISSION = finalCol * boost;
    AO = 0.92;
}
